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
    @AppStorage("app.accentColor") private var appAccentColorName = AppAccentColor.gold.rawValue
    @AppStorage("app.fontStyle") private var appFontStyleName = AppFontStyle.rounded.rawValue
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
    @State private var showingCityPicker = false

    private var accent: Color { AppAccentColor.color(named: appAccentColorName) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        showingCityPicker = true
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "globe.americas.fill")
                                .foregroundStyle(accent)
                                .frame(width: 25)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(viewModel.city.displayName)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text("\(viewModel.city.timeZoneIdentifier) · \(viewModel.city.coordinatesText)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .accessibilityIdentifier("choose-city")
                    if let photo = viewModel.cityBackdropPhoto {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(appLanguage == "ar" ? "صورة الخلفية: " + photo.creditLine : "Background photo: " + photo.creditLine)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let pageURL = photo.pageURL {
                                Link(appLanguage == "ar" ? "المصدر والترخيص" : "Photo source and license", destination: pageURL)
                                    .font(.caption)
                            }
                            if let licenseURL = photo.licenseURL {
                                Link(photo.license ?? "License", destination: licenseURL)
                                    .font(.caption)
                            }
                        }
                    }
                } header: {
                    Text(appLanguage == "ar" ? "الموقع" : "Location")
                } footer: {
                    Text(appLanguage == "ar" ? "تتغير مواقيت الصلاة والطقس والوقت المحلي والخلفية عند اختيار مدينة أخرى." : "Prayer times, weather, local time, and the background follow the selected city.")
                }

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

                    Picker("Asr calculation", selection: $asrSchool) {
                        Text("Shafi'i").tag(0)
                        Text("Hanafi").tag(1)
                    }

                    Toggle("Use 24-hour clock", isOn: $uses24HourClock)
                        .accessibilityIdentifier("clock-format-toggle")
                        .onChange(of: uses24HourClock) { value in
                            viewModel.setClockFormat(value)
                        }
                }

                Section {
                    Toggle("Animate bridge and weather layers", isOn: $sceneAnimationEnabled)
                    Picker(appLanguage == "ar" ? "لون التمييز" : "Accent color", selection: $appAccentColorName) {
                        ForEach(AppAccentColor.allCases) { option in
                            Label {
                                Text(option.title(language: appLanguage))
                            } icon: {
                                Circle().fill(option.color).frame(width: 12, height: 12)
                            }
                            .tag(option.rawValue)
                            .accessibilityIdentifier("accent-option-\(option.rawValue)")
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("accent-color-picker")

                    Picker(appLanguage == "ar" ? "نمط الخط" : "Text style", selection: $appFontStyleName) {
                        ForEach(AppFontStyle.allCases) { option in
                            Text(option.title(language: appLanguage)).tag(option.rawValue)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("font-style-picker")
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
                        .tint(accent)
                        .padding(.top, 4)
                    }
                } header: {
                    Text("Fine tuning")
                }

                Section("Widgets") {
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
                }

                Section(appLanguage == "ar" ? "حول هذا التحديث" : "About this update") {
                    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.14"
                    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "16"
                    Text(appLanguage == "ar" ? "الإصدار \(version) (\(build))" : "Version \(version) (\(build))")
                        .font(.footnote.weight(.semibold))
                    Text(appLanguage == "ar" ? "إضافة البحث عن المدن عالميًا وربط الصلاة والطقس والوقت المحلي والخلفية بالمدينة المختارة." : "Search cities worldwide and adapt prayer times, weather, local time, and the background to your selected city.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
                                ProgressView().tint(accent)
                            } else {
                                Text("Apply settings and refresh")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isApplying)
                    .listRowBackground(accent.opacity(0.25))
                }
            }
            .sheet(isPresented: $showingCityPicker) {
                CityPickerView()
                    .environmentObject(viewModel)
                    .environmentObject(notificationManager)
                    .environment(\.colorScheme, .dark)
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.035, green: 0.06, blue: 0.10))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("settings-done")
                }
            }
        }
        .tint(accent)
        .environment(\.appAccent, accent)
        .fontDesign(AppFontStyle(rawValue: appFontStyleName)?.design ?? .rounded)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.06, blue: 0.10).ignoresSafeArea())
        .task {
            AppAccentColor.syncWidgets(named: appAccentColorName)
            UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)?.set(appLanguage, forKey: AppLanguage.preferenceKey)
            await notificationManager.refreshAuthorizationStatus()
            await notificationManager.refreshScheduleIfEnabled()
        }
        .onChange(of: appAccentColorName) { value in
            AppAccentColor.syncWidgets(named: value)
            WidgetCenter.shared.reloadAllTimelines()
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

            if notificationManager.permissionIsDenied || notificationManager.systemSettingsNeedAttention {
                Button {
                    openNotificationSettings()
                } label: {
                    Label("Open iPhone notification settings", systemImage: "arrow.up.forward.app")
                }
                .accessibilityIdentifier("open-ios-notification-settings")
            }

            HStack(spacing: 8) {
                Image(systemName: remindersEnabled ? "calendar.badge.clock" : "bell.slash")
                    .foregroundStyle(accent)
                Text(AppLanguage.text(
                    english: "\(notificationManager.scheduledCount) upcoming reminders queued",
                    arabic: "عدد التذكيرات القادمة المجدولة: \(notificationManager.scheduledCount)"
                ))
                    .font(.footnote.weight(.medium))
                    .accessibilityIdentifier("scheduled-reminder-count")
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
        return accent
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
        .accessibilityIdentifier("prayer-offset-\(title)")
        .onChange(of: value.wrappedValue) { _ in
            viewModel.applyPrayerTimeAdjustments()
            notificationManager.scheduleAfterSettingsChange()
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
