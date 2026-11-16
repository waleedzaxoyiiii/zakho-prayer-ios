import Foundation
import Combine

@MainActor
final class PrayerViewModel: ObservableObject {
    @Published private(set) var prayers: [Prayer] = []
    @Published private(set) var weather: WeatherSnapshot?
    @Published private(set) var nextPrayerName = "Fajr"
    @Published private(set) var nextPrayerTime = "--:--"
    @Published private(set) var countdown = "Loading prayer times"
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var tomorrowPrayers: [Prayer] = []
    private var lastPrayerRefreshDay: Date?
    private var lastWeatherRefreshDate = Date.distantPast
    private var isRefreshing = false
    private let prayerService = PrayerService()
    private let weatherService = WeatherService()
    private let baghdadTimeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        isLoading = prayers.isEmpty
        errorMessage = nil

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = baghdadTimeZone
        let today = Date()
        lastPrayerRefreshDay = calendar.startOfDay(for: today)
        lastWeatherRefreshDate = today
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        async let todayRequest = prayerService.fetchPrayers(for: today)
        async let tomorrowRequest = prayerService.fetchPrayers(for: tomorrow)

        do {
            let (todayResult, tomorrowResult) = try await (todayRequest, tomorrowRequest)
            prayers = todayResult
            tomorrowPrayers = tomorrowResult
            updateCountdown()
        } catch {
            errorMessage = "Prayer times could not be refreshed. Check your connection and try again."
        }

        do {
            weather = try await weatherService.fetchCurrentWeather()
        } catch {
            // Prayer times remain useful even if the weather service is unavailable.
        }

        isLoading = false
    }

    func tick() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = baghdadTimeZone
        let needsNewDay = lastPrayerRefreshDay.map { !calendar.isDate($0, inSameDayAs: Date()) } ?? false
        let weatherIsStale = Date().timeIntervalSince(lastWeatherRefreshDate) >= 3600

        if needsNewDay || weatherIsStale {
            Task { await refresh() }
        } else {
            updateCountdown()
        }
    }

    private func updateCountdown() {
        let now = Date()
        let todayCandidates = prayers.compactMap { prayer -> (Prayer, Date)? in
            guard let date = prayerDate(for: prayer, daysFromToday: 0) else { return nil }
            return (prayer, date)
        }
        let tomorrowCandidates = tomorrowPrayers.compactMap { prayer -> (Prayer, Date)? in
            guard let date = prayerDate(for: prayer, daysFromToday: 1) else { return nil }
            return (prayer, date)
        }

        if let next = (todayCandidates + tomorrowCandidates)
            .filter({ $0.1 > now })
            .min(by: { $0.1 < $1.1 }) {
            nextPrayerName = next.0.name
            nextPrayerTime = next.0.time
            countdown = Self.formattedCountdown(from: now, to: next.1)
        }
    }

    private func prayerDate(for prayer: Prayer, daysFromToday: Int) -> Date? {
        let components = prayer.time.split(separator: ":")
        guard components.count == 2,
              let hour = Int(components[0]),
              let minute = Int(components[1]) else {
            return nil
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = baghdadTimeZone
        let startOfToday = calendar.startOfDay(for: Date())
        guard let targetDay = calendar.date(byAdding: .day, value: daysFromToday, to: startOfToday) else {
            return nil
        }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: targetDay)
    }

    private static func formattedCountdown(from now: Date, to target: Date) -> String {
        let totalMinutes = max(0, Int(target.timeIntervalSince(now) / 60))
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        if days > 0 { return "\(days)d \(hours)h \(minutes)m" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return "\(minutes)m" }
        return "Less than a minute"
    }
}
