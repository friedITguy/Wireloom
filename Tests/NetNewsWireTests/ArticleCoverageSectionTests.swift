//
//  ArticleCoverageSectionTests.swift
//  NetNewsWireTests
//
//  Tests for the HTML of the article view's Coverage section and for the
//  links that open a source's article in the app.
//

import Foundation
import Testing

@testable import NetNewsWire

@MainActor struct ArticleCoverageSectionTests {

	// MARK: - HTML

	@Test func sectionHasTitleBarSummaryAndColumns() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.hasPrefix("<section id=\"wireloomCoverage\""))
		#expect(html.hasSuffix("</section>"))
		#expect(html.contains("<h2 class=\"wl-title\">Coverage</h2>"))
		#expect(html.contains("5 sources · <span class=\"wl-flag\">Coverage Gap on the Right</span>"))
		#expect(html.contains("<h3 class=\"wl-column-title\">Left · 4</h3>"))
		#expect(html.contains("<h3 class=\"wl-column-title\">Center · 1</h3>"))
		#expect(html.contains("<h3 class=\"wl-column-title\">Right · 0</h3>"))
	}

	@Test func barHasOneSegmentPerPositionAndAHollowOneForNoLabel() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<span class=\"wl-seg wl-seg-left\" style=\"flex-grow: 2;\"></span>"))
		#expect(html.contains("<span class=\"wl-seg wl-seg-lean-left\" style=\"flex-grow: 1;\"></span>"))
		#expect(html.contains("<span class=\"wl-seg wl-seg-center\" style=\"flex-grow: 1;\"></span>"))
		#expect(html.contains("<span class=\"wl-seg wl-seg-unlabelled\" style=\"flex-grow: 1;\"></span>"))
		#expect(!html.contains("wl-seg-right"))
		#expect(html.contains("role=\"img\" aria-label=\"5 sources: 2 Left, 1 Lean Left, 1 Center, 1 with no label. Coverage Gap on the Right.\""))
	}

	@Test func emptySideSaysSoPlainly() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<p class=\"wl-empty\">No source you follow on the Right has covered this story.</p>"))
		#expect(!html.contains("No source you follow on the Left has covered this story."))
		#expect(ArticleCoverageSection.emptyColumnText(for: .center) == "No Center source you follow has covered this story.")
	}

	@Test func longColumnsCollapse() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<summary>and 1 more</summary>"))
		#expect(ArticleCoverageSection.moreEntriesText(12) == "and 12 more")
	}

	@Test func entriesLinkToTheirArticlesAndAreEscaped() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<span class=\"wl-source\">Tom &amp; Jerry Times</span>"))
		#expect(html.contains("<a class=\"wl-headline\" href=\"wireloom-coverage://article?accountID=acct&amp;articleID=a1\">Prices &lt;rise&gt; again</a>"))
		// The article being read has no link.
		#expect(html.contains("<span class=\"wl-headline\">The article being read</span>"))
	}

	@Test func sourcesWithNoLabelAreListedBelowTheColumns() {
		let html = ArticleCoverageSection.html(for: makeContent())

		#expect(html.contains("<h3 class=\"wl-column-title\">No Label · 1</h3>"))
		#expect(html.contains("<span class=\"wl-source\">Unlabelled Daily</span>"))
	}

	@Test func signatureChangesWithContent() {
		let html = ArticleCoverageSection.html(for: makeContent())
		let otherHTML = ArticleCoverageSection.html(for: makeContent(gapSide: nil))

		#expect(html == ArticleCoverageSection.html(for: makeContent()))
		#expect(html != otherHTML)
		#expect(!otherHTML.contains("wl-flag"))
	}

	// MARK: - CSS

	@Test func cssDefinesEveryLeanColourForLightAndDark() {
		let css = ArticleCoverageSection.css

		for position in LeanScalePosition.allCases {
			#expect(css.contains("--wl-\(position.cssName): \(position.lightHex);"))
			#expect(css.contains("--wl-\(position.cssName): \(position.darkHex);"))
			#expect(css.contains("#wireloomCoverage .wl-seg-\(position.cssName) { background-color: var(--wl-\(position.cssName)); }"))
		}
		#expect(css.contains("@media (prefers-color-scheme: dark)"))
		#expect(!css.contains("#coverage"))
		// The renderer’s macro processor must find nothing to substitute.
		#expect(!css.contains("[["))
	}

	// MARK: - Links

	@Test func linkEncodesBothIDs() {
		let link = ArticleCoverageSection.link(accountID: "a b", articleID: "https://x.y/?q=1&r=2")

		#expect(link == "wireloom-coverage://article?accountID=a%20b&articleID=https%3A%2F%2Fx%2Ey%2F%3Fq%3D1%26r%3D2")
	}

	@Test func coverageLinksAreRecognized() throws {
		let link = try #require(ArticleCoverageSection.link(accountID: "acct", articleID: "a1"))
		let url = try #require(URL(string: link))
		let webURL = try #require(URL(string: "https://example.com/article"))

		#expect(ArticleCoverageSection.isCoverageLink(url))
		#expect(ArticleCoverageSection.isCoverageLink(link))
		#expect(!ArticleCoverageSection.isCoverageLink(webURL))
		#expect(!ArticleCoverageSection.isCoverageLink("https://example.com/article"))
	}
}

private extension ArticleCoverageSectionTests {

	func makeContent(gapSide: CoverageGapSide? = .right) -> ArticleCoverageSection.Content {
		let summary = CoverageSummary(countsByPosition: [.left: 2, .leanLeft: 1, .center: 1], unlabelledCount: 1, gapSide: gapSide)

		let leftEntries = [
			ArticleCoverageSection.Entry(sourceName: "Tom & Jerry Times", headline: "Prices <rise> again", link: ArticleCoverageSection.link(accountID: "acct", articleID: "a1")),
			ArticleCoverageSection.Entry(sourceName: "Second Source", headline: "The article being read", link: nil),
			ArticleCoverageSection.Entry(sourceName: "Third Source", headline: "Third headline", link: ArticleCoverageSection.link(accountID: "acct", articleID: "a3")),
			ArticleCoverageSection.Entry(sourceName: "Fourth Source", headline: "Fourth headline", link: ArticleCoverageSection.link(accountID: "acct", articleID: "a4"))
		]
		let centerEntries = [
			ArticleCoverageSection.Entry(sourceName: "Center Source", headline: "Center headline", link: ArticleCoverageSection.link(accountID: "acct", articleID: "a5"))
		]
		let unlabelledEntries = [
			ArticleCoverageSection.Entry(sourceName: "Unlabelled Daily", headline: "Another headline", link: ArticleCoverageSection.link(accountID: "acct", articleID: "a6"))
		]

		let columns = [
			ArticleCoverageSection.Column(side: .left, entries: leftEntries),
			ArticleCoverageSection.Column(side: .center, entries: centerEntries),
			ArticleCoverageSection.Column(side: .right, entries: [])
		]
		return ArticleCoverageSection.Content(summary: summary, columns: columns, unlabelledEntries: unlabelledEntries, summaryBlock: nil)
	}
}
