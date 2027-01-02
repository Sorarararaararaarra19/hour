import XCTest
#if SWIFT_PACKAGE
@testable import HourCore
#else
@testable import Hour
import UIKit
import SwiftUI
#endif

final class HourCoreTests: XCTestCase {
    private func cloud(_ library: HourLibrary = HourLibrary()) -> HourCloudState {
        HourCloudState(library: library, tags: EventTag.defaults, milestones: [], displayName: "自分")
    }

    func testCloudThreeWayMergeKeepsSeparateEditsAndPropagatesDeletion() throws {
        let first = HourEvent(title: "架空の元予定", start: date(2027, 1, 6, 10), end: date(2027, 1, 6, 11))
        let removed = HourEvent(title: "削除する架空の予定", start: date(2027, 1, 7, 10), end: date(2027, 1, 7, 11))
        let base = cloud(HourLibrary(events: [first, removed]))
        var local = base; local.library.events.removeLast()
        let added = WishEntry(title: "架空の新しいWish")
        local.library.wishes.append(added)
        var remote = base; remote.library.events[0].title = "別端末で変更"
        let merged = try HourCloudState.merging(base: base, local: local, remote: remote)
        XCTAssertEqual(merged.library.events.map(\.title), ["別端末で変更"])
        XCTAssertEqual(merged.library.wishes, [added])
        XCTAssertFalse(merged.library.events.contains { $0.id == removed.id })
    }

    func testCloudConcurrentEditOrEditVersusDeleteStopsWithoutChoosingAWinner() {
        let memory = MemoryEntry(date: date(2027, 1, 6), note: "元の記録")
        let base = cloud(HourLibrary(memories: [memory]))
        var local = base; local.library.memories[0].note = "この端末の変更"
        var remote = base; remote.library.memories[0].note = "別端末の変更"
        XCTAssertThrowsError(try HourCloudState.merging(base: base, local: local, remote: remote))
        remote.library.memories = []
        XCTAssertThrowsError(try HourCloudState.merging(base: base, local: local, remote: remote))
        XCTAssertEqual(local.library.memories[0].note, "この端末の変更")
    }

    func testCloudInitialMergeRetainsExistingLocalDataAndRemoteTagEdits() throws {
        let event = HourEvent(title: "以前からある架空の予定", start: date(2027, 1, 6), end: date(2027, 1, 7))
        let local = cloud(HourLibrary(events: [event]))
        var remote = cloud(); remote.tags[0].name = "変更したタグ"
        let merged = try HourCloudState.merging(base: nil, local: local, remote: remote)
        XCTAssertEqual(merged.library.events, [event])
        XCTAssertEqual(merged.tags[0].name, "変更したタグ")
    }

    func testCloudProjectionRemovesPrivateEventsSnapshotsAndUnusedTags() throws {
        let event = HourEvent(title: "架空の非共有予定", start: date(2027, 1, 6), end: date(2027, 1, 7), tag: 0, shared: false)
        var published = event; published.id = UUID(); published.title = "架空の共有予定"; published.shared = true; published.tag = 2
        let entry = MemoryEntry(date: event.start, note: "共有する架空の日記", eventSource: MemoryEventSource(event: event))
        let state = cloud(HourLibrary(events: [event, published], memories: [entry]))
        let shared = state.sharedProjection
        XCTAssertEqual(shared.library.events, [published])
        XCTAssertNil(shared.library.memories.first?.eventSource)
        XCTAssertEqual(shared.library.memories.first?.note, entry.note)
        XCTAssertEqual(shared.tags.map(\.id), [2])
        XCTAssertEqual(state.library.events.count, 2)
        XCTAssertEqual(state.library.memories[0].eventSource?.title, event.title)
    }

    func testCloudPhotoMergeRejectsSameNameWithDifferentBytes() {
        let entry = MemoryEntry(date: date(2027, 1, 6), note: "架空の写真")
        var library = HourLibrary(memories: [entry])
        let name = entry.id.uuidString + ".jpg"; library.memories[0].photoFilename = name
        let state = cloud(library)
        let local = HourCloudSnapshot(state: state, photos: [name: Data([1])])
        let remote = HourCloudSnapshot(state: state, photos: [name: Data([2])])
        XCTAssertThrowsError(try HourCloudSnapshot.combining(state: state, local: local, remote: remote))
    }

    func testCloudOriginSeparatesOwnersAndRefusesReceivedContentWrites() throws {
        let first = HourCloudOrigin(owner: "a/b", zone: "c")
        let second = HourCloudOrigin(owner: "a", zone: "b/c")
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertFalse(first.id.contains("/"))
        XCTAssertThrowsError(try first.requirePersonalOwner("someone-else"))
        XCTAssertNoThrow(try first.requirePersonalOwner("a/b"))
    }

    func testNotificationPlanUsesGlobalTimingAndExcludesPastOrDisabledEvents() {
        let now = date(2027, 1, 6, 10)
        let event = HourEvent(title: "架空のランチ", start: date(2027, 1, 6, 11), end: date(2027, 1, 6, 13))
        let items = HourNotificationPlan.items(events: [event], enabled: true, minutes: 30, now: now, calendar: calendar)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.fireDate, date(2027, 1, 6, 10, 30))
        XCTAssertTrue(HourNotificationPlan.items(events: [event], enabled: false, minutes: 30, now: now, calendar: calendar).isEmpty)
        XCTAssertTrue(HourNotificationPlan.items(events: [event], enabled: true, minutes: 60, now: now, calendar: calendar).isEmpty)
        XCTAssertEqual(HourNotificationPlan.items(events: [event], enabled: true, minutes: -1, now: now, calendar: calendar).first?.fireDate,
                       date(2027, 1, 6, 10, 50))
    }

    func testNotificationPlanAllDayUsesLocalNineAndSkipsPastDelivery() {
        let event = HourEvent(title: "架空の休日", start: date(2027, 1, 6), end: date(2027, 1, 8), allDay: true)
        let items = HourNotificationPlan.items(events: [event], enabled: true, minutes: 30,
                                                now: date(2027, 1, 6, 8), calendar: calendar)
        XCTAssertEqual(items.first?.fireDate, date(2027, 1, 6, 9))
        XCTAssertTrue(HourNotificationPlan.items(events: [event], enabled: true, minutes: 30,
                                                now: date(2027, 1, 6, 10), calendar: calendar).isEmpty)
    }

    func testNotificationPlanCapsSortedQueueAndExcludesDeletedOccurrences() {
        let now = date(2027, 1, 1)
        let event = HourEvent(title: "架空の毎日", start: date(2027, 1, 1, 12), end: date(2027, 1, 1, 13),
                              recurrence: EventRecurrence(kind: .daily), excludedOccurrenceIndices: [1])
        let items = HourNotificationPlan.items(events: [event], enabled: true, minutes: 10, now: now, calendar: calendar)
        XCTAssertEqual(items.count, 60)
        XCTAssertEqual(Set(items.map(\.id)).count, 60)
        XCTAssertEqual(items.first?.fireDate, date(2027, 1, 1, 11, 50))
        XCTAssertEqual(items[1].fireDate, date(2027, 1, 3, 11, 50))
        XCTAssertEqual(items.map(\.fireDate), items.map(\.fireDate).sorted())
        let far = HourEvent(title: "架空の来年", start: date(2028, 1, 1), end: date(2028, 1, 2))
        XCTAssertTrue(HourNotificationPlan.items(events: [far], enabled: true, minutes: 0, now: now, calendar: calendar).isEmpty)
    }

    func testMemorySourceSupportsLegacyArchivesAndStableRescheduledIdentity() throws {
        let id = UUID()
        let legacy = Data("{\"id\":\"\(id.uuidString)\",\"date\":0,\"note\":\"以前のメモ\"}".utf8)
        XCTAssertNil(try JSONDecoder().decode(MemoryEntry.self, from: legacy).eventSource)
        var event = HourEvent(title: "架空のカフェ", start: date(2027, 1, 6, 11), end: date(2027, 1, 6, 12), place: "架空の場所")
        let source = MemoryEventSource(event: event)
        event.title = "変更後の予定"
        event.start = date(2027, 1, 7, 11)
        event.end = date(2027, 1, 7, 12)
        XCTAssertTrue(source.matches(event))
        XCTAssertEqual(source.title, "架空のカフェ")
        event.recurrence = EventRecurrence(kind: .daily)
        let recurringSource = MemoryEventSource(event: event)
        let next = try XCTUnwrap(event.nextOccurrence(after: date(2027, 1, 8), calendar: calendar))
        XCTAssertFalse(recurringSource.matches(next))
        XCTAssertFalse(recurringSource.representsSameOccurrence(as: MemoryEventSource(event: next)))
    }

    func testJapaneseDisplayDatesUseGregorianYearAndShortWeekday() {
        var foreign = calendar
        foreign.locale = Locale(identifier: "en_US")
        XCTAssertEqual(HourDateText.date(date(2027, 1, 6), calendar: foreign), "1月6日（水）")
        XCTAssertEqual(HourDateText.date(date(2027, 1, 6), includeYear: true, calendar: foreign), "2027年1月6日（水）")
        XCTAssertEqual(HourDateText.month(date(2027, 1, 6), calendar: foreign), "2027年1月")
        XCTAssertEqual(HourDateText.date(date(2028, 2, 29), calendar: foreign), "2月29日（火）")
    }

    func testDisplayDatesAndTimesRespectCalendarTimeZone() {
        let instant = date(2027, 1, 1, 0, 5)
        var utc = calendar
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        XCTAssertEqual(HourDateText.date(instant, includeYear: true, calendar: utc), "2026年12月31日（木）")
        XCTAssertEqual(HourTimeText.string(instant, calendar: calendar), "00:05")
        XCTAssertEqual(HourTimeText.string(instant, calendar: utc), "15:05")
    }

    func testDateRangesDisambiguateYearBoundary() {
        XCTAssertEqual(HourDateText.range(from: date(2026, 12, 31), through: date(2027, 1, 1), calendar: calendar),
                       "2026年12月31日（木）–2027年1月1日（金）")
        XCTAssertEqual(HourDateText.week(from: date(2026, 12, 28), through: date(2027, 1, 3), calendar: calendar),
                       "2026/12/28–2027/1/3")
        XCTAssertEqual(HourDateText.week(from: date(2027, 1, 4), through: date(2027, 1, 10), calendar: calendar), "1/4–1/10")
    }

    func testEventCaptionsUseTwentyFourHourTimeAcrossMidnight() {
        let event = HourEvent(title: "架空の予定", start: date(2027, 1, 6, 9, 5), end: date(2027, 1, 6, 13))
        XCTAssertEqual(event.dateCaption(calendar: calendar), "2027年1月6日（水） 09:05–13:00")
        let overnight = HourEvent(title: "架空の夜間予定", start: date(2026, 12, 31, 23), end: date(2027, 1, 1, 1))
        XCTAssertEqual(overnight.dateCaption(calendar: calendar), "2026年12月31日（木） 23:00–2027年1月1日（金） 01:00")
        XCTAssertEqual(HourTimeText.range(from: event.start, to: event.end, calendar: calendar), "09:05–13:00")
    }

    func testAllDayCaptionsKeepExclusiveStoredEndAndInclusiveDisplay() {
        let event = HourEvent(title: "架空の休暇", start: date(2026, 12, 31), end: date(2027, 1, 3), allDay: true)
        XCTAssertEqual(event.dateCaption(calendar: calendar), "2026年12月31日（木）–2027年1月2日（土） · 終日")
        XCTAssertEqual(event.end, date(2027, 1, 3))
        let single = HourEvent(title: "架空の終日予定", start: date(2027, 1, 6), end: date(2027, 1, 7), allDay: true)
        XCTAssertEqual(single.dateCaption(calendar: calendar), "2027年1月6日（水） · 終日")
    }

    func testSixteenColorPaletteAndContrast() {
        XCTAssertEqual(HourColorPalette.swatches.count, 16)
        XCTAssertEqual(Set(HourColorPalette.swatches.map(\.hex)).count, 16)
        XCTAssertTrue(HourColorPalette.swatches.allSatisfy { $0.hex <= 0xffffff })
        XCTAssertFalse(HourColorPalette.usesDarkText(on: 0x000000))
        XCTAssertTrue(HourColorPalette.usesDarkText(on: 0xffffff))
        XCTAssertEqual(HourColorPalette.name(for: 0x4e6184), "ネイビー")
        XCTAssertEqual(HourColorPalette.name(for: 0x123456), "以前の色")
    }

    func testMonthRespectsSuppliedFirstWeekdayAndYearBoundary() {
        let december = MonthCalendar.days(in: date(2026, 12, 1), calendar: calendar)
        XCTAssertEqual(december.first, date(2026, 11, 30))
        XCTAssertEqual(december.last, date(2027, 1, 3))
        var sunday = calendar
        sunday.firstWeekday = 1
        XCTAssertEqual(MonthCalendar.days(in: date(2026, 2, 1), calendar: sunday).count, 28)
    }

    func testWeekStartLabelsAndGridStayAligned() {
        for start in [1, 2] {
            let c = MonthCalendar.gregorian(timeZone: calendar.timeZone, firstWeekday: start)
            XCTAssertEqual(c.firstWeekday, start)
            XCTAssertEqual(MonthCalendar.weekdayLabels(calendar: c).first, start == 1 ? "日" : "月")
            for month in 1...12 {
                let grid = MonthCalendar.days(in: date(2027, month, 1), calendar: c)
                XCTAssertEqual(c.component(.weekday, from: grid[0]), start)
                XCTAssertEqual(grid.count % 7, 0)
            }
        }
        XCTAssertEqual(MonthCalendar.gregorian(firstWeekday: 7).firstWeekday, 2)
    }

    func testWidgetOldSnapshotAndCustomAccentRoundTrip() throws {
        let source = WidgetSnapshot(themeIndex: 2, dark: true, events: [], milestones: [], memory: nil)
        var data = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(source)) as? [String: Any])
        data.removeValue(forKey: "accentHex")
        let legacy = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: data))
        XCTAssertNil(legacy.accentHex)
        XCTAssertEqual(legacy.themeIndex, 2)
        var updated = legacy; updated.accentHex = 0x4f8c63
        XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(updated)), updated)
    }

    func testLegacyWishCategoriesReuseSharedTagsAndMigrateOnlyOnce() throws {
        let family = EventTag(id: 5, name: "家族", hex: 0x123456)
        let source = HourLibrary(wishes: [WishEntry(title: "A", category: "家族"),
                                         WishEntry(title: "B", category: " カフェ "),
                                         WishEntry(title: "C", category: "カフェ")])
        let migrated = EventTag.migratingWishCategories(in: source, tags: [family], nextID: 20)
        XCTAssertEqual(migrated.library.wishes.map(\.tag), [5, 20, 20])
        XCTAssertEqual(migrated.tags.map(\.name), ["家族", "カフェ"])
        XCTAssertEqual(migrated.tags.first, family)
        XCTAssertEqual(migrated.nextID, 21)
        XCTAssertEqual(migrated.library.wishes[1].id, source.wishes[1].id)
        let repeated = EventTag.migratingWishCategories(in: migrated.library, tags: migrated.tags, nextID: migrated.nextID)
        XCTAssertEqual(repeated.library, migrated.library)
        XCTAssertEqual(repeated.tags, migrated.tags)
        let removed = EventTag.migratingWishCategories(in: migrated.library, tags: [family], nextID: 21)
        XCTAssertEqual(removed.tags, [family], "A deleted tag must not be recreated from the retained legacy name")
    }

    func testOldWishArchiveAndSharedTagColorRoundTrip() throws {
        let wish = WishEntry(title: "以前のWish", category: "食事")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(wish)) as? [String: Any])
        object.removeValue(forKey: "tag")
        let old = try JSONDecoder().decode(WishEntry.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.tag)
        XCTAssertEqual(old.category, "食事")
        let tags = [EventTag(id: 17, name: "旅行", hex: 0x735B91)]
        XCTAssertEqual(EventTag.decode(EventTag.encode(tags)), tags)
        var tagged = old
        tagged.tag = 17
        XCTAssertEqual(tagged.eventDraft.tag, 17)
        tagged.tag = -1
        XCTAssertThrowsError(try tagged.validated())
    }

    func testMonthlyAndYearlyMilestoneFormats() throws {
        let start = date(2024, 6, 12)
        var item = Milestone(title: "記念日", date: start, frequency: .monthly)
        XCTAssertTrue(item.occurs(on: date(2027, 1, 12), calendar: calendar))
        XCTAssertFalse(item.occurs(on: date(2027, 1, 13), calendar: calendar))
        XCTAssertEqual(item.caption(on: date(2027, 1, 12), calendar: calendar), "記念日 · 945日目")
        XCTAssertEqual(item.caption(on: start, calendar: calendar), "記念日 · 1日目")
        let thousandthDay = calendar.date(byAdding: .day, value: 999, to: start)!
        XCTAssertEqual(item.caption(on: thousandthDay, calendar: calendar), "記念日 · 1,000日目")
        item.countMonths = true
        XCTAssertEqual(item.caption(on: date(2027, 1, 12), calendar: calendar), "記念日 · 31ヶ月")
        item.frequency = .yearly
        XCTAssertFalse(item.occurs(on: date(2027, 1, 12), calendar: calendar))
        XCTAssertTrue(item.occurs(on: date(2027, 6, 12), calendar: calendar))
        XCTAssertEqual(item.caption(on: date(2027, 6, 12), calendar: calendar), "記念日 · 3周年")
    }

    func testMonthlyMilestoneClampsMonthEndAndWidgetUsesNextMonth() throws {
        let item = Milestone(title: "月末", date: date(2027, 1, 31), countMonths: true, frequency: .monthly)
        XCTAssertTrue(item.occurs(on: date(2027, 2, 28), calendar: calendar))
        XCTAssertEqual(item.caption(on: date(2027, 2, 28), calendar: calendar), "月末 · 1ヶ月")
        XCTAssertFalse(item.occurs(on: date(2027, 3, 28), calendar: calendar))
        let snapshot = WidgetSnapshot(themeIndex: 0, dark: false, events: [], milestones: [item], memory: nil)
        XCTAssertEqual(snapshot.nextMilestone(from: date(2027, 2, 1), calendar: calendar)?.date, date(2027, 2, 28))
    }

    func testLegacyLibraryAndMilestoneDecodeWithoutNewFields() throws {
        let data = Data("{\"version\":1,\"events\":[],\"memories\":[]}".utf8)
        XCTAssertEqual(try JSONDecoder().decode(HourLibrary.self, from: data).validated().wishes, [])
        let legacy = Milestone(title: "以前の記念日", date: date(2024, 6, 12), annual: false)
        let decoded = try JSONDecoder().decode(Milestone.self, from: JSONEncoder().encode(legacy))
        XCTAssertNil(decoded.frequency)
        XCTAssertTrue(decoded.occurs(on: legacy.date, calendar: calendar))
        XCTAssertFalse(decoded.occurs(on: date(2027, 6, 12), calendar: calendar))
    }

    func testWishLinksAndEventDraftValidation() throws {
        var wish = WishEntry(title: "カフェ", category: "食事", link: "https://www.instagram.com/p/example/", place: "架空のカフェ")
        _ = try wish.validated()
        let draft = try wish.eventDraft.validated()
        XCTAssertEqual(draft.wishID, wish.id)
        XCTAssertEqual(draft.relatedLinks, wish.link)
        XCTAssertEqual(draft.place, wish.place)
        wish.link = "javascript:alert(1)"
        XCTAssertThrowsError(try wish.validated())
        XCTAssertNil(HourLink.url("https://user:password@example.com/"))
        XCTAssertNil(HourLink.urls("https://example.com\ninvalid"))
    }

    func testWidgetRoutesRoundTripAndRejectInvalidLinks() throws {
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let routes: [WidgetRoute] = [.calendar(nil), .calendar(date), .event(id, date), .memory(nil), .memory(id)]
        for route in routes {
            XCTAssertEqual(WidgetRoute(url: route.url), route)
        }
        XCTAssertNil(WidgetRoute(url: try XCTUnwrap(URL(string: "https://event/" + id.uuidString))))
        XCTAssertNil(WidgetRoute(url: try XCTUnwrap(URL(string: "hour-calendar://event/" + id.uuidString + "?date=nan"))))
    }

    func testWidgetSkipsExcludedOccurrenceAndFindsLeapDayAnniversary() throws {
        let calendar = MonthCalendar.gregorian(timeZone: try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")))
        func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day)))
        }
        let start = try date(2028, 1, 31)
        let series = HourEvent(title: "架空の定例", start: start, end: start.addingTimeInterval(3600),
                               recurrence: EventRecurrence(kind: .monthly), excludedOccurrenceIndices: [2])
        let birthday = Milestone(title: "架空の誕生日", date: try date(2024, 2, 29), birthday: true)
        let snapshot = WidgetSnapshot(themeIndex: 0, dark: false, events: [series], milestones: [birthday], memory: nil)
        let february = try date(2028, 2, 1)
        XCTAssertEqual(snapshot.nextEvent(after: february, calendar: calendar)?.start, try date(2028, 5, 31))
        let today = try date(2029, 2, 27)
        XCTAssertEqual(snapshot.nextMilestone(from: today, calendar: calendar)?.date, try date(2029, 2, 28))
        XCTAssertEqual(snapshot.nextMilestone(from: today, calendar: calendar)?.days, 1)
    }
    func testJapaneseHolidaysIncludeSubstitutesAndCitizensHoliday() throws {
        let calendar = MonthCalendar.gregorian(timeZone: try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")))
        func isHoliday(_ year: Int, _ month: Int, _ day: Int) throws -> Bool {
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day)))
            return MonthCalendar.isJapaneseHoliday(date, calendar: calendar)
        }
        XCTAssertTrue(try isHoliday(2026, 5, 6))
        XCTAssertTrue(try isHoliday(2026, 9, 22))
        XCTAssertTrue(try isHoliday(2027, 3, 22))
        XCTAssertTrue(try isHoliday(2028, 1, 10))
        XCTAssertTrue(try isHoliday(2028, 9, 22))
        XCTAssertFalse(try isHoliday(2028, 9, 23))
        XCTAssertTrue(try isHoliday(2029, 9, 24))
        XCTAssertTrue(try isHoliday(2050, 3, 21))
        XCTAssertFalse(try isHoliday(2051, 3, 20))
    }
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

    func testMultiDayBandsClipAcrossMonthAndWeekAndReuseLanes() {
        let days = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: date(2026, 12, 27))! }
        let continuing = HourEvent(title: "年越し", start: date(2026, 12, 26, 18), end: date(2027, 1, 4, 9))
        let first = HourEvent(title: "前半", start: days[0], end: days[2], allDay: true)
        let second = HourEvent(title: "後半", start: days[2], end: days[4], allDay: true)
        let single = HourEvent(title: "1日だけ", start: days[0], end: days[1], allDay: true)
        let events = [continuing, first, second, single]
        let entries = days.map { day in events.compactMap { $0.occurrence(on: day, calendar: calendar) } }
        let bands = MonthCalendar.eventBands(days: days, entries: entries, calendar: calendar)
        XCTAssertEqual(bands.map(\.event.title), ["年越し", "前半", "後半"])
        XCTAssertEqual(bands.map(\.firstColumn), [0, 0, 2])
        XCTAssertEqual(bands.map(\.lastColumn), [6, 1, 3])
        XCTAssertEqual(bands.map(\.lane), [0, 1, 1])
        XCTAssertEqual(bands.map(\.continuesBefore), [true, false, false])
        XCTAssertEqual(bands.map(\.continuesAfter), [true, false, false])
    }

    func testMultiDayBandsKeepRepeatedOccurrencesSeparate() {
        let days = (0..<7).map { calendar.date(byAdding: .day, value: $0, to: date(2026, 12, 27))! }
        let event = HourEvent(title: "連日の繰り返し", start: days[0], end: days[2], allDay: true,
                              recurrence: EventRecurrence(kind: .custom, interval: 3, unit: .day))
        let entries = days.map { day in [event.occurrence(on: day, calendar: calendar)].compactMap { $0 } }
        let bands = MonthCalendar.eventBands(days: days, entries: entries, calendar: calendar)
        XCTAssertEqual(bands.map(\.firstColumn), [0, 3, 6])
        XCTAssertEqual(bands.map(\.lastColumn), [1, 4, 6])
        XCTAssertEqual(bands.map(\.continuesAfter), [false, false, true])
    }

    func testTimeSlotsFollowLocalClockOnDaylightSavingChange() throws {
        let local = MonthCalendar.gregorian(timeZone: try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles")))
        let day = try XCTUnwrap(local.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        XCTAssertNil(MonthCalendar.timeSlot(4, on: day, calendar: local))
        XCTAssertNil(MonthCalendar.timeSlot(5, on: day, calendar: local))
        XCTAssertNil(MonthCalendar.timeSlot(48, on: day, calendar: local))
        let afternoon = try XCTUnwrap(MonthCalendar.timeSlot(27, on: day, calendar: local))
        let interval = try XCTUnwrap(local.dateInterval(of: .day, for: day))
        XCTAssertEqual(MonthCalendar.timelineHour(afternoon, in: interval, calendar: local), 13.5)
        XCTAssertEqual(MonthCalendar.timelineHour(interval.end, in: interval, calendar: local), 24)
    }

    func testEventMapLinksUseSavedPlaceAndEncodeLiteralPlus() throws {
        var event = HourEvent(title: "地図の確認", start: date(2026, 12, 20, 10), end: date(2026, 12, 20, 11))
        XCTAssertNil(event.appleMapsURL)
        XCTAssertNil(event.googleMapsURL)
        event.place = "  A+B & 東京 #1  "

        let apple = try XCTUnwrap(URLComponents(url: XCTUnwrap(event.appleMapsURL), resolvingAgainstBaseURL: false))
        XCTAssertEqual(apple.host, "maps.apple.com")
        XCTAssertEqual(apple.queryItems, [URLQueryItem(name: "q", value: "A+B & 東京 #1")])
        XCTAssertTrue(apple.percentEncodedQuery?.contains("%2B") == true)

        event.mapPlace = EventMapPlace(address: "架空の住所", latitude: 35, longitude: 139)
        let appleWithCoordinates = try XCTUnwrap(URLComponents(url: XCTUnwrap(event.appleMapsURL), resolvingAgainstBaseURL: false))
        XCTAssertEqual(appleWithCoordinates.queryItems?.first { $0.name == "ll" }?.value, "35.0,139.0")

        let google = try XCTUnwrap(URLComponents(url: XCTUnwrap(event.googleMapsURL), resolvingAgainstBaseURL: false))
        XCTAssertEqual(google.host, "www.google.com")
        XCTAssertEqual(google.path, "/maps/search/")
        XCTAssertEqual(google.queryItems, [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "query", value: "A+B & 東京 #1")
        ])
        XCTAssertTrue(google.percentEncodedQuery?.contains("%2B") == true)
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

    func testQuickWeekdayAndSingleStartUseOneHour() throws {
        let event = try QuickEventParser.parse("土曜 10時 公園でピクニック", now: date(2026, 12, 13), calendar: calendar)
        XCTAssertEqual(event.title, "公園でピクニック")
        XCTAssertEqual(event.start, date(2026, 12, 19, 10))
        XCTAssertEqual(event.end, date(2026, 12, 19, 11))
    }

    func testQuickAllDayKeepsQuotedPlaceAndTag() throws {
        let event = try QuickEventParser.parse("12/25 終日 旅行 @「架空の 公園」", now: date(2026, 12, 13),
                                               calendar: calendar, selectedDay: date(2027, 1, 1), tag: 2)
        XCTAssertEqual(event.title, "旅行")
        XCTAssertEqual(event.start, date(2027, 12, 25))
        XCTAssertEqual(event.end, date(2027, 12, 26))
        XCTAssertEqual(event.allDay, true)
        XCTAssertEqual(event.place, "架空の 公園")
        XCTAssertEqual(event.tag, 2)
        XCTAssertThrowsError(try QuickEventParser.parse("2027/2/29 終日 旅行", now: date(2026, 12, 13), calendar: calendar))
    }

    func testQuickTimeWithTitleFirstAndSelectedDay() throws {
        let event = try QuickEventParser.parse("夜の散歩 午後11時半 @公園", now: date(2026, 12, 13),
                                               calendar: calendar, selectedDay: date(2026, 12, 21))
        XCTAssertEqual(event.title, "夜の散歩")
        XCTAssertEqual(event.start, date(2026, 12, 21, 23, 30))
        XCTAssertEqual(event.end, date(2026, 12, 22, 0, 30))
        XCTAssertEqual(event.place, "公園")
    }

    func testMonthMondayStartAndLeapDay() {
        let days = MonthCalendar.days(in: date(2028, 2, 15), calendar: calendar)
        XCTAssertEqual(days.count, 35)
        XCTAssertEqual(days.first, date(2028, 1, 31))
        XCTAssertEqual(days.last, date(2028, 3, 5))
        XCTAssertTrue(days.contains(date(2028, 2, 29)))
    }

    func testSixWeekMonthAndFourWeekMonth() {
        XCTAssertEqual(MonthCalendar.days(in: date(2026, 8, 1), calendar: calendar).count, 42)
        XCTAssertEqual(MonthCalendar.days(in: date(2027, 2, 1), calendar: calendar).count, 28)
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

    func testOldEventJSONRemainsReadable() throws {
        let start = date(2026, 12, 14, 11), end = date(2026, 12, 14, 13)
        let object: [String: Any] = ["id": UUID().uuidString, "title": "既存の予定",
                                     "start": start.timeIntervalSinceReferenceDate, "end": end.timeIntervalSinceReferenceDate]
        let event = try JSONDecoder().decode(HourEvent.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(try event.validated().title, "既存の予定")
        XCTAssertNil(event.recurrence); XCTAssertNil(event.note); XCTAssertNil(event.allDay); XCTAssertNil(event.mapPlace)
        XCTAssertTrue(event.occurs(on: start, calendar: calendar))
    }

    func testMonthlyRepeatSkipsAbsentDateAndPreservesDetails() throws {
        let event = HourEvent(title: "月末", start: date(2026, 1, 31, 11), end: date(2026, 1, 31, 13),
                              note: "メモ", place: "公園", tag: 2, recurrence: EventRecurrence(kind: .monthly))
        XCTAssertNil(event.occurrence(on: date(2026, 2, 28), calendar: calendar))
        let occurrence = try XCTUnwrap(event.occurrence(on: date(2026, 3, 31), calendar: calendar))
        XCTAssertEqual(occurrence.start, date(2026, 3, 31, 11))
        XCTAssertEqual(occurrence.end, date(2026, 3, 31, 13))
        XCTAssertEqual(occurrence.id, event.id); XCTAssertEqual(occurrence.note, "メモ"); XCTAssertEqual(occurrence.tag, 2)
        XCTAssertNil(event.occurrence(on: date(2025, 12, 31), calendar: calendar))
    }

    func testCustomAndCrossDayRepeat() throws {
        let event = HourEvent(title: "連日", start: date(2026, 12, 1, 23), end: date(2026, 12, 3),
                              recurrence: EventRecurrence(kind: .custom, interval: 2, unit: .week))
        XCTAssertTrue(event.occurs(on: date(2026, 12, 16), calendar: calendar))
        XCTAssertFalse(event.occurs(on: date(2026, 12, 17), calendar: calendar))
        XCTAssertFalse(event.occurs(on: date(2026, 12, 8), calendar: calendar))
    }

    func testRepeatKeepsWallClockAcrossDST() throws {
        let la = MonthCalendar.gregorian(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
        let first = la.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 11))!
        let event = HourEvent(title: "毎日", start: first, end: la.date(byAdding: .hour, value: 2, to: first)!,
                              recurrence: EventRecurrence(kind: .daily))
        let next = la.date(from: DateComponents(year: 2026, month: 3, day: 8))!
        let result = try XCTUnwrap(event.occurrence(on: next, calendar: la))
        XCTAssertEqual(la.component(.hour, from: result.start), 11)
        XCTAssertEqual(la.component(.hour, from: result.end), 13)
    }

    func testAllDayExcludesFollowingMidnightAndLeapBirthday() {
        let event = HourEvent(title: "終日", start: date(2026, 12, 1), end: date(2026, 12, 2), allDay: true)
        XCTAssertTrue(event.occurs(on: date(2026, 12, 1), calendar: calendar))
        XCTAssertFalse(event.occurs(on: date(2026, 12, 2), calendar: calendar))
        let birthday = Milestone(title: "誕生日", date: date(2024, 2, 29), birthday: true)
        XCTAssertTrue(birthday.occurs(on: date(2027, 2, 28), calendar: calendar))
        XCTAssertFalse(birthday.occurs(on: date(2028, 2, 28), calendar: calendar))
        XCTAssertTrue(birthday.occurs(on: date(2028, 2, 29), calendar: calendar))
        XCTAssertEqual(birthday.caption(on: date(2027, 2, 28), calendar: calendar), "誕生日 · 3歳")
    }

    func testInvalidRecurrenceAndDetailsRejected() {
        var event = HourEvent(title: "予定", start: date(2026, 12, 1), end: date(2026, 12, 2), tag: -1)
        XCTAssertThrowsError(try event.validated())
        event.tag = nil; event.recurrence = EventRecurrence(kind: .custom, interval: 0)
        XCTAssertThrowsError(try event.validated())
        event.recurrence = nil; event.note = String(repeating: "あ", count: 3001)
        XCTAssertThrowsError(try event.validated())
    }

}

#if !SWIFT_PACKAGE
final class AppearanceResourceTests: XCTestCase {
    @MainActor func testTextSizeAdjustmentUsesOriginalSystemSizeAndClamps() {
        XCTAssertEqual(HourTextSizing.adjusted(.large, by: 0), .large)
        XCTAssertEqual(HourTextSizing.adjusted(.large, by: 2), .xxLarge)
        XCTAssertEqual(HourTextSizing.adjusted(.large, by: -1), .medium)
        XCTAssertEqual(HourTextSizing.adjusted(.large, by: 99), .xxLarge)
        XCTAssertEqual(HourTextSizing.adjusted(.xSmall, by: -1), .xSmall)
        XCTAssertEqual(HourTextSizing.adjusted(.accessibility5, by: 2), .accessibility5)
    }

    @MainActor func testThreeFontChoicesKeepPointSizeAndResolveLegacyPreferences() {
        XCTAssertEqual(HourTypography.systemNames, ["標準", "丸ゴシック", "明朝"])
        let traits = UITraitCollection(preferredContentSizeCategory: .large)
        let size = HourTypography(id: "標準").noteFont(compatibleWith: traits).pointSize
        for id in ["標準", "丸ゴシック", "明朝", "NotoSerifJP", "KosugiMaru"] {
            XCTAssertEqual(HourTypography(id: id).noteFont(compatibleWith: traits).pointSize, size, accuracy: 0.01)
        }
        XCTAssertEqual(HourTypography(id: "NotoSerifJP").resolvedID, "明朝")
        XCTAssertEqual(HourTypography(id: "KosugiMaru").resolvedID, "丸ゴシック")
    }

    @MainActor func testTagColorEditKeepsIdentityAndPersistsRGB() {
        var tag = EventTag(id: 7, name: "旅行", hex: 0x41834E)
        tag.setColor(Color(UIColor(red: 115 / 255, green: 91 / 255, blue: 145 / 255, alpha: 1)))
        XCTAssertEqual(tag.id, 7)
        XCTAssertEqual(tag.name, "旅行")
        XCTAssertEqual(tag.hex, 0x735B91)
        XCTAssertEqual(EventTag.decode(EventTag.encode([tag])), [tag])
    }

    @MainActor func testNativeFontsNeedNoBundledWebResources() {
        XCTAssertEqual(HourTypography.systemNames, ["標準", "丸ゴシック", "明朝"])
        for id in ["NotoSansJP", "BIZUDPGothic", "MPLUS1p", "ZenKakuGothicNew", "MPLUSRounded1c", "ZenMaruGothic", "KosugiMaru", "NotoSerifJP", "ShipporiMincho", "KaiseiDecol"] {
            XCTAssertTrue(HourTypography(id: id).isAvailable)
            XCTAssertTrue(HourTypography.systemNames.contains(HourTypography(id: id).resolvedID))
            XCTAssertNil(Bundle.main.url(forResource: id, withExtension: "ttf", subdirectory: "Fonts"))
        }
        XCTAssertEqual(HourAppIcon.selectable, [.standard, .rose, .blue, .ivory])
    }

    @MainActor func testAlternateIconsAreDeclaredAndHavePreviews() {
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any]
        for icon in HourAppIcon.allCases {
            if let key = icon.systemName { XCTAssertNotNil(alternates?[key], key) }
            XCTAssertNotNil(UIImage(named: icon.previewName), icon.previewName)
        }
    }
}

final class MemoryInputTests: XCTestCase {
    @MainActor func testOrdinaryUpdatesKeepExistingTextAndSelection() async {
        let view = UITextView()
        view.text = "以前のメモ🙂"
        view.selectedRange = NSRange(location: 2, length: 1)
        MemoryNoteInput.synchronizeText(view.text, in: view)
        XCTAssertEqual(view.text, "以前のメモ🙂")
        XCTAssertEqual(view.selectedRange, NSRange(location: 2, length: 1))
        MemoryNoteInput.synchronizeText("変更", in: view)
        XCTAssertEqual(view.text, "変更")
        XCTAssertEqual(view.selectedRange, NSRange(location: 2, length: 0))
    }

    @MainActor func testJapaneseCompositionIsNotOverwrittenByModelUpdate() async {
        let view = UITextView()
        view.text = "以前のメモ"
        view.selectedRange = NSRange(location: (view.text as NSString).length, length: 0)
        view.setMarkedText("にほん", selectedRange: NSRange(location: 3, length: 0))
        XCTAssertNotNil(view.markedTextRange)
        let composing = view.text
        MemoryNoteInput.synchronizeText("以前のメモ", in: view)
        XCTAssertEqual(view.text, composing)
        XCTAssertNotNil(view.markedTextRange)
        view.unmarkText()
        MemoryNoteInput.synchronizeText("以前のメモ日本", in: view)
        XCTAssertEqual(view.text, "以前のメモ日本")
    }

    @MainActor func testDelegatePublishesVisibleTextWithoutTrimmingOrReloading() async {
        var value = "  以前のメモ🙂\n"
        var focused = false
        let input = MemoryNoteInput(text: Binding(get: { value }, set: { value = $0 }),
                                    focused: Binding(get: { focused }, set: { focused = $0 }),
                                    textColor: .label, fontDesign: "標準")
        let coordinator = input.makeCoordinator()
        let view = UITextView()
        view.text = value + "追記"
        view.selectedRange = NSRange(location: 2, length: 0)
        coordinator.textViewDidBeginEditing(view)
        XCTAssertTrue(focused)
        coordinator.textViewDidChange(view)
        XCTAssertEqual(value, "  以前のメモ🙂\n追記")
        XCTAssertEqual(view.selectedRange, NSRange(location: 2, length: 0))
        coordinator.textViewDidEndEditing(view)
        XCTAssertFalse(focused)
    }
}
#endif
