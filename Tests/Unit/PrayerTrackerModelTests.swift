import XCTest
@testable import ZakhoPrayer

final class PrayerTrackerModelTests: XCTestCase {
    private var defaults: UserDefaults!
    private var calendar: Calendar!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        suiteName = "PrayerTrackerModelTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testAllFiveStatusesPersistAndRecordedCountExcludesUnrecorded() {
        let day = date(2026, 1, 1)
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        store.setStatus(.onTime, for: .fajr, on: day)
        store.setStatus(.late, for: .dhuhr, on: day)
        store.setStatus(.notPrayed, for: .asr, on: day)
        XCTAssertEqual(store.record(for: day).recordedCount, 3)
        let reloaded = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        XCTAssertEqual(reloaded.record(for: day).statuses[.fajr], .onTime)
        XCTAssertEqual(reloaded.record(for: day).statuses[.dhuhr], .late)
        XCTAssertEqual(reloaded.record(for: day).statuses[.asr], .notPrayed)
        XCTAssertEqual(reloaded.record(for: day).statuses[.maghrib], .unrecorded)
    }

    func testBatchSaveKeepsUntouchedPrayersUnrecordedAndClearsSavedHistory() {
        let day = date(2026, 1, 6)
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        store.saveDay(statuses: [:], jumuahPrayed: .unrecorded, mosque: .unrecorded, on: day)
        XCTAssertTrue(store.records.isEmpty, "Saving an untouched day must not create a false missed record.")

        store.saveDay(statuses: [.fajr: .onTime], jumuahPrayed: .unrecorded, mosque: .unrecorded, on: day)
        XCTAssertEqual(store.record(for: day).statuses[.fajr], .onTime)
        XCTAssertEqual(store.record(for: day).statuses[.dhuhr], .unrecorded)
        XCTAssertEqual(store.record(for: day).recordedCount, 1)

        store.saveDay(statuses: [:], jumuahPrayed: .unrecorded, mosque: .unrecorded, on: day)
        XCTAssertEqual(store.record(for: day).recordedCount, 0)
        XCTAssertEqual(store.stats(from: day, through: day).notPrayed, 0)
        let reloaded = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        XCTAssertEqual(reloaded.record(for: day).statuses[.fajr], .unrecorded)
    }

    func testYearStatisticsRangeCoversLeapYearAndStopsAtYearBoundary() {
        let range = PrayerTrackerStatsPeriod.year.dateRange(containing: date(2024, 2, 29), calendar: calendar)
        XCTAssertEqual(range.start, date(2024, 1, 1))
        XCTAssertEqual(range.end, date(2024, 12, 31))
        XCTAssertEqual(calendar.dateComponents([.day], from: range.start, to: range.end).day, 365)
    }

    func testFridayFieldsRejectNonFridayAndCountOnlyExplicitNo() {
        let friday = date(2026, 1, 2)
        let saturday = date(2026, 1, 3)
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        store.setJumuahPrayed(.no, on: friday)
        store.setMosque(.unrecorded, on: friday)
        store.setJumuahPrayed(.yes, on: saturday)
        let stats = store.stats(from: friday, through: saturday)
        XCTAssertEqual(store.record(for: saturday).jumuahPrayed, .unrecorded)
        XCTAssertEqual(stats.explicitJumuahNo, 1)
        XCTAssertEqual(stats.jumuahYes, 0)
    }

    func testRecordUsesProvidedCalendarForCivilDayAndFriday() {
        var baghdad = Calendar(identifier: .gregorian)
        baghdad.timeZone = TimeZone(identifier: "Asia/Baghdad")!
        let instant = Date(timeIntervalSince1970: 1767310200) // 2026-01-02 00:30 in Baghdad, still Jan 1 UTC.
        let record = PrayerTrackerRecord(day: instant, calendar: baghdad)
        XCTAssertEqual(record.day, baghdad.startOfDay(for: instant))
        XCTAssertTrue(record.isFriday(using: baghdad))
    }

    func testCivilDatePersistsFromBaghdadAndReloadsAsSameDateInLosAngeles() {
        var baghdad = Calendar(identifier: .gregorian)
        baghdad.timeZone = TimeZone(identifier: "Asia/Baghdad")!
        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let baghdadDay = baghdad.date(from: DateComponents(year: 2026, month: 1, day: 2))!

        let first = PrayerTrackerStore(defaults: defaults, calendar: baghdad)
        first.setStatus(.onTime, for: .fajr, on: baghdadDay)

        let reloaded = PrayerTrackerStore(defaults: defaults, calendar: losAngeles)
        let losAngelesDay = losAngeles.date(from: DateComponents(year: 2026, month: 1, day: 2))!
        XCTAssertEqual(reloaded.record(for: losAngelesDay).statuses[.fajr], .onTime)
        XCTAssertEqual(losAngeles.dateComponents([.year, .month, .day], from: reloaded.record(for: losAngelesDay).day), DateComponents(year: 2026, month: 1, day: 2))
    }

    func testCivilDatePersistsBackFromLosAngelesToBaghdadWithState() {
        var baghdad = Calendar(identifier: .gregorian)
        baghdad.timeZone = TimeZone(identifier: "Asia/Baghdad")!
        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let losAngelesDay = losAngeles.date(from: DateComponents(year: 2026, month: 7, day: 15))!

        let first = PrayerTrackerStore(defaults: defaults, calendar: losAngeles)
        first.setStatus(.late, for: .isha, on: losAngelesDay)

        let reloaded = PrayerTrackerStore(defaults: defaults, calendar: baghdad)
        let baghdadDay = baghdad.date(from: DateComponents(year: 2026, month: 7, day: 15))!
        XCTAssertEqual(reloaded.record(for: baghdadDay).statuses[.isha], .late)
        XCTAssertEqual(baghdad.dateComponents([.year, .month, .day], from: reloaded.record(for: baghdadDay).day), DateComponents(year: 2026, month: 7, day: 15))
    }

    func testDuplicateCivilDatesInPersistedPayloadDoNotCrashAndNewestWins() throws {
        struct PersistedRecordFixture: Codable {
            let civilDay: String
            let statuses: [PrayerTrackerPrayer: PrayerTrackerStatus]
            let jumuahPrayed: PrayerTrackerTriState
            let mosque: PrayerTrackerTriState
            let updatedAt: Date
        }
        let payload = [
            PersistedRecordFixture(civilDay: "2026-03-04", statuses: [.fajr: .late], jumuahPrayed: .unrecorded, mosque: .unrecorded, updatedAt: Date(timeIntervalSince1970: 10)),
            PersistedRecordFixture(civilDay: "2026-03-04", statuses: [.fajr: .onTime], jumuahPrayed: .unrecorded, mosque: .unrecorded, updatedAt: Date(timeIntervalSince1970: 20))
        ]
        defaults.set(try JSONEncoder().encode(payload), forKey: PrayerTrackerStore.localKey)
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        XCTAssertEqual(store.record(for: date(2026, 3, 4)).statuses[.fajr], .onTime)
    }

    func testRemovingRecordLeavesUnrecordedTombstoneAndNoFalseMiss() {
        let day = date(2026, 1, 4)
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        store.setStatus(.onTime, for: .fajr, on: day)
        store.removeRecord(for: day)
        XCTAssertEqual(store.record(for: day).recordedCount, 0)
        XCTAssertEqual(store.stats(from: day, through: day).recorded, 0)
        let reloaded = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        XCTAssertEqual(reloaded.record(for: day).statuses[.fajr], .unrecorded)
    }

    func testCloudSyncTogglePersistsAndDoesNotDiscardLocalRecords() {
        let day = date(2026, 1, 5)
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        store.setStatus(.late, for: .isha, on: day)
        store.setCloudSyncEnabled(true)
        XCTAssertTrue(store.cloudSyncEnabled)
        store.setCloudSyncEnabled(false)
        XCTAssertFalse(store.cloudSyncEnabled)
        let reloaded = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        XCTAssertFalse(reloaded.cloudSyncEnabled)
        XCTAssertEqual(reloaded.record(for: day).statuses[.isha], .late)
    }

    func testNewerRecordWinsWhenMergingCloudPayload() throws {
        let day = date(2026, 2, 1)
        let old = PrayerTrackerRecord(day: day, statuses: [.fajr: .late], updatedAt: Date(timeIntervalSince1970: 10))
        let new = PrayerTrackerRecord(day: day, statuses: [.fajr: .onTime], updatedAt: Date(timeIntervalSince1970: 20))
        XCTAssertEqual(PrayerTrackerStore.preferredRecord(local: old, remote: new), new)
        XCTAssertEqual(PrayerTrackerStore.preferredRecord(local: new, remote: old), new)
        XCTAssertNoThrow(try JSONEncoder().encode([old, new]))
    }

    func testBackupExportAndRestoreMergeWithoutReplacingNewerLocalHistory() throws {
        struct PersistedRecordFixture: Codable {
            let civilDay: String
            let statuses: [PrayerTrackerPrayer: PrayerTrackerStatus]
            let jumuahPrayed: PrayerTrackerTriState
            let mosque: PrayerTrackerTriState
            let updatedAt: Date
        }

        let source = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        source.setStatus(.onTime, for: .fajr, on: date(2026, 1, 1))
        source.saveDay(
            statuses: [.fajr: .late, .dhuhr: .notPrayed],
            jumuahPrayed: .yes,
            mosque: .yes,
            on: date(2026, 1, 2)
        )
        let backup = try source.exportBackupData()

        let targetSuite = "PrayerTrackerBackupRestoreTests.\(UUID().uuidString)"
        let targetDefaults = UserDefaults(suiteName: targetSuite)!
        defer { targetDefaults.removePersistentDomain(forName: targetSuite) }
        let localPayload = [
            PersistedRecordFixture(
                civilDay: "2026-01-01",
                statuses: [.fajr: .late],
                jumuahPrayed: .unrecorded,
                mosque: .unrecorded,
                updatedAt: Date(timeIntervalSince1970: 2_000_000_000)
            ),
            PersistedRecordFixture(
                civilDay: "2026-01-03",
                statuses: [.fajr: .onTime],
                jumuahPrayed: .unrecorded,
                mosque: .unrecorded,
                updatedAt: Date(timeIntervalSince1970: 2_000_000_000)
            )
        ]
        targetDefaults.set(try JSONEncoder().encode(localPayload), forKey: PrayerTrackerStore.localKey)
        let target = PrayerTrackerStore(defaults: targetDefaults, calendar: calendar)

        XCTAssertEqual(try target.restoreBackup(from: backup), 1)
        XCTAssertEqual(target.record(for: date(2026, 1, 1)).statuses[.fajr], .late, "A newer local record must win over the backup.")
        XCTAssertEqual(target.record(for: date(2026, 1, 2)).statuses[.fajr], .late)
        XCTAssertEqual(target.record(for: date(2026, 1, 2)).statuses[.dhuhr], .notPrayed)
        XCTAssertEqual(target.record(for: date(2026, 1, 2)).jumuahPrayed, .yes)
        XCTAssertEqual(target.record(for: date(2026, 1, 2)).mosque, .yes)
        XCTAssertEqual(target.record(for: date(2026, 1, 3)).statuses[.fajr], .onTime, "Local-only days must remain after restore.")
    }

    func testWeeklyGoalMeasuresImprovementOnly() {
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        let week = date(2026, 1, 5)
        store.setStatus(.onTime, for: .fajr, on: week)
        store.setStatus(.onTime, for: .dhuhr, on: week)
        let result = store.weeklyImprovementGoal(currentWeek: week, target: 3)
        XCTAssertEqual(result.current, 2)
        XCTAssertEqual(result.target, 3)
    }

    func testReminderPreferencesPersistAndClamp() {
        let store = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        store.updateReminderPreferences(.init(enabled: true, afterPrayerDelayMinutes: 0, repeatDelayMinutes: -4, endOfDayHour: 99, endOfDayMinute: -1))
        let reloaded = PrayerTrackerStore(defaults: defaults, calendar: calendar)
        XCTAssertEqual(reloaded.reminderPreferences, .init(enabled: true, afterPrayerDelayMinutes: 1, repeatDelayMinutes: 1, endOfDayHour: 23, endOfDayMinute: 0))
    }

    func testTrackerNotificationRoutingAcceptsGroupedAndSingleEntryIDs() {
        let first = "city|Fajr|1"
        let second = "city|Dhuhr|2"
        XCTAssertEqual(
            PrayerNotificationManager.trackerEntryIDs(from: ["entryIDs": [first, second, first]]),
            [first, second]
        )
        XCTAssertEqual(
            PrayerNotificationManager.trackerEntryIDs(from: ["entryID": first]),
            [first]
        )
        XCTAssertEqual(PrayerNotificationManager.trackerEntryIDs(from: [:]), [])
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
}
