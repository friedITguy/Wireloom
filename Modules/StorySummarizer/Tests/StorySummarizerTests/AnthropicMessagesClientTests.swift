//
//  AnthropicMessagesClientTests.swift
//  StorySummarizerTests
//
//  Builds requests and reads canned responses. Nothing here touches the network.
//

import Foundation
import Testing
@testable import StorySummarizer

@Suite struct AnthropicMessagesClientTests {

	private let testKey = "test-key-not-real"

	// MARK: - Requests

	@Test func requestHasTheMessagesAPIShape() throws {
		let request = SummaryRequest(model: .opus55, systemPrompt: "System", userMessage: "Articles")
		let urlRequest = try AnthropicMessagesClient.urlRequest(for: request, apiKey: testKey)

		#expect(urlRequest.url?.absoluteString == "https://api.anthropic.com/v1/messages")
		#expect(urlRequest.httpMethod == "POST")
		#expect(urlRequest.value(forHTTPHeaderField: "x-api-key") == testKey)
		#expect(urlRequest.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
		#expect(urlRequest.value(forHTTPHeaderField: "Content-Type") == "application/json")
		#expect(urlRequest.value(forHTTPHeaderField: "anthropic-beta") == "server-side-fallback-2026-07-01")

		let body = try jsonObject(urlRequest.httpBody)
		#expect(body["model"] as? String == "claude-opus-5-5")
		#expect(body["max_tokens"] as? Int == SummaryLimits.claude.maximumOutputTokens)
		#expect(body["system"] as? String == "System")
		#expect(body["fallbacks"] as? String == "default")
		let outputConfig = try #require(body["output_config"] as? [String: Any])
		#expect(outputConfig["effort"] as? String == "low")
		let messages = try #require(body["messages"] as? [[String: Any]])
		#expect(messages.count == 1)
		#expect(messages.first?["role"] as? String == "user")
		#expect(messages.first?["content"] as? String == "Articles")

		// Parameters current models reject must not be sent.
		for rejectedKey in ["temperature", "top_p", "top_k", "thinking"] {
			#expect(body[rejectedKey] == nil)
		}
	}

	@Test func haikuRequestsAskForNoFallback() throws {
		let request = SummaryRequest(model: .haiku55, systemPrompt: "System", userMessage: "Articles")
		let urlRequest = try AnthropicMessagesClient.urlRequest(for: request, apiKey: testKey)

		#expect(urlRequest.value(forHTTPHeaderField: "anthropic-beta") == nil)
		let body = try jsonObject(urlRequest.httpBody)
		#expect(body["fallbacks"] == nil)
		#expect(body["model"] as? String == "claude-haiku-5-5")
	}

	@Test func aRequestWithoutAClaudeModelIsNotBuilt() {
		let request = SummaryRequest(model: nil, systemPrompt: "Instructions", userMessage: "Articles")

		#expect(throws: StorySummaryError.invalidRequest) {
			try AnthropicMessagesClient.urlRequest(for: request, apiKey: testKey)
		}
	}

	@Test func theKeyIsNotInTheBody() throws {
		let request = SummaryRequest(model: .sonnet55, systemPrompt: "System", userMessage: "Articles")
		let urlRequest = try AnthropicMessagesClient.urlRequest(for: request, apiKey: testKey)
		let bodyText = String(decoding: try #require(urlRequest.httpBody), as: UTF8.self)
		#expect(!bodyText.contains(testKey))
	}

	// MARK: - Responses

	@Test func textIsReadAfterThinking() throws {
		let body = """
		{"id":"msg_1","type":"message","role":"assistant","model":"claude-opus-5-5","content":[{"type":"thinking","thinking":"","signature":"abc"},{"type":"text","text":"  The bank raised rates.\\n\\nCoverage was similar.  "}],"stop_reason":"end_turn","usage":{"input_tokens":10,"output_tokens":20}}
		"""
		let text = try AnthropicMessagesClient.summaryText(fromBody: Data(body.utf8), statusCode: 200, retryAfterHeader: nil)
		#expect(text == "The bank raised rates.\n\nCoverage was similar.")
	}

	@Test func onlyTextAfterAFallbackCounts() throws {
		let body = """
		{"content":[{"type":"text","text":"Partial"},{"type":"fallback","from":{"model":"claude-opus-5-5"},"to":{"model":"claude-opus-5"}},{"type":"text","text":"Complete summary."}],"stop_reason":"end_turn"}
		"""
		let text = try AnthropicMessagesClient.summaryText(fromBody: Data(body.utf8), statusCode: 200, retryAfterHeader: nil)
		#expect(text == "Complete summary.")
	}

	@Test func stopReasonsAndEmptyRepliesAreErrors() {
		let refusal = #"{"content":[],"stop_reason":"refusal","stop_details":{"type":"refusal","category":null}}"#
		#expect(throws: StorySummaryError.refused) {
			try AnthropicMessagesClient.summaryText(fromBody: Data(refusal.utf8), statusCode: 200, retryAfterHeader: nil)
		}

		let truncated = #"{"content":[{"type":"text","text":"The bank"}],"stop_reason":"max_tokens"}"#
		#expect(throws: StorySummaryError.truncated) {
			try AnthropicMessagesClient.summaryText(fromBody: Data(truncated.utf8), statusCode: 200, retryAfterHeader: nil)
		}

		let empty = #"{"content":[{"type":"text","text":"  "}],"stop_reason":"end_turn"}"#
		#expect(throws: StorySummaryError.emptyResponse) {
			try AnthropicMessagesClient.summaryText(fromBody: Data(empty.utf8), statusCode: 200, retryAfterHeader: nil)
		}

		#expect(throws: StorySummaryError.invalidResponse) {
			try AnthropicMessagesClient.summaryText(fromBody: Data("not json".utf8), statusCode: 200, retryAfterHeader: nil)
		}
	}

	@Test func statusCodesBecomeTypedErrors() {
		func error(_ statusCode: Int, type: String = "api_error", retryAfter: String? = nil) -> StorySummaryError {
			let body = #"{"type":"error","error":{"type":"\#(type)","message":"Something"}}"#
			return AnthropicMessagesClient.error(forStatusCode: statusCode, body: Data(body.utf8), retryAfterHeader: retryAfter)
		}

		#expect(error(401, type: "authentication_error") == .invalidAPIKey)
		#expect(error(402, type: "billing_error") == .billing)
		#expect(error(403, type: "permission_error") == .permissionDenied)
		#expect(error(404, type: "not_found_error") == .modelUnavailable)
		#expect(error(429, type: "rate_limit_error", retryAfter: "30") == .rateLimited(retryAfter: 30))
		#expect(error(429, type: "rate_limit_error") == .rateLimited(retryAfter: nil))
		#expect(error(529, type: "overloaded_error") == .overloaded)
		#expect(error(500, type: "overloaded_error") == .overloaded)
		#expect(error(503) == .serverError(status: 503))
		#expect(error(400, type: "invalid_request_error") == .requestRejected(status: 400))
		#expect(AnthropicMessagesClient.error(forStatusCode: 413, body: Data(), retryAfterHeader: nil) == .requestRejected(status: 413))
	}
}
