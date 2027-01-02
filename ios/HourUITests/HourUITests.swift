import XCTest
import UIKit
import Vision

final class HourUITests: XCTestCase {
    func testCloudRemainsOffAndConnectionPreparationDoesNotChangeRecords() {
        let app = launch()
        app.buttons["openSettings"].tap()
        let row = app.buttons["cloudSettings"]
        revealInMemoryForm(row, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        XCTAssertTrue(app.navigationBars["iCloudと共有"].waitForExistence(timeout: 10), app.debugDescription)
        capture(app, "cloud-settings-before-toggle-query")
        // Disabled SwiftUI controls can expose their identifier on a wrapper.
        // Check the actual control value rather than assuming its AX type.
        let toggle = app.descendants(matching: .any)["personalCloudSync"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), app.debugDescription)
        revealInMemoryForm(toggle, in: app)
        XCTAssertEqual(toggle.value as? String, "0", app.debugDescription)
        let pending = app.descendants(matching: .any)["cloudConfigurationPending"].firstMatch
        if pending.exists { XCTAssertFalse(toggle.isEnabled) }
        XCTAssertFalse(app.buttons["招待・共有相手を管理"].isEnabled)
        capture(app, "cloud-off-before-configuration")
        // Return to the root screen before exercising process termination.
        // This also verifies the settings sheet's normal exit path; keep the
        // termination/relaunch assertions rather than hiding runner failures.
        app.navigationBars["iCloudと共有"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["設定"].waitForExistence(timeout: 10))
        app.buttons["閉じる"].tap()
        XCTAssertTrue(app.buttons["addEvent"].waitForExistence(timeout: 10))
        capture(app, "cloud-off-before-relaunch")
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        XCTAssertTrue(app.buttons["addEvent"].waitForExistence(timeout: 10))
        app.buttons["tab-memory"].tap()
        XCTAssertFalse(app.otherElements["memoryEmptyState"].exists)
    }

    func testEventBecomesMemoryAndKeepsRelationAfterRelaunch() {
        executionTimeAllowance = 240
        let app = launch()
        app.buttons["addEvent"].tap()
        app.textFields["eventTitle"].tap()
        app.textFields["eventTitle"].typeText("架空の思い出連携")
        app.buttons["saveEvent"].tap()
        let event = calendarEvent("架空の思い出連携", in: app)
        XCTAssertTrue(event.waitForExistence(timeout: 10))
        event.tap()
        let memory = app.buttons["eventMemory"]
        XCTAssertTrue(memory.waitForExistence(timeout: 10))
        for _ in 0..<4 { if memory.isHittable { break }; app.swipeUp() }
        XCTAssertEqual(memory.label, "思い出を残す")
        memory.tap()
        XCTAssertTrue(app.staticTexts["memorySourceTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memorySourceTitle"].label, "架空の思い出連携")
        let note = app.textViews["memoryNoteInput"]
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap(); note.typeText("架空の楽しかった出来事")
        app.buttons["finishMemoryNote"].tap()
        app.buttons["saveMemory"].tap()
        XCTAssertTrue(memory.waitForExistence(timeout: 10))
        XCTAssertEqual(memory.label, "思い出を見る")
        memory.tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, "架空の楽しかった出来事")
        XCTAssertTrue(app.buttons["memorySourceEvent"].exists)
        capture(app, "linked-event-memory")
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        app.launch()
        XCTAssertTrue(event.waitForExistence(timeout: 10))
        event.tap()
        XCTAssertTrue(memory.waitForExistence(timeout: 10))
        for _ in 0..<4 { if memory.isHittable { break }; app.swipeUp() }
        XCTAssertEqual(memory.label, "思い出を見る")
        memory.tap()
        XCTAssertTrue(app.staticTexts["memoryNote"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["memoryNote"].label, "架空の楽しかった出来事")
    }

    func testFreshInstallStartsEmptyAndKeepsFirstEvent() {
        executionTimeAllowance = 240
        let app = XCUIApplication()
        app.launchEnvironment["HOUR_UI_TESTING"] = "1"
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = "1"
        app.launchEnvironment["HOUR_EMPTY_START"] = "1"
        app.launch()
        XCTAssertTrue(app.otherElements["calendarEmptyState"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "サンプル：")).firstMatch.exists)
        capture(app, "first-launch-calendar")
        app.buttons["tab-Wish"].tap()
        XCTAssertTrue(app.otherElements["wishEmptyState"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["wishFilter-all"].exists)
        XCTAssertTrue(app.buttons["addWish"].isHittable)
        app.buttons["addWish"].tap()
        XCTAssertTrue(app.textFields["wishTitle"].waitForExistence(timeout: 10))
        app.buttons["キャンセル"].tap()
        assertFreshAddButton("addWish", in: app)
        capture(app, "first-launch-wish")
        app.buttons["tab-memory"].tap()
        XCTAssertTrue(app.otherElements["memoryEmptyState"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["addMemory"].isHittable)
        app.buttons["addMemory"].tap()
        XCTAssertTrue(app.textViews["memoryNoteInput"].waitForExistence(timeout: 10))
        app.buttons["キャンセル"].tap()
        assertFreshAddButton("addMemory", in: app)
        capture(app, "first-launch-memory")
        app.buttons["tab-Calendar"].tap()
        app.buttons["addEvent"].tap()
        app.textFields["eventTitle"].tap()
        app.textFields["eventTitle"].typeText("架空の最初の予定")
        app.buttons["saveEvent"].tap()
        let event = calendarEvent("架空の最初の予定", in: app)
        XCTAssertTrue(event.waitForExistence(timeout: 10))
        app.terminate()
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil
        // Return to the usual fixture mode: the saved library must win over seeding.
        app.launchEnvironment["HOUR_EMPTY_START"] = nil
        app.launch()
        XCTAssertTrue(event.waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["calendarEmptyState"].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "サンプル：")).firstMatch.exists)
        app.buttons["tab-memory"].tap()
        XCTAssertTrue(app.otherElements["memoryEmptyState"].waitForExistence(timeout: 10))
    }

    private func assertFreshAddButton(_ identifier: String, in app: XCUIApplication) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        XCTAssertTrue(button.isHittable)
        XCTAssertGreaterThanOrEqual(button.frame.width, 44)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        XCTAssertGreaterThan(button.frame.midX, app.frame.midX)
        XCTAssertLessThan(button.frame.maxY, app.buttons["tab-memory"].frame.minY)
        guard let image = UIImage(data: button.screenshot().pngRepresentation)?.cgImage else {
            XCTFail("The empty-state Add button must render"); return
        }
        XCTAssertLessThan(imageLuminance(image), 0.7, "The Add button must be visibly filled")
    }

    func testSettingsPreviewsAndChoicesPersist() {
        executionTimeAllowance = 300
        let app = launch()
        func reveal(_ element: XCUIElement) {
            let scroll = entryScroll(in: app)
            for _ in 0..<10 {
                let bottom = min(scroll.frame.maxY, app.frame.maxY - 24)
                if element.exists && element.isHittable,
                   element.frame.minY >= scroll.frame.minY,
                   element.frame.maxY <= bottom { return }
                scroll.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(element.isHittable)
            XCTAssertLessThanOrEqual(element.frame.maxY, min(scroll.frame.maxY, app.frame.maxY - 24))
        }
        func verifyPreviewPhoto() {
            let photo = app.descendants(matching: .any)["memoryLayoutSamplePhoto"].firstMatch
            XCTAssertTrue(photo.waitForExistence(timeout: 10))
            reveal(photo)
            let image = UIImage(data: photo.screenshot().pngRepresentation)?.cgImage
            XCTAssertNotNil(image)
            if let image {
                // The artificial garden has green ground in its lower quarter.
                let ground = image.cropping(to: CGRect(x: 0, y: Double(image.height) * 0.7,
                                                       width: Double(image.width), height: Double(image.height) * 0.25))
                XCTAssertNotNil(ground)
                if let ground {
                    let luminance = imageLuminance(ground)
                    XCTAssertGreaterThanOrEqual(luminance, 0)
                    XCTAssertLessThan(luminance, 0.9, "The sample photo must actually render, not leave a blank area")
                }
            }
        }
        app.buttons["openSettings"].tap()
        XCTAssertTrue(app.buttons["fontSetting"].waitForExistence(timeout: 10), "Opening settings must present its rows before navigating")
        app.buttons["fontSetting"].tap()
        let preview = app.descendants(matching: .any)["fontLivePreview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        let previewTitle = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "一緒にランチ")).firstMatch
        let originalHeight = previewTitle.frame.height
        capture(app, "settings-font-standard-preview")
        let extra = app.buttons["textSize-2"]
        reveal(extra); extra.tap()
        XCTAssertTrue(extra.isSelected)
        XCTAssertTrue(app.navigationBars["文字"].exists, "Changing size must keep the settings sheet open")
        XCTAssertTrue(preview.exists)
        XCTAssertGreaterThan(previewTitle.frame.height, originalHeight, "The live sample itself must become larger")
        capture(app, "settings-font-extra-large-preview")
        XCTAssertFalse(app.buttons["フォントのライセンス"].exists)
        let reset = app.buttons["resetTypography"]
        reveal(reset); reset.tap()
        expectation(for: NSPredicate(format: "selected == true"), evaluatedWith: app.buttons["textSize-0"])
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.buttons["textSize-0"].isSelected)
        XCTAssertEqual(previewTitle.frame.height, originalHeight, accuracy: 1, "Reset must restore the actual preview size")
        app.navigationBars["文字"].buttons.firstMatch.tap()
        app.buttons["calendarSettings"].tap()
        let picker = app.segmentedControls["firstWeekdayPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.buttons["日曜日"].tap()
        XCTAssertTrue(picker.buttons["日曜日"].isSelected)
        XCTAssertEqual(app.descendants(matching: .any)["weekStartPreview"].firstMatch.value as? String, "日曜日から土曜日")
        capture(app, "settings-sunday-preview")
        app.navigationBars["カレンダー表示"].buttons.firstMatch.tap()
        let memory = app.buttons["memoryLayoutSettings"]
        reveal(memory); memory.tap()
        let list = app.buttons["memoryLayout-compact"]
        XCTAssertTrue(list.waitForExistence(timeout: 10)); list.tap()
        XCTAssertTrue(list.isSelected)
        XCTAssertTrue(app.descendants(matching: .any)["memoryLayoutPreview"].firstMatch.exists)
        verifyPreviewPhoto()
        capture(app, "settings-memory-list-preview")
        app.buttons["memoryLayout-diary"].tap()
        verifyPreviewPhoto()
        capture(app, "settings-memory-diary-preview")
        list.tap()
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        app.buttons["openSettings"].tap()
        app.buttons["calendarSettings"].tap()
        XCTAssertTrue(app.segmentedControls["firstWeekdayPicker"].buttons["日曜日"].isSelected)
        app.segmentedControls["firstWeekdayPicker"].buttons["月曜日"].tap()
        capture(app, "settings-monday-preview")
        app.navigationBars["カレンダー表示"].buttons.firstMatch.tap()
        reveal(memory); memory.tap()
        XCTAssertTrue(app.buttons["memoryLayout-compact"].isSelected)
    }

    func testBirthdayAndAnniversaryGroupsSaveAndReopen() {
        executionTimeAllowance = 240
        let app = launch()
        app.buttons["openSettings"].tap()
        let settings = app.buttons["milestoneSettings"]
        for _ in 0..<4 where !settings.isHittable { app.swipeUp() }
        settings.tap()
        for (id, name) in [("addBirthday", "架空の誕生日"), ("addMilestone", "架空の記念日")] {
            let add = app.buttons[id]
            for _ in 0..<4 where !add.isHittable { app.swipeUp() }
            add.tap()
            let field = app.textFields["milestoneTitle"]
            XCTAssertTrue(field.waitForExistence(timeout: 10)); field.tap(); field.typeText(name)
            app.navigationBars.buttons["保存"].tap()
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 10))
        }
        capture(app, "settings-birthday-anniversary-groups")
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        app.buttons["openSettings"].tap()
        for _ in 0..<4 where !settings.isHittable { app.swipeUp() }
        settings.tap()
        XCTAssertTrue(app.staticTexts["架空の誕生日"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["架空の記念日"].exists)
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "milestone-")).containing(.staticText, identifier: "架空の誕生日").firstMatch
        row.swipeLeft()
        app.buttons["削除"].firstMatch.tap()
        let removed = NSPredicate(format: "exists == false")
        expectation(for: removed, evaluatedWith: app.staticTexts["架空の誕生日"])
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.staticTexts["架空の記念日"].exists, "Deleting from birthdays must preserve anniversaries")
        app.terminate(); app.launch()
        app.buttons["openSettings"].tap()
        for _ in 0..<4 where !settings.isHittable { app.swipeUp() }
        settings.tap()
        XCTAssertFalse(app.staticTexts["架空の誕生日"].exists)
        XCTAssertTrue(app.staticTexts["架空の記念日"].exists)

        // Reopen Calendar with the saved anniversary and verify all three presentations.
        app.terminate(); app.launch()
        let today = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        let cell = app.buttons["day-\(today.year!)-\(today.month!)-\(today.day!)"]
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        XCTAssertTrue(cell.label.contains("架空の記念日"))
        cell.tap()
        capture(app, "calendar-month-milestone")
        let caption = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "calendarMilestoneCaption", "架空の記念日"
        )).firstMatch
        XCTAssertTrue(caption.waitForExistence(timeout: 10))
        XCTAssertFalse(caption.label.contains("♡"))
        for mode in ["週", "日"] {
            app.buttons["calendarMode-" + mode].tap()
            XCTAssertTrue(caption.waitForExistence(timeout: 10))
            XCTAssertFalse(caption.label.contains("♡"))
            capture(app, "calendar-milestone-" + mode)
        }
    }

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
        app.buttons["wishTag-0"].tap()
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
        let eventTag = app.buttons["eventTag-0"]
        XCTAssertTrue(eventTag.waitForExistence(timeout: 10))
        XCTAssertTrue(eventTag.isSelected, "Wish tag must carry into the unified event editor")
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
        color.tap()
        XCTAssertTrue(app.buttons["palette-5E94C6"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "palette-")).count, 16)
        app.buttons["palette-5E94C6"].tap()
        XCTAssertTrue(app.buttons["palette-5E94C6"].isSelected)
        capture(app, "unified-tag-palette")
        app.buttons["paletteComplete"].tap()
        XCTAssertTrue(color.waitForExistence(timeout: 10))
        XCTAssertEqual(color.value as? String, "5E94C6")
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        app.buttons["openSettings"].tap(); app.buttons["tagSettings"].tap()
        XCTAssertTrue(app.buttons["tagColor-0"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["tagColor-0"].value as? String, "5E94C6")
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
            XCTAssertFalse(app.staticTexts["hourLogo"].exists)
            XCTAssertTrue(app.buttons["openSettings"].isHittable)
            for name in ["Wish", "Calendar", "memory"] {
                XCTAssertFalse(header.staticTexts[name].exists)
            }
            let addIdentifier = tab == "Wish" ? "addWish" : tab == "Calendar" ? "addEvent" : "addMemory"
            let addButton = app.buttons[addIdentifier]
            XCTAssertTrue(addButton.isHittable)
            XCTAssertGreaterThanOrEqual(addButton.frame.width, 44)
            XCTAssertGreaterThanOrEqual(addButton.frame.height, 44)
            XCTAssertGreaterThan(addButton.frame.midX, app.frame.midX)
            XCTAssertGreaterThan(addButton.frame.minY, app.frame.height * 0.6)
            XCTAssertLessThan(addButton.frame.maxY, navigation.frame.minY)
            let buttonImage = UIImage(data: addButton.screenshot().pngRepresentation)?.cgImage
            XCTAssertNotNil(buttonImage)
            if let buttonImage {
                let luminance = imageLuminance(buttonImage)
                XCTAssertGreaterThanOrEqual(luminance, 0)
                XCTAssertLessThan(luminance, 0.7, "The filled Add button must actually be drawn, not just present in accessibility")
            }
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "approved-design-" + tab
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        // Make the previous test's process transition explicit rather than
        // leaving launch() to terminate a foreground app inside Xcode.
        if app.state == .runningForeground || app.state == .runningBackground || app.state == .runningBackgroundSuspended {
            let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            attachment.name = "before-test-process-stop"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCUIDevice.shared.press(.home)
            app.terminate()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "Previous test process did not terminate")
        }
        app.launchEnvironment["HOUR_UI_TESTING"] = "1"
        app.launchEnvironment["HOUR_RESET_SAMPLE"] = "1"
        app.launch()
        // Process launch can finish before SwiftUI has drawn its first screen.
        // Wait for a usable calendar control rather than tapping during that
        // transition; a missed settings tap must still fail its destination check.
        let ready = app.buttons["addEvent"]
        XCTAssertTrue(ready.waitForExistence(timeout: 15), "The initial calendar must appear")
        expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: ready)
        waitForExpectations(timeout: 10)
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

    private func calendarEvent(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "calendarEvent-"))
            .containing(.staticText, identifier: title).firstMatch
    }
    private func revealMemoryRecord(_ record: XCUIElement, in app: XCUIApplication) -> XCUICoordinate {
        XCTAssertTrue(record.waitForExistence(timeout: 10))
        let scroll = app.scrollViews.firstMatch
        let add = app.buttons["addMemory"]
        for _ in 0..<8 {
            let bottom = min(scroll.frame.maxY, add.frame.minY - 8)
            // An accessibility-size paragraph can be taller than the viewport.
            // Tap its visible intersection instead of oscillating until the
            // whole paragraph fits, or tapping a centre hidden below Add.
            let viewport = CGRect(x: scroll.frame.minX + 4, y: scroll.frame.minY + 4,
                                  width: max(0, scroll.frame.width - 8),
                                  height: max(0, bottom - scroll.frame.minY - 8))
            let visible = record.frame.intersection(viewport)
            if record.isHittable, !visible.isNull, !visible.isEmpty,
               visible.width >= min(44, record.frame.width),
               visible.height >= min(44, record.frame.height) {
                return app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
                    .withOffset(CGVector(dx: visible.midX - app.frame.minX,
                                         dy: visible.midY - app.frame.minY))
            }
            let origin = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0))
            let height = max(0, bottom - scroll.frame.minY)
            let top = origin.withOffset(CGVector(dx: 0, dy: height * 0.18))
            let low = origin.withOffset(CGVector(dx: 0, dy: height * 0.78))
            if record.frame.minY < scroll.frame.minY { top.press(forDuration: 0.05, thenDragTo: low) }
            else { low.press(forDuration: 0.05, thenDragTo: top) }
        }
        capture(app, "memory-record-reveal-failed")
        XCTFail("Could not reveal a tappable diary region. Record: \(record.frame), viewport: \(scroll.frame), Add: \(add.frame)")
        return record.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }
    private func revealEvent(_ event: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(event.waitForExistence(timeout: 10))
        let scroll = app.scrollViews.firstMatch
        let add = app.buttons["addEvent"]
        for _ in 0..<8 {
            let bottom = min(scroll.frame.maxY, add.frame.minY - 8)
            if event.isHittable, event.frame.minY >= scroll.frame.minY, event.frame.maxY <= bottom { return }
            let origin = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0))
            let height = max(0, bottom - scroll.frame.minY)
            let top = origin.withOffset(CGVector(dx: 0, dy: height * 0.18))
            let low = origin.withOffset(CGVector(dx: 0, dy: height * 0.78))
            if event.frame.minY < scroll.frame.minY { top.press(forDuration: 0.05, thenDragTo: low) }
            else { low.press(forDuration: 0.05, thenDragTo: top) }
        }
        XCTFail("Could not reveal the calendar control above the Add button")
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
        let visibleRecord = revealMemoryRecord(record, in: app)
        visibleRecord.tap()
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
        // The unified editor uses a compact native switch, rather than the
        // old Form row. Let accessibility choose its actual hit point.
        element.tap()
    }

    private func entryScroll(in app: XCUIApplication) -> XCUIElement {
        let page = app.scrollViews["hourPageScroll"].firstMatch
        if page.exists { return page }
        if app.collectionViews.firstMatch.exists { return app.collectionViews.firstMatch }
        return app.scrollViews.firstMatch
    }
    private func editorField(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        if identifier == "eventNote", !app.textFields[identifier].exists, !app.textViews[identifier].exists {
            let disclosure = app.buttons["メモを追加"]
            revealInMemoryForm(disclosure, in: app); disclosure.tap()
        }
        let field = app.textViews[identifier].exists ? app.textViews[identifier] : app.textFields[identifier]
        revealInMemoryForm(field, in: app)
        return field
    }
    private func revealInMemoryForm(_ element: XCUIElement, in app: XCUIApplication) {
        let scroll = entryScroll(in: app)
        for _ in 0..<12 {
            let introduction = app.staticTexts["Speed up your typing by sliding your finger across the letters to compose a word."]
            if introduction.exists { app.buttons["Continue"].tap() }
            // Lazy Form rows may not exist in AX until scrolled onscreen.
            // Reading their identifier first throws instead of allowing the scroll.
            if element.exists, ["saveMemory", "saveEvent"].contains(element.identifier), element.isHittable { return }
            let bottom = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.minY : scroll.frame.maxY
            if element.exists, element.isHittable, element.frame.minY >= scroll.frame.minY,
               element.frame.maxY < bottom - 4 { return }
            // Keep the drag inside the visible content, above the keyboard.
            let visibleHeight = max(0, min(scroll.frame.maxY, bottom) - scroll.frame.minY)
            let origin = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0))
            let top = origin.withOffset(CGVector(dx: 0, dy: visibleHeight * 0.18))
            let low = origin.withOffset(CGVector(dx: 0, dy: visibleHeight * 0.78))
            if element.exists && element.frame.minY < scroll.frame.minY { top.press(forDuration: 0.05, thenDragTo: low) }
            else { low.press(forDuration: 0.05, thenDragTo: top) }
        }
        XCTFail("Could not reveal control after scrolling. \(app.debugDescription)")
    }
    private func revealInTimeline(_ element: XCUIElement, in app: XCUIApplication) {
        let scroll = app.scrollViews["dayTimeline"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 10))
        for _ in 0..<12 {
            if element.exists, element.isHittable, element.frame.minY >= scroll.frame.minY,
               element.frame.maxY <= scroll.frame.maxY { return }
            let top = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.2))
            let low = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.8))
            if element.exists && element.frame.minY < scroll.frame.minY { top.press(forDuration: 0.05, thenDragTo: low) }
            else { low.press(forDuration: 0.05, thenDragTo: top) }
        }
        XCTFail("Could not reveal timeline slot")
    }
    private func setEditorTime(_ target: String, hour: Int, minute: Int, in app: XCUIApplication) {
        app.buttons["eventTime-" + target].tap()
        let query = app.datePickers["eventTimePicker"].pickerWheels
        XCTAssertTrue(query.element(boundBy: 0).waitForExistence(timeout: 10))
        let wheels = query.allElementsBoundByIndex
        XCTAssertTrue([2, 3].contains(wheels.count), "Expected a native 24-hour or 12-hour picker")
        let period = wheels.firstIndex {
            let value = ($0.value as? String ?? "").trimmingCharacters(in: .whitespaces)
            return ["午前", "午後", "AM", "PM", "am", "pm"].contains(value)
        }
        let clock = wheels.enumerated().filter { $0.offset != period }.map { $0.element }
        guard clock.count == 2 else { XCTFail("Could not identify the native hour and minute wheels"); return }
        if let period {
            let value = wheels[period].value as? String ?? ""
            let label = value.contains("午") ? (hour < 12 ? "午前" : "午後") : (hour < 12 ? "AM" : "PM")
            wheels[period].adjust(toPickerWheelValue: value == value.lowercased() ? label.lowercased() : label)
        }
        func setNumber(_ number: Int, on wheel: XCUIElement) {
            let value = wheel.value as? String ?? ""
            guard let range = value.range(of: "[0-9]+", options: .regularExpression) else {
                XCTFail("The picker wheel did not expose a numeric value: \(value)"); return
            }
            if Int(value[range]) == number { return }
            let digits = value[range].count
            let text = digits == 2 ? String(format: "%02d", number) : String(number)
            // Native wheel values accept the number, not the localized 時/分
            // suffix included in the accessibility display value.
            wheel.adjust(toPickerWheelValue: text)
        }
        let displayedHour = period == nil ? hour : (hour % 12 == 0 ? 12 : hour % 12)
        setNumber(displayedHour, on: clock[0]); setNumber(minute, on: clock[1])
        app.buttons["finishEventDate"].tap()
    }
    private func selectCalendarDay(_ day: Date, in app: XCUIApplication) {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        let date = app.buttons["day-\(parts.year!)-\(parts.month!)-\(parts.day!)"]
        if !date.exists { app.buttons["次の月"].tap() }
        revealEvent(date, in: app); date.tap()
    }
    private func selectWeekDay(_ day: Date, in app: XCUIApplication) {
        app.buttons["calendarMode-週"].tap()
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        let date = app.buttons["weekDay-\(parts.year!)-\(parts.month!)-\(parts.day!)"]
        revealEvent(date, in: app); date.tap()
        XCTAssertTrue(app.scrollViews["dayTimeline"].waitForExistence(timeout: 10))
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot()); image.name = name; image.lifetime = .keepAlways; add(image)
    }
    private func screenLuminance(_ app: XCUIApplication) -> Double {
        guard let image = UIImage(data: app.screenshot().pngRepresentation)?.cgImage,
              let crop = image.cropping(to: CGRect(x: Double(image.width) * 0.1, y: Double(image.height) * 0.2,
                                                   width: Double(image.width) * 0.8, height: Double(image.height) * 0.6)) else { return -1 }
        return imageLuminance(crop)
    }
    private func imageLuminance(_ image: CGImage) -> Double {
        var pixels = [UInt8](repeating: 0, count: 4)
        let luminance = pixels.withUnsafeMutableBytes { bytes -> Double in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return -1 }
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let p = bytes.bindMemory(to: UInt8.self)
            return (0.2126 * Double(p[0]) + 0.7152 * Double(p[1]) + 0.0722 * Double(p[2])) / 255
        }
        return luminance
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
        let row = calendarEvent(oldTitle, in: app)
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
        let edited = calendarEvent(oldTitle + " 編集済み", in: app)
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

    func testUnifiedInputSelectsDateAndTimeAndSaves() {
        executionTimeAllowance = 240
        let app = launch()
        let tomorrow = Calendar(identifier: .gregorian).date(byAdding: .day, value: 1, to: Date())!
        selectCalendarDay(tomorrow, in: app)
        app.buttons["addEvent"].tap()
        XCTAssertFalse(app.textFields["quickInput"].exists)
        XCTAssertFalse(app.segmentedControls.buttons["詳細入力"].exists)
        app.textFields["eventTitle"].tap(); app.textFields["eventTitle"].typeText("ランチ 詳細確認")
        setEditorTime("start", hour: 11, minute: 0, in: app)
        setEditorTime("end", hour: 13, minute: 0, in: app)
        assertDatePicker(app.buttons["eventTime-start"], day: tomorrow, hour: 11)
        assertDatePicker(app.buttons["eventTime-end"], day: tomorrow, hour: 13)
        capture(app, "unified-event-editor")
        app.buttons["saveEvent"].tap()
        let event = calendarEvent("ランチ 詳細確認", in: app)
        revealEvent(event, in: app); event.staticTexts["ランチ 詳細確認"].tap()
        XCTAssertTrue(app.navigationBars["予定の詳細"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["eventSharingIndicator"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["共有設定"].exists)
        let dateParts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .weekday], from: tomorrow)
        let weekday = ["日", "月", "火", "水", "木", "金", "土"][dateParts.weekday! - 1]
        let expectedDate = "\(dateParts.year!)年\(dateParts.month!)月\(dateParts.day!)日（\(weekday)）"
        XCTAssertEqual(app.staticTexts["eventDetailDate"].label, expectedDate)
        XCTAssertEqual(app.staticTexts["eventDetailTime"].label, "11:00–13:00")
        capture(app, "unified-event-detail")
        app.buttons["editEvent"].tap()
        XCTAssertEqual(app.textFields["eventTitle"].value as? String, "ランチ 詳細確認")
        assertDatePicker(app.buttons["eventTime-start"], day: tomorrow, hour: 11)
        assertDatePicker(app.buttons["eventTime-end"], day: tomorrow, hour: 13)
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
        let form = entryScroll(in: app)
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
        // Photo removal, accessibility-size editing and repeated relaunches
        // take longer than XCTest's default 120s on a hosted Intel simulator.
        // Preserve every assertion and use the same budget as other long
        // memory persistence scenarios; do not let a test timeout poison the
        // following test's process/automation session.
        executionTimeAllowance = 240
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
        app.navigationBars["記録の詳細"].buttons.firstMatch.tap()
        app.buttons["openSettings"].tap()
        for identifier in ["widgetSettings", "backupSettings", "integrationSettings"] {
            let row = app.buttons[identifier]
            revealInMemoryForm(row, in: app)
            XCTAssertTrue(row.isHittable, identifier)
        }
        let backup = app.buttons["backupSettings"]
        revealInMemoryForm(backup, in: app); backup.tap()
        XCTAssertTrue(app.buttons["バックアップを書き出す"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["ファイルから復元する"].exists)
        app.navigationBars["バックアップと復元"].buttons.firstMatch.tap()
        let integrations = app.buttons["integrationSettings"]
        revealInMemoryForm(integrations, in: app); integrations.tap()
        for identifier in ["planned-外部カレンダー連携", "planned-アカウント", "planned-招待", "planned-端末間同期"] {
            XCTAssertTrue(app.buttons[identifier].waitForExistence(timeout: 10), identifier)
        }

    }

    func testUnifiedEventEditAndRelaunch() {
        let app = launch()
        app.buttons["addEvent"].tap()
        app.textFields["eventTitle"].tap(); app.textFields["eventTitle"].typeText("ランチ確認")
        app.buttons["saveEvent"].tap()
        let event = calendarEvent("ランチ確認", in: app)
        revealEvent(event, in: app); event.staticTexts["ランチ確認"].tap()
        XCTAssertTrue(app.navigationBars["予定の詳細"].waitForExistence(timeout: 10))
        app.buttons["editEvent"].tap()
        XCTAssertTrue(app.navigationBars["予定を編集"].waitForExistence(timeout: 10))
        let expected = "ランチ確認 編集済み"
        append(" 編集済み", to: app.textFields["eventTitle"], expected: expected)
        app.buttons["saveEvent"].tap()
        XCTAssertTrue(app.staticTexts["eventDetailTitle"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["eventDetailTitle"].label, expected)
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        let restored = calendarEvent(expected, in: app)
        revealEvent(restored, in: app)
        XCTAssertTrue(restored.exists)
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
        func revealDate(_ day: XCUIElement, in app: XCUIApplication) {
            XCTAssertTrue(day.waitForExistence(timeout: 10))
            let scroll = app.scrollViews.firstMatch
            for _ in 0..<16 {
                let top = scroll.frame.minY + 8
                let bottom = min(scroll.frame.maxY, app.buttons["addEvent"].frame.minY - 8)
                let frame = day.frame
                if day.isHittable, frame.minY >= top, frame.maxY <= bottom { return }
                // Large flicks can overshoot a complete row at accessibility
                // sizes. Move a small measured distance and stop momentum.
                let middle = (top + bottom) / 2
                let distance = min(70, max(20, abs(frame.midY - middle) * 0.5))
                let upward = frame.midY > middle
                let origin = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0))
                let startY = middle - scroll.frame.minY + (upward ? distance / 2 : -distance / 2)
                let finishY = middle - scroll.frame.minY + (upward ? -distance / 2 : distance / 2)
                origin.withOffset(CGVector(dx: 0, dy: startY))
                    .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: 0, dy: finishY)),
                           withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            XCTFail("Date not fully visible: \(day.identifier), cell \(day.frame), scroll \(scroll.frame), add \(app.buttons["addEvent"].frame)")
        }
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
            for number in [10, 20, 28] {
                let day = app.buttons["day-\(parts.year!)-\(parts.month!)-\(number)"]
                revealDate(day, in: app)
                XCTAssertTrue(day.isHittable, "\(category), day \(number), frame \(day.frame)")
                // The center of a populated cell is an independently tappable
                // event band. Select the date-number area above those bands.
                day.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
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
        executionTimeAllowance = 240
        let app = launch()
        app.buttons["openSettings"].tap(); app.buttons["appearanceSettings"].tap()
        XCTAssertTrue(app.buttons["appearance-light"].waitForExistence(timeout: 10))
        let light = screenLuminance(app)
        XCTAssertGreaterThanOrEqual(light, 0)
        app.buttons["appearance-dark"].tap()
        XCTAssertTrue(app.buttons["appearance-dark"].isSelected)
        let dark = screenLuminance(app)
        XCTAssertGreaterThanOrEqual(dark, 0)
        XCTAssertLessThan(dark, light - 0.2, "The OPEN settings sheet must change, not just its background")
        capture(app, "unified-dark-appearance")
        app.buttons["themeSetting"].tap()
        XCTAssertTrue(app.buttons["palette-4F8C63"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "palette-")).count, 16)
        app.buttons["palette-4F8C63"].tap(); app.buttons["paletteComplete"].tap()
        app.navigationBars["外観"].buttons.firstMatch.tap()
        app.buttons["fontSetting"].tap()
        let font = app.buttons["font-丸ゴシック"]
        XCTAssertTrue(font.waitForExistence(timeout: 10)); font.tap()
        XCTAssertTrue(font.isSelected)
        XCTAssertFalse(app.buttons["font-NotoSansJP"].exists)
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        app.buttons["openSettings"].tap()
        XCTAssertTrue(app.buttons["fontSetting"].label.contains("丸ゴシック") || app.staticTexts["丸ゴシック"].exists)
        app.buttons["appearanceSettings"].tap()
        XCTAssertTrue(app.buttons["appearance-dark"].isSelected)
        XCTAssertLessThan(screenLuminance(app), light - 0.2)
        app.buttons["themeSetting"].tap()
        XCTAssertTrue(app.buttons["palette-4F8C63"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["palette-4F8C63"].isSelected)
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
        app.buttons["calendarMode-日"].tap()
        XCTAssertTrue(app.scrollViews["dayTimeline"].waitForExistence(timeout: 10))
        capture(app, "unified-calendar-day")
        app.buttons["calendarMode-週"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["weekAgenda"].firstMatch.waitForExistence(timeout: 10))
        capture(app, "unified-calendar-week")
        app.buttons["calendarMode-月"].tap(); app.buttons["addEvent"].tap()
        app.textFields["eventTitle"].tap(); app.textFields["eventTitle"].typeText("架空の詳細予定")
        tapSwitch(app.switches["eventAllDay"])
        XCTAssertEqual(app.switches["eventAllDay"].value as? String, "1")
        for (identifier, value) in [("eventPlace", "架空の公園"), ("eventNote", "詳細の保存テスト")] {
            let field = editorField(identifier, in: app); field.tap(); field.typeText(value)
        }
        app.buttons["saveEvent"].tap()
        app.terminate(); app.launchEnvironment["HOUR_RESET_SAMPLE"] = nil; app.launch()
        let event = calendarEvent("架空の詳細予定", in: app)
        revealEvent(event, in: app)
        XCTAssertTrue(event.staticTexts["終日"].exists)
        XCTAssertTrue(event.staticTexts["架空の公園"].exists)
        event.staticTexts["架空の詳細予定"].tap()
        XCTAssertTrue(app.staticTexts["詳細の保存テスト"].waitForExistence(timeout: 10))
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
            format: "identifier BEGINSWITH %@ AND value == %@", "day-", "表示しきれない予定1件"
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
        let overlappingEvent = calendarEvent("架空の連日合宿", in: app)
        XCTAssertTrue(overlappingEvent.exists)

        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today)
        let monday = calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: today)!
        app.buttons["calendarMode-週"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["weekAgenda"].firstMatch.waitForExistence(timeout: 10))
        let weekly = calendarEvent(title, in: app)
        revealEvent(weekly, in: app); XCTAssertTrue(weekly.isHittable)
        capture(app, "calendar-week-bands")
        for day in [today, monday] {
            selectWeekDay(day, in: app)
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            let slot = app.buttons["timeSlot-\(parts.year!)-\(parts.month!)-\(parts.day!)-17"]
            revealInTimeline(slot, in: app); slot.tap()
            XCTAssertTrue(app.textFields["eventTitle"].waitForExistence(timeout: 10))
            assertDatePicker(app.buttons["eventTime-start"], day: day, hour: 8, minute: 30)
            assertDatePicker(app.buttons["eventTime-end"], day: day, hour: 9, minute: 30)
            app.navigationBars["予定を追加"].buttons["キャンセル"].tap()
            app.buttons["calendarMode-週"].tap()
        }

    }

    func testUnifiedAllDayCarriesPlaceAndTagToEventDetail() {
        executionTimeAllowance = 240
        let app = launch()
        app.buttons["addEvent"].tap()
        app.textFields["eventTitle"].tap(); app.textFields["eventTitle"].typeText("架空の旅行")
        tapSwitch(app.switches["eventAllDay"])
        revealInMemoryForm(app.buttons["eventTag-0"], in: app)
        app.buttons["eventTag-0"].tap()
        XCTAssertEqual(app.switches["eventAllDay"].value as? String, "1")
        let place = editorField("eventPlace", in: app); place.tap(); place.typeText("架空の公園")
        app.buttons["saveEvent"].tap()
        let event = calendarEvent("架空の旅行", in: app)
        revealEvent(event, in: app); event.staticTexts["架空の旅行"].tap()
        XCTAssertTrue(app.staticTexts["eventDetailPlace"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["eventDetailPlace"].label, "架空の公園")
        XCTAssertTrue(app.descendants(matching: .any)["eventDetailTag"].firstMatch.exists)
        app.buttons["openEventMap"].tap()
        XCTAssertTrue(app.buttons["Appleマップ"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Google マップ"].exists)
    }
}
