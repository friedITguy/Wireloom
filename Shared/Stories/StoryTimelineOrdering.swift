//
//  StoryTimelineOrdering.swift
//  Wireloom
//
//  The order of the Stories and Coverage Gaps timelines. Each row is a
//  story's lead article, its earliest, but a story matters most when
//  something new has been published about it. So when one of those smart
//  feeds is sorted by date, its rows are ordered by each story's latest
//  article rather than by the lead article's own date.
//
//  Every other timeline, and every other sort, is ordered as usual.
//

import Foundation
import Articles
import StoryKit

@MainActor enum StoryTimelineOrdering {

	/// The Mac timeline's order. `timelineObjects` are the sidebar items the timeline shows.
	static func sorted(_ articles: [Article], by parameters: ArticleSortParameters, timelineObjects: [AnyObject]?) -> [Article] {
		guard parameters.key == .date, let timelineObjects, timelineObjects.count == 1, SmartFeedsController.shared.isStoryFeed(timelineObjects[0]) else {
			return articles.sorted(by: parameters)
		}
		return sortedByLatestActivity(articles, direction: parameters.direction)
	}

	/// The iOS timeline's order. `timelineFeed` is the sidebar item the timeline shows.
	static func sorted(_ articles: [Article], direction: ComparisonResult, groupByFeed: Bool, timelineFeed: Any?) -> [Article] {
		guard !groupByFeed, SmartFeedsController.shared.isStoryFeed(timelineFeed) else {
			return articles.sortedByDate(direction, groupByFeed: groupByFeed)
		}
		return sortedByLatestActivity(articles, direction: direction)
	}

	/// Orders articles by the date of the newest article in each one's story.
	/// An article that is in no story is placed by its own date.
	static func sortedByLatestActivity(_ articles: [Article], direction: ComparisonResult) -> [Article] {
		let coordinator = StoryCoordinator.shared
		let datedArticles = articles.map { article in
			(article: article, date: coordinator.story(for: article)?.endDate ?? article.logicalDatePublished)
		}
		let sortedArticles = datedArticles.sorted { lhs, rhs in
			if lhs.date == rhs.date {
				return lhs.article.articleID < rhs.article.articleID
			}
			if direction == .orderedDescending {
				return lhs.date > rhs.date
			}
			return lhs.date < rhs.date
		}
		return sortedArticles.map(\.article)
	}
}
