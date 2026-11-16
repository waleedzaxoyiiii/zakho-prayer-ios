import Foundation

struct SharedWeatherHour: Codable, Equatable, Identifiable {
    let time: Date
    let temperatureCelsius: Double
    let weatherCode: Int
    let precipitationProbability: Int

    var id: Date { time }
}

struct SharedWidgetWeather: Codable, Equatable {
    let locationName: String
    let temperatureCelsius: Double
    let apparentTemperatureCelsius: Double?
    let humidityPercent: Int
    let windSpeedKmh: Double
    let windDirectionDegrees: Double?
    let precipitationMillimeters: Double?
    let cloudCoverPercent: Int?
    let weatherCode: Int
    let isDay: Bool
    let highCelsius: Double?
    let lowCelsius: Double?
    let hourlyForecast: [SharedWeatherHour]
    let lastUpdated: Date
    let sourceName: String?
    let sourceKind: String?
    let requestedCoordinates: String?
    let resolvedCoordinates: String?
    let modelValidAt: Date?
}

enum SharedWidgetWeatherStore {
    static let appGroupIdentifier = "group.com.waleedzaxoy.zakhoprayer"
    static let weatherKey = "widget.weather.snapshot.v2"
    private static let legacyWeatherKey = "widget.weather.snapshot.v1"

    static func load() -> SharedWidgetWeather? {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier) else { return nil }
        if let data = defaults.data(forKey: weatherKey), let weather = try? JSONDecoder().decode(SharedWidgetWeather.self, from: data) {
            return weather
        }
        if let data = defaults.data(forKey: legacyWeatherKey), let weather = try? JSONDecoder().decode(SharedWidgetWeather.self, from: data) {
            return weather
        }
        return nil
    }

    @discardableResult
    static func save(_ weather: SharedWidgetWeather) -> Bool {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier),
              let data = try? JSONEncoder().encode(weather) else { return false }
        defaults.set(data, forKey: weatherKey)
        return true
    }

    static func cachedWeather(maxAge: TimeInterval, now: Date = Date()) -> SharedWidgetWeather? {
        guard let weather = load() else { return nil }
        let age = now.timeIntervalSince(weather.lastUpdated)
        return age >= 0 && age <= maxAge ? weather : nil
    }
}

struct SharedWidgetPrayerSettings: Codable, Equatable {
    let calculationMethod: Int
    let asrSchool: Int
    let uses24HourClock: Bool
    let offsetMinutes: [String: Int]

    static let standard = SharedWidgetPrayerSettings(calculationMethod: 3, asrSchool: 0, uses24HourClock: true, offsetMinutes: [:])
}

struct SharedPrayerSnapshot: Codable, Equatable {
    let dayKey: String
    let calculationMethod: Int
    let asrSchool: Int
    let prayers: [SharedPrayer]

    struct SharedPrayer: Codable, Equatable {
        let name: String
        let rawTime: String
    }
}

enum SharedWidgetPrayerSettingsStore {
    private static let settingsKey = "widget.prayer.settings.v1"

    static func load() -> SharedWidgetPrayerSettings {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = defaults.data(forKey: settingsKey),
              let settings = try? JSONDecoder().decode(SharedWidgetPrayerSettings.self, from: data) else { return .standard }
        return settings
    }

    @discardableResult
    static func save(_ settings: SharedWidgetPrayerSettings) -> Bool {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = try? JSONEncoder().encode(settings) else { return false }
        defaults.set(data, forKey: settingsKey)
        return true
    }
}

enum SharedPrayerSnapshotStore {
    private static let keyPrefix = "widget.prayer.snapshot.v1."
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        return calendar
    }()

    static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func load(for date: Date, method: Int, school: Int) -> SharedPrayerSnapshot? {
        load(dayKey: dayKey(for: date), method: method, school: school)
    }

    static func load(dayKey: String, method: Int, school: Int) -> SharedPrayerSnapshot? {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = defaults.data(forKey: key(for: dayKey, method: method, school: school)) else { return nil }
        guard let snapshot = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: data),
              snapshot.dayKey == dayKey,
              snapshot.calculationMethod == method,
              snapshot.asrSchool == school else { return nil }
        return snapshot
    }

    @discardableResult
    static func save(_ prayers: [SharedPrayerSnapshot.SharedPrayer], for date: Date, method: Int, school: Int) -> Bool {
        let snapshot = SharedPrayerSnapshot(dayKey: dayKey(for: date), calculationMethod: method, asrSchool: school, prayers: prayers)
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: key(for: snapshot.dayKey, method: method, school: school))
        return true
    }

    static func prayers(from snapshot: SharedPrayerSnapshot, offsets: [String: Int]) -> [SharedPrayerSnapshot.SharedPrayer] {
        snapshot.prayers.compactMap { item in
            guard let adjusted = addingMinutes(offsets[item.name] ?? 0, to: item.rawTime) else { return nil }
            return .init(name: item.name, rawTime: adjusted)
        }
    }

    private static func key(for dayKey: String, method: Int, school: Int) -> String {
        "\(keyPrefix)\(dayKey).m\(method).s\(school)"
    }

    private static func addingMinutes(_ minutes: Int, to time: String) -> String? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        let total = (hour * 60 + minute + minutes + 1440) % 1440
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
