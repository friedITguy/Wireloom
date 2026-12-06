//
//  StorySummaryChoiceModel.swift
//  Wireloom
//
//  The state behind the SwiftUI controls that choose how story summaries
//  are written: Local, Claude or Disabled, and for Claude the API key and
//  the model. Used by the summary screen of the introduction on both
//  platforms and by the Stories settings on iOS. It reads and writes
//  `StorySummarySettings` and `StorySummaryAPIKey`, and follows changes
//  made elsewhere.
//

import Foundation
import Observation
import StorySummarizer

@MainActor @Observable final class StorySummaryChoiceModel {

	private(set) var choice = StorySummarySettings.choice
	private(set) var summaryModel = StorySummarySettings.model
	private(set) var onDeviceAvailability = StorySummarySettings.onDeviceAvailability
	/// The text of the API key field. It is stored by `saveAPIKey()`.
	var apiKey: String
	/// Set when the key could not be stored.
	var apiKeyErrorMessage: String?

	/// The key as last read from, or written to, the keychain.
	@ObservationIgnored private var storedAPIKey: String

	init() {
		let storedAPIKey = StorySummaryAPIKey.current ?? ""
		self.storedAPIKey = storedAPIKey
		self.apiKey = storedAPIKey
		NotificationCenter.default.addObserver(self, selector: #selector(handleStorySummaryDidChange(_:)), name: .StorySummaryDidChange, object: nil)
	}

	/// Why Local cannot be chosen right now. Nil when it can.
	var localUnavailableText: String? {
		onDeviceAvailability.unavailableReason.map { StorySummaryStrings.text(for: $0) }
	}

	/// Local can be chosen only while the on-device model can be used.
	func canChoose(_ option: SummaryProviderChoice) -> Bool {
		option != .local || onDeviceAvailability.isAvailable
	}

	// MARK: Actions

	/// Stores the user's choice. Does nothing for a choice that cannot be made.
	func choose(_ option: SummaryProviderChoice) {
		guard canChoose(option) else {
			return
		}
		choice = option
		StorySummarySettings.choice = option
	}

	/// Stores the choice now showing, so that it stays the user's choice
	/// even if the on-device model becomes available, or stops being so, later.
	func confirmChoice() {
		StorySummarySettings.choice = choice
	}

	func chooseModel(_ model: SummaryModel) {
		summaryModel = model
		StorySummarySettings.model = model
	}

	/// Stores the key in the keychain, or removes it when the field is
	/// empty. Does nothing when the field has not been edited.
	func saveAPIKey() {
		guard apiKey != storedAPIKey else {
			return
		}
		do {
			try StorySummaryAPIKey.set(apiKey)
			storedAPIKey = StorySummaryAPIKey.current ?? ""
		} catch {
			apiKeyErrorMessage = error.localizedDescription
		}
	}

	/// Reads the settings again. A key that is being edited is left alone.
	func update() {
		choice = StorySummarySettings.choice
		summaryModel = StorySummarySettings.model
		onDeviceAvailability = StorySummarySettings.onDeviceAvailability

		let currentAPIKey = StorySummaryAPIKey.current ?? ""
		if apiKey == storedAPIKey {
			apiKey = currentAPIKey
		}
		storedAPIKey = currentAPIKey
	}

	// MARK: Notifications

	@objc func handleStorySummaryDidChange(_ notification: Notification) {
		update()
	}
}
