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

    func testTrackerUsesUnrecordedSaveEditAndFutureYearNavigation() throws {
        app.buttons["Tracker"].tap()
        let tracker = app.scrollViews["prayer-tracker-scroll"]
        XCTAssertTrue(tracker.waitForExistence(timeout: 10))
        let editButton = app.buttons["tracker-edit-day"]
        XCTAssertTrue(editButton.waitForExistence(timeout: 5))

        editButton.tap()
        for prayer in ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"] {
            setTrackerPrayerStatus(prayer, to: "unrecorded")
        }
        app.buttons["tracker-save-day"].tap()
        let fajrStatus = app.descendants(matching: .any).matching(identifier: "tracker-saved-status-Fajr").firstMatch
        XCTAssertTrue(fajrStatus.waitForExistence(timeout: 5))
        XCTAssertEqual(fajrStatus.label, "Unrecorded", "An untouched prayer must never appear as Not prayed.")

        app.buttons["tracker-edit-day"].tap()
        setTrackerPrayerStatus("Fajr", to: "onTime")
        setTrackerPrayerStatus("Dhuhr", to: "late")
        setTrackerPrayerStatus("Asr", to: "notPrayed")
        app.buttons["tracker-save-day"].tap()
        XCTAssertEqual(fajrStatus.label, "On time")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "tracker-saved-status-Dhuhr").firstMatch.label, "Late")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "tracker-saved-status-Asr").firstMatch.label, "Not prayed")

        app.buttons["tracker-edit-day"].tap()
        setTrackerPrayerStatus("Fajr", to: "late")
        app.buttons["tracker-save-day"].tap()
        XCTAssertEqual(fajrStatus.label, "Late", "The Edit action must update the previously saved entry.")

        let year = app.staticTexts["tracker-annual-year"]
        for _ in 0..<10 where !year.isHittable { tracker.swipeUp() }
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        var cityCalendar = Calendar(identifier: .gregorian)
        cityCalendar.timeZone = TimeZone(identifier: "Asia/Baghdad")!
        let currentYear = cityCalendar.component(.year, from: Date())
        XCTAssertEqual(year.label, String(currentYear))
        XCTAssertFalse(app.buttons["tracker-previous-year"].isEnabled, "The annual view must not move before the city's current year.")
        XCTAssertTrue(app.buttons["tracker-next-year"].isEnabled, "The annual view must advance into future years.")
        app.buttons["tracker-next-year"].tap()
        XCTAssertEqual(year.label, String(currentYear + 1))
        XCTAssertTrue(app.buttons["tracker-previous-year"].isEnabled, "A future year must be reachable from the current year.")
        app.buttons["tracker-previous-year"].tap()
        XCTAssertEqual(year.label, String(currentYear))

        let monthlyMonth = app.descendants(matching: .any).matching(identifier: "tracker-monthly-month").firstMatch
        for _ in 0..<12 where !monthlyMonth.isHittable { tracker.swipeUp() }
        XCTAssertTrue(monthlyMonth.waitForExistence(timeout: 5))
        let previousMonth = app.buttons["tracker-previous-month"]
        let nextMonth = app.buttons["tracker-next-month"]
        XCTAssertTrue(previousMonth.exists)
        XCTAssertTrue(nextMonth.exists)
        for _ in 0..<12 where previousMonth.isEnabled {
            previousMonth.tap()
        }
        XCTAssertFalse(previousMonth.isEnabled, "The monthly view must stop before the city's current year.")
        for _ in 0..<12 {
            nextMonth.tap()
        }
        XCTAssertTrue(monthlyMonth.label.contains(String(currentYear + 1)), "The monthly view must cross into the next year.")

        let statsPicker = app.descendants(matching: .any).matching(identifier: "tracker-stats-period-picker").firstMatch
        XCTAssertTrue(statsPicker.exists, "Day, week, month, and year statistics are shown below the tracker.")
    }

    func testMonthlyCalendarReviewsPreviousDayWithoutChangingEditor() throws {
        app.buttons["Tracker"].tap()
        let tracker = app.scrollViews["prayer-tracker-scroll"]
        XCTAssertTrue(tracker.waitForExistence(timeout: 10))

        var cityCalendar = Calendar(identifier: .gregorian)
        cityCalendar.timeZone = TimeZone(identifier: "Asia/Baghdad")!
        let today = cityCalendar.startOfDay(for: Date())
        let dayOfMonth = cityCalendar.component(.day, from: today)
        guard dayOfMonth > 1 else { throw XCTSkip("A previous date in this month is needed for this history review test.") }
        let targetDay = try XCTUnwrap(cityCalendar.date(byAdding: .day, value: -1, to: today))
        let components = cityCalendar.dateComponents([.year, .month, .day], from: targetDay)
        let targetDayID = String(format: "tracker-day-%04d-%02d-%02d", components.year!, components.month!, components.day!)
        let todayLabel = app.staticTexts["tracker-editor-day-date"].label

        app.buttons["tracker-previous-day"].tap()
        XCTAssertTrue(app.staticTexts["tracker-editor-day-date"].label.contains(String(components.day!)))
        app.buttons["tracker-edit-day"].tap()
        setTrackerPrayerStatus("Fajr", to: "onTime")
        setTrackerPrayerStatus("Dhuhr", to: "late")
        setTrackerPrayerStatus("Asr", to: "notPrayed")
        setTrackerPrayerStatus("Maghrib", to: "unrecorded")
        setTrackerPrayerStatus("Isha", to: "onTime")
        app.buttons["tracker-save-day"].tap()

        app.buttons["tracker-next-day"].tap()
        XCTAssertEqual(app.staticTexts["tracker-editor-day-date"].label, todayLabel)

        let monthTitle = app.descendants(matching: .any).matching(identifier: "tracker-monthly-month").firstMatch
        for _ in 0..<16 where !monthTitle.isHittable { tracker.swipeUp() }
        XCTAssertTrue(monthTitle.waitForExistence(timeout: 5))
        let targetDayButton = app.buttons[targetDayID]
        for _ in 0..<16 where !targetDayButton.isHittable { tracker.swipeUp() }
        XCTAssertTrue(targetDayButton.waitForExistence(timeout: 5), "Every day in the displayed month has a selectable calendar cell.")
        targetDayButton.tap()
        XCTAssertTrue(targetDayButton.isHittable, "Choosing a date must not scroll away from the monthly calendar.")

        let historyDate = app.staticTexts["tracker-history-selected-date"]
        for _ in 0..<16 where !historyDate.isHittable { tracker.swipeUp() }
        XCTAssertTrue(historyDate.waitForExistence(timeout: 5))
        XCTAssertTrue(historyDate.label.contains(String(components.day!)))

        let expectedStatuses = [
            "Fajr": "On time",
            "Dhuhr": "Late",
            "Asr": "Not prayed",
            "Maghrib": "Unrecorded",
            "Isha": "On time"
        ]
        for (prayer, expected) in expectedStatuses {
            let status = app.descendants(matching: .any)
                .matching(identifier: "tracker-history-status-\(prayer)").firstMatch
            XCTAssertTrue(status.waitForExistence(timeout: 5), "Missing saved status for \(prayer).")
            XCTAssertEqual(status.label, expected, "The read-only history card must show the saved status for \(prayer).")
        }
        XCTAssertEqual(app.staticTexts["tracker-editor-day-date"].label, todayLabel, "Calendar review must not change the editor's day.")
    }

    func testPastFridayHasFridayHighlightAndMosqueChoiceOnlyAfterPrayer() throws {
        app.buttons["Tracker"].tap()
        let tracker = app.scrollViews["prayer-tracker-scroll"]
        XCTAssertTrue(tracker.waitForExistence(timeout: 10))

        var cityCalendar = Calendar(identifier: .gregorian)
        cityCalendar.timeZone = TimeZone(identifier: "Asia/Baghdad")!
        let today = cityCalendar.startOfDay(for: Date())
        let weekday = cityCalendar.component(.weekday, from: today)
        let daysSinceFriday = (weekday - 6 + 7) % 7
        let daysBack = daysSinceFriday == 0 ? 7 : daysSinceFriday
        let pastFriday = try XCTUnwrap(cityCalendar.date(byAdding: .day, value: -daysBack, to: today))
        guard cityCalendar.isDate(today, equalTo: pastFriday, toGranularity: .month) else {
            throw XCTSkip("No previous Friday is available in this month's calendar.")
        }
        let components = cityCalendar.dateComponents([.year, .month, .day], from: pastFriday)
        let pastFridayID = String(format: "tracker-day-%04d-%02d-%02d", components.year!, components.month!, components.day!)

        let previousDay = app.buttons["tracker-previous-day"]
        for _ in 0..<daysBack { previousDay.tap() }
        XCTAssertTrue(app.staticTexts["tracker-editor-day-date"].label.contains(String(components.day!)))
        app.buttons["tracker-edit-day"].tap()
        let prayedPicker = app.descendants(matching: .any).matching(identifier: "tracker-friday-prayed-picker").firstMatch
        let mosquePicker = app.descendants(matching: .any).matching(identifier: "tracker-friday-mosque-picker").firstMatch
        XCTAssertTrue(prayedPicker.waitForExistence(timeout: 5), "Friday has its own Jumu'ah prayer question.")

        prayedPicker.tap()
        let noOption = app.buttons.matching(identifier: "No").firstMatch
        XCTAssertTrue(noOption.waitForExistence(timeout: 5))
        noOption.tap()
        XCTAssertFalse(mosquePicker.exists, "The mosque question is not shown when Jumu'ah was not prayed.")
        prayedPicker.tap()
        let yesOption = app.buttons.matching(identifier: "Yes").firstMatch
        XCTAssertTrue(yesOption.waitForExistence(timeout: 5))
        yesOption.tap()
        XCTAssertTrue(mosquePicker.waitForExistence(timeout: 5))
        mosquePicker.tap()
        let mosqueYesOption = app.buttons.matching(identifier: "Yes").firstMatch
        XCTAssertTrue(mosqueYesOption.waitForExistence(timeout: 5))
        mosqueYesOption.tap()
        app.buttons["tracker-save-day"].tap()
        XCTAssertEqual(app.staticTexts["tracker-editor-friday-prayed-status"].label, "Yes")
        XCTAssertEqual(app.staticTexts["tracker-editor-friday-mosque-status"].label, "Yes")

        let nextDay = app.buttons["tracker-next-day"]
        for _ in 0..<daysBack { nextDay.tap() }
        let todayEditorLabel = app.staticTexts["tracker-editor-day-date"].label

        let monthTitle = app.descendants(matching: .any).matching(identifier: "tracker-monthly-month").firstMatch
        for _ in 0..<16 where !monthTitle.isHittable { tracker.swipeUp() }
        XCTAssertTrue(monthTitle.waitForExistence(timeout: 5))

        let fridayButton = app.buttons[pastFridayID]
        for _ in 0..<16 where !fridayButton.isHittable { tracker.swipeUp() }
        XCTAssertTrue(fridayButton.waitForExistence(timeout: 5))
        XCTAssertTrue((fridayButton.value as? String)?.contains("Friday") == true, "Friday cells must be identified and highlighted distinctly.")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "tracker-friday-legend").firstMatch.exists)
        fridayButton.tap()
        XCTAssertTrue(fridayButton.isHittable, "Selecting a past Friday must not scroll away from the calendar.")

        let historyDate = app.staticTexts["tracker-history-selected-date"]
        for _ in 0..<16 where !historyDate.isHittable { tracker.swipeUp() }
        XCTAssertTrue(historyDate.waitForExistence(timeout: 5))
        XCTAssertTrue(historyDate.label.contains(String(components.day!)))
        XCTAssertEqual(app.staticTexts["tracker-history-friday-prayed-status"].label, "Yes")
        XCTAssertEqual(app.staticTexts["tracker-history-friday-mosque-status"].label, "Yes")
        XCTAssertEqual(app.staticTexts["tracker-editor-day-date"].label, todayEditorLabel, "Selecting Friday in the calendar must not change today's prayer editor.")
    }

    func testTrackerPrivacyAndBackupControlsAreOnlyInSettings() throws {
        app.buttons["Tracker"].tap()
        let tracker = app.scrollViews["prayer-tracker-scroll"]
        XCTAssertTrue(tracker.waitForExistence(timeout: 10))
        XCTAssertFalse(app.switches["tracker-face-id-lock-toggle"].exists)
        XCTAssertFalse(app.buttons["tracker-export-backup"].exists)
        XCTAssertFalse(app.buttons["tracker-import-backup"].exists)

        app.buttons["Prayer"].tap()
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 5))
        for _ in 0..<3 where !app.buttons["open-settings"].isHittable { home.swipeDown() }
        app.buttons["open-settings"].tap()
        let category = app.buttons["settings-category-tracker-privacy"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        XCTAssertTrue(app.switches["tracker-face-id-lock-toggle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tracker-export-backup"].exists)
        XCTAssertTrue(app.buttons["tracker-import-backup"].exists)
        app.navigationBars.buttons["Settings"].tap()
        app.buttons["settings-done"].tap()
    }

    func testPrayerNotificationSoundPickerOffersAdhanAndRecordedSounds() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        for _ in 0..<3 where !app.buttons["open-settings"].isHittable { home.swipeDown() }
        app.buttons["open-settings"].tap()
        openSettingsCategory("Notifications")

        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        let fajrRow = app.descendants(matching: .any).matching(identifier: "prayer-reminder-row-Fajr").firstMatch
        for _ in 0..<12 where !fajrRow.isHittable { form.swipeUp() }
        XCTAssertTrue(fajrRow.waitForExistence(timeout: 5))
        fajrRow.tap()

        let soundPicker = app.descendants(matching: .any).matching(identifier: "prayer-reminder-sound-Fajr").firstMatch
        for _ in 0..<12 where !soundPicker.isHittable { form.swipeUp() }
        XCTAssertTrue(soundPicker.waitForExistence(timeout: 5))
        XCTAssertTrue(soundPicker.isHittable, "The alert sound picker must be visible after expanding the prayer reminder.")
        soundPicker.tap()
        XCTAssertTrue(app.buttons["iPhone default"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Long Adhan (29 sec)"].exists)
        XCTAssertTrue(app.buttons["Short Adhan"].exists)
        XCTAssertTrue(app.buttons["Soft recorded bells"].exists)
        XCTAssertTrue(app.buttons["Recorded chimes"].exists)
        XCTAssertTrue(app.buttons["Doorbell recording"].exists)
        XCTAssertTrue(app.buttons["Hand bells"].exists)
        XCTAssertTrue(app.buttons["School bell"].exists)
        app.buttons["iPhone default"].tap()
        app.navigationBars.buttons["Settings"].tap()
        app.buttons["settings-done"].tap()
    }

    func testTestNotificationSoundPickerIsIndependentAndOffersAddedTones() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        for _ in 0..<3 where !app.buttons["open-settings"].isHittable { home.swipeDown() }
        app.buttons["open-settings"].tap()
        openSettingsCategory("Notifications")

        let form = app.collectionViews.firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        let testSoundPicker = app.descendants(matching: .any).matching(identifier: "test-notification-sound").firstMatch
        for _ in 0..<12 where !testSoundPicker.isHittable { form.swipeUp() }
        XCTAssertTrue(testSoundPicker.waitForExistence(timeout: 5))
        XCTAssertTrue(testSoundPicker.isHittable)
        testSoundPicker.tap()
        XCTAssertTrue(app.buttons["Soft recorded bells"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["School bell"].exists)
        app.buttons["Soft recorded bells"].tap()

        let fajrRow = app.descendants(matching: .any).matching(identifier: "prayer-reminder-row-Fajr").firstMatch
        for _ in 0..<12 where !fajrRow.isHittable { form.swipeUp() }
        XCTAssertTrue(fajrRow.waitForExistence(timeout: 5))
        fajrRow.tap()
        let prayerSoundPicker = app.descendants(matching: .any).matching(identifier: "prayer-reminder-sound-Fajr").firstMatch
        for _ in 0..<12 where !prayerSoundPicker.isHittable { form.swipeUp() }
        XCTAssertTrue(prayerSoundPicker.waitForExistence(timeout: 5))
        prayerSoundPicker.tap()
        XCTAssertTrue(app.buttons["Long Adhan (29 sec)"].waitForExistence(timeout: 5))
        app.buttons["Long Adhan (29 sec)"].tap()

        app.navigationBars.buttons["Settings"].tap()
        app.buttons["settings-done"].tap()
    }

    func testPrayerNotificationSettingsArePerPrayerAndOffUntilEnabled() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        for _ in 0..<3 where !app.buttons["Open prayer and scene settings"].isHittable {
            home.swipeDown()
        }
        app.buttons["Open prayer and scene settings"].tap()
        openSettingsCategory("Notifications")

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
        app.navigationBars.buttons["Settings"].tap()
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
        let subhanAllah = app.descendants(matching: .any)
            .matching(identifier: "tasbeeh-select-subhanallah").firstMatch
        XCTAssertTrue(subhanAllah.waitForExistence(timeout: 5))
        subhanAllah.tap()
        XCTAssertTrue(app.buttons["tasbeeh-back-to-list"].waitForExistence(timeout: 5), "Selecting a remembrance opens its counter screen.")
        let count = tasbeehCountElement()
        XCTAssertTrue(count.waitForExistence(timeout: 5), "The counter value is exposed with its stable accessibility identifier.")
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

    func testLanguageAndAppearanceAreSeparateSettingsCategories() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let settings = app.buttons["open-settings"]
        for _ in 0..<3 where !settings.isHittable { home.swipeDown() }
        XCTAssertTrue(settings.isHittable)
        settings.tap()

        let languageCategory = app.buttons["settings-category-language"]
        XCTAssertTrue(languageCategory.waitForExistence(timeout: 5))
        languageCategory.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "app-language-picker").firstMatch.waitForExistence(timeout: 5))
        app.navigationBars.buttons["Settings"].tap()

        openSettingsCategory("Appearance & Background")
        let form = app.collectionViews.firstMatch
        let modePicker = app.descendants(matching: .any).matching(identifier: "display-mode-picker").firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5))
        for _ in 0..<12 where !modePicker.isHittable { form.swipeUp() }
        XCTAssertTrue(modePicker.waitForExistence(timeout: 5))
        app.navigationBars.buttons["Settings"].tap()
        app.buttons["settings-done"].tap()
    }

    func testTasbeehCountPersistsAfterAppRelaunch() throws {
        app.buttons["Tasbeeh"].tap()
        let back = app.buttons["tasbeeh-back-to-list"]
        if back.waitForExistence(timeout: 3) { back.tap() }
        let subhanAllah = app.descendants(matching: .any)
            .matching(identifier: "tasbeeh-select-subhanallah").firstMatch
        XCTAssertTrue(subhanAllah.waitForExistence(timeout: 5))
        subhanAllah.tap()

        XCTAssertTrue(app.buttons["tasbeeh-back-to-list"].waitForExistence(timeout: 5), "Selecting a remembrance opens its counter screen.")
        let count = tasbeehCountElement()
        XCTAssertTrue(count.waitForExistence(timeout: 5), "The counter value is exposed with its stable accessibility identifier.")
        let previousCount = Int(count.label) ?? 0
        app.buttons["increase-tasbeeh-count"].tap()
        XCTAssertEqual(Int(count.label), previousCount + 1)

        app.terminate()
        app.launch()
        app.buttons["Tasbeeh"].tap()
        XCTAssertTrue(app.buttons["tasbeeh-back-to-list"].waitForExistence(timeout: 5), "The selected remembrance reopens after relaunch.")
        let persistedCount = tasbeehCountElement()
        XCTAssertTrue(persistedCount.waitForExistence(timeout: 5), "The saved counter value remains accessible after relaunch.")
        XCTAssertEqual(Int(persistedCount.label), previousCount + 1, "The selected remembrance count survives relaunch.")
    }

    func testWidgetAppearanceOptionsAreAvailableInSettings() throws {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let settings = app.buttons["open-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        for _ in 0..<3 where !settings.isHittable { home.swipeDown() }
        settings.tap()
        openSettingsCategory("Widgets")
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
        app.navigationBars.buttons["Settings"].tap()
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
        let languageCategory = app.buttons["settings-category-language"]
        XCTAssertTrue(languageCategory.waitForExistence(timeout: 5), "Language has its own settings category.")
        languageCategory.tap()
        let option = app.descendants(matching: .any)
            .matching(identifier: "language-option-\(code)").firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10), "Missing language option: \(code)")
        option.tap()
        let back = app.navigationBars.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", "Settings", "الإعدادات")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Missing localized settings back button.")
        back.tap()
        app.buttons["settings-done"].tap()
    }

    private func setTrackerPrayerStatus(_ prayer: String, to status: String) {
        let menu = app.buttons["tracker-status-\(prayer)"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "Missing status menu for \(prayer).")
        menu.tap()
        let option = app.buttons["tracker-status-option-\(prayer)-\(status)"]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "Missing \(status) status for \(prayer).")
        option.tap()
    }

    private func tasbeehCountElement() -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: "tasbeeh-count")
            .firstMatch
    }

    private func setClock24Hour(_ enabled: Bool) {
        let home = app.scrollViews["prayer-home-screen"]
        for _ in 0..<3 where !app.buttons["Open prayer and scene settings"].isHittable {
            home.swipeDown()
        }
        app.buttons["Open prayer and scene settings"].tap()
        openSettingsCategory("Prayer Times")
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
        app.navigationBars.buttons["Settings"].tap()
        app.buttons["settings-done"].tap()
    }

    private func setAccentColor(_ name: String) {
        let home = app.scrollViews["prayer-home-screen"]
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let settings = app.buttons["open-settings"]
        for _ in 0..<4 where !settings.isHittable { home.swipeDown() }
        XCTAssertTrue(settings.isHittable)
        settings.tap()
        openSettingsCategory("Appearance & Background")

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
        app.navigationBars.buttons["Settings"].tap()
        app.buttons["settings-done"].tap()
    }

    private func openSettingsCategory(_ title: String) {
        let category = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 5), "Missing settings category: \(title)")
        category.tap()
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
