import XCTest
@testable import ZakhoPrayer

final class PrayerCityTests: XCTestCase {
    func testCityIdentityAndCacheKeysAreCitySpecific() {
        let first = city(id: "berlin-1", name: "Berlin", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin")
        let second = city(id: "berlin-2", name: "Berlin", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin")

        XCTAssertNotEqual(first.id, second.id)
        XCTAssertNotEqual(first.cacheKey, second.cacheKey)
        XCTAssertEqual(first.timeZone.identifier, "Europe/Berlin")
        XCTAssertTrue(first.hasValidCoordinates)
    }

    func testZakhoIsRecognizedWhenItsArabicNameComesFromGeocoding() {
        let arabicZakho = PrayerCity(id: "geonames-123", name: "زاخو", country: "العراق", countryCode: "IQ",
                                     admin1: nil, latitude: 37.14871, longitude: 42.68591,
                                     timeZoneIdentifier: "Asia/Baghdad")

        XCTAssertTrue(arabicZakho.isZakho)
    }

    func testLocalizedDisplayNamePreservesZakhoBrandingAndOtherCityNames() {
        let zakho = PrayerCity.defaultZakho
        let berlin = city(id: "berlin-display", name: "Berlin", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin")

        XCTAssertEqual(zakho.localizedDisplayName(for: "en"), "Zakho Kurdistan")
        XCTAssertEqual(zakho.localizedDisplayName(for: "ar"), "زاخو كردستان")
        XCTAssertEqual(berlin.localizedDisplayName(for: "ar"), "Berlin")
    }

    func testCityTimeZonesRespectDaylightSavingTime() throws {
        let winter = try isoDate("2026-01-15T12:00:00Z")
        let summer = try isoDate("2026-07-15T12:00:00Z")
        let berlin = city(id: "berlin-dst", name: "Berlin", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin")
        let zakho = PrayerCity.defaultZakho

        XCTAssertEqual(berlin.timeZone.secondsFromGMT(for: winter), 3_600)
        XCTAssertEqual(berlin.timeZone.secondsFromGMT(for: summer), 7_200)
        XCTAssertEqual(zakho.timeZone.secondsFromGMT(for: winter), 10_800)
        XCTAssertEqual(zakho.timeZone.secondsFromGMT(for: summer), 10_800)
    }

    func testLocalPrayerDayKeysFollowSelectedCityTimeZone() throws {
        let instant = try isoDate("2026-01-01T00:30:00Z")
        let losAngeles = city(id: "la-day-boundary", name: "Los Angeles", latitude: 34.05, longitude: -118.24, zone: "America/Los_Angeles")
        let tokyo = city(id: "tokyo-day-boundary", name: "Tokyo", latitude: 35.68, longitude: 139.69, zone: "Asia/Tokyo")

        XCTAssertEqual(SharedPrayerSnapshotStore.dayKey(for: instant, timeZone: losAngeles.timeZone), "2025-12-31")
        XCTAssertEqual(SharedPrayerSnapshotStore.dayKey(for: instant, timeZone: tokyo.timeZone), "2026-01-01")
    }

    func testPrayerSnapshotsAreIsolatedBetweenCities() throws {
        let berlin = city(id: "snapshot-berlin-\(UUID().uuidString)", name: "Berlin", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin")
        let tokyo = city(id: "snapshot-tokyo-\(UUID().uuidString)", name: "Tokyo", latitude: 35.68, longitude: 139.69, zone: "Asia/Tokyo")
        let date = try isoDate("2026-08-13T12:00:00Z")
        let berlinPrayer = [SharedPrayerSnapshot.SharedPrayer(name: "Fajr", rawTime: "04:12")]

        XCTAssertTrue(SharedPrayerSnapshotStore.save(berlinPrayer, for: date, method: 3, school: 0, city: berlin))
        XCTAssertEqual(SharedPrayerSnapshotStore.load(for: date, method: 3, school: 0, city: berlin)?.prayers, berlinPrayer)
        XCTAssertNil(SharedPrayerSnapshotStore.load(for: date, method: 3, school: 0, city: tokyo))
    }

    func testPrayerCityStoreRoundTripsValidCity() {
        let shared = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)
        let defaults = UserDefaults.standard
        let previousSharedData = shared?.data(forKey: PrayerCityStore.key)
        let previousStandardData = defaults.data(forKey: PrayerCityStore.key)
        defer {
            if let previousSharedData { shared?.set(previousSharedData, forKey: PrayerCityStore.key) }
            else { shared?.removeObject(forKey: PrayerCityStore.key) }
            if let previousStandardData { defaults.set(previousStandardData, forKey: PrayerCityStore.key) }
            else { defaults.removeObject(forKey: PrayerCityStore.key) }
        }

        let berlin = city(id: "store-berlin-\(UUID().uuidString)", name: "Berlin", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin")
        XCTAssertTrue(PrayerCityStore.save(berlin))
        XCTAssertTrue(PrayerCityStore.hasSavedCity)
        XCTAssertEqual(PrayerCityStore.load(), berlin)
    }

    func testInvalidCoordinatesAreRejected() {
        let invalid = city(id: "invalid", name: "Invalid", latitude: 95, longitude: 0, zone: "UTC")
        XCTAssertFalse(invalid.hasValidCoordinates)
        XCTAssertFalse(PrayerCityStore.save(invalid))
    }

    private func city(id: String, name: String, latitude: Double, longitude: Double, zone: String) -> PrayerCity {
        PrayerCity(id: id, name: name, country: "", countryCode: "", admin1: nil,
                   latitude: latitude, longitude: longitude, timeZoneIdentifier: zone)
    }

    private func isoDate(_ value: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return try XCTUnwrap(formatter.date(from: value), "Invalid fixed test date: \(value)")
    }
}
