//
//  SummariesTests.swift
//  StoriesDatabaseTests
//

import Foundation
import SQLite3
import Testing
import StoryKit
import StoriesDatabase

@Suite struct SummariesTests {

	private let database = StoriesDatabase(databasePath: ":memory:")

	private func makeRecord(_ storyID: String, articleKeys: Set<ArticleKey>, summary: String = "The bank raised rates.", model: String = "claude-haiku-5-5") -> StorySummaryRecord {
		StorySummaryRecord(storyID: storyID, articleKeys: articleKeys, modelIdentifier: model, summary: summary, dateCreated: referenceDate)
	}

	private func saveTwoSourceStory(_ storyID: String = "story-1") async throws -> Story {
		let story = try #require(makeStory(storyID, [
			makeMember("a1", feedID: "feed-1", title: rateHeadlineA, date: hoursBefore(3)),
			makeMember("a2", feedID: "feed-2", title: rateHeadlineB, date: hoursBefore(2), accountID: "account-2")
		]))
		await database.save(StoriesDatabaseChanges(savedStories: [story]))
		return story
	}

	@Test func summaryRoundTrips() async throws {
		let story = try await saveTwoSourceStory()
		let record = makeRecord(story.id, articleKeys: Set(story.members.map(\.id)))

		#expect(await database.saveSummary(record))
		#expect(await database.fetchSummary(forStoryID: story.id) == record)
		#expect(await database.fetchSummary(forStoryID: "no-such-story") == nil)
	}

	@Test func savingAgainReplacesTheSummary() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: [story.members[0].id], summary: "First"))
		let newer = makeRecord(story.id, articleKeys: Set(story.members.map(\.id)), summary: "Second", model: "claude-opus-5-5")
		await database.saveSummary(newer)

		#expect(await database.fetchSummary(forStoryID: story.id) == newer)
	}

	@Test func aSummaryOfAMissingStoryIsNotSaved() async {
		let record = makeRecord("gone", articleKeys: [])
		#expect(await database.saveSummary(record) == false)
		#expect(await database.fetchSummary(forStoryID: "gone") == nil)
	}

	@Test func summariesGoWithTheirStories() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: Set(story.members.map(\.id))))

		await database.save(StoriesDatabaseChanges(removedStoryIDs: [story.id]))
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)

		// Saving the story again does not bring the summary back.
		await database.save(StoriesDatabaseChanges(savedStories: [story]))
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)
	}

	@Test func summariesOfExpiredStoriesAreDeleted() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: Set(story.members.map(\.id))))

		await database.deleteStories(endingBefore: referenceDate)
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)
	}

	@Test func summariesCanBeDeleted() async throws {
		let story = try await saveTwoSourceStory()
		await database.saveSummary(makeRecord(story.id, articleKeys: Set(story.members.map(\.id))))

		await database.deleteSummary(forStoryID: story.id)
		#expect(await database.fetchSummary(forStoryID: story.id) == nil)
	}

	/// A database made before summaries stored their article keys gains the
	/// column when it is opened.
	@Test func anOlderSummariesTableGainsTheArticleKeysColumn() async throws {
		let path = FileManager.default.temporaryDirectory.appendingPathComponent("StoriesDatabase-\(UUID().uuidString).sqlite3").path
		defer {
			try? FileManager.default.removeItem(atPath: path)
		}

		var handle: OpaquePointer?
		try #require(sqlite3_open(path, &handle) == SQLITE_OK)
		let oldSchema = "CREATE TABLE summaries (storyID TEXT NOT NULL PRIMARY KEY, articleKeysHash TEXT NOT NULL, modelIdentifier TEXT NOT NULL, summary TEXT NOT NULL, dateCreated REAL NOT NULL);"
		let createResult = sqlite3_exec(handle, oldSchema, nil, nil, nil)
		sqlite3_close(handle)
		try #require(createResult == SQLITE_OK)

		let upgradedDatabase = StoriesDatabase(databasePath: path)
		let story = try #require(makeStory("story-1", [makeMember("a1", feedID: "feed-1", title: rateHeadlineA)]))
		await upgradedDatabase.save(StoriesDatabaseChanges(savedStories: [story]))
		let record = makeRecord(story.id, articleKeys: Set(story.members.map(\.id)))

		#expect(await upgradedDatabase.saveSummary(record))
		#expect(await upgradedDatabase.fetchSummary(forStoryID: story.id) == record)
	}
}
