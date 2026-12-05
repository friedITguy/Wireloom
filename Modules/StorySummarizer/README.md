# StorySummarizer

Wireloom's optional story summaries, made with the Anthropic Messages API and the user's own API key.

- `SummaryArticle`: picks one article per source from a story, within the request limits in `SummaryLimits`.
- `SummaryPrompt`: the system prompt and the user message built from those articles.
- `StorySummarizer`: checks the key and articles, then sends one request through a `StorySummaryClient`.
- `AnthropicMessagesClient`: the real client (`POST /v1/messages`). Tests use a fake client.
- `SummaryFreshness`: whether a story has changed enough since its summary to make a new one.

The package never stores the key and never logs it or a request body. The app keeps the key in the keychain and decides when a request may be sent (see `StorySummaryController` in `Shared/Stories/`).
