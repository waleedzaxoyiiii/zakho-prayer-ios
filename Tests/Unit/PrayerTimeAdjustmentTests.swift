import XCTest
@testable import ZakhoPrayer

final class PrayerTimeAdjustmentTests: XCTestCase {
    private let widgetDefaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)!

    func testOffsetAppliesPositiveNegativeAndDayBoundaryChanges() {
        XCTAssertEqual(SharedPrayerSnapshotStore.adjustedTime("05:19", by: 5), "05:24")
        XCTAssertEqual(SharedPrayerSnapshotStore.adjustedTime("12:00", by: -7), "11:53")
        XCTAssertEqual(SharedPrayerSnapshotStore.adjustedTime("00:10", by: -30), "23:40")
        XCTAssertEqual(SharedPrayerSnapshotStore.adjustedTime("23:50", by: 30), "00:20")
        XCTAssertEqual(SharedPrayerSnapshotStore.adjustedTime("05:19", by: 0), "05:19")
    }

    func testSnapshotAppliesEachPrayerOffsetFromItsRawTime() {
        let snapshot = SharedPrayerSnapshot(
            dayKey: "2026-11-18",
            calculationMethod: 3,
            asrSchool: 0,
            prayers: [
                .init(name: "Fajr", rawTime: "05:19"),
                .init(name: "Dhuhr", rawTime: "11:42"),
                .init(name: "Asr", rawTime: "14:36")
            ]
        )

        let adjusted = SharedPrayerSnapshotStore.prayers(
            from: snapshot,
            offsets: ["Fajr": 5, "Asr": -3]
        )

        XCTAssertEqual(adjusted.map(\.rawTime), ["05:24", "11:42", "14:33"])
        XCTAssertEqual(snapshot.prayers.map(\.rawTime), ["05:19", "11:42", "14:36"], "Offsets must always be applied to raw cached values, never cumulatively.")
    }

    func testInvalidTimeIsRejected() {
        XCTAssertNil(SharedPrayerSnapshotStore.adjustedTime("25:00", by: 1))
        XCTAssertNil(SharedPrayerSnapshotStore.adjustedTime("12:60", by: 1))
        XCTAssertNil(SharedPrayerSnapshotStore.adjustedTime("invalid", by: 1))
    }

    func testWidgetPrayerSettingsPreserveManualOffsets() {
        let key = "widget.prayer.settings.v1"
        let previousValue = widgetDefaults.data(forKey: key)
        defer {
            if let previousValue {
                widgetDefaults.set(previousValue, forKey: key)
            } else {
                widgetDefaults.removeObject(forKey: key)
            }
        }

        let settings = SharedWidgetPrayerSettings(
            calculationMethod: 3,
            asrSchool: 0,
            uses24HourClock: false,
            offsetMinutes: ["Fajr": 5, "Maghrib": -2]
        )

        XCTAssertTrue(SharedWidgetPrayerSettingsStore.save(settings))
        XCTAssertEqual(SharedWidgetPrayerSettingsStore.load(), settings)
    }

    func testPrayerTimelineRefreshTargetsEveryPrayerWidgetKind() {
        XCTAssertEqual(Set(WidgetTimelineReloader.prayerWidgetKinds), [
            "ZakhoPrayerWidget",
            "ZakhoPrayerScheduleWidget",
            "ZakhoPrayerCountdownWidget"
        ])
    }
}
