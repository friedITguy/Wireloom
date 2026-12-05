//
//  StoryIntroductionSheet.swift
//  Wireloom
//
//  The introduction on Mac: a sheet on the main window with the three
//  topics, a button that opens the Feed Lean Labels list, and Done. It is
//  shown once, at the first launch with stories, and can be opened again
//  from the Debug menu.
//

import AppKit
import SwiftUI
import RSCore

@MainActor enum StoryIntroductionSheet {

	/// Shows the introduction as a sheet on `window`. Returns false, and
	/// shows nothing, when the window already has a sheet.
	@discardableResult static func present(on window: NSWindow) -> Bool {
		guard window.attachedSheet == nil else {
			return false
		}

		let sheetView = StoryIntroductionSheetView(showFeedLeanLabels: { [weak window] in
			endSheet(of: window, returnCode: .continue)
		}, done: { [weak window] in
			endSheet(of: window, returnCode: .OK)
		})
		let sheetWindow = makeSheetWindow(rootView: sheetView)

		Task { @MainActor in
			let response = await window.beginSheet(sheetWindow)
			// The introduction is gone by now, so the list can take its place.
			if response == .continue {
				presentFeedLeanLabels(on: window)
			}
		}
		return true
	}

	/// Shows the Feed Lean Labels list as a sheet on `window`.
	static func presentFeedLeanLabels(on window: NSWindow) {
		guard window.attachedSheet == nil else {
			return
		}
		let sheetView = FeedLeanLabelsSheetView(done: { [weak window] in
			endSheet(of: window, returnCode: .OK)
		})
		window.beginSheet(makeSheetWindow(rootView: sheetView))
	}
}

private extension StoryIntroductionSheet {

	static func makeSheetWindow<Content: View>(rootView: Content) -> NSWindow {
		let hostingController = NSHostingController(rootView: rootView)
		let sheetWindow = NSWindow(contentViewController: hostingController)
		sheetWindow.styleMask = [.titled]
		sheetWindow.isReleasedWhenClosed = false
		sheetWindow.setContentSize(hostingController.view.fittingSize)
		return sheetWindow
	}

	static func endSheet(of window: NSWindow?, returnCode: NSApplication.ModalResponse) {
		guard let window, let sheetWindow = window.attachedSheet else {
			return
		}
		window.endSheet(sheetWindow, returnCode: returnCode)
	}
}

// MARK: - StoryIntroductionSheetView

struct StoryIntroductionSheetView: View {

	let showFeedLeanLabels: () -> Void
	let done: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			VStack(alignment: .leading, spacing: 16.0) {
				Text(verbatim: StoryIntroduction.title)
					.font(.title2)
					.bold()
					.accessibilityAddTraits(.isHeader)
				ForEach(StoryIntroduction.topics) { topic in
					StoryIntroductionTopicView(topic: topic)
				}
			}
			.padding(20.0)
			Divider()
			HStack {
				Button {
					showFeedLeanLabels()
				} label: {
					Text("Label Feeds…", comment: "Stories preferences: button that opens the list of feed lean labels")
				}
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
		.frame(width: 480.0)
		.onExitCommand {
			done()
		}
	}
}

// MARK: - AppDelegate

extension AppDelegate {

	/// Adds Show Introduction to the end of the Debug menu, and shows the
	/// introduction on `window` if it has never been shown.
	func prepareStoryIntroduction(window: NSWindow?) {
		if let debugMenu = debugMenuItem?.submenu {
			let item = NSMenuItem(title: "Show Introduction", action: #selector(showStoryIntroduction(_:)), keyEquivalent: "")
			item.target = self
			debugMenu.addItem(item)
		}

		guard !StoryIntroduction.wasShown, !Platform.isRunningUnitTests, let window else {
			return
		}
		// After launch has finished, when the main window is on screen.
		Task { @MainActor in
			if StoryIntroductionSheet.present(on: window) {
				StoryIntroduction.wasShown = true
			}
		}
	}

	@IBAction func showStoryIntroduction(_ sender: Any?) {
		let mainWindow = NSApplication.shared.windows.first { $0.windowController is MainWindowController }
		guard let mainWindow else {
			return
		}
		StoryIntroductionSheet.present(on: mainWindow)
	}
}
