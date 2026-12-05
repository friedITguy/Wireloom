//
//  ArticleCoverageSection+Summary.swift
//  Wireloom
//
//  The AI summary block in the article Coverage section, just above the
//  columns, and the Summarize links it holds. The block appears only when
//  story summaries are on. It reuses the section's styles where it can.
//

import Foundation
import RSCore

extension ArticleCoverageSection {

	private static let summarizeLinkHost = "summarize"
	private static let storyIDQueryName = "storyID"

	// MARK: - Links

	/// The link that asks for a summary of a story.
	static func summarizeLink(storyID: String) -> String? {
		guard let encodedStoryID = storyID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
			return nil
		}
		return "\(linkScheme)://\(summarizeLinkHost)?\(storyIDQueryName)=\(encodedStoryID)"
	}

	/// Handles a Summarize link by asking for the story's summary. Returns
	/// false when `url` is not a Summarize link.
	static func handleSummarizeLink(_ url: URL) -> Bool {
		guard isCoverageLink(url), url.host()?.lowercased() == summarizeLinkHost else {
			return false
		}
		let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
		if let storyID = queryItems?.first(where: { $0.name == storyIDQueryName })?.value, !storyID.isEmpty {
			StorySummaryController.shared.summarizeStory(withID: storyID)
		}
		return true
	}

	// MARK: - HTML

	static func summaryBlockHTML(for block: StorySummaryBlock) -> String {
		var lines = [String]()
		lines.append("<div class=\"wl-ai-summary\">")

		if !block.paragraphs.isEmpty {
			let heading = NSLocalizedString("AI-Generated Summary", comment: "Heading of the AI summary in an article’s Coverage section")
			lines.append("<h3 class=\"wl-column-title\">\(heading.escapingSpecialXMLCharacters)</h3>")
			for paragraph in block.paragraphs {
				lines.append("<p class=\"wl-ai-text\">\(paragraph.escapingSpecialXMLCharacters)</p>")
			}
		}

		let link = summarizeLink(storyID: block.storyID)
		switch block.status {
		case .notSummarized:
			let title = NSLocalizedString("Summarize", comment: "Link in an article’s Coverage section that asks Claude for a summary of the story")
			lines.append("<p class=\"wl-ai-note\">\(linkHTML(title, link: link))</p>")
		case .summarizing:
			let text = NSLocalizedString("Summarizing…", comment: "Shown in an article’s Coverage section while a story summary is being made")
			lines.append("<p class=\"wl-ai-note\">\(text.escapingSpecialXMLCharacters)</p>")
		case .summarized:
			var note = attributionText(modelName: block.modelName).escapingSpecialXMLCharacters
			if block.isOutOfDate {
				let outOfDate = NSLocalizedString("The story has changed since.", comment: "Shown after a story summary’s attribution when sources have joined or left the story since it was written")
				note += " " + outOfDate.escapingSpecialXMLCharacters
			}
			let title = NSLocalizedString("Summarize Again", comment: "Link in an article’s Coverage section that asks Claude for a new summary of the story")
			lines.append("<p class=\"wl-ai-note\">\(note) \(linkHTML(title, link: link))</p>")
		case .failed(let message):
			let title = NSLocalizedString("Try Again", comment: "Link in an article’s Coverage section that asks for a story summary again after a failure")
			lines.append("<p class=\"wl-ai-note\">\(message.escapingSpecialXMLCharacters) \(linkHTML(title, link: link))</p>")
		}

		lines.append("</div>")
		return lines.joined(separator: "\n")
	}

	/// "Written by Claude Opus 5.5 from these sources’ headlines and excerpts. It can contain mistakes."
	static func attributionText(modelName: String?) -> String {
		guard let modelName else {
			return NSLocalizedString("Written by Claude from these sources’ headlines and excerpts. It can contain mistakes.", comment: "Attribution under a story summary when the model is not known")
		}
		let format = NSLocalizedString("Written by %@ from these sources’ headlines and excerpts. It can contain mistakes.", comment: "Attribution under a story summary; %@ is the model’s name, such as “Claude Opus 5.5”")
		return String.localizedStringWithFormat(format, modelName)
	}

	// MARK: - CSS

	/// Added to the section's CSS. `#coverage` stands for the section's ID.
	static let summaryLayoutCSS = """
	#coverage .wl-ai-summary { margin: 0 0 1em 0; padding: 0; }
	#coverage .wl-ai-text { margin: 0 0 0.5em 0; padding: 0; }
	#coverage .wl-ai-note { margin: 0; padding: 0; opacity: 0.65; }
	"""
}

private extension ArticleCoverageSection {

	static func linkHTML(_ title: String, link: String?) -> String {
		guard let link else {
			return title.escapingSpecialXMLCharacters
		}
		return "<a href=\"\(link.escapingSpecialXMLCharacters)\">\(title.escapingSpecialXMLCharacters)</a>"
	}
}
