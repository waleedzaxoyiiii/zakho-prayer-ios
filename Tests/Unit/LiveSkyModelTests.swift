import XCTest
@testable import ZakhoPrayer

final class LiveSkyModelTests: XCTestCase {
    func testSolarPositionChangesWithLocalTimeAndSeason() throws {
        let summerMorning = SolarPositionCalculator.position(at: try isoDate("2026-06-21T08:00:00+03:00"))
        let summerNoon = SolarPositionCalculator.position(at: try isoDate("2026-06-21T12:00:00+03:00"))
        let summerAfternoon = SolarPositionCalculator.position(at: try isoDate("2026-06-21T16:00:00+03:00"))
        let winterNoon = SolarPositionCalculator.position(at: try isoDate("2026-12-21T12:00:00+03:00"))

        XCTAssertGreaterThan(summerNoon.elevationDegrees, summerMorning.elevationDegrees)
        XCTAssertGreaterThan(summerNoon.elevationDegrees, summerAfternoon.elevationDegrees)
        XCTAssertGreaterThan(summerNoon.elevationDegrees, winterNoon.elevationDegrees)
        for position in [summerMorning, summerNoon, summerAfternoon, winterNoon] {
            XCTAssertTrue((0..<360).contains(position.azimuthDegrees))
        }
    }

    func testOfflineMoonPhaseFallbackTracksTheLunarCycle() {
        let lunation = MoonPhase.synodicMonthDays * 86_400
        let newMoon = MoonPhase.estimated(at: MoonPhase.referenceNewMoon)
        let firstQuarter = MoonPhase.estimated(at: MoonPhase.referenceNewMoon.addingTimeInterval(lunation * 0.25))
        let fullMoon = MoonPhase.estimated(at: MoonPhase.referenceNewMoon.addingTimeInterval(lunation * 0.5))
        let lastQuarter = MoonPhase.estimated(at: MoonPhase.referenceNewMoon.addingTimeInterval(lunation * 0.75))
        let beforeFullMoon = MoonPhase.estimated(at: MoonPhase.referenceNewMoon.addingTimeInterval(lunation * 0.5 - 60))
        let afterFullMoon = MoonPhase.estimated(at: MoonPhase.referenceNewMoon.addingTimeInterval(lunation * 0.5 + 60))

        XCTAssertEqual(newMoon.illuminatedFraction, 0, accuracy: 0.001)
        XCTAssertTrue(newMoon.isWaxing)
        XCTAssertEqual(firstQuarter.illuminatedFraction, 0.5, accuracy: 0.01)
        XCTAssertTrue(beforeFullMoon.isWaxing)
        XCTAssertFalse(afterFullMoon.isWaxing)
        XCTAssertTrue(firstQuarter.isWaxing)
        XCTAssertEqual(fullMoon.illuminatedFraction, 1, accuracy: 0.001)
        XCTAssertFalse(fullMoon.isWaxing)
        XCTAssertEqual(lastQuarter.illuminatedFraction, 0.5, accuracy: 0.01)
        XCTAssertFalse(lastQuarter.isWaxing)
    }

    func testWeatherEffectsAreGatedByReportedConditions() {
        let clear = SkyWeatherEffects(condition: .clear, cloudCoverPercent: 4, precipitationMillimeters: 0, humidityPercent: 30)
        XCTAssertEqual(clear.rainIntensity, 0)
        XCTAssertEqual(clear.snowIntensity, 0)
        XCTAssertEqual(clear.fogOpacity, 0)
        XCTAssertFalse(clear.allowsLightning)

        let cloudy = SkyWeatherEffects(condition: .cloudy, cloudCoverPercent: 88, precipitationMillimeters: 0, humidityPercent: 55)
        XCTAssertGreaterThan(cloudy.cloudCover, 0.8)
        XCTAssertEqual(cloudy.rainIntensity, 0)

        let rain = SkyWeatherEffects(condition: .rain, cloudCoverPercent: 100, precipitationMillimeters: 5, humidityPercent: 85)
        XCTAssertGreaterThan(rain.rainIntensity, 0)
        XCTAssertEqual(rain.snowIntensity, 0)
        XCTAssertFalse(rain.allowsLightning)

        let storm = SkyWeatherEffects(condition: .thunderstorm, cloudCoverPercent: 100, precipitationMillimeters: 8, humidityPercent: 90)
        XCTAssertGreaterThan(storm.rainIntensity, 0)
        XCTAssertTrue(storm.allowsLightning)

        let snow = SkyWeatherEffects(condition: .snow, cloudCoverPercent: 95, precipitationMillimeters: 2, humidityPercent: 80)
        XCTAssertGreaterThan(snow.snowIntensity, 0)
        XCTAssertEqual(snow.rainIntensity, 0)
        XCTAssertFalse(snow.allowsLightning)

        let fog = SkyWeatherEffects(condition: .fog, cloudCoverPercent: 70, precipitationMillimeters: 0, humidityPercent: 95)
        XCTAssertGreaterThan(fog.fogOpacity, 0)
        XCTAssertEqual(fog.rainIntensity, 0)
        XCTAssertFalse(fog.allowsLightning)

        let unavailable = SkyWeatherEffects(condition: nil, cloudCoverPercent: nil, precipitationMillimeters: nil)
        XCTAssertEqual(unavailable.cloudCover, 0)
        XCTAssertEqual(unavailable.rainIntensity, 0)
        XCTAssertEqual(unavailable.snowIntensity, 0)
        XCTAssertEqual(unavailable.fogOpacity, 0)
        XCTAssertFalse(unavailable.allowsLightning)
    }

    func testWeatherCodesMapToTheirExpectedEffectCategories() {
        XCTAssertEqual(WeatherCondition(weatherCode: 0), .clear)
        XCTAssertEqual(WeatherCondition(weatherCode: 3), .cloudy)
        XCTAssertEqual(WeatherCondition(weatherCode: 45), .fog)
        XCTAssertEqual(WeatherCondition(weatherCode: 61), .rain)
        XCTAssertEqual(WeatherCondition(weatherCode: 71), .snow)
        XCTAssertEqual(WeatherCondition(weatherCode: 95), .thunderstorm)
    }

    private func isoDate(_ value: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return try XCTUnwrap(formatter.date(from: value), "Invalid fixed test date: \(value)")
    }
}
