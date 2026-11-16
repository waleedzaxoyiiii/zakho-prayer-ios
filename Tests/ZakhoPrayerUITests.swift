import XCTest

final class ZakhoPrayerUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launch()
    }

    func testFullScreenAndLiveClockFormat() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15), "The home screen must render without waiting for the network.")
        XCTAssertEqual(app.frame.width, 428, accuracy: 1, "Run only on iPhone 13 Pro Max.")
        XCTAssertEqual(app.frame.height, 926, accuracy: 1, "The app must use the full modern iPhone viewport.")
        XCTAssertEqual(home.frame.width, 428, accuracy: 1)
        XCTAssertGreaterThan(home.frame.height, 800, "The scroll area must not use the legacy 320 × 480 viewport.")
        capture("01-full-screen-startup")

        let nextTime = app.staticTexts["next-prayer-time"]
        let hasLiveTime = NSPredicate(format: "label MATCHES %@", "[0-9]{1,2}:[0-9]{2}(\\s*[AP]M)?")
        expectation(for: hasLiveTime, evaluatedWith: nextTime)
        waitForExpectations(timeout: 55)

        setClock24Hour(false)
        XCTAssertTrue(nextTime.waitForExistence(timeout: 10))
        XCTAssertNotNil(nextTime.label.range(of: "[0-9]{1,2}:[0-9]{2}\\s*[AP]M", options: .regularExpression), "Next prayer did not switch to 12-hour time: \(nextTime.label)")
        assertPrayerRows(use24Hour: false)
        home.swipeDown()
        capture("02-twelve-hour-home")

        setClock24Hour(true)
        XCTAssertTrue(nextTime.waitForExistence(timeout: 10))
        XCTAssertNotNil(nextTime.label.range(of: "^[0-9]{2}:[0-9]{2}$", options: .regularExpression))
        assertPrayerRows(use24Hour: true)
        home.swipeDown()
        capture("03-twenty-four-hour-home")
    }

    private func setClock24Hour(_ enabled: Bool) {
        let home = app.scrollViews["prayer-home-screen"]
        for _ in 0..<3 where !app.buttons["Open prayer and scene settings"].isHittable {
            home.swipeDown()
        }
        app.buttons["Open prayer and scene settings"].tap()
        let toggle = app.switches["Use 24-hour clock"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        if (toggle.value as? String == "1") != enabled {
            // SwiftUI exposes the full Form row as the switch's frame. Its
            // center is label text; target the actual trailing switch control.
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        let changed = NSPredicate(format: "value == %@", enabled ? "1" : "0")
        expectation(for: changed, evaluatedWith: toggle)
        waitForExpectations(timeout: 5)
        capture(enabled ? "settings-24-hour" : "settings-12-hour")
        app.buttons["Done"].tap()
    }

    private func assertPrayerRows(use24Hour: Bool) {
        let home = app.scrollViews["prayer-home-screen"]
        for name in ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"] {
            let row = app.descendants(matching: .any).matching(identifier: "prayer-row-\(name)").firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 10), "Missing live prayer row: \(name)")
            if !row.isHittable { home.swipeUp() }
            let containsAMPM = row.label.range(of: "[0-9]{1,2}:[0-9]{2}\\s*[AP]M", options: .regularExpression) != nil
            XCTAssertEqual(containsAMPM, !use24Hour, "Clock-format mismatch for \(name): \(row.label)")
        }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
