import Foundation
import Combine
import UserNotifications

/// Owns the integration boundary between the tracker store, selected city prayer times,
/// and the finite set of iOS tracker reminders. It never infers a missed prayer.
@MainActor
final class TrackerCoordinator: ObservableObject {
    @Published private(set) var isRefreshing = false
    @Published var shouldOpenTracker = false

    let store: PrayerTrackerStore
    private weak var viewModel: PrayerViewModel?
    private let reminderService = PrayerTrackerReminderService.shared
    private let prayerService = PrayerService()
    private var cancellables = Set<AnyCancellable>()
    private var refreshTask: Task<Void, Never>?
    private var generation = 0
    private var configured = false
    private var cachedEntriesByCityID: [String: [PrayerTrackerReminderEntry]] = [:]

    init(store: PrayerTrackerStore) {
        self.store = store
    }

    deinit { refreshTask?.cancel() }

    func configure(viewModel: PrayerViewModel, notificationManager: PrayerNotificationManager) {
        guard !configured else { return }
        configured = true
        self.viewModel = viewModel

        store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.scheduleRefresh() }
            .store(in: &cancellables)
        viewModel.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.scheduleRefresh() }
            .store(in: &cancellables)
        viewModel.$city
            .receive(on: RunLoop.main)
            .sink { [weak self] city in
                guard let self else { return }
                self.store.updateCalendar(timeZone: city.timeZone)
                self.scheduleRefresh(immediate: true)
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.scheduleRefresh() }
            .store(in: &cancellables)

        notificationManager.setTrackerResponseResolver { [weak self] entryID in
            guard let self else { return nil }
            return self.entry(for: entryID)
        }
        notificationManager.setTrackerResponseHandlers(
            record: { _ in },
            navigate: { [weak self] in self?.shouldOpenTracker = true },
            configuration: { [weak self] in self?.reminderConfiguration() ?? .init() }
        )
        syncReminderEnabledKey()
        store.updateCalendar(timeZone: viewModel.city.timeZone)
        scheduleRefresh(immediate: true)
    }

    func appDidBecomeActive() {
        scheduleRefresh(immediate: true)
    }

    func refreshNow() {
        scheduleRefresh(immediate: true)
    }

    func consumeTrackerNavigationRequest() {
        shouldOpenTracker = false
    }

    private func scheduleRefresh(immediate: Bool = false) {
        refreshTask?.cancel()
        generation += 1
        let requestedGeneration = generation
        refreshTask = Task { @MainActor [weak self] in
            if !immediate { try? await Task.sleep(nanoseconds: 300_000_000) }
            guard !Task.isCancelled, let self, requestedGeneration == self.generation else { return }
            await self.refreshSchedule()
        }
    }

    private func refreshSchedule() async {
        guard let viewModel else { return }
        syncReminderEnabledKey()
        guard store.reminderPreferences.enabled else {
            await reminderService.cancelAll()
            return
        }

        isRefreshing = true
        defer { isRefreshing = false }
        let city = viewModel.city
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let start = calendar.startOfDay(for: Date())
        let method = UserDefaults.standard.object(forKey: "prayer.method") as? Int ?? 3
        let school = UserDefaults.standard.object(forKey: "prayer.school") as? Int ?? 0
        let requestedGeneration = generation

        do {
            // A short rolling window is sufficient for the tracker and avoids consuming
            // the notification budget with stale occurrences.
            let days = try await prayerService.fetchCalendar(
                startingAt: start,
                dayCount: 3,
                city: city,
                method: method,
                school: school
            )
            guard requestedGeneration == generation,
                  viewModel.city.id == city.id,
                  PrayerCityStore.load().id == city.id else { return }
            let entries = makeEntries(days: days, city: city, calendar: calendar)
            cachedEntriesByCityID[city.id] = entries
            _ = await reminderService.schedule(
                entries: entries,
                configuration: reminderConfiguration(),
                now: Date()
            )
        } catch {
            // Rebuild statuses from the local store and use the last successful plan.
            // This lets an explicit status edit take effect while offline.
            guard requestedGeneration == generation,
                  viewModel.city.id == city.id,
                  PrayerCityStore.load().id == city.id,
                  let cached = cachedEntriesByCityID[city.id] else { return }
            _ = await reminderService.schedule(
                entries: refreshedStatuses(for: cached),
                configuration: reminderConfiguration(),
                now: Date()
            )
        }
    }

    private func makeEntries(days: [PrayerDay], city: PrayerCity, calendar: Calendar) -> [PrayerTrackerReminderEntry] {
        let offsets = PrayerNotificationManager.prayerNames.reduce(into: [String: Int]()) { result, name in
            result[name] = UserDefaults.standard.integer(forKey: "prayer.offset.\(name)")
        }
        return days.flatMap { day in
            let record = store.record(for: day.date)
            return day.prayers.compactMap { prayer -> PrayerTrackerReminderEntry? in
                let parts = prayer.time.split(separator: ":")
                guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
                      var date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day.date) else { return nil }
                date = calendar.date(byAdding: .minute, value: offsets[prayer.name] ?? 0, to: date) ?? date
                guard let trackerPrayer = PrayerTrackerPrayer(rawValue: prayer.name) else { return nil }
                let trackerStatus: PrayerTrackerReminderStatus
                switch record.statuses[trackerPrayer] ?? .unrecorded {
                case .unrecorded: trackerStatus = .unrecorded
                case .notPrayed: trackerStatus = .missed
                case .onTime, .late: trackerStatus = .recorded
                }
                return PrayerTrackerReminderEntry(
                    id: "\(city.id)|\(prayer.name)|\(date.timeIntervalSince1970)",
                    prayerName: prayer.name,
                    prayerDate: date,
                    status: trackerStatus,
                    city: city
                )
            }
        }
    }

    private func entry(for id: String) -> (PrayerTrackerReminderEntry, PrayerTrackerReminderStatus)? {
        guard let viewModel else { return nil }
        let city = viewModel.city
        let date = Date()
        guard let prayerName = id.split(separator: "|").dropFirst().first,
              let prayer = PrayerTrackerPrayer(rawValue: String(prayerName)) else { return nil }
        // Response IDs are only resolved for the current local day in normal use. The
        // date suffix preserves exact occurrence identity for a response after midnight.
        let timestamp = id.split(separator: "|").last.flatMap { TimeInterval($0) } ?? date.timeIntervalSince1970
        let prayerDate = Date(timeIntervalSince1970: timestamp)
        let record = store.record(for: prayerDate)
        let status: PrayerTrackerReminderStatus = {
            switch record.statuses[prayer] ?? .unrecorded {
            case .unrecorded: return .unrecorded
            case .notPrayed: return .missed
            case .onTime, .late: return .recorded
            }
        }()
        return (PrayerTrackerReminderEntry(id: id, prayerName: prayer.rawValue, prayerDate: prayerDate, status: status, city: city), status)
    }

    private func recordFromNotification(_ entry: PrayerTrackerReminderEntry) {
        // Kept as a compatibility hook for notification integrations. Opening the
        // tracker must never infer or persist a status; the user chooses it there.
    }

    private func refreshedStatuses(for entries: [PrayerTrackerReminderEntry]) -> [PrayerTrackerReminderEntry] {
        entries.map { entry in
            let record = store.record(for: entry.prayerDate)
            let status: PrayerTrackerReminderStatus
            switch record.statuses[PrayerTrackerPrayer(rawValue: entry.prayerName) ?? .fajr] ?? .unrecorded {
            case .unrecorded: status = .unrecorded
            case .notPrayed: status = .missed
            case .onTime, .late: status = .recorded
            }
            return PrayerTrackerReminderEntry(id: entry.id, prayerName: entry.prayerName, prayerDate: entry.prayerDate, status: status, city: entry.city)
        }
    }

    private func reminderConfiguration() -> PrayerTrackerReminderService.Configuration {
        let preferences = store.reminderPreferences
        return .init(
            afterPrayerDelayMinutes: preferences.afterPrayerDelayMinutes,
            repeatDelayMinutes: preferences.repeatDelayMinutes,
            endOfDayHour: preferences.endOfDayHour,
            endOfDayMinute: preferences.endOfDayMinute,
            soundEnabled: preferences.soundEnabled
        )
    }

    private func syncReminderEnabledKey() {
        let key = PrayerTrackerReminderService.enabledDefaultsKey
        guard UserDefaults.standard.object(forKey: key) as? Bool != store.reminderPreferences.enabled else { return }
        UserDefaults.standard.set(store.reminderPreferences.enabled, forKey: key)
    }
}
