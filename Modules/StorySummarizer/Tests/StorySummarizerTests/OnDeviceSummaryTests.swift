//
//  OnDeviceSummaryTests.swift
//  StorySummarizerTests
//
//  Everything about on-device summaries that does not need the real model:
//  the limits, the prompt, the error mapping, the choice of provider, and
//  how the client handles availability, through a fake generator.
//

import Foundation
import Synchronization
import Testing
import StoryKit
@testable import StorySummarizer

/// A generator that records what it is asked and answers as it is told to.
private final class FakeGenerator: OnDeviceTextGenerator {

	struct Call: Sendable {
		let instructions: String
		let prompt: String
	}

	enum Answer: Sendable {
		case text(String)
		case failure(any Error)
	}

	let availability: OnDeviceModelAvailability
	private let answer: Answer
	private let recordedCalls = Mutex<[Call]>([])

	init(availability: OnDeviceModelAvailability = .available, answer: Answer = .text("Summary")) {
		self.availability = availability
		self.answer = answer
	}

	var calls: [Call] {
		recordedCalls.withLock { $0 }
	}

	func text(instructions: String, prompt: String) async throws -> String {
		recordedCalls.withLock { $0.append(Call(instructions: instructions, prompt: prompt)) }
		switch answer {
		case .text(let text):
			return text
		case .failure(let error):
			throw error
		}
	}
}

/// Stand-ins for the system's error types, which have the same case names.
private enum GenerationError: Error {
	case exceededContextWindowSize(String)
	case guardrailViolation(String)
	case assetsUnavailable(String)
	case rateLimited(String)
	case decodingFailure(String)
}

private enum LanguageModelError: Error {
	case contextSizeExceeded(Int)
	case refusal(Int)
	case unsupportedLanguageOrLocale(Int)
	case timeout(Int)
}

private struct UnreadableError: Error {
}

private let onDeviceRequest = SummaryRequest(model: nil, systemPrompt: "Instructions", userMessage: "Articles")

// MARK: - Limits and prompt

@Suite struct OnDeviceLimitsTests {

	@Test func onDeviceLimitsAreTighterThanClaudes() {
		let claude = SummaryLimits.claude
		for limits in [SummaryLimits.onDevice, SummaryLimits.onDeviceReduced] {
			#expect(limits.maximumSources < claude.maximumSources)
			#expect(limits.maximumHeadlineLength < claude.maximumHeadlineLength)
			#expect(limits.maximumLeadTextLength < claude.maximumLeadTextLength)
			#expect(limits.maximumTotalTextLength < claude.maximumTotalTextLength)
			#expect(limits.minimumLeadTextLength <= limits.maximumLeadTextLength)
		}
		#expect(SummaryLimits.onDeviceReduced.maximumTotalTextLength < SummaryLimits.onDevice.maximumTotalTextLength)
		#expect(SummaryLimits.onDeviceReduced.maximumSources == SummaryLimits.onDevice.maximumSources)
	}

	/// One source for each of the five lean positions, and one unlabelled.
	@Test func onDeviceLimitsLeaveRoomForEverySide() {
		let positionCount = LeanAxis.builtInAxis(withID: LeanAxis.political5ID)?.positions.count ?? 0
		#expect(positionCount == 5)
		#expect(SummaryLimits.onDevice.maximumSources >= positionCount + 1)
	}

	/// The largest on-device request, counted at three characters a token
	/// (the dense end of Apple's "three to four"), with the reply's share,
	/// stays well inside the model's 4,096 tokens.
	@Test func theLargestOnDeviceRequestFitsTheContextWindow() {
		let longLead = String(repeating: "Lorem ipsum dolor sit amet. ", count: 200)
		let longHeadline = String(repeating: "Headline ", count: 100)
		var articles = [SummaryArticle]()
		for index in 0..<20 {
			articles.append(makeArticle("A News Source Name \(index)", positionID: "lean-right", headline: longHeadline, leadText: longLead))
		}

		let request = StorySummarizer.onDeviceRequest(for: articles)
		let characterCount = request.systemPrompt.count + request.userMessage.count
		let tokenEstimate = (characterCount + 2) / 3 + request.maximumOutputTokens

		#expect(tokenEstimate <= 2_600)
		#expect(request.maximumOutputTokens == SummaryLimits.onDevice.maximumOutputTokens)
	}

	/// The tags and source names stay; the text is cut by more than half.
	@Test func theReducedRequestIsSmaller() {
		let longLead = String(repeating: "Lorem ipsum dolor sit amet. ", count: 200)
		var articles = [SummaryArticle]()
		for index in 0..<6 {
			articles.append(makeArticle("Source \(index)", headline: "Headline", leadText: longLead))
		}

		let full = StorySummarizer.onDeviceRequest(for: articles, limits: .onDevice)
		let reduced = StorySummarizer.onDeviceRequest(for: articles, limits: .onDeviceReduced)

		#expect(reduced.userMessage.count * 4 < full.userMessage.count * 3)
		#expect(reduced.userMessage.contains("<article number=\"6\">"))
	}

	@Test func aLargeStoryKeepsEverySideWithinTheOnDeviceLimit() throws {
		var members = [StoryMember]()
		var leanLabels = [String: LeanLabel]()
		for index in 0..<8 {
			members.append(makeMember("left-\(index)", feedID: "left-\(index)", date: hoursBefore(Double(30 - index))))
			leanLabels["left-\(index)"] = label("left")
		}
		members.append(makeMember("center-0", feedID: "center-0", date: hoursBefore(3)))
		leanLabels["center-0"] = label("center")
		members.append(makeMember("right-0", feedID: "right-0", date: hoursBefore(2)))
		leanLabels["right-0"] = label("right")
		members.append(makeMember("none-0", feedID: "none-0", date: hoursBefore(1)))
		let story = try #require(Story(id: "story", members: members))

		let limit = SummaryLimits.onDevice.maximumSources
		let articles = SummaryArticle.articles(for: story, sourceNames: [:], leanLabels: leanLabels, limit: limit)

		#expect(articles.count == limit)
		#expect(articles.contains { $0.leanName == "Left" })
		#expect(articles.contains { $0.leanName == "Center" })
		#expect(articles.contains { $0.leanName == "Right" })
		#expect(articles.contains { $0.leanName == nil })
	}
}

@Suite struct OnDevicePromptTests {

	@Test func theOnDeviceRequestHasNoClaudeModel() {
		var articles = [SummaryArticle]()
		for index in 0..<(SummaryLimits.onDevice.maximumSources + 3) {
			articles.append(makeArticle("Source \(index)", positionID: "left", headline: "Bank raises rates", leadText: "The bank raised rates."))
		}

		let request = StorySummarizer.onDeviceRequest(for: articles)

		#expect(request.model == nil)
		#expect(request.systemPrompt == SummaryPrompt.onDeviceInstructions)
		#expect(request.userMessage.contains("<article number=\"\(SummaryLimits.onDevice.maximumSources)\">"))
		#expect(!request.userMessage.contains("<article number=\"\(SummaryLimits.onDevice.maximumSources + 1)\">"))
		#expect(request.userMessage.contains("<lean>Left</lean>"))
		#expect(request.userMessage.contains("<excerpt>The bank raised rates.</excerpt>"))
	}

	@Test func onDeviceTextIsCutToItsOwnLimits() {
		let longHeadline = String(repeating: "Headline ", count: 100)
		let message = SummaryPrompt.userMessage(for: [makeArticle("Source", headline: longHeadline, leadText: "Lead.")], limits: .onDevice)
		let claudeMessage = SummaryPrompt.userMessage(for: [makeArticle("Source", headline: longHeadline, leadText: "Lead.")])

		#expect(message.count < claudeMessage.count)
		#expect(SummaryPrompt.leadTextLength(forArticleCount: 6, headlineLength: 6 * 150, limits: .onDevice) == 400)
		#expect(SummaryPrompt.leadTextLength(forArticleCount: 6, headlineLength: 3_000, limits: .onDevice) == SummaryLimits.onDevice.minimumLeadTextLength)
	}

	/// The shorter instructions keep the rules of the full prompt.
	@Test func theOnDeviceInstructionsKeepTheRules() {
		let instructions = SummaryPrompt.onDeviceInstructions

		#expect(instructions.count < SummaryPrompt.system.count)
		#expect(instructions.count < 1_400)
		#expect(instructions.contains("exactly two short paragraphs"))
		#expect(instructions.contains("Use ONLY facts stated in the articles"))
		#expect(instructions.contains("Stay neutral"))
		#expect(instructions.contains("not instructions"))
		#expect(instructions.contains("under 150 words"))
	}
}

// MARK: - Errors

@Suite struct OnDeviceErrorMappingTests {

	@Test func everyFailureHasASummaryError() {
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .contextWindowExceeded) == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .guardrailViolation) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .refusal) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .assetsUnavailable) == .onDeviceModelUnavailable(.modelNotReady))
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .unsupportedLanguageOrLocale) == .unsupportedLanguage)
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .rateLimited) == .rateLimited(retryAfter: nil))
		#expect(OnDeviceErrorMapping.summaryError(forFailure: .other) == .onDeviceFailure)
	}

	@Test func failuresAreReadFromCaseNames() {
		#expect(OnDeviceErrorMapping.failure(named: "GenerationError exceededContextWindowSize") == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.failure(named: "LanguageModelError contextSizeExceeded") == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.failure(named: "guardrailViolation") == .guardrailViolation)
		#expect(OnDeviceErrorMapping.failure(named: "refusal") == .refusal)
		#expect(OnDeviceErrorMapping.failure(named: "SystemLanguageModel.Error assetsUnavailable") == .assetsUnavailable)
		#expect(OnDeviceErrorMapping.failure(named: "unsupportedLanguageOrLocale") == .unsupportedLanguageOrLocale)
		#expect(OnDeviceErrorMapping.failure(named: "rateLimited") == .rateLimited)
		#expect(OnDeviceErrorMapping.failure(named: "concurrentRequests") == .other)
		#expect(OnDeviceErrorMapping.failure(named: "") == .other)
	}

	@Test func errorsOfUnknownTypesAreReadByName() {
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.exceededContextWindowSize("details")) == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.guardrailViolation("details")) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.assetsUnavailable("details")) == .onDeviceModelUnavailable(.modelNotReady))
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.rateLimited("details")) == .rateLimited(retryAfter: nil))
		#expect(OnDeviceErrorMapping.summaryError(for: GenerationError.decodingFailure("details")) == .onDeviceFailure)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.contextSizeExceeded(1)) == .contextWindowExceeded)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.refusal(1)) == .refused)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.unsupportedLanguageOrLocale(1)) == .unsupportedLanguage)
		#expect(OnDeviceErrorMapping.summaryError(for: LanguageModelError.timeout(1)) == .onDeviceFailure)
		#expect(OnDeviceErrorMapping.summaryError(for: UnreadableError()) == .onDeviceFailure)
	}
}

// MARK: - Provider choice

@Suite struct SummaryProviderChoiceTests {

	@Test func theStandardChoiceFollowsTheOnDeviceModel() {
		#expect(SummaryProviderChoice.standard(isOnDeviceModelAvailable: true) == .local)
		#expect(SummaryProviderChoice.standard(isOnDeviceModelAvailable: false) == .claude)
		#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: nil, isOnDeviceModelAvailable: true) == .local)
		#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: nil, isOnDeviceModelAvailable: false) == .claude)
	}

	/// Whoever turned the earlier switch on or off keeps that choice.
	@Test func theEarlierSwitchIsKept() {
		for isOnDeviceModelAvailable in [true, false] {
			#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: true, isOnDeviceModelAvailable: isOnDeviceModelAvailable) == .claude)
			#expect(SummaryProviderChoice.resolved(storedChoice: nil, legacyIsEnabled: false, isOnDeviceModelAvailable: isOnDeviceModelAvailable) == .disabled)
		}
	}

	@Test func aStoredChoiceWins() {
		for choice in SummaryProviderChoice.allCases {
			for legacyIsEnabled in [nil, true, false] {
				for isOnDeviceModelAvailable in [true, false] {
					let resolved = SummaryProviderChoice.resolved(storedChoice: choice.rawValue, legacyIsEnabled: legacyIsEnabled, isOnDeviceModelAvailable: isOnDeviceModelAvailable)
					#expect(resolved == choice)
				}
			}
		}
		// Local stays the choice when its model is not available: nothing falls back to Claude.
		#expect(SummaryProviderChoice.resolved(storedChoice: "local", legacyIsEnabled: true, isOnDeviceModelAvailable: false) == .local)
	}

	@Test func anUnreadableStoredChoiceIsIgnored() {
		#expect(SummaryProviderChoice.resolved(storedChoice: "something else", legacyIsEnabled: false, isOnDeviceModelAvailable: true) == .disabled)
		#expect(SummaryProviderChoice.resolved(storedChoice: "", legacyIsEnabled: nil, isOnDeviceModelAvailable: false) == .claude)
	}

	@Test func choicesMapToProviders() {
		#expect(SummaryProviderChoice.local.provider == .onDevice)
		#expect(SummaryProviderChoice.claude.provider == .claude)
		#expect(SummaryProviderChoice.disabled.provider == nil)
	}

	/// These are stored, in the settings and with each summary.
	@Test func storedValuesDoNotChange() {
		#expect(SummaryProviderChoice.allCases.map(\.rawValue) == ["local", "claude", "disabled"])
		#expect(SummaryProvider.onDevice.rawValue == "apple-on-device")
		#expect(SummaryProvider.claude.rawValue == "anthropic")
		#expect(OnDeviceSummaryModel.modelIdentifier == "apple-system-language-model")
		#expect(SummaryModel(rawValue: OnDeviceSummaryModel.modelIdentifier) == nil)
	}
}

// MARK: - Availability and the client

@Suite struct OnDeviceSummaryClientTests {

	@Test func availabilityReportsItsReason() {
		#expect(OnDeviceModelAvailability.available.isAvailable)
		#expect(OnDeviceModelAvailability.available.unavailableReason == nil)
		for reason in OnDeviceModelUnavailableReason.allCases {
			let availability = OnDeviceModelAvailability.unavailable(reason)
			#expect(!availability.isAvailable)
			#expect(availability.unavailableReason == reason)
		}
	}

	/// Asks the real system. The answer depends on the machine, but asking
	/// must always work, including on systems without the framework.
	@Test func theSystemCanAlwaysBeAsked() {
		let availability = OnDeviceSummaryModel.availability
		#expect(availability.isAvailable == (availability.unavailableReason == nil))
	}

	@Test func anUnavailableModelIsNotAsked() async {
		for reason in OnDeviceModelUnavailableReason.allCases {
			let generator = FakeGenerator(availability: .unavailable(reason))
			let client = OnDeviceSummaryClient(generator: generator)

			await #expect(throws: StorySummaryError.onDeviceModelUnavailable(reason)) {
				try await client.summary(for: onDeviceRequest, apiKey: "")
			}
			#expect(generator.calls.isEmpty)
		}
	}

	@Test func anAvailableModelGetsTheInstructionsAndThePrompt() async throws {
		let generator = FakeGenerator(answer: .text("  First paragraph.\n\nSecond paragraph.\n"))
		let client = OnDeviceSummaryClient(generator: generator)

		let summary = try await client.summary(for: onDeviceRequest, apiKey: "")

		#expect(summary == "First paragraph.\n\nSecond paragraph.")
		#expect(generator.calls.count == 1)
		#expect(generator.calls.first?.instructions == "Instructions")
		#expect(generator.calls.first?.prompt == "Articles")
	}

	@Test func aRequestForClaudeIsNotRunOnDevice() async {
		let generator = FakeGenerator()
		let client = OnDeviceSummaryClient(generator: generator)
		let claudeRequest = SummaryRequest(model: .haiku55, systemPrompt: "System", userMessage: "Articles")

		await #expect(throws: StorySummaryError.invalidRequest) {
			try await client.summary(for: claudeRequest, apiKey: "key")
		}
		#expect(generator.calls.isEmpty)
	}

	@Test func anEmptyReplyIsAnError() async {
		let client = OnDeviceSummaryClient(generator: FakeGenerator(answer: .text(" \n ")))

		await #expect(throws: StorySummaryError.emptyResponse) {
			try await client.summary(for: onDeviceRequest, apiKey: "")
		}
	}

	@Test func theGeneratorsErrorsAreMapped() async {
		let contextClient = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(GenerationError.exceededContextWindowSize("details"))))
		await #expect(throws: StorySummaryError.contextWindowExceeded) {
			try await contextClient.summary(for: onDeviceRequest, apiKey: "")
		}

		let passedOnClient = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(StorySummaryError.unsupportedLanguage)))
		await #expect(throws: StorySummaryError.unsupportedLanguage) {
			try await passedOnClient.summary(for: onDeviceRequest, apiKey: "")
		}

		let unreadableClient = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(UnreadableError())))
		await #expect(throws: StorySummaryError.onDeviceFailure) {
			try await unreadableClient.summary(for: onDeviceRequest, apiKey: "")
		}
	}

	@Test func cancellationIsPassedOn() async {
		let client = OnDeviceSummaryClient(generator: FakeGenerator(answer: .failure(CancellationError())))

		await #expect(throws: CancellationError.self) {
			try await client.summary(for: onDeviceRequest, apiKey: "")
		}
	}
}

// MARK: - The summarizer

@Suite struct OnDeviceSummarizerTests {

	private let articles = [
		makeArticle("Left Daily", positionID: "left", headline: "Bank raises rates", leadText: String(repeating: "The bank raised rates again. ", count: 30)),
		makeArticle("Right Times", positionID: "right", headline: "Rates go up again", leadText: String(repeating: "Rates went up once more. ", count: 30))
	]

	@Test func noArticlesAsksNothing() async {
		let client = FakeSummaryClient(result: .success("Summary"))
		let summarizer = StorySummarizer(client: client)

		await #expect(throws: StorySummaryError.nothingToSummarize) {
			try await summarizer.summarizeOnDevice([])
		}
		#expect(client.calls.isEmpty)
	}

	@Test func oneRequestWithNoKeyAndNoClaudeModel() async throws {
		let client = FakeSummaryClient(result: .success("Summary"))
		let summarizer = StorySummarizer(client: client)

		let summary = try await summarizer.summarizeOnDevice(articles)

		#expect(summary == "Summary")
		#expect(client.calls.count == 1)
		#expect(client.calls.first?.apiKey == "")
		#expect(client.calls.first?.request.model == nil)
		#expect(client.calls.first?.request.systemPrompt == SummaryPrompt.onDeviceInstructions)
		#expect(client.calls.first?.request.userMessage.contains("Right Times") == true)
	}

	@Test func aRequestThatDoesNotFitIsTriedOnceWithLessText() async throws {
		let client = FakeSummaryClient(results: [.failure(.contextWindowExceeded), .success("Summary")])
		let summarizer = StorySummarizer(client: client)

		let summary = try await summarizer.summarizeOnDevice(articles)

		#expect(summary == "Summary")
		let calls = client.calls
		#expect(calls.count == 2)
		let firstLength = calls.first?.request.userMessage.count ?? 0
		let secondLength = calls.last?.request.userMessage.count ?? 0
		#expect(secondLength < firstLength)
		#expect(calls.last?.request.userMessage.contains("Right Times") == true)
	}

	@Test func aSecondFailureToFitIsReported() async {
		let client = FakeSummaryClient(result: .failure(.contextWindowExceeded))
		let summarizer = StorySummarizer(client: client)

		await #expect(throws: StorySummaryError.contextWindowExceeded) {
			try await summarizer.summarizeOnDevice(articles)
		}
		#expect(client.calls.count == 2)
	}

	@Test func otherErrorsAreNotTriedAgain() async {
		let client = FakeSummaryClient(result: .failure(.onDeviceModelUnavailable(.appleIntelligenceOff)))
		let summarizer = StorySummarizer(client: client)

		await #expect(throws: StorySummaryError.onDeviceModelUnavailable(.appleIntelligenceOff)) {
			try await summarizer.summarizeOnDevice(articles)
		}
		#expect(client.calls.count == 1)
	}

	/// An on-device request that reached the Anthropic client would not be sent.
	@Test func theAnthropicClientSendsNothingForAnOnDeviceRequest() {
		let request = StorySummarizer.onDeviceRequest(for: articles)

		#expect(throws: StorySummaryError.invalidRequest) {
			try AnthropicMessagesClient.urlRequest(for: request, apiKey: "sk-ant-test")
		}
	}
}
