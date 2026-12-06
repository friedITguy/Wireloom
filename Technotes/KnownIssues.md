# Known issues

What is unfinished, unverified or limited in Wireloom, gathered from the plan and the code. Update it as items are fixed.

## Not yet verified

- **The iOS app has never been launched**, on a device or the simulator. It builds and passes its unit tests. The iOS lean picker and the iOS Feed Lean Labels screen still await the owner's review.
- **Clustering quality on real feeds has not been measured.** The thresholds (join 0.25, merge 0.20, embedding weight 0.9) were tuned against a test set of invented headlines (precision 0.95, recall 0.84 to 0.86 there). With 10 real feeds, the pipeline formed stories as expected, but whether those stories are right was only looked at by eye.
- **Performance on large libraries is unmeasured.** The changes in `StoryPipelinePerformance.md` were reasoned from the code, not timed.
- **AI summaries with Claude** have been compiled and unit-tested with a fake client only. No request has been made to Anthropic's API from the app, so the request format, error handling and summary quality are untested against the real service.
- **Local AI summaries** (Apple's on-device model, through the Foundation Models framework) were written against Apple's documentation and have never been compiled or run. They cannot run on the development Mac (Intel, macOS 15) or in the iOS simulator on it, so they can be tested only on an iPhone that supports Apple Intelligence. Unknown until then: the quality of the summaries from the shorter on-device prompt, whether the limits (6 sources, 400 characters of each excerpt) leave enough room in the model's 4,096-token context window for languages other than English, how long a summary takes, and which errors the system reports on the installed iOS version. The code was written for the iOS 26.2 SDK; a newer SDK marks the error type it uses as deprecated, which is an error in this project's builds until the code is updated.

## Interface

- **Mac column layout.** The multi-column article list shows story coverage in its own "Coverage" column, which is always present and does not sort.
- **Stories list.** Each story is listed by its most recent article. When another source covers the story, the row changes to that newer article, so a story you have read shows as unread again.
- **Mark All as Read** in Stories and Coverage Gaps marks every source's unread article in the listed stories, not only the listed article. Marking one article as read marks only that article.
- **The introduction** can be reopened on iOS from Settings > Stories > How Stories Work. On the Mac it can only be reopened from the Debug menu. Both include the AI summaries screen.
- **Local summaries on a device that cannot use them.** The Local choice stays in the list, dimmed, with the reason. In the Mac introduction sheet the reason is under the three choices, and whether the Local radio button is dimmed there has not been seen; it cannot be chosen either way.
- **The Mac Stories settings pane changes height** when the summary choice changes, because the API key and model rows show only with Claude. The Mac introduction's summary sheet keeps one size and leaves empty space when Local or Disabled is chosen.
- **A summary's source can differ from the current choice.** A summary written by Claude stays, with its line saying so, after you switch to Local, until you choose Summarize Again; and the other way round.
- **The on-device model can decline a story in its own words.** When it does, its reply is shown as the summary, because the system gives no way to tell the two apart.
- **Lean colour contrast.** Three light-mode lean colours (Lean Left, Center, Lean Right) have less than 3:1 contrast against white. No text is drawn in those colours, and the coverage is always available in words.
- The Mac Advanced settings still show NetNewsWire's update controls (release or test builds, check automatically). They do nothing, because updates are off.
- Wireloom Help opens Wireloom's user guide on GitHub, which links to NetNewsWire's help for the shared features. The help buttons in a few secondary windows (activity log, error log, account statistics) still open NetNewsWire's help pages. The Help menu still has two upstream items: "How to Support NetNewsWire" and "Add NetNewsWire News Feed". The forum item was removed, because the repository has no Discussions; add it back if Discussions is turned on.
- The first launch subscribes to the NetNewsWire Blog, as the only default feed.

## Stories and coverage

- Grouping can join two different events whose headlines share many words and names, and can keep one event apart when outlets word it differently. Two articles from the same feed are never compared directly.
- Articles in different languages are never grouped together. Short articles whose language cannot be told are compared with all languages.
- Coverage Gaps only reflect the feeds you follow and have labelled. With few feeds on one side, many stories are flagged. Unlabelled feeds count as sources but not toward either side.
- The Apple sentence embedder (hidden default `StoryEmbedder`, see `HiddenPrefs.md`) is off: its thresholds are untuned, and it turns off most of the faster candidate search.
- On first launch, only articles already inside the grouping window are grouped, and at most the newest 20,000 of them.
- Changing the grouping window restarts the story pipeline. A longer window also groups recent articles that were too old for the previous one; a shorter one archives stories that no longer fit.

## Lean labels

- **Labels are not synced between devices**, or to sync services or iCloud. Only OPML export and import carry them. If a sync service removes a feed and adds it back, its label is lost.
- The starter list is an editorial compilation of about 85 outlets, approved by the owner. It is US-centred, uses one left-right axis, and needs reviewing at least once a year. See `SourceLeanSuggestions.md`.
- Feeds hosted on a third-party domain (FeedBurner, Substack, a CDN) only get a suggestion through their home page's domain.

## Builds and distribution

- **Free personal team limits**: no iCloud sync, push or iCloud key-value storage; Feedbin, Feedly, Inoreader and reader view hidden; profiles expire after 7 days; 10 App IDs per 7 days; 3 apps per iOS device. Debug builds skip the shared app group, so the share extensions, Safari extension and iOS widget get no data from the app in Debug. See `WireloomLocalBuild.md`.
- No update feed, no crash report server, no distribution channel chosen. See `Releasing.md`.
- The version and build numbers are still NetNewsWire's (7.4b1 / 7.4, build 7245).
- The Xcode project, schemes, test plans and some file names keep their NetNewsWire names, to keep merges from upstream simple.
- CI (`.github/workflows/ci.yml`) is kept working but has not run on the fork: GitHub Actions must be enabled for the repository, and it assumes upstream's runner image (`macos-26`) and Xcode 26.6.

## Performance and memory

See `StoryPipelinePerformance.md` for detail. In short:

- Stories from the last 30 days, with each article's title and up to 400 characters of text, are kept in memory.
- Once an hour, maintenance loads every tracked article (up to 30 days of them) from the articles databases to check it still exists.
- The Stories and Coverage Gaps unread counts load the listed article of every story, for each account, whenever stories change.
