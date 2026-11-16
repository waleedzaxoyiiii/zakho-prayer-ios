# Open-source implementation review

The review was performed against shallow clones of source branches, not only repository landing pages. Revisions reviewed: `cemgirgin-dev/WeatherAppDemo` `7b4535c`, `and3rn3t/weather-app` `0e89def`, and `SachinSAgrawal/Custom-Widgets` `56fe9be`. No source code, logos, or third-party artwork was copied into Zakho Prayer; the implementation below was written for this project.

## WeatherAppDemo

Source: [cemgirgin-dev/WeatherAppDemo](https://github.com/cemgirgin-dev/WeatherAppDemo)

- `WeatherWidgetExtension/WeatherWidget.swift` decodes an app-group weather snapshot and schedules a timeline roughly every 30 minutes. The extension registers `.systemSmall` and `.systemMedium`.
- `WeatherAppDemo/Services/WidgetDataService.swift` writes current conditions, location, high/low and hourly data to the shared group and reloads WidgetKit timelines. Both targets declare the same app group.
- No license was identified in the reviewed repository. It was used only to understand a basic app-writes/widget-reads architecture; its source was not copied or adapted.

## and3rn3t/weather-app

Source: [and3rn3t/weather-app](https://github.com/and3rn3t/weather-app) · MIT licensed.

- The project contains a real `.appex` target embedded in its app, and both targets declare their matching App Group. `Andernet Weather Widget/Andernet_Weather_Widget.swift` is the compiled extension implementation: it reads shared Codable data and requests another timeline after about 30 minutes.
- The distinct `weather/Sources/Views/WeatherWidget.swift` includes small, medium, large, and Lock Screen families, configurable location/units, caching and retry logic. This is separate from the simple shared-data reader in the embedded extension; a view elsewhere in the repository should not be mistaken for the code actually registered by the app extension.
- Freshness and durable-cache fallback patterns informed the requirements; none of its source was copied.

## Custom-Widgets

Source: [SachinSAgrawal/Custom-Widgets](https://github.com/SachinSAgrawal/Custom-Widgets) · MIT licensed.

- The checked-in Xcode project has an app target and embeds `WidgetsExtension.appex`; both entitlement files declare `group.SachinAgrawal.CustomWidgets`.
- `Widgets/Lock Screen/WeatherWidget.swift` performs real network fetching and implements an AppIntent-configurable accessory rectangular weather widget. `Widgets/SharedStore.swift` centralizes its app-group/cache keys and weather freshness/retry state; `WidgetBundle` registers the widget.
- Its weather UI is limited to `.accessoryRectangular` and depends on an OpenWeatherMap key and location permissions. The app-group cache pattern is relevant, but the dependency and narrow family support do not meet this app's requirements; no source was copied.

## Project-specific decisions

Zakho Prayer registers a native WidgetKit extension rather than a preview/mockup, with its own small/medium/large Home Screen and inline/circular/rectangular Lock Screen families. The app and extension share `group.com.waleedzaxoy.zakhoprayer` through a versioned Codable snapshot and WidgetKit timelines. The app fetches weather from Open-Meteo for the fixed Zakho point, writes the successful snapshot and reloads all timelines every 15 minutes while active, retains stale data on network failure, and marks it stale after 45 minutes. WidgetKit's refresh budget may still defer updates. Prayer schedules use AlAdhan and the same shared-store pattern. The App Group must be enabled in both profiles used to sign a sideloaded build.

See [Weather source review](WEATHER-SOURCE-REVIEW.md) for the verified live API location, units and observation-versus-model comparison; see [CREDITS](CREDITS.md) for image licensing.
