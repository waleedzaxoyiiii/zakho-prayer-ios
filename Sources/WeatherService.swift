import Foundation

struct WeatherSnapshot: Equatable {
    let cityID: String
    let timeZoneIdentifier: String
    let locationName: String
    let temperatureCelsius: Double
    let apparentTemperatureCelsius: Double?
    let humidityPercent: Int
    let windSpeedKmh: Double
    let windDirectionDegrees: Double?
    let precipitationMillimeters: Double?
    let cloudCoverPercent: Int?
    let weatherCode: Int
    let condition: WeatherCondition
    let isDay: Bool
    let highCelsius: Double?
    let lowCelsius: Double?
    let hourlyForecast: [SharedWeatherHour]
    let sourceName: String
    let sourceKind: String
    let requestedCoordinates: String
    let resolvedCoordinates: String?
    let modelValidAt: Date?
    let lastUpdated: Date

    var isMeasuredObservation: Bool { sourceKind == "stationObservation" }

    var sharedWidgetData: SharedWidgetWeather {
        SharedWidgetWeather(
            locationName: locationName,
            temperatureCelsius: temperatureCelsius,
            apparentTemperatureCelsius: apparentTemperatureCelsius,
            humidityPercent: humidityPercent,
            windSpeedKmh: windSpeedKmh,
            windDirectionDegrees: windDirectionDegrees,
            precipitationMillimeters: precipitationMillimeters,
            cloudCoverPercent: cloudCoverPercent,
            weatherCode: weatherCode,
            isDay: isDay,
            highCelsius: highCelsius,
            lowCelsius: lowCelsius,
            hourlyForecast: hourlyForecast,
            lastUpdated: lastUpdated,
            sourceName: sourceName,
            sourceKind: sourceKind,
            requestedCoordinates: requestedCoordinates,
            resolvedCoordinates: resolvedCoordinates,
            modelValidAt: modelValidAt,
            cityID: cityID,
            timeZoneIdentifier: timeZoneIdentifier
        )
    }
}

enum WeatherCondition: Equatable {
    case clear, partlyCloudy, cloudy, fog, rain, snow, thunderstorm

    var title: String {
        switch self {
        case .clear: return AppLanguage.text(english: "Clear skies", arabic: "سماء صافية")
        case .partlyCloudy: return AppLanguage.text(english: "Partly cloudy", arabic: "غائم جزئياً")
        case .cloudy: return AppLanguage.text(english: "Overcast", arabic: "غائم كليًا")
        case .fog: return AppLanguage.text(english: "Foggy", arabic: "ضباب")
        case .rain: return AppLanguage.text(english: "Rain", arabic: "مطر")
        case .snow: return AppLanguage.text(english: "Snow", arabic: "ثلج")
        case .thunderstorm: return AppLanguage.text(english: "Thunderstorm", arabic: "عاصفة رعدية")
        }
    }

    var symbol: String {
        switch self {
        case .clear: return "sun.max.fill"
        case .partlyCloudy: return "cloud.sun.fill"
        case .cloudy: return "cloud.fill"
        case .fog: return "cloud.fog.fill"
        case .rain: return "cloud.rain.fill"
        case .snow: return "cloud.snow.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        }
    }

    init(weatherCode: Int) {
        switch weatherCode {
        case 0: self = .clear
        case 1...2: self = .partlyCloudy
        case 3: self = .cloudy
        case 45, 48: self = .fog
        case 51...67, 80...82: self = .rain
        case 71...77, 85...86: self = .snow
        case 95...99: self = .thunderstorm
        default: self = .cloudy
        }
    }
}

struct WeatherService {
    func fetchCurrentWeather(for city: PrayerCity = .defaultZakho) async throws -> WeatherSnapshot {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.open-meteo.com"
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(city.latitude)),
            URLQueryItem(name: "longitude", value: String(city.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m,wind_direction_10m,precipitation,cloud_cover"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability,precipitation,cloud_cover,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "2"),
            URLQueryItem(name: "temperature_unit", value: "celsius"),
            URLQueryItem(name: "wind_speed_unit", value: "kmh"),
            URLQueryItem(name: "precipitation_unit", value: "mm"),
            URLQueryItem(name: "timezone", value: city.timeZoneIdentifier)
        ]
        guard let url = components.url else { throw WeatherServiceError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw WeatherServiceError.invalidResponse
        }

        let payload = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
        guard payload.timezone == city.timeZoneIdentifier,
              abs(payload.latitude - city.latitude) < 0.1,
              abs(payload.longitude - city.longitude) < 0.1,
              payload.currentUnits.temperature2m == "°C",
              payload.currentUnits.apparentTemperature == "°C",
              payload.currentUnits.relativeHumidity2m == "%",
              payload.currentUnits.windSpeed10m == "km/h",
              payload.currentUnits.windDirection10m == "°",
              payload.currentUnits.precipitation == "mm",
              payload.currentUnits.cloudCover == "%" else {
            throw WeatherServiceError.locationOrUnitsMismatch
        }

        let fetchedAt = Date()
        let hourlyForecast = makeHourlyForecast(from: payload.hourly, city: city, notBefore: fetchedAt)
        return WeatherSnapshot(
            cityID: city.id,
            timeZoneIdentifier: city.timeZoneIdentifier,
            locationName: city.displayName,
            temperatureCelsius: payload.current.temperature2m,
            apparentTemperatureCelsius: payload.current.apparentTemperature,
            humidityPercent: payload.current.relativeHumidity2m,
            windSpeedKmh: payload.current.windSpeed10m,
            windDirectionDegrees: payload.current.windDirection10m,
            precipitationMillimeters: payload.current.precipitation,
            cloudCoverPercent: payload.current.cloudCover,
            weatherCode: payload.current.weatherCode,
            condition: WeatherCondition(weatherCode: payload.current.weatherCode),
            isDay: payload.current.isDay == 1,
            highCelsius: payload.daily?.temperature2mMax.first,
            lowCelsius: payload.daily?.temperature2mMin.first,
            hourlyForecast: hourlyForecast,
            sourceName: "Open-Meteo",
            sourceKind: "modelEstimate",
            requestedCoordinates: city.coordinatesText,
            resolvedCoordinates: String(format: "%.5f, %.5f", payload.latitude, payload.longitude),
            modelValidAt: parseDataTime(payload.current.time, city: city),
            lastUpdated: fetchedAt
        )
    }

    private func parseDataTime(_ value: String, city: PrayerCity) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = city.timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return formatter.date(from: value)
    }

    private func makeHourlyForecast(from hourly: OpenMeteoResponse.HourlyWeather?, city: PrayerCity, notBefore: Date) -> [SharedWeatherHour] {
        guard let hourly else { return [] }
        let count = min(hourly.time.count, min(hourly.temperature2m.count, min(hourly.weatherCode.count, hourly.precipitationProbability.count)))
        guard count > 0 else { return [] }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = city.timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"

        var result: [SharedWeatherHour] = []
        for index in 0..<count {
            guard let time = formatter.date(from: hourly.time[index]),
                  time >= notBefore.addingTimeInterval(-5 * 60) else { continue }
            result.append(SharedWeatherHour(
                time: time,
                temperatureCelsius: hourly.temperature2m[index],
                weatherCode: hourly.weatherCode[index],
                precipitationProbability: hourly.precipitationProbability[index],
                precipitationMillimeters: hourly.precipitation.flatMap { $0.indices.contains(index) ? $0[index] : nil },
                cloudCoverPercent: hourly.cloudCover.flatMap { $0.indices.contains(index) ? $0[index] : nil },
                windSpeedKmh: hourly.windSpeed10m.flatMap { $0.indices.contains(index) ? $0[index] : nil }
            ))
            if result.count == 8 { break }
        }
        return result
    }
}

private struct OpenMeteoResponse: Decodable {
    let latitude: Double
    let longitude: Double
    let timezone: String
    let current: CurrentWeather
    let currentUnits: CurrentUnits
    let hourly: HourlyWeather?
    let daily: DailyWeather?

    enum CodingKeys: String, CodingKey {
        case latitude, longitude, timezone, current, hourly, daily
        case currentUnits = "current_units"
    }

    struct CurrentWeather: Decodable {
        let time: String
        let temperature2m: Double
        let apparentTemperature: Double
        let relativeHumidity2m: Int
        let weatherCode: Int
        let isDay: Int
        let windSpeed10m: Double
        let windDirection10m: Double
        let precipitation: Double
        let cloudCover: Int
        enum CodingKeys: String, CodingKey {
            case time, precipitation
            case temperature2m = "temperature_2m"
            case apparentTemperature = "apparent_temperature"
            case relativeHumidity2m = "relative_humidity_2m"
            case weatherCode = "weather_code"
            case isDay = "is_day"
            case windSpeed10m = "wind_speed_10m"
            case windDirection10m = "wind_direction_10m"
            case cloudCover = "cloud_cover"
        }
    }

    struct CurrentUnits: Decodable {
        let temperature2m: String
        let apparentTemperature: String
        let relativeHumidity2m: String
        let windSpeed10m: String
        let windDirection10m: String
        let precipitation: String
        let cloudCover: String
        enum CodingKeys: String, CodingKey {
            case precipitation
            case temperature2m = "temperature_2m"
            case apparentTemperature = "apparent_temperature"
            case relativeHumidity2m = "relative_humidity_2m"
            case windSpeed10m = "wind_speed_10m"
            case windDirection10m = "wind_direction_10m"
            case cloudCover = "cloud_cover"
        }
    }

    struct HourlyWeather: Decodable {
        let time: [String]
        let temperature2m: [Double]
        let weatherCode: [Int]
        let precipitationProbability: [Int?]
        let precipitation: [Double?]?
        let cloudCover: [Int?]?
        let windSpeed10m: [Double?]?
        enum CodingKeys: String, CodingKey {
            case time
            case temperature2m = "temperature_2m"
            case weatherCode = "weather_code"
            case precipitationProbability = "precipitation_probability"
            case precipitation
            case cloudCover = "cloud_cover"
            case windSpeed10m = "wind_speed_10m"
        }
    }

    struct DailyWeather: Decodable {
        let temperature2mMax: [Double]
        let temperature2mMin: [Double]
        enum CodingKeys: String, CodingKey {
            case temperature2mMax = "temperature_2m_max"
            case temperature2mMin = "temperature_2m_min"
        }
    }
}

private enum WeatherServiceError: Error {
    case invalidURL
    case invalidResponse
    case locationOrUnitsMismatch
}
