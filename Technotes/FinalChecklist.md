# Wireloom: final checklist

Everything from Phases 5 and 6 landed on `wireloom` on 2026-12-05 without being compiled, linted or run. This is the one list of things for the owner to check. Work top to bottom; stop and report at the first failure in part 1.

Branch `finish/on-device-summaries` (2026-12-06, not merged) adds on-device summaries, the choice of Local, Claude or Disabled, and the AI Summaries screen of the introduction. The summary steps below describe that branch. It has not been compiled, linted or run either.

## 1. Build check

```bash
git checkout wireloom && git pull
buildscripts/wireloom-verify.sh
```

Paste `verify-report.txt` back. Three leads' work meets the compiler here for the first time, so one or two fix rounds are likely. The first run is slow, because the script now builds in its own folder.

## 2. Mac walkthrough

Run the `NetNewsWire` scheme from Xcode (Product > Clean Build Folder first). The Debug bundle identifier is `io.lionsharetech.Wireloom-DEBUG`.

0. **It launches.** The app now uses Apple's Foundation Models framework, which does not exist on macOS 15. If the app quits at launch with "Library not loaded: FoundationModels" in the crash report, stop and report it: the framework was linked strongly, and the fix is one linker setting in `Modules/StorySummarizer/Package.swift`.
1. **Introduction.** A "Welcome to Wireloom" sheet appears once on the main window, on a fresh install. Try "Label Feeds…" and "Continue". After it, the "AI Summaries" sheet of step 8 appears. To see both again: Debug > Show Introduction.
2. **Stories order.** Select Stories, sorted by date. Stories with the newest article come first.
3. **Column layout.** Choose View > Use Column Layout. The article list moves above the article and becomes a table with column headers, like Mail. The thing to check is the table itself: there should be a "Coverage" column at the right, showing the bar, the source count and any flag for rows in a multi-source story, and empty for other rows. Select a row; make the column narrower.
4. **Tooltip.** In the standard layout, hover a coverage line for the breakdown in words.
5. **Show and hide.** Settings > Stories: untick "Show Coverage Gaps", check the sidebar, tick it again.
6. **Mark All as Read** in Stories or Coverage Gaps: the badge clears, every source's unread article in the listed stories is marked too, and Undo restores them all.
7. **Help menu.** The Forum item is gone, and Wireloom Help opens Wireloom's user guide.
8. **AI Summaries sheet.** Because you have already seen the introduction, a sheet titled "AI Summaries" appears by itself, once, at the first launch of this branch. It offers Local, Claude and Disabled. On this Mac (Intel, macOS 15) Local cannot be chosen, and "Local is not available. Local summaries need macOS 26 or later." is under the choices. Claude is preselected, unless you had used the old switch: on carries over as Claude, off as Disabled. Select each choice: Claude shows the API key field, the model and the notice; Disabled shows "Summaries are off."; the sheet keeps one size. The last line reads "You can change these settings at any time in Wireloom > Settings > Stories." Click Done with Claude selected and no key: the sheet closes. It does not appear at the next launch. To see it again: Debug > Show Introduction, then Continue; or quit and run `defaults delete io.lionsharetech.Wireloom-DEBUG storySummaryIntroductionWasShown`.
9. **Settings, three choices.** Settings > Stories has "Summaries:" with three radio buttons: Local, Claude, Disabled. Local is dimmed, with "Local summaries need macOS 26 or later." under it. Select Disabled: the API key and model rows go away, the window gets shorter, and the note reads "Summaries are off." Open a multi-source article: the Coverage section has no summary block. Select Claude: the rows come back and the window grows downward, with its top edge in place.
10. **Claude, no key.** With Claude selected and the key field empty, "Summarize" appears in the Coverage section; choosing it shows a message that there is no key. Nothing has been sent.
11. **Claude, with a key.** Paste an Anthropic API key and press Return. Choose Summarize: "Summarizing…", then the summary under "AI-Generated Summary", with the line "Written by Claude Opus 5.5 from these sources' headlines and excerpts. It can contain mistakes." This is the first real request the app has ever made to the API, and it costs a few cents on your key with the default model. Quit and relaunch: the summary is still there with no new request.
12. **Wrong key, and Disabled.** Enter a wrong key and choose Summarize Again: a bad-key message appears. Then select Disabled: the summary block disappears. Select Claude again: the stored summary is back.
13. **Performance.** If you have a large set of feeds, note how long the first launch after a fresh install takes and whether the app stays responsive. Steps for measuring are in `StoryPipelinePerformance.md`.
14. **VoiceOver** (optional): a row with a coverage line is read once, and the Stories settings popups have names.

## 3. iOS walkthrough

The iOS app has never been launched. Run the `NetNewsWire-iOS` scheme on the iPhone 17 simulator. The Debug bundle identifier is `io.lionsharetech.Wireloom.iOS-DEBUG`.

1. **It launches**, with the Wireloom icon, and the introduction sheet appears. Open "Feed Lean Labels", go back, tap Continue. The "AI Summaries" screen follows. In the simulator on this Mac, Local is dimmed with a reason under it (expected: "This device does not support Apple Intelligence.", or "Local summaries need iOS 26 or later." on an older simulator) and Claude has the checkmark. Tap Disabled, then Claude: with Claude, a second group has the API key field and the Model row, and the notice is under the choices. The line under the first paragraph reads "You can change these settings at any time in Settings > Stories." Tap Done with Claude chosen and no key: the sheet closes.
2. **Add feeds** (or import the OPML you exported from the Mac, which carries the lean labels) and refresh.
3. **Sidebar.** Stories and Coverage Gaps are under Smart Feeds.
4. **Article list.** Rows in a multi-source story show the bar, the source count and possibly the flag.
5. **Article.** Open one, scroll to Coverage, tap a source headline.
6. **Feed inspector, the highest-risk screen.** Long-press a feed > Get Info. Scroll, tap every row, tap Lean, pick a position, go back and confirm the row updated. If the Lean row is missing, tell me: that is the built-in safety fallback, not a crash, and it logs "Lean row left out".
7. **Settings > Stories.** Both pickers, Feed Lean Labels and How Stories Work (which opens the introduction again; Continue leads to the AI Summaries screen). Under "Summaries" there are three rows, Local, Claude and Disabled, with a checkmark on the chosen one; Local is dimmed with its reason in the simulator. Then the same steps as Mac items 9 to 12: Disabled removes the summary block; Claude without a key gives the no-key message; with a key, a summary; a wrong key, the bad-key message.
8. **Settings > Sidebar.** Toggle Show Stories and Show Coverage Gaps.
9. **Large text.** In the simulator's Settings app, raise the text size to an accessibility size. The coverage line should stack and wrap.
10. **Dark mode.**
11. **Widget.** Send the app to the background, long-press the Home Screen, +, Wireloom, Top Stories, medium and large. In a Debug build on a free personal team the widget may show only its empty state, because Debug builds skip the shared container. That is expected, and means the widget cannot be fully checked until there is a signed non-Debug build.

## 3b. Local summaries on a real iPhone

Local summaries can only run on a device that supports Apple Intelligence, so this part needs the iPhone 17, with Apple Intelligence turned on in the Settings app and its model downloaded. Run the `NetNewsWire-iOS` scheme on the phone.

1. **It launches on the phone**, and the introduction (or, if this copy has shown it before, the AI Summaries screen by itself) appears. On a fresh install, Local has the checkmark, is not dimmed, and the text under the choices says summaries are written on this device and nothing is sent anywhere. No key field is shown. Tap Done.
2. **Settings > Stories** shows the same: Local chosen, no API key field, no Model row.
3. **First local summary.** Add feeds (or import the Mac's OPML), refresh, open a multi-source article, scroll to Coverage and tap Summarize. "Summarizing…" shows, then two short paragraphs under "AI-Generated Summary" and the line "Written on this device by Apple's on-device model from these sources' headlines and excerpts. It can contain mistakes." Note how long it took.
4. **Nothing is sent.** Turn on Airplane Mode and summarize another story: it still works. (Turn Airplane Mode off afterwards.)
5. **Quality.** Read three or four summaries against their sources. Check that the first paragraph has only facts from the headlines and excerpts, that the second compares the sources by your lean labels, that there are two paragraphs and no headings or lists, and whether a story about violence or crime is summarised or declined. Try one story in another language if you follow any.
6. **Cache.** Quit and reopen the app: the summaries are still there, with the same line under them.
7. **Unavailable, no fallback.** In the Settings app, turn Apple Intelligence off (iOS 26 only; from iOS 27 it cannot be turned off, so skip this step there). Back in Wireloom, Settings > Stories shows Local dimmed, still checked, with "Apple Intelligence is turned off. Turn it on in Settings." Tap Summarize on a story with no summary: the Coverage section says "Wireloom could not summarize on this device. Apple Intelligence is turned off. Turn it on in Settings." with Try Again. Nothing is sent to Anthropic, even if a key is stored. Turn Apple Intelligence back on; while its model downloads the reason is "Apple's on-device model is still downloading. Try again later."
8. **Switching.** Choose Claude, enter a key, and tap Summarize Again on a story with a local summary: the new summary's line names the Claude model. Choose Local again: that summary stays, still saying Claude wrote it, until Summarize Again.
9. **See the screen again.** Settings > Stories > How Stories Work, then Continue. To make it appear by itself at launch again, delete the app and reinstall, or clear `storySummaryIntroductionWasShown` from the app's defaults.

Report any message that reads "The on-device model could not summarize this story.": it means the system reported an error the app did not recognise, and the Xcode console line "a summary request failed" says which.

## 4. Decisions that need approval

Built in the plainest standard way and waiting for a yes, a no or a change.

**Still pending from Phase 4 (iOS)**
- The iOS lean picker: a list of the five positions with a colour dot per row.
- The iOS Feed Lean Labels screen.

**Summaries: Local, Claude or Disabled (branch `finish/on-device-summaries`)**
- The three names, as given: "Local", "Claude", "Disabled". On the Mac they are radio buttons after "Summaries:"; on iOS, three rows with a checkmark under the header "Summaries".
- The text under the choice. Local: "Summaries are written on this device by Apple's on-device model. Nothing is sent anywhere. Summaries are written by AI and can contain mistakes." Claude: "Choosing Summarize in an article's Coverage section sends that story's headlines and article excerpts, with their source names and lean labels, to Anthropic. The request uses your own API key and is billed to your Anthropic account. Nothing is sent until you choose Summarize. Summaries are written by AI and can contain mistakes." (the earlier notice, without "When this is on" and "while this is off"). Disabled: "Summaries are off."
- Why Local cannot be chosen, shown dimmed under or beside it: "This device does not support Apple Intelligence."; "Local summaries need macOS 26 or later." / "Local summaries need iOS 26 or later."; "Apple Intelligence is turned off. Turn it on in System Settings." (Mac) / "Apple Intelligence is turned off. Turn it on in Settings." (iOS); "Apple's on-device model is still downloading. Try again later."; "Apple's on-device model is not available right now."
- The line under a local summary: "Written on this device by Apple's on-device model from these sources' headlines and excerpts. It can contain mistakes."
- Messages in the summary block with Local chosen: "Wireloom could not summarize on this device." followed by the reason above; "This story is too long for the on-device model to summarize."; "The on-device model does not support this story's language."; "The on-device model declined to summarize this story."; "The on-device model is busy. Try again in a minute."; "The on-device model did not return a complete summary."; "The on-device model could not summarize this story."
- The preselected choice: Local where the on-device model is ready, Claude elsewhere, and it follows the device until the user chooses in the settings or finishes the AI Summaries screen, which stores the choice showing.
- A summary written by one provider stays, with its own line, after the user switches to the other.
- The Mac Stories pane hides the API key and model rows unless Claude is chosen, and the Settings window changes height.
- The on-device model's limits: up to 6 sources, headlines cut at 150 characters and excerpts at 400, one more try with shorter text if the model reports that the request did not fit.
- The on-device instructions (`SummaryPrompt.onDeviceInstructions`): the same task and rules as the Claude prompt, in fewer words.
- The on-device model runs with Apple's guardrail setting for turning supplied text into other text (`permissiveContentTransformations`), which Apple documents for summarising news. With the default setting, stories about violence or crime are often refused.

**AI Summaries screen of the introduction (branch `finish/on-device-summaries`)**
- Title "AI Summaries". First paragraph: "Wireloom can write a short summary of a story when you choose Summarize in an article's Coverage section. Choose how summaries are written."
- "You can change these settings at any time in Wireloom > Settings > Stories." (Mac) and "You can change these settings at any time in Settings > Stories." (iOS). On the Mac it is the last line of the sheet; on iOS it is the small text under the first paragraph.
- Mac: a second sheet after the introduction's, the same width (480 points), with radio buttons, the details for the chosen option, and Done. The sheet keeps the size of its largest state (Claude), so there is empty space with Local or Disabled. "Local is not available." and the reason appear under the radio buttons when it applies. The Claude details reuse "Anthropic API key:", "Paste your API key" and "Model:".
- iOS: a second screen pushed in the same form sheet, with the same rows as Settings > Stories, and Done.
- The introduction's first screen now ends with "Continue" instead of "Done", on both platforms.
- Done, Return and Esc on the Mac, and Done or swiping the sheet away on iOS, all store the choice showing and any key typed.
- People who had seen the introduction get the AI Summaries screen by itself, once, at the next launch.

**Summaries with Claude**
- Default model: Claude Opus 5.5 (a few cents per summary). Claude Haiku 5.5 is about 40 times cheaper and probably good enough for two short paragraphs. The user can choose either way; this is only which is preselected.
- Refusal fallback: if the chosen model declines a story, the request lets Anthropic's API retry on another model in the same call.
- The notice text: see the Claude text under "Summaries: Local, Claude or Disabled" above.
- The summary block: placed after the bar and count line and above the columns; heading "AI-Generated Summary"; a dimmed note naming the model; links "Summarize", "Summarize Again" and "Try Again".
- Control labels: "Anthropic API key:", "Model:" (the switch "Summarize stories with Claude" is replaced by the three choices).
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
- Branch `finish/on-device-summaries` has not been compiled. Its on-device code was written against Apple's online documentation for the Foundation Models framework, cannot run on the development Mac, and has never produced a summary. Whether the app still launches on macOS 15 and iOS 18 with the framework linked is checked by Mac step 0.
- Performance changes were reasoned from code; nothing was timed. A test checks that the faster clustering path gives the same stories as the old one.
- Clustering thresholds were tuned on invented fixtures. The quality of the groupings on real feeds is for the owner to judge by reading the Stories list.
- The widget cannot be fully exercised in a Debug build on a free personal team.

See also `KnownIssues.md`.
