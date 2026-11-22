import Combine
import Foundation
import UserNotifications

private final class PrayerNotificationPresentationDelegate: NSObject, UNUserNotificationCenterDelegate {
    var responseHandler: ((UNNotificationResponse, @escaping () -> Void) -> Void)?

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        responseHandler?(response, completionHandler)
    }
}

enum PrayerReminderMode: String, CaseIterable, Identifiable {
    case off
    case at
    case before
    case after

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return AppLanguage.text(english: "Off", arabic: "متوقف")
        case .at: return AppLanguage.text(english: "At prayer time", arabic: "في وقت الصلاة")
        case .before: return AppLanguage.text(english: "Before prayer", arabic: "قبل الصلاة")
        case .after: return AppLanguage.text(english: "After prayer", arabic: "بعد الصلاة")
        }
    }
}

enum PrayerNotificationSound: String, CaseIterable, Identifiable {
    case system
    case takbir
    case shortAdhan
    case softChime
    case gentleBell
    case doubleTone
    case risingChime
    case dawnChime

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return AppLanguage.text(english: "iPhone default", arabic: "الصوت الافتراضي للآيفون")
        case .takbir: return AppLanguage.text(english: "Long Adhan (29 sec)", arabic: "مقطع أذان أطول (29 ثانية)")
        case .shortAdhan: return AppLanguage.text(english: "Short Adhan", arabic: "أذان قصير")
        case .softChime: return AppLanguage.text(english: "Soft recorded bells", arabic: "أجراس مسجّلة هادئة")
        case .gentleBell: return AppLanguage.text(english: "Recorded chimes", arabic: "رنين أجراس مسجّل")
        case .doubleTone: return AppLanguage.text(english: "Doorbell recording", arabic: "تسجيل جرس الباب")
        case .risingChime: return AppLanguage.text(english: "Hand bells", arabic: "أجراس يدوية")
        case .dawnChime: return AppLanguage.text(english: "School bell", arabic: "جرس المدرسة")
        }
    }

    private var fileName: String? {
        switch self {
        case .system: return nil
        case .takbir: return "Adhan30Sec.wav"
        case .shortAdhan: return "AdhanShort.wav"
        case .softChime: return "SoftChime.wav"
        case .gentleBell: return "GentleBell.wav"
        case .doubleTone: return "DoubleTone.wav"
        case .risingChime: return "RisingChime.wav"
        case .dawnChime: return "DawnChime.wav"
        }
    }

    var notificationSound: UNNotificationSound {
        guard let fileName else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(rawValue: fileName))
    }
}

@MainActor
final class PrayerNotificationManager: ObservableObject {
    static let shared = PrayerNotificationManager()

    static let prayerNames = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]
    static let lookAheadDays = 12
    static let safePendingLimit = 60
    static let identifierPrefix = "zakho.prayer.reminder."

    @Published private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var alertsEnabled = false
    @Published private(set) var soundsEnabled = false
    @Published private(set) var scheduledCount = 0
    @Published private(set) var statusDescription = "Check notification permission in Settings."
    @Published private(set) var isScheduling = false

    private let notificationCenter = UNUserNotificationCenter.current()
    private let prayerService = PrayerService()
    private let delegate = PrayerNotificationPresentationDelegate()
    private let trackerReminderService = PrayerTrackerReminderService.shared
    private var scheduleRevision = 0

    private init() {
        notificationCenter.delegate = delegate
        delegate.responseHandler = { [weak self] response, completionHandler in
            guard let self else {
                completionHandler()
                return
            }
            Task { @MainActor in
                await self.forwardTrackerResponse(response)
                completionHandler()
            }
        }
        Task { await trackerReminderService.registerNotificationActions() }
    }

    /// The tracker store owns the current entry/status. Install a resolver at the
    /// integration boundary so notification actions never invent or persist status.
    func setTrackerResponseResolver(
        _ resolver: @escaping (String) -> (PrayerTrackerReminderEntry, PrayerTrackerReminderStatus)?
    ) {
        trackerResponseResolver = resolver
    }

    func setTrackerResponseHandlers(
        record: @escaping (PrayerTrackerReminderEntry) -> Void,
        navigate: @escaping () -> Void,
        configuration: @escaping () -> PrayerTrackerReminderService.Configuration
    ) {
        trackerRecordHandler = record
        trackerNavigationHandler = navigate
        trackerConfigurationProvider = configuration
    }

    private var trackerResponseResolver: ((String) -> (PrayerTrackerReminderEntry, PrayerTrackerReminderStatus)?)?
    private var trackerRecordHandler: ((PrayerTrackerReminderEntry) -> Void)?
    private var trackerNavigationHandler: (() -> Void)?
    private var trackerConfigurationProvider: (() -> PrayerTrackerReminderService.Configuration)?

    /// Grouped end-of-day notifications carry `entryIDs`; ordinary reminders carry
    /// `entryID`. Keep the two forms in one routing helper so an action cannot silently
    /// lose the grouped entries.
    nonisolated static func trackerEntryIDs(from userInfo: [AnyHashable: Any]) -> [String] {
        if let entryIDs = userInfo["entryIDs"] as? [String] {
            var seen = Set<String>()
            return entryIDs.filter { !$0.isEmpty && seen.insert($0).inserted }
        }
        guard let entryID = userInfo["entryID"] as? String, !entryID.isEmpty else { return [] }
        return [entryID]
    }

    private func forwardTrackerResponse(_ response: UNNotificationResponse) async {
        guard response.notification.request.identifier.hasPrefix(PrayerTrackerReminderService.identifierPrefix) else {
            return
        }
        trackerNavigationHandler?()
        // The action only opens the tracker. Status is user-selected in the tracker;
        // never infer `.onTime` (or any other status) from a notification response.
        let entryIDs = Self.trackerEntryIDs(from: response.notification.request.content.userInfo)
        guard let resolver = trackerResponseResolver else { return }
        let configuration = trackerConfigurationProvider?() ?? .init()
        for entryID in entryIDs {
            guard let (entry, status) = resolver(entryID) else { continue }
            await trackerReminderService.handle(
                response: response,
                entry: entry,
                currentStatus: status,
                configuration: configuration
            )
        }
    }

    var permissionIsDenied: Bool { authorizationStatus == .denied }
    var systemSettingsNeedAttention: Bool {
        switch authorizationStatus {
        case .denied, .provisional:
            return true
        case .authorized:
            return !alertsEnabled || !soundsEnabled
        default:
            return false
        }
    }

    func refreshAuthorizationStatus() async {
        let settings = await notificationCenter.notificationSettings()
        authorizationStatus = settings.authorizationStatus
        alertsEnabled = settings.alertSetting == .enabled
        soundsEnabled = settings.soundSetting == .enabled
        updateStatusDescription()
        await updateScheduledCount()
    }

    func requestAuthorizationIfNeeded() async -> Bool {
        await refreshAuthorizationStatus()
        if authorizationStatus == .notDetermined {
            do {
                _ = try await notificationCenter.requestAuthorization(options: [.alert, .sound])
            } catch {
                statusDescription = "iOS could not request notification permission. Check iPhone Settings."
            }
        }
        await refreshAuthorizationStatus()
        return hasSchedulingAuthorization
    }

    func scheduleTestNotification(after delaySeconds: Int, sound: PrayerNotificationSound) async {
        guard await requestAuthorizationIfNeeded() else { return }

        let allowedDelays = [5, 10, 30, 60, 120]
        let delay = allowedDelays.contains(delaySeconds) ? delaySeconds : 10
        let content = UNMutableNotificationContent()
        content.title = "ZBang"
        content.body = AppLanguage.text(english: "This is a scheduled test notification. Your iPhone can deliver prayer alerts from ZBang.", arabic: "هذا إشعار تجريبي مجدول. يمكن لـiPhone تسليم تنبيهات الصلاة من ZBang.")
        content.threadIdentifier = "prayer-reminders"
        if soundsEnabled && authorizationStatus == .authorized {
            content.sound = sound.notificationSound
        }

        let request = UNNotificationRequest(
            identifier: "zakho.prayer.test.notification",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(delay), repeats: false)
        )
        do {
            try await notificationCenter.add(request)
            let delayText = delay < 60 ? "\(delay) seconds" : "\(delay / 60) minute\(delay == 60 ? "" : "s")"
            if authorizationStatus == .provisional {
                statusDescription = "Test notification scheduled for \(delayText). Provisional permission delivers quietly, without a banner or sound."
            } else if !alertsEnabled {
                statusDescription = "Test notification scheduled for \(delayText), but alerts are disabled in iPhone Settings."
            } else if !soundsEnabled {
                statusDescription = "Test notification scheduled for \(delayText). Sounds are disabled in iPhone Settings."
            } else {
                statusDescription = "Test notification scheduled for \(delayText). You can lock the screen or close the app."
            }
            await updateScheduledCount()
        } catch {
            statusDescription = "Could not send the test notification. Check iPhone notification settings."
        }
    }

    func scheduleAfterSettingsChange() {
        scheduleRevision += 1
        let revision = scheduleRevision
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard let self, revision == self.scheduleRevision else { return }
            await self.refreshScheduleFromStoredPreferences()
        }
    }

    func refreshScheduleIfEnabled() async {
        guard UserDefaults.standard.bool(forKey: "prayer.notifications.enabled") else {
            await refreshAuthorizationStatus()
            await removePrayerRequests()
            updateDisabledStatusDescription()
            return
        }
        await refreshScheduleFromStoredPreferences()
    }

    func refreshScheduleFromStoredPreferences() async {
        scheduleRevision += 1
        let revision = scheduleRevision
        guard UserDefaults.standard.bool(forKey: "prayer.notifications.enabled") else {
            await refreshAuthorizationStatus()
            await removePrayerRequests()
            updateDisabledStatusDescription()
            return
        }

        await refreshAuthorizationStatus()
        guard hasSchedulingAuthorization else {
            await removePrayerRequests()
            updateStatusDescription()
            return
        }

        isScheduling = true
        defer { isScheduling = false }

        let defaults = UserDefaults.standard
        let city = PrayerCityStore.load()
        let method = defaults.object(forKey: "prayer.method") as? Int ?? 3
        let school = defaults.object(forKey: "prayer.school") as? Int ?? 0
        let offsets = Dictionary(uniqueKeysWithValues: Self.prayerNames.map {
            ($0, defaults.integer(forKey: "prayer.offset.\($0)"))
        })

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let startDate = calendar.startOfDay(for: Date())
        statusDescription = "Updating the next \(Self.lookAheadDays) days of \(city.name) prayer reminders…"

        do {
            let days = try await prayerService.fetchCalendar(
                startingAt: startDate,
                dayCount: Self.lookAheadDays,
                city: city,
                method: method,
                school: school
            )
            guard revision == scheduleRevision, isCurrent(city) else { return }

            let plans = makePlans(days: days, offsets: offsets, defaults: defaults, now: Date(), timeZone: city.timeZone)
            let existing = await notificationCenter.pendingNotificationRequests()
            guard revision == scheduleRevision, isCurrent(city) else { return }
            let nonPrayerRequestCount = existing.filter { !$0.identifier.hasPrefix(Self.identifierPrefix) }.count
            let trackerReservation = UserDefaults.standard.bool(forKey: PrayerTrackerReminderService.enabledDefaultsKey)
                ? PrayerTrackerReminderService.reservedSlotCount : 0
            let capacity = max(0, min(Self.safePendingLimit, 64 - nonPrayerRequestCount - trackerReservation))
            let selectedPlans = Array(plans.prefix(capacity))
            let oldPrayerIdentifiers = existing
                .filter { $0.identifier.hasPrefix(Self.identifierPrefix) }
                .map(\.identifier)
            notificationCenter.removePendingNotificationRequests(withIdentifiers: oldPrayerIdentifiers)

            var installedCount = 0
            var failedCount = 0
            var installedIdentifiers: [String] = []
            for plan in selectedPlans {
                guard revision == scheduleRevision, isCurrent(city) else {
                    notificationCenter.removePendingNotificationRequests(withIdentifiers: installedIdentifiers)
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "ZBang"
                content.body = plan.body
                content.threadIdentifier = "prayer-reminders"
                content.userInfo = ["prayer": plan.prayerName]
                if plan.soundEnabled && soundsEnabled && authorizationStatus == .authorized {
                    content.sound = plan.sound.notificationSound
                }
                var components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: plan.fireDate)
                components.timeZone = city.timeZone
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                let request = UNNotificationRequest(identifier: plan.identifier, content: content, trigger: trigger)
                do {
                    try await notificationCenter.add(request)
                    installedCount += 1
                    installedIdentifiers.append(plan.identifier)
                } catch {
                    failedCount += 1
                }
            }

            await updateScheduledCount()
            if failedCount > 0 {
                statusDescription = "Scheduled \(installedCount) of \(selectedPlans.count) reminders. \(failedCount) could not be scheduled; check iPhone notification settings."
            } else if authorizationStatus == .provisional {
                statusDescription = "\(installedCount) reminders scheduled. iOS provisional permission delivers quietly, without a banner or sound."
            } else if !alertsEnabled {
                statusDescription = "\(installedCount) reminders scheduled, but alerts are disabled in iPhone Settings."
            } else if capacity == 0 && !plans.isEmpty {
                statusDescription = "No iOS notification slots are available. Remove other pending alerts in this app and try again."
            } else if installedCount == 0 {
                statusDescription = "No upcoming reminders selected. Choose a reminder for at least one prayer."
            } else {
                statusDescription = "\(installedCount) reminders scheduled for the next \(Self.lookAheadDays) days. iOS Focus, Silent mode and volume may affect delivery."
            }
        } catch {
            guard revision == scheduleRevision, isCurrent(city) else { return }
            statusDescription = "Could not refresh prayer reminders. Existing scheduled alerts are kept; open the app while online to retry."
            await updateScheduledCount()
        }
    }

    private var hasSchedulingAuthorization: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional || authorizationStatus == .ephemeral
    }

    private func makePlans(days: [PrayerDay], offsets: [String: Int], defaults: UserDefaults, now: Date, timeZone: TimeZone) -> [ReminderPlan] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var plans: [ReminderPlan] = []

        for day in days.sorted(by: { $0.date < $1.date }) {
            for prayer in day.prayers {
                let baseKey = "prayer.reminder.\(prayer.name)"
                let rawMode = defaults.string(forKey: "\(baseKey).mode") ?? PrayerReminderMode.at.rawValue
                guard let mode = PrayerReminderMode(rawValue: rawMode), mode != .off else { continue }
                let storedMinutes = defaults.object(forKey: "\(baseKey).minutes") as? Int ?? 10
                let minutes = [5, 10, 15, 30].contains(storedMinutes) ? storedMinutes : 10
                let soundEnabled = defaults.object(forKey: "\(baseKey).sound") as? Bool ?? true
                let rawSoundName = defaults.string(forKey: "\(baseKey).soundName") ?? PrayerNotificationSound.system.rawValue
                let selectedSound = PrayerNotificationSound(rawValue: rawSoundName) ?? .system
                let parts = prayer.time.split(separator: ":")
                guard parts.count == 2,
                      let hour = Int(parts[0]), let minute = Int(parts[1]),
                      var prayerDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day.date) else {
                    continue
                }
                prayerDate = calendar.date(byAdding: .minute, value: offsets[prayer.name] ?? 0, to: prayerDate) ?? prayerDate

                let relativeOffset: Int
                switch mode {
                case .off: continue
                case .at: relativeOffset = 0
                case .before: relativeOffset = -minutes
                case .after: relativeOffset = minutes
                }
                guard let fireDate = calendar.date(byAdding: .minute, value: relativeOffset, to: prayerDate),
                      fireDate.timeIntervalSince(now) > 5 else {
                    continue
                }

                plans.append(ReminderPlan(
                    prayerName: prayer.name,
                    prayerDate: prayerDate,
                    fireDate: fireDate,
                    mode: mode,
                    minutes: minutes,
                    soundEnabled: soundEnabled,
                    sound: selectedSound,
                    timeZone: timeZone
                ))
            }
        }
        return plans.sorted { $0.fireDate < $1.fireDate }
    }

    private func isCurrent(_ city: PrayerCity) -> Bool {
        let current = PrayerCityStore.load()
        return current.id == city.id && current.timeZoneIdentifier == city.timeZoneIdentifier
    }

    private func updateScheduledCount() async {
        let requests = await notificationCenter.pendingNotificationRequests()
        scheduledCount = requests.filter { $0.identifier.hasPrefix(Self.identifierPrefix) }.count
    }

    private func removePrayerRequests() async {
        scheduleRevision += 1
        let requests = await notificationCenter.pendingNotificationRequests()
        let identifiers = requests.filter { $0.identifier.hasPrefix(Self.identifierPrefix) }.map(\.identifier)
        notificationCenter.removePendingNotificationRequests(withIdentifiers: identifiers)
        scheduledCount = 0
    }

    private func updateDisabledStatusDescription() {
        switch authorizationStatus {
        case .notDetermined:
            statusDescription = "iOS will ask for permission when you enable prayer reminders."
        case .denied:
            statusDescription = "Notifications are off in iPhone Settings. Reminders are paused until you allow them."
        case .provisional:
            statusDescription = "Prayer reminders are off. iOS provisional permission delivers quietly when enabled."
        default:
            statusDescription = "Prayer reminders are off. Choose your preferences, then enable them when ready."
        }
    }

    private func updateStatusDescription() {
        switch authorizationStatus {
        case .notDetermined:
            statusDescription = "iOS will ask for permission when you enable prayer reminders."
        case .denied:
            statusDescription = "Notifications are off in iPhone Settings. Reminders are paused until you allow them."
        case .authorized:
            if !alertsEnabled {
                statusDescription = "Alerts are disabled in iPhone Settings. Reminders may only appear in Notification Center."
            } else if !soundsEnabled {
                statusDescription = "Alerts are allowed, but sounds are disabled in iPhone Settings."
            } else {
                statusDescription = "Notifications are allowed. iPhone Focus, Silent mode, and volume can still affect delivery."
            }
        case .provisional:
            statusDescription = "iOS provisional permission delivers quietly, without banners or sounds."
        case .ephemeral:
            statusDescription = "Temporary notification permission is active."
        @unknown default:
            statusDescription = "Check notification permission in iPhone Settings."
        }
    }
}

private struct ReminderPlan {
    let prayerName: String
    let prayerDate: Date
    let fireDate: Date
    let mode: PrayerReminderMode
    let minutes: Int
    let soundEnabled: Bool
    let sound: PrayerNotificationSound
    let timeZone: TimeZone

    var identifier: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = calendar.dateComponents([.year, .month, .day], from: prayerDate)
        return "\(PrayerNotificationManager.identifierPrefix)\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)-\(prayerName.lowercased())"
    }

    var body: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AppLanguage.identifier)
        formatter.timeZone = timeZone
        formatter.dateFormat = UserDefaults.standard.object(forKey: "prayer.24Hour") as? Bool == false ? "h:mm a" : "HH:mm"
        let time = formatter.string(from: prayerDate)
        let displayedPrayerName = AppLanguage.prayerName(prayerName)
        switch mode {
        case .off: return ""
        case .at: return AppLanguage.text(english: "It is time for \(prayerName) · \(time)", arabic: "حان وقت صلاة \(displayedPrayerName) · \(time)")
        case .before: return AppLanguage.text(english: "\(prayerName) is in \(minutes) minutes · \(time)", arabic: "تبقّى \(minutes) دقيقة على صلاة \(displayedPrayerName) · \(time)")
        case .after: return AppLanguage.text(english: "\(prayerName) was \(minutes) minutes ago · \(time)", arabic: "مرّت \(minutes) دقيقة على صلاة \(displayedPrayerName) · \(time)")
        }
    }
}
