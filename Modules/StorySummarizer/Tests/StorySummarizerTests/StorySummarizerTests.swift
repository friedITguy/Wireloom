//
//  StorySummarizerTests.swift
//  StorySummarizerTests
//

import Foundation
import Testing
import StoryKit
@testable import StorySummarizer

@Suite struct StorySummarizerTests {

	private let articles = [
		makeArticle("Left Daily", positionID: "left", headline: "Bank raises rates"),
		makeArticle("Right Times", positionID: "right", headline: "Rates go up again")
	]

	@Test func aBlankKeySendsNothing() async {
		let client = FakeSummaryClient(result: .success("Summary"))
		let summarizer = StorySummarizer(client: client)

		await #expect(throws: StorySummaryError.noAPIKey) {
			try await summarizer.summarize(articles, model: .haiku55, apiKey: "  \n")
		}
		#expect(client.calls.isEmpty)
	}

	@Test func noArticlesSendsNothing() async {
		let client = FakeSummaryClient(result: .success("Summary"))
		let summarizer = StorySummarizer(client: client)

		await #expect(throws: StorySummaryError.nothingToSummarize) {
			try await summarizer.summarize([], model: .haiku55, apiKey: "key")
		}
		#expect(client.calls.isEmpty)
	}

	@Test func oneRequestWithTheTrimmedKeyAndChosenModel() async throws {
		let client = FakeSummaryClient(result: .success("Summary"))
		let summarizer = StorySummarizer(client: client)

		let summary = try await summarizer.summarize(articles, model: .sonnet55, apiKey: " key \n")

		#expect(summary == "Summary")
		let calls = client.calls
		#expect(calls.count == 1)
		#expect(calls.first?.apiKey == "key")
		#expect(calls.first?.request.model == .sonnet55)
		#expect(calls.first?.request.userMessage.contains("Right Times") == true)
	}

	@Test func clientErrorsArePassedOn() async {
		let client = FakeSummaryClient(result: .failure(.invalidAPIKey))
		let summarizer = StorySummarizer(client: client)

		await #expect(throws: StorySummaryError.invalidAPIKey) {
			try await summarizer.summarize(articles, model: .opus55, apiKey: "key")
		}
	}

	@Test func theStandardModelIsListed() {
		#expect(SummaryModel.allCases.contains(SummaryModel.standard))
		#expect(SummaryModel(rawValue: "claude-opus-5-5") == .opus55)
		#expect(Set(SummaryModel.allCases.map(\.displayName)).count == SummaryModel.allCases.count)
	}
}

@Suite struct SummaryFreshnessTests {

	private let left = makeMember("a1", feedID: "left", date: hoursBefore(5))
	private let right = makeMember("a2", feedID: "right", date: hoursBefore(4))

	@Test func anUnchangedStoryIsCurrent() throws {
		let story = try #require(Story(id: "story", members: [left, right]))
		#expect(!SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
	}

	@Test func moreArticlesFromCoveredSourcesDoNotCount() throws {
		let laterLeft = makeMember("a3", feedID: "left", date: hoursBefore(1))
		let story = try #require(Story(id: "story", members: [left, right, laterLeft]))
		#expect(!SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
	}

	@Test func aNewSourceCounts() throws {
		let center = makeMember("a3", feedID: "center", date: hoursBefore(1))
		let story = try #require(Story(id: "story", members: [left, right, center]))
		#expect(SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
	}

	@Test func losingMostArticlesCounts() throws {
		let story = try #require(Story(id: "story", members: [left]))
		let gone = makeMember("a9", feedID: "left", date: hoursBefore(2))
		#expect(!SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id]))
		#expect(SummaryFreshness.storyHasChangedMaterially(story, since: [left.id, right.id, gone.id]))
	}

	@Test func aSummaryWithNoRecordedArticlesIsOutOfDate() throws {
		let story = try #require(Story(id: "story", members: [left, right]))
		#expect(SummaryFreshness.storyHasChangedMaterially(story, since: []))
	}
}
