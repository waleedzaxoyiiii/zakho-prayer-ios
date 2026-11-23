import Foundation
import SwiftUI
import UIKit
import WidgetKit
import AVFoundation
import LocalAuthentication
import UniformTypeIdentifiers

@MainActor
private final class FullAdhanPreviewController: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?

    func toggle() {
        if isPlaying {
            stop()
            return
        }
        guard let url = Bundle.main.url(forResource: "AdhanFull", withExtension: "m4a") else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            self.player = player
            player.delegate = self
            player.prepareToPlay()
            isPlaying = player.play()
        } catch {
            stop()
        }
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        self.player = nil
        isPlaying = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct SettingsView: View {
    let trackerStore: PrayerTrackerStore
    @EnvironmentObject private var viewModel: PrayerViewModel
    @EnvironmentObject private var notificationManager: PrayerNotificationManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage("app.language") private var appLanguage = "en"
    @AppStorage(AppDisplayMode.preferenceKey) private var appDisplayModeName = AppDisplayMode.defaultValue.rawValue
    @AppStorage("app.accentColor") private var appAccentColorName = AppAccentColor.gold.rawValue
    @AppStorage("app.fontStyle") private var appFontStyleName = AppFontStyle.rounded.rawValue
    @AppStorage("widget.lock-screen.circular-layout", store: UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)) private var widgetCircularPrayerLayout = "progress"
    @AppStorage("widget.lock-screen.rectangular-layout", store: UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)) private var widgetRectangularPrayerLayout = "next"
    @AppStorage("prayer.method") private var calculationMethod = 3
    @AppStorage("prayer.school") private var asrSchool = 0
    @AppStorage("prayer.24Hour") private var uses24HourClock = true
    @AppStorage("scene.animation") private var sceneAnimationEnabled = true
    @AppStorage(BackgroundScene.preferenceKey) private var selectedSceneRaw = BackgroundScene.bridge.rawValue
    @AppStorage("prayer.notifications.enabled") private var remindersEnabled = false
    @AppStorage("prayer.testNotificationDelaySeconds") private var testNotificationDelaySeconds = 10
    @AppStorage("prayer.testNotificationSoundName") private var testNotificationSoundName = PrayerNotificationSound.system.rawValue
    @AppStorage("prayer.offset.Fajr") private var fajrOffset = 0
    @AppStorage("prayer.offset.Dhuhr") private var dhuhrOffset = 0
    @AppStorage("prayer.offset.Asr") private var asrOffset = 0
    @AppStorage("prayer.offset.Maghrib") private var maghribOffset = 0
    @AppStorage("prayer.offset.Isha") private var ishaOffset = 0

    @State private var isApplying = false
    @State private var showingCityPicker = false
    @State private var stagedScene = BackgroundScene(rawValue: UserDefaults.standard.string(forKey: BackgroundScene.preferenceKey) ?? "") ?? .bridge
    @StateObject private var fullAdhanPreview = FullAdhanPreviewController()

    private var accent: Color { AppAccentColor.color(named: appAccentColorName) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        locationSettings
                    } label: {
                        settingsRow("Location", arabic: "الموقع", icon: "globe.americas.fill", detail: viewModel.city.displayName)
                    }
                    NavigationLink {
                        appearanceSettings
                    } label: {
                        settingsRow("Appearance & Background", arabic: "المظهر والخلفية", icon: "paintbrush.fill", detail: persistedScene.title(language: appLanguage))
                    }
                    NavigationLink {
                        languageSettings
                    } label: {
                        settingsRow("Language", arabic: "اللغة", icon: "globe", detail: appLanguage == "ar" ? "العربية" : "English")
                    }
                    .accessibilityIdentifier("settings-category-language")
                    NavigationLink {
                        prayerTimesSettings
                    } label: {
                        settingsRow("Prayer Times", arabic: "مواقيت الصلاة", icon: "clock.fill", detail: "Calculations and adjustments")
                    }
                    NavigationLink {
                        TrackerPrivacySettings(store: trackerStore)
                    } label: {
                        settingsRow("Tracker & Privacy", arabic: "المتابعة والخصوصية", icon: "checkmark.shield.fill", detail: appLanguage == "ar" ? "قفل السجل والنسخ الاحتياطي" : "History lock and backups")
                    }
                    .accessibilityIdentifier("settings-category-tracker-privacy")
                    NavigationLink {
                        notificationSettings
                    } label: {
                        settingsRow("Notifications", arabic: "الإشعارات", icon: "bell.badge.fill", detail: remindersEnabled ? "Enabled" : "Off")
                    }
                    NavigationLink {
                        widgetSettings
                    } label: {
                        settingsRow("Widgets", arabic: "الأدوات", icon: "square.grid.2x2.fill", detail: "Home and Lock Screen")
                    }
                    NavigationLink {
                        aboutSettings
                    } label: {
                        settingsRow("About & Sources", arabic: "حول التطبيق والمصادر", icon: "info.circle.fill", detail: "Version and credits")
                    }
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
                } footer: {
                    Text(appLanguage == "ar" ? "غيّر الإعدادات من الفئات أعلاه، ثم طبّقها لتحديث المواقيت والإشعارات والأدوات." : "Choose a category above, then apply your settings to refresh prayer times, notifications, and widgets.")
                }
            }
            .sheet(isPresented: $showingCityPicker) {
                CityPickerView()
                    .environmentObject(viewModel)
                    .environmentObject(notificationManager)
            }
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemBackground))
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
        .onDisappear { fullAdhanPreview.stop() }
        .fontDesign(AppFontStyle(rawValue: appFontStyleName)?.design ?? .rounded)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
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

    private func settingsRow(_ title: String, arabic: String, icon: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(accent)
                .frame(width: 25)
            VStack(alignment: .leading, spacing: 3) {
                Text(appLanguage == "ar" ? arabic : title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var locationSettings: some View {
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
            } header: {
                Text(appLanguage == "ar" ? "المدينة الحالية" : "Current city")
            } footer: {
                Text(appLanguage == "ar" ? "تتغير مواقيت الصلاة والطقس والوقت المحلي والخلفية عند اختيار مدينة أخرى." : "Prayer times, weather, local time, and the background follow the selected city.")
            }
        }
        .navigationTitle(appLanguage == "ar" ? "الموقع" : "Location")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingCityPicker) {
            CityPickerView()
                .environmentObject(viewModel)
                .environmentObject(notificationManager)
        }
    }

    private var languageSettings: some View {
        Form {
            Section {
                Picker(appLanguage == "ar" ? "لغة التطبيق" : "App language", selection: $appLanguage) {
                    Text("English").tag("en").accessibilityIdentifier("language-option-en")
                    Text("العربية").tag("ar").accessibilityIdentifier("language-option-ar")
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("app-language-picker")
            } footer: {
                Text(appLanguage == "ar" ? "تُطبّق اللغة على جميع شاشات التطبيق والأدوات." : "The language applies across all app screens and widgets.")
            }
        }
        .navigationTitle(appLanguage == "ar" ? "اللغة" : "Language")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var appearanceSettings: some View {
        Form {
            sceneSelectionSection
            Section {
                Picker(appLanguage == "ar" ? "نمط العرض" : "Display mode", selection: $appDisplayModeName) {
                    ForEach(AppDisplayMode.allCases) { mode in
                        Text(mode.title(language: appLanguage)).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("display-mode-picker")

                Toggle(appLanguage == "ar" ? "تحريك الجسر وطبقات الطقس" : "Animate bridge and weather layers", isOn: $sceneAnimationEnabled)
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
                Text(appLanguage == "ar" ? "المظهر" : "Appearance")
            }
        }
        .navigationTitle(appLanguage == "ar" ? "المظهر والخلفية" : "Appearance & Background")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            resetStagedScene()
        }
        .onDisappear {
            resetStagedScene()
        }
    }

    private var persistedScene: BackgroundScene {
        BackgroundScene(rawValue: selectedSceneRaw) ?? .bridge
    }

    private func resetStagedScene() {
        stagedScene = persistedScene
    }

    private var prayerTimesSettings: some View {
        Form {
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
        }
        .navigationTitle(appLanguage == "ar" ? "مواقيت الصلاة" : "Prayer Times")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var notificationSettings: some View {
        Form {
            prayerNotificationsSection
        }
        .navigationTitle(appLanguage == "ar" ? "الإشعارات" : "Notifications")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var widgetSettings: some View {
        Form {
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
        }
        .navigationTitle(appLanguage == "ar" ? "الأدوات" : "Widgets")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var aboutSettings: some View {
        Form {
            Section(appLanguage == "ar" ? "حول هذا التحديث" : "About this update") {
                let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.1.20"
                let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "22"
                Text(appLanguage == "ar" ? "الإصدار \(version) (\(build))" : "Version \(version) (\(build))")
                    .font(.footnote.weight(.semibold))
                Text(appLanguage == "ar" ? "تحديث 1.1.20: استخدام شعار التطبيق الحالي، استبدال التكبير المنفصل بمقاطع أذان بشرية، وإضافة تسجيلات أجراس حقيقية مجانية مع تفاصيل أوضح لاحتمال المطر وكميته." : "Version 1.1.20 uses the current app mark, replaces isolated Takbir with human Adhan excerpts, adds freely licensed recorded bells, and shows more useful hourly rain details.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section(appLanguage == "ar" ? "أصوات التنبيه" : "Notification sounds") {
                Link(appLanguage == "ar" ? "الأذان · Atcovi · CC BY-SA 4.0" : "The Adhan · Atcovi · CC BY-SA 4.0", destination: URL(string: "https://commons.wikimedia.org/wiki/File:The_Adhan_-_Muslim_Call_to_Prayer_-_Aaqib_Azeez.mp3")!)
                Link("Creative Commons Attribution-ShareAlike 4.0", destination: URL(string: "https://creativecommons.org/licenses/by-sa/4.0/deed.en")!)
                Link(appLanguage == "ar" ? "أجراس هادئة · ملكية عامة" : "Quiet little bells · public domain", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Soothing_jingling_little_bells_ambience.ogg")!)
                Link(appLanguage == "ar" ? "رنين بريستول · BristolStories · CC BY 3.0" : "Bristol chimes · BristolStories (Freesound) · CC BY 3.0", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Bristol_Chimes.ogg")!)
                Link(appLanguage == "ar" ? "جرس الباب · CC0" : "Doorbell recording · CC0", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Sound_Effect_-_Door_Bell.ogg")!)
                Link(appLanguage == "ar" ? "الأجراس اليدوية · CC0" : "Sleigh bells · CC0", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Sleigh_bells.wav")!)
                Link(appLanguage == "ar" ? "جرس المدرسة · ملكية عامة" : "Old school bell · public domain", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Old_school_bell_4.ogg")!)
                Link("Creative Commons Attribution 3.0", destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!)
                Text(appLanguage == "ar" ? "التسجيل الكامل متاح للتشغيل داخل الإعدادات. مقطعا الإشعار 29 و11 ثانية مقتطعان من التسجيل نفسه، مع الإشارة إلى تعديله، ويظلان بترخيص CC BY-SA 4.0. أصوات إشعارات iOS يجب أن تكون أقصر من 30 ثانية." : "The full recording is available to play in settings. The 29-second and 11-second notification excerpts come from the same recording, are identified as edits, and remain under CC BY-SA 4.0. iOS notification sounds must be shorter than 30 seconds.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section(appLanguage == "ar" ? "مصادر البيانات والصور" : "Data and image sources") {
                Link(appLanguage == "ar" ? "مواقيت الصلاة: AlAdhan" : "Prayer times: AlAdhan", destination: URL(string: "https://aladhan.com/prayer-times-api")!)
                Link(appLanguage == "ar" ? "تقديرات الطقس: Open-Meteo" : "Weather estimates: Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
                Text(appLanguage == "ar" ? "مشهد جسر دلال مستوحى من صورة لـ Zaxo على Wikimedia Commons، بترخيص CC BY 3.0." : "Dalal Bridge artwork is adapted from a photograph by Zaxo on Wikimedia Commons, licensed CC BY 3.0.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Link(appLanguage == "ar" ? "صورة الجسر الأصلية" : "Original bridge photograph", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Delal_Bridge_in_Zakho_(201).jpg")!)
                Link("CC BY 3.0", destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!)
            }
            if let photo = viewModel.cityBackdropPhoto {
                Section(appLanguage == "ar" ? "مصادر الخلفية" : "Background sources") {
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
        }
        .navigationTitle(appLanguage == "ar" ? "حول التطبيق والمصادر" : "About & Sources")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var sceneSelectionSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    BridgeScene(isVisible: true, sceneOverride: stagedScene)
                        .frame(height: 170)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    Label(stagedScene.title(language: appLanguage), systemImage: stagedScene.symbol)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(14)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(appLanguage == "ar" ? "معاينة الخلفية" : "Background preview")
                .accessibilityValue(stagedScene.title(language: appLanguage))

                Picker(appLanguage == "ar" ? "المشهد" : "Scene", selection: $stagedScene) {
                    ForEach(BackgroundScene.allCases) { scene in
                        Label(scene.title(language: appLanguage), systemImage: scene.symbol)
                            .tag(scene)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("background-scene-picker")

                Text(appLanguage == "ar" ? "تستخدم المعاينة وقت المدينة والطقس الحاليين. لا يتغير المشهد الحالي حتى تضغط تطبيق المشهد." : "The preview uses the selected city’s local time and current weather. Your current scene stays unchanged until you apply this choice.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button {
                    selectedSceneRaw = stagedScene.rawValue
                } label: {
                    HStack {
                        Spacer()
                        Label(appLanguage == "ar" ? "تطبيق المشهد" : "Apply scene", systemImage: "checkmark.circle.fill")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(stagedScene.rawValue == selectedSceneRaw)
                .accessibilityIdentifier("apply-background-scene")
            }
            .padding(.vertical, 4)
        } header: {
            Label(appLanguage == "ar" ? "خلفية المشهد" : "Scene background", systemImage: "photo.on.rectangle.angled")
        } footer: {
            Text(appLanguage == "ar" ? "جسر دلال هو الخيار الافتراضي. تستخدم المناظر الطبيعية صورة أساسية واحدة مع طبقات الشروق والليل والطقس الحية." : "Dalal Bridge is the default. Scenic choices use one base portrait with the same live dawn, night, cloud, rain, fog, and lightning layers.")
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
                let sound = PrayerNotificationSound(rawValue: testNotificationSoundName) ?? .system
                Task { await notificationManager.scheduleTestNotification(after: testNotificationDelaySeconds, sound: sound) }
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

            Picker("Test notification sound", selection: $testNotificationSoundName) {
                ForEach(PrayerNotificationSound.allCases) { sound in
                    Text(sound.title).tag(sound.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("test-notification-sound")

            Button {
                fullAdhanPreview.toggle()
            } label: {
                Label(
                    fullAdhanPreview.isPlaying
                        ? AppLanguage.text(english: "Stop full Adhan", arabic: "إيقاف الأذان الكامل")
                        : AppLanguage.text(english: "Play full Adhan", arabic: "تشغيل الأذان الكامل"),
                    systemImage: fullAdhanPreview.isPlaying ? "stop.fill" : "play.fill"
                )
            }
            .accessibilityIdentifier("full-adhan-preview")
            Text(AppLanguage.text(
                english: "The full recording plays here. iOS notification sounds must be shorter than 30 seconds, so notifications use the 29-second or short excerpt.",
                arabic: "يُشغّل التسجيل الكامل هنا. يجب أن يكون صوت إشعار iOS أقصر من 30 ثانية، لذلك تستخدم الإشعارات المقطع الأطول 29 ثانية أو المقطع القصير."
            ))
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

private struct TrackerPrivacySettings: View {
    @ObservedObject var store: PrayerTrackerStore
    @Environment(\.appAccent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("app.language") private var appLanguage = "en"
    @AppStorage("prayerTracker.faceIDLockEnabled.v1") private var faceIDLockEnabled = false
    @State private var showingBackupExporter = false
    @State private var showingBackupImporter = false
    @State private var backupDocument = TrackerSettingsBackupDocument()
    @State private var pendingRestoreData: Data?
    @State private var showingRestoreConfirmation = false
    @State private var showingBackupAlert = false
    @State private var backupAlertMessage = ""
    @State private var trackerAlertTitle = ""
    @State private var isAuthenticatingFaceID = false

    private var faceIDLockBinding: Binding<Bool> {
        Binding(
            get: { faceIDLockEnabled },
            set: { enabled in
                guard !isAuthenticatingFaceID else { return }
                if enabled {
                    guard !faceIDLockEnabled else { return }
                    Task { await requestFaceIDEnablement() }
                } else {
                    faceIDLockEnabled = false
                    TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
                }
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: faceIDLockBinding) {
                    Label(t("Face ID lock", "قفل Face ID"), systemImage: "faceid")
                }
                .accessibilityIdentifier("tracker-face-id-lock-toggle")
                .disabled(isAuthenticatingFaceID)
                if isAuthenticatingFaceID {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(t("Checking Face ID…", "جارٍ التحقق من Face ID…"))
                            .font(.caption)
                    }
                }
                Text(t("Enabling verifies you here first. It protects only the Prayer Tracker; your device passcode is the fallback when Face ID is unavailable.", "يطلب التفعيل التحقق هنا أولًا. يحمي صفحة متابعة الصلاة فقط، ويُستخدم رمز دخول الجهاز بديلًا عند تعذر Face ID."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text(t("Privacy", "الخصوصية"))
            }

            Section {
                Text(t("Export a JSON copy to Files, including iCloud Drive if you choose. Restoring merges saved days, keeps newer records, and never deletes local history.", "صدّر نسخة JSON إلى تطبيق الملفات، ويمكنك اختيار iCloud Drive. تدمج الاستعادة الأيام وتحافظ على السجلات الأحدث دون حذف السجل المحلي."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button(action: beginBackupExport) {
                        Label(t("Export backup", "تصدير نسخة"), systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("tracker-export-backup")

                    Button { showingBackupImporter = true } label: {
                        Label(t("Restore", "استعادة"), systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("tracker-import-backup")
                }
            } header: {
                Label(t("Backup & restore", "النسخ الاحتياطي والاستعادة"), systemImage: "externaldrive.badge.icloud")
            }
        }
        .tint(accent)
        .onChange(of: scenePhase) { phase in
            if phase != .active {
                TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
            }
        }
        .navigationTitle(t("Tracker & Privacy", "المتابعة والخصوصية"))
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showingBackupExporter,
            document: backupDocument,
            contentType: .json,
            defaultFilename: "ZBang-Tracker-Backup"
        ) { result in
            switch result {
            case .success:
                showBackupMessage(t("Backup saved. Choose iCloud Drive in Files if you want an off-device copy.", "تم حفظ النسخة. اختر iCloud Drive في تطبيق الملفات إذا أردت حفظها خارج الجهاز."))
            case .failure(let error):
                showBackupMessage(t("Could not save the tracker backup: \(error.localizedDescription)", "تعذر حفظ نسخة سجل الصلاة: \(error.localizedDescription)"))
            }
        }
        .fileImporter(
            isPresented: $showingBackupImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false,
            onCompletion: handleBackupImport
        )
        .alert(trackerAlertTitle, isPresented: $showingBackupAlert) {
            Button(t("OK", "حسنًا"), role: .cancel) { }
        } message: {
            Text(backupAlertMessage)
        }
        .confirmationDialog(
            t("Restore tracker backup?", "استعادة نسخة سجل الصلاة؟"),
            isPresented: $showingRestoreConfirmation,
            titleVisibility: .visible
        ) {
            Button(t("Merge backup with this device", "دمج النسخة مع هذا الجهاز")) {
                restorePendingBackup()
            }
            Button(t("Cancel", "إلغاء"), role: .cancel) { pendingRestoreData = nil }
        } message: {
            Text(t("Saved days are merged. Newer entries are kept, and nothing in local history is deleted.", "سيتم دمج الأيام المحفوظة مع الاحتفاظ بالأحدث، ولن يُحذف شيء من السجل المحلي."))
        }
    }

    private func t(_ english: String, _ arabic: String) -> String {
        appLanguage == "ar" ? arabic : english
    }

    private func showBackupMessage(_ message: String) {
        trackerAlertTitle = t("Tracker backup", "نسخة سجل الصلاة")
        backupAlertMessage = message
        showingBackupAlert = true
    }

    @MainActor
    private func requestFaceIDEnablement() async {
        guard !isAuthenticatingFaceID else { return }
        isAuthenticatingFaceID = true
        defer { isAuthenticatingFaceID = false }

        let context = LAContext()
        context.localizedCancelTitle = t("Cancel", "إلغاء")
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
            trackerAlertTitle = t("Face ID", "Face ID")
            backupAlertMessage = t(
                "Set up Face ID or a device passcode in iPhone Settings to enable this lock.",
                "أعد إعداد Face ID أو رمز دخول الجهاز من إعدادات iPhone لتفعيل هذا القفل."
            )
            showingBackupAlert = true
            return
        }

        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: t("Verify to enable the private Prayer Tracker lock.", "تحقق لتفعيل قفل سجل متابعة الصلاة الخاص.")
            )
            guard success else {
                TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
                return
            }
            TrackerFaceIDAccessSession.markSettingsAuthenticationSucceeded()
            faceIDLockEnabled = true
        } catch {
            TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
            trackerAlertTitle = t("Face ID", "Face ID")
            backupAlertMessage = t(
                "Face ID was not verified, so the lock remains off. Try enabling it again.",
                "لم يتم التحقق من Face ID، لذلك بقي القفل متوقفًا. أعد المحاولة لتفعيله."
            )
            showingBackupAlert = true
        }
    }

    private func beginBackupExport() {
        do {
            backupDocument = TrackerSettingsBackupDocument(data: try store.exportBackupData())
            showingBackupExporter = true
        } catch {
            showBackupMessage(t("Could not prepare the tracker backup: \(error.localizedDescription)", "تعذر إعداد نسخة سجل الصلاة: \(error.localizedDescription)"))
        }
    }

    private func handleBackupImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let hasScope = url.startAccessingSecurityScopedResource()
            defer { if hasScope { url.stopAccessingSecurityScopedResource() } }
            do {
                pendingRestoreData = try Data(contentsOf: url)
                showingRestoreConfirmation = true
            } catch {
                showBackupMessage(t("Could not read the selected backup: \(error.localizedDescription)", "تعذرت قراءة النسخة المحددة: \(error.localizedDescription)"))
            }
        case .failure(let error):
            showBackupMessage(t("Could not open the selected backup: \(error.localizedDescription)", "تعذر فتح النسخة المحددة: \(error.localizedDescription)"))
        }
    }

    private func restorePendingBackup() {
        guard let data = pendingRestoreData else { return }
        pendingRestoreData = nil
        do {
            let restored = try store.restoreBackup(from: data)
            showBackupMessage(restored == 0
                ? t("No newer records were found; your local history is unchanged.", "لم توجد سجلات أحدث؛ لم يتغير سجل جهازك.")
                : t("Restored \(restored) day record(s). Your local history remains saved on this device.", "تمت استعادة سجلات \(restored) يومًا. وما زال سجل جهازك محفوظًا محليًا."))
        } catch {
            showBackupMessage(t("This file could not be restored: \(error.localizedDescription)", "تعذرت استعادة هذا الملف: \(error.localizedDescription)"))
        }
    }
}

private struct TrackerSettingsBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct PrayerReminderPreferenceRow: View {
    let prayerName: String

    @EnvironmentObject private var notificationManager: PrayerNotificationManager
    @AppStorage private var modeValue: String
    @AppStorage private var minutes: Int
    @AppStorage private var soundEnabled: Bool
    @AppStorage private var soundName: String

    init(prayerName: String) {
        self.prayerName = prayerName
        let prefix = "prayer.reminder.\(prayerName)"
        self._modeValue = AppStorage(wrappedValue: PrayerReminderMode.at.rawValue, "\(prefix).mode")
        self._minutes = AppStorage(wrappedValue: 10, "\(prefix).minutes")
        self._soundEnabled = AppStorage(wrappedValue: true, "\(prefix).sound")
        self._soundName = AppStorage(wrappedValue: PrayerNotificationSound.system.rawValue, "\(prefix).soundName")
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

            Picker(AppLanguage.text(english: "Alert sound", arabic: "صوت التنبيه"), selection: $soundName) {
                ForEach(PrayerNotificationSound.allCases) { sound in
                    Text(sound.title).tag(sound.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("prayer-reminder-sound-\(prayerName)")

            Toggle(AppLanguage.text(english: "Sound enabled", arabic: "تشغيل الصوت"), isOn: $soundEnabled)
                .accessibilityIdentifier("prayer-reminder-sound-enabled-\(prayerName)")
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("prayer-reminder-row-\(prayerName)")
        .onChange(of: modeValue) { _ in notificationManager.scheduleAfterSettingsChange() }
        .onChange(of: minutes) { _ in notificationManager.scheduleAfterSettingsChange() }
        .onChange(of: soundEnabled) { _ in notificationManager.scheduleAfterSettingsChange() }
        .onChange(of: soundName) { _ in notificationManager.scheduleAfterSettingsChange() }
    }

    private var summary: String {
        guard let mode = PrayerReminderMode(rawValue: modeValue), mode != .off else { return AppLanguage.localizedDynamic("Off") }
        let chosenSound = PrayerNotificationSound(rawValue: soundName)?.title ?? AppLanguage.text(english: "iPhone default", arabic: "الصوت الافتراضي للآيفون")
        let sound = soundEnabled ? chosenSound : AppLanguage.text(english: "Silent", arabic: "صامت")
        let arabicSound = soundEnabled ? chosenSound : "صامت"
        switch mode {
        case .off: return AppLanguage.localizedDynamic("Off")
        case .at: return AppLanguage.text(english: "At prayer time · \(sound)", arabic: "في وقت الصلاة · \(arabicSound)")
        case .before: return AppLanguage.text(english: "\(minutes) min before · \(sound)", arabic: "قبل الصلاة بـ\(minutes) دقيقة · \(arabicSound)")
        case .after: return AppLanguage.text(english: "\(minutes) min after · \(sound)", arabic: "بعد الصلاة بـ\(minutes) دقيقة · \(arabicSound)")
        }
    }
}
