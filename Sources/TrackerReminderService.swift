import Foundation
import UserNotifications

/// The tracker deliberately keeps `.unrecorded` separate from `.missed`.
/// Only unrecorded prayers are eligible for a reminder.
enum PrayerTrackerReminderStatus: String, Codable, Equatable {
    case unrecorded
    case recorded
    case missed
}

/// A stable, city-local prayer occurrence supplied by the tracker UI/store.
struct PrayerTrackerReminderEntry: Identifiable, Equatable {
    let id: String
    let prayerName: String
    let prayerDate: Date
    let status: PrayerTrackerReminderStatus
    let city: PrayerCity

    init(
        id: String? = nil,
        prayerName: String,
        prayerDate: Date,
        status: PrayerTrackerReminderStatus = .unrecorded,
        city: PrayerCity = PrayerCityStore.load()
    ) {
        self.prayerName = prayerName
        self.prayerDate = prayerDate
        self.status = status
        self.city = city
        self.id = id ?? "\(city.id)|\(prayerName)|\(prayerDate.timeIntervalSince1970)"
    }
}

@MainActor
final class PrayerTrackerReminderService {
    static let shared = PrayerTrackerReminderService()

    /// These are intentionally outside PrayerNotificationManager's identifier namespace.
    static let identifierPrefix = "zakho.tracker-reminder."
    static let categoryIdentifier = "zakho.tracker-reminder.category"
    static let recordActionIdentifier = "zakho.tracker-reminder.record"
    static let snoozeActionIdentifier = "zakho.tracker-reminder.snooze"
    static let safePendingLimit = 64
    /// Shared opt-in used by both schedulers. The tracker UI should write this key.
    static let enabledDefaultsKey = "prayer.tracker.reminders.enabled"
    static let reservedSlotCount = 20

    struct Configuration: Equatable {
        /// The first reminder is scheduled this many minutes after prayer time.
        var afterPrayerDelayMinutes = 10
        /// A second reminder is scheduled at this offset unless the entry is cancelled.
        var repeatDelayMinutes = 30
        /// The end-of-local-day prompt uses this wall-clock time in the selected city's timezone.
        var endOfDayHour = 21
        var endOfDayMinute = 0
        var soundEnabled = true

        init(
            afterPrayerDelayMinutes: Int = 10,
            repeatDelayMinutes: Int = 30,
            endOfDayHour: Int = 21,
            endOfDayMinute: Int = 0,
            soundEnabled: Bool = true
        ) {
            self.afterPrayerDelayMinutes = max(1, afterPrayerDelayMinutes)
            self.repeatDelayMinutes = max(1, repeatDelayMinutes)
            self.endOfDayHour = min(max(0, endOfDayHour), 23)
            self.endOfDayMinute = min(max(0, endOfDayMinute), 59)
            self.soundEnabled = soundEnabled
        }
    }

    enum ScheduleOutcome: Equatable {
        case scheduled(Int)
        case noAuthorization
        case noCapacity
    }

    private let notificationCenter: UNUserNotificationCenter

    init(notificationCenter: UNUserNotificationCenter = .current()) {
        self.notificationCenter = notificationCenter
    }

    /// Registers actions. Call once while configuring the app's notification delegate.
    /// The service cannot receive response callbacks by itself because iOS has one delegate;
    /// forward the app delegate's response to `handle(response:entry:status:configuration:)`.
    func registerNotificationActions() async {
        let record = UNNotificationAction(
            identifier: Self.recordActionIdentifier,
            title: AppLanguage.text(english: "Open tracker", arabic: "فتح المتابعة"),
            options: [.foreground]
        )
        let snooze = UNNotificationAction(
            identifier: Self.snoozeActionIdentifier,
            title: AppLanguage.text(english: "Remind me again", arabic: "ذكّرني مرة أخرى"),
            options: [.foreground]
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryIdentifier,
            actions: [record, snooze],
            intentIdentifiers: [],
            options: []
        )
        let existing = await notificationCenter.notificationCategories()
        var merged = existing.filter { $0.identifier != Self.categoryIdentifier }
        merged.insert(category)
        notificationCenter.setNotificationCategories(Set(merged))
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await notificationCenter.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            do { _ = try await notificationCenter.requestAuthorization(options: [.alert, .sound]) }
            catch { return false }
        }
        let updated = await notificationCenter.notificationSettings()
        return updated.authorizationStatus == .authorized
            || updated.authorizationStatus == .provisional
            || updated.authorizationStatus == .ephemeral
    }

    /// Schedules only entries currently reported as unrecorded. This is a finite set of
    /// pending notifications; iOS does not run app code in the background to inspect status.
    /// Re-call this when the selected city, prayer times, or tracker status changes.
    func schedule(
        entries: [PrayerTrackerReminderEntry],
        configuration: Configuration = Configuration(),
        now: Date = Date()
    ) async -> ScheduleOutcome {
        guard UserDefaults.standard.bool(forKey: Self.enabledDefaultsKey) else {
            await cancelAll()
            return .scheduled(0)
        }
        guard await requestAuthorizationIfNeeded() else { return .noAuthorization }
        await cancelAll()

        let unrecorded = entries.filter { $0.status == .unrecorded }
        guard !unrecorded.isEmpty else { return .scheduled(0) }
        let existing = await notificationCenter.pendingNotificationRequests()
        let foreignCount = existing.filter { !$0.identifier.hasPrefix(Self.identifierPrefix) }.count
        let capacity = max(0, min(Self.reservedSlotCount, Self.safePendingLimit - foreignCount))
        guard capacity > 0 else { return .noCapacity }

        let sortedEntries = unrecorded.sorted { $0.prayerDate < $1.prayerDate }
        var individualRequests: [UNNotificationRequest] = []
        for entry in sortedEntries {
            individualRequests.append(contentsOf: makeRequests(for: entry, configuration: configuration, now: now))
        }

        // Summaries are grouped by the city's local civil date, not merely by city.
        // Reserve one slot per covered day before filling remaining capacity with
        // the earliest individual reminders.
        let groupedEntries = Dictionary(grouping: sortedEntries) { entry in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = entry.city.timeZone
            let components = calendar.dateComponents([.year, .month, .day], from: entry.prayerDate)
            return "\(entry.city.id)|\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
        }
        let endOfDayRequests = groupedEntries.values.compactMap { entries -> UNNotificationRequest? in
            makeEndOfDayRequest(for: entries, configuration: configuration, now: now)
        }.sorted { fireDate(of: $0) < fireDate(of: $1) }

        let reservedEndOfDay = Array(endOfDayRequests.prefix(capacity))
        let remainingCapacity = max(0, capacity - reservedEndOfDay.count)
        let selected = reservedEndOfDay + Array(individualRequests.sorted { fireDate(of: $0) < fireDate(of: $1) }.prefix(remainingCapacity))
        var successfulCount = 0
        for request in selected {
            do {
                try await notificationCenter.add(request)
                successfulCount += 1
            } catch { /* continue; capacity is best effort */ }
        }
        return .scheduled(successfulCount)
    }

    /// Call immediately after a prayer is recorded or explicitly marked missed.
    func cancel(entryID: String) async {
        let requests = await notificationCenter.pendingNotificationRequests()
        let ids = requests.filter { request in
            guard request.identifier.hasPrefix(Self.identifierPrefix) else { return false }
            if request.content.userInfo["entryID"] as? String == entryID { return true }
            return (request.content.userInfo["entryIDs"] as? [String])?.contains(entryID) == true
        }.map(\.identifier)
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Use when a tracker edit changes a prayer occurrence or selected city.
    func cancelAll() async {
        let requests = await notificationCenter.pendingNotificationRequests()
        let ids = requests.filter { $0.identifier.hasPrefix(Self.identifierPrefix) }.map(\.identifier)
        notificationCenter.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// Forward a response from the app's UNUserNotificationCenterDelegate. Opening the
    /// tracker does not record a status or cancel reminders for an unrecorded prayer.
    func handle(
        response: UNNotificationResponse,
        entry: PrayerTrackerReminderEntry,
        currentStatus: PrayerTrackerReminderStatus,
        configuration: Configuration = Configuration(),
        now: Date = Date()
    ) async {
        guard response.notification.request.identifier.hasPrefix(Self.identifierPrefix) else { return }
        guard currentStatus == .unrecorded else {
            if currentStatus == .recorded {
                await cancel(entryID: entry.id)
            }
            return
        }
        switch response.actionIdentifier {
        case Self.recordActionIdentifier:
            break // Navigation is handled by the app; the user must choose a status.
        case Self.snoozeActionIdentifier:
            await scheduleSnooze(for: entry, configuration: configuration, now: now)
        case UNNotificationDefaultActionIdentifier:
            break
        case UNNotificationDismissActionIdentifier:
            break
        default:
            break
        }
    }

    private func scheduleSnooze(
        for entry: PrayerTrackerReminderEntry,
        configuration: Configuration,
        now: Date
    ) async {
        let fireDate = now.addingTimeInterval(TimeInterval(configuration.repeatDelayMinutes * 60))
        guard fireDate > now else { return }
        let request = makeRequest(
            entry: entry,
            kind: "snooze",
            fireDate: fireDate,
            body: reminderBody(for: entry),
            configuration: configuration
        )
        try? await notificationCenter.add(request)
    }

    private func makeRequests(
        for entry: PrayerTrackerReminderEntry,
        configuration: Configuration,
        now: Date
    ) -> [UNNotificationRequest] {
        let first = entry.prayerDate.addingTimeInterval(TimeInterval(configuration.afterPrayerDelayMinutes * 60))
        let second = first.addingTimeInterval(TimeInterval(configuration.repeatDelayMinutes * 60))
        var output: [UNNotificationRequest] = []
        if first > now {
            output.append(makeRequest(entry: entry, kind: "after", fireDate: first, body: reminderBody(for: entry), configuration: configuration))
        }
        if second > now {
            output.append(makeRequest(entry: entry, kind: "repeat", fireDate: second, body: reminderBody(for: entry), configuration: configuration))
        }
        return output
    }

    private func makeEndOfDayRequest(
        for entries: [PrayerTrackerReminderEntry],
        configuration: Configuration,
        now: Date
    ) -> UNNotificationRequest? {
        let first = entries[0]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = first.city.timeZone
        let day = calendar.startOfDay(for: first.prayerDate)
        let fireDate = calendar.date(bySettingHour: configuration.endOfDayHour,
                                     minute: configuration.endOfDayMinute,
                                     second: 0, of: day) ?? now
        guard fireDate > now else { return nil }
        // A late prayer (for example, Isha after 21:00) belongs to this civil
        // date but must not be described as already unrecorded at this cutoff.
        let eligibleEntries = entries.filter { $0.prayerDate <= fireDate }
        guard !eligibleEntries.isEmpty else { return nil }
        let names = eligibleEntries.map { AppLanguage.prayerName($0.prayerName) }.joined(separator: ", ")
        let content = UNMutableNotificationContent()
        content.title = AppLanguage.text(english: "Prayer tracker", arabic: "متابعة الصلاة")
        content.body = AppLanguage.text(
            english: "Still unrecorded today: \(eligibleEntries.map(\.prayerName).joined(separator: ", ")).",
            arabic: "ما زالت غير مسجّلة اليوم: \(names)."
        )
        content.categoryIdentifier = Self.categoryIdentifier
        content.threadIdentifier = "prayer-tracker"
        content.userInfo = [
            "entryIDs": eligibleEntries.map(\.id),
            "prayerNames": eligibleEntries.map(\.prayerName),
            "cityID": first.city.id,
            "kind": "end-of-day"
        ]
        if configuration.soundEnabled { content.sound = .default }
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        components.timeZone = first.city.timeZone
        return UNNotificationRequest(
            identifier: "\(Self.identifierPrefix)end-of-day.\(first.city.id).\(calendar.component(.year, from: day))-\(calendar.component(.month, from: day))-\(calendar.component(.day, from: day))",
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }

    private func fireDate(of request: UNNotificationRequest) -> Date {
        (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() ?? .distantFuture
    }

    private func makeRequest(
        entry: PrayerTrackerReminderEntry,
        kind: String,
        fireDate: Date,
        body: String,
        configuration: Configuration
    ) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = AppLanguage.text(english: "Prayer tracker", arabic: "متابعة الصلاة")
        content.body = body
        content.categoryIdentifier = Self.categoryIdentifier
        content.threadIdentifier = "prayer-tracker"
        content.userInfo = ["entryID": entry.id, "prayerName": entry.prayerName, "cityID": entry.city.id, "kind": kind]
        if configuration.soundEnabled { content.sound = .default }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = entry.city.timeZone
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        components.timeZone = entry.city.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: identifier(for: entry, kind: kind), content: content, trigger: trigger)
    }

    private func identifier(for entry: PrayerTrackerReminderEntry, kind: String) -> String {
        let safeID = entry.id.unicodeScalars.map { scalar -> String in
            let value = scalar.value
            let allowed = scalar.isASCII && ((48...57).contains(value) || (65...90).contains(value) || (97...122).contains(value) || value == 45 || value == 95)
            return allowed ? String(scalar) : "-"
        }.joined()
        return "\(Self.identifierPrefix)\(safeID).\(kind)"
    }

    private func reminderBody(for entry: PrayerTrackerReminderEntry) -> String {
        let name = AppLanguage.prayerName(entry.prayerName)
        return AppLanguage.text(english: "Did you record \(entry.prayerName)?", arabic: "هل سجّلت صلاة \(name)؟")
    }

    private func endOfDayBody(for entry: PrayerTrackerReminderEntry) -> String {
        let name = AppLanguage.prayerName(entry.prayerName)
        return AppLanguage.text(english: "\(entry.prayerName) is still unrecorded today.", arabic: "صلاة \(name) ما زالت غير مسجّلة اليوم.")
    }
}
