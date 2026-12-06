//
//  SummaryProvider.swift
//  StorySummarizer
//

import Foundation

/// Who writes a summary. The raw value is what is stored with a summary.
public enum SummaryProvider: String, CaseIterable, Sendable, Hashable {

	/// Apple's on-device model. Nothing leaves the device.
	case onDevice = "apple-on-device"
	/// Claude, through the Anthropic API, with the user's own key.
	/// Summaries stored before providers were recorded were all Claude's,
	/// and the stories database reads them with this same identifier.
	case claude = "anthropic"
}

/// How the user wants summaries written. The raw value is what is stored
/// in the user's settings.
public enum SummaryProviderChoice: String, CaseIterable, Sendable, Hashable {

	/// On this device, with Apple's on-device model.
	case local
	/// With Claude, through the Anthropic API.
	case claude
	/// No summaries.
	case disabled

	/// The provider this choice asks for. Nil when summaries are off.
	public var provider: SummaryProvider? {
		switch self {
		case .local:
			.onDevice
		case .claude:
			.claude
		case .disabled:
			nil
		}
	}

	/// The choice in effect until the user makes one: on the device when
	/// its model can be used, otherwise Claude. Neither sends anything by
	/// itself: the on-device model never does, and Claude needs a key and
	/// a click on Summarize.
	public static func standard(isOnDeviceModelAvailable: Bool) -> SummaryProviderChoice {
		isOnDeviceModelAvailable ? .local : .claude
	}

	/// The choice in effect.
	///
	/// - Parameters:
	///   - storedChoice: The stored raw value of a choice the user made, if any.
	///   - legacyIsEnabled: The earlier on/off setting, if the user ever
	///     changed it. On becomes Claude and off becomes Disabled.
	///   - isOnDeviceModelAvailable: Whether the on-device model can be
	///     used now. It matters, and is worked out, only when the user has
	///     chosen nothing.
	public static func resolved(storedChoice: String?, legacyIsEnabled: Bool?, isOnDeviceModelAvailable: @autoclosure () -> Bool) -> SummaryProviderChoice {
		if let storedChoice, let choice = SummaryProviderChoice(rawValue: storedChoice) {
			return choice
		}
		if let legacyIsEnabled {
			return legacyIsEnabled ? .claude : .disabled
		}
		return standard(isOnDeviceModelAvailable: isOnDeviceModelAvailable())
	}
}
