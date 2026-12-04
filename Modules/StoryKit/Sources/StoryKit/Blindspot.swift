//
//  Blindspot.swift
//  StoryKit
//

import Foundation

/// Tunable parameters of the blindspot rule.
public struct BlindspotConfiguration: Sendable, Hashable {

	/// A story needs at least this many labelled sources to be judged at all.
	public var minimumLabelledSources: Int

	/// The covering side's share of labelled sources must be at least this.
	/// The default of 0.6 means two of three, or three of five.
	public var minimumCoveringShare: Double

	public init(minimumLabelledSources: Int = 3, minimumCoveringShare: Double = 0.6) {
		self.minimumLabelledSources = minimumLabelledSources
		self.minimumCoveringShare = minimumCoveringShare
	}

	public static let standard = BlindspotConfiguration()
}

/// A story covered by one side and not at all by the other.
public struct Blindspot: Sendable, Hashable {

	/// The side with no coverage: `.left` or `.right`.
	public let missingSide: LeanSide
	/// The side that covers the story: `.right` or `.left`.
	public let coveringSide: LeanSide
	public let coveringSourceCount: Int
	public let labelledSourceCount: Int

	public var coveringShare: Double {
		labelledSourceCount > 0 ? Double(coveringSourceCount) / Double(labelledSourceCount) : 0
	}
}

/// Applies the blindspot rule: at least `minimumLabelledSources` labelled
/// sources, no source on one side (Left plus Lean Left, or Right plus Lean
/// Right), and the other side holding at least `minimumCoveringShare` of the
/// labelled sources. Center sources count toward the labelled total only.
public struct BlindspotDetector: Sendable {

	public let configuration: BlindspotConfiguration

	public init(configuration: BlindspotConfiguration = .standard) {
		self.configuration = configuration
	}

	public func blindspot(in coverage: CoverageDistribution) -> Blindspot? {
		let labelled = coverage.labelledCount
		guard labelled > 0, labelled >= configuration.minimumLabelledSources else {
			return nil
		}

		let leftCount = coverage.count(for: .left)
		let rightCount = coverage.count(for: .right)

		let missingSide: LeanSide
		let coveringSide: LeanSide
		let coveringCount: Int
		if leftCount == 0 && rightCount > 0 {
			missingSide = .left
			coveringSide = .right
			coveringCount = rightCount
		} else if rightCount == 0 && leftCount > 0 {
			missingSide = .right
			coveringSide = .left
			coveringCount = leftCount
		} else {
			return nil
		}

		let share = Double(coveringCount) / Double(labelled)
		guard share >= configuration.minimumCoveringShare else {
			return nil
		}
		return Blindspot(missingSide: missingSide, coveringSide: coveringSide, coveringSourceCount: coveringCount, labelledSourceCount: labelled)
	}

	public func blindspot(in story: Story, on axis: LeanAxis, labels: [String: LeanLabel]) -> Blindspot? {
		blindspot(in: story.coverage(on: axis, labels: labels))
	}
}
