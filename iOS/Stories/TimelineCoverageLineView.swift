//
//  TimelineCoverageLineView.swift
//  Wireloom
//
//  The extra line on a timeline row whose article belongs to a story with
//  two or more sources: the coverage bar, the source count and, for a
//  coverage gap, the flag. At accessibility text sizes the bar, the count
//  and the flag each get their own line, and the text wraps.
//

import UIKit
import RSCore

/// Where the parts of the coverage line go, and how tall the line is.
@MainActor struct TimelineCoverageLineLayout {

	static let barHeight: CGFloat = 6.0
	static let preferredBarWidth: CGFloat = 56.0
	static let minimumBarWidth: CGFloat = 24.0
	static let barMarginRight: CGFloat = 6.0
	static let flagMarginLeft: CGFloat = 4.0

	static let accessibilityBarHeight: CGFloat = 10.0
	static let accessibilityBarWidth: CGFloat = 120.0
	static let accessibilityLineSpacing: CGFloat = 4.0

	static var countFont: UIFont {
		UIFont.preferredFont(forTextStyle: .footnote)
	}

	static var flagFont: UIFont {
		UIFont.systemFont(ofSize: countFont.pointSize, weight: .semibold)
	}

	let height: CGFloat
	let barRect: CGRect
	let countRect: CGRect
	let flagRect: CGRect

	/// The text of the count label: the count, and a separator when a flag follows on the same line.
	static func countText(for summary: CoverageSummary, isAccessibilityCategory: Bool) -> String {
		if summary.gapFlagText != nil && !isAccessibilityCategory {
			return summary.sourceCountText + " ·"
		}
		return summary.sourceCountText
	}

	init(summary: CoverageSummary, width: CGFloat, isAccessibilityCategory: Bool) {
		let countText = Self.countText(for: summary, isAccessibilityCategory: isAccessibilityCategory)
		let flagText = summary.gapFlagText

		if isAccessibilityCategory {
			let barWidth = min(width, Self.accessibilityBarWidth)
			let barRect = CGRect(x: 0.0, y: 0.0, width: barWidth, height: Self.accessibilityBarHeight)
			let countHeight = countText.height(withConstrainedWidth: width, font: Self.countFont)
			let countRect = CGRect(x: 0.0, y: barRect.maxY + Self.accessibilityLineSpacing, width: width, height: countHeight)
			var flagRect = CGRect.zero
			if let flagText {
				let flagHeight = flagText.height(withConstrainedWidth: width, font: Self.flagFont)
				flagRect = CGRect(x: 0.0, y: countRect.maxY, width: width, height: flagHeight)
			}
			self.barRect = barRect
			self.countRect = countRect
			self.flagRect = flagRect
			self.height = max(countRect.maxY, flagRect.maxY)
			return
		}

		let countSize = SingleLineUILabelSizer.size(for: countText, font: Self.countFont)
		var flagSize = CGSize.zero
		var textWidth = countSize.width
		if let flagText {
			flagSize = SingleLineUILabelSizer.size(for: flagText, font: Self.flagFont)
			textWidth += Self.flagMarginLeft + flagSize.width
		}
		let lineHeight = max(countSize.height, flagSize.height, Self.barHeight)

		// The bar gives up width before the text does.
		let widthLeftForBar = width - Self.barMarginRight - textWidth
		let barWidth = max(Self.minimumBarWidth, min(Self.preferredBarWidth, widthLeftForBar))
		self.barRect = CGRect(x: 0.0, y: floor((lineHeight - Self.barHeight) / 2.0), width: barWidth, height: Self.barHeight)

		var originX = barWidth + Self.barMarginRight
		let countWidth = max(0.0, min(countSize.width, width - originX))
		self.countRect = CGRect(x: originX, y: 0.0, width: countWidth, height: lineHeight)

		originX += countWidth + Self.flagMarginLeft
		let flagWidth = max(0.0, min(flagSize.width, width - originX))
		self.flagRect = flagText == nil ? CGRect.zero : CGRect(x: originX, y: 0.0, width: flagWidth, height: lineHeight)
		self.height = lineHeight
	}
}

final class TimelineCoverageLineView: UIView {

	/// Setting it always updates the fonts too, which follow the text size setting.
	var summary: CoverageSummary? {
		didSet {
			updateContents()
		}
	}

	/// True on a row selected with the accent colour, where the text is white.
	var isOnAccentSelection = false {
		didSet {
			if isOnAccentSelection != oldValue {
				updateColors()
			}
		}
	}

	private let barView = CoverageBarView()
	private let countLabel = NonIntrinsicLabel()
	private let flagLabel = NonIntrinsicLabel()

	override init(frame: CGRect) {
		super.init(frame: frame)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	override func layoutSubviews() {
		super.layoutSubviews()
		guard let summary, bounds.width > 0.0 else {
			return
		}
		let isAccessibilityCategory = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		let layout = TimelineCoverageLineLayout(summary: summary, width: bounds.width, isAccessibilityCategory: isAccessibilityCategory)
		barView.setFrameIfNotEqual(layout.barRect)
		countLabel.setFrameIfNotEqual(layout.countRect)
		flagLabel.setFrameIfNotEqual(layout.flagRect)
	}
}

private extension TimelineCoverageLineView {

	func commonInit() {
		isUserInteractionEnabled = false
		for label in [countLabel, flagLabel] {
			label.numberOfLines = 0
			label.lineBreakMode = .byTruncatingTail
			label.allowsDefaultTighteningForTruncation = false
			label.isAccessibilityElement = false
		}
		barView.isAccessibilityElement = false
		addSubview(barView)
		addSubview(countLabel)
		addSubview(flagLabel)
		updateColors()
	}

	func updateContents() {
		let isAccessibilityCategory = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
		barView.segments = summary?.segments ?? []
		countLabel.font = TimelineCoverageLineLayout.countFont
		flagLabel.font = TimelineCoverageLineLayout.flagFont
		if let summary {
			countLabel.text = TimelineCoverageLineLayout.countText(for: summary, isAccessibilityCategory: isAccessibilityCategory)
		} else {
			countLabel.text = nil
		}
		flagLabel.text = summary?.gapFlagText
		flagLabel.isHidden = summary?.gapFlagText == nil
		setNeedsLayout()
	}

	func updateColors() {
		countLabel.textColor = isOnAccentSelection ? UIColor.white : UIColor.secondaryLabel
		flagLabel.textColor = isOnAccentSelection ? UIColor.white : UIColor.label
		barView.isOnAccentSelection = isOnAccentSelection
	}
}
