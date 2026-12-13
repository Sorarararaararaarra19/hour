import XCTest
#if SWIFT_PACKAGE
@testable import HourCore
#else
@testable import Hour
#endif

final class HourCoreTests: XCTestCase {
    private let calendar = MonthCalendar.gregorian(timeZone: TimeZone(identifier: "Asia/Tokyo")!)

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testRequestedQuickInput() throws {
        let event = try QuickEventParser.parse("明日11–13時 ランチ", now: date(2026, 12, 13, 23, 59), calendar: calendar)
        XCTAssertEqual(event.title, "ランチ")
        XCTAssertEqual(event.start, date(2026, 12, 14, 11))
        XCTAssertEqual(event.end, date(2026, 12, 14, 13))
    }

    func testRelativeDayCrossesYear() throws {
        let event = try QuickEventParser.parse("明日11-13時 ランチ", now: date(2026, 12, 31), calendar: calendar)
        XCTAssertEqual(event.start, date(2027, 1, 1, 11))
    }

    func testFullWidthAndMinutes() throws {
        let event = try QuickEventParser.parse("明後日 １１：３０～１３：４５時 ランチ", now: date(2028, 2, 27), calendar: calendar)
        XCTAssertEqual(event.start, date(2028, 2, 29, 11, 30))
        XCTAssertEqual(event.end, date(2028, 2, 29, 13, 45))
    }

    func testSeparators() throws {
        for separator in ["-", "–", "—", "−", "ー", "~", "〜", "～"] {
            let event = try QuickEventParser.parse("今日9時\(separator)10時 散歩", now: date(2026, 12, 13), calendar: calendar)
            XCTAssertEqual(event.start, date(2026, 12, 13, 9))
        }
    }

    func testRejectsInvalidQuickInputs() {
        for input in ["", "明日11–13時", "明日24–25時 ランチ", "明日13–11時 ランチ",
                      "明日11–11時 ランチ", "明日11:60–13時 ランチ", "来週11–13時 ランチ",
                      "明日11–13時 " + String(repeating: "あ", count: 101)] {
            XCTAssertThrowsError(try QuickEventParser.parse(input, now: date(2026, 12, 13), calendar: calendar), input)
        }
    }

    func testMonthSundayStartAndLeapDay() {
        let days = MonthCalendar.days(in: date(2028, 2, 15), calendar: calendar)
        XCTAssertEqual(days.count, 35)
        XCTAssertEqual(days.first, date(2028, 1, 30))
        XCTAssertEqual(days.last, date(2028, 3, 4))
        XCTAssertTrue(days.contains(date(2028, 2, 29)))
    }

    func testSixWeekMonthAndFourWeekMonth() {
        XCTAssertEqual(MonthCalendar.days(in: date(2026, 8, 1), calendar: calendar).count, 42)
        XCTAssertEqual(MonthCalendar.days(in: date(2026, 2, 1), calendar: calendar).count, 28)
    }

    func testDSTUsesCalendarDays() throws {
        let la = MonthCalendar.gregorian(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let now = la.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23))!
        let event = try QuickEventParser.parse("明日11–13時 ランチ", now: now, calendar: la)
        XCTAssertEqual(la.component(.day, from: event.start), 8)
        XCTAssertEqual(la.component(.hour, from: event.start), 11)
    }

    func testCrossDayEventExcludesMidnightEnd() {
        let event = HourEvent(title: "予定", start: date(2026, 12, 13, 23), end: date(2026, 12, 15))
        XCTAssertTrue(event.occurs(on: date(2026, 12, 13), calendar: calendar))
        XCTAssertTrue(event.occurs(on: date(2026, 12, 14), calendar: calendar))
        XCTAssertFalse(event.occurs(on: date(2026, 12, 15), calendar: calendar))
    }

    func testDetailedEventValidation() throws {
        let event = HourEvent(title: "  ランチ  ", start: date(2026, 12, 13, 11), end: date(2026, 12, 13, 13))
        XCTAssertEqual(try event.validated().title, "ランチ")
        XCTAssertThrowsError(try HourEvent(title: " ", start: event.start, end: event.end).validated())
        XCTAssertThrowsError(try HourEvent(title: "予定", start: event.end, end: event.start).validated())
    }

    private func temporaryStorage() -> EventFileStorage {
        EventFileStorage(fileURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("hour-tests-" + UUID().uuidString, isDirectory: true)
            .appendingPathComponent("events-v1.json"))
    }

    func testEmptyStorageAndRelaunchRoundTrip() throws {
        let storage = temporaryStorage()
        defer { try? FileManager.default.removeItem(at: storage.fileURL.deletingLastPathComponent()) }
        XCTAssertEqual(try storage.load(), [])
        let first = HourEvent(title: "ランチ 🍴", start: date(2026, 12, 14, 11), end: date(2026, 12, 14, 13))
        let second = HourEvent(title: "散歩", start: date(2026, 12, 15, 9), end: date(2026, 12, 15, 10))
        try storage.save([first])
        try storage.save([first, second])
        let reloaded = EventFileStorage(fileURL: storage.fileURL)
        XCTAssertEqual(try reloaded.load(), [first, second])
    }

    func testCorruptArchiveIsNotSilentlyDiscarded() throws {
        let storage = temporaryStorage()
        defer { try? FileManager.default.removeItem(at: storage.fileURL.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: storage.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let corrupt = Data("broken archive".utf8)
        try corrupt.write(to: storage.fileURL)
        XCTAssertThrowsError(try storage.load())
        XCTAssertEqual(try Data(contentsOf: storage.fileURL), corrupt)
    }

    func testUnknownArchiveVersion() throws {
        let storage = temporaryStorage()
        defer { try? FileManager.default.removeItem(at: storage.fileURL.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: storage.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"version":2,"events":[]}"#.utf8).write(to: storage.fileURL)
        XCTAssertThrowsError(try storage.load())
    }

    func testInvalidSavePreservesPreviousArchive() throws {
        let storage = temporaryStorage()
        defer { try? FileManager.default.removeItem(at: storage.fileURL.deletingLastPathComponent()) }
        let event = HourEvent(title: "ランチ", start: date(2026, 12, 14, 11), end: date(2026, 12, 14, 13))
        try storage.save([event])
        let original = try Data(contentsOf: storage.fileURL)
        XCTAssertThrowsError(try storage.save([HourEvent(title: "", start: event.start, end: event.end)]))
        XCTAssertEqual(try Data(contentsOf: storage.fileURL), original)
    }

    func testWriteFailureIsReported() throws {
        let storage = temporaryStorage()
        let parent = storage.fileURL.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: parent) }
        try Data("file blocking directory creation".utf8).write(to: parent)
        let event = HourEvent(title: "ランチ", start: date(2026, 12, 14, 11), end: date(2026, 12, 14, 13))
        XCTAssertThrowsError(try storage.save([event]))
    }
}
