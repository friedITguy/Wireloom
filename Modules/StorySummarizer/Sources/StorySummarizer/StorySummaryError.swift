//
//  StorySummaryError.swift
//  StorySummarizer
//

import Foundation

/// Why a summary could not be made, by Claude or by the on-device model.
/// The app turns these into messages; none of them carries the API key or
/// a request or response body.
public enum StorySummaryError: Error, Sendable, Hashable {

	/// No API key is stored. Nothing was sent.
	case noAPIKey
	/// The story has no articles to summarize. Nothing was sent.
	case nothingToSummarize
	/// The request could not be built. Nothing was sent.
	case invalidRequest

	/// 401: the API key was not accepted.
	case invalidAPIKey
	/// 402: a billing problem with the user's Anthropic account.
	case billing
	/// 403: the key may not do this.
	case permissionDenied
	/// 404: the model does not exist or the account cannot use it.
	case modelUnavailable
	/// 429: too many requests. `retryAfter` is in seconds, when the API said.
	case rateLimited(retryAfter: TimeInterval?)
	/// 529, or an `overloaded_error`: the API is busy.
	case overloaded
	/// Another 5xx status.
	case serverError(status: Int)
	/// Another non-success status, such as 400 or 413.
	case requestRejected(status: Int)

	/// The request did not reach the API, or no response came back.
	case network
	/// The response could not be read.
	case invalidResponse
	/// The model, or a safety classifier, declined to write a summary.
	case refused
	/// The reply was cut off at the output limit.
	case truncated
	/// The reply had no text.
	case emptyResponse

	/// The on-device model cannot be used right now. Nothing was sent anywhere.
	case onDeviceModelUnavailable(OnDeviceModelUnavailableReason)
	/// The story's text did not fit the on-device model's context window.
	case contextWindowExceeded
	/// The on-device model does not support a language in the request.
	case unsupportedLanguage
	/// Another failure of the on-device model.
	case onDeviceFailure
}
