import Foundation

struct CitySearchService {
    func search(_ query: String, language: String = "en", count: Int = 12) async throws -> [PrayerCity] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else { return [] }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "geocoding-api.open-meteo.com"
        components.path = "/v1/search"
        components.queryItems = [
            URLQueryItem(name: "name", value: term),
            URLQueryItem(name: "count", value: String(min(max(count, 1), 20))),
            URLQueryItem(name: "language", value: language == "ar" ? "ar" : "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = components.url else { throw CitySearchError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw CitySearchError.invalidResponse
        }

        let payload = try JSONDecoder().decode(GeocodingResponse.self, from: data)
        return (payload.results ?? []).compactMap { item in
            guard let timeZone = item.timezone,
                  TimeZone(identifier: timeZone) != nil,
                  (-90...90).contains(item.latitude),
                  (-180...180).contains(item.longitude) else { return nil }
            return PrayerCity(
                id: "geonames-\(item.id)",
                name: item.name,
                country: item.country ?? "",
                countryCode: item.countryCode ?? "",
                admin1: item.admin1,
                latitude: item.latitude,
                longitude: item.longitude,
                timeZoneIdentifier: timeZone
            )
        }
    }
}

private struct GeocodingResponse: Decodable {
    let results: [GeocodingLocation]?
}

private struct GeocodingLocation: Decodable {
    let id: Int
    let name: String
    let latitude: Double
    let longitude: Double
    let country: String?
    let countryCode: String?
    let admin1: String?
    let timezone: String?

    enum CodingKeys: String, CodingKey {
        case id, name, latitude, longitude, country, admin1, timezone
        case countryCode = "country_code"
    }
}

private enum CitySearchError: Error {
    case invalidURL
    case invalidResponse
}
