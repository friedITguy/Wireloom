//
//  CoverageSummary.swift
//  Wireloom
//
//  What the interface shows about a story's coverage: the bar's segments,
//  the source count, the coverage gap flag and what VoiceOver says. Both
//  apps and the article view render from this, so the wording and the bar
//  are the same everywhere.
//

import Foundation
import CoreGraphics
import StoryKit

/// The side with no coverage in a coverage gap.
enum CoverageGapSide: String, Sendable, Hashable {
	case left
	case right

	/// The flag shown for the gap. The wording and capitalisation are fixed.
	var flagText: String {
		switch self {
		case .left:
			NSLocalizedString("Coverage Gap on the Left", comment: "Flag on a story that no source on the Left has covered")
		case .right:
			NSLocalizedString("Coverage Gap on the Right", comment: "Flag on a story that no source on the Right has covered")
		}
	}
}

/// One segment of the coverage bar.
struct CoverageBarSegment: Sendable, Hashable {

	enum Kind: Sendable, Hashable {
		/// Sources at one lean position. Drawn filled, in the position's colour.
		case position(LeanScalePosition)
		/// Sources with no label. Drawn hollow, at the right end.
		case unlabelled
	}

	let kind: Kind
	/// The number of sources. Always at least 1.
	let count: Int
}

struct CoverageSummary: Sendable, Hashable {

	/// Sources at each position. Positions with no sources are absent.
	let countsByPosition: [LeanScalePosition: Int]
	let unlabelledCount: Int
	/// The side that is missing, when the story is a coverage gap.
	let gapSide: CoverageGapSide?

	init(countsByPosition: [LeanScalePosition: Int], unlabelledCount: Int, gapSide: CoverageGapSide?) {
		self.countsByPosition = countsByPosition.filter { $0.value > 0 }
		self.unlabelledCount = max(0, unlabelledCount)
		self.gapSide = gapSide
	}

	// MARK: - Counts

	func count(for position: LeanScalePosition) -> Int {
		countsByPosition[position] ?? 0
	}

	func count(for side: CoverageSide) -> Int {
		var total = 0
		for (position, count) in countsByPosition where position.side == side {
			total += count
		}
		return total
	}

	var labelledCount: Int {
		countsByPosition.values.reduce(0, +)
	}

	var sourceCount: Int {
		labelledCount + unlabelledCount
	}

	// MARK: - Bar

	/// The bar's segments: one per position that has sources, in Left-to-Right
	/// order, then one for sources with no label.
	var segments: [CoverageBarSegment] {
		var barSegments = [CoverageBarSegment]()
		for position in LeanScalePosition.allCases {
			let positionCount = count(for: position)
			if positionCount > 0 {
				barSegments.append(CoverageBarSegment(kind: .position(position), count: positionCount))
			}
		}
		if unlabelledCount > 0 {
			barSegments.append(CoverageBarSegment(kind: .unlabelled, count: unlabelledCount))
		}
		return barSegments
	}

	// MARK: - Text

	/// "8 sources".
	var sourceCountText: String {
		Self.sourceCountText(sourceCount)
	}

	/// "Coverage Gap on the Right" or "Coverage Gap on the Left", or nil when the story is not a coverage gap.
	var gapFlagText: String? {
		gapSide?.flagText
	}

	/// "5 sources · Coverage Gap on the Right", or just "5 sources".
	var summaryText: String {
		guard let gapFlagText else {
			return sourceCountText
		}
		return sourceCountText + Self.separator + gapFlagText
	}

	/// What VoiceOver says for the bar and flag together, such as
	/// "8 sources: 3 Left, 2 Lean Left, 1 Center, 2 with no label. Coverage Gap on the Right."
	var accessibilityDescription: String {
		var parts = [String]()
		for position in LeanScalePosition.allCases {
			let positionCount = count(for: position)
			if positionCount > 0 {
				parts.append(Self.positionCountText(positionCount, position: position))
			}
		}
		if unlabelledCount > 0 {
			parts.append(Self.unlabelledCountText(unlabelledCount))
		}

		var description = sourceCountText
		if !parts.isEmpty {
			description += ": " + parts.joined(separator: ", ")
		}
		description += "."
		if let gapFlagText {
			description += " " + gapFlagText + "."
		}
		return description
	}

	static let separator = " · "

	static func sourceCountText(_ count: Int) -> String {
		let attributedString = AttributedString(localized: "^[\(count) source](inflect: true)", comment: "The number of sources covering a story, such as “8 sources”")
		return String(attributedString.characters)
	}

	/// "3 Lean Left".
	static func positionCountText(_ count: Int, position: LeanScalePosition) -> String {
		let format = NSLocalizedString("%lld %@", comment: "Accessibility: a number of sources and their lean position, such as “3 Lean Left”")
		return String.localizedStringWithFormat(format, count, position.name)
	}

	/// "2 with no label".
	static func unlabelledCountText(_ count: Int) -> String {
		let format = NSLocalizedString("%lld with no label", comment: "Accessibility: the number of a story’s sources that have no lean label")
		return String.localizedStringWithFormat(format, count)
	}
}

// MARK: - StoryKit

extension CoverageSummary {

	/// `gap` is the story's coverage gap under the current rule, or nil.
	init(distribution: CoverageDistribution, gap: CoverageGap?) {
		var countsByPosition = [LeanScalePosition: Int]()
		if distribution.axisID == LeanScalePosition.axisID {
			for position in LeanScalePosition.allCases {
				countsByPosition[position] = distribution.count(forPositionID: position.positionID)
			}
		}
		// Sources on an axis the interface does not draw count as unlabelled.
		let labelledCount = countsByPosition.values.reduce(0, +)
		let unlabelledCount = distribution.totalCount - labelledCount
		self.init(countsByPosition: countsByPosition, unlabelledCount: unlabelledCount, gapSide: Self.gapSide(for: gap))
	}

	private static func gapSide(for gap: CoverageGap?) -> CoverageGapSide? {
		guard let gap else {
			return nil
		}
		switch gap.missingSide {
		case .left:
			return .left
		case .right:
			return .right
		case .center:
			return nil
		}
	}
}

// MARK: - Bar Layout

/// Where the bar's segments go. Widths are proportional to the number of
/// sources, with a small gap between segments and a minimum width so a
/// single source among many stays visible.
struct CoverageBarLayout {

	static let segmentGap: CGFloat = 2.0
	static let minimumSegmentWidth: CGFloat = 4.0

	/// One rect per segment, left to right, filling `bounds`.
	static func segmentRects(for segments: [CoverageBarSegment], in bounds: CGRect) -> [CGRect] {
		guard !segments.isEmpty, bounds.width > 0.0 else {
			return []
		}

		let totalGap = segmentGap * CGFloat(segments.count - 1)
		let availableWidth = max(0.0, bounds.width - totalGap)
		let widths = segmentWidths(counts: segments.map(\.count), availableWidth: availableWidth)

		var rects = [CGRect]()
		var originX = bounds.minX
		for width in widths {
			rects.append(CGRect(x: originX, y: bounds.minY, width: width, height: bounds.height))
			originX += width + segmentGap
		}
		return rects
	}

	/// Proportional widths that add up to `availableWidth`. Segments that
	/// would be narrower than the minimum get the minimum, and the others
	/// share what is left.
	static func segmentWidths(counts: [Int], availableWidth: CGFloat) -> [CGFloat] {
		guard !counts.isEmpty else {
			return []
		}
		let minimumWidth = min(minimumSegmentWidth, availableWidth / CGFloat(counts.count))

		var widths = [CGFloat](repeating: 0.0, count: counts.count)
		var isAtMinimum = [Bool](repeating: false, count: counts.count)

		// Each pass fixes at least one more segment at the minimum, or finishes.
		for _ in 0..<counts.count {
			var flexibleCount = 0
			var fixedWidth: CGFloat = 0.0
			for (index, count) in counts.enumerated() {
				if isAtMinimum[index] {
					fixedWidth += minimumWidth
				} else {
					flexibleCount += max(0, count)
				}
			}
			let flexibleWidth = max(0.0, availableWidth - fixedWidth)

			var didFixSegment = false
			for (index, count) in counts.enumerated() where !isAtMinimum[index] {
				let width = flexibleCount > 0 ? flexibleWidth * CGFloat(max(0, count)) / CGFloat(flexibleCount) : 0.0
				if width < minimumWidth {
					isAtMinimum[index] = true
					didFixSegment = true
				} else {
					widths[index] = width
				}
			}
			if !didFixSegment {
				break
			}
		}

		for index in counts.indices where isAtMinimum[index] {
			widths[index] = minimumWidth
		}
		return widths
	}
}
