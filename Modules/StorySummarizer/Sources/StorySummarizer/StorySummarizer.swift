//
//  StorySummarizer.swift
//  StorySummarizer
//

import Foundation

/// Makes one summary of a story's articles with the user's own API key.
public struct StorySummarizer: Sendable {

	private let client: any StorySummaryClient

	public init(client: any StorySummaryClient = AnthropicMessagesClient()) {
		self.client = client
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

	/// The request for `articles`, at most `SummaryLimits.maximumSources` of them.
	public static func request(for articles: [SummaryArticle], model: SummaryModel) -> SummaryRequest {
		let cappedArticles = Array(articles.prefix(SummaryLimits.maximumSources))
		return SummaryRequest(model: model, systemPrompt: SummaryPrompt.system, userMessage: SummaryPrompt.userMessage(for: cappedArticles))
	}
}
