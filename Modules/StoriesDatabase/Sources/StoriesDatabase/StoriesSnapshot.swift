//
//  StoriesSnapshot.swift
//  StoriesDatabase
//

import Foundation
import StoryKit

/// Every story the processor knows about at one moment, with lookups by
/// story ID and by article. A value, so the app can read it on the main actor
/// while the processor keeps working.
public struct StoriesSnapshot: Sendable {

	/// Most recently active first: by newest member's date, then by story ID.
	public let stories: [Story]

	private let storyIndexesByID: [String: Int]
	private let storyIDsByArticle: [ArticleKey: String]

	public static let empty = StoriesSnapshot(stories: [])

	public init(stories: [Story]) {
		let sortedStories = stories.sorted { lhs, rhs in
			if lhs.endDate != rhs.endDate {
				return lhs.endDate > rhs.endDate
			}
			return lhs.id < rhs.id
		}

		var storyIndexesByID = [String: Int]()
		storyIndexesByID.reserveCapacity(sortedStories.count)
		var storyIDsByArticle = [ArticleKey: String]()
		for (index, story) in sortedStories.enumerated() {
			storyIndexesByID[story.id] = index
			for member in story.members {
				storyIDsByArticle[member.id] = story.id
			}
		}

		self.stories = sortedStories
		self.storyIndexesByID = storyIndexesByID
		self.storyIDsByArticle = storyIDsByArticle
	}

	public func story(withID storyID: String) -> Story? {
		guard let index = storyIndexesByID[storyID] else {
			return nil
		}
		return stories[index]
	}

	public func story(containing articleKey: ArticleKey) -> Story? {
		guard let storyID = storyIDsByArticle[articleKey] else {
			return nil
		}
		return story(withID: storyID)
	}

	/// Stories with articles from at least two sources.
	public var multiSourceStories: [Story] {
		stories.filter { $0.sourceCount > 1 }
	}

	/// The number of articles in all stories.
	public var articleCount: Int {
		storyIDsByArticle.count
	}
}
