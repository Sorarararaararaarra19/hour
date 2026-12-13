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

    /// These fixtures contain a short single line. Tap the empty space after
    /// that line instead of the centre of a TextEditor (which can put the
    /// insertion point at the beginning), and verify the complete value.
    private func append(_ suffix: String, to field: XCUIElement, expected: String, isTextView: Bool = false) {
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: isTextView ? 0.1 : 0.5)).tap()
        field.typeText(suffix)
        XCTAssertEqual(field.value as? String, expected, "Confirm the full edited text before saving")
    }

    private func revealEvent(_ event: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(event.waitForExistence(timeout: 10))
        let footer = app.buttons["addEvent"]
        let scrollView = app.scrollViews.firstMatch
        for _ in 0..<5 {
            if event.exists, event.isHittable, event.frame.maxY < footer.frame.minY - 8 {
                return
            }
            scrollView.swipeUp()
        }
        XCTAssertTrue(event.isHittable && event.frame.maxY < footer.frame.minY - 8,
                      "The whole event row must be above the fixed Add button before tapping")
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
        revealEvent(event, in: app)
        // A plain SwiftUI HStack button can include transparent Spacer area.
        // Tap its visible title, rather than the empty centre of the row.
        let eventLabel = event.staticTexts["ランチ確認"]
        XCTAssertTrue(eventLabel.waitForExistence(timeout: 10))
        eventLabel.tap()
        XCTAssertTrue(app.navigationBars["予定を編集"].waitForExistence(timeout: 10))
        let title = app.textFields["eventTitle"]
        let expectedTitle = "ランチ確認 編集済み"
        append(" 編集済み", to: title, expected: expectedTitle)
        app.buttons["saveEvent"].tap()
        XCTAssertTrue(app.staticTexts[expectedTitle].waitForExistence(timeout: 10))
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launch()
        XCTAssertTrue(app.buttons["次の月"].waitForExistence(timeout: 3))
        let calendar = Calendar(identifier: .gregorian)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date())!
        if !calendar.isDate(tomorrow, equalTo: Date(), toGranularity: .month) { app.buttons["次の月"].tap() }
        let parts = calendar.dateComponents([.year, .month, .day], from: tomorrow)
        app.buttons["day-\(parts.year!)-\(parts.month!)-\(parts.day!)"].tap()
        XCTAssertTrue(app.staticTexts[expectedTitle].waitForExistence(timeout: 10))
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
        let expectedNote = "架空のテストメモ 編集済み"
        append(" 編集済み", to: editor, expected: expectedNote, isTextView: true)
        app.swipeUp(); app.buttons["saveMemory"].tap()
        let savedNote = app.staticTexts["memoryNote"]
        XCTAssertTrue(savedNote.waitForExistence(timeout: 10))
        XCTAssertEqual(savedNote.label, expectedNote)
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        app.tabBars.buttons["memory"].tap()
        let restored = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", expectedNote)).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        restored.tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, expectedNote)
    }
}
