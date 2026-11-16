import Foundation
import Combine

@MainActor
final class PrayerViewModel: ObservableObject {
    @Published private(set) var prayers: [Prayer] = []
    @Published private(set) var weather: WeatherSnapshot?
    @Published private(set) var nextPrayerName = "Fajr"
    @Published private(set) var nextPrayerTime = "--:--"
    @Published private(set) var countdown = "Loading prayer times"
    @Published private(set) var prayerProgress = 0.0
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var tomorrowPrayers: [Prayer] = []
    private var lastPrayerRefreshDay: Date?
    private var lastWeatherRefreshDate = Date.distantPast
    private var lastPrayerRefreshAttemptDate = Date.distantPast
    private var lastWeatherRefreshAttemptDate = Date.distantPast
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
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let method = UserDefaults.standard.object(forKey: "prayer.method") as? Int ?? 3
        let school = UserDefaults.standard.object(forKey: "prayer.school") as? Int ?? 0
        lastPrayerRefreshAttemptDate = today
        lastWeatherRefreshAttemptDate = today

        SharedWidgetPrayerSettingsStore.save(SharedWidgetPrayerSettings(
            calculationMethod: method,
            asrSchool: school,
            uses24HourClock: UserDefaults.standard.object(forKey: "prayer.24Hour") as? Bool ?? true,
            offsetMinutes: [
                "Fajr": UserDefaults.standard.integer(forKey: "prayer.offset.Fajr"),
                "Dhuhr": UserDefaults.standard.integer(forKey: "prayer.offset.Dhuhr"),
                "Asr": UserDefaults.standard.integer(forKey: "prayer.offset.Asr"),
                "Maghrib": UserDefaults.standard.integer(forKey: "prayer.offset.Maghrib"),
                "Isha": UserDefaults.standard.integer(forKey: "prayer.offset.Isha")
            ]
        ))

        async let todayRequest = prayerService.fetchPrayers(for: today, method: method, school: school)
        async let tomorrowRequest = prayerService.fetchPrayers(for: tomorrow, method: method, school: school)

        do {
            let (todayResult, tomorrowResult) = try await (todayRequest, tomorrowRequest)
            lastPrayerRefreshDay = calendar.startOfDay(for: today)
            prayers = applyOffsets(to: todayResult)
            tomorrowPrayers = applyOffsets(to: tomorrowResult)
            updateCountdown()
            WidgetTimelineReloader.reloadAll()
        } catch {
            errorMessage = "Prayer times could not be refreshed. Check your connection and try again."
        }

        do {
            let weatherSnapshot = try await weatherService.fetchCurrentWeather()
            weather = weatherSnapshot
            SharedWidgetWeatherStore.save(weatherSnapshot.sharedWidgetData)
            lastWeatherRefreshDate = Date()
            WidgetTimelineReloader.reloadAll()
        } catch {
            // Prayer times remain useful even if the weather service is unavailable.
        }

        isLoading = false
    }

    func tick() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = baghdadTimeZone
        let now = Date()
        let needsNewDay = lastPrayerRefreshDay.map { !calendar.isDate($0, inSameDayAs: now) } ?? true
        let prayerRetryIsDue = now.timeIntervalSince(lastPrayerRefreshAttemptDate) >= 300
        let weatherIsStale = now.timeIntervalSince(lastWeatherRefreshDate) >= 3600
        let weatherRetryIsDue = now.timeIntervalSince(lastWeatherRefreshAttemptDate) >= 300

        if (needsNewDay && prayerRetryIsDue) || (weatherIsStale && weatherRetryIsDue) {
            Task { await refresh() }
        } else {
            updateCountdown()
        }
    }

    func displayTime(_ time: String, use24HourClock: Bool? = nil) -> String {
        guard let date = dateForTime(time) else { return time }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = baghdadTimeZone
        let shouldUse24HourClock = use24HourClock ?? (UserDefaults.standard.object(forKey: "prayer.24Hour") as? Bool ?? true)
        formatter.dateFormat = shouldUse24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }

    private func applyOffsets(to source: [Prayer]) -> [Prayer] {
        source.map { prayer in
            let offset = UserDefaults.standard.integer(forKey: "prayer.offset.\(prayer.name)")
            guard offset != 0 else { return prayer }
            let parts = prayer.time.split(separator: ":")
            guard parts.count == 2,
                  let hour = Int(parts[0]),
                  let minute = Int(parts[1]) else {
                return prayer
            }
            let adjustedMinutes = (hour * 60 + minute + offset + 24 * 60) % (24 * 60)
            let adjustedTime = String(format: "%02d:%02d", adjustedMinutes / 60, adjustedMinutes % 60)
            return Prayer(name: prayer.name, time: adjustedTime)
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
        let allCandidates = todayCandidates + tomorrowCandidates

        guard let next = allCandidates
            .filter({ $0.1 > now })
            .min(by: { $0.1 < $1.1 }) else {
            nextPrayerName = "Unavailable"
            nextPrayerTime = "--:--"
            countdown = "Prayer times unavailable"
            prayerProgress = 0
            return
        }

        nextPrayerName = next.0.name
        nextPrayerTime = displayTime(next.0.time)
        countdown = Self.formattedCountdown(from: now, to: next.1)

        if let previous = allCandidates
            .filter({ $0.1 <= now })
            .max(by: { $0.1 < $1.1 }) {
            let interval = next.1.timeIntervalSince(previous.1)
            prayerProgress = interval > 0 ? min(1, max(0, now.timeIntervalSince(previous.1) / interval)) : 0
        } else {
            prayerProgress = 0
        }
    }

    private func prayerDate(for prayer: Prayer, daysFromToday: Int) -> Date? {
        guard let baseDate = dateForTime(prayer.time) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = baghdadTimeZone
        let startOfToday = calendar.startOfDay(for: Date())
        guard let targetDay = calendar.date(byAdding: .day, value: daysFromToday, to: startOfToday) else {
            return nil
        }
        let components = calendar.dateComponents([.hour, .minute], from: baseDate)
        guard let hour = components.hour, let minute = components.minute else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: targetDay)
    }

    private func dateForTime(_ time: String) -> Date? {
        let components = time.split(separator: ":")
        guard components.count == 2,
              let hour = Int(components[0]),
              let minute = Int(components[1]) else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = baghdadTimeZone
        let start = calendar.startOfDay(for: Date())
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start)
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
