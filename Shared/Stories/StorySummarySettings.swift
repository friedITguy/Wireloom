//
//  StorySummarySettings.swift
//  Wireloom
//
//  The story summary settings: whether summaries are on (off by default),
//  which Claude model writes them, and the user's Anthropic API key, which
//  is kept in the keychain.
//

import Foundation
import Secrets
import StorySummarizer

extension Notification.Name {
	/// Posted on the main actor when a story summary, or a summary setting, changes.
	static let StorySummaryDidChange = Notification.Name("StorySummaryDidChange")
}

@MainActor enum StorySummarySettings {

	private static let isEnabledKey = "storySummariesEnabled"
	private static let modelKey = "storySummaryModel"

	/// Off by default. While it is off, Wireloom sends nothing to Anthropic.
	static var isEnabled: Bool {
		get {
			UserDefaults.standard.bool(forKey: isEnabledKey)
		}
		set {
			guard newValue != isEnabled else {
				return
			}
			UserDefaults.standard.set(newValue, forKey: isEnabledKey)
			StorySummaryController.shared.settingsDidChange()
		}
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

/// Text the summary settings show on both platforms.
@MainActor enum StorySummaryStrings {

	/// What turning summaries on sends, and to whom.
	static var notice: String {
		NSLocalizedString("When this is on, choosing Summarize in an article’s Coverage section sends that story’s headlines and article excerpts, with their source names and lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent while this is off. Summaries are written by AI and can contain mistakes.", comment: "Stories settings: notice under the AI story summaries switch")
	}

	static var modelExplanation: String {
		NSLocalizedString("More capable models write better summaries and cost more for each one. Claude Haiku 5.5 costs the least; Claude Fable 5.2 costs the most.", comment: "Stories settings: explains the choice of Claude model for story summaries")
	}
}
