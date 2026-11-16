import Foundation

struct WeatherSnapshot: Equatable {
    let locationName: String
    let temperatureCelsius: Int
    let apparentTemperatureCelsius: Double
    let humidityPercent: Int
    let windSpeedKmh: Double
    let weatherCode: Int
    let condition: WeatherCondition
    let isDay: Bool
    let highCelsius: Double?
    let lowCelsius: Double?
    let hourlyForecast: [SharedWeatherHour]
    let lastUpdated: Date

    var sharedWidgetData: SharedWidgetWeather {
        SharedWidgetWeather(
            locationName: locationName,
            temperatureCelsius: Double(temperatureCelsius),
            apparentTemperatureCelsius: apparentTemperatureCelsius,
            weatherCode: weatherCode,
            isDay: isDay,
            humidityPercent: humidityPercent,
            windSpeedKmh: windSpeedKmh,
            highCelsius: highCelsius,
            lowCelsius: lowCelsius,
            hourlyForecast: hourlyForecast,
            lastUpdated: lastUpdated
        )
    }
}

enum WeatherCondition: Equatable {
    case clear
    case partlyCloudy
    case cloudy
    case fog
    case rain
    case snow
    case thunderstorm

    var title: String {
        switch self {
        case .clear: return "Clear skies"
        case .partlyCloudy: return "Partly cloudy"
        case .cloudy: return "Cloudy"
        case .fog: return "Foggy"
        case .rain: return "Rain"
        case .snow: return "Snow"
        case .thunderstorm: return "Thunderstorm"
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
        case 0:
            self = .clear
        case 1...2:
            self = .partlyCloudy
        case 3:
            self = .cloudy
        case 45, 48:
            self = .fog
        case 51...67, 80...82:
            self = .rain
        case 71...77, 85...86:
            self = .snow
        case 95...99:
            self = .thunderstorm
        default:
            self = .cloudy
        }
    }
}

struct WeatherService {
    private let latitude = 37.1445
    private let longitude = 42.6856
    private let baghdadTimeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current

    func fetchCurrentWeather() async throws -> WeatherSnapshot {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.open-meteo.com"
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code,precipitation_probability"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "2"),
            URLQueryItem(name: "timezone", value: "Asia/Baghdad")
        ]

        guard let url = components.url else {
            throw WeatherServiceError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw WeatherServiceError.invalidResponse
        }

        let payload = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
        let fetchedAt = Date()
        let hourlyForecast = makeHourlyForecast(from: payload.hourly, notBefore: fetchedAt)
        return WeatherSnapshot(
            locationName: "Zakho, Iraq",
            temperatureCelsius: Int(payload.current.temperature2m.rounded()),
            apparentTemperatureCelsius: payload.current.apparentTemperature2m,
            humidityPercent: payload.current.relativeHumidity2m,
            windSpeedKmh: payload.current.windSpeed10m,
            weatherCode: payload.current.weatherCode,
            condition: WeatherCondition(weatherCode: payload.current.weatherCode),
            isDay: payload.current.isDay == 1,
            highCelsius: payload.daily?.temperature2mMax.first,
            lowCelsius: payload.daily?.temperature2mMin.first,
            hourlyForecast: hourlyForecast,
            lastUpdated: fetchedAt
        )
    }

    private func makeHourlyForecast(from hourly: OpenMeteoResponse.HourlyWeather?, notBefore: Date) -> [SharedWeatherHour] {
        guard let hourly else { return [] }
        let count = min(hourly.time.count, min(hourly.temperature2m.count, min(hourly.weatherCode.count, hourly.precipitationProbability.count)))
        guard count > 0 else { return [] }

        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = baghdadTimeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"

        var result: [SharedWeatherHour] = []
        for index in 0..<count {
            guard let time = formatter.date(from: hourly.time[index]),
                  time >= notBefore.addingTimeInterval(-5 * 60) else {
                continue
            }
            result.append(SharedWeatherHour(
                time: time,
                temperatureCelsius: hourly.temperature2m[index],
                weatherCode: hourly.weatherCode[index],
                precipitationProbability: hourly.precipitationProbability[index] ?? 0
            ))
            if result.count == 8 { break }
        }
        return result
    }
}

private struct OpenMeteoResponse: Decodable {
    let current: CurrentWeather
    let hourly: HourlyWeather?
    let daily: DailyWeather?

    struct CurrentWeather: Decodable {
        let temperature2m: Double
        let apparentTemperature2m: Double
        let relativeHumidity2m: Int
        let weatherCode: Int
        let isDay: Int
        let windSpeed10m: Double

        enum CodingKeys: String, CodingKey {
            case temperature2m = "temperature_2m"
            case apparentTemperature2m = "apparent_temperature"
            case relativeHumidity2m = "relative_humidity_2m"
            case weatherCode = "weather_code"
            case isDay = "is_day"
            case windSpeed10m = "wind_speed_10m"
        }
    }

    struct HourlyWeather: Decodable {
        let time: [String]
        let temperature2m: [Double]
        let weatherCode: [Int]
        let precipitationProbability: [Int?]

        enum CodingKeys: String, CodingKey {
            case time
            case temperature2m = "temperature_2m"
            case weatherCode = "weather_code"
            case precipitationProbability = "precipitation_probability"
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
}
