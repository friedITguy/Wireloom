//
//  SummariesTable.swift
//  StoriesDatabase
//

import Foundation
import RSDatabase
import RSDatabaseObjC
import StoryKit

/// A story's stored summary: its text, the provider and model that wrote
/// it, and every article the story had when it was written, so the app can
/// tell whether the story has changed since.
public struct StorySummaryRecord: Sendable, Hashable {

	public let storyID: String
	/// Every member of the story when the summary was made.
	public let articleKeys: Set<ArticleKey>
	/// Who wrote the summary: "anthropic", or "apple-on-device" for the
	/// model on the device.
	public let providerIdentifier: String
	/// The model ID, such as "claude-opus-5-5".
	public let modelIdentifier: String
	public let summary: String
	public let dateCreated: Date

	/// The provider of summaries stored before providers were recorded.
	/// Until then every summary was written by Claude.
	public static let earliestProviderIdentifier = "anthropic"

	public init(storyID: String, articleKeys: Set<ArticleKey>, providerIdentifier: String, modelIdentifier: String, summary: String, dateCreated: Date) {
		self.storyID = storyID
		self.articleKeys = articleKeys
		self.providerIdentifier = providerIdentifier
		self.modelIdentifier = modelIdentifier
		self.summary = summary
		self.dateCreated = dateCreated
	}
}

/// One summary per story. Rows go when their story does (see `StoriesDatabase`).
struct SummariesTable: DatabaseTable {

	let name = DatabaseTableName.summaries

	/// The `articleKeys` and `providerIdentifier` columns were added after
	/// the table first shipped, empty.
	func addMissingColumns(in database: FMDatabase) {
		for columnName in [DatabaseKey.articleKeys, DatabaseKey.providerIdentifier] where !database.columnExists(columnName, inTableWithName: name) {
			database.executeStatements("ALTER TABLE \(name) ADD COLUMN \(columnName) TEXT;")
		}
	}

	func summary(forStoryID storyID: String, in database: FMDatabase) -> StorySummaryRecord? {
		guard let resultSet = selectRowsWhere(key: DatabaseKey.storyID, equals: storyID, in: database) else {
			return nil
		}
		defer {
			resultSet.close()
		}
		guard resultSet.next() else {
			return nil
		}
		return record(from: resultSet)
	}

	/// Saves `record`, replacing the story's previous summary. Does nothing
	/// and returns false when the story no longer exists.
	func save(_ record: StorySummaryRecord, in database: FMDatabase) -> Bool {
		let storyCount = numberWithSQLAndParameters("SELECT count(*) FROM \(DatabaseTableName.stories) WHERE \(DatabaseKey.storyID) = ?;", [record.storyID], in: database)
		guard storyCount > 0 else {
			return false
		}
		let sortedKeys = record.articleKeys.sorted()
		let row: DatabaseDictionary = [
			DatabaseKey.storyID: record.storyID,
			DatabaseKey.articleKeysHash: Self.hash(of: sortedKeys),
			DatabaseKey.articleKeys: Self.encoded(sortedKeys),
			DatabaseKey.providerIdentifier: record.providerIdentifier,
			DatabaseKey.modelIdentifier: record.modelIdentifier,
			DatabaseKey.summary: record.summary,
			DatabaseKey.dateCreated: record.dateCreated.timeIntervalSinceReferenceDate
		]
		insertRow(row, insertType: .orReplace, in: database)
		return true
	}

	func deleteSummary(forStoryID storyID: String, in database: FMDatabase) {
		deleteRowsWhere(key: DatabaseKey.storyID, equalsAnyValue: [storyID], in: database)
	}
}

private extension SummariesTable {

	func record(from row: FMResultSet) -> StorySummaryRecord? {
		guard let storyID = row.swiftString(forColumn: DatabaseKey.storyID),
			  let modelIdentifier = row.swiftString(forColumn: DatabaseKey.modelIdentifier),
			  let summary = row.swiftString(forColumn: DatabaseKey.summary) else {
			return nil
		}
		// A row without readable keys reads as a summary of no articles, which
		// the app treats as out of date.
		let articleKeys = row.swiftString(forColumn: DatabaseKey.articleKeys).flatMap(Self.decoded) ?? []
		// A row from before providers were recorded has none.
		let providerIdentifier = row.swiftString(forColumn: DatabaseKey.providerIdentifier) ?? StorySummaryRecord.earliestProviderIdentifier
		let dateCreated = Date(timeIntervalSinceReferenceDate: row.double(forColumn: DatabaseKey.dateCreated))
		return StorySummaryRecord(storyID: storyID, articleKeys: Set(articleKeys), providerIdentifier: providerIdentifier, modelIdentifier: modelIdentifier, summary: summary, dateCreated: dateCreated)
	}

	static func encoded(_ articleKeys: [ArticleKey]) -> String {
		guard let data = try? JSONEncoder().encode(articleKeys) else {
			return "[]"
		}
		return String(decoding: data, as: UTF8.self)
	}

	static func decoded(_ text: String) -> [ArticleKey]? {
		try? JSONDecoder().decode([ArticleKey].self, from: Data(text.utf8))
	}

	/// A stable 64-bit FNV-1a hash of the sorted keys, as hex, so two
	/// summaries' article sets can be compared at a glance.
	static func hash(of sortedKeys: [ArticleKey]) -> String {
		var hash: UInt64 = 0xcbf29ce484222325
		for articleKey in sortedKeys {
			var bytes = [UInt8](articleKey.accountID.utf8)
			bytes.append(0x1F)
			bytes.append(contentsOf: articleKey.articleID.utf8)
			bytes.append(0x1E)
			for byte in bytes {
				hash ^= UInt64(byte)
				hash = hash &* 0x100000001b3
			}
		}
		return String(hash, radix: 16)
	}
}
