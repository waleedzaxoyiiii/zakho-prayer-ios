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

## GitHub Actions and iPhone-installable IPA

The `iOS Build` workflow builds a simulator app on pushes and can be started manually from the repository's Actions tab. A simulator build is not an iPhone-installable IPA.

To export a directly installable IPA, configure these GitHub Actions repository secrets:

- `APPLE_CERTIFICATE_BASE64`: Base64-encoded `.p12` signing certificate, including its private key.
- `APPLE_CERTIFICATE_PASSWORD`: Password used to export that `.p12`.
- `APPLE_PROVISIONING_PROFILE_BASE64`: Base64-encoded Ad Hoc provisioning profile for this app. The profile must match the certificate and include the iPhone UDID(s) on which the IPA will be installed.
- `APPLE_TEAM_ID`: Apple Developer Team ID that owns the certificate and profile.

The workflow exports an Ad Hoc IPA by default for direct installation on registered devices. If you use a development profile instead, set the repository variables `APPLE_EXPORT_METHOD=development` and `APPLE_SIGNING_IDENTITY=Apple Development`; the default signing identity is `Apple Distribution`. After a signed build, GitHub Actions uploads `ZakhoPrayer.ipa` as an artifact. Pushing a version tag such as `v1.0.0` also attaches the signed IPA to a private GitHub Release.

An annual Apple Developer membership alone is not enough to sign the build: the matching certificate with private key, Team ID, and device-specific provisioning profile are required. Do not commit signing files or secrets to this repository.

## Data sources

- [AlAdhan Prayer Times API](https://aladhan.com/prayer-times-api)
- [Open-Meteo Forecast API](https://open-meteo.com/en/docs)
