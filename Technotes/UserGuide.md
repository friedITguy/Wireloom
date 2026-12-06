# Wireloom user guide

Wireloom is a feed reader for Mac, iPhone and iPad. It is built on NetNewsWire and works the same way: you subscribe to feeds, and it shows you their articles. For subscribing to feeds, reading, accounts, themes and everything else the two apps share, see [NetNewsWire's help](https://netnewswire.com/help/).

This guide covers what Wireloom adds:

- **Stories**: articles from different feeds about the same event are grouped together.
- **Lean labels**: each feed can carry a label on a five-point scale from Left to Right.
- **Coverage Gaps**: stories that your labelled feeds on one side covered and your feeds on the other side did not.

All three work on your device, from the feeds you chose. Wireloom does not add feeds for you and does not rate articles.

## Stories

When new articles arrive, Wireloom compares each one with recent articles from your other feeds. If it finds one about the same event, it puts the new article in that story. Otherwise the article starts a story of its own.

How it decides:

- It compares the headline and the opening of each article: the words they share, and the names they share (people, places, organisations).
- It only compares articles from different feeds. Two articles from one feed are never grouped with each other directly.
- It only compares articles in the same language, or where the language is unknown.
- It only compares articles published within a set time of each other. This is the grouping window, three days unless you change it.
- After each batch of new articles, stories that turn out to be about the same event are merged.

A story with articles from two or more feeds is a **multi-source story**. Only these appear in the Stories list and get a coverage line.

The grouping is automatic and can be wrong. It may put two different events together when their headlines share many words and names, or keep one event apart when outlets word it very differently. The thresholds were set using a test set of invented headlines, not measured on real feeds, so expect some mistakes.

The first time Wireloom runs, it groups the articles you already have from inside the window. With a very large library it groups the newest 20,000 of them.

### The Stories list

In the sidebar, **Stories** lists one article for each multi-source story: the story's most recent article. Sorted by date, a story that is still growing stays near the top, and it shows as unread again when a new source covers it. Select it to read it; the other sources are in its Coverage section (see below).

### The coverage line

In the article list, an article that belongs to a multi-source story gets one extra line under the feed name and date:

- a coverage bar, with one segment for each lean position, sized by the number of sources at that position. Sources with no label are drawn as a hollow segment;
- the number of sources;
- for a Coverage Gap, a flag such as "Coverage Gap on the Right".

The bar never relies on colour alone: the text beside it says the same thing, and VoiceOver reads it out.

### The Coverage section

Below an article that belongs to a multi-source story, Wireloom adds a **Coverage** section:

- the coverage bar and a summary line;
- the other sources, in Left, Center and Right columns, each with its headline. Sources with no label are listed under **No Label**;
- a note when a side has no coverage, such as "No source you follow on the Right has covered this story."

Select a source to open its article in Wireloom. The section uses your article theme's fonts and colours, so it works with every theme.

### Settings

On the Mac, open Settings from the Wireloom menu (Command-comma) and choose Stories. On iPhone and iPad, open Settings > Stories.

- **Group articles published within**: 1 day, 2 days, 3 days (the default), 5 days or 1 week. A longer window joins follow-up articles to the original story, but also joins more unrelated ones. Changing it regroups recent articles.
- **Coverage gap sensitivity**: see Coverage Gaps below.
- **Label Feeds**: opens Feed Lean Labels (see below).

## Lean labels

A lean label says where a feed sits on a five-point scale: **Left**, **Lean Left**, **Center**, **Lean Right**, **Right**. A feed can also have no label.

Labels describe a source's general reputation, not each article. They say nothing about whether a source is accurate. The scale is a US-style left-right scale, and it fits some outlets badly (for example libertarian or populist ones).

### Suggested labels

Wireloom comes with a starter list of about 85 well-known news outlets, each with a suggested position. When you subscribe to one of them, its feed gets that position as a **suggested** label. Wireloom matches the feed by the domain of its home page, or else of its feed address.

- A suggestion is marked as such ("Suggested by Wireloom. Not confirmed yet.") until you confirm or change it.
- A suggestion never replaces a label you set, and never comes back after you clear a label.
- Feeds that are not on the list get no suggestion. Label them yourself if you want them counted.

The list was compiled for Wireloom from each outlet's general public reputation, and the project owner reviewed it. It is a starting point you can disagree with. How it was made, and its limits, are in [SourceLeanSuggestions.md](SourceLeanSuggestions.md).

### Setting a label

- **One feed**: select the feed and open the inspector. On the Mac, choose a position in the lean control; a suggestion has a dashed outline until you confirm it. On iPhone and iPad, tap **Lean** and choose a position.
- **All feeds**: open **Feed Lean Labels** from the Stories settings. It lists every feed with its label. You can confirm suggestions one at a time or with **Confirm All Suggestions**, change any label, or clear it.

Coverage updates as soon as you change a label.

### Labels, OPML and other devices

Labels are stored on your device, in each account's feed settings. They are not sent to sync services (Feedbin, Feedly and the others) or to iCloud, so your other devices do not see them.

To move labels to another device or account, export your subscriptions as OPML and import the file there. Wireloom writes each label into the OPML file as extra attributes (`wireloom_leanAxis`, `wireloom_leanPosition`, `wireloom_leanSource`). Other feed readers ignore them. On import, a label you set wins over a suggestion.

If a sync service removes a feed and adds it back, the feed's settings are cleared, and its label goes with them.

## Coverage Gaps

A **Coverage Gap** is a multi-source story covered by your labelled feeds on one side and by none of your labelled feeds on the other side. Left and Lean Left count as the left side; Right and Lean Right as the right side. Center feeds count toward the total but not toward either side.

The story is flagged "Coverage Gap on the Left" when no left-side feed covered it, or "Coverage Gap on the Right" when no right-side feed covered it. The **Coverage Gaps** item in the sidebar lists these stories.

A Coverage Gap says something about **the feeds you follow**, not about the news media as a whole. If you follow few feeds on one side, many stories will be flagged. Feeds with no label are not counted.

### Sensitivity

The **Coverage gap sensitivity** setting decides how much evidence a flag needs:

| Setting | Labelled sources needed | Sources on the covering side |
|---|---|---|
| Low | at least 4 | at least three quarters |
| Standard (default) | at least 3 | at least 60% |
| High | at least 2 | at least half |

In every case, the other side must have no sources at all.

## AI summaries (optional)

Wireloom can write a short summary of a story. You choose how in the Stories settings (on the Mac, Wireloom > Settings > Stories; on iPhone and iPad, Settings > Stories), and the introduction asks you the first time:

- **Local.** Summaries are written on your device by Apple's on-device model. Nothing is sent anywhere, and there is no key and no cost. It needs a device that supports Apple Intelligence, with Apple Intelligence turned on, running iOS 26, iPadOS 26 or macOS 26 or later. On other devices the Local choice is dimmed, with the reason beside it. The on-device model reads less text than Claude (up to 6 sources and shorter excerpts) and its summaries are plainer.
- **Claude.** Summaries are written by Anthropic's Claude. Paste your own Anthropic API key and choose a model. Wireloom stores the key in the system keychain. More capable models cost more for each summary.
- **Disabled.** No summaries. The Coverage section shows no summary block.

Until you choose, Wireloom uses Local where the on-device model is ready and Claude elsewhere. Neither does anything by itself:

- A multi-source article's Coverage section shows **Summarize**. A summary is made only when you choose it.
- With Local, the summary is then written on your device. If the on-device model cannot be used at that moment (for example, it is still downloading), the Coverage section says why. Wireloom never uses Claude instead.
- With Claude, choosing Summarize sends that story's headlines and excerpts, with their source names and your lean labels, to Anthropic. Without a key, nothing is sent and the Coverage section asks you to add one. Anthropic's own terms and privacy policy apply to what is sent, and usage is billed to your API account.
- The result appears under the heading "AI-Generated Summary", with a line saying whether it was written on your device or by which Claude model.
- Summaries are kept on your device. If the story changes afterwards, the summary says so, and **Summarize Again** makes a new one.
- A summary is written by AI and can contain mistakes.

## Privacy

Stories, labels and Coverage Gaps are worked out on your device. See the [privacy policy](privacypolicy.markdown).
