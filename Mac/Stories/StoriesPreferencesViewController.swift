//
//  StoriesPreferencesViewController.swift
//  Wireloom
//
//  The Stories pane in Preferences: how long a story stays open to new
//  articles, how readily coverage gaps are flagged, a button that opens
//  the list of every feed's lean label, and the optional AI summaries
//  (Local, Claude or Disabled, and for Claude the API key and model). The
//  pane is built in code. The Claude rows are shown only while Claude is
//  chosen, so the pane changes height with the choice.
//

import AppKit
import SwiftUI
import RSCore
import StorySummarizer

final class StoriesPreferencesViewController: NSViewController {

	private let windowPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let sensitivityPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private let sensitivityExplanationLabel = StoriesPreferencesViewController.explanationLabel("")
	private let localSummariesButton = NSButton(radioButtonWithTitle: StorySummaryStrings.name(for: .local), target: nil, action: nil)
	private let claudeSummariesButton = NSButton(radioButtonWithTitle: StorySummaryStrings.name(for: .claude), target: nil, action: nil)
	private let disabledSummariesButton = NSButton(radioButtonWithTitle: StorySummaryStrings.name(for: .disabled), target: nil, action: nil)
	/// Why Local cannot be chosen. Its row is hidden while Local can be.
	private let localUnavailableLabel = StoriesPreferencesViewController.explanationLabel("")
	private let summariesNoticeLabel = StoriesPreferencesViewController.explanationLabel("")
	private var localUnavailableRow: NSGridRow?
	/// The API key, the model and the model's explanation: shown only with Claude.
	private var claudeRows = [NSGridRow]()
	private let apiKeyField = NSSecureTextField(frame: NSRect.zero)
	private let modelPopUpButton = NSPopUpButton(frame: NSRect.zero, pullsDown: false)
	private var feedLeanLabelsSheetController: NSViewController?
	private let showStoriesCheckbox = NSButton(checkboxWithTitle: NSLocalizedString("Show Stories", comment: "Setting that shows the Stories smart feed in the sidebar"), target: nil, action: nil)
	private let showCoverageGapsCheckbox = NSButton(checkboxWithTitle: NSLocalizedString("Show Coverage Gaps", comment: "Setting that shows the Coverage Gaps smart feed in the sidebar"), target: nil, action: nil)

	private static let margin: CGFloat = 20.0
	private static let explanationWidth: CGFloat = 320.0

	override func loadView() {
		let windowLabel = Self.rowLabel(NSLocalizedString("Group articles published within:", comment: "Stories preferences: label of the story grouping window popup"))
		let windowExplanationLabel = Self.explanationLabel(NSLocalizedString("Articles about the same event become one story when they are published within this time of each other.", comment: "Stories preferences: explains the story grouping window"))

		let sensitivityLabel = Self.rowLabel(NSLocalizedString("Coverage gap sensitivity:", comment: "Stories preferences: label of the coverage gap sensitivity popup"))

		let leanLabelsLabel = Self.rowLabel(NSLocalizedString("Lean labels:", comment: "Stories preferences: label of the button that opens the list of feed lean labels"))
		let leanLabelsButton = NSButton(title: NSLocalizedString("Label Feeds…", comment: "Stories preferences: button that opens the list of feed lean labels"), target: self, action: #selector(showFeedLeanLabels(_:)))
		let leanLabelsExplanationLabel = Self.explanationLabel(NSLocalizedString("See every feed’s lean label, confirm the ones Wireloom suggested, and change or clear any of them.", comment: "Stories preferences: explains the Label Feeds button"))

		windowPopUpButton.addItems(withTitles: StoryClusteringWindow.allCases.map { $0.name })
		windowPopUpButton.setAccessibilityLabel(windowLabel.stringValue)
		windowPopUpButton.target = self
		windowPopUpButton.action = #selector(clusteringWindowChanged(_:))

		sensitivityPopUpButton.addItems(withTitles: CoverageGapSensitivity.allCases.map { $0.name })
		sensitivityPopUpButton.setAccessibilityLabel(sensitivityLabel.stringValue)
		sensitivityPopUpButton.target = self
		sensitivityPopUpButton.action = #selector(sensitivityChanged(_:))

		let summariesLabel = Self.rowLabel(NSLocalizedString("Summaries:", comment: "Stories preferences: label of the choice of how AI story summaries are written"))
		let apiKeyLabel = Self.rowLabel(NSLocalizedString("Anthropic API key:", comment: "Stories preferences: label of the Anthropic API key field"))
		let modelLabel = Self.rowLabel(NSLocalizedString("Model:", comment: "Stories preferences: label of the Claude model popup for story summaries"))
		let modelExplanationLabel = Self.explanationLabel(StorySummaryStrings.modelExplanation)

		for button in [localSummariesButton, claudeSummariesButton, disabledSummariesButton] {
			button.target = self
			button.action = #selector(summaryChoiceChanged(_:))
		}

		apiKeyField.placeholderString = NSLocalizedString("Paste your API key", comment: "Stories preferences: placeholder in the Anthropic API key field")
		apiKeyField.cell?.sendsActionOnEndEditing = true
		apiKeyField.target = self
		apiKeyField.action = #selector(apiKeyChanged(_:))
		apiKeyField.translatesAutoresizingMaskIntoConstraints = false
		apiKeyField.widthAnchor.constraint(equalToConstant: Self.explanationWidth).isActive = true

		modelPopUpButton.addItems(withTitles: SummaryModel.allCases.map { $0.displayName })
		modelPopUpButton.target = self
		modelPopUpButton.action = #selector(modelChanged(_:))

		let gridView = NSGridView(views: [
			[windowLabel, windowPopUpButton],
			[NSGridCell.emptyContentView, windowExplanationLabel],
			[sensitivityLabel, sensitivityPopUpButton],
			[NSGridCell.emptyContentView, sensitivityExplanationLabel],
			[leanLabelsLabel, leanLabelsButton],
			[NSGridCell.emptyContentView, leanLabelsExplanationLabel],
			[summariesLabel, localSummariesButton],
			[NSGridCell.emptyContentView, localUnavailableLabel],
			[NSGridCell.emptyContentView, claudeSummariesButton],
			[NSGridCell.emptyContentView, disabledSummariesButton],
			[NSGridCell.emptyContentView, summariesNoticeLabel],
			[apiKeyLabel, apiKeyField],
			[modelLabel, modelPopUpButton],
			[NSGridCell.emptyContentView, modelExplanationLabel]
		])
		gridView.translatesAutoresizingMaskIntoConstraints = false
		gridView.columnSpacing = 8.0
		gridView.rowSpacing = 6.0
		gridView.rowAlignment = .firstBaseline
		gridView.column(at: 0).xPlacement = .trailing
		gridView.column(at: 1).xPlacement = .leading
		// More room above each setting than between a setting and its explanation.
		gridView.row(at: 2).topPadding = 12.0
		gridView.row(at: 4).topPadding = 12.0
		gridView.row(at: 6).topPadding = 12.0
		gridView.row(at: 11).topPadding = 6.0
		gridView.row(at: 12).topPadding = 6.0
		localUnavailableRow = gridView.row(at: 7)
		claudeRows = [gridView.row(at: 11), gridView.row(at: 12), gridView.row(at: 13)]

		// Show or hide the two smart feeds in the sidebar.
		let sidebarLabel = Self.rowLabel(NSLocalizedString("Sidebar:", comment: "Stories preferences: label of the checkboxes that show the Stories and Coverage Gaps smart feeds"))
		showStoriesCheckbox.target = self
		showStoriesCheckbox.action = #selector(showStoriesFeedChanged(_:))
		showCoverageGapsCheckbox.target = self
		showCoverageGapsCheckbox.action = #selector(showCoverageGapsFeedChanged(_:))
		let sidebarRow = gridView.addRow(with: [sidebarLabel, showStoriesCheckbox])
		sidebarRow.topPadding = 12.0
		_ = gridView.addRow(with: [NSGridCell.emptyContentView, showCoverageGapsCheckbox])

		let containerView = NSView()
		containerView.addSubview(gridView)
		NSLayoutConstraint.activate([
			gridView.topAnchor.constraint(equalTo: containerView.topAnchor, constant: Self.margin),
			gridView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -Self.margin),
			gridView.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
			gridView.leadingAnchor.constraint(greaterThanOrEqualTo: containerView.leadingAnchor, constant: Self.margin),
			gridView.trailingAnchor.constraint(lessThanOrEqualTo: containerView.trailingAnchor, constant: -Self.margin)
		])
		view = containerView
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		updateUI()
		view.sizeToFittingSize()
		NotificationCenter.default.addObserver(self, selector: #selector(storySummaryDidChange(_:)), name: .StorySummaryDidChange, object: nil)
	}

	override func viewWillAppear() {
		super.viewWillAppear()
		updateUI()
	}

	override func viewDidAppear() {
		super.viewDidAppear()
		// The choice may have changed while the pane was not showing.
		resizeToFitContent()
	}

	// MARK: - Notifications

	/// The summary settings can also change in the introduction.
	@objc func storySummaryDidChange(_ notification: Notification) {
		updateUI()
	}

	// MARK: - Actions

	@objc func clusteringWindowChanged(_ sender: Any?) {
		let windows = StoryClusteringWindow.allCases
		let selectedIndex = windowPopUpButton.indexOfSelectedItem
		guard windows.indices.contains(selectedIndex) else {
			return
		}
		StorySettings.clusteringWindow = windows[selectedIndex]
	}

	@objc func sensitivityChanged(_ sender: Any?) {
		let sensitivities = CoverageGapSensitivity.allCases
		let selectedIndex = sensitivityPopUpButton.indexOfSelectedItem
		guard sensitivities.indices.contains(selectedIndex) else {
			return
		}
		StorySettings.coverageGapSensitivity = sensitivities[selectedIndex]
		updateUI()
	}

	@objc func summaryChoiceChanged(_ sender: Any?) {
		guard let button = sender as? NSButton else {
			return
		}
		if button === localSummariesButton {
			StorySummarySettings.choice = .local
		} else if button === claudeSummariesButton {
			StorySummarySettings.choice = .claude
		} else if button === disabledSummariesButton {
			StorySummarySettings.choice = .disabled
		}
		updateUI()
	}

	@objc func apiKeyChanged(_ sender: Any?) {
		do {
			try StorySummaryAPIKey.set(apiKeyField.stringValue)
		} catch {
			presentError(error)
		}
	}

	@objc func modelChanged(_ sender: Any?) {
		let models = SummaryModel.allCases
		let selectedIndex = modelPopUpButton.indexOfSelectedItem
		guard models.indices.contains(selectedIndex) else {
			return
		}
		StorySummarySettings.model = models[selectedIndex]
	}

	@objc func showStoriesFeedChanged(_ sender: Any?) {
		StorySettings.showStoriesFeed = showStoriesCheckbox.state == .on
	}

	@objc func showCoverageGapsFeedChanged(_ sender: Any?) {
		StorySettings.showCoverageGapsFeed = showCoverageGapsCheckbox.state == .on
	}

	@objc func showFeedLeanLabels(_ sender: Any?) {
		guard feedLeanLabelsSheetController == nil else {
			return
		}
		let sheetView = FeedLeanLabelsSheetView(done: { [weak self] in
			self?.dismissFeedLeanLabels()
		})
		let hostingController = NSHostingController(rootView: sheetView)
		feedLeanLabelsSheetController = hostingController
		presentAsSheet(hostingController)
	}
}

private extension StoriesPreferencesViewController {

	static func rowLabel(_ text: String) -> NSTextField {
		let textField = NSTextField(labelWithString: text)
		textField.alignment = .right
		return textField
	}

	static func explanationLabel(_ text: String) -> NSTextField {
		let textField = NSTextField(wrappingLabelWithString: text)
		textField.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
		textField.textColor = NSColor.secondaryLabelColor
		textField.isSelectable = false
		textField.preferredMaxLayoutWidth = explanationWidth
		textField.translatesAutoresizingMaskIntoConstraints = false
		textField.widthAnchor.constraint(equalToConstant: explanationWidth).isActive = true
		return textField
	}

	func updateUI() {
		if let windowIndex = StoryClusteringWindow.allCases.firstIndex(of: StorySettings.clusteringWindow) {
			windowPopUpButton.selectItem(at: windowIndex)
		}
		let sensitivity = StorySettings.coverageGapSensitivity
		if let sensitivityIndex = CoverageGapSensitivity.allCases.firstIndex(of: sensitivity) {
			sensitivityPopUpButton.selectItem(at: sensitivityIndex)
		}
		sensitivityExplanationLabel.stringValue = sensitivity.explanation
		sensitivityPopUpButton.setAccessibilityHelp(sensitivity.explanation)
		showStoriesCheckbox.state = StorySettings.showStoriesFeed ? .on : .off
		showCoverageGapsCheckbox.state = StorySettings.showCoverageGapsFeed ? .on : .off

		let summaryChoice = StorySummarySettings.choice
		let unavailableReason = StorySummarySettings.onDeviceAvailability.unavailableReason
		localSummariesButton.state = summaryChoice == .local ? .on : .off
		claudeSummariesButton.state = summaryChoice == .claude ? .on : .off
		disabledSummariesButton.state = summaryChoice == .disabled ? .on : .off
		// Local stays in the list when it cannot be used, dimmed, with the reason under it.
		localSummariesButton.isEnabled = unavailableReason == nil
		localUnavailableLabel.stringValue = unavailableReason.map { StorySummaryStrings.text(for: $0) } ?? ""
		localUnavailableRow?.isHidden = unavailableReason == nil
		summariesNoticeLabel.stringValue = StorySummaryStrings.explanation(for: summaryChoice)
		for row in claudeRows {
			row.isHidden = summaryChoice != .claude
		}
		// Leave the key alone while it is being typed.
		if apiKeyField.currentEditor() == nil {
			apiKeyField.stringValue = StorySummaryAPIKey.current ?? ""
		}
		if let modelIndex = SummaryModel.allCases.firstIndex(of: StorySummarySettings.model) {
			modelPopUpButton.selectItem(at: modelIndex)
		}
		resizeToFitContent()
	}

	/// Makes the pane, and the Settings window when the pane is in it, as
	/// tall as the rows now showing. The window's top edge stays in place.
	func resizeToFitContent() {
		guard isViewLoaded else {
			return
		}
		let fittingHeight = view.fittingSize.height
		if let window = view.window, let contentView = window.contentView, view.superview === contentView {
			let heightChange = fittingHeight - contentView.frame.height
			if abs(heightChange) > 0.5 {
				var windowFrame = window.frame
				windowFrame.size.height += heightChange
				windowFrame.origin.y -= heightChange
				window.setFrame(windowFrame, display: true, animate: false)
			}
		}
		if abs(view.frame.height - fittingHeight) > 0.5 {
			view.setFrameSize(NSSize(width: view.frame.width, height: fittingHeight))
		}
	}

	func dismissFeedLeanLabels() {
		guard let feedLeanLabelsSheetController else {
			return
		}
		dismiss(feedLeanLabelsSheetController)
		self.feedLeanLabelsSheetController = nil
	}
}

// MARK: - FeedLeanLabelsSheetView

/// The shared Feed Lean Labels list, with a title and a Done button for the sheet.
/// Also shown from the introduction. See StoryIntroductionSheet.swift.
struct FeedLeanLabelsSheetView: View {

	let done: () -> Void

	var body: some View {
		VStack(spacing: 0.0) {
			Text("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label")
				.font(.headline)
				.padding(12.0)
			FeedLeanLabelsView()
			Divider()
			HStack {
				Spacer()
				Button {
					done()
				} label: {
					Text("Done", comment: "Done")
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 540.0, height: 480.0)
	}
}
