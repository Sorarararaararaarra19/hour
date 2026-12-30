import XCTest
import UIKit
import Vision

final class HourUITests: XCTestCase {
    func testAddWishThenCreateLinkedEvent() {
        executionTimeAllowance = 240
        let app = launch()
        app.buttons["tab-Wish"].tap()
        app.buttons["addWish"].tap()
        let title = app.textFields["wishTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()
        title.typeText("架空のWish確認")
        XCTAssertFalse(app.textFields["wishCategory"].exists)
        app.buttons["wishTag"].tap()
        app.buttons["家族"].tap()
        let place = app.textFields["wishPlace"]
        XCTAssertTrue(place.exists)
        let search = app.buttons["searchWishPlace"]
        XCTAssertLessThan(abs(place.frame.midY - search.frame.midY), 24, "Place and search must share a row")
        place.tap()
        place.typeText("架空のカフェ")
        search.tap()
        let query = app.textFields["eventPlaceSearchQuery"]
        XCTAssertTrue(query.waitForExistence(timeout: 10))
        XCTAssertEqual(query.value as? String, "架空のカフェ")
        app.buttons["閉じる"].tap()
        app.buttons["saveWish"].tap()
        let row = app.buttons.containing(.staticText, identifier: "架空のWish確認").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let wishImage = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        wishImage.name = "shared-tags-Wish"
        wishImage.lifetime = .keepAlways
        add(wishImage)
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["wishDetailTag"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["planWish"].tap()
        let eventTitle = app.textFields["eventTitle"]
        XCTAssertTrue(eventTitle.waitForExistence(timeout: 10))
        XCTAssertEqual(eventTitle.value as? String, "架空のWish確認")
        let eventTag = app.buttons["eventTag"]
        for _ in 0..<5 {
            if eventTag.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(eventTag.isHittable)
        XCTAssertTrue((eventTag.label + " " + (eventTag.value as? String ?? "")).contains("家族"))
        let eventPlace = editorField("eventPlace", in: app)
        let eventSearch = app.buttons["searchEventPlace"]
        XCTAssertLessThan(abs(eventPlace.frame.midY - eventSearch.frame.midY), 24)
        let editorImage = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        editorImage.name = "shared-tags-EventEditor"
        editorImage.lifetime = .keepAlways
        add(editorImage)
        XCTAssertTrue(app.switches["shareEvent"].exists)
        app.buttons["saveEvent"].tap()
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launch()
        app.buttons["tab-Wish"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any)["wishDetailTag"].firstMatch.exists)
        let linkedEvent = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空のWish確認")).firstMatch
        XCTAssertTrue(linkedEvent.waitForExistence(timeout: 10))
    }

    func testSharedTagSettingsProvideColorControls() {
        let app = launch()
        app.buttons["openSettings"].tap()
        let tags = app.buttons["tagSettings"]
        for _ in 0..<5 {
            if tags.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(tags.isHittable)
        tags.tap()
        let color = app.descendants(matching: .any)["tagColor-0"].firstMatch
        XCTAssertTrue(color.waitForExistence(timeout: 10))
        XCTAssertTrue(color.isHittable)
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "shared-tags-Settings"
        image.lifetime = .keepAlways
        add(image)
    }

    func testRefinedHeadersAndNavigation() {
        let app = launch()
        for tab in ["Wish", "Calendar", "memory"] {
            let navigation = app.buttons["tab-" + tab]
            XCTAssertTrue(navigation.waitForExistence(timeout: 10))
            navigation.tap()
            XCTAssertTrue(navigation.isSelected)
            let header = app.otherElements["hourHeader"]
            XCTAssertTrue(header.waitForExistence(timeout: 10))
            let logo = header.staticTexts["hourLogo"]
            XCTAssertTrue(logo.isHittable)
            XCTAssertGreaterThanOrEqual(logo.frame.minY, 10, "Logo must stay below the screen edge: \(logo.frame)")
            XCTAssertLessThan(logo.frame.maxY, UIScreen.main.bounds.height / 3)
            for name in ["Wish", "Calendar", "memory"] {
                XCTAssertFalse(header.staticTexts[name].exists)
            }
            let addIdentifier = tab == "Wish" ? "addWish" : tab == "Calendar" ? "addEvent" : "addMemory"
            XCTAssertTrue(app.buttons[addIdentifier].isHittable)
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "approved-design-" + tab
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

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
        let footer = app.buttons["tab-Calendar"]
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

    private func assertDatePicker(_ picker: XCUIElement, day: Date, hour: Int, minute: Int = 0) {
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        let elements = [picker] + picker.descendants(matching: .any).allElementsBoundByIndex
        let text = elements.flatMap { [$0.label, $0.value as? String ?? ""] }.joined(separator: " | ")
        // Compact DatePicker accessibility follows the OS/app locale. Accept
        // complete localized dates, while checking the actual expected day.
        var dateLabels: [String] = []
        for locale in ["ja_JP", "en_US", "en_GB"] {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: locale)
            for style in [DateFormatter.Style.short, .medium, .long, .full] {
                formatter.dateStyle = style
                dateLabels.append(formatter.string(from: day))
            }
        }
        XCTAssertTrue(dateLabels.contains(where: { text.contains($0) }), "Expected the selected date: \(text)")
        let minutes = String(format: "%02d", minute)
        let twelveHour = hour % 12 == 0 ? 12 : hour % 12
        let meridiem = hour < 12 ? "AM" : "PM"
        XCTAssertTrue(text.contains("\(hour):\(minutes)") || text.contains("\(twelveHour):\(minutes) \(meridiem)"),
                      "Expected \(hour):\(minutes) in the detail picker: \(text)")
    }

    private func openMemory(_ note: String, in app: XCUIApplication) {
        let record = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", note)).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 10))
        record.tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, note)
    }

    private func relaunchMemory(_ note: String, in app: XCUIApplication) {
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launch()
        app.buttons["tab-memory"].tap()
        openMemory(note, in: app)
    }

    private func selectFixturePhoto(_ index: Int, in app: XCUIApplication) {
        let choose = app.buttons["写真を選ぶ"].exists ? app.buttons["写真を選ぶ"] : app.buttons["写真を選び直す"]
        XCTAssertTrue(choose.waitForExistence(timeout: 10))
        choose.tap()
        // The simulator includes stock photos. CI adds dated copies of our
        // two artificial images; select their dates, never arbitrary indices.
        let englishDate = index == 0 ? "January 02, 2001" : "January 03, 2001"
        let japaneseDate = index == 0 ? "2001年1月2日" : "2001年1月3日"
        let photos = app.images.matching(NSPredicate(
            format: "identifier == %@ AND (label CONTAINS %@ OR label CONTAINS %@)",
            "PXGGridLayout-Info", englishDate, japaneseDate))
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 60), app.debugDescription)
        XCTAssertEqual(photos.count, 1, "Import each dated artificial fixture once. \(app.debugDescription)")
        photos.firstMatch.tap()
        XCTAssertTrue(app.images["選択した写真"].waitForExistence(timeout: 15), app.debugDescription)
    }

    private func photoAspect(in app: XCUIApplication, attachment name: String) -> CGFloat {
        let photo = memoryPhoto(in: app)
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        let attachment = XCTAttachment(screenshot: photo.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return photo.frame.width / photo.frame.height
    }

    private func memoryPhoto(in app: XCUIApplication) -> XCUIElement {
        // The diary photo is now tappable for enlargement and can therefore
        // be exposed as a button rather than an image by SwiftUI.
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "思い出の写真")).firstMatch
    }

    private func tapSwitch(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        // A Form switch's accessible frame includes its label. Target the
        // trailing thumb, not the middle of the entire row.
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    private func editorField(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let form = app.collectionViews.firstMatch
        for _ in 0..<12 {
            // Lazy Form rows and multiline fields may change AX type as they
            // appear. Re-resolve after each scroll, above the keyboard.
            let field = app.textViews[identifier].exists ? app.textViews[identifier] : app.textFields[identifier]
            let bottom = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.minY : app.frame.maxY
            if field.exists, field.isHittable, field.frame.minY > form.frame.minY + 60, field.frame.maxY < bottom - 8 {
                return field
            }
            form.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.12)))
        }
        XCTFail("Could not reveal field \(identifier): \(app.debugDescription)")
        return app.textFields[identifier]
    }

    private func revealInMemoryForm(_ element: XCUIElement, in app: XCUIApplication) {
        let form = app.collectionViews.firstMatch
        for _ in 0..<8 {
            let keyboardIntroduction = app.staticTexts["Speed up your typing by sliding your finger across the letters to compose a word."]
            if keyboardIntroduction.exists {
                // iOS can show QuickPath's first-use card when focus returns
                // from PhotosPicker; complete that system introduction.
                app.buttons["Continue"].tap()
            }
            let bottom = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.minY : app.frame.maxY
            if element.exists, element.isHittable,
               element.frame.minY > form.frame.minY + 60, element.frame.maxY < bottom - 8 {
                return
            }
            // Drag the Form's outer gutter above the keyboard. A full-screen
            // swipe can land in the keyboard or in the TextEditor, and lazy
            // Form rows (including Save) may not exist until scrolled in.
            form.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.45))
                .press(forDuration: 0.05, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.12)))
        }
        XCTFail("Could not reveal the memory form control. \(app.debugDescription)")
    }

    func testLegacyEventOpensEditsAndPersistsAfterRelaunch() {
        // SampleData events have only the original v1 fields. Seeding writes
        // them to disk without allDay/note/place/tag/recurrence, then this
        // relaunch reads the archive before opening the editor.
        let app = launch()
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launch()
        let oldTitle = "サンプル：公園を散歩"
        let row = app.buttons.containing(.staticText, identifier: oldTitle).firstMatch
        revealEvent(row, in: app)
        row.staticTexts[oldTitle].tap()
        XCTAssertTrue(app.navigationBars["予定の詳細"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["eventDetailTitle"].label, oldTitle)
        app.buttons["editEvent"].tap()
        XCTAssertTrue(app.navigationBars["予定を編集"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.textFields["eventTitle"].value as? String, oldTitle)
        append(" 編集済み", to: app.textFields["eventTitle"], expected: oldTitle + " 編集済み")
        app.buttons["saveEvent"].tap()
        app.terminate(); app.launch()
        let edited = app.buttons.containing(.staticText, identifier: oldTitle + " 編集済み").firstMatch
        revealEvent(edited, in: app)
        edited.staticTexts[oldTitle + " 編集済み"].tap()
        XCTAssertTrue(app.navigationBars["予定の詳細"].waitForExistence(timeout: 15))
        app.buttons["editEvent"].tap()
        XCTAssertTrue(app.navigationBars["予定を編集"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.textFields["eventTitle"].value as? String, oldTitle + " 編集済み")
        app.buttons["キャンセル"].tap()
        XCTAssertTrue(app.navigationBars["予定の詳細"].waitForExistence(timeout: 10))
        app.navigationBars["予定の詳細"].buttons["閉じる"].tap()
        XCTAssertTrue(app.buttons["addEvent"].waitForExistence(timeout: 10))
    }

    func testQuickInputTransfersToDetailsAndSaves() {
        let app = launch()
        let tomorrow = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: Date())!
        app.buttons["addEvent"].tap()
        let input = app.textFields["quickInput"].exists ? app.textFields["quickInput"] : app.textViews["quickInput"]
        input.tap(); input.typeText("明日11–13時 ランチ")
        app.buttons["詳細入力で調整"].tap()
        XCTAssertEqual(app.textFields["eventTitle"].value as? String, "ランチ")
        assertDatePicker(app.cells.containing(.staticText, identifier: "開始").datePickers.firstMatch, day: tomorrow, hour: 11)
        assertDatePicker(app.cells.containing(.staticText, identifier: "終了").datePickers.firstMatch, day: tomorrow, hour: 13)
        append(" 詳細確認", to: app.textFields["eventTitle"], expected: "ランチ 詳細確認")
        app.buttons["saveEvent"].tap()
        let event = app.buttons.containing(.staticText, identifier: "ランチ 詳細確認").firstMatch
        revealEvent(event, in: app)
        event.staticTexts["ランチ 詳細確認"].tap()
        XCTAssertTrue(app.navigationBars["予定の詳細"].waitForExistence(timeout: 10))
        app.buttons["editEvent"].tap()
        XCTAssertTrue(app.navigationBars["予定を編集"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["eventTitle"].value as? String, "ランチ 詳細確認")
        assertDatePicker(app.cells.containing(.staticText, identifier: "開始").datePickers.firstMatch, day: tomorrow, hour: 11)
        assertDatePicker(app.cells.containing(.staticText, identifier: "終了").datePickers.firstMatch, day: tomorrow, hour: 13)
    }

    func testPhotoPickerCancelPreservesTypedMemory() {
        executionTimeAllowance = 240
        let app = launch()
        app.buttons["tab-memory"].tap(); app.buttons["addMemory"].tap()
        let note = "写真選択キャンセルの確認"
        let input = app.textViews["memoryNoteInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        input.tap(); input.typeText(note)
        XCTAssertTrue(app.buttons["finishMemoryNote"].waitForExistence(timeout: 10))
        app.buttons["finishMemoryNote"].tap()
        let form = app.collectionViews.firstMatch
        for _ in 0..<5 {
            if app.buttons["chooseMemoryPhoto"].isHittable { break }
            form.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.2))
                .press(forDuration: 0.05, thenDragTo: form.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.6)))
        }
        app.buttons["chooseMemoryPhoto"].tap()
        let fixture = app.images.matching(NSPredicate(format: "identifier == %@ AND (label CONTAINS %@ OR label CONTAINS %@)",
                                                      "PXGGridLayout-Info", "January 02, 2001", "2001年1月2日")).firstMatch
        XCTAssertTrue(fixture.waitForExistence(timeout: 60), app.debugDescription)
        // The photo grid can enter AX before the navigation bar is hittable.
        // Resolve the picker's stable Cancel identifier, not a one-time list
        // of hittable buttons while the presentation animation is running.
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), app.debugDescription)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            cancel.exists && cancel.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        cancel.tap()
        revealInMemoryForm(input, in: app)
        XCTAssertEqual(input.value as? String, note)
        XCTAssertFalse(app.images["選択した写真"].exists)
        revealInMemoryForm(app.buttons["saveMemory"], in: app)
        app.buttons["saveMemory"].tap()
        relaunchMemory(note, in: app)
        XCTAssertFalse(memoryPhoto(in: app).exists)
    }

    func testPhotoAndMemoCreationReplacementAndRelaunch() {
        executionTimeAllowance = 300
        let app = launch()
        app.buttons["tab-memory"].tap(); app.buttons["addMemory"].tap()
        // Select the photo before opening the keyboard. A screen-wide
        // downward swipe can dismiss this sheet instead of the keyboard.
        let note = "架空の写真テスト"
        selectFixturePhoto(0, in: app)
        revealInMemoryForm(app.textViews["memoryNoteInput"], in: app)
        app.textViews["memoryNoteInput"].tap()
        app.textViews["memoryNoteInput"].typeText(note)
        revealInMemoryForm(app.buttons["saveMemory"], in: app)
        app.buttons["saveMemory"].tap()
        openMemory(note, in: app)
        let originalAspect = photoAspect(in: app, attachment: "created-photo")
        relaunchMemory(note, in: app)
        XCTAssertEqual(photoAspect(in: app, attachment: "created-photo-after-relaunch"), originalAspect, accuracy: 0.02)

        app.buttons["editMemory"].tap()
        selectFixturePhoto(1, in: app)
        revealInMemoryForm(app.textViews["memoryNoteInput"], in: app)
        let expectedNote = note + " 入替済み"
        append(" 入替済み", to: app.textViews["memoryNoteInput"], expected: expectedNote, isTextView: true)
        revealInMemoryForm(app.buttons["saveMemory"], in: app)
        app.buttons["saveMemory"].tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, expectedNote)
        let replacedAspect = photoAspect(in: app, attachment: "replaced-photo")
        // The fixtures have distinct aspect ratios (garden 4:3, icon 1:1).
        // Merely displaying the original image must not satisfy replacement.
        XCTAssertGreaterThan(abs(replacedAspect - originalAspect), 0.2)
        relaunchMemory(expectedNote, in: app)
        XCTAssertEqual(photoAspect(in: app, attachment: "replaced-photo-after-relaunch"), replacedAspect, accuracy: 0.02)
    }

    func testPhotoRemovalKeepsMemoAfterRelaunch() {
        let app = launch()
        app.buttons["tab-memory"].tap()
        let record = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空のサンプル日記")).firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 10)); record.tap()
        let note = app.staticTexts["memoryNote"].label
        XCTAssertTrue(memoryPhoto(in: app).waitForExistence(timeout: 10))
        app.buttons["editMemory"].tap()
        app.buttons["写真を外す"].tap()
        XCTAssertTrue(app.buttons["写真を選ぶ"].exists)
        app.swipeUp(); app.buttons["saveMemory"].tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, note)
        XCTAssertFalse(memoryPhoto(in: app).exists)
        relaunchMemory(note, in: app)
        XCTAssertFalse(memoryPhoto(in: app).exists)
        XCTAssertFalse(app.staticTexts["写真を読み込めません"].exists)
        // Match the reported path: an existing record whose photo was
        // removed in an earlier session, then edit its text at large size.
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        relaunchMemory(note, in: app)
        app.buttons["editMemory"].tap()
        let input = app.textViews["memoryNoteInput"]
        revealInMemoryForm(input, in: app)
        XCTAssertEqual(input.value as? String, note)
        input.tap(); input.typeText("メモ編集確認")
        let edited = input.value as? String ?? ""
        XCTAssertEqual(edited.replacingOccurrences(of: "メモ編集確認", with: ""), note)
        let expected = edited.trimmingCharacters(in: .whitespacesAndNewlines)
        revealInMemoryForm(app.buttons["saveMemory"], in: app)
        app.buttons["saveMemory"].tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, expected)
        relaunchMemory(expected, in: app)
        XCTAssertFalse(memoryPhoto(in: app).exists)
    }

    func testTabsSampleDiaryAndPlannedSettings() {
        let app = launch()
        XCTAssertTrue(app.buttons["addEvent"].waitForExistence(timeout: 10))
        app.buttons["tab-memory"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空のサンプル日記")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 3))
        app.navigationBars["日記"].buttons.firstMatch.tap()
        app.buttons["openSettings"].tap()
        let entries = ["widgetSettings", "backupSettings", "planned-外部カレンダー連携",
                       "planned-アカウント", "planned-招待", "planned-端末間同期"]
        for identifier in entries {
            let label = app.buttons[identifier]
            for _ in 0..<12 {
                if label.exists && label.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(label.exists && label.isHittable, "The setting must be reachable: \(identifier)")
            if identifier == "backupSettings" {
                label.tap()
                XCTAssertTrue(app.buttons["バックアップを書き出す"].waitForExistence(timeout: 5))
                XCTAssertTrue(app.buttons["ファイルから復元する"].exists)
                app.navigationBars["バックアップと復元"].buttons["設定"].tap()
            }
        }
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
        XCTAssertTrue(app.navigationBars["予定の詳細"].waitForExistence(timeout: 10))
        app.buttons["editEvent"].tap()
        XCTAssertTrue(app.navigationBars["予定を編集"].waitForExistence(timeout: 10))
        let title = app.textFields["eventTitle"]
        let expectedTitle = "ランチ確認 編集済み"
        append(" 編集済み", to: title, expected: expectedTitle)
        app.buttons["saveEvent"].tap()
        let detailTitle = app.staticTexts["eventDetailTitle"]
        XCTAssertTrue(detailTitle.waitForExistence(timeout: 10))
        XCTAssertEqual(detailTitle.label, expectedTitle)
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

    func testExistingPhotoMemoryEditAtAccessibilitySize() {
        executionTimeAllowance = 240
        let app = launch()
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["tab-memory"].tap()
        let original = "架空のサンプル日記。\n今日は新しい予定を立てた日。"
        openMemory(original, in: app)
        XCTAssertTrue(memoryPhoto(in: app).waitForExistence(timeout: 10))
        app.buttons["editMemory"].tap()
        XCTAssertTrue(app.navigationBars["記録を編集"].waitForExistence(timeout: 15))
        let input = app.textViews["memoryNoteInput"]
        revealInMemoryForm(input, in: app)
        XCTAssertEqual(input.value as? String, original)
        input.tap()
        // A tap may insert anywhere in multiline text. Verify the insertion
        // and preservation of every original character, independently of its position.
        let insertion = " 編集確認"
        input.typeText(insertion)
        let typed = input.value as? String ?? ""
        XCTAssertTrue(typed.contains(insertion))
        XCTAssertEqual(typed.replacingOccurrences(of: insertion, with: ""), original)
        // MemoryEntry.validated trims leading/trailing whitespace on save.
        let expected = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        revealInMemoryForm(app.buttons["saveMemory"], in: app)
        app.buttons["saveMemory"].tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, expected)
        XCTAssertTrue(memoryPhoto(in: app).exists)
        relaunchMemory(expected, in: app)
        XCTAssertTrue(memoryPhoto(in: app).waitForExistence(timeout: 10))
    }

    func testMemoCreationAndEdit() {
        let app = launch()
        app.buttons["tab-memory"].tap(); app.buttons["addMemory"].tap()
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
        app.buttons["tab-memory"].tap()
        let restored = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", expectedNote)).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        restored.tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, expectedNote)
    }

    func testTwoDigitDatesRenderAtLargeAndAccessibilitySizes() throws {
        executionTimeAllowance = 240
        for category in ["UICTContentSizeCategoryXXXL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = XCUIApplication()
            app.launchEnvironment["HOUR_UI_TESTING"] = "1"
            app.launchEnvironment["HOUR_RESET_SAMPLE"] = "1"
            app.launchEnvironment["HOUR_CALENDAR_BAND_FIXTURE"] = "1"
            app.launchArguments = ["-UIPreferredContentSizeCategoryName", category]
            app.launch()
            XCTAssertTrue(app.buttons["addEvent"].waitForExistence(timeout: 10))
            let calendar = Calendar(identifier: .gregorian)
            let parts = calendar.dateComponents([.year, .month], from: Date())
            let scroll = app.scrollViews.firstMatch
            let footer = app.buttons["tab-Calendar"]
            for number in [10, 20, 28] {
                let day = app.buttons["day-\(parts.year!)-\(parts.month!)-\(number)"]
                XCTAssertTrue(day.waitForExistence(timeout: 10))
                for _ in 0..<12 {
                    let frame = day.frame
                    if day.isHittable && frame.minY > scroll.frame.minY && frame.maxY < footer.frame.minY { break }
                    let above = frame.minY <= scroll.frame.minY
                    let upper = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.35))
                    let lower = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.6))
                    if above { upper.press(forDuration: 0.05, thenDragTo: lower) }
                    else { lower.press(forDuration: 0.05, thenDragTo: upper) }
                }
                XCTAssertTrue(day.isHittable, "\(category), day \(number), frame \(day.frame)")
                day.tap()
                XCTAssertTrue(day.isSelected)
                let screenshot = day.screenshot()
                let attachment = XCTAttachment(screenshot: screenshot)
                attachment.name = "date-\(number)-\(category)"; attachment.lifetime = .keepAlways; add(attachment)
                // Accessibility labels still contain the full date even when
                // SwiftUI visibly renders an ellipsis. Read the actual pixels.
                let cgImage = try XCTUnwrap(UIImage(data: screenshot.pngRepresentation)?.cgImage)
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["en-US"]
                request.usesLanguageCorrection = false
                try VNImageRequestHandler(cgImage: cgImage).perform([request])
                let recognized = (request.results ?? []).flatMap { $0.topCandidates(5).map(\.string) }
                XCTAssertTrue(recognized.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines) == String(number) },
                              "The actual date must render, not an ellipsis: \(recognized)")
            }
            app.terminate()
        }
    }

    func testDisplaySettingsPersistAfterRelaunch() {
        let app = launch()
        app.buttons["openSettings"].tap()
        let toggle = app.switches["darkMode"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        let before = toggle.value as? String
        tapSwitch(toggle)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", before ?? "0"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed)
        let after = toggle.value as? String
        XCTAssertNotEqual(after, before)
        app.buttons["fontSetting"].tap()
        let webFont = app.buttons["font-NotoSansJP"]
        XCTAssertTrue(webFont.waitForExistence(timeout: 10))
        XCTAssertTrue(webFont.isEnabled, "The bundled font must register")
        webFont.tap()
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launch()
        app.buttons["openSettings"].tap()
        XCTAssertTrue(app.switches["darkMode"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["darkMode"].value as? String, after)
        let fontSetting = app.buttons["fontSetting"]
        XCTAssertTrue(fontSetting.label.contains("Noto Sans JP") ||
                      (fontSetting.value as? String) == "Noto Sans JP" ||
                      app.staticTexts["Noto Sans JP"].exists)
    }

    func testMemoryCalendarMarksAndUsesSelectedDateForNewRecord() {
        let app = launch()
        app.buttons["tab-memory"].tap()
        app.buttons["memoryDateFilter"].tap()
        let calendar = Calendar(identifier: .gregorian)
        let today = Date()
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        if !calendar.isDate(yesterday, equalTo: today, toGranularity: .month) {
            app.buttons["前の月"].tap()
        }
        let date = calendar.dateComponents([.year, .month, .day], from: yesterday)
        let cell = app.buttons["memoryDate-\(date.year!)-\(date.month!)-\(date.day!)"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        XCTAssertEqual(cell.value as? String, "記録あり")
        cell.tap()
        app.buttons["applyMemoryDate"].tap()
        XCTAssertTrue(app.buttons["最新へ戻る"].waitForExistence(timeout: 10))
        app.buttons["addMemory"].tap()
        let note = "Memory calendar fixture"
        let field = editorField("memoryNoteInput", in: app)
        field.tap()
        field.typeText(note)
        XCTAssertTrue(app.buttons["finishMemoryNote"].waitForExistence(timeout: 10))
        app.buttons["finishMemoryNote"].tap()
        let save = app.buttons["saveMemory"]
        revealInMemoryForm(save, in: app)
        save.tap()
        // A draft defaulting to today would be hidden by the yesterday filter.
        openMemory(note, in: app)
    }

    func testMemoryThumbnailLongPressOpensFullScreenPhoto() {
        let app = launch()
        app.buttons["tab-memory"].tap()
        let thumbnail = app.descendants(matching: .any)["memoryListPhoto"].firstMatch
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 10))
        thumbnail.press(forDuration: 0.8)
        let close = app.buttons["閉じる"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(app.buttons["addMemory"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["memoryNote"].exists)
    }

    func testCalendarModesAndDetailedEventPersistence() {
        executionTimeAllowance = 240
        let app = launch()
        app.segmentedControls["calendarMode"].buttons["日"].tap()
        XCTAssertTrue(app.staticTexts["時刻"].waitForExistence(timeout: 10))
        app.segmentedControls["calendarMode"].buttons["週"].tap()
        XCTAssertTrue(app.staticTexts["時刻"].exists)
        app.segmentedControls["calendarMode"].buttons["月"].tap()
        app.buttons["addEvent"].tap()
        app.segmentedControls.buttons["詳細入力"].tap()
        app.textFields["eventTitle"].tap(); app.textFields["eventTitle"].typeText("架空の詳細予定")
        tapSwitch(app.switches["終日"])
        let allDay = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1"), object: app.switches["終日"])
        XCTAssertEqual(XCTWaiter.wait(for: [allDay], timeout: 10), .completed)
        for (identifier, value) in [("eventPlace", "架空の公園"), ("eventNote", "詳細の保存テスト")] {
            let field = editorField(identifier, in: app)
            field.tap(); field.typeText(value)
        }
        app.buttons["saveEvent"].tap()
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        let event = app.buttons.containing(.staticText, identifier: "架空の詳細予定").firstMatch
        revealEvent(event, in: app)
        XCTAssertTrue(event.staticTexts["終日"].exists)
        XCTAssertTrue(event.staticTexts["架空の公園"].exists)
        XCTAssertTrue(event.staticTexts["詳細の保存テスト"].exists)
    }

    func testCalendarBandsAndTimeSlotDraft() {
        // The Intel simulator completed every check in 135s; keep the same
        // assertions while allowing headroom for its slower accessibility queries.
        executionTimeAllowance = 240
        let app = XCUIApplication()
        app.launchEnvironment["HOUR_UI_TESTING"] = "1"
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = "1"
        app.launchEnvironment["HOUR_CALENDAR_BAND_FIXTURE"] = "1"
        app.launch()

        let title = "架空の連日旅行"
        let monthBand = app.buttons.matching(identifier: "monthEventBand").matching(NSPredicate(format: "label == %@", title)).firstMatch
        revealEvent(monthBand, in: app)
        let dayCells = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "day-"))
            .allElementsBoundByIndex.filter { !$0.frame.isEmpty }
        XCTAssertGreaterThanOrEqual(dayCells.count, 14)
        let heights = dayCells.map { $0.frame.height }
        let rowTops = Set(dayCells.map { $0.frame.minY }).sorted()
        let bandFrame = monthBand.frame
        let bandRow = dayCells.first { $0.frame.minY < bandFrame.midY && bandFrame.midY < $0.frame.maxY }
        XCTAssertNotNil(bandRow)
        if let bandRow {
            XCTAssertGreaterThan(bandRow.frame.maxY - bandFrame.maxY, 6,
                                 "Keep space between the month band and the next row")
        }
        let overflowDay = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND value == %@", "day-", "帯に収まらない連日予定1件"
        )).firstMatch
        XCTAssertTrue(overflowDay.exists)
        if let first = heights.first {
            XCTAssertEqual(heights.max() ?? 0, heights.min() ?? 0, accuracy: 1)
            for (upper, lower) in zip(rowTops, rowTops.dropFirst()) {
                XCTAssertEqual(lower - upper, first, accuracy: 1,
                               "Multi-day bands must not change month-grid row heights or spacing")
            }
        }
        let monthScreenshot = XCTAttachment(screenshot: app.screenshot())
        monthScreenshot.name = "calendar-month-bands"
        monthScreenshot.lifetime = .keepAlways
        add(monthScreenshot)
        monthBand.tap()
        XCTAssertTrue(app.staticTexts["eventDetailTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["eventDetailTitle"].label, title)
        app.navigationBars["予定の詳細"].buttons["閉じる"].tap()
        let overlappingEvent = app.buttons.containing(.staticText, identifier: "架空の連日合宿").firstMatch
        XCTAssertTrue(overlappingEvent.exists)

        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let monday = calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: today)!
        let mode = app.segmentedControls["calendarMode"]
        for (label, day) in [("日", today), ("週", monday)] {
            mode.buttons[label].tap()
            if label == "週" {
                let weekBand = app.buttons.matching(identifier: "weekEventBand")
                    .matching(NSPredicate(format: "label == %@", title)).firstMatch
                XCTAssertTrue(weekBand.waitForExistence(timeout: 10))
                let header = app.staticTexts["時刻"]
                XCTAssertTrue(header.exists)
                XCTAssertLessThan(weekBand.frame.minY - header.frame.midY, 44,
                                  "The band belongs directly below the dates, above the all-day rows")
                let weekScreenshot = XCTAttachment(screenshot: app.screenshot())
                weekScreenshot.name = "calendar-week-bands"
                weekScreenshot.lifetime = .keepAlways
                add(weekScreenshot)
            }
            let date = calendar.dateComponents([.year, .month, .day], from: day)
            let slot = app.buttons["timeSlot-\(date.year!)-\(date.month!)-\(date.day!)-3"]
            revealEvent(slot, in: app)
            slot.tap()
            let start = app.cells.containing(.staticText, identifier: "開始").datePickers.firstMatch
            assertDatePicker(start, day: day, hour: 1, minute: 30)
            let end = app.cells.containing(.staticText, identifier: "終了").datePickers.firstMatch
            assertDatePicker(end, day: day, hour: 2, minute: 30)
            app.navigationBars["予定を追加"].buttons["キャンセル"].tap()
        }
    }

    func testQuickAllDayCarriesPlaceAndTagToEventDetail() {
        let app = launch()
        app.buttons["addEvent"].tap()
        app.buttons["eventTag"].tap()
        app.buttons["家族"].tap()
        let input = app.textFields["quickInput"].exists ? app.textFields["quickInput"] : app.textViews["quickInput"]
        input.tap()
        input.typeText("今日 終日 架空の旅行 @架空の公園")
        app.buttons["詳細入力で調整"].tap()
        XCTAssertTrue(app.switches["終日"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["終日"].value as? String, "1")
        let place = editorField("eventPlace", in: app)
        XCTAssertEqual(place.value as? String, "架空の公園")
        app.buttons["saveEvent"].tap()
        let event = app.buttons.containing(.staticText, identifier: "架空の旅行").firstMatch
        revealEvent(event, in: app)
        event.staticTexts["架空の旅行"].tap()
        XCTAssertTrue(app.staticTexts["eventDetailPlace"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["eventDetailPlace"].label, "架空の公園")
        XCTAssertTrue(app.descendants(matching: .any)["eventDetailTag"].firstMatch.exists)
        let mapMenu = app.buttons["openEventMap"]
        XCTAssertTrue(mapMenu.waitForExistence(timeout: 10))
        mapMenu.tap()
        XCTAssertTrue(app.buttons["Appleマップ"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Google マップ"].exists)
    }
}
