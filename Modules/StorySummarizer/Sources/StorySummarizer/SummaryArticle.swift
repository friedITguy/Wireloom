//
//  SummaryArticle.swift
//  StorySummarizer
//

import Foundation
import StoryKit

/// Caps on what one summary request sends, so a large story costs little
/// and never comes near the model's context window.
public enum SummaryLimits {

	/// At most this many sources (one article each) go into a request.
	public static let maximumSources = 12
	/// Longer headlines are cut to this many characters.
	public static let maximumHeadlineLength = 300
	/// Longer excerpts are cut to this many characters.
	public static let maximumLeadTextLength = 1_200
	/// Headlines and excerpts together stay under this many characters;
	/// excerpts are shortened evenly to fit.
	public static let maximumTotalTextLength = 16_000
	/// Every excerpt keeps at least this many characters, even when that
	/// takes the total a little over `maximumTotalTextLength`.
	public static let minimumLeadTextLength = 200
	/// The most the model may write, thinking included.
	public static let maximumOutputTokens = 4_096
}

/// One article as a summary request sees it: its source, the source's lean
/// label, and its text.
public struct SummaryArticle: Sendable, Hashable {

	public let sourceName: String
	public let leanLabel: LeanLabel?
	public let headline: String
	public let leadText: String
	public let date: Date

	public init(sourceName: String, leanLabel: LeanLabel?, headline: String, leadText: String, date: Date) {
		self.sourceName = sourceName
		self.leanLabel = leanLabel
		self.headline = headline
		self.leadText = leadText
		self.date = date
	}

	/// The English name of the label's position, such as "Lean Left", as
	/// sent to the model. Nil when the source has no label, or a label on an
	/// axis or position that does not exist.
	public var leanName: String? {
		guard let leanLabel, let axis = LeanAxis.builtInAxis(withID: leanLabel.axisID) else {
			return nil
		}
		return axis.position(withID: leanLabel.positionID)?.name
	}
}

public extension SummaryArticle {

	/// The articles to summarize a story from: one per source (its earliest),
	/// in order of publication. When the story has more sources than `limit`,
	/// sources are taken in turn from each lean position (and from the
	/// unlabelled sources), so that every side the story has stays in.
	///
	/// `sourceNames` and `leanLabels` are keyed by a member's `feedID`. A
	/// source missing from `sourceNames` is named by its URL's host.
	static func articles(for story: Story, sourceNames: [String: String], leanLabels: [String: LeanLabel], limit: Int = SummaryLimits.maximumSources) -> [SummaryArticle] {
		guard limit > 0 else {
			return []
		}

		// Members are in date order, so the first member seen for a source is its earliest.
		var representatives = [StoryMember]()
		var seenSourceIDs = Set<String>()
		for member in story.members where !seenSourceIDs.contains(member.feedID) {
			seenSourceIDs.insert(member.feedID)
			representatives.append(member)
		}
		representatives.sort(by: isOrderedBefore)

		let chosen = representatives.count <= limit ? representatives : balancedSelection(of: representatives, leanLabels: leanLabels, limit: limit)

		return chosen.map { member in
			SummaryArticle(
				sourceName: sourceName(for: member, sourceNames: sourceNames),
				leanLabel: leanLabels[member.feedID],
				headline: member.title,
				leadText: member.leadText,
				date: member.date
			)
		}
	}
}

private extension SummaryArticle {

	static func isOrderedBefore(_ lhs: StoryMember, _ rhs: StoryMember) -> Bool {
		if lhs.date != rhs.date {
			return lhs.date < rhs.date
		}
		return lhs.id < rhs.id
	}

	/// Takes the earliest source of each lean group in turn until `limit` are
	/// taken, then puts them back in date order. `members` is in date order.
	static func balancedSelection(of members: [StoryMember], leanLabels: [String: LeanLabel], limit: Int) -> [StoryMember] {
		var groupKeys = [String]()
		var membersByGroupKey = [String: [StoryMember]]()
		for member in members {
			let groupKey = leanLabels[member.feedID].map { "\($0.axisID)/\($0.positionID)" } ?? ""
			if membersByGroupKey[groupKey] == nil {
				groupKeys.append(groupKey)
			}
			membersByGroupKey[groupKey, default: []].append(member)
		}

		var selection = [StoryMember]()
		var round = 0
		while selection.count < limit {
			var tookAny = false
			for groupKey in groupKeys {
				guard selection.count < limit, let groupMembers = membersByGroupKey[groupKey], round < groupMembers.count else {
					continue
				}
				selection.append(groupMembers[round])
				tookAny = true
			}
			if !tookAny {
				break
			}
			round += 1
		}
		return selection.sorted(by: isOrderedBefore)
	}

	static func sourceName(for member: StoryMember, sourceNames: [String: String]) -> String {
		if let name = sourceNames[member.feedID], !name.isEmpty {
			return name
		}
		return URL(string: member.feedID)?.host() ?? member.feedID
	}
}
