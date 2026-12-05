//
//  StorySettings.swift
//  Wireloom
//
//  The two story settings the user can change: how long a story stays open
//  to new articles, and how readily a story is flagged as a coverage gap.
//

import Foundation
import StoryKit

/// How far apart in time two articles can be and still be grouped into one
/// story. The raw value is the number of hours.
enum StoryClusteringWindow: Int, CaseIterable, Sendable, Hashable {
	case oneDay = 24
	case twoDays = 48
	case threeDays = 72
	case fiveDays = 120
	case oneWeek = 168

	static let standard = StoryClusteringWindow.threeDays

	var timeInterval: TimeInterval {
		TimeInterval(rawValue) * 60.0 * 60.0
	}

	var name: String {
		switch self {
		case .oneDay:
			NSLocalizedString("1 day", comment: "Story grouping window")
		case .twoDays:
			NSLocalizedString("2 days", comment: "Story grouping window")
		case .threeDays:
			NSLocalizedString("3 days", comment: "Story grouping window")
		case .fiveDays:
			NSLocalizedString("5 days", comment: "Story grouping window")
		case .oneWeek:
			NSLocalizedString("1 week", comment: "Story grouping window")
		}
	}
}

/// How readily a story is flagged as a coverage gap.
enum CoverageGapSensitivity: String, CaseIterable, Sendable, Hashable {
	case low
	case standard
	case high

	var configuration: CoverageGapConfiguration {
		switch self {
		case .low:
			CoverageGapConfiguration(minimumLabelledSources: 4, minimumCoveringShare: 0.75)
		case .standard:
			CoverageGapConfiguration.standard
		case .high:
			CoverageGapConfiguration(minimumLabelledSources: 2, minimumCoveringShare: 0.5)
		}
	}

	var name: String {
		switch self {
		case .low:
			NSLocalizedString("Low", comment: "Coverage gap sensitivity")
		case .standard:
			NSLocalizedString("Standard", comment: "Coverage gap sensitivity")
		case .high:
			NSLocalizedString("High", comment: "Coverage gap sensitivity")
		}
	}

	/// One sentence that says what the setting does.
	var explanation: String {
		switch self {
		case .low:
			NSLocalizedString("Flags a story when at least 4 labelled sources cover it, none of them on one side, and at least three quarters of them on the other.", comment: "Explains the Low coverage gap sensitivity")
		case .standard:
			NSLocalizedString("Flags a story when at least 3 labelled sources cover it, none of them on one side, and most of them on the other.", comment: "Explains the Standard coverage gap sensitivity")
		case .high:
			NSLocalizedString("Flags a story when at least 2 labelled sources cover it, none of them on one side, and at least half of them on the other.", comment: "Explains the High coverage gap sensitivity")
		}
	}
}

@MainActor enum StorySettings {

	private static let clusteringWindowKey = "storyClusteringWindowHours"
	private static let coverageGapSensitivityKey = "coverageGapSensitivity"

	/// Changing it regroups recent articles with the new window.
	static var clusteringWindow: StoryClusteringWindow {
		get {
			StoryClusteringWindow(rawValue: UserDefaults.standard.integer(forKey: clusteringWindowKey)) ?? .standard
		}
		set {
			guard newValue != clusteringWindow else {
				return
			}
			UserDefaults.standard.set(newValue.rawValue, forKey: clusteringWindowKey)
			StoryCoordinator.shared.clusteringWindowDidChange()
		}
	}

	static var coverageGapSensitivity: CoverageGapSensitivity {
		get {
			UserDefaults.standard.string(forKey: coverageGapSensitivityKey).flatMap(CoverageGapSensitivity.init(rawValue:)) ?? .standard
		}
		set {
			guard newValue != coverageGapSensitivity else {
				return
			}
			UserDefaults.standard.set(newValue.rawValue, forKey: coverageGapSensitivityKey)
			StoryCoordinator.shared.coverageGapDetector = CoverageGapDetector(configuration: newValue.configuration)
		}
	}
}
