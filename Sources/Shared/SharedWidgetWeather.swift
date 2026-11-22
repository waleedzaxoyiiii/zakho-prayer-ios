import Foundation

enum AppLanguage {
    static let preferenceKey = "app.language"

    static var identifier: String {
        let standard = UserDefaults.standard.string(forKey: preferenceKey)
        let shared = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)?.string(forKey: preferenceKey)
        return (standard ?? shared ?? "en").hasPrefix("ar") ? "ar" : "en"
    }

    static var isArabic: Bool { identifier == "ar" }

    static func text(english: String, arabic: String) -> String {
        isArabic ? arabic : english
    }

    static func prayerName(_ englishName: String) -> String {
        guard isArabic else { return englishName }
        switch englishName {
        case "Fajr": return "الفجر"
        case "Dhuhr": return "الظهر"
        case "Asr": return "العصر"
        case "Maghrib": return "المغرب"
        case "Isha": return "العشاء"
        case "Unavailable": return "غير متاح"
        case "Prayer times unavailable": return "أوقات الصلاة غير متاحة"
        case "Open ZBang": return "افتح ZBang"
        default: return englishName
        }
    }

    static func countdown(_ value: String) -> String {
        guard isArabic else { return value }
        switch value {
        case "Less than a minute": return "أقل من دقيقة"
        case "Loading prayer times": return "جارٍ تحميل أوقات الصلاة"
        case "Prayer times unavailable": return "أوقات الصلاة غير متاحة"
        default:
            return value
                .replacingOccurrences(of: "d", with: " ي")
                .replacingOccurrences(of: "h", with: " س")
                .replacingOccurrences(of: "m", with: " د")
                .trimmingCharacters(in: .whitespaces)
        }
    }

    static func localizedDynamic(_ value: String) -> String {
        guard isArabic else { return value }
        let fixed: [String: String] = [
            "Check notification permission in Settings.": "تحقق من إذن الإشعارات في الإعدادات.",
            "iOS could not request notification permission. Check iPhone Settings.": "تعذر على iOS طلب إذن الإشعارات. تحقق من إعدادات iPhone.",
            "Updating the next 12 days of Zakho prayer reminders…": "جارٍ تحديث تذكيرات الصلاة في زاخو للأيام الـ12 القادمة…",
            "No adjustment": "من دون تعديل",
            "Off": "متوقف",
            "Prayer times could not be refreshed. Check your connection and try again.": "تعذر تحديث أوقات الصلاة. تحقق من اتصالك وحاول مرة أخرى.",
            "Weather refresh failed. The last successful reading is kept when available.": "تعذر تحديث الطقس. سيُحتفظ بآخر قراءة ناجحة إن توفرت.",
            "Estimate unavailable · tap refresh": "التقدير غير متاح · اضغط للتحديث",
            "Prayer times are temporarily unavailable.": "أوقات الصلاة غير متاحة مؤقتًا.",
            "Open app to retry": "افتح التطبيق لإعادة المحاولة",
            "Open app to load": "افتح التطبيق للتحميل",
            "Open app to load prayer times": "افتح التطبيق لتحميل أوقات الصلاة",
            "time unavailable": "الوقت غير متاح",
            "The live compass is off. Enable it to align the arrow.": "البوصلة المباشرة متوقفة. فعّلها لمحاذاة السهم.",
            "A compass sensor is not available on this device.": "مستشعر البوصلة غير متاح على هذا الجهاز.",
            "Allow location while using the app to calibrate true north.": "اسمح باستخدام الموقع أثناء استعمال التطبيق لمعايرة الشمال الحقيقي.",
            "Calibrating true north…": "جارٍ معايرة الشمال الحقيقي…",
            "Location access is off. You can still use the Qibla bearing shown above.": "الوصول إلى الموقع متوقف. لا يزال بإمكانك استخدام اتجاه القبلة الموضح أعلاه.",
            "The live compass is unavailable. Use the Qibla bearing shown above.": "البوصلة المباشرة غير متاحة. استخدم اتجاه القبلة الموضح أعلاه.",
            "Move away from magnets and recalibrate the compass.": "ابتعد عن المغناطيسات ثم أعد معايرة البوصلة.",
            "Waiting for a location fix to calibrate true north…": "بانتظار تحديد الموقع لمعايرة الشمال الحقيقي…",
            "Live compass · true north": "بوصلة مباشرة · الشمال الحقيقي",
            "Compass calibration is unavailable. Use the Qibla bearing shown above.": "معايرة البوصلة غير متاحة. استخدم اتجاه القبلة الموضح أعلاه.",
            "iOS will ask for permission when you enable prayer reminders.": "سيطلب iOS الإذن عند تفعيل تذكيرات الصلاة.",
            "Notifications are off in iPhone Settings. Reminders are paused until you allow them.": "الإشعارات متوقفة في إعدادات iPhone. أُوقفت التذكيرات حتى تسمح بها.",
            "Prayer reminders are off. iOS provisional permission delivers quietly when enabled.": "تذكيرات الصلاة متوقفة. عند تفعيلها، يسلّمها إذن iOS المؤقت بصمت.",
            "Prayer reminders are off. Choose your preferences, then enable them when ready.": "تذكيرات الصلاة متوقفة. اختر تفضيلاتك ثم فعّلها عندما تكون مستعدًا.",
            "Alerts are disabled in iPhone Settings. Reminders may only appear in Notification Center.": "التنبيهات معطّلة في إعدادات iPhone. قد تظهر التذكيرات في مركز الإشعارات فقط.",
            "Alerts are allowed, but sounds are disabled in iPhone Settings.": "التنبيهات مسموح بها، لكن الأصوات معطّلة في إعدادات iPhone.",
            "Notifications are allowed. iPhone Focus, Silent mode, and volume can still affect delivery.": "الإشعارات مسموح بها. قد يؤثر وضع التركيز أو الصامت أو مستوى الصوت في iPhone على وصولها.",
            "iOS provisional permission delivers quietly, without banners or sounds.": "يسلّم إذن iOS المؤقت الإشعارات بصمت، من دون لافتات أو أصوات.",
            "Temporary notification permission is active.": "إذن الإشعارات المؤقت نشط.",
            "No iOS notification slots are available. Remove other pending alerts in this app and try again.": "لا تتوفر خانات إشعارات من iOS. أزل تنبيهات أخرى معلّقة في هذا التطبيق ثم حاول مجددًا.",
            "No upcoming reminders selected. Choose a reminder for at least one prayer.": "لم تُحدَّد تذكيرات قادمة. اختر تذكيرًا لصلاة واحدة على الأقل.",
            "Could not refresh prayer reminders. Existing scheduled alerts are kept; open the app while online to retry.": "تعذر تحديث تذكيرات الصلاة. ستبقى التنبيهات المجدولة الحالية؛ افتح التطبيق مع الاتصال بالإنترنت لإعادة المحاولة.",
            "Clear skies": "سماء صافية",
            "Partly cloudy": "غائم جزئياً",
            "Overcast": "غائم كليًا",
            "Cloudy": "غائم",
            "Foggy": "ضباب",
            "Rain": "مطر",
            "Snow": "ثلج",
            "Thunderstorm": "عاصفة رعدية"
        ]
        if let translated = fixed[value] { return translated }
        let updatingPrefix = "Updating the next "
        let updatingSuffix = " prayer reminders…"
        if value.hasPrefix(updatingPrefix), value.hasSuffix(updatingSuffix) {
            let details = value.dropFirst(updatingPrefix.count).dropLast(updatingSuffix.count)
            let parts = String(details).components(separatedBy: " days of ")
            if parts.count == 2 {
                return "جارٍ تحديث تذكيرات الصلاة في \(parts[1]) للأيام الـ\(parts[0]) القادمة…"
            }
        }
        if value.hasPrefix("Scheduled ") {
            let numbers = value.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
            if numbers.count >= 3 {
                return "تمت جدولة \(numbers[0]) من \(numbers[1]) تذكيرًا. تعذر جدولة \(numbers[2])؛ تحقق من إعدادات إشعارات iPhone."
            }
        }
        if value.hasPrefix("Test notification scheduled for ") {
            let suffix = value.replacingOccurrences(of: "Test notification scheduled for ", with: "")
            let delay = suffix.components(separatedBy: ".").first ?? suffix
            let localizedDelay = delay.replacingOccurrences(of: "seconds", with: "ثوانٍ").replacingOccurrences(of: "second", with: "ثانية").replacingOccurrences(of: "minutes", with: "دقائق").replacingOccurrences(of: "minute", with: "دقيقة")
            return "تمت جدولة إشعار تجريبي بعد \(localizedDelay)."
        }
        if value.hasPrefix("At prayer time · ") {
            return value.replacingOccurrences(of: "At prayer time · Sound", with: "في وقت الصلاة · صوت")
                .replacingOccurrences(of: "At prayer time · Silent", with: "في وقت الصلاة · صامت")
        }
        return value
    }
}

struct SharedWeatherHour: Codable, Equatable, Identifiable {
    let time: Date
    let temperatureCelsius: Double
    let weatherCode: Int
    let precipitationProbability: Int?
    let precipitationMillimeters: Double?
    let cloudCoverPercent: Int?
    let windSpeedKmh: Double?

    var id: Date { time }
}

struct SharedWidgetWeather: Codable, Equatable {
    let locationName: String
    let temperatureCelsius: Double
    let apparentTemperatureCelsius: Double?
    let humidityPercent: Int
    let windSpeedKmh: Double
    let windDirectionDegrees: Double?
    let precipitationMillimeters: Double?
    let cloudCoverPercent: Int?
    let weatherCode: Int
    let isDay: Bool
    let highCelsius: Double?
    let lowCelsius: Double?
    let hourlyForecast: [SharedWeatherHour]
    let lastUpdated: Date
    let sourceName: String?
    let sourceKind: String?
    let requestedCoordinates: String?
    let resolvedCoordinates: String?
    let modelValidAt: Date?
    var cityID: String? = nil
    var timeZoneIdentifier: String? = nil
}

enum SharedWidgetWeatherStore {
    static let appGroupIdentifier = "group.com.waleedzaxoy.zakhoprayer"
    private static let weatherKeyPrefix = "widget.weather.snapshot.v3."
    private static let legacyWeatherKey = "widget.weather.snapshot.v2"
    private static let oldestWeatherKey = "widget.weather.snapshot.v1"

    static func load() -> SharedWidgetWeather? {
        load(for: PrayerCityStore.load())
    }

    static func load(for city: PrayerCity) -> SharedWidgetWeather? {
        guard let defaults = UserDefaults(suiteName: appGroupIdentifier) else { return nil }
        if let data = defaults.data(forKey: weatherKeyPrefix + city.cacheKey),
           let weather = try? JSONDecoder().decode(SharedWidgetWeather.self, from: data),
           weather.cityID == city.id,
           weather.timeZoneIdentifier == city.timeZoneIdentifier {
            return weather
        }
        guard city.isZakho else { return nil }
        for key in [legacyWeatherKey, oldestWeatherKey] {
            if let data = defaults.data(forKey: key),
               let weather = try? JSONDecoder().decode(SharedWidgetWeather.self, from: data),
               weather.cityID == nil || weather.cityID == city.id {
                return weather
            }
        }
        return nil
    }

    @discardableResult
    static func save(_ weather: SharedWidgetWeather) -> Bool {
        save(weather, for: PrayerCityStore.load())
    }

    @discardableResult
    static func save(_ weather: SharedWidgetWeather, for city: PrayerCity) -> Bool {
        guard weather.cityID == city.id,
              weather.timeZoneIdentifier == city.timeZoneIdentifier,
              let defaults = UserDefaults(suiteName: appGroupIdentifier),
              let data = try? JSONEncoder().encode(weather) else { return false }
        defaults.set(data, forKey: weatherKeyPrefix + city.cacheKey)
        return true
    }

    static func cachedWeather(for city: PrayerCity = PrayerCityStore.load(), maxAge: TimeInterval, now: Date = Date()) -> SharedWidgetWeather? {
        guard let weather = load(for: city) else { return nil }
        let age = now.timeIntervalSince(weather.lastUpdated)
        return age >= 0 && age <= maxAge ? weather : nil
    }
}

struct SharedWidgetPrayerSettings: Codable, Equatable {
    let calculationMethod: Int
    let asrSchool: Int
    let uses24HourClock: Bool
    let offsetMinutes: [String: Int]

    static let standard = SharedWidgetPrayerSettings(calculationMethod: 3, asrSchool: 0, uses24HourClock: true, offsetMinutes: [:])
}

struct SharedPrayerSnapshot: Codable, Equatable {
    let dayKey: String
    let calculationMethod: Int
    let asrSchool: Int
    let prayers: [SharedPrayer]
    let cityID: String?
    let timeZoneIdentifier: String?

    init(dayKey: String, calculationMethod: Int, asrSchool: Int, prayers: [SharedPrayer], cityID: String? = nil, timeZoneIdentifier: String? = nil) {
        self.dayKey = dayKey
        self.calculationMethod = calculationMethod
        self.asrSchool = asrSchool
        self.prayers = prayers
        self.cityID = cityID
        self.timeZoneIdentifier = timeZoneIdentifier
    }

    struct SharedPrayer: Codable, Equatable {
        let name: String
        let rawTime: String
    }
}

enum SharedWidgetPrayerSettingsStore {
    private static let settingsKey = "widget.prayer.settings.v1"

    static func load() -> SharedWidgetPrayerSettings {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = defaults.data(forKey: settingsKey),
              let settings = try? JSONDecoder().decode(SharedWidgetPrayerSettings.self, from: data) else { return .standard }
        return settings
    }

    @discardableResult
    static func save(_ settings: SharedWidgetPrayerSettings) -> Bool {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = try? JSONEncoder().encode(settings) else { return false }
        defaults.set(data, forKey: settingsKey)
        return true
    }
}

enum SharedWidgetAppearanceStore {
    private static let circularPrayerLayoutKey = "widget.lock-screen.circular-layout"
    private static let rectangularPrayerLayoutKey = "widget.lock-screen.rectangular-layout"

    static var circularPrayerLayout: String {
        value(forKey: circularPrayerLayoutKey, allowed: ["progress", "time"], fallback: "progress")
    }

    static var rectangularPrayerLayout: String {
        value(forKey: rectangularPrayerLayoutKey, allowed: ["next", "schedule"], fallback: "next")
    }

    private static func value(forKey key: String, allowed: Set<String>, fallback: String) -> String {
        guard let value = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)?.string(forKey: key),
              allowed.contains(value) else { return fallback }
        return value
    }
}

enum SharedPrayerSnapshotStore {
    private static let keyPrefix = "widget.prayer.snapshot.v2."
    private static let legacyKeyPrefix = "widget.prayer.snapshot.v1."

    static func dayKey(for date: Date, timeZone: TimeZone = PrayerCity.defaultZakho.timeZone) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func load(for date: Date, method: Int, school: Int, city: PrayerCity = .defaultZakho) -> SharedPrayerSnapshot? {
        load(dayKey: dayKey(for: date, timeZone: city.timeZone), method: method, school: school, city: city)
    }

    static func load(dayKey: String, method: Int, school: Int, city: PrayerCity = .defaultZakho) -> SharedPrayerSnapshot? {
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = defaults.data(forKey: key(for: dayKey, method: method, school: school, city: city)) ?? legacyData(for: defaults, dayKey: dayKey, method: method, school: school, city: city) else { return nil }
        guard let snapshot = try? JSONDecoder().decode(SharedPrayerSnapshot.self, from: data),
              snapshot.dayKey == dayKey,
              snapshot.calculationMethod == method,
              snapshot.asrSchool == school,
              snapshot.cityID == nil ? city.isZakho : snapshot.cityID == city.id,
              snapshot.timeZoneIdentifier == nil ? city.isZakho : snapshot.timeZoneIdentifier == city.timeZoneIdentifier else { return nil }
        return snapshot
    }

    @discardableResult
    static func save(_ prayers: [SharedPrayerSnapshot.SharedPrayer], for date: Date, method: Int, school: Int, city: PrayerCity = .defaultZakho) -> Bool {
        let snapshot = SharedPrayerSnapshot(dayKey: dayKey(for: date, timeZone: city.timeZone), calculationMethod: method, asrSchool: school, prayers: prayers, cityID: city.id, timeZoneIdentifier: city.timeZoneIdentifier)
        guard let defaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier),
              let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: key(for: snapshot.dayKey, method: method, school: school, city: city))
        return true
    }

    static func prayers(from snapshot: SharedPrayerSnapshot, offsets: [String: Int]) -> [SharedPrayerSnapshot.SharedPrayer] {
        snapshot.prayers.compactMap { item in
            guard let adjusted = adjustedTime(item.rawTime, by: offsets[item.name] ?? 0) else { return nil }
            return .init(name: item.name, rawTime: adjusted)
        }
    }

    private static func key(for dayKey: String, method: Int, school: Int, city: PrayerCity) -> String {
        "\(keyPrefix)\(city.cacheKey).\(dayKey).m\(method).s\(school)"
    }

    private static func legacyData(for defaults: UserDefaults, dayKey: String, method: Int, school: Int, city: PrayerCity) -> Data? {
        guard city.isZakho else { return nil }
        return defaults.data(forKey: "\(legacyKeyPrefix)\(dayKey).m\(method).s\(school)")
    }

    static func adjustedTime(_ time: String, by minutes: Int) -> String? {
        let parts = time.split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        let total = ((hour * 60 + minute + minutes) % 1440 + 1440) % 1440
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
