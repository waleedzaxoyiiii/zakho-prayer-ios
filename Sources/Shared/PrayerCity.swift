import Foundation

struct PrayerCity: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let country: String
    let countryCode: String
    let admin1: String?
    let latitude: Double
    let longitude: Double
    let timeZoneIdentifier: String

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? TimeZone(secondsFromGMT: 0)!
    }

    var displayName: String {
        let trimmedCountry = country.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedCountry.isEmpty ? name : "\(name), \(trimmedCountry)"
    }

    func localizedDisplayName(for language: String) -> String {
        guard isZakho else { return displayName }
        return language == "ar" ? "زاخو كردستان" : "Zakho Kurdistan"
    }

    var subtitle: String {
        [admin1, country].compactMap { value in
            guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return value
        }
        .joined(separator: " · ")
    }

    var coordinatesText: String {
        String(format: "%.5f, %.5f", latitude, longitude)
    }

    var cacheKey: String {
        let safeID = id.replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "-")
        return "\(safeID)-\(Int((latitude * 10_000).rounded()))-\(Int((longitude * 10_000).rounded()))"
    }

    var isZakho: Bool {
        countryCode.caseInsensitiveCompare("IQ") == .orderedSame
            && (id.localizedCaseInsensitiveContains("zakho")
                || name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).contains("zakho")
                || name.contains("زاخو"))
    }

    var hasValidCoordinates: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    static let defaultZakho = PrayerCity(
        id: "default-zakho",
        name: "Zakho",
        country: "Iraq",
        countryCode: "IQ",
        admin1: "Duhok Governorate",
        latitude: 37.14871,
        longitude: 42.68591,
        timeZoneIdentifier: "Asia/Baghdad"
    )

    init(id: String, name: String, country: String, countryCode: String, admin1: String?, latitude: Double, longitude: Double, timeZoneIdentifier: String) {
        self.id = id
        self.name = name
        self.country = country
        self.countryCode = countryCode
        self.admin1 = admin1
        self.latitude = latitude
        self.longitude = longitude
        self.timeZoneIdentifier = timeZoneIdentifier
    }
}

enum PrayerCityStore {
    static let key = "prayer.selected-city.v1"

    static var hasSavedCity: Bool {
        let sharedDefaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)
        let candidates = [sharedDefaults?.data(forKey: key), UserDefaults.standard.data(forKey: key)]
        return candidates.compactMap({ $0 }).contains { data in
            guard let city = try? JSONDecoder().decode(PrayerCity.self, from: data) else { return false }
            return city.hasValidCoordinates && TimeZone(identifier: city.timeZoneIdentifier) != nil
        }
    }

    static func load() -> PrayerCity {
        let sharedDefaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)
        let candidates = [sharedDefaults?.data(forKey: key), UserDefaults.standard.data(forKey: key)]
        for data in candidates.compactMap({ $0 }) {
            guard let city = try? JSONDecoder().decode(PrayerCity.self, from: data),
                  city.hasValidCoordinates,
                  TimeZone(identifier: city.timeZoneIdentifier) != nil else { continue }
            return city
        }
        return .defaultZakho
    }

    @discardableResult
    static func save(_ city: PrayerCity) -> Bool {
        guard city.hasValidCoordinates,
              TimeZone(identifier: city.timeZoneIdentifier) != nil,
              let data = try? JSONEncoder().encode(city),
              let sharedDefaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier) else { return false }
        sharedDefaults.set(data, forKey: key)
        UserDefaults.standard.set(data, forKey: key)
        return true
    }
}
