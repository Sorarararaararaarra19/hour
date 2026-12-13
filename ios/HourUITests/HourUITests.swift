import XCTest

final class HourUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["HOUR_UI_TESTING"] = "1"
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = "1"
        app.launch()
        return app
    }

    func testTabsSampleDiaryAndPlannedSettings() {
        let app = launch()
        XCTAssertTrue(app.buttons["addEvent"].waitForExistence(timeout: 10))
        app.tabBars.buttons["memory"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空のサンプル日記")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 3))
        app.tabBars.buttons["設定"].tap()
        XCTAssertTrue(app.staticTexts["写真のバックアップ・復元"].exists)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "対応予定")).count, 6)
    }

    func testQuickEventEditAndRelaunch() {
        let app = launch()
        app.buttons["addEvent"].tap()
        let input = app.textFields["quickInput"].exists ? app.textFields["quickInput"] : app.textViews["quickInput"]
        input.tap(); input.typeText("明日11–13時 ランチ確認")
        app.buttons["saveEvent"].tap()
        let event = app.buttons.containing(.staticText, identifier: "ランチ確認").firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 3)); event.tap()
        let title = app.textFields["eventTitle"]
        title.tap(); title.typeText(" 編集済み")
        app.buttons["saveEvent"].tap()
        XCTAssertTrue(app.staticTexts["ランチ確認 編集済み"].exists)
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launch()
        XCTAssertTrue(app.buttons["次の月"].waitForExistence(timeout: 3))
        let calendar = Calendar(identifier: .gregorian)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date())!
        if !calendar.isDate(tomorrow, equalTo: Date(), toGranularity: .month) { app.buttons["次の月"].tap() }
        let parts = calendar.dateComponents([.year, .month, .day], from: tomorrow)
        app.buttons["day-\(parts.year!)-\(parts.month!)-\(parts.day!)"].tap()
        XCTAssertTrue(app.staticTexts["ランチ確認 編集済み"].exists)
    }

    func testMemoCreationAndEdit() {
        let app = launch()
        app.tabBars.buttons["memory"].tap(); app.buttons["addMemory"].tap()
        let note = app.textViews["memoryNoteInput"]
        note.tap(); note.typeText("架空のテストメモ")
        app.swipeUp(); app.buttons["saveMemory"].tap()
        let record = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空のテストメモ")).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 3)); record.tap()
        app.buttons["editMemory"].tap()
        let editor = app.textViews["memoryNoteInput"]
        editor.tap(); editor.typeText(" 編集済み")
        app.swipeUp(); app.buttons["saveMemory"].tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].label.contains("編集済み"))
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        app.tabBars.buttons["memory"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空のテストメモ 編集済み")).firstMatch.exists)
    }
}
