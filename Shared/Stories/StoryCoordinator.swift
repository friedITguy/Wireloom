//
//  StoryCoordinator.swift
//  Wireloom
//
//  Feeds downloaded articles to the story pipeline and answers questions
//  about stories on the main actor. Clustering itself runs in
//  StoriesDatabase's StoryProcessor actor, off the main actor.
//

import Foundation
import os
import RSCore
import Articles
import Account
import StoryKit
import StoriesDatabase

extension Notification.Name {
	/// Posted on the main actor when stories, or the lean labels their
	/// coverage depends on, change.
	static let StoriesDidChange = Notification.Name("StoriesDidChange")
}

/// Counts for the Debug menu.
struct StoryCounts: Sendable, Hashable {
	let storyCount: Int
	let multiSourceStoryCount: Int
	let coverageGapCount: Int
	let articleCount: Int
	let labelledSourceCount: Int
}

@MainActor final class StoryCoordinator {

	static let shared = StoryCoordinator()

	/// The axis coverage is measured on.
	let axis = LeanAxis.political5
	/// The coverage gap rule. `StorySettings.coverageGapSensitivity` sets it.
	var coverageGapDetector = CoverageGapDetector() {
		didSet {
			postStoriesDidChange()
		}
	}

	/// Every story the pipeline knows about, newest activity first.
	private(set) var snapshot = StoriesSnapshot.empty

	/// Goes up whenever stories, labels or the coverage gap rule change, so
	/// callers can tell whether what they cached is still current.
	private(set) var revision = 0

	private var isActive = false
	private var isStarting = false
	private var activeFlushCount = 0
	private var needsProcessorRestart = false
	private var processor: StoryProcessor?
	private let suggestions = SourceLeanSuggestions.bundled()
	private var pendingInputs = [ArticleKey: StoryArticleInput]()
	private var flushTask: Task<Void, Never>?
	private var isMaintenanceRunning = false
	private var lastMaintenanceDate: Date?
	private var cachedLabelsBySourceID: [String: LeanLabel]?
	private var cachedCoverageGapStories: (revision: Int, stories: [Story])?
	private var isStoriesDidChangePending = false

	private static let logger = Logger(subsystem: Logger.nnwSubsystem, category: "StoryCoordinator")
	private static let databaseFileName = "Stories.sqlite3"
	private static let backfillMetadataKey = "backfillDate"
	/// Articles arrive feed by feed during a refresh; they are clustered in batches.
	private static let batchDelay = Duration.seconds(2)
	private static let maintenanceInterval: TimeInterval = 60 * 60
	private static let articleFetchChunkSize = 500
	/// The backfill clusters at most this many articles, the newest, so a
	/// first launch with a very large library stays bounded.
	private static let maximumBackfillCount = 20_000
	/// The backfill hands articles to the processor in batches this size,
	/// oldest first, so stories appear while it runs.
	private static let backfillBatchSize = 2_000
	/// While fetching many articles, the articles databases' caches are
	/// emptied after this many articles (backfill) or chunks (maintenance).
	private static let backfillCachedArticleLimit = 5_000
	private static let cacheEmptyingChunkInterval = 10

	// MARK: - Starting

	func start() {
		guard !isActive else {
			assertionFailure("start called when already active")
			return
		}
		isActive = true
		coverageGapDetector = CoverageGapDetector(configuration: StorySettings.coverageGapSensitivity.configuration)

		// Unit tests host the app; keep the pipeline and its database out of them.
		guard !Platform.isRunningUnitTests else {
			return
		}

		let databasePath = AppConfig.dataFolder.appendingPathComponent(Self.databaseFileName).path
		let processor = makeProcessor(database: StoriesDatabase(databasePath: databasePath))
		self.processor = processor
		Self.logger.info("StoryCoordinator: starting with embedder \(StoryEmbedderChoice.current.rawValue, privacy: .public)")

		NotificationCenter.default.addObserver(self, selector: #selector(accountDidDownloadArticles(_:)), name: .AccountDidDownloadArticles, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountRefreshDidFinish(_:)), name: .AccountRefreshDidFinish, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(feedSettingDidChange(_:)), name: .feedSettingDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(childrenDidChange(_:)), name: .ChildrenDidChange, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidAddAccount, object: nil)
		NotificationCenter.default.addObserver(self, selector: #selector(accountsDidChange(_:)), name: .UserDidDeleteAccount, object: nil)

		suggestions?.applySuggestedLabels(to: allFeeds())

		isStarting = true
		Task {
			let restored = await processor.start()
			self.update(restored)
			await self.backfillIfNeeded(processor)
			self.isStarting = false
			await self.performMaintenance()
		}
	}

	// MARK: - Settings

	/// Call when `StorySettings.clusteringWindow` changes. Recent articles are
	/// regrouped with the new window as soon as the pipeline is idle.
	func clusteringWindowDidChange() {
		needsProcessorRestart = true
		restartProcessorIfIdle()
	}

	// MARK: - Stories

	func story(for article: Article) -> Story? {
		snapshot.story(containing: ArticleKey(accountID: article.accountID, articleID: article.articleID))
	}

	func story(withID storyID: String) -> Story? {
		snapshot.story(withID: storyID)
	}

	/// The stories database, once the pipeline has started. Story summaries
	/// are cached in it.
	var storiesDatabase: StoriesDatabase? {
		processor?.database
	}

	/// Stories with articles from at least two sources, newest activity first.
	var multiSourceStories: [Story] {
		snapshot.multiSourceStories
	}

	/// Multi-source stories that are coverage gaps under the current labels.
	/// Kept until `revision` changes, since the smart feeds ask several times per refresh.
	var coverageGapStories: [Story] {
		if let cachedCoverageGapStories, cachedCoverageGapStories.revision == revision {
			return cachedCoverageGapStories.stories
		}
		let labels = leanLabelsBySourceID()
		let stories = snapshot.multiSourceStories.filter { coverageGapDetector.coverageGap(in: $0, on: axis, labels: labels) != nil }
		cachedCoverageGapStories = (revision: revision, stories: stories)
		return stories
	}

	// MARK: - Coverage

	/// How the story's sources are spread across the axis, under the feeds' current labels.
	func coverage(for story: Story) -> CoverageDistribution {
		story.coverage(on: axis, labels: leanLabelsBySourceID())
	}

	/// The story's coverage gap, or nil when it is not one.
	func coverageGap(for story: Story) -> CoverageGap? {
		coverageGapDetector.coverageGap(in: coverage(for: story))
	}

	func isCoverageGap(_ story: Story) -> Bool {
		coverageGap(for: story) != nil
	}

	/// The lean label for a story member's `feedID` (its source ID).
	func leanLabel(forSourceID sourceID: String) -> LeanLabel? {
		leanLabelsBySourceID()[sourceID]
	}

	/// The source ID StoryKit sees for a feed: its URL. A feed subscribed in
	/// two accounts is one source, so it is never compared with itself.
	static func sourceID(for feed: Feed) -> String {
		feed.url
	}

	// MARK: - Debug

	func counts() -> StoryCounts {
		let labels = leanLabelsBySourceID()
		let multiSourceStories = snapshot.multiSourceStories
		let coverageGapCount = multiSourceStories.count(where: { coverageGapDetector.coverageGap(in: $0, on: axis, labels: labels) != nil })
		let labelledSourceCount = labels.values.count(where: { axis.contains($0) })
		return StoryCounts(storyCount: snapshot.stories.count, multiSourceStoryCount: multiSourceStories.count, coverageGapCount: coverageGapCount, articleCount: snapshot.articleCount, labelledSourceCount: labelledSourceCount)
	}

	// MARK: - Notifications

	@objc func accountDidDownloadArticles(_ note: Notification) {
		guard let account = note.object as? Account else {
			return
		}
		var articles = Set<Article>()
		if let newArticles = note.userInfo?[Account.UserInfoKey.newArticles] as? Set<Article> {
			articles.formUnion(newArticles)
		}
		// Updated articles are usually already in a story, and are then
		// ignored, but an update can bring an article into the window.
		if let updatedArticles = note.userInfo?[Account.UserInfoKey.updatedArticles] as? Set<Article> {
			articles.formUnion(updatedArticles)
		}
		enqueue(articles, account: account)
	}

	@objc func accountRefreshDidFinish(_ note: Notification) {
		if let lastMaintenanceDate, Date().timeIntervalSince(lastMaintenanceDate) < Self.maintenanceInterval {
			return
		}
		Task {
			await self.performMaintenance()
		}
	}

	@objc func feedSettingDidChange(_ note: Notification) {
		guard let feed = note.object as? Feed, let key = note.userInfo?[Feed.SettingUserInfoKey] as? Feed.SettingKey else {
			return
		}
		switch key {
		case .leanLabel:
			labelsDidChange()
		case .homePageURL:
			// The home page usually arrives with the first refresh, and names
			// the outlet better than the feed URL does.
			suggestions?.applySuggestedLabels(to: [feed])
		default:
			break
		}
	}

	@objc func childrenDidChange(_ note: Notification) {
		// Feeds were added or removed.
		suggestions?.applySuggestedLabels(to: allFeeds())
		labelsDidChange()
	}

	@objc func accountsDidChange(_ note: Notification) {
		labelsDidChange()
		// A deleted account's articles leave their stories.
		Task {
			await self.performMaintenance()
		}
	}
}

// MARK: - Private

private extension StoryCoordinator {

	func allFeeds() -> Set<Feed> {
		var feeds = Set<Feed>()
		for account in AccountManager.shared.activeAccounts {
			feeds.formUnion(account.flattenedFeeds())
		}
		return feeds
	}

	func input(for article: Article, account: Account) -> StoryArticleInput? {
		guard let feed = account.existingFeed(withFeedID: article.feedID) else {
			return nil
		}
		return StoryArticleInput(article: article, sourceID: Self.sourceID(for: feed))
	}

	/// A processor with the current embedder and the clustering window from settings.
	func makeProcessor(database: StoriesDatabase) -> StoryProcessor {
		let embedderChoice = StoryEmbedderChoice.current
		var configuration = embedderChoice.configuration
		configuration.window = StorySettings.clusteringWindow.timeInterval
		return StoryProcessor(database: database, configuration: configuration, embedder: embedderChoice.makeEmbedder())
	}

	/// Replaces the processor with one that uses the current settings, once
	/// nothing is using the old one. The stories database is kept: the new
	/// processor restores from it, and sorts stories into active and archived
	/// by the new window.
	func restartProcessorIfIdle() {
		guard needsProcessorRestart, let currentProcessor = processor, !isStarting, activeFlushCount == 0, !isMaintenanceRunning else {
			return
		}
		needsProcessorRestart = false

		let newProcessor = makeProcessor(database: currentProcessor.database)
		let isWindowLonger = newProcessor.configuration.window > currentProcessor.configuration.window
		processor = newProcessor
		Self.logger.info("StoryCoordinator: restarting with a window of \(newProcessor.configuration.window, privacy: .public) seconds")

		isStarting = true
		Task {
			let restored = await newProcessor.start()
			self.update(restored)
			if isWindowLonger {
				// Articles that were too old for the previous window can join stories now.
				await self.backfill(newProcessor)
			}
			self.isStarting = false
			await self.performMaintenance()
		}
	}

	func windowStart(now: Date = Date()) -> Date? {
		guard let processor else {
			return nil
		}
		return now.addingTimeInterval(-processor.configuration.window)
	}

	// MARK: Clustering

	func enqueue(_ articles: Set<Article>, account: Account) {
		guard let earliestDate = windowStart(), !articles.isEmpty else {
			return
		}
		for article in articles where article.logicalDatePublished >= earliestDate {
			if let articleInput = input(for: article, account: account) {
				pendingInputs[ArticleKey(accountID: article.accountID, articleID: article.articleID)] = articleInput
			}
		}
		scheduleFlush()
	}

	func scheduleFlush() {
		guard flushTask == nil, !pendingInputs.isEmpty else {
			return
		}
		flushTask = Task {
			try? await Task.sleep(for: Self.batchDelay)
			await self.flush()
		}
	}

	func flush() async {
		flushTask = nil
		guard let processor, !pendingInputs.isEmpty else {
			return
		}
		let inputs = Array(pendingInputs.values)
		pendingInputs.removeAll()

		activeFlushCount += 1
		let now = Date()
		let members = await StoryMemberFactory.members(for: inputs, now: now)
		let updated = await processor.add(members, now: now)
		update(updated)
		activeFlushCount -= 1
		restartProcessorIfIdle()
	}

	/// On the first launch with stories, clusters the articles already
	/// downloaded that are inside the window, so stories appear without
	/// waiting for new articles.
	func backfillIfNeeded(_ processor: StoryProcessor) async {
		guard await processor.database.metadataString(forKey: Self.backfillMetadataKey) == nil else {
			return
		}
		await backfill(processor)
	}

	/// Clusters the downloaded articles that are inside the window. Articles
	/// already in a story are ignored by the processor.
	func backfill(_ processor: StoryProcessor) async {
		let now = Date()
		let windowStart = now.addingTimeInterval(-processor.configuration.window)

		// Each feed's articles are converted as soon as they are fetched, so
		// only the short members are kept, not every article's full text. The
		// articles databases cache every article fetched, so that cache is
		// emptied as the backfill goes.
		var members = [StoryMember]()
		var articlesFetchedSinceCachesEmptied = 0
		for account in AccountManager.shared.activeAccounts {
			for feed in account.flattenedFeeds() {
				let sourceID = Self.sourceID(for: feed)
				let articles = await account.fetchArticlesAsync(.feed(feed))
				articlesFetchedSinceCachesEmptied += articles.count
				if articlesFetchedSinceCachesEmptied >= Self.backfillCachedArticleLimit {
					AccountManager.shared.emptyCaches()
					articlesFetchedSinceCachesEmptied = 0
				}
				let inputs = articles.filter { $0.logicalDatePublished >= windowStart }.map { StoryArticleInput(article: $0, sourceID: sourceID) }
				guard !inputs.isEmpty else {
					continue
				}
				let feedMembers = await StoryMemberFactory.members(for: inputs, now: now)
				members.append(contentsOf: feedMembers)
			}
		}
		AccountManager.shared.emptyCaches()

		members.sort { lhs, rhs in
			if lhs.date != rhs.date {
				return lhs.date < rhs.date
			}
			return lhs.id < rhs.id
		}
		if members.count > Self.maximumBackfillCount {
			members = Array(members.suffix(Self.maximumBackfillCount))
		}
		Self.logger.info("StoryCoordinator: backfilling \(members.count, privacy: .public) articles")

		for batch in members.chunked(into: Self.backfillBatchSize) {
			let updated = await processor.add(batch, now: now)
			update(updated)
		}
		await processor.database.setMetadataString(now.ISO8601Format(), forKey: Self.backfillMetadataKey)
	}

	// MARK: Maintenance

	/// Removes deleted articles from their stories, then archives stories
	/// that can no longer grow and deletes expired ones.
	func performMaintenance() async {
		guard let processor, !isMaintenanceRunning else {
			return
		}
		isMaintenanceRunning = true
		lastMaintenanceDate = Date()

		let missingArticleKeys = await articleKeysNoLongerAvailable(processor)
		if !missingArticleKeys.isEmpty {
			Self.logger.info("StoryCoordinator: removing \(missingArticleKeys.count, privacy: .public) articles that are gone")
			let updated = await processor.removeArticles(missingArticleKeys)
			update(updated)
		}
		let pruned = await processor.prune()
		update(pruned)

		isMaintenanceRunning = false
		restartProcessorIfIdle()
	}

	/// Tracked articles that were deleted, whose feed is no longer
	/// subscribed, or whose account is gone.
	func articleKeysNoLongerAvailable(_ processor: StoryProcessor) async -> Set<ArticleKey> {
		let trackedArticleKeys = await processor.trackedArticleKeys()
		var articleIDsByAccountID = [String: Set<String>]()
		for articleKey in trackedArticleKeys {
			articleIDsByAccountID[articleKey.accountID, default: []].insert(articleKey.articleID)
		}

		var missingArticleKeys = Set<ArticleKey>()
		for (accountID, articleIDs) in articleIDsByAccountID {
			guard let account = AccountManager.shared.existingAccount(accountID: accountID) else {
				for articleID in articleIDs {
					missingArticleKeys.insert(ArticleKey(accountID: accountID, articleID: articleID))
				}
				continue
			}

			var availableArticleIDs = Set<String>()
			for (chunkIndex, chunk) in Array(articleIDs).chunked(into: Self.articleFetchChunkSize).enumerated() {
				let articles = await account.fetchArticlesAsync(.articleIDs(Set(chunk)))
				for article in articles where account.existingFeed(withFeedID: article.feedID) != nil {
					availableArticleIDs.insert(article.articleID)
				}
				// The articles databases cache every article fetched, with its
				// full text, and this fetches every tracked article.
				if (chunkIndex + 1).isMultiple(of: Self.cacheEmptyingChunkInterval) {
					AccountManager.shared.emptyCaches()
				}
			}

			// Finding none of an account's articles while it still has feeds
			// is more likely a failed fetch than a mass deletion; try next time.
			if availableArticleIDs.isEmpty && !account.flattenedFeeds().isEmpty {
				continue
			}
			for articleID in articleIDs where !availableArticleIDs.contains(articleID) {
				missingArticleKeys.insert(ArticleKey(accountID: accountID, articleID: articleID))
			}
		}
		if !trackedArticleKeys.isEmpty {
			AccountManager.shared.emptyCaches()
		}
		return missingArticleKeys
	}

	// MARK: Snapshot and labels

	func update(_ newSnapshot: StoriesSnapshot) {
		snapshot = newSnapshot
		postStoriesDidChange()
	}

	func labelsDidChange() {
		cachedLabelsBySourceID = nil
		postStoriesDidChange()
	}

	/// Coalesces bursts, such as suggestions applied to every feed at launch, into one notification.
	func postStoriesDidChange() {
		revision += 1
		guard !isStoriesDidChangePending else {
			return
		}
		isStoriesDidChangePending = true
		Task {
			self.isStoriesDidChangePending = false
			NotificationCenter.default.post(name: .StoriesDidChange, object: self)
		}
	}

	/// Each source's label. When a source is in several accounts with
	/// different labels, a label the user chose wins over a suggestion.
	func leanLabelsBySourceID() -> [String: LeanLabel] {
		if let cachedLabelsBySourceID {
			return cachedLabelsBySourceID
		}
		var labels = [String: LeanLabel]()
		var userChosenSourceIDs = Set<String>()
		for feed in allFeeds() {
			guard let feedLabel = feed.leanLabel else {
				continue
			}
			let sourceID = Self.sourceID(for: feed)
			if userChosenSourceIDs.contains(sourceID) {
				continue
			}
			labels[sourceID] = LeanLabel(axisID: feedLabel.axisID, positionID: feedLabel.positionID)
			if feedLabel.source == .user {
				userChosenSourceIDs.insert(sourceID)
			}
		}
		cachedLabelsBySourceID = labels
		return labels
	}
}
