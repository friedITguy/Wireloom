//
//  StorySummaryClient.swift
//  StorySummarizer
//

import Foundation
import RSWeb

/// One summary request, ready to send.
public struct SummaryRequest: Sendable, Hashable {

	/// The Claude model to ask. Nil in a request for the on-device model,
	/// which is the only one of its kind; the Anthropic client sends
	/// nothing for a request without a model.
	public let model: SummaryModel?
	public let systemPrompt: String
	public let userMessage: String
	public let maximumOutputTokens: Int
	/// The API's `output_config.effort`. Summaries are a short, simple task.
	public let effort: String

	public init(model: SummaryModel?, systemPrompt: String, userMessage: String, maximumOutputTokens: Int = SummaryLimits.claude.maximumOutputTokens, effort: String = "low") {
		self.model = model
		self.systemPrompt = systemPrompt
		self.userMessage = userMessage
		self.maximumOutputTokens = maximumOutputTokens
		self.effort = effort
	}
}

/// Takes a summary request and returns the summary's text: from the
/// Anthropic API (`AnthropicMessagesClient`) or from the model on this
/// device (`OnDeviceSummaryClient`). Tests use a fake.
public protocol StorySummaryClient: Sendable {

	/// `apiKey` is used only by the Anthropic client. Throws `StorySummaryError`, or `CancellationError` when the task is cancelled.
	func summary(for request: SummaryRequest, apiKey: String) async throws -> String
}

/// The real client: one `POST /v1/messages` to the Anthropic API.
///
/// The key goes only into the `x-api-key` header. Nothing here logs, prints
/// or stores the key, the request body or the response body.
public struct AnthropicMessagesClient: StorySummaryClient {

	static let endpoint = "https://api.anthropic.com/v1/messages"
	static let apiVersion = "2026-10-21"
	/// Lets the API run a request a safety classifier declined again on a
	/// model chosen by the API, within the same call.
	static let serverSideFallbackBeta = "server-side-fallback-2026-07-01"
	static let requestTimeout: TimeInterval = 90.0

	private let session: URLSession

	public init(session: URLSession = URLSession.makeWebserviceSession()) {
		self.session = session
	}

	public func summary(for request: SummaryRequest, apiKey: String) async throws -> String {
		let urlRequest = try Self.urlRequest(for: request, apiKey: apiKey)

		let result: (Data, URLResponse)
		do {
			result = try await session.data(for: urlRequest)
		} catch let error as URLError where error.code == .cancelled {
			throw CancellationError()
		} catch is URLError {
			throw StorySummaryError.network
		}

		let (data, response) = result
		guard let httpResponse = response as? HTTPURLResponse else {
			throw StorySummaryError.invalidResponse
		}
		let retryAfter = httpResponse.value(forHTTPHeaderField: HTTPResponseHeader.retryAfter)
		return try Self.summaryText(fromBody: data, statusCode: httpResponse.statusCode, retryAfterHeader: retryAfter)
	}
}

// MARK: - Request and response

extension AnthropicMessagesClient {

	static func urlRequest(for request: SummaryRequest, apiKey: String) throws -> URLRequest {
		// A request without a Claude model was made for the on-device model. It is never sent.
		guard let model = request.model, let url = URL(string: endpoint) else {
			throw StorySummaryError.invalidRequest
		}
		let body = MessagesRequestBody(
			model: model.rawValue,
			maxTokens: request.maximumOutputTokens,
			system: request.systemPrompt,
			messages: [MessagesRequestBody.Message(role: "user", content: request.userMessage)],
			outputConfig: MessagesRequestBody.OutputConfig(effort: request.effort),
			fallbacks: model.supportsServerSideFallback ? "default" : nil
		)
		let bodyData: Data
		do {
			bodyData = try JSONEncoder().encode(body)
		} catch {
			throw StorySummaryError.invalidRequest
		}

		var urlRequest = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: requestTimeout)
		urlRequest.httpMethod = HTTPMethod.post
		urlRequest.setValue("application/json", forHTTPHeaderField: HTTPRequestHeader.contentType)
		urlRequest.setValue(apiKey, forHTTPHeaderField: "x-api-key")
		urlRequest.setValue(apiVersion, forHTTPHeaderField: "anthropic-version")
		if model.supportsServerSideFallback {
			urlRequest.setValue(serverSideFallbackBeta, forHTTPHeaderField: "anthropic-beta")
		}
		urlRequest.httpBody = bodyData
		return urlRequest
	}

	/// The summary in a response, or the error the response stands for.
	static func summaryText(fromBody data: Data, statusCode: Int, retryAfterHeader: String?) throws -> String {
		guard (200...299).contains(statusCode) else {
			throw error(forStatusCode: statusCode, body: data, retryAfterHeader: retryAfterHeader)
		}
		guard let response = try? JSONDecoder().decode(MessagesResponseBody.self, from: data) else {
			throw StorySummaryError.invalidResponse
		}
		// Check the stop reason before reading the content: a declined request has no usable text.
		if response.stopReason == "refusal" {
			throw StorySummaryError.refused
		}
		if response.stopReason == "max_tokens" {
			throw StorySummaryError.truncated
		}

		// After a fallback, the text that counts comes after the last fallback block.
		var blocks = response.content[...]
		if let lastFallbackIndex = blocks.lastIndex(where: { $0.type == "fallback" }) {
			blocks = blocks[(lastFallbackIndex + 1)...]
		}
		let text = blocks.filter { $0.type == "text" }.compactMap(\.text).joined()
		let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmedText.isEmpty else {
			throw StorySummaryError.emptyResponse
		}
		return trimmedText
	}

	static func error(forStatusCode statusCode: Int, body: Data, retryAfterHeader: String?) -> StorySummaryError {
		let errorType = (try? JSONDecoder().decode(ErrorResponseBody.self, from: body))?.error.type
		if errorType == "overloaded_error" {
			return .overloaded
		}
		switch statusCode {
		case HTTPResponseCode.unauthorized:
			return .invalidAPIKey
		case HTTPResponseCode.paymentRequired:
			return .billing
		case HTTPResponseCode.forbidden:
			return .permissionDenied
		case HTTPResponseCode.notFound:
			return .modelUnavailable
		case HTTPResponseCode.tooManyRequests:
			let retryAfter = retryAfterHeader.flatMap { TimeInterval($0.trimmingCharacters(in: .whitespaces)) }
			return .rateLimited(retryAfter: retryAfter)
		case 529:
			return .overloaded
		case 500...599:
			return .serverError(status: statusCode)
		default:
			return .requestRejected(status: statusCode)
		}
	}
}

// MARK: - Wire formats

struct MessagesRequestBody: Encodable {

	struct Message: Encodable {
		let role: String
		let content: String
	}

	struct OutputConfig: Encodable {
		let effort: String
	}

	let model: String
	let maxTokens: Int
	let system: String
	let messages: [Message]
	let outputConfig: OutputConfig
	/// "default" lets the API pick the fallback model. Left out when nil.
	let fallbacks: String?

	enum CodingKeys: String, CodingKey {
		case model
		case maxTokens = "max_tokens"
		case system
		case messages
		case outputConfig = "output_config"
		case fallbacks
	}
}

struct MessagesResponseBody: Decodable {

	/// A content block. Only text blocks matter here; thinking and fallback
	/// blocks are read for their type and otherwise ignored.
	struct Block: Decodable {
		let type: String
		let text: String?
	}

	let content: [Block]
	let stopReason: String?

	enum CodingKeys: String, CodingKey {
		case content
		case stopReason = "stop_reason"
	}
}

struct ErrorResponseBody: Decodable {

	struct Details: Decodable {
		let type: String
	}

	let error: Details
}
