import Foundation

struct WeatherSnapshot: Equatable {
    let temperatureCelsius: Int
    let condition: WeatherCondition
    let isDay: Bool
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
        case 1:
            self = .partlyCloudy
        case 2...3:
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

    func fetchCurrentWeather() async throws -> WeatherSnapshot {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.open-meteo.com"
        components.path = "/v1/forecast"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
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
        return WeatherSnapshot(
            temperatureCelsius: Int(payload.current.temperature2m.rounded()),
            condition: WeatherCondition(weatherCode: payload.current.weatherCode),
            isDay: payload.current.isDay == 1
        )
    }
}

private struct OpenMeteoResponse: Decodable {
    let current: CurrentWeather

    struct CurrentWeather: Decodable {
        let temperature2m: Double
        let weatherCode: Int
        let isDay: Int

        enum CodingKeys: String, CodingKey {
            case temperature2m = "temperature_2m"
            case weatherCode = "weather_code"
            case isDay = "is_day"
        }
    }
}

private enum WeatherServiceError: Error {
    case invalidURL
    case invalidResponse
}
