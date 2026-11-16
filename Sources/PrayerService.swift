import Foundation

struct Prayer: Identifiable, Equatable {
    let name: String
    let time: String

    var id: String { name }
}

struct PrayerService {
    private let latitude = 37.1445
    private let longitude = 42.6856

    func fetchPrayers(for date: Date, method: Int = 3, school: Int = 0) async throws -> [Prayer] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd-MM-yyyy"

        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.aladhan.com"
        components.path = "/v1/timings/\(formatter.string(from: date))"
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "method", value: String(method)),
            URLQueryItem(name: "school", value: String(school))
        ]

        guard let url = components.url else {
            throw PrayerServiceError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw PrayerServiceError.invalidResponse
        }

        let payload = try JSONDecoder().decode(AlAdhanResponse.self, from: data)
        let names = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]

        return names.compactMap { name in
            guard let rawTime = payload.data.timings[name] else { return nil }
            let time = String(rawTime.prefix(5))
            guard time.count == 5 else { return nil }
            return Prayer(name: name, time: time)
        }
    }
}

private struct AlAdhanResponse: Decodable {
    let data: PrayerData

    struct PrayerData: Decodable {
        let timings: [String: String]
    }
}

private enum PrayerServiceError: Error {
    case invalidURL
    case invalidResponse
}
