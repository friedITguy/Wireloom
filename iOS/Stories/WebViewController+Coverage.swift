//
//  WebViewController+Coverage.swift
//  Wireloom
//
//  Opens the article behind a link in the article view's Coverage section,
//  or asks for a story summary when the link is Summarize.
//

import UIKit
import Articles

extension WebViewController {

	/// Shows the article a Coverage section link points to. Returns false
	/// when `url` is not such a link, and true when it is, even if its
	/// article is gone and nothing could be shown.
	func showArticleForCoverageLink(_ url: URL) -> Bool {
		guard ArticleCoverageSection.isCoverageLink(url) else {
			return false
		}
		if ArticleCoverageSection.handleSummarizeLink(url) {
			return true
		}
		guard let linkedArticle = ArticleCoverageSection.article(forLink: url), let coordinator else {
			return true
		}
		coordinator.showArticle(withPath: linkedArticle.pathUserInfo)
		return true
	}
}
