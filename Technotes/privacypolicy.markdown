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

Wireloom can summarise stories using Anthropic's Claude. This is off by default and needs your own Anthropic API key.

- While it is off, nothing is sent to Anthropic.
- While it is on, nothing is sent until you choose Summarize in an article's Coverage section. The app then sends that story's headlines and article excerpts, with their source names and your lean labels for them, to Anthropic's API, using your API key. Up to 12 sources are sent for one story.
- Your key is stored in the system keychain on your device. Summaries are kept on your device, so a story is not sent again unless you ask for a new summary.
- What you send is covered by your agreement with Anthropic and by Anthropic's privacy policy. Usage is billed to your API account.

## Exporting and deleting your data

You can export your subscriptions, with their lean labels, as an OPML file at any time. Deleting the app deletes its data from your device. Data held by a sync service or by iCloud is managed in that service.

## Children

Wireloom does not collect data from anyone, including children.

## Changes

This policy is kept in the Wireloom repository at `Technotes/privacypolicy.markdown`, where every change to it is recorded.

## Questions

Open an issue at https://github.com/friedITguy/Wireloom/issues.
