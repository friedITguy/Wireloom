//
//  StorySummaryController.swift
//  Wireloom
//
//  Optional AI summaries of stories, made with the user's own Anthropic API
//  key. Summaries are cached in the stories database, one per story, and a
//  request is sent only when the user chooses Summarize (or Summarize Again,
//  or Try Again) in an article's Coverage section, with summaries on and a
//  key stored. See `requestSummary(for:)`, the one place a request starts.
//

import Foundation
import os
import RSCore
import Account
import StoryKit
import StoriesDatabase
import StorySummarizer

/// What the Coverage section shows about a story's summary.
struct StorySummaryBlock: Hashable, Sendable {

	enum Status: Hashable, Sendable {
		/// No summary yet; the section offers Summarize.
		case notSummarized
		/// A request is under way.
		case summarizing
		/// The summary is shown.
		case summarized
		/// The last request failed, for the reason in the message.
		case failed(message: String)
	}

	let storyID: String
	let status: Status
	/// The summary's paragraphs. Empty when there is no summary to show.
	let paragraphs: [String]
	/// The name of the model that wrote the summary.
	let modelName: String?
	/// True when a source has joined the story, or most of its articles have
	/// left, since the summary was written.
	let isOutOfDate: Bool
}

@MainActor final class StorySummaryController {

	static let shared = StorySummaryController()

	private enum StoredSummary {
		case notSummarized
		case summarized(StorySummaryRecord)
	}

	private struct PendingRequest {
		let id: UUID
		let task: Task<Void, Never>
	}

	/// What the database holds, by story ID, once read.
	private var storedSummaries = [String: StoredSummary]()
	private var storyIDsBeingRead = Set<String>()
	private var pendingRequests = [String: PendingRequest]()
	private var failures = [String: StorySummaryError]()
	private var isChangeNotificationPending = false
	/// Made on first use, so nothing network-related exists until a request is sent.
	private lazy var summarizer = StorySummarizer()

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "StorySummaryController")

	// MARK: - Coverage section

	/// The summary block for a story's Coverage section. Nil when summaries
	/// are off, and while the story's stored summary is still being read.
	/// Reads only the local database; never sends a request.
	func block(for story: Story) -> StorySummaryBlock? {
		guard StorySummarySettings.isEnabled else {
			return nil
		}
		let storyID = story.id
		guard let storedSummary = storedSummaries[storyID] else {
			readStoredSummary(forStoryID: storyID)
			return nil
		}

		var paragraphs = [String]()
		var modelName: String?
		var isOutOfDate = false
		if case .summarized(let record) = storedSummary {
			paragraphs = Self.paragraphs(of: record.summary)
			modelName = SummaryModel(rawValue: record.modelIdentifier)?.displayName ?? record.modelIdentifier
			isOutOfDate = SummaryFreshness.storyHasChangedMaterially(story, since: record.articleKeys)
		}

		let status: StorySummaryBlock.Status
		if pendingRequests[storyID] != nil {
			status = .summarizing
		} else if let failure = failures[storyID] {
			status = .failed(message: Self.message(for: failure))
		} else if paragraphs.isEmpty {
			status = .notSummarized
		} else {
			status = .summarized
		}
		return StorySummaryBlock(storyID: storyID, status: status, paragraphs: paragraphs, modelName: modelName, isOutOfDate: isOutOfDate)
	}

	/// Summarize, Summarize Again and Try Again: the user asked for a summary.
	func summarizeStory(withID storyID: String) {
		guard let story = StoryCoordinator.shared.story(withID: storyID) else {
			return
		}
		failures[storyID] = nil
		requestSummary(for: story)
	}

	// MARK: - Settings

	/// Call when summaries are turned on or off, the model changes, or the
	/// API key is stored or removed.
	func settingsDidChange() {
		if !StorySummarySettings.isEnabled || !StorySummaryAPIKey.exists {
			cancelAllRequests()
		}
		failures.removeAll()
		postSummaryDidChange()
	}
}

// MARK: - Private

private extension StorySummaryController {

	/// The only place a request to Anthropic starts. It sends nothing unless
	/// summaries are on and an API key is stored, and it is reached only
	/// from `summarizeStory(withID:)`, that is, from a link the user clicked.
	func requestSummary(for story: Story) {
		guard StorySummarySettings.isEnabled else {
			return
		}
		guard let apiKey = StorySummaryAPIKey.current else {
			failures[story.id] = .noAPIKey
			postSummaryDidChange()
			return
		}
		guard pendingRequests[story.id] == nil else {
			return
		}

		let storyID = story.id
		let articles = summaryArticles(for: story)
		let articleKeys = Set(story.members.map(\.id))
		let model = StorySummarySettings.model
		let requestID = UUID()
		let task = Task {
			await self.performRequest(requestID: requestID, storyID: storyID, articles: articles, articleKeys: articleKeys, model: model, apiKey: apiKey)
		}
		pendingRequests[storyID] = PendingRequest(id: requestID, task: task)
		failures[storyID] = nil
		postSummaryDidChange()
	}

	func performRequest(requestID: UUID, storyID: String, articles: [SummaryArticle], articleKeys: Set<ArticleKey>, model: SummaryModel, apiKey: String) async {
		let summarizer = self.summarizer
		var record: StorySummaryRecord?
		var failure: StorySummaryError?
		do {
			let summary = try await summarizer.summarize(articles, model: model, apiKey: apiKey)
			record = StorySummaryRecord(storyID: storyID, articleKeys: articleKeys, modelIdentifier: model.rawValue, summary: summary, dateCreated: Date())
		} catch is CancellationError {
			// Summaries were turned off, or the key removed, while this was under way.
		} catch let error as StorySummaryError {
			// The error's case only: never the key or a request or response body.
			Self.logger.info("StorySummaryController: a summary request failed: \(String(describing: error), privacy: .public)")
			failure = error
		} catch {
			Self.logger.info("StorySummaryController: a summary request failed with an unexpected error")
			failure = .network
		}

		// A request that was cancelled, or replaced by a newer one, changes nothing.
		guard pendingRequests[storyID]?.id == requestID else {
			return
		}
		pendingRequests[storyID] = nil
		failures[storyID] = failure
		if let record, StorySummarySettings.isEnabled {
			storedSummaries[storyID] = .summarized(record)
			if let database = StoryCoordinator.shared.storiesDatabase {
				await database.saveSummary(record)
			}
		}
		postSummaryDidChange()
	}

	func cancelAllRequests() {
		for pendingRequest in pendingRequests.values {
			pendingRequest.task.cancel()
		}
		pendingRequests.removeAll()
	}

	func readStoredSummary(forStoryID storyID: String) {
		guard !storyIDsBeingRead.contains(storyID), let database = StoryCoordinator.shared.storiesDatabase else {
			return
		}
		storyIDsBeingRead.insert(storyID)
		Task {
			let record = await database.fetchSummary(forStoryID: storyID)
			self.didReadStoredSummary(record, forStoryID: storyID)
		}
	}

	func didReadStoredSummary(_ record: StorySummaryRecord?, forStoryID storyID: String) {
		storyIDsBeingRead.remove(storyID)
		// A summary made while the database was being read is newer; keep it.
		if storedSummaries[storyID] == nil {
			if let record {
				storedSummaries[storyID] = .summarized(record)
			} else {
				storedSummaries[storyID] = .notSummarized
			}
		}
		postSummaryDidChange()
	}

	/// One article per source, with the source's name and lean label.
	func summaryArticles(for story: Story) -> [SummaryArticle] {
		let coordinator = StoryCoordinator.shared
		var sourceNames = [String: String]()
		var leanLabels = [String: LeanLabel]()
		for member in story.members where sourceNames[member.feedID] == nil {
			sourceNames[member.feedID] = Self.sourceName(for: member) ?? ""
			if let leanLabel = coordinator.leanLabel(forSourceID: member.feedID) {
				leanLabels[member.feedID] = leanLabel
			}
		}
		return SummaryArticle.articles(for: story, sourceNames: sourceNames, leanLabels: leanLabels)
	}

	/// Coalesces bursts of changes into one notification.
	func postSummaryDidChange() {
		guard !isChangeNotificationPending else {
			return
		}
		isChangeNotificationPending = true
		Task {
			self.isChangeNotificationPending = false
			NotificationCenter.default.post(name: .StorySummaryDidChange, object: self)
		}
	}

	/// The feed's name, or nil when the feed cannot be found.
	static func sourceName(for member: StoryMember) -> String? {
		if let feed = AccountManager.shared.existingAccount(accountID: member.accountID)?.existingFeed(withURL: member.feedID) {
			return feed.nameForDisplay
		}
		for account in AccountManager.shared.activeAccounts {
			if let feed = account.existingFeed(withURL: member.feedID) {
				return feed.nameForDisplay
			}
		}
		return nil
	}

	static func paragraphs(of summary: String) -> [String] {
		summary.components(separatedBy: .newlines)
			.map { $0.trimmingCharacters(in: .whitespaces) }
			.filter { !$0.isEmpty }
	}

	static func message(for error: StorySummaryError) -> String {
		switch error {
		case .noAPIKey:
			NSLocalizedString("Add your Anthropic API key in the Stories settings to summarize stories.", comment: "Story summary error: no API key is stored")
		case .invalidAPIKey:
			NSLocalizedString("Anthropic did not accept your API key. Check it in the Stories settings.", comment: "Story summary error: the API key was rejected")
		case .billing:
			NSLocalizedString("Anthropic reported a billing problem with your account.", comment: "Story summary error: billing problem")
		case .permissionDenied:
			NSLocalizedString("Your Anthropic API key is not allowed to make this request.", comment: "Story summary error: permission denied")
		case .modelUnavailable:
			NSLocalizedString("The chosen model is not available to your Anthropic account. Choose another in the Stories settings.", comment: "Story summary error: model not found or not available")
		case .rateLimited:
			NSLocalizedString("Anthropic is limiting requests from your account. Try again in a minute.", comment: "Story summary error: rate limited")
		case .overloaded, .serverError:
			NSLocalizedString("Anthropic is busy or unavailable. Try again later.", comment: "Story summary error: the API is overloaded or had a server error")
		case .network:
			NSLocalizedString("Could not reach Anthropic. Check your internet connection.", comment: "Story summary error: network failure")
		case .refused:
			NSLocalizedString("Claude declined to summarize this story.", comment: "Story summary error: the model declined")
		case .truncated, .emptyResponse:
			NSLocalizedString("Claude did not return a complete summary.", comment: "Story summary error: the reply was empty or cut off")
		case .nothingToSummarize, .invalidRequest, .invalidResponse, .requestRejected:
			NSLocalizedString("Anthropic could not summarize this story.", comment: "Story summary error: the request was rejected or the response could not be read")
		}
	}
}
