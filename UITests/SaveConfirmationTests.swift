import CoreGraphics
import XCTest

final class SaveConfirmationTests: XCTestCase {
    @MainActor
    func testConfirmationAfterSavingTodayHistoryAndSettings() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["DELIVERYLOG_FRESH_SIMULATOR"] == "1",
                          "Run with an empty simulator created by ci/test-ios.sh.")
        continueAfterFailure = false

        let app = XCUIApplication()
        app.launchEnvironment["DELIVERYLOG_UI_TEST_SAVE_DURATION"] = "8"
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
        attachScreenshot(named: "save-confirmation-today")
        checkConfirmation(cue, after: "saving today's counts")
        XCTAssertTrue(app.staticTexts["今日の実績"].waitForExistence(timeout: 5))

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
        XCTAssertEqual(parcel.value as? String, "100")
        XCTAssertFalse(cue.exists)
        mail.tap()
        mail.typeText("8")
        let keyboardSave = app.buttons["keyboardSave"]
        XCTAssertTrue(keyboardSave.waitForExistence(timeout: 5))
        keyboardSave.tap()
        let sheetDismissed = sheet.waitForNonExistence(timeout: 3)
        attachScreenshot(named: "save-confirmation-history")
        XCTAssertTrue(sheetDismissed)
        checkConfirmation(cue, after: "saving an edit in history")
        reveal(day, in: app)
        day.tap()
        XCTAssertTrue(mail.waitForExistence(timeout: 5))
        XCTAssertEqual(mail.value as? String, "8")
        sheet.buttons["閉じる"].tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 3))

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
        attachScreenshot(named: "save-confirmation-settings")
        checkConfirmation(cue, after: "saving the monthly goal")
        XCTAssertFalse(settingsSave.isEnabled)

        app.terminate()
        app.launch()
        app.tabBars.buttons["設定"].tap()
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        XCTAssertEqual(goal.value as? String, "2000")

        verifyCategoryLifecycle(in: app)
    }

    @MainActor
    private func verifyCategoryLifecycle(in app: XCUIApplication) {
        let addCategory = app.buttons["addCategory"]
        let name = app.textFields["categoryName"]
        let rate = app.textFields["categoryRate"]
        let categorySave = app.buttons["categorySave"]
        let closeCategoryKeyboard = app.buttons["キーボードを閉じる"]
        let closeRecordKeyboard = app.buttons["閉じる"].firstMatch
        reveal(addCategory, in: app)
        addCategory.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        replaceText(name, with: "CoolBox")
        replaceText(rate, with: "125")
        if closeCategoryKeyboard.isHittable { closeCategoryKeyboard.tap() }
        reveal(categorySave, in: app)
        attachScreenshot(named: "save-confirmation-category-editor")
        categorySave.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))

        let editCustom = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier != %@ AND identifier != %@",
            "editCategory-", "editCategory-parcel", "editCategory-mail"
        )).firstMatch
        reveal(editCustom, in: app)
        let customID = String(editCustom.identifier.dropFirst("editCategory-".count))
        editCustom.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "CoolBox")
        XCTAssertEqual(rate.value as? String, "125")
        replaceText(name, with: "ChilledBox")
        replaceText(rate, with: "150")
        if closeCategoryKeyboard.isHittable { closeCategoryKeyboard.tap() }
        reveal(categorySave, in: app)
        categorySave.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))

        let editRecord = app.buttons["記録を編集"]
        let customInput = app.textFields["categoryInput-\(customID)"]
        let recordSave = app.buttons["recordSave"]
        app.tabBars.buttons["今日"].tap()
        reveal(editRecord, in: app)
        editRecord.tap()
        if closeRecordKeyboard.isHittable { closeRecordKeyboard.tap() }
        reveal(customInput, in: app)
        XCTAssertEqual(customInput.label, "ChilledBoxの配完個数")
        customInput.tap()
        customInput.typeText("3")
        if closeRecordKeyboard.isHittable { closeRecordKeyboard.tap() }
        reveal(recordSave, in: app)
        recordSave.tap()
        XCTAssertTrue(customInput.waitForNonExistence(timeout: 5))
        checkLedger(in: app, id: customID, name: "ChilledBox", count: "3個", revenue: "450円")

        app.tabBars.buttons["設定"].tap()
        let editMail = app.buttons["editCategory-mail"]
        if !editMail.isHittable { app.scrollViews.firstMatch.swipeDown() }
        reveal(editMail, in: app)
        editMail.tap()
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        let deleteCategory = app.buttons["deleteCategory"]
        reveal(deleteCategory, in: app)
        deleteCategory.tap()
        let confirmDelete = app.alerts.buttons["削除"]
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 5))
        confirmDelete.tap()
        XCTAssertTrue(name.waitForNonExistence(timeout: 5))
        XCTAssertFalse(editMail.exists)

        app.tabBars.buttons["今日"].tap()
        checkLedger(in: app, id: "mail", name: "ネコポス", count: "8個", revenue: "400円")
        reveal(editRecord, in: app)
        editRecord.tap()
        if closeRecordKeyboard.isHittable { closeRecordKeyboard.tap() }
        reveal(customInput, in: app)
        XCTAssertFalse(app.textFields["mailInput"].exists)
        replaceText(customInput, with: "4")
        if closeRecordKeyboard.isHittable { closeRecordKeyboard.tap() }
        reveal(recordSave, in: app)
        recordSave.tap()
        XCTAssertTrue(customInput.waitForNonExistence(timeout: 5))

        app.tabBars.buttons["履歴"].tap()
        checkLedger(in: app, id: "mail", name: "ネコポス", count: "8個", revenue: "400円")
        checkLedger(in: app, id: customID, name: "ChilledBox", count: "4個", revenue: "600円")
        attachScreenshot(named: "save-confirmation-category-history")
    }

    @MainActor
    private func replaceText(_ field: XCUIElement, with text: String) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        if let value = field.value as? String, value != field.placeholderValue, !value.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }

    @MainActor
    private func checkLedger(in app: XCUIApplication, id: String, name: String, count: String, revenue: String) {
        let row = app.descendants(matching: .any)["ledger-\(id)"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Missing ledger row for \(name)")
        let accessibilityText = [row.label, row.value as? String ?? ""].joined(separator: " ")
        for expected in [name, count, revenue] {
            XCTAssertTrue(accessibilityText.contains(expected), "Missing \(expected) in \(name) ledger row: \(accessibilityText)")
        }
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        let scrollView = app.scrollViews.firstMatch
        for _ in 0..<6 {
            if element.isHittable { return }
            scrollView.swipeUp()
        }
        XCTAssertTrue(element.isHittable, "Expected a reachable \(element.identifier) control")
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation,
                                       uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func checkConfirmation(_ cue: XCUIElement, after action: String) {
        XCTAssertTrue(cue.waitForExistence(timeout: 3), "Expected confirmation after \(action)")
        XCTAssertTrue(cue.waitForNonExistence(timeout: 12), "Expected confirmation to dismiss automatically")
    }
}
