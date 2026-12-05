//
//  SummaryFreshness.swift
//  StorySummarizer
//

import Foundation
import StoryKit

/// Whether a story has changed enough since its summary was made that the
/// summary should be made again.
public enum SummaryFreshness {

	/// True when a source has joined the story since the summary was made,
	/// or when fewer than half of the articles the story had then are still
	/// in it. More articles from sources the summary already covered do not
	/// count, and neither does a change of model.
	///
	/// `summarizedArticleKeys` is every member the story had when the
	/// summary was made, including any beyond the request's source limit.
	public static func storyHasChangedMaterially(_ story: Story, since summarizedArticleKeys: Set<ArticleKey>) -> Bool {
		let remainingMembers = story.members.filter { summarizedArticleKeys.contains($0.id) }
		let coveredSourceIDs = Set(remainingMembers.map(\.feedID))
		if !story.feedIDs.isSubset(of: coveredSourceIDs) {
			return true
		}
		return remainingMembers.count * 2 < summarizedArticleKeys.count
	}
}
