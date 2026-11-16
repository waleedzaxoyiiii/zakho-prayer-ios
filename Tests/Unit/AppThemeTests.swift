import XCTest
@testable import ZakhoPrayer

final class AppThemeTests: XCTestCase {
    private let widgetDefaults = UserDefaults(suiteName: SharedWidgetWeatherStore.appGroupIdentifier)!

    override func tearDown() {
        widgetDefaults.removeObject(forKey: AppAccentColor.preferenceKey)
        super.tearDown()
    }

    func testColorFallbackUsesGoldForUnknownName() {
        XCTAssertEqual(AppAccentColor.color(named: "not-a-palette-color"), AppAccentColor.gold.color)
    }

    func testPaletteContainsExactlyFiveNamedColors() {
        XCTAssertEqual(AppAccentColor.allCases.map(\.rawValue), ["gold", "blue", "green", "purple", "rose"])
        XCTAssertEqual(Set(AppAccentColor.allCases.map { AppAccentColor.color(named: $0.rawValue) }),
                       Set(AppAccentColor.allCases.map(\.color)))
    }

    func testSyncWidgetsStoresValidPaletteValue() {
        AppAccentColor.syncWidgets(named: AppAccentColor.rose.rawValue)
        XCTAssertEqual(widgetDefaults.string(forKey: AppAccentColor.preferenceKey), "rose")
    }

    func testSyncWidgetsFallsBackToGoldForInvalidValue() {
        AppAccentColor.syncWidgets(named: "invalid")
        XCTAssertEqual(widgetDefaults.string(forKey: AppAccentColor.preferenceKey), "gold")
    }
}
