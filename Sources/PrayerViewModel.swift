import Foundation
import Combine

@MainActor
final class PrayerViewModel: ObservableObject {
    @Published private(set) var city: PrayerCity
    @Published private(set) var prayers: [Prayer] = []
    @Published private(set) var weather: WeatherSnapshot?
    @Published private(set) var cityBackdropPhoto: CityBackdropPhoto?
    @Published private(set) var nextPrayerName = "Fajr"
    @Published private(set) var nextPrayerTime = "--:--"
    @Published private(set) var countdown = "Loading prayer times"
    @Published private(set) var prayerProgress = 0.0
    @Published private(set) var isLoading = false
    @Published private(set) var isRefreshingWeather = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var weatherErrorMessage: String?

    let cityBackdropModel = CityBackdropModel()

    private var todayRawPrayers: [Prayer] = []
    private var tomorrowRawPrayers: [Prayer] = []
    private var tomorrowPrayers: [Prayer] = []
    private var lastPrayerRefreshDay: Date?
    private var lastWeatherRefreshDate = Date.distantPast
    private var lastPrayerRefreshAttemptDate = Date.distantPast
    private var lastWeatherRefreshAttemptDate = Date.distantPast
    private var isRefreshing = false
    private var requestGeneration = 0
    private let prayerService = PrayerService()
    private let weatherService = WeatherService()
    private let weatherRefreshInterval: TimeInterval = 15 * 60
    private let weatherRetryInterval: TimeInterval = 5 * 60
    private let weatherStaleInterval: TimeInterval = 45 * 60

    var isWeatherStale: Bool {
        guard let weather, weather.cityID == city.id else { return false }
        let sourceTime = weather.modelValidAt ?? weather.lastUpdated
        return Date().timeIntervalSince(sourceTime) > weatherStaleInterval
    }

    init() {
        city = PrayerCityStore.load()
        cityBackdropModel.$photo
            .receive(on: RunLoop.main)
            .assign(to: &$cityBackdropPhoto)
        if let cachedWeather = SharedWidgetWeatherStore.load(for: city),
           let snapshot = makeWeatherSnapshot(from: cachedWeather, for: city) {
            weather = snapshot
            lastWeatherRefreshDate = cachedWeather.lastUpdated
        }
        Task { await cityBackdropModel.load(for: city) }
    }

    @discardableResult
    func selectCity(_ newCity: PrayerCity) async -> Bool {
        guard newCity.hasValidCoordinates,
              TimeZone(identifier: newCity.timeZoneIdentifier) != nil,
              newCity != city else { return false }
        guard PrayerCityStore.save(newCity) else { return false }

        requestGeneration += 1
        isRefreshing = false
        isRefreshingWeather = false
        city = newCity
        prayers = []
        todayRawPrayers = []
        tomorrowRawPrayers = []
        tomorrowPrayers = []
        weather = nil
        lastPrayerRefreshDay = nil
        lastWeatherRefreshDate = .distantPast
        lastPrayerRefreshAttemptDate = .distantPast
        lastWeatherRefreshAttemptDate = .distantPast
        errorMessage = nil
        weatherErrorMessage = nil
        nextPrayerName = "Fajr"
        nextPrayerTime = "--:--"
        countdown = "Loading prayer times"
        prayerProgress = 0
        isLoading = true
        WidgetTimelineReloader.reloadAll()

        await cityBackdropModel.load(for: newCity)
        await refresh()
        return true
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        requestGeneration += 1
        let generation = requestGeneration
        let requestedCity = city
        defer {
            if requestGeneration == generation {
                isRefreshing = false
                isLoading = false
            }
        }
        isLoading = prayers.isEmpty
        errorMessage = nil
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = requestedCity.timeZone
        let today = Date()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let method = UserDefaults.standard.object(forKey: "prayer.method") as? Int ?? 3
        let school = UserDefaults.standard.object(forKey: "prayer.school") as? Int ?? 0
        lastPrayerRefreshAttemptDate = today
        syncSettings()
        let cachedToday = SharedPrayerSnapshotStore.load(for: today, method: method, school: school, city: requestedCity)
        let cachedTomorrow = SharedPrayerSnapshotStore.load(for: tomorrow, method: method, school: school, city: requestedCity)
        todayRawPrayers = cachedToday?.prayers.map { Prayer(name: $0.name, time: $0.rawTime) } ?? []
        tomorrowRawPrayers = cachedTomorrow?.prayers.map { Prayer(name: $0.name, time: $0.rawTime) } ?? []
        prayers = applyOffsets(to: todayRawPrayers)
        tomorrowPrayers = applyOffsets(to: tomorrowRawPrayers)
        updateCountdown()

        let weatherTask: Task<WeatherSnapshot, Error>?
        if !isRefreshingWeather {
            isRefreshingWeather = true
            lastWeatherRefreshAttemptDate = Date()
            weatherErrorMessage = nil
            weatherTask = Task { try await weatherService.fetchCurrentWeather(for: requestedCity) }
        } else {
            weatherTask = nil
        }

        async let todayRequest = prayerService.fetchPrayers(for: today, city: requestedCity, method: method, school: school)
        async let tomorrowRequest = prayerService.fetchPrayers(for: tomorrow, city: requestedCity, method: method, school: school)
        do {
            let (todayResult, tomorrowResult) = try await (todayRequest, tomorrowRequest)
            guard requestGeneration == generation, city.id == requestedCity.id else { return }
            lastPrayerRefreshDay = calendar.startOfDay(for: today)
            SharedPrayerSnapshotStore.save(todayResult.map { .init(name: $0.name, rawTime: String($0.time.prefix(5))) }, for: today, method: method, school: school, city: requestedCity)
            SharedPrayerSnapshotStore.save(tomorrowResult.map { .init(name: $0.name, rawTime: String($0.time.prefix(5))) }, for: tomorrow, method: method, school: school, city: requestedCity)
            todayRawPrayers = todayResult
            tomorrowRawPrayers = tomorrowResult
            prayers = applyOffsets(to: todayRawPrayers)
            tomorrowPrayers = applyOffsets(to: tomorrowRawPrayers)
            updateCountdown()
            WidgetTimelineReloader.reloadAll()
        } catch {
            if requestGeneration == generation {
                errorMessage = "Prayer times could not be refreshed. Check your connection and try again."
            }
        }
        if let weatherTask {
            do {
                let snapshot = try await weatherTask.value
                if requestGeneration == generation, city.id == requestedCity.id { acceptWeather(snapshot) }
            } catch {
                if requestGeneration == generation { weatherErrorMessage = "Weather refresh failed. The last successful reading is kept when available." }
            }
            if requestGeneration == generation { isRefreshingWeather = false }
        }
    }

    func refreshWeatherOnly() async {
        guard !isRefreshingWeather else { return }
        isRefreshingWeather = true
        requestGeneration += 1
        let generation = requestGeneration
        let requestedCity = city
        lastWeatherRefreshAttemptDate = Date()
        weatherErrorMessage = nil
        defer { if requestGeneration == generation { isRefreshingWeather = false } }
        do {
            let snapshot = try await weatherService.fetchCurrentWeather(for: requestedCity)
            guard requestGeneration == generation, city.id == requestedCity.id else { return }
            acceptWeather(snapshot)
        } catch {
            if requestGeneration == generation { weatherErrorMessage = "Weather refresh failed. The last successful reading is kept when available." }
        }
    }

    private func acceptWeather(_ snapshot: WeatherSnapshot) {
        guard snapshot.cityID == city.id, snapshot.timeZoneIdentifier == city.timeZoneIdentifier else { return }
        weather = snapshot
        weatherErrorMessage = nil
        lastWeatherRefreshDate = snapshot.lastUpdated
        SharedWidgetWeatherStore.save(snapshot.sharedWidgetData, for: city)
        WidgetTimelineReloader.reloadAll()
    }

    func tick() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let now = Date()
        let needsNewDay = lastPrayerRefreshDay.map { !calendar.isDate($0, inSameDayAs: now) } ?? true
        let prayerRetryIsDue = now.timeIntervalSince(lastPrayerRefreshAttemptDate) >= weatherRetryInterval
        let weatherIsDue = now.timeIntervalSince(lastWeatherRefreshDate) >= weatherRefreshInterval
        let weatherRetryIsDue = now.timeIntervalSince(lastWeatherRefreshAttemptDate) >= weatherRetryInterval
        if (needsNewDay && prayerRetryIsDue) || (weatherIsDue && weatherRetryIsDue) {
            if needsNewDay && prayerRetryIsDue { Task { await refresh() } }
            else { Task { await refreshWeatherOnly() } }
        } else {
            updateCountdown()
        }
    }

    func setClockFormat(_ uses24HourClock: Bool) {
        UserDefaults.standard.set(uses24HourClock, forKey: "prayer.24Hour")
        syncSettings()
        updateCountdown()
    }

    func syncSettings() {
        let settings = SharedWidgetPrayerSettings(
            calculationMethod: UserDefaults.standard.object(forKey: "prayer.method") as? Int ?? 3,
            asrSchool: UserDefaults.standard.object(forKey: "prayer.school") as? Int ?? 0,
            uses24HourClock: UserDefaults.standard.object(forKey: "prayer.24Hour") as? Bool ?? true,
            offsetMinutes: prayerOffsets()
        )
        SharedWidgetPrayerSettingsStore.save(settings)
        WidgetTimelineReloader.reloadPrayerTimelines()
    }

    func applyPrayerTimeAdjustments() {
        prayers = applyOffsets(to: todayRawPrayers)
        tomorrowPrayers = applyOffsets(to: tomorrowRawPrayers)
        updateCountdown()
        syncSettings()
    }

    func displayTime(_ time: String, use24HourClock: Bool? = nil) -> String {
        guard let date = dateForTime(time) else { return time }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AppLanguage.identifier)
        formatter.timeZone = city.timeZone
        let shouldUse24HourClock = use24HourClock ?? (UserDefaults.standard.object(forKey: "prayer.24Hour") as? Bool ?? true)
        formatter.dateFormat = shouldUse24HourClock ? "HH:mm" : "h:mm a"
        return formatter.string(from: date)
    }

    private func makeWeatherSnapshot(from cached: SharedWidgetWeather, for city: PrayerCity) -> WeatherSnapshot? {
        if let cachedCityID = cached.cityID, cachedCityID != city.id { return nil }
        if let cachedTimeZone = cached.timeZoneIdentifier, cachedTimeZone != city.timeZoneIdentifier { return nil }
        return WeatherSnapshot(
            cityID: cached.cityID ?? city.id,
            timeZoneIdentifier: cached.timeZoneIdentifier ?? city.timeZoneIdentifier,
            locationName: cached.locationName,
            temperatureCelsius: cached.temperatureCelsius,
            apparentTemperatureCelsius: cached.apparentTemperatureCelsius,
            humidityPercent: cached.humidityPercent,
            windSpeedKmh: cached.windSpeedKmh,
            windDirectionDegrees: cached.windDirectionDegrees,
            precipitationMillimeters: cached.precipitationMillimeters,
            cloudCoverPercent: cached.cloudCoverPercent,
            weatherCode: cached.weatherCode,
            condition: WeatherCondition(weatherCode: cached.weatherCode),
            isDay: cached.isDay,
            highCelsius: cached.highCelsius,
            lowCelsius: cached.lowCelsius,
            hourlyForecast: cached.hourlyForecast,
            sourceName: cached.sourceName ?? "Open-Meteo",
            sourceKind: cached.sourceKind ?? "modelEstimate",
            requestedCoordinates: cached.requestedCoordinates ?? city.coordinatesText,
            resolvedCoordinates: cached.resolvedCoordinates,
            modelValidAt: cached.modelValidAt,
            lastUpdated: cached.lastUpdated
        )
    }

    private func applyOffsets(to source: [Prayer]) -> [Prayer] {
        let offsets = prayerOffsets()
        return source.map { prayer in
            guard let adjustedTime = SharedPrayerSnapshotStore.adjustedTime(prayer.time, by: offsets[prayer.name] ?? 0) else { return prayer }
            return Prayer(name: prayer.name, time: adjustedTime)
        }
    }

    private func prayerOffsets() -> [String: Int] {
        ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"].reduce(into: [:]) { result, name in
            result[name] = UserDefaults.standard.integer(forKey: "prayer.offset.\(name)")
        }
    }

    private func updateCountdown() {
        let now = Date()
        guard !prayers.isEmpty else {
            nextPrayerName = "Unavailable"
            nextPrayerTime = "--:--"
            countdown = "Prayer times unavailable"
            prayerProgress = 0
            return
        }
        let todayCandidates = prayers.compactMap { prayer -> (Prayer, Date)? in
            guard let date = prayerDate(for: prayer, daysFromToday: 0) else { return nil }
            return (prayer, date)
        }
        let tomorrowCandidates = tomorrowPrayers.compactMap { prayer -> (Prayer, Date)? in
            guard let date = prayerDate(for: prayer, daysFromToday: 1) else { return nil }
            return (prayer, date)
        }
        let allCandidates = todayCandidates + tomorrowCandidates
        guard let next = allCandidates.filter({ $0.1 > now }).min(by: { $0.1 < $1.1 }) else {
            nextPrayerName = "Unavailable"
            nextPrayerTime = "--:--"
            countdown = "Prayer times unavailable"
            prayerProgress = 0
            return
        }
        nextPrayerName = next.0.name
        nextPrayerTime = displayTime(next.0.time)
        countdown = Self.formattedCountdown(from: now, to: next.1)
        if let previous = allCandidates.filter({ $0.1 <= now }).max(by: { $0.1 < $1.1 }) {
            let interval = next.1.timeIntervalSince(previous.1)
            prayerProgress = interval > 0 ? min(1, max(0, now.timeIntervalSince(previous.1) / interval)) : 0
        } else {
            prayerProgress = 0
        }
    }

    private func prayerDate(for prayer: Prayer, daysFromToday: Int) -> Date? {
        guard let baseDate = dateForTime(prayer.time) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let startOfToday = calendar.startOfDay(for: Date())
        guard let targetDay = calendar.date(byAdding: .day, value: daysFromToday, to: startOfToday) else { return nil }
        let components = calendar.dateComponents([.hour, .minute], from: baseDate)
        guard let hour = components.hour, let minute = components.minute else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: targetDay)
    }

    private func dateForTime(_ time: String) -> Date? {
        let components = time.split(separator: ":")
        guard components.count == 2, let hour = Int(components[0]), let minute = Int(components[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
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
