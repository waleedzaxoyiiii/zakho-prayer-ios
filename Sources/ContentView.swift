import SwiftUI
import Combine
import WidgetKit

enum AppFontStyle: String, CaseIterable, Identifiable {
    case rounded, system, serif, monospaced
    var id: String { rawValue }

    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .system: return .default
        case .serif: return .serif
        case .monospaced: return .monospaced
        }
    }

    func title(language: String) -> String {
        switch self {
        case .rounded: return language == "ar" ? "مستدير" : "Rounded"
        case .system: return language == "ar" ? "النظام" : "System"
        case .serif: return language == "ar" ? "نسخي" : "Serif"
        case .monospaced: return language == "ar" ? "أحادي المسافة" : "Monospaced"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @EnvironmentObject private var notificationManager: PrayerNotificationManager
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var trackerStore: PrayerTrackerStore
    @StateObject private var trackerCoordinator: TrackerCoordinator
    @State private var isShowingSettings = false
    @State private var isShowingWeatherDetails = false
    @State private var isImmersive: Bool = {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.arguments.contains("-sky-preview-immersive")
        #else
        return false
        #endif
    }()
    @State private var selectedTab: MainTab = .prayer
    @AppStorage("app.language") private var appLanguage = "en"
    @AppStorage(AppDisplayMode.preferenceKey) private var appDisplayModeName = AppDisplayMode.defaultValue.rawValue
    @AppStorage("app.accentColor") private var appAccentColorName = AppAccentColor.gold.rawValue
    @AppStorage("app.fontStyle") private var appFontStyleName = AppFontStyle.rounded.rawValue
    @AppStorage("prayer.24Hour") private var uses24HourClock = true
    @AppStorage(BackgroundScene.preferenceKey) private var selectedSceneRaw = BackgroundScene.bridge.rawValue

    private var accent: Color { AppAccentColor.color(named: appAccentColorName) }
    private var cityTimeZone: TimeZone { viewModel.city.timeZone }

    private let minuteTicker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    init() {
        let store = PrayerTrackerStore(calendar: PrayerTrackerPage.selectedCityCalendar(), enableICloudSync: UserDefaults.standard.bool(forKey: PrayerTrackerStore.cloudSyncEnabledKey))
        _trackerStore = StateObject(wrappedValue: store)
        _trackerCoordinator = StateObject(wrappedValue: TrackerCoordinator(store: store))
    }

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()

            if isImmersive || (selectedTab != .prayer && appDisplayModeName == AppDisplayMode.dark.rawValue) {
                BridgeScene(isVisible: isImmersive || (!isShowingSettings && !isShowingWeatherDetails))
                    .ignoresSafeArea()
            }

            // Keep the deliberately light scene labels readable when the user
            // selects Light mode without forcing the whole app dark.
            if appDisplayModeName == AppDisplayMode.normal.rawValue && (isImmersive || selectedTab == .prayer) {
                Color.black.opacity(0.16)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }

            if isImmersive {
                immersiveControls
                    .transition(.opacity)
            } else {
                tabNavigation
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .preferredColorScheme(AppDisplayMode(rawValue: appDisplayModeName)?.colorScheme ?? AppDisplayMode.defaultValue.colorScheme)
        .environment(\.locale, Locale(identifier: appLanguage))
        .environment(\.layoutDirection, appLanguage == "ar" ? .rightToLeft : .leftToRight)
        .tint(accent)
        .environment(\.appAccent, accent)
        .fontDesign(AppFontStyle(rawValue: appFontStyleName)?.design ?? .rounded)
        .statusBarHidden(isImmersive)
        .persistentSystemOverlays(isImmersive ? .hidden : .automatic)
        .task {
            AppAccentColor.syncWidgets(named: appAccentColorName)
            WidgetCenter.shared.reloadAllTimelines()
            trackerCoordinator.configure(viewModel: viewModel, notificationManager: notificationManager)
            let selectedCurrentLocation = await requestFirstLaunchAccess()
            if !selectedCurrentLocation { await viewModel.refresh() }
            await notificationManager.refreshScheduleIfEnabled()
            trackerCoordinator.refreshNow()
        }
        .onReceive(minuteTicker) { _ in
            viewModel.tick()
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            Task {
                await notificationManager.refreshScheduleIfEnabled()
                trackerCoordinator.appDidBecomeActive()
            }
        }
        .onChange(of: trackerCoordinator.shouldOpenTracker) { shouldOpen in
            guard shouldOpen else { return }
            selectedTab = .tracker
            trackerCoordinator.consumeTrackerNavigationRequest()
        }
        .onChange(of: appAccentColorName) { value in
            AppAccentColor.syncWidgets(named: value)
            WidgetCenter.shared.reloadAllTimelines()
        }
        .onChange(of: uses24HourClock) { value in
            viewModel.setClockFormat(value)
        }
        .fullScreenCover(isPresented: $isShowingSettings) {
            SettingsView(trackerStore: trackerStore)
                .environmentObject(viewModel)
                .environmentObject(notificationManager)
        }
        .sheet(isPresented: $isShowingWeatherDetails) {
            WeatherSourceDetails(weather: viewModel.weather, city: viewModel.city)
                .tint(accent)
                .environment(\.appAccent, accent)
        }
        .animation(.easeInOut(duration: 0.22), value: isImmersive)
        .animation(.easeInOut(duration: 0.20), value: selectedTab)
    }

    @MainActor
    private func requestFirstLaunchAccess() async -> Bool {
        let defaults = UserDefaults.standard
        let key = "app.first-run-access-requested.v1"
        guard !defaults.bool(forKey: key) else { return false }
        defaults.set(true, forKey: key)

        let notificationsAllowed = await notificationManager.requestAuthorizationIfNeeded()
        if PrayerCityStore.hasSavedCity {
            if notificationsAllowed {
                defaults.set(true, forKey: "prayer.notifications.enabled")
            }
            return false
        }

        guard let currentCity = try? await CurrentLocationCityService().resolve(language: appLanguage),
              await viewModel.selectCity(currentCity) else { return false }
        if notificationsAllowed {
            defaults.set(true, forKey: "prayer.notifications.enabled")
        }
        return true
    }

    @ViewBuilder
    private var tabNavigation: some View {
        if #available(iOS 26.0, *) {
            TabView(selection: $selectedTab) {
                Tab(value: MainTab.prayer) {
                    prayerHome
                } label: {
                    Label(MainTab.prayer.title, systemImage: MainTab.prayer.symbol)
                        .accessibilityIdentifier("tab-prayer")
                }

                Tab(value: MainTab.duas) {
                    FeaturePage(tab: .duas)
                } label: {
                    Label(MainTab.duas.title, systemImage: MainTab.duas.symbol)
                        .accessibilityIdentifier("tab-duas")
                }

                Tab(value: MainTab.qibla) {
                    FeaturePage(tab: .qibla)
                } label: {
                    Label(MainTab.qibla.title, systemImage: MainTab.qibla.symbol)
                        .accessibilityIdentifier("tab-qibla")
                }

                Tab(value: MainTab.tasbeeh) {
                    FeaturePage(tab: .tasbeeh)
                } label: {
                    Label(MainTab.tasbeeh.title, systemImage: MainTab.tasbeeh.symbol)
                        .accessibilityIdentifier("tab-tasbeeh")
                }

                Tab(value: MainTab.tracker) {
                    PrayerTrackerPage(store: trackerStore)
                } label: {
                    Label(MainTab.tracker.title, systemImage: MainTab.tracker.symbol)
                        .accessibilityIdentifier("tab-tracker")
                }
            }
            .tint(accent)
            .background(.clear)
        } else {
            VStack(spacing: 0) {
                Group {
                    if selectedTab == .prayer {
                        prayerHome
                    } else {
                        FeaturePage(tab: selectedTab, trackerStore: trackerStore)
                    }
                }

                MainTabBar(selection: $selectedTab)
            }
            .background(.clear)
        }
    }

    private var prayerHome: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 15) {
                header
                nextPrayerCard
                weatherCard
                prayerTimesCard
                Text("by Waleed Zaxoyi")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.58))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 1)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 14)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            await viewModel.refresh()
        }
        .background {
            BridgeScene(isVisible: selectedTab == .prayer && !isImmersive && !isShowingSettings && !isShowingWeatherDetails)
                .ignoresSafeArea()
                .overlay {
                    if appDisplayModeName == AppDisplayMode.normal.rawValue {
                        Color.black.opacity(0.20)
                            .ignoresSafeArea()
                            .allowsHitTesting(false)
                    }
                }
        }
        .accessibilityIdentifier("prayer-home-screen")
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: appLanguage)
        formatter.timeZone = cityTimeZone
        formatter.dateFormat = appLanguage == "ar" ? "EEEE، d MMMM" : "EEEE, MMMM d"
        return formatter.string(from: Date())
    }

    private var greeting: String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = cityTimeZone
        switch calendar.component(.hour, from: Date()) {
        case 5..<12: return AppLanguage.text(english: "Good morning", arabic: "صباح الخير")
        case 12..<17: return AppLanguage.text(english: "Good afternoon", arabic: "نهارك سعيد")
        case 17..<21: return AppLanguage.text(english: "Good evening", arabic: "مساء الخير")
        default: return AppLanguage.text(english: "Good night", arabic: "ليلة سعيدة")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("contextual-greeting")
                Text(viewModel.city.isZakho && selectedSceneRaw == BackgroundScene.bridge.rawValue ? "DALAL BRIDGE  ·  ZAKHO KURDISTAN" : viewModel.city.displayName.uppercased())
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer(minLength: 5)

            Button {
                isImmersive = true
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .readableMaterial(in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1))
            }
            .accessibilityLabel("Open immersive scene")
            .accessibilityIdentifier("open-immersive-scene")

            Button {
                isShowingSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .readableMaterial(in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1))
            }
            .accessibilityLabel("Open prayer and scene settings")
            .accessibilityIdentifier("open-settings")
        }
        .padding(.top, 4)
    }

    private var immersiveControls: some View {
        VStack {
            HStack {
                #if targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-sky-preview-immersive") {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SIMULATOR PREVIEW · NOT LIVE")
                            .font(.system(size: 8, weight: .semibold, design: .monospaced))
                        Text(SkyPreviewConfiguration(arguments: ProcessInfo.processInfo.arguments).label ?? "TEST CONDITION")
                            .font(.system(size: 8, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(.black.opacity(0.62), in: Capsule())
                }
                #endif
                Spacer()
                Button {
                    isImmersive = false
                } label: {
                    Label("Return", systemImage: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 9)
                        .readableMaterial(in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                }
                .accessibilityLabel("Exit immersive scene")
                .accessibilityIdentifier("exit-immersive-scene")
            }
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var nextPrayerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(accent)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(false)
                    .accessibilityLabel("Interface accent color")
                    .accessibilityValue(appAccentColorName)
                    .accessibilityIdentifier("active-accent-color")
                Text("NEXT PRAYER")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.78))
                Spacer()
                Text(viewModel.nextPrayerTime)
                    .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("next-prayer-time")
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.13), in: Capsule())
            }

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(AppLanguage.prayerName(viewModel.nextPrayerName))
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.76)
                        .lineLimit(1)
                        .foregroundStyle(.white)
                    Text(formattedDate)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 4) {
                    Text("TIME LEFT")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.62))
                    Text(AppLanguage.countdown(viewModel.countdown))
                        .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(accent)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                }
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule()
                        .fill(LinearGradient(colors: [accent.opacity(0.65), accent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(5, geometry.size.width * viewModel.prayerProgress))
                }
            }
            .frame(height: 4)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .readableMaterial(in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(.white.opacity(0.17), lineWidth: 1))
    }

    private var weatherCard: some View {
        HStack(spacing: 10) {
            Image(systemName: viewModel.weather?.condition.symbol ?? "cloud.sun.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(accent)
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.city.localizedDisplayName(for: appLanguage))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("weather-location")
                if let weather = viewModel.weather {
                    Text(weather.condition.title)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.82))
                        .accessibilityIdentifier("weather-current-condition")
                    Text(compactWeatherSummary(weather))
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .accessibilityIdentifier("weather-hourly-summary")
                    Text("Local Weather Estimate · Open-Meteo")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent)
                        .accessibilityIdentifier("weather-data-source")
                    Text(weatherTimeStatus(weather))
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .foregroundStyle(viewModel.isWeatherStale ? Color.orange.opacity(0.95) : .white.opacity(0.70))
                        .lineLimit(2)
                        .accessibilityIdentifier("weather-update-time")
                } else if viewModel.isLoading || viewModel.isRefreshingWeather {
                    Text("Loading current conditions…")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                } else {
                    Text(AppLanguage.localizedDynamic(viewModel.weatherErrorMessage ?? "Estimate unavailable · tap refresh"))
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let weather = viewModel.weather {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int(weather.temperatureCelsius.rounded()))°")
                        .font(.system(size: 27, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("weather-air-temperature")
                    if let feelsLike = weather.apparentTemperatureCelsius {
                        Text("Feels \(Int(feelsLike.rounded()))°")
                            .font(.system(size: 10, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.76))
                            .accessibilityIdentifier("weather-feels-like")
                    }
                }
            } else if viewModel.isLoading || viewModel.isRefreshingWeather {
                ProgressView().tint(accent)
            }

            Button {
                isShowingWeatherDetails = true
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.83))
                    .frame(width: 30, height: 36)
            }
            .accessibilityLabel("Weather source, accuracy and update details")
            .accessibilityIdentifier("weather-details")

            Button {
                Task { await viewModel.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.83))
                    .frame(width: 34, height: 34)
                    .background(.white.opacity(0.09), in: Circle())
            }
            .accessibilityLabel("Refresh prayer times and weather")
            .accessibilityIdentifier("refresh-prayer-and-weather")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .readableMaterial(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
    }

    private func weatherTimeStatus(_ weather: WeatherSnapshot) -> String {
        let validTime = weather.modelValidAt.map { localTime($0) } ?? AppLanguage.text(english: "time unavailable", arabic: "الوقت غير متاح")
        let fetchedTime = localTime(weather.lastUpdated)
        if viewModel.isWeatherStale {
            return AppLanguage.text(english: "STALE · valid \(validTime) · last success \(fetchedTime)", arabic: "قراءة قديمة · صالحة عند \(validTime) · آخر تحديث ناجح \(fetchedTime)")
        }
        return AppLanguage.text(english: "Valid \(validTime) · updated \(fetchedTime)", arabic: "صالحة عند \(validTime) · حُدّثت \(fetchedTime)")
    }

    private func compactWeatherSummary(_ weather: WeatherSnapshot) -> String {
        let hour = weather.hourlyForecast.first
        let amount = hour?.precipitationMillimeters.map { String(format: "%.1f", $0) } ?? "—"
        let probability = hour?.precipitationProbability.map { "\($0)%" } ?? "—"
        let endingTime = hour.map { localTime($0.time) } ?? "—"
        let precipitation = AppLanguage.text(
            english: "Hourly precip. ending \(endingTime): \(probability) · \(amount) mm",
            arabic: "هطول الساعة المنتهية عند \(endingTime): \(probability) · \(amount) ملم"
        )
        let clouds = weather.cloudCoverPercent.map {
            AppLanguage.text(english: "Clouds \($0)%", arabic: "الغيوم \($0)%")
        }
        let wind = AppLanguage.text(
            english: "Wind \(Int(weather.windSpeedKmh.rounded())) km/h",
            arabic: "الرياح \(Int(weather.windSpeedKmh.rounded())) كم/س"
        )
        return ([precipitation] + [clouds, wind].compactMap { $0 }).joined(separator: " · ")
    }

    private func localTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: appLanguage)
        formatter.timeZone = cityTimeZone
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

    private var prayerTimesCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(viewModel.city.isZakho ? "TODAY IN ZAKHO KURDISTAN" : "TODAY IN \(viewModel.city.displayName.uppercased())")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.70))
                    Text("Prayer times")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
            }
            .padding(.bottom, 2)

            if viewModel.prayers.isEmpty && viewModel.isLoading {
                HStack(spacing: 9) {
                    ProgressView().tint(accent)
                    Text("Loading prayer times…")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                }
                .padding(.vertical, 12)
            } else if viewModel.prayers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(AppLanguage.localizedDynamic(viewModel.errorMessage ?? "Prayer times are temporarily unavailable."))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                    Button("Try again") { Task { await viewModel.refresh() } }
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .tint(accent)
                }
                .padding(.vertical, 8)
            } else {
                ForEach(viewModel.prayers) { prayer in
                    PrayerRow(
                        prayer: prayer,
                        displayTime: viewModel.displayTime(prayer.time, use24HourClock: uses24HourClock),
                        isNext: prayer.name == viewModel.nextPrayerName
                    )
                }
            }
        }
        .padding(16)
        .readableMaterial(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.15), lineWidth: 1))
    }
}
