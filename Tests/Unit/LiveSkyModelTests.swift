import XCTest
import UIKit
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

    func testOriginalBridgeAssetsFollowTimeAndActualWeather() {
        XCTAssertEqual(SkyBackgroundAsset.name(condition: .clear, solarElevationDegrees: 32), "BridgeDay")
        XCTAssertEqual(SkyBackgroundAsset.name(condition: .clear, solarElevationDegrees: 3), "BridgeDawn")
        XCTAssertEqual(SkyBackgroundAsset.name(condition: .clear, solarElevationDegrees: -12), "BridgeNight")
        XCTAssertEqual(SkyBackgroundAsset.name(condition: .cloudy, solarElevationDegrees: 32), "BridgeDay")
        XCTAssertEqual(SkyBackgroundAsset.name(condition: .rain, solarElevationDegrees: 32), "BridgeRain")
        XCTAssertEqual(SkyBackgroundAsset.name(condition: .thunderstorm, solarElevationDegrees: -12), "BridgeRain")
        XCTAssertEqual(SkyBackgroundAsset.name(condition: .snow, solarElevationDegrees: -12), "BridgeNight")
        XCTAssertEqual(Set(SkyBackgroundAsset.allCases.map(\.rawValue)), Set(["BridgeDay", "BridgeDawn", "BridgeNight", "BridgeRain"]))
    }

    func testNaturalSceneAssetsFollowDayAndNight() {
        XCTAssertEqual(BackgroundScene.mountainLake.assetName(solarElevationDegrees: 20), "SceneMountain")
        XCTAssertEqual(BackgroundScene.mountainLake.assetName(solarElevationDegrees: -7), "SceneMountainNight")
        XCTAssertEqual(BackgroundScene.forest.assetName(solarElevationDegrees: 0), "SceneForest")
        XCTAssertEqual(BackgroundScene.coast.assetName(solarElevationDegrees: -6), "SceneCoast")
        XCTAssertNil(BackgroundScene.bridge.assetName(solarElevationDegrees: 20))
    }

    func testScenicDayAndNightImagesAreIncludedInTheAppBundle() {
        for scene in [BackgroundScene.mountainLake, .forest, .coast] {
            for elevation in [20.0, -12.0] {
                guard let name = scene.assetName(solarElevationDegrees: elevation) else {
                    XCTFail("Missing asset name for \(scene), elevation \(elevation)")
                    continue
                }
                let jpeg = Bundle.main.path(forResource: name, ofType: "jpg").flatMap { UIImage(contentsOfFile: $0) }
                XCTAssertNotNil(jpeg ?? UIImage(named: name), "Missing scenic image \(name)")
            }
        }
    }

    func testTrafficCadenceUsesShortGaps() {
        XCTAssertLessThanOrEqual(SkyTrafficCadence.birdsGap.upperBound, 90)
        XCTAssertLessThanOrEqual(SkyTrafficCadence.birdsLongQuiet.upperBound, 150)
        XCTAssertLessThanOrEqual(SkyTrafficCadence.aircraftGap.upperBound, 105)
        XCTAssertLessThanOrEqual(SkyTrafficCadence.aircraftLongQuiet.upperBound, 180)
        XCTAssertGreaterThanOrEqual(SkyTrafficCadence.birdsGap.lowerBound, 20)
        XCTAssertGreaterThanOrEqual(SkyTrafficCadence.aircraftGap.lowerBound, 20)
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

    func testTrafficHasQuietGapsFractionalProgressAndOppositePaths() throws {
        let date = try isoDate("2026-06-21T00:00:00+03:00")
        let zone = TimeZone(identifier: "Asia/Baghdad")!
        let events = SkyTrafficModel.events(on: date, timeZone: zone, channel: 0xA1F7,
                                            gapRange: 75...390, durationRange: 30...58,
                                            longQuietProbability: 0.20, longQuietRange: 150...660)
        XCTAssertGreaterThan(events.count, 4)
        XCTAssertTrue(events.dropFirst().enumerated().allSatisfy { offset, event in
            event.startSeconds - events[offset].startSeconds >= events[offset].duration
        })
        XCTAssertTrue(events.contains { $0.direction == -1 })
        XCTAssertTrue(events.contains { $0.direction == 1 })
        let fractionalDate = date.addingTimeInterval(events[0].startSeconds + 0.375)
        let active = SkyTrafficModel.activeEvent(at: fractionalDate, timeZone: zone, channel: 0xA1F7,
                                                  gapRange: 75...390, durationRange: 30...58,
                                                  longQuietProbability: 0.20, longQuietRange: 150...660)
        XCTAssertNotNil(active)
        XCTAssertEqual(active?.progress ?? -1, 0.375 / events[0].duration, accuracy: 0.000001)
    }

    func testCloudDensityFollowsReportedCloudCover() {
        let clear = SkyWeatherEffects(condition: .clear, cloudCoverPercent: 5, precipitationMillimeters: 0)
        let cloudy = SkyWeatherEffects(condition: .cloudy, cloudCoverPercent: 92, precipitationMillimeters: 0)
        XCTAssertLessThan(clear.cloudCover, cloudy.cloudCover)
        XCTAssertEqual(cloudy.cloudCover, 0.92, accuracy: 0.0001)
    }

    func testWeatherCodesMapToTheirExpectedEffectCategories() {
        XCTAssertEqual(WeatherCondition(weatherCode: 0), .clear)
        XCTAssertEqual(WeatherCondition(weatherCode: 3), .cloudy)
        XCTAssertEqual(WeatherCondition(weatherCode: 3).title, AppLanguage.text(english: "Overcast", arabic: "غائم كليًا"))
        XCTAssertEqual(WeatherCondition(weatherCode: 45), .fog)
        XCTAssertEqual(WeatherCondition(weatherCode: 61), .rain)
        XCTAssertEqual(WeatherCondition(weatherCode: 71), .snow)
        XCTAssertEqual(WeatherCondition(weatherCode: 95), .thunderstorm)
    }

    func testWeatherParticlesAndLightningAreExclusiveAcrossAllSevenConditions() {
        let cases: [(WeatherCondition, Int, Double, Int)] = [
            (.clear, 4, 0, 30), (.partlyCloudy, 42, 0, 45), (.cloudy, 86, 0, 60),
            (.fog, 76, 0, 90), (.rain, 88, 5, 85), (.snow, 92, 2, 80),
            (.thunderstorm, 100, 8, 90)
        ]

        for (condition, cloud, precipitation, humidity) in cases {
            let effects = SkyWeatherEffects(condition: condition, cloudCoverPercent: cloud,
                                             precipitationMillimeters: precipitation,
                                             humidityPercent: humidity)
            XCTAssertFalse(effects.rainIntensity > 0 && effects.snowIntensity > 0,
                           "Rain and snow particles must never overlap for \(condition)")
            XCTAssertEqual(effects.allowsLightning, condition == .thunderstorm)
            if condition != .rain && condition != .thunderstorm {
                XCTAssertEqual(effects.rainIntensity, 0)
            }
            if condition != .snow {
                XCTAssertEqual(effects.snowIntensity, 0)
            }
            if condition != .fog {
                XCTAssertEqual(effects.fogOpacity, 0)
            }
        }
    }

    private func isoDate(_ value: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return try XCTUnwrap(formatter.date(from: value), "Invalid fixed test date: \(value)")
    }
}
