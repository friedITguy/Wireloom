//
//  FeedInspectorViewController+Lean.swift
//  Wireloom
//
//  Adds a Lean row to the feed inspector in code, so the inspector's
//  storyboard stays as it is upstream. The row is the last one in the first
//  section, after the storyboard's own rows, and opens the lean picker.
//
//  The inspector's table has static cells, so the table view controller
//  answers for the storyboard's rows only. Every data source and delegate
//  method it would be asked about the Lean row is overridden, here or in
//  FeedInspectorViewController.swift, and answers for that row itself.
//

import UIKit
import Account

extension FeedInspectorViewController {

	/// The Lean row is in the section with the name and the switches.
	static let leanRowSection = 0

	/// The Lean row comes right after the storyboard's rows.
	var leanRowIndexPath: IndexPath {
		let staticRowCount = super.tableView(tableView, numberOfRowsInSection: Self.leanRowSection)
		return IndexPath(row: staticRowCount, section: Self.leanRowSection)
	}

	func leanCell() -> UITableViewCell {
		let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
		var content = UIListContentConfiguration.valueCell()
		content.text = NSLocalizedString("Lean", comment: "Title of the lean picker in the feed inspector")
		content.secondaryText = feed.leanState.summaryText
		cell.contentConfiguration = content
		cell.accessoryType = .disclosureIndicator
		return cell
	}

	func showLeanPicker() {
		let leanPickerViewController = FeedLeanPickerViewController(feed: feed)
		navigationController?.pushViewController(leanPickerViewController, animated: true)
	}

	// MARK: - UIViewController

	override func viewWillAppear(_ animated: Bool) {
		super.viewWillAppear(animated)
		// Coming back from the lean picker, the row shows the new label.
		let indexPath = leanRowIndexPath
		if tableView.numberOfSections > indexPath.section, tableView.numberOfRows(inSection: indexPath.section) > indexPath.row {
			tableView.reloadRows(at: [indexPath], with: .none)
		}
	}

	// MARK: - Table View

	override func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
		if indexPath == leanRowIndexPath {
			return UITableView.automaticDimension
		}
		return super.tableView(tableView, heightForRowAt: indexPath)
	}

	override func tableView(_ tableView: UITableView, indentationLevelForRowAt indexPath: IndexPath) -> Int {
		if indexPath == leanRowIndexPath {
			return 0
		}
		return super.tableView(tableView, indentationLevelForRowAt: indexPath)
	}
}
