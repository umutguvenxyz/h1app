<p align="center">
  <img src="docs/banner.png" alt="H1: a personal iOS client for HackerOne" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-17%2B-8046F2?style=for-the-badge&logo=apple&logoColor=white" alt="iOS 17+">
  <img src="https://img.shields.io/badge/Swift-5-C43BF6?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 5">
  <img src="https://img.shields.io/badge/SwiftUI-WidgetKit-542BEC?style=for-the-badge" alt="SwiftUI + WidgetKit">
  <img src="https://img.shields.io/badge/API-read--only-1C1F35?style=for-the-badge" alt="Read-only API">
  <img src="https://img.shields.io/badge/dependencies-0-2C2F44?style=for-the-badge" alt="Zero dependencies">
</p>

<p align="center">
  <b>Your bug bounty stats, Hacktivity and reports in your pocket.</b><br>
  A SwiftUI app built on HackerOne's official <a href="https://api.hackerone.com/getting-started-hacker-api/">Hacker API</a>. It runs entirely on your device and uses no third-party libraries.
</p>

---

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### 👤 Profile
- Balance, total earnings and a **12-month earnings chart**
- Report stats: resolved, open, duplicate, informative, N/A
- **Valid report ratio** bar
- Severity breakdown as a **donut chart** with a tappable legend
- Your top programs
- All your reports, with search and state filters

</td>
<td width="50%" valign="top">

### 🌍 Hacktivity
- **Global** feed and a **country feed** for any country you pick
- Severity filters: Critical · High · Medium · Low
- Lucene search: `cwe:XSS`, `team:gitlab`
- Sort by latest activity, disclosure date, bounty or votes
- **Swipe to favorite**; favorites get their own tab and leave the main feed
- Long-press to **share** or open in Safari
- Tap a researcher or program to see their other reports

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 📄 Report reader
- **Full content** of your own reports, rendered as Markdown like on HackerOne
- Code blocks with a language label, **one-tap copy** and horizontal scrolling
- Headings, lists, quotes, tables and inline `code`
- Tappable `{F123456}` attachment references
- **Activity timeline** for comments and state changes

</td>
<td width="50%" valign="top">

### 🧩 Widgets and more
- Home Screen widgets: **small, medium, large**
- Lock Screen widgets: rectangular, circular and inline
- **Face ID lock**
- Dark and light themes, 6 accent colors
- Disk cache, so **data shows instantly** on launch
- **English and Turkish**, picked on first launch; errors, dates and currency follow the language

</td>
</tr>
</table>

### 🎯 Programs
- Every program you can access, with search and filters: open, bounties, reported, bookmarked, fast payments
- **Scope at a glance**: in-scope and out-of-scope assets, max severity and bounty eligibility
- **One-tap scope copy**: all assets, domains only or bounty-eligible only, one per line, ready for recon tools
- Out-of-scope findings, program policy, program updates and the program's disclosed reports

### 🔔 Notifications
- **Your reports**: triaged, bounty awarded, needs more info
- **New disclosures**: from all of Hacktivity, the programs you follow or your country list, with a minimum severity
- **Followed programs** (up to 20): new assets added to scope and new program updates
- **No floods**: up to 3 changes arrive one by one; more become a single summary, grouped per type
- Runs with iOS Background App Refresh; only a few read requests per check

### 💰 Earnings and payouts
- Totals, this year vs. last year, average and highest bounty
- Earnings by year and your top-earning programs
- Full payout history with status

### 🗺️ Country feeds

The HackerOne API can't filter by country, so H1 lets you build your own country feed:

1. Pick any country from a searchable list with flags.
2. Add the researchers you want to follow there. You can paste many usernames at once.
3. The feed shows their disclosed reports. Each country keeps its own list.

## 🎨 Design

<p align="center">
  <img src="docs/icon.png" width="128" alt="H1 app icon">
</p>

<p align="center"><img src="docs/palette.png" alt="Color palette" width="100%"></p>

## 🏗️ Architecture

```mermaid
flowchart LR
    subgraph iPhone
        direction TB
        UI["SwiftUI screens<br/>Profile · Hacktivity · Reader · Settings"]
        API["H1API<br/>read-only GET client"]
        KC[("Keychain<br/>API token")]
        Cache[("Disk cache<br/>encrypted, on-device only")]
        Group[("App Group<br/>widget snapshot")]
        W["WidgetKit extension"]
        UI --> API
        API -. credentials .-> KC
        UI <--> Cache
        UI -- profile snapshot --> Group
        Group --> W
    end
    API == "HTTPS · Basic Auth" ==> H1["api.hackerone.com/v1/hackers/*"]
```

| Endpoint | Used for |
|---|---|
| `GET /hackers/me/reports` | Your reports and profile stats |
| `GET /hackers/reports/{id}` | Full content of your own report |
| `GET /hackers/hacktivity` | Global and country feeds |
| `GET /hackers/payments/balance` | Balance |
| `GET /hackers/payments/earnings` | Earnings history |
| `GET /hackers/payments/payouts` | Payout history |
| `GET /hackers/programs` | Program list |
| `GET /hackers/programs/{handle}/structured_scopes` | Program scope (limited to 25 requests/min in the app) |
| `GET /hackers/programs/{handle}/scope_exclusions` | Out-of-scope findings |
| `GET /hackers/programs/{handle}/updates` | Program updates |

<details>
<summary><b>📁 Project structure</b></summary>

```
h1app/
├── H1App/                  # Main app
│   ├── Core/               # API client, models, Keychain, cache, theme, countries
│   ├── Views/              # Profile, Hacktivity, Markdown reader, Settings
│   └── Assets.xcassets/    # Icon, logo and accent color
├── H1Widget/               # WidgetKit extension
├── Shared/                 # Code shared by the app and the widget
├── Entitlements/           # App Group entitlements
├── Config/
│   ├── Base.xcconfig               # Shared build settings (committed)
│   └── Local.xcconfig.example      # Template for your personal settings
├── docs/                   # README images
└── deploy.sh               # Build and install on your iPhone with one command
```

</details>

## 🚀 Getting started

### Requirements
- Xcode 16 or later and a device on iOS 17 or later
- An Apple account (a free one works)
- A HackerOne API token: [hackerone.com/settings/api_token/edit](https://hackerone.com/settings/api_token/edit)

### 1. Add your personal settings

```bash
git clone https://github.com/umutguvenxyz/h1app.git
cd h1app
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Open `Config/Local.xcconfig` and fill in your values:

```xcconfig
DEVELOPMENT_TEAM = ABCDE12345     // Xcode › Settings › Accounts
BUNDLE_ID_PREFIX = com.yourname   // a prefix unique to you
```

> 🔒 `Local.xcconfig` is in `.gitignore`, so your Team ID never ends up in the repo.

### 2. Install on your iPhone

**Option A: one command**

```bash
./deploy.sh
```

The script finds your iPhone (over USB or on the same Wi-Fi), builds the app, installs it and launches it.

**Option B: Xcode**

Open `H1App.xcodeproj`, pick your device at the top and press **⌘R**.

<details>
<summary><b>First-time setup on the phone</b></summary>

1. Turn on **Settings › Privacy & Security › Developer Mode**. The phone restarts.
2. If you see an "Untrusted Developer" alert on first launch, go to **Settings › General › VPN & Device Management**, select your Apple ID and tap **Trust**.
3. With a free Apple account, the app has to be reinstalled **every 7 days**. Run `./deploy.sh` again; your data is kept.

</details>

### 3. Sign in
Open the app and enter your **HackerOne username** and **API token**. The token is stored only in the device's Keychain.

### 4. Add a widget
Touch and hold an empty spot on the Home Screen › **+** › **H1** › pick a size.

## 🔐 Security and privacy

| | |
|---|---|
| 🔑 **Token** | Stored in the Keychain as `ThisDeviceOnly`: not backed up to iCloud and never in the code |
| 🌐 **Network** | HTTPS to `api.hackerone.com` only; no analytics, no tracking |
| 💾 **Cache** | iOS `completeFileProtection`: unreadable while the device is locked |
| 📄 **Report content** | Private report text is **never written to disk**; it stays in memory only while the screen is open |
| 🖼️ **Images** | Images in reports don't load automatically; attachments ask before opening because they may contain PoCs |
| 🧩 **Widget** | Never calls the API and never sees the token; amounts and titles are hidden on the Lock Screen |
| 🔒 **Lock** | Optional Face ID or passcode lock |

## 📜 HackerOne rules

H1 follows HackerOne's [Hacker API](https://api.hackerone.com/getting-started-hacker-api/) documentation and [terms of use](https://www.hackerone.com/terms/finder):

- **Official API only.** No scraping and no undocumented endpoints.
- **Read-only.** The app never sends write requests.
- **Respects rate limits.** Reads are limited to 600 requests per minute. Pages load only as you scroll, and 429 responses are handled.
- **Other people's reports show only the summary the API returns.** The full text opens on HackerOne's own page.
- **The API has no leaderboard or country filter.** The leaderboard opens on the web, and country feeds use the lists you build.

> ⚠️ Undisclosed report content is confidential. Don't share text you copy from the app with third parties.

## 🛣️ Roadmap

- [ ] Personal notes on saved reports
- [ ] iPad layout

## ⚖️ Disclaimer

This is an independent, personal project. **It is not affiliated with, endorsed by or sponsored by HackerOne Inc.** "HackerOne" and its logo are trademarks of HackerOne Inc. The app's icon and design are original; the HackerOne logo is not used.

---

<p align="center">
  <sub>Built with SwiftUI · 💜 for bug hunters</sub>
</p>
