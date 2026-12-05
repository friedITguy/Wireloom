//
//  TimelineCoverageLineView.swift
//  Wireloom
//
//  The extra line on a timeline row whose article belongs to a story with
//  two or more sources: the coverage bar, the source count and, for a
//  coverage gap, the flag.
//

import AppKit
import RSCore

final class TimelineCoverageLineView: NSView {

	var summary: CoverageSummary? {
		didSet {
			if summary != oldValue {
				updateContents()
			}
		}
	}

	var font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize) {
		didSet {
			if font != oldValue {
				updateFonts()
			}
		}
	}

	/// The cell sets this from the row's selection. NSTableCellView also
	/// passes its own background style to subviews that have this property.
	@objc var backgroundStyle: NSView.BackgroundStyle = .normal {
		didSet {
			countLabel.cell?.backgroundStyle = backgroundStyle
			flagLabel.cell?.backgroundStyle = backgroundStyle
			barView.isOnEmphasizedSelection = backgroundStyle == .emphasized
		}
	}

	private let barView = CoverageBarView()
	private let countLabel = TimelineCoverageLineView.label()
	private let flagLabel = TimelineCoverageLineView.label()

	private static let barHeight: CGFloat = 6.0
	private static let preferredBarWidth: CGFloat = 56.0
	private static let minimumBarWidth: CGFloat = 24.0
	private static let barMarginRight: CGFloat = 6.0
	private static let flagMarginLeft: CGFloat = 4.0

	/// The line's font: the size of the feed name, at regular weight.
	static func font(for appearance: TimelineCellAppearance) -> NSFont {
		NSFont.systemFont(ofSize: appearance.feedNameFont.pointSize)
	}

	/// The line's height: one line of text.
	static func height(font: NSFont) -> CGFloat {
		SingleLineTextFieldSizer.size(for: "Coverage", font: font).height
	}

	override init(frame frameRect: NSRect) {
		super.init(frame: frameRect)
		commonInit()
	}

	required init?(coder: NSCoder) {
		super.init(coder: coder)
		commonInit()
	}

	nonisolated override var isFlipped: Bool {
		return true
	}

	override func resizeSubviews(withOldSize oldSize: NSSize) {
		layoutContents()
	}
}

private extension TimelineCoverageLineView {

	static func label() -> NSTextField {
		let textField = NSTextField(labelWithString: "")
		textField.usesSingleLineMode = true
		textField.maximumNumberOfLines = 1
		textField.lineBreakMode = .byTruncatingTail
		textField.allowsDefaultTighteningForTruncation = false
		return textField
	}

	func commonInit() {
		countLabel.textColor = NSColor.secondaryLabelColor
		flagLabel.textColor = NSColor.labelColor
		addSubview(barView)
		addSubview(countLabel)
		addSubview(flagLabel)
		barView.setAccessibilityElement(true)
		barView.setAccessibilityRole(.image)
		// The bar's description already says the count and the flag, so VoiceOver skips the two labels.
		for label in [countLabel, flagLabel] {
			label.setAccessibilityElement(false)
			label.cell?.setAccessibilityElement(false)
		}
		updateFonts()
	}

	func updateFonts() {
		countLabel.font = font
		flagLabel.font = NSFont.systemFont(ofSize: font.pointSize, weight: .semibold)
		layoutContents()
	}

	func updateContents() {
		barView.segments = summary?.segments ?? []
		barView.setAccessibilityLabel(summary?.accessibilityDescription)
		// How the sources are spread is drawn with colour, so it is also there in words.
		toolTip = summary?.accessibilityDescription

		let flagText = summary?.gapFlagText ?? ""
		var countText = summary?.sourceCountText ?? ""
		if !flagText.isEmpty {
			countText += " ·"
		}
		countLabel.stringValue = countText
		flagLabel.stringValue = flagText
		flagLabel.isHidden = flagText.isEmpty
		layoutContents()
	}

	/// The bar gives up width before the text does.
	func layoutContents() {
		let availableWidth = bounds.width
		guard availableWidth > 0.0, bounds.height > 0.0 else {
			return
		}

		let countSize = SingleLineTextFieldSizer.size(for: countLabel.stringValue, font: font)
		var textWidth = countSize.width
		var flagWidth: CGFloat = 0.0
		if !flagLabel.isHidden, let flagFont = flagLabel.font {
			flagWidth = SingleLineTextFieldSizer.size(for: flagLabel.stringValue, font: flagFont).width
			textWidth += Self.flagMarginLeft + flagWidth
		}

		let widthLeftForBar = availableWidth - Self.barMarginRight - textWidth
		let barWidth = max(Self.minimumBarWidth, min(Self.preferredBarWidth, widthLeftForBar))
		let barOriginY = floor((bounds.height - Self.barHeight) / 2.0)
		barView.setFrameIfNotEqual(NSRect(x: 0.0, y: barOriginY, width: barWidth, height: Self.barHeight))

		var originX = barWidth + Self.barMarginRight
		let countWidth = max(0.0, min(countSize.width, availableWidth - originX))
		countLabel.setFrameIfNotEqual(NSRect(x: originX, y: 0.0, width: countWidth, height: bounds.height))

		originX += countWidth + Self.flagMarginLeft
		let remainingWidth = max(0.0, min(flagWidth, availableWidth - originX))
		flagLabel.setFrameIfNotEqual(NSRect(x: originX, y: 0.0, width: remainingWidth, height: bounds.height))
	}
}
