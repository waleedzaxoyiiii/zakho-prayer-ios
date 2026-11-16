# Zakho Prayer

A native SwiftUI prayer-times app for Zakho, Iraq. The full-height iPhone screen centers the next prayer and daily schedule over a photo-real Dalal Bridge scene that adapts to the upcoming prayer and current weather.

## What changed

- A professional bridge-and-crescent brand mark and matching iPhone app icon replace the missing branding.
- An explicit launch storyboard declares a modern full-size iPhone app instead of legacy letterboxed compatibility mode. The photographic background fills the viewport without stretching, while the scrollable content respects the safe areas. A colored gradient remains visible if a scene asset cannot load.
- Photographic dawn, daytime, rainy, and moonlit Bridge scenes replace the cartoon-like vector drawing. The base scene follows the upcoming prayer (Fajr: dawn, Dhuhr/Asr: day, Maghrib: a warm sunset treatment of the golden-hour asset, Isha: night); current Zakho rain or storms select the rainy scene, clouds soften the light, and snow/fog add weather effects. Settings also offer next-prayer-only and weather-priority behavior.
- Settings now control the AlAdhan calculation method, Shafi'i/Hanafi Asr convention, 12/24-hour clock, scene behavior, and per-prayer adjustments from -30 to +30 minutes.
- A real WidgetKit extension provides prayer and dedicated weather widgets in small, medium, and large Home Screen sizes, plus inline, circular, and rectangular Lock Screen families. Weather widgets show live Zakho temperature, condition, location, and hourly forecasts. They read a versioned Codable snapshot shared by the app through `group.com.waleedzaxoy.zakhoprayer`, fetch again when the cache is stale, and keep the last successful data offline. Successful timelines request a refresh after about 30 minutes; failures retry after about 10 minutes. iOS controls the actual refresh budget and may defer updates.
- Prayer widgets share the app's calculation method, Asr school, 12/24-hour preference, and minute adjustments through the same App Group. Scenic prayer backgrounds follow the upcoming prayer and use a rainy scene for rain, storms, or fog.
- Raw daily prayer schedules are also shared through the App Group, keyed by Baghdad date, calculation method and Asr school. Matching data remain available offline; schedules from another day or method are never substituted. Clock-format changes are shared immediately without a network request. Prayer timelines include minute-by-minute entries and prayer boundaries within the next refresh window.
- Prayer calculations remain tied to Zakho coordinates and Asia/Baghdad time. The app does not request GPS access or create an account.

## Prayer-time defaults

Prayer times are requested from the AlAdhan Prayer Times API using Zakho coordinates (37.1445, 42.6856), calculation method 3 (Muslim World League), and school 0 (Shafi'i Asr calculation). Settings let you select another supported method or school and apply individual minute offsets. These are configurable defaults and may not match every local timetable; check your local authority before relying on the displayed times.

Current weather and hourly/daily forecast data come from Open-Meteo for the same fixed coordinates and `Asia/Baghdad` time zone. Settings do not change the location; the app remains purpose-built for Zakho. Open the app once after installation so the first shared snapshot is saved.

## Add widgets on iPhone

- **Home Screen:** Touch and hold an empty area, tap **Edit** or **Add Widget**, search for **Zakho Prayer** or **Zakho Weather**, choose small, medium, or large, and add it.
- **Lock Screen:** Touch and hold the Lock Screen, choose **Customize**, select **Lock Screen**, tap a widget area, then choose **Zakho Prayer** or **Zakho Weather** and an inline, circular, or rectangular style.

The app and its `.appex` widget extension both declare the same App Group. For App Group sharing to work in a signed sideloaded IPA, register/enable `group.com.waleedzaxoy.zakhoprayer` in the signing Apple Developer team and include the entitlement in the provisioning profiles used for the app and widget extension. The repository workflow intentionally produces an unsigned IPA when no signing inputs are configured.

## Build locally

Requirements: macOS with Xcode 15 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open ZakhoPrayer.xcodeproj
```

Choose the `ZakhoPrayer` scheme and an iPhone destination in Xcode. For a simulator build:

```sh
xcodebuild -project ZakhoPrayer.xcodeproj \
  -scheme ZakhoPrayer \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## Download an iPhone IPA

The private GitHub Actions `iOS Build` workflow builds an unsigned device IPA and uploads it as the `ZakhoPrayer-iPhone-IPA` artifact. A simulator build is separate and cannot be installed on an iPhone. The unsigned IPA is intended for Waleed's own annual-certificate signing/installation workflow; no signing files are stored in this repository.

CI creates or uses only an **iPhone 13 Pro Max** simulator for runtime testing. It captures the actual app, rejects solid-black compatibility bands at native 1284 × 2778 resolution, checks the 428 × 926-point viewport, and toggles the live UI between 12- and 24-hour formats, checking the next prayer and every prayer row. Screenshots and XCTest results are saved as private workflow artifacts. Device packaging checks require the launch storyboard, app/widget bundles and assets, correct bundle identifiers, valid ZIP contents, and ARM64 iOS-device binaries. Passing a simulator test does not prove behavior on a physically installed and re-signed iPhone.

The repository's image and research credits are in [CREDITS.md](CREDITS.md).

## Data sources

- [AlAdhan Prayer Times API](https://aladhan.com/prayer-times-api)
- [AlAdhan calculation methods](https://aladhan.com/calculation-methods)
- [Open-Meteo Forecast API](https://open-meteo.com/en/docs)
- [Kurdistan Region Ministry of Endowment and Religious Affairs — services](https://gov.krd/english/government/entities/moera/services/)

AlAdhan calculates times from the app’s Zakho coordinates, method, and Asr school. The Ministry’s public services page does not publish a Zakho timetable, so the app does not label calculated times as officially issued. Check a local mosque for any local timetable or minute adjustments.
