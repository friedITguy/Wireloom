//
//  SummaryModel.swift
//  StorySummarizer
//

import Foundation

/// The Claude models a summary can be made with, from least to most capable.
/// The raw value is the model ID the API takes, and is what gets stored.
public enum SummaryModel: String, CaseIterable, Sendable, Hashable, Codable {

	case haiku55 = "claude-haiku-5-5"
	case sonnet55 = "claude-sonnet-5-5"
	case opus55 = "claude-opus-5-5"
	case fable52 = "claude-fable-5-2"

	/// The model used until the user chooses another.
	public static let standard = SummaryModel.opus55

	/// The model's product name, which is not localized.
	public var displayName: String {
		switch self {
		case .haiku55:
			"Claude Haiku 5.5"
		case .sonnet55:
			"Claude Sonnet 5.5"
		case .opus55:
			"Claude Opus 5.5"
		case .fable52:
			"Claude Fable 5.2"
		}
	}

	/// Whether a request may ask the API to run a declined request again on
	/// another model. Claude Haiku 5.5 has no server-side fallback, and a
	/// request for one is refused.
	var supportsServerSideFallback: Bool {
		self != .haiku55
	}
}
