import Foundation
import SwiftUI
import UIKit
import WidgetKit

struct SettingsView: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @EnvironmentObject private var notificationManager: PrayerNotificationManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage("app.language") private var appLanguage = "en"
    @AppStorage("widget.lock-screen.circular-layout", store: UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)) private var widgetCircularPrayerLayout = "progress"
    @AppStorage("widget.lock-screen.rectangular-layout", store: UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)) private var widgetRectangularPrayerLayout = "next"
    @AppStorage("prayer.method") private var calculationMethod = 3
    @AppStorage("prayer.school") private var asrSchool = 0
    @AppStorage("prayer.24Hour") private var uses24HourClock = true
    @AppStorage("scene.animation") private var sceneAnimationEnabled = true
    @AppStorage("prayer.notifications.enabled") private var remindersEnabled = false
    @AppStorage("prayer.testNotificationDelaySeconds") private var testNotificationDelaySeconds = 10
    @AppStorage("prayer.offset.Fajr") private var fajrOffset = 0
    @AppStorage("prayer.offset.Dhuhr") private var dhuhrOffset = 0
    @AppStorage("prayer.offset.Asr") private var asrOffset = 0
    @AppStorage("prayer.offset.Maghrib") private var maghribOffset = 0
    @AppStorage("prayer.offset.Isha") private var ishaOffset = 0

    @State private var isApplying = false
    @State private var isShowingWeatherDetails = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Language") {
                    Picker("App language", selection: $appLanguage) {
                        Text("English").tag("en").accessibilityIdentifier("language-option-en")
                        Text("العربية").tag("ar").accessibilityIdentifier("language-option-ar")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("app-language-picker")
                }

                prayerNotificationsSection

                Section("Prayer calculations") {
                    Picker("Calculation method", selection: $calculationMethod) {
                        Text("Muslim World League").tag(3)
                        Text("Egyptian General Authority").tag(5)
                        Text("Umm Al-Qura, Makkah").tag(4)
                        Text("University of Islamic Sciences, Karachi").tag(1)
                        Text("ISNA").tag(2)
                    }
                    .tint(Color(red: 0.95, green: 0.72, blue: 0.45))

                    Picker("Asr calculation", selection: $asrSchool) {
                        Text("Shafi'i").tag(0)
                        Text("Hanafi").tag(1)
                    }
                    .tint(Color(red: 0.95, green: 0.72, blue: 0.45))

                    Toggle("Use 24-hour clock", isOn: $uses24HourClock)
                        .tint(Color(red: 0.82, green: 0.62, blue: 0.39))
                        .accessibilityIdentifier("clock-format-toggle")
                        .onChange(of: uses24HourClock) { value in
                            viewModel.setClockFormat(value)
                        }
                }

                Section {
                    Toggle("Animate bridge and weather layers", isOn: $sceneAnimationEnabled)
                        .tint(Color(red: 0.82, green: 0.62, blue: 0.39))
                    Text("The Dalal Bridge scene follows Zakho's current local time and the current weather returned by Open-Meteo—not the next prayer. Clear skies can show the sun, clouds drift only when reported, and rain or lightning appears only for matching current conditions. iOS Reduce Motion is respected.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        isShowingWeatherDetails = true
                    } label: {
                        Label("Weather source and accuracy", systemImage: "info.circle")
                    }
                } header: {
                    Text("Appearance")
                }

                Section {
                    DisclosureGroup("Adjust prayer times") {
                        offsetStepper("Fajr", value: $fajrOffset)
                        offsetStepper("Dhuhr", value: $dhuhrOffset)
                        offsetStepper("Asr", value: $asrOffset)
                        offsetStepper("Maghrib", value: $maghribOffset)
                        offsetStepper("Isha", value: $ishaOffset)

                        Button("Reset all adjustments") {
                            fajrOffset = 0
                            dhuhrOffset = 0
                            asrOffset = 0
                            maghribOffset = 0
                            ishaOffset = 0
                        }
                        .font(.footnote.weight(.semibold))
                        .tint(.orange)
                        .padding(.top, 4)
                    }
                    Text("Offsets are applied to the displayed times, countdown and prayer reminders. Confirm your calculation method and local timetable before relying on reminders.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Fine tuning")
                }

                Section("Widgets") {
                    Label("Prayer widgets: Next, Schedule, and Countdown", systemImage: "square.grid.2x2")
                    Label("Home Screen: choose a layout in small, medium, or large", systemImage: "rectangle.grid.2x2")
                    Label("Weather widget includes an hourly forecast", systemImage: "cloud.sun.fill")
                    Label("Lock Screen: inline, circular, and rectangular layouts", systemImage: "lock.square")
                    Picker("Next Prayer — circular", selection: $widgetCircularPrayerLayout) {
                        Text("Progress ring").tag("progress")
                        Text("Prayer time").tag("time")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("widget-circular-layout-picker")

                    Picker("Next Prayer — rectangular", selection: $widgetRectangularPrayerLayout) {
                        Text("Next prayer").tag("next")
                        Text("Prayer schedule").tag("schedule")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("widget-rectangular-layout-picker")

                    Text("Open the app once to load data. Add Zakho Prayer — Next, Zakho Prayer Schedule, Zakho Prayer Countdown, or Zakho Weather from the widget gallery. iOS may defer refreshes; widgets keep the last successful weather reading and its original time if offline.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Data and privacy") {
                    Text("Prayer times are calculated by AlAdhan for Zakho (37.1445, 42.6856) using the selected method and Asr school; they are not presented as an official local timetable. Weather is an Open-Meteo model-based Local Weather Estimate for Zakho (37.14871, 42.68591), not a direct station reading. Both use Asia/Baghdad time (UTC+3), labelled as Zakho local time in the app. Prayer reminder preferences and scheduled alerts stay on this iPhone and are not sent to a notification server. The app and widgets share weather through App Group group.com.waleedzaxoy.zakhoprayer; the signing profile must enable this group. A live Qibla compass is optional: only when you press Enable live compass does iOS ask for while-using location to calibrate true north. The app does not store or upload that location.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link("AlAdhan prayer-times API", destination: URL(string: "https://aladhan.com/prayer-times-api")!)
                        .font(.footnote)
                    Link("AlAdhan calculation methods", destination: URL(string: "https://aladhan.com/calculation-methods")!)
                        .font(.footnote)
                    Link("Apple: notification permission", destination: URL(string: "https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications")!)
                        .font(.footnote)
                    Link("Open-Meteo Forecast API and weather codes", destination: URL(string: "https://open-meteo.com/en/docs")!)
                        .font(.footnote)
                    Link("Kurdistan Region meteorology authority", destination: URL(string: "https://gov.krd/motac-en/contact/")!)
                        .font(.footnote)
                    Link("Iraq agrometeorological station list", destination: URL(string: "https://www.agromet.gov.iq/eng/station_list.php")!)
                        .font(.footnote)
                    Link("Zakho WMO station archive (40605)", destination: URL(string: "https://meteomanz.com/sy1?l=1&ind=40605")!)
                        .font(.footnote)
                    Link("METAR observation API documentation", destination: URL(string: "https://aviationweather.gov/data/api/")!)
                        .font(.footnote)
                    Link("Dalal Bridge image credit", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Delal_Bridge_in_Zakho_(201).jpg")!)
                        .font(.footnote)
                }

                Section {
                    Button {
                        Task {
                            isApplying = true
                            await viewModel.refresh()
                            await notificationManager.refreshScheduleIfEnabled()
                            WidgetCenter.shared.reloadAllTimelines()
                            isApplying = false
                            dismiss()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isApplying {
                                ProgressView().tint(.white)
                            } else {
                                Text("Apply settings and refresh")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isApplying)
                    .listRowBackground(Color(red: 0.55, green: 0.36, blue: 0.23))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.035, green: 0.06, blue: 0.10))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .tint(Color(red: 1.0, green: 0.82, blue: 0.59))
                        .accessibilityIdentifier("settings-done")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.06, blue: 0.10).ignoresSafeArea())
        .sheet(isPresented: $isShowingWeatherDetails) {
            WeatherSourceDetails(weather: viewModel.weather)
        }
        .task {
            UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)?.set(appLanguage, forKey: AppLanguage.preferenceKey)
            await notificationManager.refreshAuthorizationStatus()
            await notificationManager.refreshScheduleIfEnabled()
        }
        .onChange(of: appLanguage) { language in
            UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)?.set(language, forKey: AppLanguage.preferenceKey)
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onChange(of: widgetCircularPrayerLayout) { _ in
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onChange(of: widgetRectangularPrayerLayout) { _ in
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private var prayerNotificationsSection: some View {
        Section {
            Toggle("Enable prayer notifications", isOn: $remindersEnabled)
                .tint(Color(red: 0.82, green: 0.62, blue: 0.39))
                .accessibilityIdentifier("prayer-notifications-toggle")
                .onChange(of: remindersEnabled) { enabled in
                    Task {
                        if enabled {
                            let allowed = await notificationManager.requestAuthorizationIfNeeded()
                            if allowed {
                                await notificationManager.refreshScheduleFromStoredPreferences()
                            } else {
                                remindersEnabled = false
                                await notificationManager.refreshAuthorizationStatus()
                            }
                        } else {
                            await notificationManager.refreshScheduleFromStoredPreferences()
                        }
                    }
                }

            Label {
                Text(AppLanguage.localizedDynamic(notificationManager.statusDescription))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("notification-permission-status")
            } icon: {
                Image(systemName: statusSymbol)
                    .foregroundStyle(statusColor)
            }

            Button {
                Task { await notificationManager.scheduleTestNotification(after: testNotificationDelaySeconds) }
            } label: {
                Label("Schedule test notification", systemImage: "bell.badge")
            }
            .accessibilityIdentifier("schedule-test-notification")

            Picker("Test alert delay", selection: $testNotificationDelaySeconds) {
                Text("5 seconds").tag(5)
                Text("10 seconds").tag(10)
                Text("30 seconds").tag(30)
                Text("1 minute").tag(60)
                Text("2 minutes").tag(120)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("test-notification-delay")

            Text("The default is 10 seconds. After scheduling, you can lock the screen or close the app; iOS delivers this one-shot alert independently of the prayer schedule.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if notificationManager.permissionIsDenied || notificationManager.systemSettingsNeedAttention {
                Button {
                    openNotificationSettings()
                } label: {
                    Label("Open iPhone notification settings", systemImage: "arrow.up.forward.app")
                }
                .accessibilityIdentifier("open-ios-notification-settings")
            }

            if remindersEnabled {
                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.clock")
                        .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.59))
                    Text("\(notificationManager.scheduledCount) upcoming reminders queued")
                        .font(.footnote.weight(.medium))
                        .accessibilityIdentifier("scheduled-reminder-count")
                }
            }

            Menu {
                Button("All at prayer time") { applyReminderPreset(.at) }
                Button("All 10 minutes before") { applyReminderPreset(.before) }
                Button("All 10 minutes after") { applyReminderPreset(.after) }
                Button("Turn all prayer reminders off") { applyReminderPreset(.off) }
            } label: {
                Label("Quick setup for all prayers", systemImage: "slider.horizontal.3")
            }

            ForEach(PrayerNotificationManager.prayerNames, id: \.self) { prayerName in
                PrayerReminderPreferenceRow(prayerName: prayerName)
            }
        } header: {
            Label("Prayer notifications", systemImage: "bell.badge")
        } footer: {
            Text("Choose one reminder for each prayer: at the time, before, or after. Up to 12 upcoming days are queued locally on this iPhone; open the app while online at least every 12 days to extend the queue. The default iPhone notification sound is optional; this app cannot override Silent mode, Focus, Scheduled Summary, notification settings, or the iPhone volume.")
        }
    }

    private var statusSymbol: String {
        if notificationManager.permissionIsDenied { return "bell.slash.fill" }
        if notificationManager.authorizationStatus == .provisional { return "bell.badge" }
        if notificationManager.authorizationStatus == .authorized { return "bell.badge.fill" }
        return "bell"
    }

    private var statusColor: Color {
        if notificationManager.permissionIsDenied { return .orange }
        if notificationManager.authorizationStatus == .authorized { return Color(red: 0.55, green: 0.84, blue: 0.64) }
        return Color(red: 1.0, green: 0.82, blue: 0.59)
    }

    private func applyReminderPreset(_ mode: PrayerReminderMode) {
        let defaults = UserDefaults.standard
        for prayerName in PrayerNotificationManager.prayerNames {
            let prefix = "prayer.reminder.\(prayerName)"
            defaults.set(mode.rawValue, forKey: "\(prefix).mode")
            if mode == .before || mode == .after {
                defaults.set(10, forKey: "\(prefix).minutes")
            }
        }
        notificationManager.scheduleAfterSettingsChange()
    }

    private func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func offsetStepper(_ title: String, value: Binding<Int>) -> some View {
        Stepper(value: value, in: -30...30, step: 1) {
            HStack {
                Text(AppLanguage.prayerName(title))
                Spacer()
                Text(value.wrappedValue == 0 ? AppLanguage.localizedDynamic("No adjustment") : AppLanguage.text(english: String(format: "%+d min", value.wrappedValue), arabic: "\(value.wrappedValue) دقيقة"))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PrayerReminderPreferenceRow: View {
    let prayerName: String

    @EnvironmentObject private var notificationManager: PrayerNotificationManager
    @AppStorage private var modeValue: String
    @AppStorage private var minutes: Int
    @AppStorage private var soundEnabled: Bool

    init(prayerName: String) {
        self.prayerName = prayerName
        let prefix = "prayer.reminder.\(prayerName)"
        self._modeValue = AppStorage(wrappedValue: PrayerReminderMode.at.rawValue, "\(prefix).mode")
        self._minutes = AppStorage(wrappedValue: 10, "\(prefix).minutes")
        self._soundEnabled = AppStorage(wrappedValue: true, "\(prefix).sound")
    }

    var body: some View {
        DisclosureGroup {
            Picker("Reminder timing", selection: $modeValue) {
                ForEach(PrayerReminderMode.allCases) { mode in
                    Text(AppLanguage.localizedDynamic(mode.title)).tag(mode.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("reminder-mode-\(prayerName)")

            if modeValue == PrayerReminderMode.before.rawValue || modeValue == PrayerReminderMode.after.rawValue {
                Picker("Minutes", selection: $minutes) {
                    ForEach([5, 10, 15, 30], id: \.self) { value in
                        Text("\(value) minutes").tag(value)
                    }
                }
                .pickerStyle(.menu)
            }

            Toggle("Use default iPhone notification sound", isOn: $soundEnabled)
                .tint(Color(red: 0.82, green: 0.62, blue: 0.39))
        } label: {
            HStack {
                Text(AppLanguage.prayerName(prayerName))
                    .fontWeight(.medium)
                Spacer()
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .accessibilityIdentifier("prayer-reminder-row-\(prayerName)")
        .onChange(of: modeValue) { _ in notificationManager.scheduleAfterSettingsChange() }
        .onChange(of: minutes) { _ in notificationManager.scheduleAfterSettingsChange() }
        .onChange(of: soundEnabled) { _ in notificationManager.scheduleAfterSettingsChange() }
    }

    private var summary: String {
        guard let mode = PrayerReminderMode(rawValue: modeValue), mode != .off else { return AppLanguage.localizedDynamic("Off") }
        let sound = soundEnabled ? "Sound" : "Silent"
        let arabicSound = soundEnabled ? "صوت" : "صامت"
        switch mode {
        case .off: return AppLanguage.localizedDynamic("Off")
        case .at: return AppLanguage.text(english: "At prayer time · \(sound)", arabic: "في وقت الصلاة · \(arabicSound)")
        case .before: return AppLanguage.text(english: "\(minutes) min before · \(sound)", arabic: "قبل الصلاة بـ\(minutes) دقيقة · \(arabicSound)")
        case .after: return AppLanguage.text(english: "\(minutes) min after · \(sound)", arabic: "بعد الصلاة بـ\(minutes) دقيقة · \(arabicSound)")
        }
    }
}
