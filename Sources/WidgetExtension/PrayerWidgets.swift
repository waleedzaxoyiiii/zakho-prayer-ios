import Foundation
import SwiftUI
import WidgetKit

private struct WidgetPrayerTime: Identifiable {
    let name: String
    let time: String
    var id: String { name }
}

private struct PrayerWidgetEntry: TimelineEntry {
    let date: Date
    let nextName: String
    let nextTime: String
    let countdown: String
    let shortCountdown: String
    let progress: Double
    let today: [WidgetPrayerTime]
    let temperature: Int?
    let weatherTitle: String
    let weatherSymbol: String
    let backgroundName: String
}

private struct PrayerWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerWidgetEntry {
        PrayerWidgetEntry(
            date: Date(), nextName: "Maghrib", nextTime: "18:12", countdown: "42m", shortCountdown: "42m", progress: 0.62,
            today: [WidgetPrayerTime(name: "Fajr", time: "04:32"), WidgetPrayerTime(name: "Dhuhr", time: "12:04"), WidgetPrayerTime(name: "Asr", time: "15:28"), WidgetPrayerTime(name: "Maghrib", time: "18:12"), WidgetPrayerTime(name: "Isha", time: "19:39")],
            temperature: 22, weatherTitle: "Clear skies", weatherSymbol: "sun.max.fill", backgroundName: "BridgeDawn"
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (PrayerWidgetEntry) -> Void) {
        Task { completion(await makeEntry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerWidgetEntry>) -> Void) {
        Task {
            let entry = await makeEntry()
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
            completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
        }
    }

    private func makeEntry() async -> PrayerWidgetEntry {
        let now = Date()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        async let todayResult = fetchPrayers(for: now)
        async let tomorrowResult = fetchPrayers(for: tomorrow)
        async let weatherResult = fetchWeather()
        let today = await todayResult
        let tomorrowPrayers = await tomorrowResult
        let weather = await weatherResult

        let allToday = today.compactMap { prayer -> (WidgetPrayerTime, Date)? in
            guard let date = prayerDate(prayer.time, on: now) else { return nil }
            return (prayer, date)
        }
        let allTomorrow = tomorrowPrayers.compactMap { prayer -> (WidgetPrayerTime, Date)? in
            guard let date = prayerDate(prayer.time, on: tomorrow) else { return nil }
            return (prayer, date)
        }
        let all = allToday + allTomorrow
        let next = all.filter { $0.1 > now }.min(by: { $0.1 < $1.1 })
        let previous = all.filter { $0.1 <= now }.max(by: { $0.1 < $1.1 })
        let chosen = next?.0 ?? WidgetPrayerTime(name: "Fajr", time: "--:--")
        let minutesRemaining = max(0, Int((next?.1 ?? now).timeIntervalSince(now) / 60))
        let hours = minutesRemaining / 60
        let minutes = minutesRemaining % 60
        let countdown = hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
        let shortCountdown = hours > 0 ? "\(hours)h" : "\(minutes)m"
        let totalInterval = (next?.1 ?? now).timeIntervalSince(previous?.1 ?? now)
        let progress = totalInterval > 0 ? min(1, max(0, now.timeIntervalSince(previous?.1 ?? now) / totalInterval)) : 0
        let hour = calendar.component(.hour, from: now)
        let isNight = weather.map { $0.isDay == 0 } ?? (hour < 5 || hour >= 20)
        let weatherCode = weather?.code ?? 0
        let isWet = (45...48).contains(weatherCode) || (51...67).contains(weatherCode) || (80...82).contains(weatherCode) || (95...99).contains(weatherCode)
        let isGolden = (5..<8).contains(hour) || (16..<20).contains(hour)
        let prayerBackground: String
        switch chosen.name {
        case "Fajr", "Maghrib": prayerBackground = "BridgeDawn"
        case "Dhuhr", "Asr": prayerBackground = "BridgeDay"
        case "Isha": prayerBackground = "BridgeNight"
        default: prayerBackground = isNight ? "BridgeNight" : (isGolden ? "BridgeDawn" : "BridgeDay")
        }
        let background = isWet ? "BridgeRain" : prayerBackground

        return PrayerWidgetEntry(
            date: now,
            nextName: chosen.name,
            nextTime: chosen.time,
            countdown: countdown,
            shortCountdown: shortCountdown,
            progress: progress,
            today: today,
            temperature: weather.map { Int($0.temperature.rounded()) },
            weatherTitle: weatherTitle(for: weatherCode),
            weatherSymbol: weatherSymbol(for: weatherCode),
            backgroundName: background
        )
    }

    private func fetchPrayers(for date: Date) async -> [WidgetPrayerTime] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd-MM-yyyy"

        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.aladhan.com"
        components.path = "/v1/timings/\(formatter.string(from: date))"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: "37.1445"),
            URLQueryItem(name: "longitude", value: "42.6856"),
            URLQueryItem(name: "method", value: "3"),
            URLQueryItem(name: "school", value: "0")
        ]

        guard let url = components.url else { return [] }
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
            let decoded = try JSONDecoder().decode(AlAdhanWidgetResponse.self, from: data)
            return ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"].compactMap { name in
                guard let value = decoded.data.timings[name] else { return nil }
                return WidgetPrayerTime(name: name, time: String(value.prefix(5)))
            }
        } catch {
            return []
        }
    }

    private func fetchWeather() async -> WidgetWeather? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.open-meteo.com"
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: "37.1445"),
            URLQueryItem(name: "longitude", value: "42.6856"),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "timezone", value: "Asia/Baghdad")
        ]
        guard let url = components.url else { return nil }
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            return try JSONDecoder().decode(OpenMeteoWidgetResponse.self, from: data).current
        } catch {
            return nil
        }
    }

    private func prayerDate(_ time: String, on day: Date) -> Date? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.startOfDay(for: day))
    }

    private func weatherTitle(for code: Int) -> String {
        switch code {
        case 0: return "Clear skies"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Cloudy"
        case 45, 48: return "Foggy"
        case 51...67, 80...82: return "Rain"
        case 71...77, 85...86: return "Snow"
        case 95...99: return "Thunderstorm"
        default: return "Zakho weather"
        }
    }

    private func weatherSymbol(for code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85...86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.sun.fill"
        }
    }
}

private struct AlAdhanWidgetResponse: Decodable {
    let data: Payload
    struct Payload: Decodable { let timings: [String: String] }
}

private struct OpenMeteoWidgetResponse: Decodable {
    let current: WidgetWeather
}

private struct WidgetWeather: Decodable {
    let temperature: Double
    let code: Int
    let isDay: Int

    enum CodingKeys: String, CodingKey {
        case temperature = "temperature_2m"
        case code = "weather_code"
        case isDay = "is_day"
    }
}

private struct PrayerWidgetView: View {
    let entry: PrayerWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: "moon.stars.fill"))  \(entry.nextName) in \(entry.countdown)")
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
                Text("in \(entry.countdown)")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        case .systemMedium:
            mediumWidget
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
                    if let temperature = entry.temperature {
                        Label("\(temperature)°", systemImage: entry.weatherSymbol)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                    }
                }
                .foregroundStyle(.white.opacity(0.86))
                Spacer(minLength: 2)
                Text(entry.nextName)
                    .font(.system(size: 25, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(.white)
                HStack(alignment: .firstTextBaseline) {
                    Text("\(entry.nextTime)  ·  \(entry.countdown)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
                    Spacer(minLength: 1)
                }
                Text("NEXT PRAYER")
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
                    Text("in \(entry.countdown)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
                    if let temperature = entry.temperature {
                        Label("\(temperature)°  \(entry.weatherTitle)", systemImage: entry.weatherSymbol)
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
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private var backgroundImage: some View {
        Image(entry.backgroundName)
            .resizable()
            .scaledToFill()
            .clipped()
    }
}

struct ZakhoPrayerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ZakhoPrayerWidget", provider: PrayerWidgetProvider()) { entry in
            PrayerWidgetView(entry: entry)
        }
        .configurationDisplayName("Zakho Prayer")
        .description("Next prayer, daily schedule, and current weather for Zakho.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct ZakhoPrayerWidgetBundle: WidgetBundle {
    var body: some Widget {
        ZakhoPrayerWidget()
    }
}
