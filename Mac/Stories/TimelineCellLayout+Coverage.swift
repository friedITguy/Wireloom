//
//  TimelineCellLayout+Coverage.swift
//  Wireloom
//
//  Makes room in a timeline row for the coverage line, directly under the
//  feed name and date. Rows without coverage get the standard layout,
//  unchanged.
//

import AppKit

@MainActor extension TimelineCellLayout {

	static let coverageLineMarginTop: CGFloat = 3.0

	/// The layout for a cell. When `cellData` has coverage, the coverage line
	/// goes under the feed name and date, and everything below moves down.
	/// As with the standard layout, a `height` of zero means the height is calculated.
	static func layoutIncludingCoverageLine(width: CGFloat, height: CGFloat, cellData: TimelineCellData, appearance: TimelineCellAppearance) -> TimelineCellLayout {
		guard cellData.coverage != nil else {
			return TimelineCellLayout(width: width, height: height, cellData: cellData, appearance: appearance)
		}

		let lineHeight = TimelineCoverageLineView.height(font: TimelineCoverageLineView.font(for: appearance))
		let addedHeight = lineHeight + coverageLineMarginTop

		// When a thumbnail moves down with the text, the standard layout is made
		// for a cell shorter by the line’s height, so the thumbnail, which is
		// fitted to the cell’s height, still fits once it has moved.
		let isCalculatingHeight = height <= 0.1
		let thumbnailMovesDown = appearance.feedNameAndDateAboveTitle || appearance.showsLargeThumbnails
		var standardHeight = height
		if isCalculatingHeight {
			standardHeight = 0.0
		} else if thumbnailMovesDown {
			standardHeight = max(1.0, height - addedHeight)
		}
		let standard = TimelineCellLayout(width: width, height: standardHeight, cellData: cellData, appearance: appearance)

		let insertionY = max(standard.dateRect.maxY, standard.feedNameRect.maxY)
		func movedDown(_ rect: NSRect) -> NSRect {
			guard rect.height > 0.0, rect.minY >= insertionY else {
				return rect
			}
			return rect.offsetBy(dx: 0.0, dy: addedHeight)
		}

		let iconSpace = cellData.showIcon ? appearance.iconSize.width + appearance.iconMarginRight : 0.0
		let lineOriginX = appearance.cellPadding.left + appearance.unreadCircleDimension + appearance.unreadCircleMarginRight + iconSpace
		let lineWidth = max(0.0, standard.dateRect.maxX - lineOriginX)
		let coverageRect = NSRect(x: lineOriginX, y: insertionY + coverageLineMarginTop, width: lineWidth, height: lineHeight)

		let titleRect = movedDown(standard.titleRect)
		let summaryRect = movedDown(standard.summaryRect)
		let textRect = movedDown(standard.textRect)
		let thumbnailRect = movedDown(standard.thumbnailRect)

		var separatorRect = standard.separatorRect
		var layoutHeight = height
		if isCalculatingHeight {
			var contentMaxY = coverageRect.maxY
			for rect in [titleRect, summaryRect, textRect, thumbnailRect] {
				contentMaxY = max(contentMaxY, rect.maxY)
			}
			layoutHeight = max(standard.height, contentMaxY + standard.paddingBottom)
		} else {
			separatorRect.origin.y = height - 1.0
		}

		var layout = TimelineCellLayout(width: width, height: layoutHeight, feedNameRect: standard.feedNameRect, dateRect: standard.dateRect, titleRect: titleRect, numberOfLinesForTitle: standard.numberOfLinesForTitle, summaryRect: summaryRect, textRect: textRect, unreadIndicatorRect: standard.unreadIndicatorRect, starRect: standard.starRect, iconImageRect: standard.iconImageRect, thumbnailRect: thumbnailRect, separatorRect: separatorRect, paddingBottom: standard.paddingBottom)
		layout.coverageRect = coverageRect
		return layout
	}
}
