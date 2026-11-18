import WidgetKit

enum WidgetTimelineReloader {
    static let nextPrayerKind = "ZakhoPrayerWidget"
    static let scheduleKind = "ZakhoPrayerScheduleWidget"
    static let countdownKind = "ZakhoPrayerCountdownWidget"
    static let prayerWidgetKinds = [nextPrayerKind, scheduleKind, countdownKind]

    static func reloadAll() {
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func reloadPrayerTimelines() {
        for kind in prayerWidgetKinds {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
    }
}
