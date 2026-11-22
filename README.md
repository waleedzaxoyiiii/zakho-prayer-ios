# ZBang

A native SwiftUI prayer-time app for **Zakho Kurdistan**. Its full-height Dalal Bridge scene follows Zakho's current local time and current weather—not the next prayer—with a contextual English greeting, an optional full-screen immersive view, and navigation for Prayer, Duas, Qibla, and Tasbeeh. The main screen replaces the in-app logo with a contextual greeting and shows “by Waleed Zaxoyi” beneath the prayer times; data-source credits are in Settings and the repository.

## Current app changes

- A recognizable, photo-real Dalal Bridge scene uses the four original `BridgeDay`, `BridgeDawn`, `BridgeNight`, and `BridgeRain` photos. Time-of-day transitions choose the matching photo; reported cloud cover drives subtle moving cloud layers, while clear nights can show stars, occasional meteors, and the moon. Weather-supported rain, lightning, snow, and fog appear only when reported; distant planes and small daytime bird flocks pass occasionally. Animation respects iOS Reduce Motion and pauses when its scene is hidden; the existing Settings switch remains available.
- The Prayer screen shows **Zakho Kurdistan** and a time-sensitive English greeting. Baghdad Time is not shown on the main screen. Tap the expand control for an immersive background with a Return button.
- Weather is labelled **Local Weather Estimate · Open-Meteo**. It shows air and feels-like temperatures separately, the model-valid time and last successful update in Zakho local time, plus optional humidity, wind, cloud cover and precipitation details. It retains the last success when offline and marks it stale after 45 minutes. The comparison sheet explains why Apple Weather may differ and never claims this estimate is a station reading.
- A native WidgetKit extension provides small, medium and large Home Screen prayer/weather widgets and inline, circular and rectangular Lock Screen widgets. The Lock Screen **Accessory Inline** prayer widget says `Next prayer · [time]` and deliberately omits the countdown; circular and rectangular prayer accessories keep their existing layouts. Widgets read the same versioned App Group weather and prayer snapshots, use explicit WidgetKit backgrounds, fall back to the last successful weather value while offline, and reload timelines after fresh app data. iOS manages the actual refresh budget and may defer updates.
- Prayer, Duas, Qibla and Tasbeeh are accessible from the bottom navigation. A live Qibla compass is optional and asks for While Using location only after the user enables it; it uses a short fix for true-north calibration, does not store or send location, and does not change the fixed Zakho weather/prayer location.
- Settings retain AlAdhan calculation method, Shafi'i/Hanafi Asr convention, 12/24-hour clock and individual prayer offsets.
- Optional local prayer reminders can be set separately for Fajr, Dhuhr, Asr, Maghrib and Isha: off, at prayer time, or 5/10/15/30 minutes before or after, with the iPhone default, Takbir, short Adhan, five short chime tones, or silence. The master switch starts off; iOS permission is requested only when the user enables reminders. A separate **Schedule test notification** action sends one local test alert after a selectable delay (5/10/30 seconds, 1 or 2 minutes; default 10 seconds), with its own independently selected sound, without changing the prayer schedule. Once scheduled, iOS can deliver it while the app is closed, subject to permission, Focus, Silent mode, alert and sound settings. The app checks permission again when returning from iPhone Settings, reports denied or quiet-only authorization, and never claims to bypass system controls. Using AlAdhan's monthly calendar, it queues a rolling 12-day window (at most 60 prayer notifications, below Apple's 64-request per-app pending limit). Open the app while online at least every 12 days to extend the queue; iOS does not guarantee background refreshes.

## Weather in Zakho

Open-Meteo receives the exact fixed weather point **37.14871° N, 42.68591° E** and `Asia/Baghdad` (UTC+3). Current air temperature, apparent/feels-like temperature, humidity, WMO weather code, day/night flag, wind speed/direction, precipitation and cloud cover are requested in explicit °C, km/h, degrees, percent and mm units; hourly and daily forecast values are also shared with widgets. While the app is active it refreshes every 15 minutes; after a failed request it keeps the previous successful reading rather than inventing a replacement. The exact requested city point and Open-Meteo's returned grid-cell center are reported separately in the details view.

Open-Meteo supplies model-based data, not a thermometer observation. The request uses the provider's default model-selection behavior; its current response does not expose one named model identifier. A fresh timestamped public observation from registered nearby Zakho station WMO 40605 was not available in the source check. A distant airport report is not substituted as Zakho weather. Apple Weather can use different model grids, stations, elevations, valid times and update cycles; a 22° vs 16° difference by itself cannot establish which app is closer at a particular street. See [Weather source review](WEATHER-SOURCE-REVIEW.md) for the opened sources, exact API response and station comparison.

## Prayer-time defaults

Prayer timings come from the AlAdhan Prayer Times API for Zakho coordinates **37.1445, 42.6856**, method 3 (Muslim World League) and school 0 (Shafi'i Asr calculation). They are calculated/configurable values, **not an official Ministry-issued Zakho timetable**. Different calculation methods, local mosque adjustments and offsets can change the display; check a local mosque or authority before relying on reminders.

## Add widgets on iPhone

- **Home Screen:** Touch and hold an empty area, tap **Edit** or **Add Widget**, search **ZBang** or **Zakho Weather**, choose small, medium or large, and add it.
- **Lock Screen:** Touch and hold the Lock Screen, choose **Customize**, select **Lock Screen**, tap a widget area, then choose **ZBang** or **Zakho Weather** and an inline, circular or rectangular style.
- Open the app once after installation so it can write current weather and prayer snapshots to the shared App Group. iOS may defer later widget timeline refreshes.

The app and extension both declare `group.com.waleedzaxoy.zakhoprayer`. For shared data to work in a signed sideloaded IPA, enable that App Group in the signing team and in provisioning profiles for both the app and widget extension. The workflow intentionally produces an **unsigned iPhone IPA** if signing inputs are absent.

## Build locally

Requirements: macOS with Xcode 15 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project ZakhoPrayer.xcodeproj \
  -scheme ZakhoPrayer \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

The GitHub Actions workflow verifies live Open-Meteo and AlAdhan responses and runs the app on an **iPhone 13 Pro Max simulator** at a 428 × 926-point viewport. UI tests check full-screen layout, live 12/24-hour prayer formatting, weather-source labeling, local reminder controls, immersive-mode exit and feature navigation. These checks do not prove behavior on a physically installed/re-signed iPhone or the iPhone widget gallery.

## Data sources and project research

- [AlAdhan Prayer Times API](https://aladhan.com/prayer-times-api) and [calculation methods](https://aladhan.com/calculation-methods)
- [Open-Meteo Forecast API](https://open-meteo.com/en/docs)
- [Apple WeatherKit attribution and sources](https://developer.apple.com/weatherkit/data-source-attribution/)
- [Apple notification permission](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications), [local scheduling](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app) and [notification sounds](https://developer.apple.com/documentation/usernotifications/unnotificationsound)
- [Apple Developer Forums: 64 pending local notifications per app](https://developer.apple.com/forums/thread/811171)
- [Notification platform notes and AlAdhan calendar validation](NOTIFICATION-PLATFORM-NOTES.md)
- [Kurdistan Region Ministry of Endowment and Religious Affairs services](https://gov.krd/english/government/entities/moera/services/)
- [Image credits](CREDITS.md)
- [Open-source WidgetKit code and architecture review](OPEN-SOURCE-RESEARCH.md)

The app does not claim AlAdhan's calculations are an official local timetable: the Ministry's public services page does not publish a Zakho schedule. See [Privacy Notes](PRIVACY.md) for fixed data points, App Group storage and the optional Qibla location permission.
