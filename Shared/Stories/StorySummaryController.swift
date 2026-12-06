//
//  StorySummaryController.swift
//  Wireloom
//
//  Optional AI summaries of stories, written on this device by Apple's
//  on-device model (Local) or by Claude with the user's own Anthropic API
//  key, as the user chose in the Stories settings. Summaries are cached in
//  the stories database, one per story, and a summary is made only when
//  the user chooses Summarize (or Summarize Again, or Try Again) in an
//  article's Coverage section. See `requestSummary(for:)`, the one place a
//  request starts: it sends to Anthropic only when the choice is Claude and
//  a key is stored, and it never turns a Local request into a Claude one.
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

	/// Who wrote a summary, for the line under it.
	enum Writer: Hashable, Sendable {
		/// Apple's on-device model, on this device.
		case onDevice
		/// Claude. The name is the model's product name, or its stored ID
		/// when this version does not know the model.
		case claude(modelName: String)
	}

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
	/// Who wrote the summary. Nil when there is no summary to show.
	let writer: Writer?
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

	/// What a request needs from its provider.
	fileprivate enum Job {
		case onDevice
		case claude(model: SummaryModel, apiKey: String)

		var provider: SummaryProvider {
			switch self {
			case .onDevice:
				.onDevice
			case .claude:
				.claude
			}
		}
	}

	private struct PendingRequest {
		let id: UUID
		let provider: SummaryProvider
		let task: Task<Void, Never>
	}

	private struct Failure {
		let error: StorySummaryError
		/// The provider that was asked, which decides the message's wording.
		let provider: SummaryProvider
	}

	/// What the database holds, by story ID, once read.
	private var storedSummaries = [String: StoredSummary]()
	private var storyIDsBeingRead = Set<String>()
	private var pendingRequests = [String: PendingRequest]()
	private var failures = [String: Failure]()
	private var isChangeNotificationPending = false
	/// Made on first use, so nothing network-related exists until a request is sent to Anthropic.
	private lazy var claudeSummarizer = StorySummarizer()
	/// Uses only the model on this device. It has no network client.
	private lazy var onDeviceSummarizer = StorySummarizer.onDevice()

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "StorySummaryController")

	// MARK: - Coverage section

	/// The summary block for a story's Coverage section. Nil when summaries
	/// are disabled, and while the story's stored summary is still being read.
	/// Reads only the local database; never sends a request.
	func block(for story: Story) -> StorySummaryBlock? {
		guard StorySummarySettings.choice != .disabled else {
			return nil
		}
		let storyID = story.id
		guard let storedSummary = storedSummaries[storyID] else {
			readStoredSummary(forStoryID: storyID)
			return nil
		}

		var paragraphs = [String]()
		var writer: StorySummaryBlock.Writer?
		var isOutOfDate = false
		if case .summarized(let record) = storedSummary {
			paragraphs = Self.paragraphs(of: record.summary)
			writer = Self.writer(of: record)
			isOutOfDate = SummaryFreshness.storyHasChangedMaterially(story, since: record.articleKeys)
		}

		let status: StorySummaryBlock.Status
		if pendingRequests[storyID] != nil {
			status = .summarizing
		} else if let failure = failures[storyID] {
			status = .failed(message: Self.message(for: failure.error, provider: failure.provider))
		} else if paragraphs.isEmpty {
			status = .notSummarized
		} else {
			status = .summarized
		}
		return StorySummaryBlock(storyID: storyID, status: status, paragraphs: paragraphs, writer: writer, isOutOfDate: isOutOfDate)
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

	/// Call when the choice of Local, Claude or Disabled changes, the model
	/// changes, or the API key is stored or removed. Requests under way for
	/// a provider that is no longer the user's choice are cancelled, and so
	/// are requests to Anthropic once the key is gone.
	func settingsDidChange() {
		let chosenProvider = StorySummarySettings.choice.provider
		for (storyID, pendingRequest) in pendingRequests {
			if pendingRequest.provider != chosenProvider || (pendingRequest.provider == .claude && !StorySummaryAPIKey.exists) {
				pendingRequest.task.cancel()
				pendingRequests[storyID] = nil
			}
		}
		failures.removeAll()
		postSummaryDidChange()
	}
}

// MARK: - Private

private extension StorySummaryController {

	/// The only place a summary request starts, reached only from
	/// `summarizeStory(withID:)`, that is, from a link the user clicked.
	///
	/// Something is sent to Anthropic only in the `.claude` case below: the
	/// user's choice is Claude right now and a key is stored. With Local,
	/// the summary is made on the device or, when the on-device model
	/// cannot be used, not at all: the block says why, and nothing falls
	/// back to Claude.
	func requestSummary(for story: Story) {
		let job: Job
		switch StorySummarySettings.choice {
		case .disabled:
			return
		case .local:
			if let reason = StorySummarySettings.onDeviceAvailability.unavailableReason {
				failures[story.id] = Failure(error: .onDeviceModelUnavailable(reason), provider: .onDevice)
				postSummaryDidChange()
				return
			}
			job = .onDevice
		case .claude:
			guard let apiKey = StorySummaryAPIKey.current else {
				failures[story.id] = Failure(error: .noAPIKey, provider: .claude)
				postSummaryDidChange()
				return
			}
			job = .claude(model: StorySummarySettings.model, apiKey: apiKey)
		}
		guard pendingRequests[story.id] == nil else {
			return
		}

		let storyID = story.id
		let articles = summaryArticles(for: story, provider: job.provider)
		let articleKeys = Set(story.members.map(\.id))
		let requestID = UUID()
		let task = Task {
			await self.performRequest(requestID: requestID, storyID: storyID, articles: articles, articleKeys: articleKeys, job: job)
		}
		pendingRequests[storyID] = PendingRequest(id: requestID, provider: job.provider, task: task)
		failures[storyID] = nil
		postSummaryDidChange()
	}

	func performRequest(requestID: UUID, storyID: String, articles: [SummaryArticle], articleKeys: Set<ArticleKey>, job: Job) async {
		let provider = job.provider
		var record: StorySummaryRecord?
		var failure: Failure?
		do {
			let summary: String
			let modelIdentifier: String
			switch job {
			case .onDevice:
				// On this device. No network client is involved.
				summary = try await onDeviceSummarizer.summarizeOnDevice(articles)
				modelIdentifier = OnDeviceSummaryModel.modelIdentifier
			case .claude(let model, let apiKey):
				// The one call that sends anything to Anthropic.
				summary = try await claudeSummarizer.summarize(articles, model: model, apiKey: apiKey)
				modelIdentifier = model.rawValue
			}
			record = StorySummaryRecord(storyID: storyID, articleKeys: articleKeys, providerIdentifier: provider.rawValue, modelIdentifier: modelIdentifier, summary: summary, dateCreated: Date())
		} catch is CancellationError {
			// The choice changed, or the key was removed, while this was under way.
		} catch let error as StorySummaryError {
			// The error's case only: never the key or a request or response body.
			Self.logger.info("StorySummaryController: a summary request failed: \(String(describing: error), privacy: .public)")
			failure = Failure(error: error, provider: provider)
		} catch {
			Self.logger.info("StorySummaryController: a summary request failed with an unexpected error")
			failure = Failure(error: provider == .onDevice ? .onDeviceFailure : .network, provider: provider)
		}

		// A request that was cancelled, or replaced by a newer one, changes nothing.
		guard pendingRequests[storyID]?.id == requestID else {
			return
		}
		pendingRequests[storyID] = nil
		failures[storyID] = failure
		if let record, StorySummarySettings.choice.provider == provider {
			storedSummaries[storyID] = .summarized(record)
			if let database = StoryCoordinator.shared.storiesDatabase {
				await database.saveSummary(record)
			}
		}
		postSummaryDidChange()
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

	/// One article per source, with the source's name and lean label, at
	/// most as many as the provider's limits allow, keeping every side.
	func summaryArticles(for story: Story, provider: SummaryProvider) -> [SummaryArticle] {
		let limits: SummaryLimits = provider == .onDevice ? .onDevice : .claude
		let coordinator = StoryCoordinator.shared
		var sourceNames = [String: String]()
		var leanLabels = [String: LeanLabel]()
		for member in story.members where sourceNames[member.feedID] == nil {
			sourceNames[member.feedID] = Self.sourceName(for: member) ?? ""
			if let leanLabel = coordinator.leanLabel(forSourceID: member.feedID) {
				leanLabels[member.feedID] = leanLabel
			}
		}
		return SummaryArticle.articles(for: story, sourceNames: sourceNames, leanLabels: leanLabels, limit: limits.maximumSources)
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

	/// Who wrote a stored summary, from its provider and model identifiers.
	static func writer(of record: StorySummaryRecord) -> StorySummaryBlock.Writer {
		if SummaryProvider(rawValue: record.providerIdentifier) == .onDevice {
			return .onDevice
		}
		return .claude(modelName: SummaryModel(rawValue: record.modelIdentifier)?.displayName ?? record.modelIdentifier)
	}

	/// The message for a failed request. `provider` is the one that was
	/// asked, so that a message never names a service that was not used.
	static func message(for error: StorySummaryError, provider: SummaryProvider) -> String {
		switch provider {
		case .onDevice:
			onDeviceMessage(for: error)
		case .claude:
			claudeMessage(for: error)
		}
	}

	static func onDeviceMessage(for error: StorySummaryError) -> String {
		switch error {
		case .onDeviceModelUnavailable(let reason):
			let format = NSLocalizedString("Wireloom could not summarize on this device. %@", comment: "Story summary error with Local chosen: the on-device model cannot be used; %@ is the reason, a full sentence")
			return String.localizedStringWithFormat(format, StorySummaryStrings.text(for: reason))
		case .contextWindowExceeded:
			return NSLocalizedString("This story is too long for the on-device model to summarize.", comment: "Story summary error: the story does not fit the on-device model")
		case .unsupportedLanguage:
			return NSLocalizedString("The on-device model does not support this story’s language.", comment: "Story summary error: the on-device model does not support the language")
		case .refused:
			return NSLocalizedString("The on-device model declined to summarize this story.", comment: "Story summary error: the on-device model declined")
		case .rateLimited, .overloaded:
			return NSLocalizedString("The on-device model is busy. Try again in a minute.", comment: "Story summary error: the on-device model is busy")
		case .truncated, .emptyResponse:
			return NSLocalizedString("The on-device model did not return a complete summary.", comment: "Story summary error: the on-device model’s reply was empty or cut off")
		case .onDeviceFailure, .nothingToSummarize, .invalidRequest, .invalidResponse, .requestRejected, .noAPIKey, .invalidAPIKey, .billing, .permissionDenied, .modelUnavailable, .serverError, .network:
			return NSLocalizedString("The on-device model could not summarize this story.", comment: "Story summary error: another failure of the on-device model")
		}
	}

	static func claudeMessage(for error: StorySummaryError) -> String {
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
		case .nothingToSummarize, .invalidRequest, .invalidResponse, .requestRejected, .onDeviceModelUnavailable, .contextWindowExceeded, .unsupportedLanguage, .onDeviceFailure:
			NSLocalizedString("Anthropic could not summarize this story.", comment: "Story summary error: the request was rejected or the response could not be read")
		}
	}
}
