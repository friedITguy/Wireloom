//
//  StorySummaryChoiceSections.swift
//  Wireloom
//
//  The list sections where the user chooses how story summaries are
//  written: Local, Claude or Disabled, with what the choice means under
//  it, and for Claude the API key and the model. Used by the Stories
//  settings and by the summary screen of the introduction.
//
//  The three choices are rows with a checkmark, as in the system's own
//  settings, and not a Picker, so that Local can be shown dimmed with the
//  reason under it on a device whose on-device model cannot be used.
//

import SwiftUI
import StorySummarizer

struct StorySummaryChoiceSections: View {

	@Bindable var model: StorySummaryChoiceModel

	var body: some View {
		Section {
			ForEach(SummaryProviderChoice.allCases, id: \.self) { option in
				choiceRow(for: option)
			}
		} header: {
			Text("Summaries", comment: "Stories settings: header of the AI story summaries section")
		} footer: {
			Text(verbatim: StorySummaryStrings.explanation(for: model.choice))
		}

		if model.choice == .claude {
			Section {
				SecureField(text: $model.apiKey, prompt: Text("Anthropic API Key", comment: "Stories settings: prompt in the Anthropic API key field")) {
					Text("Anthropic API Key", comment: "Stories settings: prompt in the Anthropic API key field")
				}
				.textInputAutocapitalization(.never)
				.autocorrectionDisabled()
				.onSubmit {
					model.saveAPIKey()
				}
				Picker(selection: summaryModelBinding) {
					ForEach(SummaryModel.allCases, id: \.self) { summaryModel in
						Text(verbatim: summaryModel.displayName).tag(summaryModel)
					}
				} label: {
					Text("Model", comment: "Stories settings: label of the Claude model picker for story summaries")
				}
			} footer: {
				Text(verbatim: StorySummaryStrings.modelExplanation)
			}
		}
	}
}

private extension StorySummaryChoiceSections {

	func choiceRow(for option: SummaryProviderChoice) -> some View {
		let isSelected = option == model.choice
		let canChoose = model.canChoose(option)
		return Button {
			model.choose(option)
		} label: {
			HStack {
				VStack(alignment: .leading, spacing: 2.0) {
					Text(verbatim: StorySummaryStrings.name(for: option))
						.foregroundStyle(canChoose ? Color.primary : Color.secondary)
					if option == .local, let reason = model.localUnavailableText {
						Text(verbatim: reason)
							.font(.footnote)
							.foregroundStyle(Color.secondary)
					}
				}
				Spacer()
				if isSelected {
					Image(systemName: "checkmark")
						.fontWeight(.semibold)
						.foregroundStyle(.tint)
						.accessibilityHidden(true)
				}
			}
			.contentShape(Rectangle())
		}
		.disabled(!canChoose)
		.accessibilityAddTraits(isSelected ? .isSelected : [])
	}

	var summaryModelBinding: Binding<SummaryModel> {
		Binding {
			model.summaryModel
		} set: { newValue in
			model.chooseModel(newValue)
		}
	}
}

extension View {

	/// Tells the user when the Anthropic API key could not be stored.
	func storySummaryAPIKeyAlert(_ model: StorySummaryChoiceModel) -> some View {
		let isPresented = Binding {
			model.apiKeyErrorMessage != nil
		} set: { isPresented in
			if !isPresented {
				model.apiKeyErrorMessage = nil
			}
		}
		return alert(Text("Could Not Save the API Key", comment: "Stories settings: title of the alert shown when the Anthropic API key cannot be saved"), isPresented: isPresented) {
			Button {
				model.apiKeyErrorMessage = nil
			} label: {
				Text("OK", comment: "OK button")
			}
		} message: {
			Text(verbatim: model.apiKeyErrorMessage ?? "")
		}
	}
}
