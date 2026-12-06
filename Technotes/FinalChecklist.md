# Wireloom: final checklist

Everything from Phases 5 and 6 landed on `wireloom` on 2026-12-05 without being compiled, linted or run. This is the one list of things for the owner to check. Work top to bottom; stop and report at the first failure in part 1.

## 1. Build check

```bash
git checkout wireloom && git pull
buildscripts/wireloom-verify.sh
```

Paste `verify-report.txt` back. Three leads' work meets the compiler here for the first time, so one or two fix rounds are likely. The first run is slow, because the script now builds in its own folder.

## 2. Mac walkthrough

Run the `NetNewsWire` scheme from Xcode (Product > Clean Build Folder first). The Debug bundle identifier is `io.lionsharetech.Wireloom-DEBUG`.

1. **Introduction.** A "Welcome to Wireloom" sheet appears once on the main window. Try "Label Feeds…" and "Done". To see it again: Debug > Show Introduction.
2. **Stories order.** Select Stories, sorted by date. Stories with the newest article come first.
3. **Column layout.** Choose View > Use Column Layout. The article list moves above the article and becomes a table with column headers, like Mail. The thing to check is the table itself: there should be a "Coverage" column at the right, showing the bar, the source count and any flag for rows in a multi-source story, and empty for other rows. Select a row; make the column narrower.
4. **Tooltip.** In the standard layout, hover a coverage line for the breakdown in words.
5. **Show and hide.** Settings > Stories: untick "Show Coverage Gaps", check the sidebar, tick it again.
6. **Mark All as Read** in Stories: the badge clears, other sources' articles stay unread in their own feeds, and Undo restores.
7. **Help menu.** The Forum item is gone.
8. **Summaries, off.** Settings > Stories shows the new summary rows with the switch off. Open a multi-source article: the Coverage section is unchanged.
9. **Summaries, on, no key.** Turn the switch on. "Summarize" appears in the Coverage section; choosing it shows a message that there is no key.
10. **Summaries, with a key.** Paste an Anthropic API key and press Return. Choose Summarize: "Summarizing…", then the summary under "AI-Generated Summary". This is the first real request the app has ever made to the API, and it costs a few cents on your key with the default model.
11. **Cache.** Quit and relaunch: the summary is still there with no new request.
12. **Wrong key.** Enter a wrong key and choose Summarize Again: a bad-key message appears. Then turn the switch off: the summary block disappears.
13. **Performance.** If you have a large set of feeds, note how long the first launch after a fresh install takes and whether the app stays responsive. Steps for measuring are in `StoryPipelinePerformance.md`.
14. **VoiceOver** (optional): a row with a coverage line is read once, and the Stories settings popups have names.

## 3. iOS walkthrough

The iOS app has never been launched. Run the `NetNewsWire-iOS` scheme on the iPhone 17 simulator. The Debug bundle identifier is `io.lionsharetech.Wireloom.iOS-DEBUG`.

1. **It launches**, with the Wireloom icon, and the introduction sheet appears. Open "Feed Lean Labels", go back, tap Done.
2. **Add feeds** (or import the OPML you exported from the Mac, which carries the lean labels) and refresh.
3. **Sidebar.** Stories and Coverage Gaps are under Smart Feeds.
4. **Article list.** Rows in a multi-source story show the bar, the source count and possibly the flag.
5. **Article.** Open one, scroll to Coverage, tap a source headline.
6. **Feed inspector, the highest-risk screen.** Long-press a feed > Get Info. Scroll, tap every row, tap Lean, pick a position, go back and confirm the row updated. If the Lean row is missing, tell me: that is the built-in safety fallback, not a crash, and it logs "Lean row left out".
7. **Settings > Stories.** Both pickers, Feed Lean Labels, How Stories Work, and the summary rows (same steps as Mac items 8 to 12).
8. **Settings > Sidebar.** Toggle Show Stories and Show Coverage Gaps.
9. **Large text.** In the simulator's Settings app, raise the text size to an accessibility size. The coverage line should stack and wrap.
10. **Dark mode.**
11. **Widget.** Send the app to the background, long-press the Home Screen, +, Wireloom, Top Stories, medium and large. In a Debug build on a free personal team the widget may show only its empty state, because Debug builds skip the shared container. That is expected, and means the widget cannot be fully checked until there is a signed non-Debug build.

## 4. Decisions that need approval

Built in the plainest standard way and waiting for a yes, a no or a change.

**Still pending from Phase 4 (iOS)**
- The iOS lean picker: a list of the five positions with a colour dot per row.
- The iOS Feed Lean Labels screen.

**Summaries**
- Default model: Claude Opus 5.5 (a few cents per summary). Claude Haiku 5.5 is about 40 times cheaper and probably good enough for two short paragraphs. The user can choose either way; this is only which is preselected.
- Refusal fallback: if the chosen model declines a story, the request lets Anthropic's API retry on another model in the same call.
- The notice text: "When this is on, choosing Summarize in an article's Coverage section sends that story's headlines and article excerpts, with their source names and lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent while this is off. Summaries are written by AI and can contain mistakes."
- The summary block: placed after the bar and count line and above the columns; heading "AI-Generated Summary"; a dimmed note naming the model; links "Summarize", "Summarize Again" and "Try Again".
- Control labels: "Summarize stories with Claude", "Anthropic API key:", "Model:".
- The prompt sent to the model (in `Modules/StorySummarizer/Sources/StorySummarizer/SummaryPrompt.swift`).

**Introduction**
- Title "Welcome to Wireloom", three topics with system symbols, and this text:
  - Stories: "When several of your feeds report the same event, Wireloom groups their articles into one story. The article list shows how many sources cover it, and each article has a Coverage section that lists the others."
  - Lean Labels: "A feed can carry a label from Left to Right. Wireloom suggests labels for some well-known outlets, but they are only suggestions. You decide: confirm, change or clear any label."
  - Coverage Gaps: "A coverage gap is a story that your feeds on one side have covered and your feeds on the other side have not. Wireloom flags these stories and lists them under Coverage Gaps."
- On the Mac it can be reopened only from the Debug menu.

**Widget**
- Name "Top Stories"; medium shows 3 stories and large shows 7; each row is a headline over the bar, the source count and the flag.
- Ranking: stories with an article in the last 24 hours, most sources first.
- Empty text: "There are no stories with two or more sources yet."

**Other interface additions**
- Mac column layout: a "Coverage" column, always present, 150 points wide, not sortable.
- Stories ordering: each story is listed by its most recent article, so the date shown is the date sorted by. A read story shows as unread again when a new source covers it.
- Mark All as Read in Stories and Coverage Gaps marks every source's unread article in the listed stories (owner's decision, 2026-12-06).
- Settings: a "Sidebar:" row on the Mac with "Show Stories" and "Show Coverage Gaps"; the same two toggles on iOS; a "How Stories Work" row on iOS.
- The forum item is removed from the Mac Help menu and iOS Settings.

**Colour contrast, for information**
- Three light-mode lean colours (Lean Left, Center, Lean Right) have less than 3:1 contrast against white. No text is drawn in them and coverage is always available in words. Changing them would change the approved palette, so they are left alone.

## 5. Decisions only the owner can make

- **Distribution channel.** None chosen; the options are in `Releasing.md`. Every one needs a paid Apple Developer Program membership.
- **Version number.** Still upstream's 7.4.
- **GitHub Discussions.** Enable it and restore the forum item, or leave both off.
- **Upstream Help items.** Keep or change "How to Support NetNewsWire" and "Add NetNewsWire News Feed". Wireloom Help now opens Wireloom's own user guide.
- **GitHub Actions.** The workflow is ready to run on `wireloom` with unsigned builds only; turn Actions on for the fork if wanted.
- **Documents to read.** `README.md`, `Technotes/UserGuide.md`, `Technotes/privacypolicy.markdown`, `Technotes/ReleaseNotes-Wireloom.md`, `CONTRIBUTING.md`. They carry the project's name and were not reviewed by the owner.

## 6. Known to be unverified

- Nothing in Phases 5 and 6 has been compiled or run.
- No request has ever been made to Anthropic's API from the app.
- Performance changes were reasoned from code; nothing was timed. A test checks that the faster clustering path gives the same stories as the old one.
- Clustering thresholds were tuned on invented fixtures. The quality of the groupings on real feeds is for the owner to judge by reading the Stories list.
- The widget cannot be fully exercised in a Debug build on a free personal team.

See also `KnownIssues.md`.
