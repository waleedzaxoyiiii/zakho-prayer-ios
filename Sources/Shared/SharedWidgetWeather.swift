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
    let apparentTemperatureCelsius: Double
    let weatherCode: Int
    let isDay: Bool
    let humidityPercent: Int
    let windSpeedKmh: Double
    let highCelsius: Double?
    let lowCelsius: Double?
    let hourlyForecast: [SharedWeatherHour]
    let lastUpdated: Date
}

enum SharedWidgetWeatherStore {
    static let appGroupIdentifier = "group.com.waleedzaxoy.zakhoprayer"
    static let weatherKey = "widget.weather.snapshot.v1"

    static func load() -> SharedWidgetWeather? {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier),
              let data = defaults.data(forKey: weatherKey) else {
            return nil
        }
        return try? JSONDecoder().decode(SharedWidgetWeather.self, from: data)
    }

    @discardableResult
    static func save(_ weather: SharedWidgetWeather) -> Bool {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier),
              let data = try? JSONEncoder().encode(weather) else {
            return false
        }
        defaults.set(data, forKey: weatherKey)
        return true
    }

    static func cachedWeather(maxAge: TimeInterval, now: Date = Date()) -> SharedWidgetWeather? {
        guard let weather = load(), now.timeIntervalSince(weather.lastUpdated) <= maxAge else {
            return nil
        }
        return weather
    }
}

struct SharedWidgetPrayerSettings: Codable, Equatable {
    let calculationMethod: Int
    let asrSchool: Int
    let uses24HourClock: Bool
    let offsetMinutes: [String: Int]

    static let standard = SharedWidgetPrayerSettings(
        calculationMethod: 3,
        asrSchool: 0,
        uses24HourClock: true,
        offsetMinutes: [:]
    )
}

enum SharedWidgetPrayerSettingsStore {
    private static let settingsKey = "widget.prayer.settings.v1"

    static func load() -> SharedWidgetPrayerSettings {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = defaults.data(forKey: settingsKey),
              let settings = try? JSONDecoder().decode(SharedWidgetPrayerSettings.self, from: data) else {
            return .standard
        }
        return settings
    }

    @discardableResult
    static func save(_ settings: SharedWidgetPrayerSettings) -> Bool {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = try? JSONEncoder().encode(settings) else {
            return false
        }
        defaults.set(data, forKey: settingsKey)
        return true
    }
}
