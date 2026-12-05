# Wireloom release notes

### 1.0 (draft, not released)

The first version of Wireloom, a feed reader for Mac, iPhone and iPad built on NetNewsWire 7.4.

New:

- **Stories.** Articles from different feeds about the same event are grouped into a story, on your device. The Stories item in the sidebar lists each story with two or more sources once.
- **Coverage line.** In the article list, an article that belongs to a story with two or more sources shows a coverage bar, the number of sources and, when it applies, a Coverage Gap flag.
- **Coverage section.** Below such an article, a Coverage section lists the other sources by lean, with their headlines. Select one to read it.
- **Lean labels.** Give each feed a label from Left to Right in the feed inspector, or label all your feeds at once in Feed Lean Labels. Well-known outlets get a suggested label from a starter list of about 85, marked as suggested until you confirm it.
- **Coverage Gaps.** Stories covered by your labelled feeds on one side and by none on the other are flagged and listed in the sidebar. A sensitivity setting decides how much evidence a flag needs.
- **Stories settings.** Choose how far apart articles can be published and still be grouped (1 day to 1 week), and the Coverage Gap sensitivity.
- **OPML.** Exported OPML files carry your lean labels, and importing them brings the labels back. Other feed readers ignore them.
- **Optional AI summaries** of stories with Anthropic's Claude, using your own API key. Off by default. When on, choosing Summarize sends that story's headlines and excerpts, with source names and lean labels, to Anthropic.

Changed from NetNewsWire:

- New name, icon and identifiers. Wireloom keeps its data separately and does not share it with an installed copy of NetNewsWire.
- No update checks and no crash log sending: Wireloom has no servers for them.
- Feedly, Inoreader and reader view are available only in builds made with their service keys.

Known limits: see [KnownIssues.md](KnownIssues.md). In particular, grouping can put unrelated articles together or miss related ones, and lean labels are not synced between devices except through OPML.

Thanks to Brent Simmons and everyone who has worked on NetNewsWire.
