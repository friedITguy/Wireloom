# Wireloom Privacy Policy

Wireloom is a feed reader for Mac, iPhone and iPad, built on NetNewsWire. This policy says what data the app handles and where it goes.

The short version: Wireloom keeps your data on your device. The people who make Wireloom do not receive any of it.

## What the makers of Wireloom receive

Nothing. Wireloom has no accounts, no analytics, no advertising and no tracking. It does not send crash reports or usage data to anyone. It does not check a server for updates.

The Mac app includes a crash-reporting library inherited from NetNewsWire. If the app crashes, the library may save a crash report on your Mac. Wireloom never sends it anywhere.

If you install Wireloom from the App Store or through TestFlight, and you allow your device to share analytics with app developers, Apple may pass crash reports and usage statistics to the developer. That sharing is Apple's, and you turn it on or off in your device's privacy settings.

## What stays on your device

- Your subscriptions, articles, read and starred status, and settings.
- Stories, lean labels and Coverage Gaps. Grouping articles into stories, and working out coverage, happens on your device.
- Lean labels are stored with each account's feed settings, on this device only.

## Where the app connects

Wireloom connects to other servers only to do what you asked:

- **Feeds.** To refresh, the app downloads each feed you subscribe to from that feed's server. It also downloads feed icons, and images in articles, from the sites they come from. Those servers see your IP address and the app's user agent, which names Wireloom. On first launch the app subscribes you to one feed, the NetNewsWire Blog (netnewswire.blog), which you can delete.
- **Article content.** Articles are shown as web pages. Some feeds include images or embedded content that load from third-party sites, which may count views. See those sites' privacy policies.
- **Sync services.** If you add an account with a sync service (such as Feedbin, Feedly, Inoreader, NewsBlur, Miniflux, FreshRSS or another Reader API service), the app sends that service what it needs to sync: your sign-in details, your subscriptions and your read and starred status. Lean labels are not sent. That service's privacy policy applies.
- **iCloud.** If you add an iCloud account, your subscriptions and statuses are stored in your iCloud account with Apple. Apple's privacy policy applies. (Builds made without a paid Apple developer account do not offer iCloud.)
- **Reader view.** Only in builds made with the reader-view service's private keys. When you turn on reader view for an article, the app sends the article's web address to that service to get a cleaner copy. Builds without the keys hide reader view.
- **Links you open.** Help menu items, and links in articles, open in your web browser.

## AI summaries

Wireloom can write a short summary of a story. In the Stories settings you choose how: **Local**, **Claude** or **Disabled**. Until you choose, Wireloom uses Local on a device whose on-device model is ready to use, and Claude on any other device. That preselected choice sends nothing by itself: a summary is only ever made when you choose Summarize in an article's Coverage section, and Claude also needs your own API key, which Wireloom does not have until you enter it.

- **Local.** The summary is written on your device by Apple's on-device model (part of Apple Intelligence, on devices and system versions that have it). Wireloom makes no network request for it: the story's headlines, excerpts, source names and lean labels are given to the model on the device and are not sent anywhere. If the on-device model cannot be used, Wireloom tells you why and makes no summary. It never uses Claude instead.
- **Claude.** Nothing is sent until you have entered your own Anthropic API key and you choose Summarize. The app then sends that story's headlines and article excerpts, with their source names and your lean labels for them, to Anthropic's API, using your API key. Up to 12 sources are sent for one story. What you send is covered by your agreement with Anthropic and by Anthropic's privacy policy. Usage is billed to your API account.
- **Disabled.** No summaries are made and nothing is sent.

Your API key is stored in the system keychain on your device. Summaries are kept on your device, each with a note of whether it was written on the device or by Claude, so a story is not summarised again unless you ask for a new summary.

## Exporting and deleting your data

You can export your subscriptions, with their lean labels, as an OPML file at any time. Deleting the app deletes its data from your device. Data held by a sync service or by iCloud is managed in that service.

## Children

Wireloom does not collect data from anyone, including children.

## Changes

This policy is kept in the Wireloom repository at `Technotes/privacypolicy.markdown`, where every change to it is recorded.

## Questions

Open an issue at https://github.com/friedITguy/Wireloom/issues.
