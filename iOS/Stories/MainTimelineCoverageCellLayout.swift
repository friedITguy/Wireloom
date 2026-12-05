//
//  MainTimelineCoverageCellLayout.swift
//  Wireloom
//
//  A timeline cell layout with the coverage line added directly under the
//  feed name and date. It starts from the standard layout (default or
//  accessibility) and moves everything below that line down.
//

import UIKit

struct MainTimelineCoverageCellLayout: MainTimelineCellLayout {

	static let coverageLineMarginTop: CGFloat = 3.0

	let height: CGFloat
	let unreadIndicatorRect: CGRect
	let starRect: CGRect
	let iconImageRect: CGRect
	let titleRect: CGRect
	let summaryRect: CGRect
	let feedNameRect: CGRect
	let dateRect: CGRect
	let thumbnailRect: CGRect
	let separatorRect: CGRect
	let coverageRect: CGRect

	init(standard: MainTimelineCellLayout, summary: CoverageSummary, isAccessibilityCategory: Bool) {
		// The line spans the text area. In the default layout the date ends at
		// the text area’s right edge; the accessibility layout has no thumbnail beside the text.
		let lineOriginX = standard.separatorRect.minX
		let lineMaxX = isAccessibilityCategory ? standard.separatorRect.maxX : standard.dateRect.maxX
		let lineWidth = max(0.0, lineMaxX - lineOriginX)
		let lineLayout = TimelineCoverageLineLayout(summary: summary, width: lineWidth, isAccessibilityCategory: isAccessibilityCategory)

		let insertionY = max(standard.feedNameRect.maxY, standard.dateRect.maxY)
		let addedHeight = lineLayout.height + Self.coverageLineMarginTop
		func movedDown(_ rect: CGRect) -> CGRect {
			guard rect.height > 0.0, rect.minY >= insertionY else {
				return rect
			}
			return rect.offsetBy(dx: 0.0, dy: addedHeight)
		}

		let coverageRect = CGRect(x: lineOriginX, y: insertionY + Self.coverageLineMarginTop, width: lineWidth, height: lineLayout.height)
		let titleRect = movedDown(standard.titleRect)
		let summaryRect = movedDown(standard.summaryRect)
		let thumbnailRect = movedDown(standard.thumbnailRect)

		var contentMaxY = coverageRect.maxY
		for rect in [titleRect, summaryRect, thumbnailRect] {
			contentMaxY = max(contentMaxY, rect.maxY)
		}

		self.height = max(standard.height, contentMaxY + MainTimelineDefaultCellLayout.cellPadding.bottom)
		self.unreadIndicatorRect = standard.unreadIndicatorRect
		self.starRect = standard.starRect
		self.iconImageRect = standard.iconImageRect
		self.titleRect = titleRect
		self.summaryRect = summaryRect
		self.feedNameRect = standard.feedNameRect
		self.dateRect = standard.dateRect
		self.thumbnailRect = thumbnailRect
		self.separatorRect = standard.separatorRect
		self.coverageRect = coverageRect
	}
}
