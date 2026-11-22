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



enum AppDisplayMode: String, CaseIterable, Identifiable {
    case dark
    case normal

    static let preferenceKey = "app.displayMode"
    static let defaultValue: AppDisplayMode = .dark

    var id: String { rawValue }
    var colorScheme: ColorScheme { self == .dark ? .dark : .light }

    func title(language: String) -> String {
        if language == "ar" {
            return self == .dark ? "داكن" : "فاتح"
        }
        return self == .dark ? "Dark" : "Light"
    }
}

/// Keeps the existing localized time string while making its meridiem suffix
/// readable when the surrounding time label uses a dimmed foreground style.
func amPMContrastedText(_ value: String) -> Text {
    guard let suffix = value.range(of: #"\s(?:AM|PM|ص|م)$"#, options: .regularExpression) else {
        return Text(value)
    }
    return Text(value[..<suffix.lowerBound]) + Text(value[suffix]).foregroundStyle(.white)
}


/// Keeps white foreground content readable when Light mode makes SwiftUI materials light.
/// The overlay is clipped to the control/card shape, so photographic backgrounds remain visible.
private struct ReadableMaterialModifier<S: Shape>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let shape: S
    let lightOverlayOpacity: Double

    func body(content: Content) -> some View {
        content
            .background {
                shape.fill(.ultraThinMaterial)
                    .overlay {
                        shape.fill(colorScheme == .light ? Color.black.opacity(lightOverlayOpacity) : .clear)
                    }
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    func readableMaterial<S: Shape>(in shape: S, lightOverlayOpacity: Double = 0.65) -> some View {
        modifier(ReadableMaterialModifier(shape: shape, lightOverlayOpacity: lightOverlayOpacity))
    }

    func readableMaterial(lightOverlayOpacity: Double = 0.65) -> some View {
        readableMaterial(in: Rectangle(), lightOverlayOpacity: lightOverlayOpacity)
    }

    /// Card treatment for non-Prayer screens. Unlike `readableMaterial`, this
    /// intentionally uses a clean system-light surface in Light mode while
    /// retaining the existing material treatment in Dark mode.
    func lightModeReadableMaterial<S: Shape>(in shape: S) -> some View {
        modifier(LightModeReadableMaterialModifier(shape: shape))
    }

    func lightModeReadableMaterial() -> some View {
        lightModeReadableMaterial(in: Rectangle())
    }
}

private struct LightModeReadableMaterialModifier<S: Shape>: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let shape: S

    func body(content: Content) -> some View {
        content
            .background {
                Group {
                    if colorScheme == .light {
                        shape.fill(Color(uiColor: .secondarySystemBackground))
                    } else {
                        shape.fill(.ultraThinMaterial)
                    }
                }
                .allowsHitTesting(false)
            }
    }
}
