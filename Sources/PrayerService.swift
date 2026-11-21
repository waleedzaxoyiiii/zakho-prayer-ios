import Foundation

struct Prayer: Identifiable, Equatable {
    let name: String
    let time: String
    var id: String { name }
}

struct PrayerDay: Identifiable, Equatable {
    let date: Date
    let prayers: [Prayer]
    var id: Date { date }
}

struct PrayerService {
    private let prayerNames = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]

    func fetchPrayers(for date: Date, city: PrayerCity = .defaultZakho, method: Int = 3, school: Int = 0) async throws -> [Prayer] {
        let path = "/v1/timings/\(datePathComponent(for: date, city: city))"
        let data = try await request(path: path, city: city, method: method, school: school)
        let payload = try JSONDecoder().decode(AlAdhanResponse.self, from: data)
        return makePrayers(from: payload.data.timings)
    }

    func fetchCalendar(startingAt startDate: Date, dayCount: Int, city: PrayerCity = .defaultZakho, method: Int = 3, school: Int = 0) async throws -> [PrayerDay] {
        guard dayCount > 0 else { return [] }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let startOfDay = calendar.startOfDay(for: startDate)
        var dates: [Date] = []
        for offset in 0..<min(dayCount, 31) {
            if let date = calendar.date(byAdding: .day, value: offset, to: startOfDay) { dates.append(date) }
        }
        var monthOrder: [CalendarMonth] = []
        var monthDates: [CalendarMonth: [Date]] = [:]
        for date in dates {
            let components = calendar.dateComponents([.year, .month], from: date)
            guard let year = components.year, let month = components.month else { continue }
            let key = CalendarMonth(year: year, month: month)
            if monthDates[key] == nil { monthOrder.append(key); monthDates[key] = [] }
            monthDates[key, default: []].append(date)
        }
        var output: [PrayerDay] = []
        for month in monthOrder {
            let data = try await request(path: "/v1/calendar/\(month.year)/\(month.month)", city: city, method: method, school: school)
            let payload = try JSONDecoder().decode(AlAdhanCalendarResponse.self, from: data)
            for requestedDate in monthDates[month, default: []] {
                let dayNumber = calendar.component(.day, from: requestedDate)
                guard dayNumber > 0, dayNumber <= payload.data.count else { throw PrayerServiceError.invalidCalendarData }
                let responseDay = payload.data[dayNumber - 1]
                guard let responseDate = parseAPIDate(responseDay.date.gregorian.date, city: city),
                      calendar.isDate(responseDate, inSameDayAs: requestedDate) else { throw PrayerServiceError.invalidCalendarData }
                output.append(PrayerDay(date: requestedDate, prayers: makePrayers(from: responseDay.timings)))
            }
        }
        return output.sorted { $0.date < $1.date }
    }

    private func request(path: String, city: PrayerCity, method: Int, school: Int) async throws -> Data {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.aladhan.com"
        components.path = path
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(city.latitude)),
            URLQueryItem(name: "longitude", value: String(city.longitude)),
            URLQueryItem(name: "method", value: String(method)),
            URLQueryItem(name: "school", value: String(school))
        ]
        guard let url = components.url else { throw PrayerServiceError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else { throw PrayerServiceError.invalidResponse }
        return data
    }

    private func makePrayers(from timings: [String: String]) -> [Prayer] {
        prayerNames.compactMap { name in
            guard let rawTime = timings[name] else { return nil }
            let time = String(rawTime.prefix(5))
            guard time.count == 5 else { return nil }
            return Prayer(name: name, time: time)
        }
    }

    private func datePathComponent(for date: Date, city: PrayerCity) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = city.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd-MM-yyyy"
        return formatter.string(from: date)
    }

    private func parseAPIDate(_ value: String, city: PrayerCity) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = city.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd-MM-yyyy"
        return formatter.date(from: value)
    }
}

private struct CalendarMonth: Hashable { let year: Int; let month: Int }
private struct AlAdhanResponse: Decodable {
    let data: PrayerData
    struct PrayerData: Decodable { let timings: [String: String] }
}
private struct AlAdhanCalendarResponse: Decodable { let data: [CalendarPrayerData] }
private struct CalendarPrayerData: Decodable {
    let timings: [String: String]
    let date: DateMetadata
    struct DateMetadata: Decodable {
        let gregorian: GregorianDate
        struct GregorianDate: Decodable { let date: String }
    }
}
private enum PrayerServiceError: Error { case invalidURL, invalidResponse, invalidCalendarData }
