# Zakho Prayer

A native SwiftUI prayer-times app for Zakho, Iraq. Its illustrated Dalal Bridge and river scene shifts with the time of day and current local weather.

## Features

- Daily Fajr, Dhuhr, Asr, Maghrib, and Isha times for Zakho.
- A live countdown to the next prayer, including the next day's Fajr.
- Current temperature and weather conditions, used to adapt the background.
- A custom, layered bridge-and-river illustration drawn in SwiftUI; no photo assets or location permission are required.
- English interface and English project documentation.

## Prayer-time defaults

Prayer times are requested from the AlAdhan Prayer Times API using Zakho coordinates (37.1445, 42.6856), calculation method 3 (Muslim World League), and school 0 (Shafi'i Asr calculation). These are starter defaults and may not match every local timetable. If you follow a specific local calculation method or offset, update `PrayerService.swift` before relying on the displayed times.

The app requests current weather from Open-Meteo for the same fixed coordinates and `Asia/Baghdad` time zone. It does not request GPS access, create an account, or include analytics.

## Build locally

Requirements: macOS with Xcode 15 or later, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open ZakhoPrayer.xcodeproj
```

Choose the `ZakhoPrayer` scheme and an iPhone destination in Xcode. For a simulator build from the command line:

```sh
xcodebuild -project ZakhoPrayer.xcodeproj \
  -scheme ZakhoPrayer \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

## Download an iPhone IPA

Every successful `iOS Build` workflow run builds a device-targeted `ZakhoPrayer-unsigned.ipa` and uploads it as the private `ZakhoPrayer-iPhone-IPA` artifact. Download it from the run page under the repository's Actions tab. Artifacts are kept for 30 days. A simulator build is separate and cannot be installed on an iPhone.

The device IPA is unsigned by default. Use your annual certificate and your preferred installer/signing tool if it requires signing; no signing certificate needs to be added to this repository. If you create a version tag such as `v1.0.0`, the workflow also publishes the IPA as an asset on a private GitHub Release, so the download link remains available with the release.

If you later want GitHub Actions to sign the IPA itself, configure the following repository secrets: `APPLE_CERTIFICATE_BASE64` (a base64-encoded `.p12` including the private key), `APPLE_CERTIFICATE_PASSWORD`, `APPLE_PROVISIONING_PROFILE_BASE64` (a matching profile containing the device UDID), and `APPLE_TEAM_ID`. Ad Hoc signing is the default. A development profile can be selected with the repository variables `APPLE_EXPORT_METHOD=development` and `APPLE_SIGNING_IDENTITY=Apple Development`; the default identity is `Apple Distribution`. Never commit signing files or secrets.

## Data sources

- [AlAdhan Prayer Times API](https://aladhan.com/prayer-times-api)
- [Open-Meteo Forecast API](https://open-meteo.com/en/docs)
