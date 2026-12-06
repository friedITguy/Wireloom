//
//  StorySummaryIntroductionSheet.swift
//  Wireloom
//
//  The introduction's screen for AI summaries on Mac: a sheet where the
//  user chooses Local, Claude or Disabled. With Claude it shows the API key
//  field, the model and the notice about what is sent; with Local, that
//  summaries are written on this Mac; with Disabled, that they are off. It
//  follows the introduction's first sheet, and is shown once by itself to
//  people who saw the introduction before it had this screen. See
//  StoryIntroductionSheet.swift for how it is presented.
//

import SwiftUI
import StorySummarizer

struct StorySummaryIntroductionSheetView: View {

	@Bindable var model: StorySummaryChoiceModel
	/// Why Local cannot be chosen, as it was when the sheet opened. Nil when it can.
	let localUnavailableText: String?
	let done: () -> Void

	var body: some View {
		VStack(alignment: .leading, spacing: 0.0) {
			VStack(alignment: .leading, spacing: 16.0) {
				Text(verbatim: StorySummaryStrings.introductionTitle)
					.font(.title2)
					.bold()
					.accessibilityAddTraits(.isHeader)
				Text(verbatim: StorySummaryStrings.introductionText)
					.fixedSize(horizontal: false, vertical: true)
				choicePicker
				chosenDetails
				Text(verbatim: StorySummaryStrings.introductionSettingsNote)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
			.padding(20.0)
			Divider()
			HStack {
				Spacer()
				Button {
					finish()
				} label: {
					Text("Done", comment: "Done")
				}
				.keyboardShortcut(.defaultAction)
			}
			.padding(12.0)
		}
		.frame(width: 480.0)
		.onExitCommand {
			finish()
		}
		.alert(Text("Could Not Save the API Key", comment: "Stories settings: title of the alert shown when the Anthropic API key cannot be saved"), isPresented: apiKeyErrorBinding) {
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

private extension StorySummaryIntroductionSheetView {

	/// The three choices as radio buttons. Local is dimmed when it cannot
	/// be chosen, with the reason under the buttons; the model also refuses it.
	var choicePicker: some View {
		VStack(alignment: .leading, spacing: 6.0) {
			Picker(selection: choiceBinding) {
				ForEach(SummaryProviderChoice.allCases, id: \.self) { option in
					Text(verbatim: StorySummaryStrings.name(for: option))
						.tag(option)
						.selectionDisabled(!model.canChoose(option))
				}
			} label: {
				Text("Summaries:", comment: "Stories preferences: label of the choice of how AI story summaries are written")
			}
			.pickerStyle(.radioGroup)
			.labelsHidden()
			if let localUnavailableText {
				Text("Local is not available. \(localUnavailableText)", comment: "Story summaries introduction on Mac: shown under the choices when Local cannot be chosen; the placeholder is the reason, a full sentence")
					.font(.callout)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
		}
	}

	/// What goes with each choice. All three are laid out, and only the
	/// chosen one shows, so the sheet keeps one size whatever is chosen.
	var chosenDetails: some View {
		ZStack(alignment: .topLeading) {
			ForEach(SummaryProviderChoice.allCases, id: \.self) { option in
				let isChosen = option == model.choice
				details(for: option)
					.opacity(isChosen ? 1.0 : 0.0)
					.disabled(!isChosen)
					.allowsHitTesting(isChosen)
					.accessibilityHidden(!isChosen)
			}
		}
	}

	@ViewBuilder func details(for option: SummaryProviderChoice) -> some View {
		switch option {
		case .local, .disabled:
			explanation(StorySummaryStrings.explanation(for: option))
		case .claude:
			VStack(alignment: .leading, spacing: 12.0) {
				Form {
					SecureField(text: $model.apiKey, prompt: Text("Paste your API key", comment: "Stories preferences: placeholder in the Anthropic API key field")) {
						Text("Anthropic API key:", comment: "Stories preferences: label of the Anthropic API key field")
					}
					.onSubmit {
						model.saveAPIKey()
					}
					Picker(selection: summaryModelBinding) {
						ForEach(SummaryModel.allCases, id: \.self) { summaryModel in
							Text(verbatim: summaryModel.displayName).tag(summaryModel)
						}
					} label: {
						Text("Model:", comment: "Stories preferences: label of the Claude model popup for story summaries")
					}
				}
				explanation(StorySummaryStrings.claudeNotice)
				explanation(StorySummaryStrings.modelExplanation)
			}
		}
	}

	func explanation(_ text: String) -> some View {
		Text(verbatim: text)
			.font(.callout)
			.foregroundStyle(.secondary)
			.fixedSize(horizontal: false, vertical: true)
			.frame(maxWidth: .infinity, alignment: .leading)
	}

	var choiceBinding: Binding<SummaryProviderChoice> {
		Binding {
			model.choice
		} set: { newValue in
			model.choose(newValue)
		}
	}

	var summaryModelBinding: Binding<SummaryModel> {
		Binding {
			model.summaryModel
		} set: { newValue in
			model.chooseModel(newValue)
		}
	}

	var apiKeyErrorBinding: Binding<Bool> {
		Binding {
			model.apiKeyErrorMessage != nil
		} set: { isPresented in
			if !isPresented {
				model.apiKeyErrorMessage = nil
			}
		}
	}

	/// Stores the key, if one was typed, and the choice, then closes the
	/// sheet. The sheet stays open when the key could not be stored. No key
	/// is needed to finish.
	func finish() {
		model.saveAPIKey()
		guard model.apiKeyErrorMessage == nil else {
			return
		}
		model.confirmChoice()
		done()
	}
}
