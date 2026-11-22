import Foundation
import Combine

/// The four intentionally distinct states for each ordinary daily prayer.
public enum PrayerTrackerStatus: String, Codable, CaseIterable, Sendable {
    case onTime
    case late
    case notPrayed
    case unrecorded

    public var isRecorded: Bool { self != .unrecorded }
}

public enum PrayerTrackerPrayer: String, CaseIterable, Codable, Identifiable, Sendable {
    case fajr = "Fajr"
    case dhuhr = "Dhuhr"
    case asr = "Asr"
    case maghrib = "Maghrib"
    case isha = "Isha"
    public var id: String { rawValue }
}

/// Friday-only attendance values. `unrecorded` is deliberately not counted as a no.
public enum PrayerTrackerTriState: String, Codable, CaseIterable, Sendable {
    case yes
    case no
    case unrecorded
    public var isExplicitNo: Bool { self == .no }
}

public struct PrayerTrackerRecord: Codable, Equatable, Identifiable, Sendable {
    public let day: Date
    public var statuses: [PrayerTrackerPrayer: PrayerTrackerStatus]
    public var jumuahPrayed: PrayerTrackerTriState
    public var mosque: PrayerTrackerTriState
    /// Last-write timestamp used for deterministic local/iCloud conflict resolution.
    public var updatedAt: Date

    public var id: Date { day }
    public var recordedCount: Int { statuses.values.filter(\.isRecorded).count }

    /// Calendar-aware Friday calculation for callers that own the store calendar.
    public func isFriday(using calendar: Calendar) -> Bool {
        calendar.component(.weekday, from: day) == 6
    }

    /// Compatibility convenience. Store-owned decisions use `isFriday(using:)`.
    public var isFriday: Bool { isFriday(using: Calendar.autoupdatingCurrent) }

    public init(day: Date, statuses: [PrayerTrackerPrayer: PrayerTrackerStatus] = [:], jumuahPrayed: PrayerTrackerTriState = .unrecorded, mosque: PrayerTrackerTriState = .unrecorded, updatedAt: Date = Date(), calendar: Calendar = .autoupdatingCurrent) {
        self.day = calendar.startOfDay(for: day)
        self.statuses = Dictionary(uniqueKeysWithValues: PrayerTrackerPrayer.allCases.map { ($0, statuses[$0] ?? .unrecorded) })
        self.jumuahPrayed = jumuahPrayed
        self.mosque = mosque
        self.updatedAt = updatedAt
    }
}

public struct PrayerTrackerStats: Equatable, Sendable {
    public let recorded: Int
    public let onTime: Int
    public let late: Int
    public let notPrayed: Int
    public let jumuahYes: Int
    public let mosqueYes: Int
    public let explicitJumuahNo: Int
    public let explicitMosqueNo: Int
    public let averagePerRecordedDay: Double
}

public struct PrayerTrackerNotificationSnapshot: Equatable, Sendable {
    public let day: Date
    public let prayers: [PrayerTrackerPrayer: PrayerTrackerStatus]
    public init(day: Date, prayers: [PrayerTrackerPrayer: PrayerTrackerStatus]) {
        self.day = day
        self.prayers = prayers
    }
}

public struct PrayerTrackerReminderPreferences: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var afterPrayerDelayMinutes: Int
    public var repeatDelayMinutes: Int
    public var endOfDayHour: Int
    public var endOfDayMinute: Int
    public var soundEnabled: Bool

    public init(enabled: Bool = false, afterPrayerDelayMinutes: Int = 10, repeatDelayMinutes: Int = 30, endOfDayHour: Int = 21, endOfDayMinute: Int = 0, soundEnabled: Bool = true) {
        self.enabled = enabled
        self.afterPrayerDelayMinutes = max(1, afterPrayerDelayMinutes)
        self.repeatDelayMinutes = max(1, repeatDelayMinutes)
        self.endOfDayHour = min(max(0, endOfDayHour), 23)
        self.endOfDayMinute = min(max(0, endOfDayMinute), 59)
        self.soundEnabled = soundEnabled
    }
}

public enum PrayerTrackerStatsPeriod: String, CaseIterable, Sendable {
    case day
    case week
    case month
    case year

    public func dateRange(containing date: Date, calendar: Calendar) -> (start: Date, end: Date) {
        let day = calendar.startOfDay(for: date)
        switch self {
        case .day:
            return (day, day)
        case .week:
            let start = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
            return (start, calendar.date(byAdding: .day, value: 6, to: start) ?? start)
        case .month:
            let components = calendar.dateComponents([.year, .month], from: day)
            let start = calendar.date(from: components) ?? day
            let next = calendar.date(byAdding: .month, value: 1, to: start) ?? start
            return (start, calendar.date(byAdding: .day, value: -1, to: next) ?? start)
        case .year:
            let start = calendar.date(from: calendar.dateComponents([.year], from: day)) ?? day
            let next = calendar.date(byAdding: .year, value: 1, to: start) ?? start
            return (start, calendar.date(byAdding: .day, value: -1, to: next) ?? start)
        }
    }
}

public final class PrayerTrackerStore: ObservableObject {
    public static let localKey = "prayerTracker.records.v1"
    public static let cloudKey = "prayerTracker.records.v1"
    public static let reminderPreferencesKey = "prayerTracker.reminderPreferences.v1"
    public static let cloudSyncEnabledKey = "prayerTracker.cloudSyncEnabled.v1"

    @Published public private(set) var records: [Date: PrayerTrackerRecord]
    @Published public private(set) var reminderPreferences: PrayerTrackerReminderPreferences
    @Published public private(set) var cloudSyncEnabled: Bool
    @Published public private(set) var calendar: Calendar
    private let defaults: UserDefaults
    private var cloudStore: NSUbiquitousKeyValueStore?
    private var cloudObserver: NSObjectProtocol?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    // The date string is the civil day, not a serialized midnight instant. This keeps
    // the same day stable when the store is reopened in a different time zone.
    private struct PersistedRecord: Codable {
        let civilDay: String
        let statuses: [PrayerTrackerPrayer: PrayerTrackerStatus]
        let jumuahPrayed: PrayerTrackerTriState
        let mosque: PrayerTrackerTriState
        let updatedAt: Date
    }

    private struct BackupArchive: Codable {
        let formatVersion: Int
        let appIdentifier: String
        let exportedAt: Date
        let records: [PersistedRecord]
    }

    public enum BackupError: LocalizedError {
        case unsupportedVersion
        case wrongApplication

        public var errorDescription: String? {
            switch self {
            case .unsupportedVersion: return "This tracker backup was created by an unsupported format version."
            case .wrongApplication: return "This file is not a Zakho Prayer tracker backup."
            }
        }
    }

    public static let backupFormatVersion = 1
    private static let backupAppIdentifier = "com.waleedzaxoy.zakhoprayer.tracker"

    public init(defaults: UserDefaults = .standard, calendar: Calendar = .autoupdatingCurrent, enableICloudSync: Bool = false) {
        var localCalendar = calendar
        localCalendar.locale = Locale(identifier: "en_US_POSIX")
        self.calendar = localCalendar
        self.defaults = defaults
        self.cloudStore = nil
        self.cloudObserver = nil
        self.cloudSyncEnabled = enableICloudSync || defaults.bool(forKey: Self.cloudSyncEnabledKey)
        if enableICloudSync { defaults.set(true, forKey: Self.cloudSyncEnabledKey) }
        self.records = [:]
        if let data = defaults.data(forKey: Self.reminderPreferencesKey), let preferences = try? decoder.decode(PrayerTrackerReminderPreferences.self, from: data) {
            self.reminderPreferences = preferences
        } else {
            self.reminderPreferences = PrayerTrackerReminderPreferences()
        }
        self.records = loadLocal()
        if cloudSyncEnabled { attachCloudStore() }
    }

    deinit { detachCloudStore() }

    public func setCloudSyncEnabled(_ enabled: Bool) {
        guard enabled != cloudSyncEnabled else { return }
        cloudSyncEnabled = enabled
        defaults.set(enabled, forKey: Self.cloudSyncEnabledKey)
        if enabled { attachCloudStore() } else { detachCloudStore() }
    }

    /// Changes the lookup calendar without changing any stored civil day.
    public func updateCalendar(timeZone: TimeZone) {
        guard calendar.timeZone != timeZone else { return }
        var next = calendar
        next.timeZone = timeZone
        var migrated: [Date: PrayerTrackerRecord] = [:]
        for record in records.values {
            let components = calendar.dateComponents([.year, .month, .day], from: record.day)
            guard let day = next.date(from: components) else { continue }
            let migratedRecord = PrayerTrackerRecord(
                day: day,
                statuses: record.statuses,
                jumuahPrayed: record.jumuahPrayed,
                mosque: record.mosque,
                updatedAt: record.updatedAt,
                calendar: next
            )
            let key = next.startOfDay(for: day)
            if let existing = migrated[key] {
                migrated[key] = Self.preferredRecord(local: existing, remote: migratedRecord)
            } else {
                migrated[key] = migratedRecord
            }
        }
        calendar = next
        records = migrated
        persist()
    }

    public func record(for day: Date) -> PrayerTrackerRecord {
        let key = calendar.startOfDay(for: day)
        return records[key] ?? PrayerTrackerRecord(day: key, calendar: calendar)
    }

    /// Creates a portable, versioned local backup. The document can be saved in Files,
    /// including iCloud Drive, without requiring an iCloud entitlement in the app.
    public func exportBackupData() throws -> Data {
        let ordered = records.values.sorted { $0.day < $1.day }.map { persisted($0) }
        let archive = BackupArchive(
            formatVersion: Self.backupFormatVersion,
            appIdentifier: Self.backupAppIdentifier,
            exportedAt: Date(),
            records: ordered
        )
        return try encoder.encode(archive)
    }

    /// Merges a backup into local-first history. Newer records win; local records are
    /// never discarded when a backup is older or incomplete.
    @discardableResult
    public func restoreBackup(from data: Data) throws -> Int {
        let archive = try decoder.decode(BackupArchive.self, from: data)
        guard archive.formatVersion == Self.backupFormatVersion else { throw BackupError.unsupportedVersion }
        guard archive.appIdentifier == Self.backupAppIdentifier else { throw BackupError.wrongApplication }

        var merged = records
        var changedCount = 0
        for saved in archive.records {
            guard let incoming = record(from: saved) else { continue }
            let key = calendar.startOfDay(for: incoming.day)
            let winner = merged[key].map { Self.preferredRecord(local: $0, remote: incoming) } ?? incoming
            if merged[key] != winner {
                merged[key] = winner
                changedCount += 1
            }
        }
        if changedCount > 0 {
            records = merged
            persist()
        }
        return changedCount
    }

    public func setStatus(_ status: PrayerTrackerStatus, for prayer: PrayerTrackerPrayer, on day: Date) {
        var record = record(for: day); record.statuses[prayer] = status; save(record)
    }

    /// Commits a complete editor draft in one local/cloud write. A brand-new all-unrecorded
    /// draft remains absent; clearing an existing record leaves a tombstone for sync safety.
    public func saveDay(statuses: [PrayerTrackerPrayer: PrayerTrackerStatus], jumuahPrayed: PrayerTrackerTriState, mosque: PrayerTrackerTriState, on day: Date) {
        let normalizedStatuses = Dictionary(uniqueKeysWithValues: PrayerTrackerPrayer.allCases.map { ($0, statuses[$0] ?? .unrecorded) })
        let isFriday = calendar.component(.weekday, from: day) == 6
        let savedJumuah = isFriday ? jumuahPrayed : .unrecorded
        let savedMosque = isFriday ? mosque : .unrecorded
        let hasRecordedValue = normalizedStatuses.values.contains(where: \.isRecorded) || savedJumuah != .unrecorded || savedMosque != .unrecorded
        let key = calendar.startOfDay(for: day)

        if hasRecordedValue {
            save(PrayerTrackerRecord(day: key, statuses: normalizedStatuses, jumuahPrayed: savedJumuah, mosque: savedMosque, calendar: calendar))
        } else if records[key] != nil {
            removeRecord(for: key)
        }
    }

    public func setJumuahPrayed(_ value: PrayerTrackerTriState, on day: Date) {
        guard calendar.component(.weekday, from: day) == 6 else { return }
        var record = record(for: day); record.jumuahPrayed = value; save(record)
    }

    public func setMosque(_ value: PrayerTrackerTriState, on day: Date) {
        guard calendar.component(.weekday, from: day) == 6 else { return }
        var record = record(for: day); record.mosque = value; save(record)
    }

    /// Leaves a newer soft-unrecorded tombstone so an older cloud record cannot resurrect after deletion.
    public func removeRecord(for day: Date) {
        let tombstone = PrayerTrackerRecord(day: day, updatedAt: Date(), calendar: calendar)
        records[calendar.startOfDay(for: day)] = tombstone
        persist()
    }

    public func stats(from start: Date, through end: Date) -> PrayerTrackerStats {
        let values = records.values.filter { $0.day >= calendar.startOfDay(for: start) && $0.day <= calendar.startOfDay(for: end) }
        let statuses = values.flatMap(\.statuses.values)
        let recordedDays = values.filter { $0.recordedCount > 0 }.count
        return PrayerTrackerStats(recorded: statuses.filter(\.isRecorded).count, onTime: statuses.filter { $0 == .onTime }.count, late: statuses.filter { $0 == .late }.count, notPrayed: statuses.filter { $0 == .notPrayed }.count, jumuahYes: values.filter { $0.jumuahPrayed == .yes }.count, mosqueYes: values.filter { $0.mosque == .yes }.count, explicitJumuahNo: values.filter { $0.jumuahPrayed == .no }.count, explicitMosqueNo: values.filter { $0.mosque == .no }.count, averagePerRecordedDay: recordedDays == 0 ? 0 : Double(statuses.filter(\.isRecorded).count) / Double(recordedDays))
    }

    public func weeklyImprovementGoal(currentWeek: Date, target: Int) -> (current: Int, target: Int, progress: Double) {
        let thisStart = calendar.dateInterval(of: .weekOfYear, for: currentWeek)?.start ?? currentWeek
        let previous = calendar.date(byAdding: .day, value: -7, to: thisStart) ?? thisStart
        let current = stats(from: thisStart, through: calendar.date(byAdding: .day, value: 6, to: thisStart) ?? thisStart).recorded
        let prior = stats(from: previous, through: calendar.date(byAdding: .day, value: 6, to: previous) ?? previous).recorded
        let goal = max(0, target); let improvement = max(0, current - prior)
        return (improvement, goal, goal == 0 ? 1 : min(1, Double(improvement) / Double(goal)))
    }

    public func notificationSnapshot(for day: Date) -> PrayerTrackerNotificationSnapshot {
        let record = record(for: day)
        return PrayerTrackerNotificationSnapshot(day: record.day, prayers: record.statuses)
    }

    public func updateReminderPreferences(_ preferences: PrayerTrackerReminderPreferences) {
        reminderPreferences = preferences
        if let data = try? encoder.encode(preferences) { defaults.set(data, forKey: Self.reminderPreferencesKey) }
    }

    public static func preferredRecord(local: PrayerTrackerRecord, remote: PrayerTrackerRecord) -> PrayerTrackerRecord {
        remote.updatedAt > local.updatedAt ? remote : local
    }

    private func save(_ record: PrayerTrackerRecord) {
        var updated = record; updated.updatedAt = Date()
        records[calendar.startOfDay(for: record.day)] = normalized(updated); persist()
    }

    private func normalized(_ record: PrayerTrackerRecord) -> PrayerTrackerRecord {
        PrayerTrackerRecord(day: record.day, statuses: record.statuses, jumuahPrayed: record.jumuahPrayed, mosque: record.mosque, updatedAt: record.updatedAt, calendar: calendar)
    }

    private func civilDay(for date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private func date(forCivilDay value: String) -> Date? {
        let parts = value.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private func persisted(_ record: PrayerTrackerRecord) -> PersistedRecord {
        PersistedRecord(civilDay: civilDay(for: record.day), statuses: record.statuses, jumuahPrayed: record.jumuahPrayed, mosque: record.mosque, updatedAt: record.updatedAt)
    }

    private func record(from persisted: PersistedRecord) -> PrayerTrackerRecord? {
        guard let day = date(forCivilDay: persisted.civilDay) else { return nil }
        return normalized(PrayerTrackerRecord(day: day, statuses: persisted.statuses, jumuahPrayed: persisted.jumuahPrayed, mosque: persisted.mosque, updatedAt: persisted.updatedAt, calendar: calendar))
    }

    private func decode(_ data: Data?) -> [PrayerTrackerRecord] {
        guard let data, let values = try? decoder.decode([PersistedRecord].self, from: data) else { return [] }
        return values.compactMap { record(from: $0) }
    }

    private func payload() -> Data? { try? encoder.encode(records.values.sorted { $0.day < $1.day }.map { persisted($0) }) }

    private func loadLocal() -> [Date: PrayerTrackerRecord] {
        var result: [Date: PrayerTrackerRecord] = [:]
        for record in decode(defaults.data(forKey: Self.localKey)) {
            let key = calendar.startOfDay(for: record.day)
            if let old = result[key] { result[key] = Self.preferredRecord(local: old, remote: record) } else { result[key] = record }
        }
        return result
    }

    private func persist() {
        guard let data = payload() else { return }
        defaults.set(data, forKey: Self.localKey)
        cloudStore?.set(data, forKey: Self.cloudKey)
    }

    @discardableResult
    private func mergePayload(_ data: Data?) -> Bool {
        var changed = false
        for record in decode(data) {
            let key = calendar.startOfDay(for: record.day)
            if let local = records[key] {
                let winner = Self.preferredRecord(local: local, remote: record)
                if winner != local { records[key] = winner; changed = true }
            } else { records[key] = record; changed = true }
        }
        return changed
    }

    private func attachCloudStore() {
        guard cloudStore == nil else { return }
        let store = NSUbiquitousKeyValueStore.default
        cloudStore = store
        _ = mergePayload(store.data(forKey: Self.cloudKey))
        // Always publish the merged local union: an empty or partial remote must not
        // cause local records to disappear, and newer remote values are retained.
        persist()
        cloudObserver = NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification, object: store, queue: .main) { [weak self] note in
            guard let self else { return }
            let changed = (note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String]) ?? []
            if changed.isEmpty || changed.contains(Self.cloudKey) {
                _ = self.mergePayload(store.data(forKey: Self.cloudKey))
                self.persist()
            }
        }
        store.synchronize()
    }

    private func detachCloudStore() {
        if let cloudObserver { NotificationCenter.default.removeObserver(cloudObserver) }
        cloudObserver = nil; cloudStore = nil
    }
}
