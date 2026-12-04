import XCTest

final class SaveConfirmationTests: XCTestCase {
    @MainActor
    func testConfirmationAfterSavingTodayHistoryAndSettings() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DELIVERYLOG_FRESH_SIMULATOR"] == "1",
                          "Run with an empty simulator created by ci/test-ios.sh.")
        continueAfterFailure = false

        let app = XCUIApplication()
        app.launch()
        let cue = app.descendants(matching: .any)["saveConfirmation"].firstMatch
        let parcel = app.textFields["parcelInput"]
        let recordSave = app.buttons["recordSave"]

        XCTAssertTrue(parcel.waitForExistence(timeout: 5))
        XCTAssertTrue(recordSave.exists)
        XCTAssertFalse(recordSave.isEnabled)
        XCTAssertFalse(cue.exists)
        parcel.tap()
        parcel.typeText("100")
        let closeKeyboard = app.buttons["閉じる"].firstMatch
        if closeKeyboard.isHittable { closeKeyboard.tap() }
        reveal(recordSave, in: app)
        XCTAssertTrue(recordSave.isEnabled)
        recordSave.tap()
        checkConfirmation(cue, named: "save-confirmation-today")

        app.tabBars.buttons["履歴"].tap()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Tokyo")
        formatter.dateFormat = "yyyy-MM-dd"
        let day = app.buttons["day-\(formatter.string(from: .now))"]
        reveal(day, in: app)
        day.tap()
        let sheet = app.navigationBars["日別の記録"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        let mail = app.textFields["mailInput"]
        XCTAssertTrue(mail.waitForExistence(timeout: 5))
        XCTAssertFalse(cue.exists)
        mail.tap()
        mail.typeText("8")
        let keyboardSave = app.buttons["keyboardSave"]
        XCTAssertTrue(keyboardSave.waitForExistence(timeout: 5))
        keyboardSave.tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 3))
        checkConfirmation(cue, named: "save-confirmation-history")

        app.tabBars.buttons["設定"].tap()
        let goal = app.textFields["goalInput"]
        let settingsSave = app.buttons["settingsSave"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.tap()
        goal.typeText("0")
        XCTAssertTrue(settingsSave.exists)
        XCTAssertFalse(settingsSave.isEnabled)
        XCTAssertFalse(cue.exists)
        goal.typeText(XCUIKeyboardKey.delete.rawValue + "2000")
        if closeKeyboard.isHittable { closeKeyboard.tap() }
        reveal(settingsSave, in: app)
        XCTAssertTrue(settingsSave.isEnabled)
        settingsSave.tap()
        checkConfirmation(cue, named: "save-confirmation-settings")
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let scrollView = app.scrollViews.firstMatch
        for _ in 0..<6 where !element.isHittable {
            scrollView.swipeUp()
        }
        XCTAssertTrue(element.isHittable, "Expected a reachable \(element.identifier) control")
    }

    @MainActor
    private func checkConfirmation(_ cue: XCUIElement, named name: String) {
        XCTAssertTrue(cue.waitForExistence(timeout: 2), "Expected \(name) to appear after saving")
        let attachment = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation,
                                       uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertTrue(cue.waitForNonExistence(timeout: 4), "Expected \(name) to dismiss automatically")
    }
}
