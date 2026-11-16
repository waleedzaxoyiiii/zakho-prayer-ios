# Zakho Prayer

A native SwiftUI prayer-times app for Zakho, Iraq. The compact screen centers the next prayer and a clean daily schedule over an original, photo-real Dalal Bridge scene that shifts with local time and current weather.

## What changed

- A professional bridge-and-crescent brand mark and matching iPhone app icon replace the missing branding.
- The interface is compact and glanceable: next prayer, countdown, progress, local weather, and the five daily prayers appear without a giant illustrated hero.
- Photographic dawn, daytime, sunset, rainy, and moonlit Bridge scenes replace the cartoon-like vector drawing. The base scene follows the upcoming prayer (Fajr: dawn, Dhuhr/Asr: day, Maghrib: sunset, Isha: night); current Zakho rain or storms select the rainy scene, and snow/fog add weather effects. Settings also offer next-prayer-only and weather-priority behavior.
- Settings now control the AlAdhan calculation method, Shafi'i/Hanafi Asr convention, 12/24-hour clock, scene behavior, and per-prayer adjustments from -30 to +30 minutes.
- A WidgetKit extension provides small and medium Home Screen widgets plus inline, circular, and rectangular Lock Screen widgets. The photo background follows the next prayer and switches to the rain scene during rain, storms, or fog. Widgets retrieve Zakho prayer/weather data and request a new timeline every 15 minutes; iOS may schedule actual updates less frequently. The extension currently uses the default Muslim World League/Shafi'i calculation settings.
- Prayer calculations remain tied to Zakho coordinates and Asia/Baghdad time. The app does not request GPS access or create an account.

## Prayer-time defaults

Prayer times are requested from the AlAdhan Prayer Times API using Zakho coordinates (37.1445, 42.6856), calculation method 3 (Muslim World League), and school 0 (Shafi'i Asr calculation). Settings let you select another supported method or school and apply individual minute offsets. These are configurable defaults and may not match every local timetable; check your local authority before relying on the displayed times.

Current weather comes from Open-Meteo for the same fixed coordinates and `Asia/Baghdad` time zone. Settings do not change the location; the app remains purpose-built for Zakho.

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

The repository's image and research credits are in [CREDITS.md](CREDITS.md).

## Data sources

- [AlAdhan Prayer Times API](https://aladhan.com/prayer-times-api)
- [Open-Meteo Forecast API](https://open-meteo.com/en/docs)
