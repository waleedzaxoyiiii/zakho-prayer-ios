import SwiftUI
import Foundation

/// One palette for every custom control and both WidgetKit extensions.
enum AppAccentColor: String, CaseIterable, Identifiable {
    case gold, blue, green, purple, rose
    static let preferenceKey = "app.accentColor"
    var id: String { rawValue }

    var color: Color {
        switch self {
        case .gold: return Color(red: 1.0, green: 0.83, blue: 0.56)
        case .blue: return Color(red: 0.40, green: 0.69, blue: 0.98)
        case .green: return Color(red: 0.35, green: 0.82, blue: 0.61)
        case .purple: return Color(red: 0.72, green: 0.58, blue: 0.98)
        case .rose: return Color(red: 0.98, green: 0.44, blue: 0.60)
        }
    }

    func title(language: String) -> String {
        let english = ["Gold", "Blue", "Green", "Purple", "Rose"]
        let arabic = ["ذهبي", "أزرق", "أخضر", "بنفسجي", "وردي"]
        let index = Self.allCases.firstIndex(of: self) ?? 0
        return language == "ar" ? arabic[index] : english[index]
    }

    static func color(named name: String) -> Color {
        (AppAccentColor(rawValue: name) ?? .gold).color
    }

    static var widgetColor: Color {
        color(named: UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)?
            .string(forKey: preferenceKey) ?? gold.rawValue)
    }

    /// The app's existing preference stays authoritative, including after upgrading.
    static func syncWidgets(named name: String) {
        let resolved = (AppAccentColor(rawValue: name) ?? .gold).rawValue
        UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)?
            .set(resolved, forKey: preferenceKey)
    }
}

private struct AppAccentKey: EnvironmentKey {
    static let defaultValue = AppAccentColor.gold.color
}

extension EnvironmentValues {
    var appAccent: Color {
        get { self[AppAccentKey.self] }
        set { self[AppAccentKey.self] = newValue }
    }
}
