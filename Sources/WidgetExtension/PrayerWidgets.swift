import Foundation
import SwiftUI
import WidgetKit

private struct WidgetPrayerTime: Identifiable {
    let name: String
    let time: String
    var id: String { name }
}

private func formattedWidgetHour(_ date: Date, timeZoneIdentifier: String) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: AppLanguage.identifier)
    formatter.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
    formatter.dateFormat = SharedWidgetPrayerSettingsStore.load().uses24HourClock ? "HH" : "h a"
    return formatter.string(from: date)
}

private struct PrayerWidgetEntry: TimelineEntry {
    let date: Date
    let cityName: String
    let timeZoneIdentifier: String
    let nextName: String
    let nextTime: String
    let inlineNextTime: String
    let followingName: String
    let followingTime: String
    let upcoming: [WidgetPrayerTime]
    let countdown: String
    let shortCountdown: String
    let progress: Double
    let today: [WidgetPrayerTime]
    let weather: SharedWidgetWeather?
    let backgroundName: String
}

private struct PrayerWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerWidgetEntry {
        let city = PrayerCityStore.load()
        return PrayerWidgetEntry(date: Date(), cityName: city.displayName, timeZoneIdentifier: city.timeZoneIdentifier, nextName: "Open app", nextTime: "--:--", inlineNextTime: "--:--", followingName: "", followingTime: "--:--", upcoming: [], countdown: "", shortCountdown: "--", progress: 0, today: [], weather: nil, backgroundName: "BridgeNight")
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerWidgetEntry) -> Void) {
        Task { completion(await makeEntry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerWidgetEntry>) -> Void) {
        Task {
            let now = Date()
            let city = PrayerCityStore.load()
            let settings = SharedWidgetPrayerSettingsStore.load()
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = city.timeZone
            let baseDay = calendar.startOfDay(for: now)
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: baseDay) ?? baseDay
            async let todayResult = loadOrFetchPrayers(for: now, settings: settings, city: city)
            async let tomorrowResult = loadOrFetchPrayers(for: tomorrow, settings: settings, city: city)
            async let weatherResult = loadOrFetchWeather(for: city)
            let today = await todayResult
            let tomorrowPrayers = await tomorrowResult
            let weather = await weatherResult

            let endOfBaseDay = calendar.date(byAdding: .day, value: 1, to: baseDay) ?? now.addingTimeInterval(30 * 60)
            var dates = (0...30).compactMap { calendar.date(byAdding: .minute, value: $0, to: now) }.filter { $0 < endOfBaseDay }
            let boundaries = today.compactMap { prayerDate($0.time, on: now, city: city) }
                + tomorrowPrayers.compactMap { prayerDate($0.time, on: tomorrow, city: city) }
            dates.append(contentsOf: boundaries.filter { $0 >= now && $0 < endOfBaseDay && $0 <= now.addingTimeInterval(30 * 60) })
            let uniqueDates = Array(Set(dates.map { Int($0.timeIntervalSince1970) })).sorted().compactMap { Date(timeIntervalSince1970: TimeInterval($0)) }
            let entries = uniqueDates.map { makeEntry(at: $0, baseDay: baseDay, nextDay: tomorrow, today: today, tomorrow: tomorrowPrayers, weather: weather, settings: settings, city: city) }
            let lastDate = entries.last?.date ?? now.addingTimeInterval(30 * 60)
            completion(Timeline(entries: entries, policy: .after(min(lastDate, endOfBaseDay))))
        }
    }

    private func makeEntry() async -> PrayerWidgetEntry {
        let now = Date()
        let city = PrayerCityStore.load()
        let settings = SharedWidgetPrayerSettingsStore.load()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let baseDay = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: baseDay) ?? baseDay
        async let todayResult = loadOrFetchPrayers(for: now, settings: settings, city: city)
        async let tomorrowResult = loadOrFetchPrayers(for: tomorrow, settings: settings, city: city)
        async let weatherResult = loadOrFetchWeather(for: city)
        return makeEntry(at: now, baseDay: baseDay, nextDay: tomorrow, today: await todayResult, tomorrow: await tomorrowResult, weather: await weatherResult, settings: settings, city: city)
    }

    private func makeEntry(at date: Date, baseDay: Date, nextDay: Date, today: [WidgetPrayerTime], tomorrow: [WidgetPrayerTime], weather: SharedWidgetWeather?, settings: SharedWidgetPrayerSettings, city: PrayerCity) -> PrayerWidgetEntry {
        let todayCandidates = today.compactMap { prayer -> (WidgetPrayerTime, Date)? in
            guard let prayerDate = prayerDate(prayer.time, on: baseDay, city: city) else { return nil }
            return (prayer, prayerDate)
        }
        let tomorrowCandidates = tomorrow.compactMap { prayer -> (WidgetPrayerTime, Date)? in
            guard let prayerDate = prayerDate(prayer.time, on: nextDay, city: city) else { return nil }
            return (prayer, prayerDate)
        }
        let all = todayCandidates + tomorrowCandidates
        let upcoming = all.filter { $0.1 > date }.sorted(by: { $0.1 < $1.1 })
        let previous = all.filter { $0.1 <= date }.max(by: { $0.1 < $1.1 })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let displayedPrayers = calendar.isDate(date, inSameDayAs: baseDay) ? today : calendar.isDate(date, inSameDayAs: nextDay) ? tomorrow : []
        let displayedToday = displayedPrayers.map { WidgetPrayerTime(name: $0.name, time: displayPrayerTime($0.time, use24HourClock: settings.uses24HourClock, city: city)) }
        let upcomingSnapshot = upcoming.prefix(5).map { prayer in
            WidgetPrayerTime(name: prayer.0.name, time: displayPrayerTime(prayer.0.time, use24HourClock: settings.uses24HourClock, city: city))
        }

        guard let next = upcoming.first else {
            return PrayerWidgetEntry(date: date, cityName: city.displayName, timeZoneIdentifier: city.timeZoneIdentifier, nextName: "Prayer times unavailable", nextTime: "--:--", inlineNextTime: "--:--", followingName: "", followingTime: "--:--", upcoming: [], countdown: "Open app to retry", shortCountdown: "--", progress: 0, today: displayedToday, weather: weather, backgroundName: sceneBackground(weather: weather, date: date, city: city))
        }
        let minutesRemaining = max(0, Int(next.1.timeIntervalSince(date) / 60))
        let hours = minutesRemaining / 60
        let minutes = minutesRemaining % 60
        let countdown = hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        let shortCountdown = hours > 0 ? "\(hours)h" : "\(minutes)m"
        let following = upcoming.dropFirst().first
        let followingName = following?.0.name ?? ""
        let followingTime = following.map { displayPrayerTime($0.0.time, use24HourClock: settings.uses24HourClock, city: city) } ?? "--:--"
        let previousDate = previous?.1 ?? date
        let totalInterval = next.1.timeIntervalSince(previousDate)
        let progress = totalInterval > 0 ? min(1, max(0, date.timeIntervalSince(previousDate) / totalInterval)) : 0
        return PrayerWidgetEntry(date: date, cityName: city.displayName, timeZoneIdentifier: city.timeZoneIdentifier, nextName: next.0.name, nextTime: displayPrayerTime(next.0.time, use24HourClock: settings.uses24HourClock, city: city), inlineNextTime: displayPrayerTime(next.0.time, use24HourClock: false, city: city), followingName: followingName, followingTime: followingTime, upcoming: upcomingSnapshot, countdown: countdown, shortCountdown: shortCountdown, progress: progress, today: displayedToday, weather: weather, backgroundName: sceneBackground(weather: weather, date: date, city: city))
    }

    private func loadOrFetchPrayers(for date: Date, settings: SharedWidgetPrayerSettings, city: PrayerCity) async -> [WidgetPrayerTime] {
        if let snapshot = SharedPrayerSnapshotStore.load(for: date, method: settings.calculationMethod, school: settings.asrSchool, city: city) {
            return SharedPrayerSnapshotStore.prayers(from: snapshot, offsets: settings.offsetMinutes).map { WidgetPrayerTime(name: $0.name, time: $0.rawTime) }
        }
        Task { await fetchAndCachePrayers(for: date, settings: settings, city: city) }
        return []
    }

    private func fetchAndCachePrayers(for date: Date, settings: SharedWidgetPrayerSettings, city: PrayerCity) async {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier) else { return }
        let dayKey = SharedPrayerSnapshotStore.dayKey(for: date, timeZone: city.timeZone)
        let attemptKey = "widget.prayer.fetch.lastAttempt.\(city.cacheKey).\(dayKey).m\(settings.calculationMethod).s\(settings.asrSchool)"
        if let lastAttempt = defaults.object(forKey: attemptKey) as? Date,
           Date().timeIntervalSince(lastAttempt) < 5 * 60 { return }
        defaults.set(Date(), forKey: attemptKey)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = city.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd-MM-yyyy"
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.aladhan.com"
        components.path = "/v1/timings/\(formatter.string(from: date))"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(city.latitude)),
            URLQueryItem(name: "longitude", value: String(city.longitude)),
            URLQueryItem(name: "method", value: String(settings.calculationMethod)),
            URLQueryItem(name: "school", value: String(settings.asrSchool))
        ]
        guard let url = components.url else { return }
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            let decoded = try JSONDecoder().decode(AlAdhanWidgetResponse.self, from: data)
            let raw = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"].compactMap { name -> SharedPrayerSnapshot.SharedPrayer? in
                guard let value = decoded.data.timings[name] else { return nil }
                return .init(name: name, rawTime: String(value.prefix(5)))
            }
            if SharedPrayerSnapshotStore.save(raw, for: date, method: settings.calculationMethod, school: settings.asrSchool, city: city) {
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch {
            return
        }
    }

    private func loadOrFetchWeather(for city: PrayerCity) async -> SharedWidgetWeather? {
        if let fresh = SharedWidgetWeatherStore.cachedWeather(for: city, maxAge: 20 * 60) { return fresh }
        scheduleWeatherRefreshIfAllowed(for: city)
        return SharedWidgetWeatherStore.load(for: city)
    }

    private func scheduleWeatherRefreshIfAllowed(for city: PrayerCity) {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier) else { return }
        let attemptKey = "widget.weather.fetch.lastAttempt.\(city.cacheKey)"
        if let lastAttempt = defaults.object(forKey: attemptKey) as? Date,
           Date().timeIntervalSince(lastAttempt) < 5 * 60 { return }
        defaults.set(Date(), forKey: attemptKey)

        Task {
            do {
                let refreshed = try await WeatherService().fetchCurrentWeather(for: city)
                if SharedWidgetWeatherStore.save(refreshed.sharedWidgetData, for: city) {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            } catch {
                return
            }
        }
    }

    private func displayPrayerTime(_ time: String, use24HourClock: Bool, city: PrayerCity) -> String {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return time }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.startOfDay(for: Date())) else { return time }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AppLanguage.identifier)
        formatter.timeZone = city.timeZone
        formatter.dateFormat = use24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }

    private func prayerDate(_ time: String, on day: Date, city: PrayerCity) -> Date? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.startOfDay(for: day))
    }

    private func sceneBackground(weather: SharedWidgetWeather?, date: Date, city: PrayerCity) -> String {
        if let code = weather?.weatherCode,
           (51...67).contains(code) || (80...82).contains(code) || (95...99).contains(code) {
            return "BridgeRain"
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let hour = calendar.component(.hour, from: date)
        let isDay = weather?.isDay ?? (6..<18).contains(hour)
        if !isDay { return "BridgeNight" }
        let hasSunlight = weather.map { WeatherCondition(weatherCode: $0.weatherCode) == .clear || WeatherCondition(weatherCode: $0.weatherCode) == .partlyCloudy } ?? false
        return hasSunlight && ((5..<8).contains(hour) || (16..<19).contains(hour)) ? "BridgeDawn" : "BridgeDay"
    }
}

private struct AlAdhanWidgetResponse: Decodable {
    let data: Payload
    struct Payload: Decodable { let timings: [String: String] }
}

private enum PrayerWidgetLayout {
    case nextPrayer
    case dailySchedule
    case countdown
}

private struct PrayerWidgetView: View {
    let entry: PrayerWidgetEntry
    let layout: PrayerWidgetLayout
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            localizedWidgetContent.containerBackground(for: .widget) {
                Color(red: 0.035, green: 0.06, blue: 0.10)
            }
        } else {
            localizedWidgetContent.background(Color(red: 0.035, green: 0.06, blue: 0.10))
        }
    }

    private var localizedWidgetContent: some View {
        widgetContent
            .environment(\.locale, Locale(identifier: AppLanguage.identifier))
            .environment(\.layoutDirection, AppLanguage.isArabic ? .rightToLeft : .leftToRight)
    }

    @ViewBuilder
    private var widgetContent: some View {
        switch layout {
        case .nextPrayer:
            switch family {
            case .accessoryInline:
                inlinePrayerContent
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .accessibilityLabel(inlinePrayerAccessibilityLabel)
            case .accessoryCircular:
                circularPrayerWidget
            case .accessoryRectangular:
                rectangularPrayerWidget
            case .systemMedium:
                mediumWidget
            case .systemLarge:
                largeWidget
            default:
                smallWidget
            }
        case .dailySchedule:
            switch family {
            case .accessoryInline:
                inlinePrayerContent
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .accessibilityLabel(inlinePrayerAccessibilityLabel)
            case .accessoryCircular:
                scheduleCircularWidget
            case .accessoryRectangular:
                scheduleRectangularWidget
            case .systemMedium:
                scheduleMediumWidget
            case .systemLarge:
                scheduleLargeWidget
            default:
                scheduleSmallWidget
            }
        case .countdown:
            switch family {
            case .accessoryInline:
                inlinePrayerContent
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .accessibilityLabel(inlinePrayerAccessibilityLabel)
            case .accessoryCircular:
                countdownCircularWidget
            case .accessoryRectangular:
                countdownRectangularWidget
            case .systemMedium:
                countdownMediumWidget
            case .systemLarge:
                countdownLargeWidget
            default:
                countdownSmallWidget
            }
        }
    }

    private var inlinePrayerContent: Text {
        let name = AppLanguage.prayerName(entry.nextName)
        let time = entry.inlineNextTime
        switch layout {
        case .nextPrayer:
            return Text(Image(systemName: "moon.stars.fill")) + Text(" \(name) · \(time)")
        case .dailySchedule:
            return Text(Image(systemName: "clock.fill")) + Text(" \(time)  →  \(name)")
        case .countdown:
            return Text(Image(systemName: "bell.fill")) + Text(" \(name) — \(time)")
        }
    }

    private var inlinePrayerAccessibilityLabel: String {
        "\(AppLanguage.prayerName(entry.nextName)), \(entry.inlineNextTime)"
    }

    @ViewBuilder
    private var circularPrayerWidget: some View {
        if SharedWidgetAppearanceStore.circularPrayerLayout == "time" {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "moon.stars.fill")
                        .font(.system(size: 9, weight: .medium))
                    amPMContrastedText(entry.nextTime)
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppLanguage.text(
                english: "\(AppLanguage.prayerName(entry.nextName)) at \(entry.nextTime)",
                arabic: "\(AppLanguage.prayerName(entry.nextName)) في \(entry.nextTime)"
            ))
        } else {
            Gauge(value: entry.progress, in: 0...1) {
                Image(systemName: "moon.stars.fill")
            } currentValueLabel: {
                Text(AppLanguage.countdown(entry.shortCountdown))
                    .font(.system(size: 9, weight: .bold, design: .rounded))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(AppAccentColor.widgetColor)
        }
    }

    @ViewBuilder
    private var rectangularPrayerWidget: some View {
        if SharedWidgetAppearanceStore.rectangularPrayerLayout == "schedule" {
            rectangularPrayerSchedule
        } else {
            rectangularNextPrayer
        }
    }

    private var rectangularNextPrayer: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("NEXT PRAYER  ·  \(entry.nextTime)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
            Text(AppLanguage.prayerName(entry.nextName))
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            Text(entry.countdown.isEmpty ? AppLanguage.localizedDynamic("Open app to load prayer times") : AppLanguage.text(english: "in \(entry.countdown)", arabic: "بعد \(AppLanguage.countdown(entry.countdown))"))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    private var rectangularPrayerSchedule: some View {
        let prayers = Array(entry.upcoming.prefix(3))
        return VStack(alignment: .leading, spacing: 2) {
            Text("PRAYER TIMES")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
            if prayers.isEmpty {
                Text(AppLanguage.localizedDynamic("Open app to load prayer times"))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
            } else {
                ForEach(prayers) { prayer in
                    HStack(spacing: 4) {
                        Text(AppLanguage.prayerName(prayer.name))
                        Spacer(minLength: 2)
                        amPMContrastedText(prayer.time).monospacedDigit()
                    }
                    .font(.system(size: 11, weight: prayer.name == entry.nextName ? .semibold : .medium, design: .rounded))
                }
            }
        }
    }

    private var scheduleSmallWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.76)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(entry.cityName.uppercased())
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(0.9)
                    Spacer(minLength: 2)
                    Image(systemName: "calendar")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(AppAccentColor.widgetColor)
                }
                .foregroundStyle(.white.opacity(0.82))
                Spacer(minLength: 0)
                Text(AppLanguage.prayerName(entry.nextName))
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("\(entry.nextTime)  ·  \(AppLanguage.countdown(entry.countdown))")
                    .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(AppAccentColor.widgetColor)
                Divider().overlay(.white.opacity(0.35))
                ForEach(Array(entry.upcoming.dropFirst().prefix(2))) { prayer in
                    HStack(spacing: 4) {
                        Text(AppLanguage.prayerName(prayer.name))
                        Spacer(minLength: 2)
                        amPMContrastedText(prayer.time).monospacedDigit()
                    }
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.82))
                }
            }
            .foregroundStyle(.white)
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var scheduleMediumWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.30), .black.opacity(0.76)], startPoint: .top, endPoint: .bottom)
            HStack(spacing: 11) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("NEXT PRAYER")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(1)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(AppLanguage.prayerName(entry.nextName))
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)
                    amPMContrastedText(entry.nextTime)
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                    Text(AppLanguage.text(english: "in \(entry.countdown)", arabic: "بعد \(AppLanguage.countdown(entry.countdown))"))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(AppAccentColor.widgetColor)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle().fill(.white.opacity(0.28)).frame(width: 1)

                VStack(alignment: .leading, spacing: 4) {
                    Text("TODAY'S PRAYER TIMES")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(0.5)
                        .foregroundStyle(.white.opacity(0.72))
                    prayerScheduleRows(entry.today, fontSize: 10)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
            .padding(13)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var scheduleLargeWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.cityName.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(1.2)
                            .foregroundStyle(.white.opacity(0.72))
                        Text("TODAY'S PRAYER TIMES")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .tracking(0.6)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(AppLanguage.prayerName(entry.nextName))
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                        Text("\(entry.nextTime) · \(AppLanguage.countdown(entry.countdown))")
                            .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(AppAccentColor.widgetColor)
                    }
                }
                Divider().overlay(.white.opacity(0.33))
                prayerScheduleRows(entry.today, fontSize: 14)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
    }

    private func prayerScheduleRows(_ prayers: [WidgetPrayerTime], fontSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if prayers.isEmpty {
                Text(AppLanguage.localizedDynamic("Open app to load prayer times"))
                    .font(.system(size: fontSize, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                ForEach(prayers) { prayer in
                    HStack(spacing: 6) {
                        Text(AppLanguage.prayerName(prayer.name))
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        amPMContrastedText(prayer.time).monospacedDigit()
                    }
                    .font(.system(size: fontSize, weight: prayer.name == entry.nextName ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(prayer.name == entry.nextName ? Color.white : Color.white.opacity(0.78))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(prayer.name == entry.nextName ? AppAccentColor.widgetColor.opacity(0.42) : Color.clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
            }
        }
    }

    private var scheduleCircularWidget: some View {
        Gauge(value: entry.progress, in: 0...1) {
            Image(systemName: "moon.stars.fill")
        } currentValueLabel: {
            Text(AppLanguage.countdown(entry.shortCountdown))
                .font(.system(size: 9, weight: .bold, design: .rounded))
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(AppAccentColor.widgetColor)
    }

    private var scheduleRectangularWidget: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("UPCOMING PRAYERS")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(.secondary)
            ForEach(Array(entry.upcoming.prefix(2))) { prayer in
                HStack(spacing: 4) {
                    Text(AppLanguage.prayerName(prayer.name))
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    amPMContrastedText(prayer.time).monospacedDigit()
                }
                .font(.system(size: 11, weight: prayer.name == entry.nextName ? .semibold : .medium, design: .rounded))
            }
            Text(AppLanguage.text(english: "in \(entry.countdown)", arabic: "بعد \(AppLanguage.countdown(entry.countdown))"))
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }

    private var countdownSmallWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.36), .black.opacity(0.80)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 5) {
                progressRing(size: 66, lineWidth: 5)
                Text(AppLanguage.prayerName(entry.nextName))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                Text("\(entry.nextTime)  ·  \(AppLanguage.countdown(entry.countdown))")
                    .font(.system(size: 9, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(AppAccentColor.widgetColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(.white)
            .padding(10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var countdownMediumWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.30), .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
            HStack(spacing: 14) {
                progressRing(size: 76, lineWidth: 6)
                VStack(alignment: .leading, spacing: 5) {
                    Text("COUNTDOWN TO PRAYER")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(0.65)
                        .foregroundStyle(.white.opacity(0.72))
                    Text(AppLanguage.prayerName(entry.nextName))
                        .font(.system(size: 21, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    HStack(spacing: 5) {
                        amPMContrastedText(entry.nextTime).monospacedDigit()
                        Text("·")
                        Text(AppLanguage.countdown(entry.countdown))
                    }
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(AppAccentColor.widgetColor)
                    HStack(spacing: 9) {
                        ForEach(Array(entry.upcoming.dropFirst().prefix(2))) { prayer in
                            HStack(spacing: 3) {
                                Text(AppLanguage.prayerName(prayer.name))
                                amPMContrastedText(prayer.time).monospacedDigit()
                            }
                            .font(.system(size: 8, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
            .padding(14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var countdownLargeWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.80)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    progressRing(size: 76, lineWidth: 6)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("COUNTDOWN TO PRAYER")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(0.75)
                            .foregroundStyle(.white.opacity(0.72))
                        Text(AppLanguage.prayerName(entry.nextName))
                            .font(.system(size: 22, weight: .semibold, design: .rounded))
                        Text("\(entry.nextTime)  ·  \(AppLanguage.countdown(entry.countdown))")
                            .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(AppAccentColor.widgetColor)
                    }
                    Spacer(minLength: 0)
                }
                Divider().overlay(.white.opacity(0.30))
                Text("TODAY'S PRAYER TIMES")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.7)
                    .foregroundStyle(.white.opacity(0.72))
                prayerScheduleRows(entry.today, fontSize: 12)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
    }

    private var countdownCircularWidget: some View {
        Gauge(value: entry.progress, in: 0...1) {
            Image(systemName: "moon.stars.fill")
        } currentValueLabel: {
            Text(AppLanguage.countdown(entry.shortCountdown))
                .font(.system(size: 9, weight: .bold, design: .rounded))
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(AppAccentColor.widgetColor)
    }

    private var countdownRectangularWidget: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(AppLanguage.prayerName(entry.nextName))
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Spacer(minLength: 2)
                amPMContrastedText(entry.nextTime).monospacedDigit()
            }
            .font(.system(size: 13, weight: .medium, design: .rounded))
            Text(AppLanguage.text(english: "in \(entry.countdown)", arabic: "بعد \(AppLanguage.countdown(entry.countdown))"))
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
            if !entry.followingName.isEmpty {
                HStack(spacing: 4) {
                    Text(AppLanguage.text(english: "Then", arabic: "ثم"))
                    Text(AppLanguage.prayerName(entry.followingName))
                    Spacer(minLength: 2)
                    amPMContrastedText(entry.followingTime).monospacedDigit()
                }
                .font(.system(size: 10, weight: .medium, design: .rounded))
            }
        }
    }

    private func progressRing(size: CGFloat, lineWidth: CGFloat) -> some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.22), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, entry.progress))))
                .stroke(AppAccentColor.widgetColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(AppLanguage.countdown(entry.shortCountdown))
                .font(.system(size: max(10, size * 0.18), weight: .bold, design: .rounded).monospacedDigit())
                .minimumScaleFactor(0.65)
                .lineLimit(1)
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppLanguage.text(english: "Time until \(AppLanguage.prayerName(entry.nextName)): \(entry.countdown)", arabic: "الوقت حتى \(AppLanguage.prayerName(entry.nextName)): \(AppLanguage.countdown(entry.countdown))"))
    }

    private var smallWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.68)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(entry.cityName.uppercased(), systemImage: "location.fill")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(1)
                    Spacer(minLength: 2)
                    if let weather = entry.weather {
                        Label("\(Int(weather.temperatureCelsius.rounded()))°", systemImage: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                }
                .foregroundStyle(.white.opacity(0.86))
                Spacer(minLength: 2)
                Text(AppLanguage.prayerName(entry.nextName))
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.nextTime == "--:--" ? AppLanguage.localizedDynamic(entry.countdown) : "\(entry.nextTime)  ·  \(AppLanguage.countdown(entry.countdown))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(AppAccentColor.widgetColor)
                    Spacer(minLength: 1)
                }
                Text(entry.nextTime == "--:--" ? "OPEN APP TO LOAD" : "NEXT PRAYER")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .tracking(1.4)
                    .foregroundStyle(.white.opacity(0.68))
            }
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var mediumWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.33), .black.opacity(0.72)], startPoint: .top, endPoint: .bottom)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("NEXT PRAYER")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.70))
                    Spacer(minLength: 0)
                    Text(AppLanguage.prayerName(entry.nextName))
                        .font(.system(size: 25, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    amPMContrastedText(entry.nextTime)
                        .font(.system(size: 13, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.84))
                    Text(entry.countdown.isEmpty ? AppLanguage.localizedDynamic("Open app to load") : AppLanguage.text(english: "in \(entry.countdown)", arabic: "بعد \(AppLanguage.countdown(entry.countdown))"))
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(AppAccentColor.widgetColor)
                    if let weather = entry.weather {
                        Label("\(Int(weather.temperatureCelsius.rounded()))°  ·  \(WeatherCondition(weatherCode: weather.weatherCode).title)", systemImage: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                            .font(.system(size: 8, weight: .medium, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(.white.opacity(0.79))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(.white.opacity(0.22))
                    .frame(width: 1)

                VStack(alignment: .leading, spacing: 3) {
                    if entry.today.isEmpty {
                        Text("Open app to load prayer times")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.75))
                    } else {
                        ForEach(entry.today) { prayer in
                            HStack(spacing: 4) {
                                Text(AppLanguage.prayerName(prayer.name))
                                    .lineLimit(1)
                                Spacer(minLength: 1)
                                amPMContrastedText(prayer.time)
                                    .monospacedDigit()
                            }
                            .font(.system(size: 10, weight: prayer.name == entry.nextName ? .semibold : .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(prayer.name == entry.nextName ? 1 : 0.75))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var largeWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.34), .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.cityName.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(1.5)
                            .foregroundStyle(.white.opacity(0.70))
                        Text(AppLanguage.prayerName(entry.nextName))
                            .font(.system(size: 31, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(entry.nextTime == "--:--" ? AppLanguage.localizedDynamic(entry.countdown) : "\(entry.nextTime)  ·  \(AppLanguage.text(english: "in \(entry.countdown)", arabic: "بعد \(AppLanguage.countdown(entry.countdown))"))")
                            .font(.system(size: 14, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(AppAccentColor.widgetColor)
                    }
                    Spacer(minLength: 8)
                    if let weather = entry.weather {
                        VStack(alignment: .trailing, spacing: 2) {
                            Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                                .font(.system(size: 25, weight: .medium))
                            Text("\(Int(weather.temperatureCelsius.rounded()))°")
                                .font(.system(size: 27, weight: .semibold, design: .rounded))
                            Text(WeatherCondition(weatherCode: weather.weatherCode).title)
                                .font(.system(size: 9, weight: .medium, design: .rounded))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white)
                    }
                }

                Divider().overlay(.white.opacity(0.25))

        HStack(spacing: 8) {
            if entry.today.isEmpty {
                Text("Open the app to load today's prayer times.")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.80))
                    } else {
                        ForEach(entry.today) { prayer in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(AppLanguage.prayerName(prayer.name))
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .tracking(0.8)
                                    .foregroundStyle(.white.opacity(0.69))
                                amPMContrastedText(prayer.time)
                                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }

                if let weather = entry.weather, !weather.hourlyForecast.isEmpty {
                    Divider().overlay(.white.opacity(0.25))
                    HStack(spacing: 0) {
                        ForEach(Array(weather.hourlyForecast.prefix(6))) { hour in
                            hourlyForecastCell(hour)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(15)
        }
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
    }

    private func hourlyForecastCell(_ hour: SharedWeatherHour) -> some View {
        let probability = hour.precipitationProbability.map { "\($0)%" } ?? "—"
        let amount = hour.precipitationMillimeters.map { String(format: "%.1f", $0) + "mm" } ?? "—"
        return VStack(spacing: 5) {
            Text(formattedWidgetHour(hour.time, timeZoneIdentifier: entry.timeZoneIdentifier))
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.78))
            Image(systemName: WeatherCondition(weatherCode: hour.weatherCode).symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppAccentColor.widgetColor)
            Text("\(Int(hour.temperatureCelsius.rounded()))°")
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
            Text("\(probability) · \(amount)")
                .font(.system(size: 6, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.76))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var backgroundImage: some View {
        ZStack {
            Image(entry.backgroundName)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            if entry.weather.map({ WeatherCondition(weatherCode: $0.weatherCode) == .fog }) == true {
                LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.05), .white.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .blur(radius: 6)
                    .blendMode(.screen)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ZakhoWeatherWidgetView: View {
    let entry: PrayerWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            localizedWidgetContent.containerBackground(for: .widget) {
                Color(red: 0.035, green: 0.06, blue: 0.10)
            }
        } else {
            localizedWidgetContent.background(Color(red: 0.035, green: 0.06, blue: 0.10))
        }
    }

    private var localizedWidgetContent: some View {
        widgetContent
            .environment(\.locale, Locale(identifier: AppLanguage.identifier))
            .environment(\.layoutDirection, AppLanguage.isArabic ? .rightToLeft : .leftToRight)
    }

    @ViewBuilder
    private var widgetContent: some View {
        switch family {
        case .accessoryCircular:
            circularLockScreen
        case .accessoryRectangular:
            rectangularLockScreen
        case .accessoryInline:
            inlineLockScreen
        case .systemMedium:
            mediumWeather
        case .systemLarge:
            largeWeather
        default:
            smallWeather
        }
    }

    private var smallWeather: some View {
        ZStack {
            weatherBackground
            if let weather = entry.weather {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.cityName.uppercased())
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.82))
                    Spacer(minLength: 0)
                    HStack(alignment: .center, spacing: 5) {
                        Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                            .font(.system(size: 25, weight: .medium))
                            .foregroundStyle(AppAccentColor.widgetColor)
                        Spacer(minLength: 0)
                        Text("\(Int(weather.temperatureCelsius.rounded()))°")
                            .font(.system(size: 33, weight: .semibold, design: .rounded))
                            .minimumScaleFactor(0.75)
                    }
                    Text(WeatherCondition(weatherCode: weather.weatherCode).title)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                    Text("ESTIMATE · OPEN-METEO")
                        .font(.system(size: 7, weight: .bold, design: .rounded))
                        .tracking(0.55)
                        .foregroundStyle(.white.opacity(0.76))
                    if let high = weather.highCelsius, let low = weather.lowCelsius {
                        Text("H: \(Int(high.rounded()))°   L: \(Int(low.rounded()))°")
                            .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.78))
                    }
                }
                .foregroundStyle(.white)
                .padding(12)
            } else {
                emptyState
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var mediumWeather: some View {
        ZStack {
            weatherBackground
            if let weather = entry.weather {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.cityName)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.82))
                        Text("LOCAL WEATHER ESTIMATE · OPEN-METEO")
                            .font(.system(size: 7, weight: .bold, design: .rounded))
                            .tracking(0.45)
                            .foregroundStyle(AppAccentColor.widgetColor)
                        HStack(spacing: 7) {
                            Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                                .font(.system(size: 24, weight: .medium))
                                .foregroundStyle(AppAccentColor.widgetColor)
                            Text("\(Int(weather.temperatureCelsius.rounded()))°")
                                .font(.system(size: 34, weight: .semibold, design: .rounded))
                                .minimumScaleFactor(0.8)
                        }
                        Text(WeatherCondition(weatherCode: weather.weatherCode).title)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                        if let high = weather.highCelsius, let low = weather.lowCelsius {
                            Text("H: \(Int(high.rounded()))°  L: \(Int(low.rounded()))°")
                                .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.78))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Rectangle().fill(.white.opacity(0.25)).frame(width: 1)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("HOURLY FORECAST")
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(.white.opacity(0.69))
                        if weather.hourlyForecast.isEmpty {
                            Text("Forecast unavailable")
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.8))
                        } else {
                            ForEach(Array(weather.hourlyForecast.prefix(4))) { hour in
                                HStack(spacing: 5) {
                                    Text(formattedWidgetHour(hour.time, timeZoneIdentifier: entry.timeZoneIdentifier))
                                        .frame(width: 38, alignment: .leading)
                                    Image(systemName: WeatherCondition(weatherCode: hour.weatherCode).symbol)
                                        .foregroundStyle(AppAccentColor.widgetColor)
                                    Spacer(minLength: 1)
                                    Text("\(Int(hour.temperatureCelsius.rounded()))°")
                                        .monospacedDigit()
                                }
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.white)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(13)
            } else {
                emptyState
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var largeWeather: some View {
        ZStack {
            weatherBackground
            if let weather = entry.weather {
                VStack(alignment: .leading, spacing: 13) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.cityName.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .tracking(1.3)
                                .foregroundStyle(.white.opacity(0.76))
                            Text("LOCAL WEATHER ESTIMATE · OPEN-METEO")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(0.55)
                                .foregroundStyle(AppAccentColor.widgetColor)
                            Text("\(Int(weather.temperatureCelsius.rounded()))°")
                                .font(.system(size: 43, weight: .semibold, design: .rounded))
                            Text(WeatherCondition(weatherCode: weather.weatherCode).title)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                        }
                        Spacer(minLength: 8)
                        Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                            .font(.system(size: 37, weight: .medium))
                            .foregroundStyle(AppAccentColor.widgetColor)
                    }

                    HStack(spacing: 14) {
                        metric("FEELS LIKE", value: weather.apparentTemperatureCelsius.map { "\(Int($0.rounded()))°" } ?? "—")
                        metric("HUMIDITY", value: "\(weather.humidityPercent)%")
                        let direction = weather.windDirectionDegrees.map { " \(windDirection($0))" } ?? ""
                        metric("WIND", value: "\(Int(weather.windSpeedKmh.rounded())) km/h\(direction)")
                        if let high = weather.highCelsius, let low = weather.lowCelsius {
                            metric("HIGH / LOW", value: "\(Int(high.rounded()))° / \(Int(low.rounded()))°")
                        }
                    }

                    Divider().overlay(.white.opacity(0.28))
                    Text(AppLanguage.text(english: "HOURLY FORECAST", arabic: "التوقعات الساعية"))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.72))
                    Text(AppLanguage.text(
                        english: "Precipitation is for the hour ending at each time.",
                        arabic: "الهطول للساعة المنتهية عند كل وقت."
                    ))
                    .font(.system(size: 7, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.66))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    if weather.hourlyForecast.isEmpty {
                        Text("Hourly forecast is temporarily unavailable.")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.82))
                    } else {
                        HStack(spacing: 0) {
                            ForEach(Array(weather.hourlyForecast.prefix(6))) { hour in
                                VStack(spacing: 6) {
                                    Text(formattedWidgetHour(hour.time, timeZoneIdentifier: entry.timeZoneIdentifier))
                                        .font(.system(size: 10, weight: .medium, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.78))
                                    Image(systemName: WeatherCondition(weatherCode: hour.weatherCode).symbol)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(AppAccentColor.widgetColor)
                                    Text("\(Int(hour.temperatureCelsius.rounded()))°")
                                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                    if let probability = hour.precipitationProbability {
                                        Text("\(probability)%")
                                            .font(.system(size: 8, weight: .medium, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.72))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    Text(weatherFreshnessLabel(weather))
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.62))
                }
                .foregroundStyle(.white)
                .padding(16)
            } else {
                emptyState
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
    }

    private var circularLockScreen: some View {
        Group {
            if let weather = entry.weather {
                Gauge(value: min(50, max(-30, weather.temperatureCelsius)), in: -30...50) {
                    Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                } currentValueLabel: {
                    Text("\(Int(weather.temperatureCelsius.rounded()))°")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
                .gaugeStyle(.accessoryCircular)
                .tint(AppAccentColor.widgetColor)
            } else {
                Image(systemName: "cloud")
            }
        }
    }

    private var rectangularLockScreen: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let weather = entry.weather {
                HStack(spacing: 5) {
                    Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                    Text("\(Int(weather.temperatureCelsius.rounded()))°")
                        .fontWeight(.semibold)
                }
                .font(.system(size: 17, weight: .medium, design: .rounded))
                Text(entry.cityName)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                Text(WeatherCondition(weatherCode: weather.weatherCode).title)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            } else {
                Text("Open the app for weather")
                    .font(.caption)
            }
        }
    }

    private var inlineLockScreen: some View {
        if let weather = entry.weather {
            Text("\(entry.cityName) · \(Int(weather.temperatureCelsius.rounded()))° · \(WeatherCondition(weatherCode: weather.weatherCode).title)")
        } else {
            Text("Weather unavailable")
        }
    }

    private var weatherBackground: some View {
        ZStack {
            Image(entry.backgroundName)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            if entry.weather.map({ WeatherCondition(weatherCode: $0.weatherCode) == .fog }) == true {
                LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.05), .white.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .blur(radius: 6)
                    .blendMode(.screen)
            }
            LinearGradient(colors: [.black.opacity(0.30), .black.opacity(0.72)], startPoint: .top, endPoint: .bottom)
        }
        .accessibilityHidden(true)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "cloud.sun.fill")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(AppAccentColor.widgetColor)
            Text("Open the app")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
            Text("to load live weather")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(12)
    }

    private func metric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 7, weight: .bold, design: .rounded))
                .tracking(0.7)
                .foregroundStyle(.white.opacity(0.65))
            Text(value)
                .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func windDirection(_ degrees: Double) -> String {
        let english = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let arabic = ["شمال", "شمال شرق", "شرق", "جنوب شرق", "جنوب", "جنوب غرب", "غرب", "شمال غرب"]
        let directions = AppLanguage.isArabic ? arabic : english
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        let index = Int(((normalized + 22.5) / 45).rounded(.down)) % directions.count
        return directions[index]
    }

    private func weatherFreshnessLabel(_ weather: SharedWidgetWeather) -> String {
        let validAt = weather.modelValidAt ?? weather.lastUpdated
        let isStale = Date().timeIntervalSince(validAt) > 45 * 60
        return AppLanguage.text(
            english: "\(isStale ? "STALE · " : "")Valid \(localTime(validAt, timeZoneIdentifier: entry.timeZoneIdentifier)) · updated \(localTime(weather.lastUpdated, timeZoneIdentifier: entry.timeZoneIdentifier)) local time",
            arabic: "\(isStale ? "قراءة قديمة · " : "")صالحة عند \(localTime(validAt, timeZoneIdentifier: entry.timeZoneIdentifier)) · حُدّثت \(localTime(weather.lastUpdated, timeZoneIdentifier: entry.timeZoneIdentifier)) بالتوقيت المحلي"
        )
    }

    private func localTime(_ date: Date, timeZoneIdentifier: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AppLanguage.identifier)
        formatter.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .current
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}

struct ZakhoPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetTimelineReloader.nextPrayerKind, provider: PrayerWidgetProvider()) { entry in
            PrayerWidgetView(entry: entry, layout: .nextPrayer)
        }
        .configurationDisplayName("ZBang — Next")
        .description("Upcoming prayer and countdown for Zakho.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct ZakhoPrayerScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetTimelineReloader.scheduleKind, provider: PrayerWidgetProvider()) { entry in
            PrayerWidgetView(entry: entry, layout: .dailySchedule)
        }
        .configurationDisplayName("ZBang Prayer Schedule")
        .description("Today's prayer schedule and upcoming prayer times for Zakho.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct ZakhoPrayerCountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetTimelineReloader.countdownKind, provider: PrayerWidgetProvider()) { entry in
            PrayerWidgetView(entry: entry, layout: .countdown)
        }
        .configurationDisplayName("ZBang Prayer Countdown")
        .description("A progress ring and the time remaining until the next prayer.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

struct ZakhoWeatherWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZakhoWeatherWidget", provider: PrayerWidgetProvider()) { entry in
            ZakhoWeatherWidgetView(entry: entry)
        }
        .configurationDisplayName("Zakho Weather")
        .description("Live conditions, temperature, and hourly forecast for Zakho.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct ZakhoPrayerWidgetBundle: WidgetBundle {
    var body: some Widget {
        ZakhoPrayerWidget()
        ZakhoPrayerScheduleWidget()
        ZakhoPrayerCountdownWidget()
        ZakhoWeatherWidget()
    }
}
