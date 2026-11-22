import SwiftUI
import CoreLocation
import Combine

private struct LegacyMainTabBar: View {
    @Environment(\.appAccent) private var accent
    @Binding var selection: MainTab

    var body: some View {
        HStack(spacing: 2) {
            ForEach(MainTab.allCases) { tab in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { selection = tab }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: selection == tab ? tab.selectedSymbol : tab.symbol)
                            .font(.system(size: 17, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(selection == tab ? accent : .primary.opacity(0.68))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityIdentifier("tab-\(tab.rawValue)")
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 7)
        .padding(.bottom, 4)
        .lightModeReadableMaterial()
        .overlay(alignment: .top) {
            Rectangle().fill(.primary.opacity(0.12)).frame(height: 0.5)
        }
    }
}

enum MainTab: String, CaseIterable, Identifiable, Hashable {
    case prayer
    case duas
    case qibla
    case tasbeeh
    case tracker

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: return AppLanguage.text(english: "Prayer", arabic: "الصلاة")
        case .duas: return AppLanguage.text(english: "Duas", arabic: "الأدعية")
        case .qibla: return AppLanguage.text(english: "Qibla", arabic: "القبلة")
        case .tasbeeh: return AppLanguage.text(english: "Tasbeeh", arabic: "التسبيح")
        case .tracker: return AppLanguage.text(english: "Tracker", arabic: "المتابعة")
        }
    }

    var symbol: String {
        switch self {
        case .prayer: return "clock"
        case .duas: return "book.closed"
        case .qibla: return "location.north.circle"
        case .tasbeeh: return "circle.grid.3x3"
        case .tracker: return "checkmark.circle"
        }
    }

    var selectedSymbol: String {
        switch self {
        case .prayer: return "clock.fill"
        case .duas: return "book.closed.fill"
        case .qibla: return "location.north.circle.fill"
        case .tasbeeh: return "circle.grid.3x3.fill"
        case .tracker: return "checkmark.circle.fill"
        }
    }
}

struct FeaturePage: View {
    let tab: MainTab
    var trackerStore: PrayerTrackerStore?

    var body: some View {
        switch tab {
        case .prayer:
            EmptyView()
        case .duas:
            DailyDuasPage()
        case .qibla:
            QiblaPage()
        case .tasbeeh:
            PersistentTasbeehPage()
        case .tracker:
            PrayerTrackerPage(store: trackerStore ?? PrayerTrackerStore())
        }
    }
}

private struct FeaturePageHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 29, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.primary.opacity(0.70))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 3)
    }
}

private struct DuasPage: View {
    @Environment(\.appAccent) private var accent
    private let duas: [DuaItem] = [
        DuaItem(title: "For goodness in this life and the next", transliteration: "Rabbana atina fid-dunya hasanatan wa fil-akhirati hasanatan.", meaning: "Our Lord, grant us good in this world and good in the Hereafter.", reference: "Quran 2:201"),
        DuaItem(title: "For knowledge", transliteration: "Rabbi zidni ilma.", meaning: "My Lord, increase me in knowledge.", reference: "Quran 20:114"),
        DuaItem(title: "After prayer", transliteration: "Allahumma anta as-salam wa minka as-salam.", meaning: "O Allah, You are Peace, and from You is peace.", reference: "Sahih Muslim 591"),
        DuaItem(title: "Before sleep", transliteration: "Bismika Allahumma amutu wa ahya.", meaning: "In Your name, O Allah, I die and I live.", reference: "Sahih al-Bukhari 6324")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 13) {
                FeaturePageHeader(title: "Daily duas", subtitle: "A few words to carry through the day")
                ForEach(duas) { dua in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(dua.title)
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 6)
                            Text(dua.reference.uppercased())
                                .font(.system(size: 8, weight: .bold, design: .rounded))
                                .tracking(0.7)
                                .foregroundStyle(accent)
                        }
                        Text(dua.transliteration)
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.94))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(dua.meaning)
                            .font(.system(size: 13, weight: .regular, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.72))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(15)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lightModeReadableMaterial(in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(.primary.opacity(0.13), lineWidth: 1))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct DuaItem: Identifiable {
    let title: String
    let transliteration: String
    let meaning: String
    let reference: String
    var id: String { title }
}

private struct QiblaPage: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject private var viewModel: PrayerViewModel
    @StateObject private var compass = QiblaCompassManager()

    private var qiblaBearing: Double {
        let latitude = viewModel.city.latitude * .pi / 180
        let longitude = viewModel.city.longitude * .pi / 180
        let kaabaLatitude = 21.4225 * .pi / 180
        let kaabaLongitude = 39.8262 * .pi / 180
        let deltaLongitude = kaabaLongitude - longitude
        let y = sin(deltaLongitude)
        let x = cos(latitude) * tan(kaabaLatitude) - sin(latitude) * cos(deltaLongitude)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    private var relativeBearing: Double {
        guard let heading = compass.trueHeading else { return qiblaBearing }
        return (qiblaBearing - heading + 360).truncatingRemainder(dividingBy: 360)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                FeaturePageHeader(title: "Qibla", subtitle: "Direction from \(viewModel.city.displayName) to the Kaaba")

                VStack(spacing: 15) {
                    ZStack {
                        Circle()
                            .fill(.primary.opacity(0.07))
                            .overlay(Circle().strokeBorder(.primary.opacity(0.18), lineWidth: 1))
                            .frame(width: 248, height: 248)
                        Circle()
                            .stroke(.primary.opacity(0.11), lineWidth: 1)
                            .frame(width: 205, height: 205)
                        ForEach(0..<12, id: \.self) { tick in
                            Capsule()
                                .fill(.primary.opacity(tick.isMultiple(of: 3) ? 0.62 : 0.28))
                                .frame(width: tick.isMultiple(of: 3) ? 2 : 1, height: tick.isMultiple(of: 3) ? 11 : 6)
                                .offset(y: -110)
                                .rotationEffect(.degrees(Double(tick) * 30))
                        }
                        Text("N")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.80))
                            .offset(y: -91)
                        Text("E")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.62))
                            .offset(x: 91)
                        Text("S")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.62))
                            .offset(y: 91)
                        Text("W")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.62))
                            .offset(x: -91)

                        Image(systemName: "location.north.fill")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(accent)
                            .shadow(color: accent.opacity(0.35), radius: 12)
                            .offset(y: -61)
                            .rotationEffect(.degrees(relativeBearing))
                            .animation(.easeInOut(duration: 0.25), value: relativeBearing)

                        Circle().fill(.primary).frame(width: 7, height: 7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 5)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Qibla direction, \(Int(qiblaBearing.rounded())) degrees from true north")

                    Text("\(Int(qiblaBearing.rounded()))°")
                        .font(.system(size: 39, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                    Text(compass.trueHeading == nil ? "From true north · \(viewModel.city.name)" : "Turn the arrow toward the Kaaba")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.75))
                        Text(AppLanguage.localizedDynamic(compass.status))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.66))
                        .multilineTextAlignment(.center)

                    Button {
                        compass.start()
                    } label: {
                        Label(compass.isRunning ? "Calibrating compass…" : "Enable live compass", systemImage: "location.north.line.fill")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 0.10, green: 0.11, blue: 0.13))
                            .padding(.horizontal, 19)
                            .padding(.vertical, 12)
                            .background(accent, in: Capsule())
                    }
                    .disabled(compass.isRunning)
                    .accessibilityIdentifier("enable-live-qibla-compass")
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .lightModeReadableMaterial(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.primary.opacity(0.14), lineWidth: 1))

                Text("The compass uses your device's heading and a brief location fix for true north. The Qibla bearing, prayer times, and weather follow the selected city.")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.67))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 3)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .onDisappear { compass.stop() }
    }
}

@MainActor
private final class QiblaCompassManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var trueHeading: Double?
    @Published private(set) var status = "The live compass is off. Enable it to align the arrow."
    @Published private(set) var isRunning = false

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 2
        manager.distanceFilter = 100
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func start() {
        guard CLLocationManager.headingAvailable() else {
            status = "A compass sensor is not available on this device."
            return
        }

        switch manager.authorizationStatus {
        case .notDetermined:
            status = "Allow location while using the app to calibrate true north."
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            isRunning = true
            status = "Calibrating true north…"
            manager.startUpdatingLocation()
            manager.startUpdatingHeading()
        case .denied, .restricted:
            status = "Location access is off. You can still use the Qibla bearing shown above."
        @unknown default:
            status = "The live compass is unavailable. Use the Qibla bearing shown above."
        }
    }

    func stop() {
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        isRunning = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
            isRunning = true
            status = "Calibrating true north…"
            manager.startUpdatingLocation()
            manager.startUpdatingHeading()
        } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            isRunning = false
            status = "Location access is off. You can still use the Qibla bearing shown above."
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else {
            status = "Move away from magnets and recalibrate the compass."
            return
        }
        guard newHeading.trueHeading >= 0 else {
            status = "Waiting for a location fix to calibrate true north…"
            return
        }
        trueHeading = newHeading.trueHeading
        status = "Live compass · true north"
        manager.stopUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        status = "Compass calibration is unavailable. Use the Qibla bearing shown above."
        isRunning = false
    }
}

private struct TasbeehPage: View {
    @Environment(\.appAccent) private var accent
    @AppStorage("tasbeeh.count") private var count = 0
    @AppStorage("tasbeeh.target") private var target = 33

    private var progress: Double {
        guard target > 0 else { return 0 }
        return Double(count % target) / Double(target)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 15) {
                FeaturePageHeader(title: "Tasbeeh", subtitle: "A simple counter, saved on this device")

                VStack(spacing: 17) {
                    HStack(spacing: 10) {
                        targetButton(33)
                        targetButton(100)
                    }
                    .padding(.top, 5)

                    ZStack {
                        Circle().stroke(.primary.opacity(0.12), lineWidth: 9)
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 3) {
                            Text("\(count)")
                                .font(.system(size: 52, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.primary)
                                .contentTransition(.numericText())
                                .accessibilityIdentifier("tasbeeh-count")
                            Text("OF \(target)")
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .tracking(1.5)
                                .foregroundStyle(.primary.opacity(0.62))
                        }
                    }
                    .frame(width: 220, height: 220)
                    .padding(.vertical, 5)

                    Button {
                        count += 1
                    } label: {
                        Text("Tap to count")
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 0.10, green: 0.11, blue: 0.13))
                            .frame(maxWidth: .infinity)
                            .frame(height: 55)
                            .background(accent, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    }
                    .accessibilityLabel("Increase tasbeeh count")
                    .accessibilityIdentifier("increase-tasbeeh-count")

                    Button {
                        count = 0
                    } label: {
                        Label("Reset count", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.78))
                    }
                    .accessibilityIdentifier("reset-tasbeeh-count")
                }
                .padding(19)
                .frame(maxWidth: .infinity)
                .lightModeReadableMaterial(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.primary.opacity(0.14), lineWidth: 1))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    private func targetButton(_ value: Int) -> some View {
        Button {
            target = value
        } label: {
            Text("Target \(value)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(target == value ? Color(red: 0.10, green: 0.11, blue: 0.13) : .primary.opacity(0.82))
                .padding(.horizontal, 15)
                .padding(.vertical, 9)
                .background(target == value ? accent : .primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct WeatherSourceDetails: View {
    let weather: WeatherSnapshot?
    let city: PrayerCity
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Weather for \(city.displayName)", systemImage: "location.fill")
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                        Text("Requested location: \(coordinateLabel) · \(city.name) local time (\(utcOffsetLabel))")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }

                    GroupBox("What the temperature means") {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("Air temperature is the model's estimate of the air at 2 metres above ground. Feels-like (apparent temperature) is a separate calculation that factors in conditions such as wind and humidity; it is not a station thermometer reading.")
                            Text("Open-Meteo provides a gridded model estimate for the selected location, based on its default model selection. It is not a measurement from a local weather station.")
                        }
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    GroupBox("Current data source") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Local Weather Estimate · Open-Meteo")
                                .fontWeight(.semibold)
                            if let weather {
                                Text("Air temperature: \(Int(weather.temperatureCelsius.rounded()))°C")
                                if let feelsLike = weather.apparentTemperatureCelsius {
                                    Text("Feels like: \(Int(feelsLike.rounded()))°C")
                                }
                                if let validAt = weather.modelValidAt {
                                    Text("Model data valid at: \(localTime(validAt)) \(city.name) local time")
                                } else {
                                    Text("Model data time is not provided by the source response.")
                                }
                                Text("Last successful update: \(localDate(weather.lastUpdated)) at \(localTime(weather.lastUpdated)) \(city.name) local time")
                                Text("Relative humidity: \(weather.humidityPercent)%")
                                if let direction = weather.windDirectionDegrees {
                                    Text("Wind: \(Int(weather.windSpeedKmh.rounded())) km/h \(windDirection(direction))")
                                } else {
                                    Text("Wind speed: \(Int(weather.windSpeedKmh.rounded())) km/h")
                                }
                                if let cloudCover = weather.cloudCoverPercent {
                                    Text("Cloud cover: \(cloudCover)%")
                                }
                                if let precipitation = weather.precipitationMillimeters,
                                   precipitation > 0 || weather.condition == .rain || weather.condition == .thunderstorm || weather.condition == .snow {
                                    Text("Current-interval precipitation: \(String(format: "%.1f", precipitation)) mm")
                                }
                                if let high = weather.highCelsius, let low = weather.lowCelsius {
                                    Text("Today's model high / low: \(Int(high.rounded()))°C / \(Int(low.rounded()))°C")
                                }
                                if isStale(weather) {
                                    Text("STALE: this reading is retained from the last successful request; its original update time is shown above.")
                                        .foregroundStyle(.orange)
                                }
                                if let resolved = weather.resolvedCoordinates {
                                    Text("Open-Meteo grid-cell center: \(resolved) · this is a model grid point, not a station location.")
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Text("Weather data is not available yet. Try refreshing after connecting to the internet.")
                            }
                            Text("Open-Meteo's default model-selection behavior is used; this response does not return one named model ID. The current value is a model-grid estimate, not a thermometer measurement.")
                                .padding(.top, 3)
                            Link("Open-Meteo API documentation", destination: URL(string: "https://open-meteo.com/en/docs")!)
                            if city.isZakho {
                                Link("Zakho WMO station 40605 archive", destination: URL(string: "https://meteomanz.com/sy1?l=1&ind=40605")!)
                            }
                            Link("METAR regional observation API", destination: URL(string: "https://aviationweather.gov/data/api/")!)
                        }
                        .font(.system(size: 13, design: .rounded))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    GroupBox("Why another app may differ") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Weather apps can use different model grids, station coverage, elevations, locations, valid times and update cycles. Compare sources for the same selected location and at the same time. A disagreement alone does not show which estimate is closer to the weather at a particular street.")
                            Link("Apple WeatherKit data sources", destination: URL(string: "https://developer.apple.com/weatherkit/data-source-attribution/")!)
                        }
                        .font(.system(size: 13, design: .rounded))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let weather, !weather.hourlyForecast.isEmpty {
                        GroupBox {
                            VStack(alignment: .leading, spacing: 9) {
                                Text(AppLanguage.text(
                                    english: "Precipitation values cover the hour ending at each listed time.",
                                    arabic: "كميات واحتمالات الهطول تخص الساعة المنتهية عند الوقت المعروض."
                                ))
                                .font(.system(size: 11, weight: .regular, design: .rounded))
                                .foregroundStyle(.secondary)
                                ForEach(weather.hourlyForecast.prefix(6)) { hour in
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 7) {
                                            Text(localTime(hour.time))
                                                .frame(width: 65, alignment: .leading)
                                            Image(systemName: WeatherCondition(weatherCode: hour.weatherCode).symbol)
                                                .foregroundStyle(.tint)
                                            Text("\(Int(hour.temperatureCelsius.rounded()))°C")
                                                .monospacedDigit()
                                            Spacer(minLength: 3)
                                            Label(hour.precipitationProbability.map { "\($0)%" } ?? "—", systemImage: "drop.fill")
                                                .labelStyle(.titleAndIcon)
                                        }
                                        Text(hourlyDetail(hour))
                                            .font(.system(size: 11, weight: .regular, design: .rounded))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .font(.system(size: 12, design: .rounded))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } label: {
                            Text(AppLanguage.text(
                                english: "Hourly model forecast",
                                arabic: "التوقعات الساعية للنموذج"
                            ))
                        }
                    }

                }
                .padding(18)
            }
            .navigationTitle("Weather data")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .background(Color(uiColor: .systemBackground).ignoresSafeArea())
        }
    }

    private func localTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AppLanguage.identifier)
        formatter.timeZone = city.timeZone
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

    private func localDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AppLanguage.identifier)
        formatter.timeZone = city.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    private var coordinateLabel: String {
        let latitudeDirection = city.latitude >= 0 ? "N" : "S"
        let longitudeDirection = city.longitude >= 0 ? "E" : "W"
        return String(format: "%.5f° %@, %.5f° %@", abs(city.latitude), latitudeDirection, abs(city.longitude), longitudeDirection)
    }

    private var utcOffsetLabel: String {
        let seconds = city.timeZone.secondsFromGMT(for: Date())
        let sign = seconds >= 0 ? "+" : "−"
        let absoluteMinutes = abs(seconds) / 60
        let hours = absoluteMinutes / 60
        let minutes = absoluteMinutes % 60
        return minutes == 0 ? "UTC\(sign)\(hours)" : String(format: "UTC%@%d:%02d", sign, hours, minutes)
    }

    private func windDirection(_ degrees: Double) -> String {
        let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        let index = Int(((normalized + 22.5) / 45).rounded(.down)) % directions.count
        return directions[index]
    }

    private func isStale(_ weather: WeatherSnapshot) -> Bool {
        let sourceTime = weather.modelValidAt ?? weather.lastUpdated
        return Date().timeIntervalSince(sourceTime) > 45 * 60
    }

    private func hourlyDetail(_ hour: SharedWeatherHour) -> String {
        let amount = hour.precipitationMillimeters.map { String(format: "%.1f", $0) } ?? "—"
        let clouds = hour.cloudCoverPercent.map(String.init) ?? "—"
        let wind = hour.windSpeedKmh.map { String(Int($0.rounded())) } ?? "—"
        return AppLanguage.text(
            english: "Precipitation \(amount) mm · Clouds \(clouds)% · Wind \(wind) km/h",
            arabic: "الهطول \(amount) ملم · الغيوم \(clouds)% · الرياح \(wind) كم/س"
        )
    }
}
