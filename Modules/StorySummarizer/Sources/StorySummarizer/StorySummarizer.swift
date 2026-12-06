//
//  StorySummarizer.swift
//  StorySummarizer
//

import Foundation

/// Makes one summary of a story's articles: with Claude and the user's own
/// API key (`summarize(_:model:apiKey:)`), or with the model on this device
/// (`summarizeOnDevice(_:)`). Which one runs is decided by the client the
/// summarizer is made with.
public struct StorySummarizer: Sendable {

	private let client: any StorySummaryClient

	public init(client: any StorySummaryClient = AnthropicMessagesClient()) {
		self.client = client
	}

	/// A summarizer that uses Apple's on-device model and never the network.
	public static func onDevice() -> StorySummarizer {
		StorySummarizer(client: OnDeviceSummaryClient())
	}

	/// Throws `StorySummaryError.noAPIKey` without sending anything when
	/// `apiKey` is blank, and `.nothingToSummarize` when `articles` is empty.
	public func summarize(_ articles: [SummaryArticle], model: SummaryModel, apiKey: String) async throws -> String {
		let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedAPIKey.isEmpty else {
			throw StorySummaryError.noAPIKey
		}
		guard !articles.isEmpty else {
			throw StorySummaryError.nothingToSummarize
		}
		let request = Self.request(for: articles, model: model)
		return try await client.summary(for: request, apiKey: trimmedAPIKey)
	}

	/// A summary from the on-device model. It needs no key and gives the
	/// client none. When the model reports that the request did not fit its
	/// context window, this tries once more with much shorter excerpts.
	///
	/// Throws `.nothingToSummarize` when `articles` is empty, and
	/// `.onDeviceModelUnavailable` when the model cannot be used.
	public func summarizeOnDevice(_ articles: [SummaryArticle]) async throws -> String {
		guard !articles.isEmpty else {
			throw StorySummaryError.nothingToSummarize
		}
		do {
			return try await client.summary(for: Self.onDeviceRequest(for: articles, limits: .onDevice), apiKey: "")
		} catch StorySummaryError.contextWindowExceeded {
			return try await client.summary(for: Self.onDeviceRequest(for: articles, limits: .onDeviceReduced), apiKey: "")
		}
	}

	/// The request for `articles`, at most `SummaryLimits.claude.maximumSources` of them.
	public static func request(for articles: [SummaryArticle], model: SummaryModel) -> SummaryRequest {
		let cappedArticles = Array(articles.prefix(SummaryLimits.claude.maximumSources))
		return SummaryRequest(model: model, systemPrompt: SummaryPrompt.system, userMessage: SummaryPrompt.userMessage(for: cappedArticles))
	}

	/// The request for the on-device model: no Claude model, the shorter
	/// instructions, and at most `limits.maximumSources` of `articles`.
	///
	/// Choose the articles with `SummaryArticle.articles(for:sourceNames:leanLabels:limit:)`
	/// and the same limit, so that every side of the story stays in.
	public static func onDeviceRequest(for articles: [SummaryArticle], limits: SummaryLimits = .onDevice) -> SummaryRequest {
		let cappedArticles = Array(articles.prefix(limits.maximumSources))
		return SummaryRequest(model: nil, systemPrompt: SummaryPrompt.onDeviceInstructions, userMessage: SummaryPrompt.userMessage(for: cappedArticles, limits: limits), maximumOutputTokens: limits.maximumOutputTokens)
	}
}
