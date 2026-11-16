import Foundation
import SwiftUI
import WidgetKit

private struct WidgetPrayerTime: Identifiable {
    let name: String
    let time: String
    var id: String { name }
}

private func formattedWidgetHour(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
    formatter.dateFormat = SharedWidgetPrayerSettingsStore.load().uses24HourClock ? "HH" : "h a"
    return formatter.string(from: date)
}

private struct PrayerWidgetEntry: TimelineEntry {
    let date: Date
    let nextName: String
    let nextTime: String
    let countdown: String
    let shortCountdown: String
    let progress: Double
    let today: [WidgetPrayerTime]
    let weather: SharedWidgetWeather?
    let backgroundName: String
}

private struct PrayerWidgetProvider: TimelineProvider {
    private let timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current

    func placeholder(in context: Context) -> PrayerWidgetEntry {
        PrayerWidgetEntry(date: Date(), nextName: "Open Zakho Prayer", nextTime: "--:--", countdown: "", shortCountdown: "--", progress: 0, today: [], weather: nil, backgroundName: "BridgeNight")
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerWidgetEntry) -> Void) {
        Task { completion(await makeEntry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerWidgetEntry>) -> Void) {
        Task {
            let now = Date()
            let settings = SharedWidgetPrayerSettingsStore.load()
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            let baseDay = calendar.startOfDay(for: now)
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: baseDay) ?? baseDay
            async let todayResult = loadOrFetchPrayers(for: now, settings: settings)
            async let tomorrowResult = loadOrFetchPrayers(for: tomorrow, settings: settings)
            async let weatherResult = loadOrFetchWeather()
            let today = await todayResult
            let tomorrowPrayers = await tomorrowResult
            let weather = await weatherResult

            let endOfBaseDay = calendar.date(byAdding: .day, value: 1, to: baseDay) ?? now.addingTimeInterval(30 * 60)
            var dates = (0...30).compactMap { calendar.date(byAdding: .minute, value: $0, to: now) }.filter { $0 < endOfBaseDay }
            let boundaries = today.compactMap { prayerDate($0.time, on: now) }
                + tomorrowPrayers.compactMap { prayerDate($0.time, on: tomorrow) }
            dates.append(contentsOf: boundaries.filter { $0 >= now && $0 < endOfBaseDay && $0 <= now.addingTimeInterval(30 * 60) })
            let uniqueDates = Array(Set(dates.map { Int($0.timeIntervalSince1970) })).sorted().compactMap { Date(timeIntervalSince1970: TimeInterval($0)) }
            let entries = uniqueDates.map { makeEntry(at: $0, baseDay: baseDay, nextDay: tomorrow, today: today, tomorrow: tomorrowPrayers, weather: weather, settings: settings) }
            let lastDate = entries.last?.date ?? now.addingTimeInterval(30 * 60)
            completion(Timeline(entries: entries, policy: .after(min(lastDate, endOfBaseDay))))
        }
    }

    private func makeEntry() async -> PrayerWidgetEntry {
        let now = Date()
        let settings = SharedWidgetPrayerSettingsStore.load()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let baseDay = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: baseDay) ?? baseDay
        async let todayResult = loadOrFetchPrayers(for: now, settings: settings)
        async let tomorrowResult = loadOrFetchPrayers(for: tomorrow, settings: settings)
        async let weatherResult = loadOrFetchWeather()
        return makeEntry(at: now, baseDay: baseDay, nextDay: tomorrow, today: await todayResult, tomorrow: await tomorrowResult, weather: await weatherResult, settings: settings)
    }

    private func makeEntry(at date: Date, baseDay: Date, nextDay: Date, today: [WidgetPrayerTime], tomorrow: [WidgetPrayerTime], weather: SharedWidgetWeather?, settings: SharedWidgetPrayerSettings) -> PrayerWidgetEntry {
        let todayCandidates = today.compactMap { prayer -> (WidgetPrayerTime, Date)? in
            guard let prayerDate = prayerDate(prayer.time, on: baseDay) else { return nil }
            return (prayer, prayerDate)
        }
        let tomorrowCandidates = tomorrow.compactMap { prayer -> (WidgetPrayerTime, Date)? in
            guard let prayerDate = prayerDate(prayer.time, on: nextDay) else { return nil }
            return (prayer, prayerDate)
        }
        let all = todayCandidates + tomorrowCandidates
        let next = all.filter { $0.1 > date }.min(by: { $0.1 < $1.1 })
        let previous = all.filter { $0.1 <= date }.max(by: { $0.1 < $1.1 })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let displayedPrayers = calendar.isDate(date, inSameDayAs: baseDay) ? today : calendar.isDate(date, inSameDayAs: nextDay) ? tomorrow : []
        let displayedToday = displayedPrayers.map { WidgetPrayerTime(name: $0.name, time: displayPrayerTime($0.time, use24HourClock: settings.uses24HourClock)) }

        guard let next else {
            return PrayerWidgetEntry(date: date, nextName: "Prayer times unavailable", nextTime: "--:--", countdown: "Open app to retry", shortCountdown: "--", progress: 0, today: displayedToday, weather: weather, backgroundName: sceneBackground(weather: weather, date: date))
        }
        let minutesRemaining = max(0, Int(next.1.timeIntervalSince(date) / 60))
        let hours = minutesRemaining / 60
        let minutes = minutesRemaining % 60
        let countdown = hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        let shortCountdown = hours > 0 ? "\(hours)h" : "\(minutes)m"
        let previousDate = previous?.1 ?? date
        let totalInterval = next.1.timeIntervalSince(previousDate)
        let progress = totalInterval > 0 ? min(1, max(0, date.timeIntervalSince(previousDate) / totalInterval)) : 0
        return PrayerWidgetEntry(date: date, nextName: next.0.name, nextTime: displayPrayerTime(next.0.time, use24HourClock: settings.uses24HourClock), countdown: countdown, shortCountdown: shortCountdown, progress: progress, today: displayedToday, weather: weather, backgroundName: sceneBackground(weather: weather, date: date))
    }

    private func loadOrFetchPrayers(for date: Date, settings: SharedWidgetPrayerSettings) async -> [WidgetPrayerTime] {
        if let snapshot = SharedPrayerSnapshotStore.load(for: date, method: settings.calculationMethod, school: settings.asrSchool) {
            return SharedPrayerSnapshotStore.prayers(from: snapshot, offsets: settings.offsetMinutes).map { WidgetPrayerTime(name: $0.name, time: $0.rawTime) }
        }
        Task { await fetchAndCachePrayers(for: date, settings: settings) }
        return []
    }

    private func fetchAndCachePrayers(for date: Date, settings: SharedWidgetPrayerSettings) async {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier) else { return }
        let dayKey = SharedPrayerSnapshotStore.dayKey(for: date)
        let attemptKey = "widget.prayer.fetch.lastAttempt.\(dayKey).m\(settings.calculationMethod).s\(settings.asrSchool)"
        if let lastAttempt = defaults.object(forKey: attemptKey) as? Date,
           Date().timeIntervalSince(lastAttempt) < 5 * 60 { return }
        defaults.set(Date(), forKey: attemptKey)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd-MM-yyyy"
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.aladhan.com"
        components.path = "/v1/timings/\(formatter.string(from: date))"
        components.queryItems = [URLQueryItem(name: "latitude", value: "37.1445"), URLQueryItem(name: "longitude", value: "42.6856"), URLQueryItem(name: "method", value: String(settings.calculationMethod)), URLQueryItem(name: "school", value: String(settings.asrSchool))]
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
            if SharedPrayerSnapshotStore.save(raw, for: date, method: settings.calculationMethod, school: settings.asrSchool) {
                WidgetCenter.shared.reloadAllTimelines()
            }
        } catch {
            return
        }
    }

    private func loadOrFetchWeather() async -> SharedWidgetWeather? {
        if let fresh = SharedWidgetWeatherStore.cachedWeather(maxAge: 20 * 60) { return fresh }
        scheduleWeatherRefreshIfAllowed()
        return SharedWidgetWeatherStore.load()
    }

    private func scheduleWeatherRefreshIfAllowed() {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier) else { return }
        let attemptKey = "widget.weather.fetch.lastAttempt"
        if let lastAttempt = defaults.object(forKey: attemptKey) as? Date,
           Date().timeIntervalSince(lastAttempt) < 5 * 60 { return }
        defaults.set(Date(), forKey: attemptKey)

        Task {
            do {
                let refreshed = try await WeatherService().fetchCurrentWeather()
                if SharedWidgetWeatherStore.save(refreshed.sharedWidgetData) {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            } catch {
                return
            }
        }
    }

    private func displayPrayerTime(_ time: String, use24HourClock: Bool) -> String {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return time }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.startOfDay(for: Date())) else { return time }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = timeZone
        formatter.dateFormat = use24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }

    private func prayerDate(_ time: String, on day: Date) -> Date? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.startOfDay(for: day))
    }

    private func sceneBackground(weather: SharedWidgetWeather?, date: Date) -> String {
        if let code = weather?.weatherCode,
           (51...67).contains(code) || (80...82).contains(code) || (95...99).contains(code) {
            return "BridgeRain"
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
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

private struct PrayerWidgetView: View {
    let entry: PrayerWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            widgetContent.containerBackground(for: .widget) {
                Color(red: 0.035, green: 0.06, blue: 0.10)
            }
        } else {
            widgetContent.background(Color(red: 0.035, green: 0.06, blue: 0.10))
        }
    }

    @ViewBuilder
    private var widgetContent: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: "moon.stars.fill"))  Next prayer · \(entry.nextTime == "--:--" ? "Loading…" : entry.nextTime)")
                .accessibilityLabel(entry.nextTime == "--:--" ? "Next prayer time loading" : "Next prayer at \(entry.nextTime)")
        case .accessoryCircular:
            Gauge(value: entry.progress, in: 0...1) {
                Image(systemName: "moon.stars.fill")
            } currentValueLabel: {
                Text(entry.shortCountdown)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(Color(red: 0.95, green: 0.72, blue: 0.45))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("NEXT PRAYER  ·  \(entry.nextTime)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                Text(entry.nextName)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                Text(entry.countdown.isEmpty ? "Open app to load prayer times" : "in \(entry.countdown)")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        case .systemMedium:
            mediumWidget
        case .systemLarge:
            largeWidget
        default:
            smallWidget
        }
    }

    private var smallWidget: some View {
        ZStack {
            backgroundImage
            LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.68)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("ZAKHO", systemImage: "location.fill")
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
                Text(entry.nextName)
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.nextTime == "--:--" ? entry.countdown : "\(entry.nextTime)  ·  \(entry.countdown)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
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
                    Text(entry.nextName)
                        .font(.system(size: 25, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                    Text(entry.nextTime)
                        .font(.system(size: 13, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.84))
                    Text(entry.countdown.isEmpty ? "Open app to load" : "in \(entry.countdown)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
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
                                Text(prayer.name)
                                    .lineLimit(1)
                                Spacer(minLength: 1)
                                Text(prayer.time)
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
                        Text("ZAKHO PRAYER")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .tracking(1.5)
                            .foregroundStyle(.white.opacity(0.70))
                        Text(entry.nextName)
                            .font(.system(size: 31, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(entry.nextTime == "--:--" ? entry.countdown : "\(entry.nextTime)  ·  in \(entry.countdown)")
                            .font(.system(size: 14, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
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
                Text("Open Zakho Prayer to load today’s prayer times.")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.80))
                    } else {
                        ForEach(entry.today) { prayer in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(prayer.name.uppercased())
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .tracking(0.8)
                                    .foregroundStyle(.white.opacity(0.69))
                                Text(prayer.time)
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
        VStack(spacing: 5) {
            Text(formattedWidgetHour(hour.time))
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.78))
            Image(systemName: WeatherCondition(weatherCode: hour.weatherCode).symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
            Text("\(Int(hour.temperatureCelsius.rounded()))°")
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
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
            widgetContent.containerBackground(for: .widget) {
                Color(red: 0.035, green: 0.06, blue: 0.10)
            }
        } else {
            widgetContent.background(Color(red: 0.035, green: 0.06, blue: 0.10))
        }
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
                    Text(weather.locationName.uppercased())
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.82))
                    Spacer(minLength: 0)
                    HStack(alignment: .center, spacing: 5) {
                        Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                            .font(.system(size: 25, weight: .medium))
                            .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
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
                        Text(weather.locationName)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.82))
                        Text("LOCAL WEATHER ESTIMATE · OPEN-METEO")
                            .font(.system(size: 7, weight: .bold, design: .rounded))
                            .tracking(0.45)
                            .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
                        HStack(spacing: 7) {
                            Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                                .font(.system(size: 24, weight: .medium))
                                .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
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
                                    Text(formattedWidgetHour(hour.time))
                                        .frame(width: 38, alignment: .leading)
                                    Image(systemName: WeatherCondition(weatherCode: hour.weatherCode).symbol)
                                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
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
                            Text(weather.locationName.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .tracking(1.3)
                                .foregroundStyle(.white.opacity(0.76))
                            Text("LOCAL WEATHER ESTIMATE · OPEN-METEO")
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(0.55)
                                .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
                            Text("\(Int(weather.temperatureCelsius.rounded()))°")
                                .font(.system(size: 43, weight: .semibold, design: .rounded))
                            Text(WeatherCondition(weatherCode: weather.weatherCode).title)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                        }
                        Spacer(minLength: 8)
                        Image(systemName: WeatherCondition(weatherCode: weather.weatherCode).symbol)
                            .font(.system(size: 37, weight: .medium))
                            .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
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
                    Text("HOURLY FORECAST")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.72))
                    if weather.hourlyForecast.isEmpty {
                        Text("Hourly forecast is temporarily unavailable.")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.82))
                    } else {
                        HStack(spacing: 0) {
                            ForEach(Array(weather.hourlyForecast.prefix(6))) { hour in
                                VStack(spacing: 6) {
                                    Text(formattedWidgetHour(hour.time))
                                        .font(.system(size: 10, weight: .medium, design: .rounded))
                                        .foregroundStyle(.white.opacity(0.78))
                                    Image(systemName: WeatherCondition(weatherCode: hour.weatherCode).symbol)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
                                    Text("\(Int(hour.temperatureCelsius.rounded()))°")
                                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                                    if hour.precipitationProbability > 0 {
                                        Text("\(hour.precipitationProbability)%")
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
                .tint(Color(red: 0.95, green: 0.72, blue: 0.45))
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
                Text(weather.locationName)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                Text(WeatherCondition(weatherCode: weather.weatherCode).title)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            } else {
                Text("Open Zakho Prayer for weather")
                    .font(.caption)
            }
        }
    }

    private var inlineLockScreen: some View {
        if let weather = entry.weather {
            Text("Zakho \(Int(weather.temperatureCelsius.rounded()))° · \(WeatherCondition(weatherCode: weather.weatherCode).title)")
        } else {
            Text("Zakho weather unavailable")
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
                .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
            Text("Open Zakho Prayer")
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
        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        let index = Int(((normalized + 22.5) / 45).rounded(.down)) % directions.count
        return directions[index]
    }

    private func weatherFreshnessLabel(_ weather: SharedWidgetWeather) -> String {
        let validAt = weather.modelValidAt ?? weather.lastUpdated
        let isStale = Date().timeIntervalSince(validAt) > 45 * 60
        let prefix = isStale ? "STALE · " : ""
        return "\(prefix)Valid \(localTime(validAt)) · updated \(localTime(weather.lastUpdated)) Zakho local time"
    }

    private func localTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Baghdad")
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }
}

struct ZakhoPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZakhoPrayerWidget", provider: PrayerWidgetProvider()) { entry in
            PrayerWidgetView(entry: entry)
        }
        .configurationDisplayName("Zakho Prayer")
        .description("Next prayer, daily schedule, and current weather for Zakho.")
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
        ZakhoWeatherWidget()
    }
}
