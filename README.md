# TradingClock iOS

Native SwiftUI port of the **Trading Clock** Chrome extension (v1.6.1): a 24-hour global
market clock for 20 exchanges, with native **iOS 26 Liquid Glass** throughout
(`glassEffect`, `GlassEffectContainer`, the system glass tab bar and glass controls).

## What it does

- **Markets tab** — local date and thin gradient clock, "N / M markets trading" summary, and
  one glass card per exchange: phase badge (Open / Auction / Pre-Mkt / After-Hrs / Lunch /
  Night / Closed / Calendar pending), countdown to the next boundary, local exchange time,
  session progress bar. Drag a card onto another to reorder (order is persisted); closed
  markets dim; hidden markets show an empty-state card that jumps to Settings.
- **Settings tab** — six themes (Deep Space, Amber Dawn, Dusty Rose, Forest Mist,
  Glacier Frost, Dark Mocha) on native glass `< value >` controls and swatches; per-market
  visibility switches; seven languages (EN / 简体 / 繁體 / 日本語 / 한국어 / FR / DE); reminders
  (off by default, first-run prompt, 1–60 min lead, five event types); about; collapsible
  support links.
- **Reminders** — the extension polled every minute with `chrome.alarms`; iOS has no such
  background tick, so `NotificationPlanner` pre-schedules local notifications at every
  session boundary for the next 8 days (capped at 60 pending, the system limit) and re-plans
  whenever settings, visibility or the day change. Foreground banners still show. The app
  icon badge shows how many visible markets are trading.
- **Calendar parity** — the full time engine and all 2025–2027 calendars (half days, late
  opens, exchange-only closures, substituted holidays, equinox holidays, calendar coverage
  guard) are ported line-for-line and pinned by the extension's own test cases.
- Deliberate differences from the extension: proper English exchange names (the extension
  fell back to "New York NYSE"), no "Recommend" carousel (it only cross-promoted Chrome
  extensions), and reminders are scheduled ahead of time instead of polled.

## Layout

```
Sources/TradingClockCore/   Foundation-only SwiftPM package (Linux-testable)
  Models.swift              Exchange / sessions / holiday rules
  ExchangeData.swift        generated from ../28.tradingclock_crx/src/data/exchanges.js
  TimeEngine.swift          port of utils/time.js (DST-safe candidate-offset resolver)
  I18n.swift, I18nData.swift port of i18n.js (+ iOS-only strings, full English names)
  Settings.swift            AppSettings, ordering/visibility, SettingsStore
  NotificationPlanner.swift reminders + badge count
Tests/TradingClockCoreTests/ 96 XCTest cases (time engine, i18n, settings, planner)
App/                        SwiftUI app (iOS 26, native Liquid Glass)
tools/gen-core-data.mjs     regenerates the two *Data.swift files from the extension
tools/make-app-icon.py      renders the 1024 app icon
scripts/                    verify-ipa.sh, fetch-ci-logs.sh
```

## Build & test on Linux

```bash
swift test                                   # core tests
node tools/gen-core-data.mjs                 # refresh calendars/copy from the extension
python3 tools/make-app-icon.py               # regenerate the app icon (needs cairosvg + Pillow)
```

The SwiftUI app cannot be compiled on Linux. Pushing to `main` runs
`.github/workflows/ios.yml`: Linux core tests → macOS runner (`macos-26`, Xcode 26 with the
iOS 26 SDK) builds an unsigned IPA → `scripts/verify-ipa.sh` checks structure, arm64,
`MinimumOSVersion 26.0`, iPhone + iPad. Download it with:

```bash
gh run download <run-id> --pattern 'TradingClock-unsigned-ipa' --dir dist
bash scripts/verify-ipa.sh dist/TradingClock-unsigned-ipa/TradingClock-unsigned.ipa
```

## App Store screenshots (no Mac needed)

`.github/workflows/screenshots.yml` (manual trigger) builds a simulator copy and captures
every App Store size on iOS simulators:

```bash
gh workflow run screenshots.yml --ref main
gh run watch <run-id> --exit-status
gh run download <run-id> --pattern 'TradingClock-store-screenshots' --dir screenshots-out
```

Sets produced (JPEG, no alpha, sizes validated against Apple's spec):

| Slot | Device used | Size |
| --- | --- | --- |
| iPhone Dynamic Island, medium — **required** | iPhone 17 Pro / 16 Pro / 17 | 1206×2622 or 1179×2556 |
| iPhone Dynamic Island, large — recommended | iPhone 17 Pro Max / 16 Pro Max / 16 Plus | 1320×2868 / 1290×2796 / 1260×2736 |
| iPad 13-inch — **required** for a universal app | iPad Pro 13-inch | 2064×2752 |

Seven scenes per iPhone set: markets in Deep Space / Glacier(中文) / Dark Mocha, and Settings
overview / Amber Dawn(中文) / reminders / language picker. Screen state comes from launch
arguments handled in `App/ShotMode.swift` (`-TCScene`, `-TCTheme`, `-TCLang`, `-TCScroll`,
`-TCOnly`); real users never hit that path and nothing is persisted. Run it locally on any Mac
with `APP_PATH=... bash scripts/capture-screenshots.sh`.

## Install on a device (no Mac needed)

1. Copy `TradingClock-unsigned.ipa` to the iPhone (AirDrop / iCloud Drive / Files).
2. Open **iloader** (or SideStore), sign in with your own Apple ID inside the app, pick the
   device, import the IPA and enter the 2FA code when asked.
3. Trust the developer in **Settings → General → VPN & Device Management**, then enable
   **Developer Mode** in **Settings → Privacy & Security** and restart if prompted.
4. Free-account signatures last about 7 days; SideStore can refresh them automatically.
   Requires iOS 26 or later (the app targets the iOS 26 SDK for native Liquid Glass).

## Versioning

- iOS version: `1.0.0` (first iOS release), tracks extension calendar data v1.6.1.
- Calendar data source of truth: sibling project `../28.tradingclock_crx`; run the generator
  after updating the extension's calendars.
