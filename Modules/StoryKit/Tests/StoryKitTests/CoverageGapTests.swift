//
//  CoverageGapTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

@Suite struct CoverageGapTests {

	let detector = CoverageGapDetector()

	/// Coverage with one source per entry: a political-5 position ID, or nil for unlabelled.
	func coverage(_ positionIDs: [String?]) -> CoverageDistribution {
		let labels = positionIDs.map { positionID in
			positionID.map { LeanLabel(axisID: LeanAxis.political5ID, positionID: $0) }
		}
		return CoverageDistribution(axis: .political5, sourceLabels: labels)
	}

	@Test func defaults() {
		#expect(CoverageGapConfiguration.standard.minimumLabelledSources == 3)
		#expect(CoverageGapConfiguration.standard.minimumCoveringShare == 0.6)
	}

	@Test func needsEnoughLabelledSources() {
		#expect(detector.coverageGap(in: coverage(["right", "right"])) == nil)
		// Unlabelled sources do not count toward the minimum.
		#expect(detector.coverageGap(in: coverage(["right", "lean-right", nil, nil, nil])) == nil)
		#expect(detector.coverageGap(in: coverage([])) == nil)
	}

	@Test func rightOnlyCoverageIsALeftCoverageGap() throws {
		let coverageGap = try #require(detector.coverageGap(in: coverage(["right", "lean-right", "right"])))
		#expect(coverageGap.missingSide == .left)
		#expect(coverageGap.coveringSide == .right)
		#expect(coverageGap.coveringSourceCount == 3)
		#expect(coverageGap.labelledSourceCount == 3)
		#expect(coverageGap.coveringShare == 1)
	}

	@Test func leftOnlyCoverageIsARightCoverageGap() throws {
		let coverageGap = try #require(detector.coverageGap(in: coverage(["lean-left", "left", "center", nil])))
		#expect(coverageGap.missingSide == .right)
		#expect(coverageGap.coveringSide == .left)
		#expect(coverageGap.coveringSourceCount == 2)
		#expect(coverageGap.labelledSourceCount == 3)
	}

	@Test func twoOfThreeIsAClearMajority() {
		#expect(detector.coverageGap(in: coverage(["right", "lean-right", "center"]))?.missingSide == .left)
	}

	@Test func majorityShareBoundaryIsInclusive() {
		#expect(detector.coverageGap(in: coverage(["right", "right", "right", "center", "center"]))?.missingSide == .left)
		#expect(detector.coverageGap(in: coverage(["right", "right", "center", "center", "center"])) == nil)
	}

	@Test func oneOfThreeIsNotAMajority() {
		#expect(detector.coverageGap(in: coverage(["right", "center", "center"])) == nil)
	}

	@Test func bothSidesCoveredIsNotACoverageGap() {
		#expect(detector.coverageGap(in: coverage(["lean-left", "right", "right", "right", "right"])) == nil)
	}

	@Test func centerOnlyCoverageIsNotACoverageGap() {
		#expect(detector.coverageGap(in: coverage(["center", "center", "center"])) == nil)
	}

	@Test func parametersAreTunable() {
		let strict = CoverageGapDetector(configuration: CoverageGapConfiguration(minimumCoveringShare: 0.8))
		#expect(strict.coverageGap(in: coverage(["right", "lean-right", "center"])) == nil)
		#expect(strict.coverageGap(in: coverage(["right", "lean-right", "right", "right", "center"]))?.missingSide == .left)

		let lenient = CoverageGapDetector(configuration: CoverageGapConfiguration(minimumLabelledSources: 2))
		#expect(lenient.coverageGap(in: coverage(["left", "left"]))?.missingSide == .right)
	}

	@Test func axisWithoutSidesNeverHasCoverageGaps() {
		let axis = LeanAxis(id: "tone", name: "Tone", positions: [
			LeanPosition(id: "calm", name: "Calm", side: nil),
			LeanPosition(id: "alarmed", name: "Alarmed", side: nil)
		])
		let labels = Array(repeating: LeanLabel(axisID: "tone", positionID: "calm"), count: 4)
		let coverage = CoverageDistribution(axis: axis, sourceLabels: labels)
		#expect(coverage.labelledCount == 4)
		#expect(detector.coverageGap(in: coverage) == nil)
	}

	@Test func storyCoverageGapCountsFeedsNotArticles() throws {
		let story = try #require(Story(id: "s", members: [
			makeMember("1", feed: "right-feed", title: "t", hours: 0),
			makeMember("2", feed: "right-feed", title: "t", hours: 1),
			makeMember("3", feed: "right-feed", title: "t", hours: 2),
			makeMember("4", feed: "center-feed", title: "t", hours: 3)
		]))
		let labels = politicalLabels(["right-feed": "right", "center-feed": "center", "lean-right-feed": "lean-right"])
		#expect(detector.coverageGap(in: story, on: .political5, labels: labels) == nil)

		let wider = try #require(Story(id: "s", members: story.members + [makeMember("5", feed: "lean-right-feed", title: "t", hours: 4)]))
		#expect(detector.coverageGap(in: wider, on: .political5, labels: labels)?.missingSide == .left)
	}
}
