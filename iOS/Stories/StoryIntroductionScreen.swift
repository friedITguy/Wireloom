//
//  StoryIntroductionScreen.swift
//  Wireloom
//
//  The introduction on iOS: a form sheet with the three topics, a link to
//  the Feed Lean Labels screen and a Done button. It is shown once, the
//  first time a scene becomes active, and can be opened again from
//  Settings > Stories.
//

import UIKit
import SwiftUI
import RSCore

struct StoryIntroductionScreen: View {

	@Environment(\.dismiss) private var dismiss

	var body: some View {
		NavigationStack {
			List {
				Section {
					ForEach(StoryIntroduction.topics) { topic in
						StoryIntroductionTopicView(topic: topic)
					}
				}
				Section {
					NavigationLink {
						FeedLeanLabelsView()
							.settingsAccentTint()
					} label: {
						Text("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label")
					}
				} footer: {
					Text("See every feed’s lean label, confirm the ones Wireloom suggested, and change or clear any of them.", comment: "Stories preferences: explains the Label Feeds button")
				}
			}
			.navigationTitle(Text(verbatim: StoryIntroduction.title))
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .confirmationAction) {
					Button {
						dismiss()
					} label: {
						Text("Done", comment: "Done")
					}
				}
			}
		}
		.settingsAccentTint()
	}
}

/// Shows the introduction once.
@MainActor final class StoryIntroductionPresenter {

	static let shared = StoryIntroductionPresenter()

	private var isObservingScenes = false

	/// Call at launch. Does nothing once the introduction has been shown.
	func start() {
		guard !isObservingScenes, !StoryIntroduction.wasShown, !Platform.isRunningUnitTests else {
			return
		}
		isObservingScenes = true
		NotificationCenter.default.addObserver(self, selector: #selector(sceneDidActivate(_:)), name: UIScene.didActivateNotification, object: nil)
	}

	/// Shows the introduction over `viewController`.
	static func present(from viewController: UIViewController) {
		let hostingController = UIHostingController(rootView: StoryIntroductionScreen())
		hostingController.modalPresentationStyle = .formSheet
		hostingController.preferredContentSize = UIViewController.formSheetSize
		viewController.present(hostingController, animated: true)
	}

	// MARK: - Notifications

	/// Presents on the first active scene that has nothing else presented.
	/// When something is in the way, the next activation tries again.
	@objc func sceneDidActivate(_ notification: Notification) {
		guard !StoryIntroduction.wasShown else {
			stopObservingScenes()
			return
		}
		guard let windowScene = notification.object as? UIWindowScene,
			  let window = windowScene.keyWindow ?? windowScene.windows.first,
			  let rootViewController = window.rootViewController,
			  rootViewController.presentedViewController == nil else {
			return
		}
		StoryIntroduction.wasShown = true
		stopObservingScenes()
		Self.present(from: rootViewController)
	}
}

private extension StoryIntroductionPresenter {

	func stopObservingScenes() {
		guard isObservingScenes else {
			return
		}
		isObservingScenes = false
		NotificationCenter.default.removeObserver(self, name: UIScene.didActivateNotification, object: nil)
	}
}
