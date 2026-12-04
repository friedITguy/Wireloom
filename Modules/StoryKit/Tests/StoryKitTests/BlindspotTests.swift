//
//  BlindspotTests.swift
//  StoryKitTests
//

import Foundation
import Testing
import StoryKit

@Suite struct BlindspotTests {

	let detector = BlindspotDetector()

	/// Coverage with one source per entry: a political-5 position ID, or nil for unlabelled.
	func coverage(_ positionIDs: [String?]) -> CoverageDistribution {
		let labels = positionIDs.map { positionID in
			positionID.map { LeanLabel(axisID: LeanAxis.political5ID, positionID: $0) }
		}
		return CoverageDistribution(axis: .political5, sourceLabels: labels)
	}

	@Test func defaults() {
		#expect(BlindspotConfiguration.standard.minimumLabelledSources == 3)
		#expect(BlindspotConfiguration.standard.minimumCoveringShare == 0.6)
	}

	@Test func needsEnoughLabelledSources() {
		#expect(detector.blindspot(in: coverage(["right", "right"])) == nil)
		// Unlabelled sources do not count toward the minimum.
		#expect(detector.blindspot(in: coverage(["right", "lean-right", nil, nil, nil])) == nil)
		#expect(detector.blindspot(in: coverage([])) == nil)
	}

	@Test func rightOnlyCoverageIsALeftBlindspot() throws {
		let blindspot = try #require(detector.blindspot(in: coverage(["right", "lean-right", "right"])))
		#expect(blindspot.missingSide == .left)
		#expect(blindspot.coveringSide == .right)
		#expect(blindspot.coveringSourceCount == 3)
		#expect(blindspot.labelledSourceCount == 3)
		#expect(blindspot.coveringShare == 1)
	}

	@Test func leftOnlyCoverageIsARightBlindspot() throws {
		let blindspot = try #require(detector.blindspot(in: coverage(["lean-left", "left", "center", nil])))
		#expect(blindspot.missingSide == .right)
		#expect(blindspot.coveringSide == .left)
		#expect(blindspot.coveringSourceCount == 2)
		#expect(blindspot.labelledSourceCount == 3)
	}

	@Test func twoOfThreeIsAClearMajority() {
		#expect(detector.blindspot(in: coverage(["right", "lean-right", "center"]))?.missingSide == .left)
	}

	@Test func majorityShareBoundaryIsInclusive() {
		#expect(detector.blindspot(in: coverage(["right", "right", "right", "center", "center"]))?.missingSide == .left)
		#expect(detector.blindspot(in: coverage(["right", "right", "center", "center", "center"])) == nil)
	}

	@Test func oneOfThreeIsNotAMajority() {
		#expect(detector.blindspot(in: coverage(["right", "center", "center"])) == nil)
	}

	@Test func bothSidesCoveredIsNotABlindspot() {
		#expect(detector.blindspot(in: coverage(["lean-left", "right", "right", "right", "right"])) == nil)
	}

	@Test func centerOnlyCoverageIsNotABlindspot() {
		#expect(detector.blindspot(in: coverage(["center", "center", "center"])) == nil)
	}

	@Test func parametersAreTunable() {
		let strict = BlindspotDetector(configuration: BlindspotConfiguration(minimumCoveringShare: 0.8))
		#expect(strict.blindspot(in: coverage(["right", "lean-right", "center"])) == nil)
		#expect(strict.blindspot(in: coverage(["right", "lean-right", "right", "right", "center"]))?.missingSide == .left)

		let lenient = BlindspotDetector(configuration: BlindspotConfiguration(minimumLabelledSources: 2))
		#expect(lenient.blindspot(in: coverage(["left", "left"]))?.missingSide == .right)
	}

	@Test func axisWithoutSidesNeverHasBlindspots() {
		let axis = LeanAxis(id: "tone", name: "Tone", positions: [
			LeanPosition(id: "calm", name: "Calm", side: nil),
			LeanPosition(id: "alarmed", name: "Alarmed", side: nil)
		])
		let labels = Array(repeating: LeanLabel(axisID: "tone", positionID: "calm"), count: 4)
		let coverage = CoverageDistribution(axis: axis, sourceLabels: labels)
		#expect(coverage.labelledCount == 4)
		#expect(detector.blindspot(in: coverage) == nil)
	}

	@Test func storyBlindspotCountsFeedsNotArticles() throws {
		let story = try #require(Story(id: "s", members: [
			makeMember("1", feed: "right-feed", title: "t", hours: 0),
			makeMember("2", feed: "right-feed", title: "t", hours: 1),
			makeMember("3", feed: "right-feed", title: "t", hours: 2),
			makeMember("4", feed: "center-feed", title: "t", hours: 3)
		]))
		let labels = politicalLabels(["right-feed": "right", "center-feed": "center", "lean-right-feed": "lean-right"])
		#expect(detector.blindspot(in: story, on: .political5, labels: labels) == nil)

		let wider = try #require(Story(id: "s", members: story.members + [makeMember("5", feed: "lean-right-feed", title: "t", hours: 4)]))
		#expect(detector.blindspot(in: wider, on: .political5, labels: labels)?.missingSide == .left)
	}
}
