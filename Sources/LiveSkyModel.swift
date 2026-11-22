import Foundation
import Combine

struct SolarPosition: Equatable {
    let elevationDegrees: Double
    let azimuthDegrees: Double

    var isAboveApparentHorizon: Bool { elevationDegrees > -0.833 }
    var daylightWeight: Double { SkyMath.smoothstep(-10, 8, elevationDegrees) }
    var twilightWeight: Double {
        let distance = abs(elevationDegrees - 1.0)
        return 1.0 - SkyMath.smoothstep(2, 18, distance)
    }
}

enum SolarPositionCalculator {
    static func position(
        at date: Date,
        latitude: Double = PrayerCity.defaultZakho.latitude,
        longitude: Double = PrayerCity.defaultZakho.longitude,
        timeZone: TimeZone = PrayerCity.defaultZakho.timeZone
    ) -> SolarPosition {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.hour, .minute, .second], from: date)
        let localHour = Double(components.hour ?? 12)
            + Double(components.minute ?? 0) / 60.0
            + Double(components.second ?? 0) / 3600.0
        let dayOfYear = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let gamma = 2.0 * Double.pi / 365.0 * (dayOfYear - 1.0 + (localHour - 12.0) / 24.0)

        let equationOfTime = 229.18 * (0.000075
            + 0.001868 * cos(gamma)
            - 0.032077 * sin(gamma)
            - 0.014615 * cos(2.0 * gamma)
            - 0.040849 * sin(2.0 * gamma))
        let declination = 0.006918
            - 0.399912 * cos(gamma)
            + 0.070257 * sin(gamma)
            - 0.006758 * cos(2.0 * gamma)
            + 0.000907 * sin(2.0 * gamma)
            - 0.002697 * cos(3.0 * gamma)
            + 0.001480 * sin(3.0 * gamma)

        let timeZoneHours = Double(timeZone.secondsFromGMT(for: date)) / 3600.0
        let timeOffset = equationOfTime + 4.0 * longitude - 60.0 * timeZoneHours
        var trueSolarMinutes = (localHour * 60.0 + timeOffset).truncatingRemainder(dividingBy: 1440.0)
        if trueSolarMinutes < 0 { trueSolarMinutes += 1440.0 }
        var hourAngle = trueSolarMinutes / 4.0 - 180.0
        if hourAngle < -180.0 { hourAngle += 360.0 }

        let latitudeRadians = latitude * Double.pi / 180.0
        let hourAngleRadians = hourAngle * Double.pi / 180.0
        let cosineZenith = sin(latitudeRadians) * sin(declination)
            + cos(latitudeRadians) * cos(declination) * cos(hourAngleRadians)
        let zenith = acos(SkyMath.clamp(cosineZenith, -1.0, 1.0))
        let elevation = 90.0 - zenith * 180.0 / Double.pi

        let azimuthRadians = atan2(
            sin(hourAngleRadians),
            cos(hourAngleRadians) * sin(latitudeRadians) - tan(declination) * cos(latitudeRadians)
        ) + Double.pi
        var azimuth = azimuthRadians * 180.0 / Double.pi
        azimuth = azimuth.truncatingRemainder(dividingBy: 360.0)
        if azimuth < 0 { azimuth += 360.0 }

        return SolarPosition(elevationDegrees: elevation, azimuthDegrees: azimuth)
    }
}

enum SkyBackgroundAsset: String, CaseIterable {
    case day = "BridgeDay"
    case dawn = "BridgeDawn"
    case night = "BridgeNight"
    case rain = "BridgeRain"

    static func name(condition: WeatherCondition?, solarElevationDegrees: Double, scene: BackgroundScene = .bridge) -> String {
        if let baseAsset = scene.assetName(solarElevationDegrees: solarElevationDegrees) {
            return baseAsset
        }
        if condition == .rain || condition == .thunderstorm {
            return Self.rain.rawValue
        }
        if solarElevationDegrees < -6 {
            return Self.night.rawValue
        }
        if solarElevationDegrees < 9 {
            return Self.dawn.rawValue
        }
        return Self.day.rawValue
    }
}

struct MoonPhase: Equatable {
    let cycleProgress: Double
    let illuminatedFraction: Double
    let isWaxing: Bool

    static let synodicMonthDays = 29.530588853
    // Known astronomical new moon: 2000-01-06 18:14 UTC. This is an offline mean-lunation fallback.
    static let referenceNewMoon = Date(timeIntervalSince1970: 947182440)

    static func estimated(at date: Date) -> MoonPhase {
        let days = date.timeIntervalSince(referenceNewMoon) / 86400.0
        return fromCycle(days / synodicMonthDays)
    }

    static func between(lastNewMoon: Date, nextNewMoon: Date, at date: Date) -> MoonPhase {
        let duration = nextNewMoon.timeIntervalSince(lastNewMoon)
        guard duration > 0 else { return estimated(at: date) }
        return fromCycle(date.timeIntervalSince(lastNewMoon) / duration)
    }

    private static func fromCycle(_ value: Double) -> MoonPhase {
        var cycle = value.truncatingRemainder(dividingBy: 1.0)
        if cycle < 0 { cycle += 1.0 }
        let illumination = (1.0 - cos(2.0 * Double.pi * cycle)) / 2.0
        // Treat floating-point noise at the full-moon turning point as the start of waning.
        let isWaxing = cycle < 0.5 - 1e-12
        return MoonPhase(cycleProgress: cycle, illuminatedFraction: SkyMath.clamp(illumination, 0, 1), isWaxing: isWaxing)
    }
}

struct MoonLunation: Codable, Equatable {
    let lastNewMoonUTC: Date
    let nextNewMoonUTC: Date
    let receivedAt: Date

    func phase(at date: Date) -> MoonPhase {
        MoonPhase.between(lastNewMoon: lastNewMoonUTC, nextNewMoon: nextNewMoonUTC, at: date)
    }
}

@MainActor
final class LiveMoonModel: ObservableObject {
    @Published private(set) var lunation: MoonLunation?

    private let defaults: UserDefaults
    private let cacheKey = "sky.ummah.moon.lunation.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode(MoonLunation.self, from: data) {
            lunation = cached
        }
    }

    func phase(at date: Date) -> MoonPhase {
        guard let lunation,
              date >= lunation.lastNewMoonUTC.addingTimeInterval(-86400),
              date <= lunation.nextNewMoonUTC.addingTimeInterval(86400) else {
            return MoonPhase.estimated(at: date)
        }
        return lunation.phase(at: date)
    }

    func refreshIfNeeded(at date: Date = Date(), timeZoneIdentifier: String = "UTC") async {
        if let lunation,
           date.timeIntervalSince(lunation.receivedAt) < 18 * 60 * 60,
           date < lunation.nextNewMoonUTC {
            return
        }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "ummahapi.com"
        components.path = "/api/moon"
        let instant = ISO8601DateFormatter().string(from: date)
        components.queryItems = [
            URLQueryItem(name: "date", value: instant),
            URLQueryItem(name: "timezone", value: TimeZone(identifier: timeZoneIdentifier) == nil ? "UTC" : timeZoneIdentifier)
        ]
        guard let url = components.url else { return }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            let decoded = try JSONDecoder().decode(UmmahMoonResponse.self, from: data)
            guard let last = parseUTC(decoded.data.moon.lastNewMoonUTC),
                  let next = parseUTC(decoded.data.moon.nextNewMoonUTC),
                  next > last,
                  date >= last.addingTimeInterval(-86400),
                  date <= next.addingTimeInterval(86400) else { return }
            let updated = MoonLunation(lastNewMoonUTC: last, nextNewMoonUTC: next, receivedAt: Date())
            lunation = updated
            if let encoded = try? JSONEncoder().encode(updated) {
                defaults.set(encoded, forKey: cacheKey)
            }
        } catch {
            // The offline astronomical mean-lunation estimate remains available.
        }
    }

    private func parseUTC(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: value)
    }
}

private struct UmmahMoonResponse: Decodable {
    let data: DataContainer

    struct DataContainer: Decodable {
        let moon: MoonDetails
    }

    struct MoonDetails: Decodable {
        let lastNewMoonUTC: String
        let nextNewMoonUTC: String

        enum CodingKeys: String, CodingKey {
            case lastNewMoonUTC = "last_new_moon_utc"
            case nextNewMoonUTC = "next_new_moon_utc"
        }
    }
}

struct SkyTrafficEvent: Equatable {
    let startSeconds: Double
    let duration: Double
    let direction: Int
    let pathOffset: Double
    let slot: UInt64
    let seed: UInt64
    let progress: Double

    init(startSeconds: Double, duration: Double, direction: Int, pathOffset: Double, slot: UInt64, seed: UInt64, progress: Double = 0) {
        self.startSeconds = startSeconds
        self.duration = duration
        self.direction = direction
        self.pathOffset = pathOffset
        self.slot = slot
        self.seed = seed
        self.progress = progress
    }

    func progress(at seconds: Double) -> Double? {
        guard seconds >= startSeconds, seconds < startSeconds + duration else { return nil }
        return SkyMath.clamp((seconds - startSeconds) / duration, 0, 1)
    }

    func random(_ salt: UInt64) -> Double {
        SkyMath.deterministicValue(seed, slot * 19 + salt)
    }
}

/// Short, deterministic intervals keep the sky alive without making traffic continuous.
/// These are intentionally measured in seconds (not hours) and are shared by the views/tests.
enum SkyTrafficCadence {
    static let birdsGap: ClosedRange<Double> = 30...90
    static let birdsLongQuiet: ClosedRange<Double> = 45...150
    static let aircraftGap: ClosedRange<Double> = 35...105
    static let aircraftLongQuiet: ClosedRange<Double> = 60...180
}

/// A deterministic schedule with fractional-second precision for smooth, testable sky traffic.
enum SkyTrafficModel {
    static func events(on date: Date, timeZone: TimeZone, channel: UInt64,
                      gapRange: ClosedRange<Double>, durationRange: ClosedRange<Double>,
                      longQuietProbability: Double, longQuietRange: ClosedRange<Double>,
                      through seconds: Double = 86_400) -> [SkyTrafficEvent] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let dayNumber = UInt64((parts.year ?? 2026) * 10_000 + (parts.month ?? 1) * 100 + (parts.day ?? 1))
        let seed = dayNumber &+ channel &* 0x9E37_79B9_7F4A_7C15
        var cursor = 0.0
        var result: [SkyTrafficEvent] = []
        for index in 0..<4_000 {
            let slot = UInt64(index)
            let gapRoll = SkyMath.deterministicValue(seed, slot * 7 + 1)
            let quietRoll = SkyMath.deterministicValue(seed, slot * 7 + 2)
            let quietLengthRoll = SkyMath.deterministicValue(seed, slot * 7 + 3)
            let durationRoll = SkyMath.deterministicValue(seed, slot * 7 + 4)
            let gap = gapRange.lowerBound + gapRoll * (gapRange.upperBound - gapRange.lowerBound)
            let extraQuiet = quietRoll < longQuietProbability
                ? longQuietRange.lowerBound + quietLengthRoll * (longQuietRange.upperBound - longQuietRange.lowerBound)
                : 0
            let start = cursor + gap + extraQuiet
            guard start <= seconds else { break }
            let duration = durationRange.lowerBound + durationRoll * (durationRange.upperBound - durationRange.lowerBound)
            let direction = SkyMath.deterministicValue(seed, slot * 7 + 5) < 0.34 ? -1 : 1
            let pathOffset = SkyMath.deterministicValue(seed, slot * 7 + 6) * 2 - 1
            result.append(SkyTrafficEvent(startSeconds: start, duration: duration, direction: direction,
                                          pathOffset: pathOffset, slot: slot, seed: seed))
            cursor = start + duration
            if cursor > seconds + gapRange.upperBound { break }
        }
        return result
    }

    static func activeEvent(at date: Date, timeZone: TimeZone, channel: UInt64,
                            gapRange: ClosedRange<Double>, durationRange: ClosedRange<Double>,
                            longQuietProbability: Double, longQuietRange: ClosedRange<Double>) -> SkyTrafficEvent? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        let seconds = Double((parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0))
            + Double(parts.nanosecond ?? 0) / 1_000_000_000
        guard let event = events(on: date, timeZone: timeZone, channel: channel, gapRange: gapRange,
                                 durationRange: durationRange, longQuietProbability: longQuietProbability,
                                 longQuietRange: longQuietRange).first(where: { $0.progress(at: seconds) != nil }),
              let progress = event.progress(at: seconds) else { return nil }
        return SkyTrafficEvent(startSeconds: event.startSeconds, duration: event.duration,
                               direction: event.direction, pathOffset: event.pathOffset,
                               slot: event.slot, seed: event.seed, progress: progress)
    }
}

struct SkyWeatherEffects: Equatable {
    let cloudCover: Double
    let rainIntensity: Double
    let snowIntensity: Double
    let fogOpacity: Double
    let stormIntensity: Double

    init(condition: WeatherCondition?, cloudCoverPercent: Int?, precipitationMillimeters: Double?, humidityPercent: Int? = nil) {
        let reportedCloud = cloudCoverPercent.map { SkyMath.clamp(Double($0) / 100.0, 0, 1) }
        let fallbackCloud: Double
        switch condition {
        case .some(.clear): fallbackCloud = 0.04
        case .some(.partlyCloudy): fallbackCloud = 0.42
        case .some(.cloudy): fallbackCloud = 0.86
        case .some(.fog): fallbackCloud = 0.76
        case .some(.rain), .some(.snow): fallbackCloud = 0.82
        case .some(.thunderstorm): fallbackCloud = 0.96
        case .none: fallbackCloud = 0.0
        }
        cloudCover = reportedCloud ?? fallbackCloud

        let precipitation = max(0, precipitationMillimeters ?? 0)
        switch condition {
        case .some(.rain):
            rainIntensity = SkyMath.clamp(0.18 + precipitation * 0.28, 0.18, 1)
        case .some(.thunderstorm):
            rainIntensity = SkyMath.clamp(0.32 + precipitation * 0.30, 0.32, 1)
        default:
            rainIntensity = 0
        }
        snowIntensity = condition == .some(.snow) ? SkyMath.clamp(0.28 + precipitation * 0.16, 0.28, 0.9) : 0
        if condition == .some(.fog) {
            let humidity = Double(humidityPercent ?? 85) / 100.0
            fogOpacity = SkyMath.clamp(0.10 + humidity * 0.34, 0.14, 0.46)
        } else {
            fogOpacity = 0
        }
        stormIntensity = condition == .some(.thunderstorm) ? max(0.45, cloudCover) : 0
    }

    var allowsLightning: Bool { stormIntensity > 0 }
    var starsVisibility: Double { SkyMath.clamp((1.0 - cloudCover) * 1.1, 0, 1) }
}

enum SkyMath {
    static func clamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(max(value, lower), upper)
    }

    static func smoothstep(_ edge0: Double, _ edge1: Double, _ value: Double) -> Double {
        let t = clamp((value - edge0) / (edge1 - edge0), 0, 1)
        return t * t * (3.0 - 2.0 * t)
    }

    static func deterministicValue(_ seed: UInt64, _ slot: UInt64) -> Double {
        var value = seed &+ slot &* 0x9E37_79B9_7F4A_7C15
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        value ^= value >> 31
        return Double(value >> 11) / Double(1 << 53)
    }
}
