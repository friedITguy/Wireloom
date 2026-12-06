# StorySummarizer

Wireloom's optional story summaries. A summary is written either on the device, by Apple's on-device model, or by Claude through the Anthropic Messages API with the user's own API key.

- `SummaryProviderChoice`: the user's choice (Local, Claude or Disabled), the choice in effect before they make one, and how the earlier on/off setting carries over.
- `SummaryArticle`: picks one article per source from a story, within a source limit, keeping every side.
- `SummaryLimits`: how much text a request may hold. Claude and the on-device model each have their own; the on-device model's context window is 4,096 tokens.
- `SummaryPrompt`: the instructions (a shorter wording for the on-device model) and the user message built from the articles.
- `StorySummarizer`: checks its input, then asks a `StorySummaryClient` once.
- `AnthropicMessagesClient`: the Anthropic client (`POST /v1/messages`).
- `OnDeviceSummaryClient` and `OnDeviceSummaryModel`: the on-device client and its availability, through Apple's Foundation Models framework (iOS 26 and macOS 26, on devices that support Apple Intelligence). It makes no network request.
- `SummaryFreshness`: whether a story has changed enough since its summary to make a new one.

Tests use fakes for both clients.

The Foundation Models framework is imported only where the SDK has it, and used only inside availability checks, so the package still loads on macOS 15 and iOS 18.

The package never stores the key and never logs it or a request body. The app keeps the key in the keychain and decides when a request may be made (see `StorySummaryController` in `Shared/Stories/`).
