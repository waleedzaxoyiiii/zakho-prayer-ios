import XCTest

final class ZakhoPrayerUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app.launch()
        selectLanguage("en")
    }

    func testFullScreenAndLiveClockFormat() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15), "The home screen must render without waiting for the network.")
        XCTAssertEqual(app.frame.width, 428, accuracy: 1, "Run only on iPhone 13 Pro Max.")
        XCTAssertEqual(app.frame.height, 926, accuracy: 1, "The app must use the full modern iPhone viewport.")
        XCTAssertEqual(home.frame.width, 428, accuracy: 1)
        XCTAssertGreaterThan(home.frame.height, 700, "The home screen remains a full-size scroll view above the four-tab bar.")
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

    func testPrayerNotificationSettingsArePerPrayerAndOffUntilEnabled() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        for _ in 0..<3 where !app.buttons["Open prayer and scene settings"].isHittable {
            home.swipeDown()
        }
        app.buttons["Open prayer and scene settings"].tap()

        let notifications = app.switches["prayer-notifications-toggle"]
        XCTAssertTrue(notifications.waitForExistence(timeout: 10))
        XCTAssertEqual(notifications.value as? String, "0", "Notifications stay off until the user enables them.")
        XCTAssertTrue(app.staticTexts["notification-permission-status"].exists)
        XCTAssertTrue(app.buttons["schedule-test-notification"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "test-notification-delay").firstMatch.exists)
        XCTAssertTrue(app.buttons["Quick setup for all prayers"].exists)
        let settingsForm = app.collectionViews.firstMatch
        XCTAssertTrue(settingsForm.waitForExistence(timeout: 5))
        for name in ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"] {
            let row = app.descendants(matching: .any)
                .matching(identifier: "prayer-reminder-row-\(name)").firstMatch
            for _ in 0..<12 where !row.exists {
                settingsForm.swipeUp()
            }
            XCTAssertTrue(row.waitForExistence(timeout: 5), "Missing notification controls for \(name).")
        }

        for _ in 0..<12 where !notifications.isHittable {
            settingsForm.swipeDown()
        }
        XCTAssertTrue(notifications.isHittable, "Return to the top of notification settings before toggling reminders.")

        notifications.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let appAllowButton = app.alerts.buttons["Allow"]
        if appAllowButton.waitForExistence(timeout: 5) {
            appAllowButton.tap()
        } else {
            let springboardAllowButton = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
            if springboardAllowButton.waitForExistence(timeout: 5) {
                springboardAllowButton.tap()
            }
        }

        let permissionStatus = app.staticTexts["notification-permission-status"]
        let scheduledCount = app.staticTexts["scheduled-reminder-count"]
        if notifications.value as? String == "1" {
            XCTAssertTrue(scheduledCount.waitForExistence(timeout: 10))
            expectation(
                for: NSPredicate(format: "label MATCHES %@", "[1-9][0-9]* upcoming reminders queued"),
                evaluatedWith: scheduledCount
            )
            waitForExpectations(timeout: 45)

            notifications.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            expectation(for: NSPredicate(format: "value == %@", "0"), evaluatedWith: notifications)
            waitForExpectations(timeout: 5)
            expectation(
                for: NSPredicate(format: "label == %@", "0 upcoming reminders queued"),
                evaluatedWith: scheduledCount
            )
            waitForExpectations(timeout: 10)
        } else {
            let status = permissionStatus.label
            XCTAssertTrue(
                status.contains("Notifications are off in iPhone Settings") ||
                status.contains("iOS will ask for permission") ||
                status.contains("iOS could not request notification permission"),
                "A denied or unavailable permission must be explained instead of leaving the toggle silently on: \(status)"
            )
            if status.contains("Notifications are off in iPhone Settings") {
                XCTAssertTrue(app.buttons["open-ios-notification-settings"].exists)
            }
        }
        app.buttons["Done"].tap()
    }

    func testWeatherSourceImmersiveModeAndFeatureNavigation() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let weatherLocation = app.staticTexts["weather-location"]
        XCTAssertTrue(weatherLocation.waitForExistence(timeout: 15))
        XCTAssertEqual(weatherLocation.label, "Zakho Kurdistan")

        let weatherSource = app.staticTexts["weather-data-source"]
        XCTAssertTrue(weatherSource.waitForExistence(timeout: 55), "Current weather should load from the verified Open-Meteo source.")
        XCTAssertEqual(weatherSource.label, "Local Weather Estimate · Open-Meteo")
        let updateTime = app.staticTexts["weather-update-time"]
        XCTAssertTrue(updateTime.waitForExistence(timeout: 10))
        XCTAssertTrue(updateTime.label.contains("Valid") || updateTime.label.contains("STALE"), "The weather-valid time must be visible: \(updateTime.label)")
        XCTAssertTrue(app.staticTexts["weather-air-temperature"].exists)
        capture("04-zakho-weather-source")

        app.buttons["weather-details"].tap()
        XCTAssertTrue(app.navigationBars["Weather data"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Local Weather Estimate · Open-Meteo"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()

        for _ in 0..<3 where !app.buttons["open-immersive-scene"].isHittable {
            home.swipeDown()
        }
        app.buttons["open-immersive-scene"].tap()
        let returnButton = app.buttons["exit-immersive-scene"]
        XCTAssertTrue(returnButton.waitForExistence(timeout: 5))
        XCTAssertFalse(home.exists, "Prayer controls should hide during the immersive scene.")
        capture("05-immersive-bridge-scene")
        returnButton.tap()
        XCTAssertTrue(home.waitForExistence(timeout: 5))

        app.buttons["Duas"].tap()
        XCTAssertTrue(app.staticTexts["Daily duas"].waitForExistence(timeout: 5))
        app.buttons["Qibla"].tap()
        assertQiblaSubtitleUsesSelectedCity()
        app.buttons["Tasbeeh"].tap()
        let backToList = app.buttons["tasbeeh-back-to-list"]
        if backToList.waitForExistence(timeout: 3) { backToList.tap() }
        XCTAssertTrue(app.staticTexts["Tasbeeh"].waitForExistence(timeout: 5))
        let subhanAllah = app.buttons["tasbeeh-select-subhanallah"]
        XCTAssertTrue(subhanAllah.waitForExistence(timeout: 5))
        subhanAllah.tap()
        let count = app.staticTexts["tasbeeh-count"]
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        let oldCount = Int(count.label) ?? 0
        app.buttons["increase-tasbeeh-count"].tap()
        XCTAssertEqual(Int(count.label), oldCount + 1)
        app.buttons["Prayer"].tap()
        XCTAssertTrue(home.waitForExistence(timeout: 5))
    }

    func testEnglishInterfaceKeepsDuaAndTasbeehArabicAndDuasRotate() throws {
        app.buttons["Duas"].tap()
        let arabicDua = app.staticTexts["daily-dua-arabic"]
        XCTAssertTrue(arabicDua.waitForExistence(timeout: 10))
        XCTAssertNotNil(arabicDua.label.range(of: "[\\u0600-\\u06FF]", options: .regularExpression))

        XCTAssertTrue(app.staticTexts["daily-dua-translation"].exists)
        let nextDua = app.buttons["daily-dua-next"]
        XCTAssertTrue(nextDua.waitForExistence(timeout: 5))
        let previousDua = arabicDua.label
        nextDua.tap()
        expectation(for: NSPredicate(format: "label != %@", previousDua), evaluatedWith: arabicDua)
        waitForExpectations(timeout: 5)
        XCTAssertNotEqual(arabicDua.label, previousDua, "Next dua should avoid immediately repeating the prior selection.")

        app.buttons["Tasbeeh"].tap()
        let back = app.buttons["tasbeeh-back-to-list"]
        if back.waitForExistence(timeout: 3) { back.tap() }
        XCTAssertTrue(app.buttons["tasbeeh-select-subhanallah"].waitForExistence(timeout: 5))
        let arabicTasbeeh = app.staticTexts["tasbeeh-arabic-subhanallah"]
        XCTAssertTrue(arabicTasbeeh.exists, "Arabic dhikr remains visible in the English interface.")
        XCTAssertTrue(arabicTasbeeh.label.contains("سبحان الله"))
    }

    func testArabicLanguagePersistsAfterRelaunchAndCanReturnToEnglish() throws {
        selectLanguage("ar")
        app.terminate()
        app.launch()

        let location = app.staticTexts["weather-location"]
        XCTAssertTrue(location.waitForExistence(timeout: 15))
        XCTAssertEqual(location.label, "زاخو كردستان")

        selectLanguage("en")
        XCTAssertEqual(app.staticTexts["weather-location"].label, "Zakho Kurdistan")
    }

    func testTasbeehCountPersistsAfterAppRelaunch() throws {
        app.buttons["Tasbeeh"].tap()
        let back = app.buttons["tasbeeh-back-to-list"]
        if back.waitForExistence(timeout: 3) { back.tap() }
        app.buttons["tasbeeh-select-subhanallah"].tap()

        let count = app.staticTexts["tasbeeh-count"]
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        let previousCount = Int(count.label) ?? 0
        app.buttons["increase-tasbeeh-count"].tap()
        XCTAssertEqual(Int(count.label), previousCount + 1)

        app.terminate()
        app.launch()
        app.buttons["Tasbeeh"].tap()
        let persistedCount = app.staticTexts["tasbeeh-count"]
        XCTAssertTrue(persistedCount.waitForExistence(timeout: 5))
        XCTAssertEqual(Int(persistedCount.label), previousCount + 1, "The selected remembrance count survives relaunch.")
    }

    func testWidgetAppearanceOptionsAreAvailableInSettings() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        for _ in 0..<3 where !settings.isHittable { home.swipeDown() }
        settings.tap()
        let settingsForm = app.collectionViews.firstMatch
        XCTAssertTrue(settingsForm.waitForExistence(timeout: 5))

        let circularLayoutPicker = app.descendants(matching: .any)
            .matching(identifier: "widget-circular-layout-picker").firstMatch
        for _ in 0..<10 where !circularLayoutPicker.isHittable { settingsForm.swipeUp() }
        XCTAssertTrue(circularLayoutPicker.waitForExistence(timeout: 5))
        let rectangularLayoutPicker = app.descendants(matching: .any)
            .matching(identifier: "widget-rectangular-layout-picker").firstMatch
        for _ in 0..<10 where !rectangularLayoutPicker.isHittable { settingsForm.swipeUp() }
        XCTAssertTrue(rectangularLayoutPicker.waitForExistence(timeout: 5))
        XCTAssertTrue(circularLayoutPicker.isHittable)
        XCTAssertTrue(rectangularLayoutPicker.isHittable)
        app.buttons["settings-done"].tap()
    }

    func testAccentColorNavigationScreenshotsAndPersistence() throws {
        setAccentColor("blue")
        assertActiveAccent("blue")
        capture("accent-blue-prayer")
        navigateAndCaptureFeatures(prefix: "accent-blue")

        setAccentColor("rose")
        assertActiveAccent("rose")
        capture("accent-rose-prayer")
        navigateAndCaptureFeatures(prefix: "accent-rose")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.scrollViews["prayer-home-screen"].waitForExistence(timeout: 15))
        assertActiveAccent("rose")

        setAccentColor("gold")
        assertActiveAccent("gold")
    }

    private func selectLanguage(_ code: String) {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        for _ in 0..<3 where !settings.isHittable { home.swipeDown() }
        settings.tap()
        let option = app.descendants(matching: .any)
            .matching(identifier: "language-option-\(code)").firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10), "Missing language option: \(code)")
        option.tap()
        app.buttons["settings-done"].tap()
    }

    private func setClock24Hour(_ enabled: Bool) {
        let home = app.scrollViews["prayer-home-screen"]
        for _ in 0..<3 where !app.buttons["Open prayer and scene settings"].isHittable {
            home.swipeDown()
        }
        app.buttons["Open prayer and scene settings"].tap()
        let settingsForm = app.collectionViews.firstMatch
        XCTAssertTrue(settingsForm.waitForExistence(timeout: 5))
        let toggle = app.switches["clock-format-toggle"]
        for _ in 0..<12 where !toggle.exists {
            settingsForm.swipeUp()
        }
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        for _ in 0..<12 where !toggle.isHittable {
            settingsForm.swipeUp()
        }
        XCTAssertTrue(toggle.isHittable, "Scroll the Settings Form until the clock control is visible. Frame: \(toggle.frame)")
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

    private func setAccentColor(_ name: String) {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let settings = app.buttons["open-settings"]
        for _ in 0..<4 where !settings.isHittable { home.swipeDown() }
        XCTAssertTrue(settings.isHittable)
        settings.tap()

        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        let picker = app.descendants(matching: .any)
            .matching(identifier: "accent-color-picker").firstMatch
        for _ in 0..<14 where !picker.isHittable { form.swipeUp() }
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "Accent picker is missing")
        for _ in 0..<14 where !picker.isHittable { form.swipeUp() }
        XCTAssertTrue(picker.isHittable, "Accent picker was not scrolled into view")
        picker.tap()
        let option = app.descendants(matching: .any)
            .matching(identifier: "accent-option-\(name)").firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Missing accent option: \(name)")
        option.tap()
        app.buttons["settings-done"].tap()
    }

    private func assertActiveAccent(_ expected: String) {
        let active = app.descendants(matching: .any)
            .matching(identifier: "active-accent-color").firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 10))
        XCTAssertEqual(active.value as? String, expected)
    }

    private func navigateAndCaptureFeatures(prefix: String) {
        app.buttons["Duas"].tap()
        XCTAssertTrue(app.staticTexts["Daily duas"].waitForExistence(timeout: 5))
        capture("\(prefix)-duas")

        app.buttons["Qibla"].tap()
        assertQiblaSubtitleUsesSelectedCity()
        capture("\(prefix)-qibla")

        app.buttons["Tasbeeh"].tap()
        XCTAssertTrue(app.staticTexts["Tasbeeh"].waitForExistence(timeout: 5))
        capture("\(prefix)-tasbeeh")

        app.buttons["Prayer"].tap()
        XCTAssertTrue(app.scrollViews["prayer-home-screen"].waitForExistence(timeout: 5))
    }

    private func assertQiblaSubtitleUsesSelectedCity() {
        let predicate = NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Direction from ", " to the Kaaba")
        let subtitle = app.staticTexts.matching(predicate).firstMatch
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5), "The Qibla subtitle should identify the selected city.")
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
