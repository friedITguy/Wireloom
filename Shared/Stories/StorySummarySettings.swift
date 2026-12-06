//
//  StorySummarySettings.swift
//  Wireloom
//
//  The story summary settings: how summaries are written (on this device,
//  with Claude, or not at all), which Claude model writes them, and the
//  user's Anthropic API key, which is kept in the keychain.
//

import Foundation
import Secrets
import StorySummarizer

extension Notification.Name {
	/// Posted on the main actor when a story summary, or a summary setting, changes.
	static let StorySummaryDidChange = Notification.Name("StorySummaryDidChange")
}

@MainActor enum StorySummarySettings {

	private static let choiceKey = "storySummaryProvider"
	/// The on/off switch this choice replaced. It is read, never written:
	/// on becomes Claude and off becomes Disabled, for whoever changed it.
	private static let legacyIsEnabledKey = "storySummariesEnabled"
	private static let modelKey = "storySummaryModel"

	/// How summaries are written. Until the user chooses, this is Local
	/// when the on-device model can be used and Claude when it cannot.
	/// Neither sends anything by itself: Local never does, and Claude does
	/// only with a stored key, when the user chooses Summarize.
	///
	/// Setting it stores the choice, even when it is the one already in effect.
	static var choice: SummaryProviderChoice {
		get {
			let defaults = UserDefaults.standard
			return SummaryProviderChoice.resolved(
				storedChoice: defaults.string(forKey: choiceKey),
				legacyIsEnabled: defaults.object(forKey: legacyIsEnabledKey) as? Bool,
				isOnDeviceModelAvailable: onDeviceAvailability.isAvailable
			)
		}
		set {
			let previousChoice = choice
			UserDefaults.standard.set(newValue.rawValue, forKey: choiceKey)
			if newValue != previousChoice {
				StorySummaryController.shared.settingsDidChange()
			}
		}
	}

	/// Whether Apple's on-device model can be used right now, and if not, why.
	static var onDeviceAvailability: OnDeviceModelAvailability {
		OnDeviceSummaryModel.availability
	}

	static var model: SummaryModel {
		get {
			UserDefaults.standard.string(forKey: modelKey).flatMap(SummaryModel.init(rawValue:)) ?? .standard
		}
		set {
			guard newValue != model else {
				return
			}
			UserDefaults.standard.set(newValue.rawValue, forKey: modelKey)
			StorySummaryController.shared.settingsDidChange()
		}
	}
}

/// The user's Anthropic API key. It is stored only in the keychain, through
/// `CredentialsManager`, and kept in memory once read. It is never written to
/// user defaults or files, and never logged.
@MainActor enum StorySummaryAPIKey {

	private static let server = "api.anthropic.com"
	private static let username = "Wireloom Story Summaries"
	private static var cachedKey: String?
	private static var hasReadKeychain = false

	/// The stored key, or nil when there is none.
	static var current: String? {
		if !hasReadKeychain {
			hasReadKeychain = true
			let credentials = try? CredentialsManager.retrieveCredentials(type: .basic, server: server, username: username)
			cachedKey = credentials?.secret
		}
		guard let cachedKey, !cachedKey.isEmpty else {
			return nil
		}
		return cachedKey
	}

	static var exists: Bool {
		current != nil
	}

	/// Stores `key`, or removes the stored key when `key` is blank.
	static func set(_ key: String) throws {
		let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
		guard trimmedKey != (current ?? "") else {
			return
		}
		if trimmedKey.isEmpty {
			try CredentialsManager.removeCredentials(type: .basic, server: server, username: username)
			cachedKey = nil
		} else {
			let credentials = Credentials(type: .basic, username: username, secret: trimmedKey)
			try CredentialsManager.storeCredentials(credentials, server: server)
			cachedKey = trimmedKey
		}
		StorySummaryController.shared.settingsDidChange()
	}
}

/// Text the summary settings and the summary introduction show on both platforms.
@MainActor enum StorySummaryStrings {

	/// The name of a choice, as the settings and the introduction show it.
	static func name(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			NSLocalizedString("Local", comment: "Story summaries: the choice that writes summaries on this device")
		case .claude:
			NSLocalizedString("Claude", comment: "Story summaries: the choice that writes summaries with Anthropic’s Claude")
		case .disabled:
			NSLocalizedString("Disabled", comment: "Story summaries: the choice that turns summaries off")
		}
	}

	/// What a choice means: where summaries are written and what, if anything, is sent.
	static func explanation(for choice: SummaryProviderChoice) -> String {
		switch choice {
		case .local:
			localNotice
		case .claude:
			claudeNotice
		case .disabled:
			disabledNotice
		}
	}

	static var localNotice: String {
		NSLocalizedString("Summaries are written on this device by Apple’s on-device model. Nothing is sent anywhere. Summaries are written by AI and can contain mistakes.", comment: "Story summaries: explains the Local choice")
	}

	/// What choosing Summarize sends with Claude, and to whom.
	static var claudeNotice: String {
		NSLocalizedString("Choosing Summarize in an article’s Coverage section sends that story’s headlines and article excerpts, with their source names and lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent until you choose Summarize. Summaries are written by AI and can contain mistakes.", comment: "Story summaries: explains the Claude choice")
	}

	static var disabledNotice: String {
		NSLocalizedString("Summaries are off.", comment: "Story summaries: explains the Disabled choice")
	}

	static var modelExplanation: String {
		NSLocalizedString("More capable models write better summaries and cost more for each one. Claude Haiku 5.5 costs the least; Claude Fable 5.2 costs the most.", comment: "Stories settings: explains the choice of Claude model for story summaries")
	}

	/// Why the Local choice cannot be used on this device right now.
	static func text(for reason: OnDeviceModelUnavailableReason) -> String {
		switch reason {
		case .deviceNotSupported:
			return NSLocalizedString("This device does not support Apple Intelligence.", comment: "Story summaries: why Local is unavailable: the device is not supported")
		case .systemTooOld:
			#if os(macOS)
			return NSLocalizedString("Local summaries need macOS 26 or later.", comment: "Story summaries: why Local is unavailable: the Mac’s system is too old")
			#else
			return NSLocalizedString("Local summaries need iOS 26 or later.", comment: "Story summaries: why Local is unavailable: the device’s system is too old")
			#endif
		case .appleIntelligenceOff:
			#if os(macOS)
			return NSLocalizedString("Apple Intelligence is turned off. Turn it on in System Settings.", comment: "Story summaries: why Local is unavailable on a Mac: Apple Intelligence is off")
			#else
			return NSLocalizedString("Apple Intelligence is turned off. Turn it on in Settings.", comment: "Story summaries: why Local is unavailable on an iPhone or iPad: Apple Intelligence is off")
			#endif
		case .modelNotReady:
			return NSLocalizedString("Apple’s on-device model is still downloading. Try again later.", comment: "Story summaries: why Local is unavailable: the model is not ready yet")
		case .other:
			return NSLocalizedString("Apple’s on-device model is not available right now.", comment: "Story summaries: why Local is unavailable: another reason")
		}
	}

	// MARK: Introduction

	static var introductionTitle: String {
		NSLocalizedString("AI Summaries", comment: "Title of the introduction screen where the user chooses how story summaries are written")
	}

	static var introductionText: String {
		NSLocalizedString("Wireloom can write a short summary of a story when you choose Summarize in an article’s Coverage section. Choose how summaries are written.", comment: "Story summaries introduction: the text above the choice")
	}

	/// Where the same settings are, named exactly.
	static var introductionSettingsNote: String {
		#if os(macOS)
		return NSLocalizedString("You can change these settings at any time in Wireloom > Settings > Stories.", comment: "Story summaries introduction on Mac: where the settings are")
		#else
		return NSLocalizedString("You can change these settings at any time in Settings > Stories.", comment: "Story summaries introduction on iOS: where the settings are")
		#endif
	}
}
