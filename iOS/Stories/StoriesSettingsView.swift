//
//  StoriesSettingsView.swift
//  Wireloom
//
//  The Stories screen in Settings: how long a story stays open to new
//  articles, how readily coverage gaps are flagged, the list of every
//  feed's lean label, and the optional AI summaries (switch, API key and
//  model).
//

import SwiftUI
import StorySummarizer

struct StoriesSettingsView: View {

	@State private var clusteringWindow = StorySettings.clusteringWindow
	@State private var sensitivity = StorySettings.coverageGapSensitivity
	@State private var summariesEnabled = StorySummarySettings.isEnabled
	@State private var apiKey = StorySummaryAPIKey.current ?? ""
	@State private var summaryModel = StorySummarySettings.model
	@State private var apiKeyErrorMessage: String?
	@State private var isShowingIntroduction = false

	var body: some View {
		List {
			clusteringWindowSection
			sensitivitySection
			leanLabelsSection
			summariesSection
			introductionSection
		}
		.settingsAccentTint()
		.onDisappear {
			saveAPIKey()
		}
		.alert(Text("Could Not Save the API Key", comment: "Stories settings: title of the alert shown when the Anthropic API key cannot be saved"), isPresented: apiKeyErrorBinding) {
			Button {
				apiKeyErrorMessage = nil
			} label: {
				Text("OK", comment: "OK button")
			}
		} message: {
			Text(verbatim: apiKeyErrorMessage ?? "")
		}
		.navigationTitle(Text("Stories", comment: "Stories smart feed title"))
	}
}

private extension StoriesSettingsView {

	var clusteringWindowSection: some View {
		Section {
			Picker(selection: clusteringWindowBinding) {
				ForEach(StoryClusteringWindow.allCases, id: \.self) { window in
					Text(verbatim: window.name).tag(window)
				}
			} label: {
				Text("Group Articles Published Within", comment: "Stories settings: label of the story grouping window picker")
			}
		} footer: {
			Text("Articles about the same event become one story when they are published within this time of each other.", comment: "Stories preferences: explains the story grouping window")
		}
	}

	var sensitivitySection: some View {
		Section {
			Picker(selection: sensitivityBinding) {
				ForEach(CoverageGapSensitivity.allCases, id: \.self) { option in
					Text(verbatim: option.name).tag(option)
				}
			} label: {
				Text("Coverage Gap Sensitivity", comment: "Stories settings: label of the coverage gap sensitivity picker")
			}
		} footer: {
			Text(verbatim: sensitivity.explanation)
		}
	}

	var leanLabelsSection: some View {
		Section {
			NavigationLink {
				FeedLeanLabelsView()
					.settingsAccentTint()
			} label: {
				Text("Feed Lean Labels", comment: "Title of the screen that lists every feed with its lean label")
			}
		} footer: {
			Text("See every feed’s lean label, confirm the ones Wireloom suggested, and change or clear any of them.", comment: "Stories preferences: explains the Label Feeds button")
		}
	}

	/// Opens the introduction that was shown at first launch.
	var introductionSection: some View {
		Section {
			Button {
				isShowingIntroduction = true
			} label: {
				Text("How Stories Work", comment: "Stories settings: button that shows the introduction again")
			}
			.sheet(isPresented: $isShowingIntroduction) {
				StoryIntroductionScreen()
			}
		}
	}

	var summariesSection: some View {
		Section {
			Toggle(isOn: summariesEnabledBinding) {
				Text("Summarize Stories with Claude", comment: "Stories settings: switch that turns AI story summaries on")
			}
			SecureField(text: $apiKey, prompt: Text("Anthropic API Key", comment: "Stories settings: prompt in the Anthropic API key field")) {
				Text("Anthropic API Key", comment: "Stories settings: prompt in the Anthropic API key field")
			}
			.textInputAutocapitalization(.never)
			.autocorrectionDisabled()
			.onSubmit {
				saveAPIKey()
			}
			Picker(selection: summaryModelBinding) {
				ForEach(SummaryModel.allCases, id: \.self) { model in
					Text(verbatim: model.displayName).tag(model)
				}
			} label: {
				Text("Model", comment: "Stories settings: label of the Claude model picker for story summaries")
			}
		} header: {
			Text("Summaries", comment: "Stories settings: header of the AI story summaries section")
		} footer: {
			Text(verbatim: StorySummaryStrings.notice + "\n\n" + StorySummaryStrings.modelExplanation)
		}
	}

	var summariesEnabledBinding: Binding<Bool> {
		Binding {
			summariesEnabled
		} set: { newValue in
			summariesEnabled = newValue
			StorySummarySettings.isEnabled = newValue
		}
	}

	var summaryModelBinding: Binding<SummaryModel> {
		Binding {
			summaryModel
		} set: { newValue in
			summaryModel = newValue
			StorySummarySettings.model = newValue
		}
	}

	var apiKeyErrorBinding: Binding<Bool> {
		Binding {
			apiKeyErrorMessage != nil
		} set: { isPresented in
			if !isPresented {
				apiKeyErrorMessage = nil
			}
		}
	}

	/// Stores the key in the keychain, or removes it when the field is empty.
	func saveAPIKey() {
		do {
			try StorySummaryAPIKey.set(apiKey)
		} catch {
			apiKeyErrorMessage = error.localizedDescription
		}
	}

	var clusteringWindowBinding: Binding<StoryClusteringWindow> {
		Binding {
			clusteringWindow
		} set: { newValue in
			clusteringWindow = newValue
			StorySettings.clusteringWindow = newValue
		}
	}

	var sensitivityBinding: Binding<CoverageGapSensitivity> {
		Binding {
			sensitivity
		} set: { newValue in
			sensitivity = newValue
			StorySettings.coverageGapSensitivity = newValue
		}
	}
}
