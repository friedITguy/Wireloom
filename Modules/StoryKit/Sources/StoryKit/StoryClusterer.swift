//
//  StoryClusterer.swift
//  StoryKit
//

import Foundation

/// What a call to `StoryClusterer.add` or `removeArticles` changed.
public struct StoryChanges: Sendable, Hashable {

	/// Stories founded in this call, in order of creation.
	public internal(set) var createdStoryIDs = [String]()
	/// Existing stories that gained or lost members. Excludes created and removed stories.
	public internal(set) var updatedStoryIDs = [String]()
	/// Stories that lost their last member.
	public internal(set) var removedStoryIDs = [String]()
	/// For `add`: the story each newly added article was placed in.
	public internal(set) var storyIDsByArticle = [ArticleKey: String]()

	public var isEmpty: Bool {
		createdStoryIDs.isEmpty && updatedStoryIDs.isEmpty && removedStoryIDs.isEmpty
	}
}

/// Two stories that the merge pass combined. The absorbed story no longer exists.
public struct StoryMerge: Sendable, Hashable {

	public let survivingStoryID: String
	public let absorbedStoryID: String

	public init(survivingStoryID: String, absorbedStoryID: String) {
		self.survivingStoryID = survivingStoryID
		self.absorbedStoryID = absorbedStoryID
	}
}

/// Groups articles from different feeds into stories, incrementally.
///
/// - Only articles from different feeds, in compatible languages (equal, or
///   either unknown), whose dates are within `configuration.window` of each
///   other are compared.
/// - Similarity is `w * cosine + (1 - w) * entityOverlap`, where cosine is
///   over the embedder's comparable vectors of title plus lead text, entity
///   overlap is an IDF-weighted Jaccard index, and `w` is
///   `configuration.embeddingWeight`.
/// - `add` places each new article, oldest first, in the story holding its
///   most similar member if that similarity reaches `joinThreshold`, and
///   otherwise founds a new story.
/// - `mergeConvergedStories` then merges stories whose average similarity
///   reaches `mergeThreshold`. It only considers stories changed since the
///   previous merge pass.
///
/// Results are deterministic for the same sequence of calls. They can differ
/// when the same articles arrive in different batches, because the TF-IDF
/// corpus grows between batches.
///
/// A value type with no locking: own it from one actor or queue.
public struct StoryClusterer: Sendable {

	public let configuration: ClusteringConfiguration
	/// Active stories, in order of creation (restored stories first, oldest first).
	public private(set) var stories = [Story]()

	private var embedder: any TextEmbedder
	private let entityExtractor: any EntityExtractor
	private var featuresByArticle = [ArticleKey: MemberFeatures]()
	private var entityDocumentFrequency = [String: Int]()
	private var storyIDsToCheckForMerge = Set<String>()

	public init(configuration: ClusteringConfiguration = .standard, embedder: any TextEmbedder = TFIDFEmbedder(), entityExtractor: any EntityExtractor = HeuristicEntityExtractor()) {
		self.configuration = configuration
		self.embedder = embedder
		self.entityExtractor = entityExtractor
	}

	/// Rebuilds the engine from stored stories, for example after relaunch.
	///
	/// `features` are reused for articles whose stored embedder identifier
	/// matches `embedder.identifier`; everything else is recomputed from the
	/// members' text. An article that appears in more than one story is kept
	/// only in the first. Restored stories are ordered by start date, then ID,
	/// and are not considered by the next merge pass unless they change.
	public init(restoring storedStories: [Story], features: [ArticleKey: MemberFeatures] = [:], configuration: ClusteringConfiguration = .standard, embedder: any TextEmbedder = TFIDFEmbedder(), entityExtractor: any EntityExtractor = HeuristicEntityExtractor()) {
		self.init(configuration: configuration, embedder: embedder, entityExtractor: entityExtractor)

		let orderedStories = storedStories.sorted { lhs, rhs in
			if lhs.startDate != rhs.startDate {
				return lhs.startDate < rhs.startDate
			}
			return lhs.id < rhs.id
		}

		var seenStoryIDs = Set<String>()
		for storedStory in orderedStories {
			guard !seenStoryIDs.contains(storedStory.id) else {
				continue
			}
			let members = storedStory.members.filter { featuresByArticle[$0.id] == nil }
			guard let story = Story(id: storedStory.id, members: members) else {
				continue
			}
			for member in story.members {
				let storedFeatures = features[member.id]
				if let storedFeatures, storedFeatures.embedderIdentifier == self.embedder.identifier {
					register(storedFeatures, for: member.id)
				} else {
					register(computeFeatures(for: member), for: member.id)
				}
			}
			seenStoryIDs.insert(story.id)
			stories.append(story)
		}
	}

	// MARK: - Clustering

	/// Adds articles and places each in a story. Articles already in a story
	/// are ignored, as are repeated keys within `members`.
	@discardableResult
	public mutating func add(_ members: [StoryMember]) -> StoryChanges {
		var changes = StoryChanges()

		var seenKeys = Set<ArticleKey>()
		var newMembers = [StoryMember]()
		for member in members where featuresByArticle[member.id] == nil && !seenKeys.contains(member.id) {
			seenKeys.insert(member.id)
			newMembers.append(member)
		}
		guard !newMembers.isEmpty else {
			return changes
		}
		newMembers.sort(by: StoryMember.isOrderedBefore)

		// The whole batch enters the corpus first, so every article in it is
		// compared under the same weighting.
		for member in newMembers {
			register(computeFeatures(for: member), for: member.id)
		}
		let vectors = comparableVectors()

		var createdStoryIDs = Set<String>()
		var updatedStoryIDs = Set<String>()
		for member in newMembers {
			let storyID: String
			if let storyIndex = bestStoryIndex(for: member, vectors: vectors) {
				stories[storyIndex].insert(member)
				storyID = stories[storyIndex].id
				if !createdStoryIDs.contains(storyID) && !updatedStoryIDs.contains(storyID) {
					updatedStoryIDs.insert(storyID)
					changes.updatedStoryIDs.append(storyID)
				}
			} else {
				storyID = uniqueStoryID(for: member)
				stories.append(Story(id: storyID, founder: member))
				createdStoryIDs.insert(storyID)
				changes.createdStoryIDs.append(storyID)
			}
			changes.storyIDsByArticle[member.id] = storyID
			storyIDsToCheckForMerge.insert(storyID)
		}

		return changes
	}

	/// Merges stories that have converged. Repeatedly merges the most similar
	/// pair (the later-created story into the earlier one) until no pair
	/// reaches `mergeThreshold`.
	@discardableResult
	public mutating func mergeConvergedStories() -> [StoryMerge] {
		var merges = [StoryMerge]()
		guard !storyIDsToCheckForMerge.isEmpty else {
			return merges
		}
		let vectors = comparableVectors()

		while let pair = bestMergePair(vectors: vectors) {
			let absorbed = stories.remove(at: pair.laterIndex)
			stories[pair.earlierIndex].absorb(absorbed)
			let survivingStoryID = stories[pair.earlierIndex].id
			storyIDsToCheckForMerge.remove(absorbed.id)
			storyIDsToCheckForMerge.insert(survivingStoryID)
			merges.append(StoryMerge(survivingStoryID: survivingStoryID, absorbedStoryID: absorbed.id))
		}

		storyIDsToCheckForMerge.removeAll()
		return merges
	}

	// MARK: - Removing

	/// Removes stories whose newest member is older than `date`, and their
	/// articles, from the engine. Call it with `now - configuration.window`
	/// to keep the working set to stories that can still grow.
	@discardableResult
	public mutating func removeStories(endingBefore date: Date) -> [Story] {
		let removed = stories.filter { $0.endDate < date }
		guard !removed.isEmpty else {
			return removed
		}
		stories.removeAll { $0.endDate < date }
		for story in removed {
			for member in story.members {
				unregisterFeatures(for: member.id)
			}
			storyIDsToCheckForMerge.remove(story.id)
		}
		return removed
	}

	/// Removes articles, for example when they are deleted. A story that
	/// loses its last member is removed; a story that keeps some members
	/// keeps its ID.
	@discardableResult
	public mutating func removeArticles(_ articleKeys: Set<ArticleKey>) -> StoryChanges {
		var changes = StoryChanges()
		let keysToRemove = articleKeys.filter { featuresByArticle[$0] != nil }
		guard !keysToRemove.isEmpty else {
			return changes
		}

		var remainingStories = [Story]()
		for var story in stories {
			guard story.removeMembers(keysToRemove) else {
				remainingStories.append(story)
				continue
			}
			if story.members.isEmpty {
				changes.removedStoryIDs.append(story.id)
				storyIDsToCheckForMerge.remove(story.id)
			} else {
				changes.updatedStoryIDs.append(story.id)
				storyIDsToCheckForMerge.insert(story.id)
				remainingStories.append(story)
			}
		}
		stories = remainingStories

		for key in keysToRemove.sorted() {
			unregisterFeatures(for: key)
		}
		return changes
	}

	// MARK: - Lookup

	public func story(containing articleKey: ArticleKey) -> Story? {
		stories.first { $0.contains(articleKey) }
	}

	/// The features computed for an article, for storage alongside it.
	public func features(for articleKey: ArticleKey) -> MemberFeatures? {
		featuresByArticle[articleKey]
	}

	/// The similarity the engine uses for two articles it holds, or nil when
	/// either is unknown or the pair is not comparable (same feed, languages
	/// differ, or outside the window).
	public func similarity(between lhs: ArticleKey, and rhs: ArticleKey) -> Double? {
		guard let lhsMember = member(for: lhs), let rhsMember = member(for: rhs), areComparable(lhsMember, rhsMember) else {
			return nil
		}
		var vectors = [ArticleKey: TextVector]()
		for key in [lhs, rhs] {
			if let vector = featuresByArticle[key]?.vector {
				vectors[key] = embedder.comparableVector(for: vector)
			}
		}
		return similarity(lhsMember, rhsMember, vectors: vectors)
	}
}

// MARK: - Private

private extension StoryClusterer {

	struct MergePair {
		let earlierIndex: Int
		let laterIndex: Int
	}

	func computeFeatures(for member: StoryMember) -> MemberFeatures {
		let vector = embedder.vector(title: member.title, leadText: member.leadText, language: member.language)
		let entities = entityExtractor.entities(title: member.title, leadText: member.leadText, language: member.language)
		return MemberFeatures(embedderIdentifier: embedder.identifier, vector: vector, entities: Array(entities))
	}

	mutating func register(_ features: MemberFeatures, for articleKey: ArticleKey) {
		featuresByArticle[articleKey] = features
		if let vector = features.vector {
			embedder.addToCorpus(vector)
		}
		for entity in features.entities {
			entityDocumentFrequency[entity, default: 0] += 1
		}
	}

	mutating func unregisterFeatures(for articleKey: ArticleKey) {
		guard let features = featuresByArticle.removeValue(forKey: articleKey) else {
			return
		}
		if let vector = features.vector {
			embedder.removeFromCorpus(vector)
		}
		for entity in features.entities {
			let frequency = (entityDocumentFrequency[entity] ?? 0) - 1
			entityDocumentFrequency[entity] = frequency > 0 ? frequency : nil
		}
	}

	/// Comparable vectors for every article in the engine, under the current corpus.
	func comparableVectors() -> [ArticleKey: TextVector] {
		var vectors = [ArticleKey: TextVector]()
		vectors.reserveCapacity(featuresByArticle.count)
		for (key, features) in featuresByArticle {
			if let vector = features.vector {
				vectors[key] = embedder.comparableVector(for: vector)
			}
		}
		return vectors
	}

	func member(for articleKey: ArticleKey) -> StoryMember? {
		story(containing: articleKey)?.members.first { $0.id == articleKey }
	}

	func areComparable(_ lhs: StoryMember, _ rhs: StoryMember) -> Bool {
		guard lhs.feedID != rhs.feedID else {
			return false
		}
		guard abs(lhs.date.timeIntervalSince(rhs.date)) <= configuration.window else {
			return false
		}
		if let lhsLanguage = lhs.language, let rhsLanguage = rhs.language, lhsLanguage != rhsLanguage {
			return false
		}
		return true
	}

	func similarity(_ lhs: StoryMember, _ rhs: StoryMember, vectors: [ArticleKey: TextVector]) -> Double {
		var cosine = 0.0
		if let lhsVector = vectors[lhs.id], let rhsVector = vectors[rhs.id] {
			cosine = lhsVector.cosineSimilarity(to: rhsVector)
		}
		let lhsEntities = featuresByArticle[lhs.id]?.entities ?? []
		let rhsEntities = featuresByArticle[rhs.id]?.entities ?? []
		let entityOverlap = weightedEntityOverlap(lhsEntities, rhsEntities)
		let weight = configuration.clampedEmbeddingWeight
		return weight * cosine + (1 - weight) * entityOverlap
	}

	/// IDF-weighted Jaccard index of two sorted entity lists, so that rare
	/// shared names count for more than common ones.
	func weightedEntityOverlap(_ lhs: [String], _ rhs: [String]) -> Double {
		guard !lhs.isEmpty, !rhs.isEmpty else {
			return 0
		}
		var intersection = 0.0
		var union = 0.0
		var lhsIndex = 0
		var rhsIndex = 0
		while lhsIndex < lhs.count || rhsIndex < rhs.count {
			if lhsIndex < lhs.count && rhsIndex < rhs.count && lhs[lhsIndex] == rhs[rhsIndex] {
				let weight = entityWeight(lhs[lhsIndex])
				intersection += weight
				union += weight
				lhsIndex += 1
				rhsIndex += 1
			} else if rhsIndex >= rhs.count || (lhsIndex < lhs.count && lhs[lhsIndex] < rhs[rhsIndex]) {
				union += entityWeight(lhs[lhsIndex])
				lhsIndex += 1
			} else {
				union += entityWeight(rhs[rhsIndex])
				rhsIndex += 1
			}
		}
		guard union > 0 else {
			return 0
		}
		return intersection / union
	}

	func entityWeight(_ entity: String) -> Double {
		let documents = Double(featuresByArticle.count)
		let documentsWithEntity = Double(entityDocumentFrequency[entity] ?? 0)
		return log((1 + documents) / (1 + documentsWithEntity)) + 1
	}

	/// The index of the story holding the member most similar to `member`,
	/// if that similarity reaches the join threshold. Ties go to the earlier story.
	func bestStoryIndex(for member: StoryMember, vectors: [ArticleKey: TextVector]) -> Int? {
		var bestIndex: Int?
		var bestScore = -Double.infinity
		for (index, story) in stories.enumerated() {
			var storyScore: Double?
			for other in story.members where areComparable(member, other) {
				let score = similarity(member, other, vectors: vectors)
				storyScore = max(storyScore ?? score, score)
			}
			if let storyScore, storyScore > bestScore {
				bestIndex = index
				bestScore = storyScore
			}
		}
		guard let bestIndex, bestScore >= configuration.joinThreshold else {
			return nil
		}
		return bestIndex
	}

	/// Average similarity over comparable member pairs, or nil when no pair is comparable.
	func averageSimilarity(_ lhs: Story, _ rhs: Story, vectors: [ArticleKey: TextVector]) -> Double? {
		var total = 0.0
		var count = 0
		for lhsMember in lhs.members {
			for rhsMember in rhs.members where areComparable(lhsMember, rhsMember) {
				total += similarity(lhsMember, rhsMember, vectors: vectors)
				count += 1
			}
		}
		guard count > 0 else {
			return nil
		}
		return total / Double(count)
	}

	/// The most similar pair of stories at least one of which changed since
	/// the last merge pass, if it reaches the merge threshold. Ties go to the
	/// pair that comes first in story order.
	func bestMergePair(vectors: [ArticleKey: TextVector]) -> MergePair? {
		var bestPair: MergePair?
		var bestScore = -Double.infinity
		for earlierIndex in stories.indices {
			let earlier = stories[earlierIndex]
			let earlierNeedsCheck = storyIDsToCheckForMerge.contains(earlier.id)
			for laterIndex in (earlierIndex + 1)..<stories.count {
				let later = stories[laterIndex]
				guard earlierNeedsCheck || storyIDsToCheckForMerge.contains(later.id) else {
					continue
				}
				guard let score = averageSimilarity(earlier, later, vectors: vectors), score > bestScore else {
					continue
				}
				bestPair = MergePair(earlierIndex: earlierIndex, laterIndex: laterIndex)
				bestScore = score
			}
		}
		guard let bestPair, bestScore >= configuration.mergeThreshold else {
			return nil
		}
		return bestPair
	}

	/// Story IDs are derived from the founding article, so they are stable and
	/// deterministic. A suffix keeps them unique if a founder is removed and
	/// added again while its story still exists.
	func uniqueStoryID(for founder: StoryMember) -> String {
		let base = "\(founder.accountID)|\(founder.articleID)"
		let existingIDs = Set(stories.map(\.id))
		guard existingIDs.contains(base) else {
			return base
		}
		var suffix = 2
		while existingIDs.contains("\(base)|\(suffix)") {
			suffix += 1
		}
		return "\(base)|\(suffix)"
	}
}
