//
//  TestHelpers.swift
//  StorySummarizerTests
//

import Foundation
import Synchronization
import Testing
import StoryKit
@testable import StorySummarizer

/// A fixed "now", so tests never depend on the clock.
let referenceDate = Date(timeIntervalSinceReferenceDate: 800_000_000)

func hoursBefore(_ hours: Double, _ date: Date = referenceDate) -> Date {
	date.addingTimeInterval(-hours * 60 * 60)
}

func makeMember(_ articleID: String, feedID: String, title: String = "Headline", leadText: String = "", date: Date = hoursBefore(1), accountID: String = "account-1") -> StoryMember {
	StoryMember(accountID: accountID, articleID: articleID, feedID: feedID, title: title, leadText: leadText, language: "en", date: date)
}

func makeArticle(_ sourceName: String, positionID: String? = nil, headline: String = "Headline", leadText: String = "Lead text.", date: Date = hoursBefore(1)) -> SummaryArticle {
	let label = positionID.map { LeanLabel(axisID: LeanAxis.political5ID, positionID: $0) }
	return SummaryArticle(sourceName: sourceName, leanLabel: label, headline: headline, leadText: leadText, date: date)
}

func label(_ positionID: String) -> LeanLabel {
	LeanLabel(axisID: LeanAxis.political5ID, positionID: positionID)
}

/// A client that records what it is asked and answers with a fixed result,
/// or with one result after another (the last one again when they run out).
final class FakeSummaryClient: StorySummaryClient {

	struct Call: Sendable {
		let request: SummaryRequest
		let apiKey: String
	}

	private let results: [Result<String, StorySummaryError>]
	private let recordedCalls = Mutex<[Call]>([])

	init(result: Result<String, StorySummaryError>) {
		self.results = [result]
	}

	init(results: [Result<String, StorySummaryError>]) {
		self.results = results
	}

	var calls: [Call] {
		recordedCalls.withLock { $0 }
	}

	func summary(for request: SummaryRequest, apiKey: String) async throws -> String {
		let callIndex = recordedCalls.withLock { calls in
			calls.append(Call(request: request, apiKey: apiKey))
			return calls.count - 1
		}
		guard let result = callIndex < results.count ? results[callIndex] : results.last else {
			throw StorySummaryError.emptyResponse
		}
		return try result.get()
	}
}

/// The JSON object a request's body holds.
func jsonObject(_ data: Data?) throws -> [String: Any] {
	let bodyData = try #require(data)
	let object = try JSONSerialization.jsonObject(with: bodyData)
	return try #require(object as? [String: Any])
}
