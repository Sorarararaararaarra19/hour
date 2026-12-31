import Foundation

enum MonthCalendar {
    static func gregorian(timeZone: TimeZone = .current, firstWeekday: Int = 2) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ja_JP")
        calendar.timeZone = timeZone
        calendar.firstWeekday = firstWeekday == 1 ? 1 : 2
        return calendar
    }

    static func weekdayLabels(calendar: Calendar) -> [String] {
        let labels = ["日", "月", "火", "水", "木", "金", "土"]
        return (0..<7).map { labels[(calendar.firstWeekday - 1 + $0) % 7] }
    }

    static func firstDay(of date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)!.start
    }

    static func days(in month: Date, calendar: Calendar) -> [Date] {
        let first = firstDay(of: month, calendar: calendar)
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        let cellCount = ((offset + count + 6) / 7) * 7
        return (0..<cellCount).map {
            calendar.date(byAdding: .day, value: $0 - offset, to: first)!
        }
    }

    static func isMultiDay(_ event: HourEvent, calendar: Calendar) -> Bool {
        guard let firstDay = calendar.dateInterval(of: .day, for: event.start) else { return false }
        return event.end > firstDay.end
    }

    struct EventBand {
        let event: HourEvent
        let firstColumn: Int
        let lastColumn: Int
        let lane: Int
        let continuesBefore: Bool
        let continuesAfter: Bool
    }

    static func eventBands(days: [Date], entries: [[HourEvent]], calendar: Calendar) -> [EventBand] {
        guard let firstDay = days.first, let lastDay = days.last,
              let rangeEnd = calendar.dateInterval(of: .day, for: lastDay)?.end else { return [] }
        struct Occurrence: Hashable {
            let id: UUID
            let start: Date
        }
        var seen: Set<Occurrence> = []
        let events = entries.joined().filter {
            isMultiDay($0, calendar: calendar) && seen.insert(Occurrence(id: $0.id, start: $0.start)).inserted
        }
        let spans = events.compactMap { event -> (event: HourEvent, first: Int, last: Int)? in
            guard let first = days.firstIndex(where: { event.start < (calendar.dateInterval(of: .day, for: $0)?.end ?? $0) }),
                  let last = days.lastIndex(where: { $0 < event.end }), first <= last else { return nil }
            return (event, first, last)
        }.sorted {
            if $0.first != $1.first { return $0.first < $1.first }
            if $0.last != $1.last { return $0.last > $1.last }
            if $0.event.start != $1.event.start { return $0.event.start < $1.event.start }
            return $0.event.id.uuidString < $1.event.id.uuidString
        }
        var laneEnds: [Int] = []
        return spans.map { span in
            let lane = laneEnds.firstIndex(where: { $0 < span.first }) ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(span.last) }
            else { laneEnds[lane] = span.last }
            return EventBand(event: span.event, firstColumn: span.first, lastColumn: span.last, lane: lane,
                             continuesBefore: span.event.start < firstDay, continuesAfter: span.event.end > rangeEnd)
        }
    }

    static func timeSlot(_ index: Int, on day: Date, calendar: Calendar) -> Date? {
        guard (0..<48).contains(index),
              let start = calendar.date(bySettingHour: index / 2, minute: index % 2 * 30, second: 0,
                                        of: day, matchingPolicy: .strict),
              calendar.isDate(start, inSameDayAs: day) else { return nil }
        return start
    }

    static func timelineHour(_ date: Date, in day: DateInterval, calendar: Calendar) -> Double {
        if date <= day.start { return 0 }
        if date >= day.end { return 24 }
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        let hour = Double(time.hour ?? 0)
        let minute = Double(time.minute ?? 0)
        let second = Double(time.second ?? 0)
        return hour + minute / 60 + second / 3600
    }

    static func isJapaneseHoliday(_ date: Date, calendar: Calendar) -> Bool {
        let year = calendar.component(.year, from: date)
        guard (2026...2050).contains(year) else { return false }
        if isNationalHoliday(date, calendar: calendar) { return true }
        guard var previous = calendar.date(byAdding: .day, value: -1, to: date),
              let next = calendar.date(byAdding: .day, value: 1, to: date),
              calendar.component(.weekday, from: date) != 1 else { return false }
        if isNationalHoliday(previous, calendar: calendar), isNationalHoliday(next, calendar: calendar) {
            return true
        }
        while isNationalHoliday(previous, calendar: calendar) {
            if calendar.component(.weekday, from: previous) == 1 { return true }
            guard let earlier = calendar.date(byAdding: .day, value: -1, to: previous) else { break }
            previous = earlier
        }
        return false
    }

    // Cabinet Office holidays and NAOJ equinox forecasts through 2050.
    // https://www8.cao.go.jp/chosei/shukujitsu/gaiyou.html
    // https://www.nao.ac.jp/faq/a0301.html
    private static func isNationalHoliday(_ date: Date, calendar: Calendar) -> Bool {
        let year = calendar.component(.year, from: date)
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        if fixedHolidays.contains(month * 100 + day) { return true }
        if month == 3 { return day == (lateSpringEquinoxYears.contains(year) ? 21 : 20) }
        if month == 9, day == (earlyAutumnEquinoxYears.contains(year) ? 22 : 23) { return true }
        guard calendar.component(.weekday, from: date) == 2 else { return false }
        switch month {
        case 1, 10: return (8...14).contains(day)
        case 7, 9: return (15...21).contains(day)
        default: return false
        }
    }

    private static let fixedHolidays: Set<Int> = [101, 211, 223, 429, 503, 504, 505, 811, 1103, 1123]
    private static let lateSpringEquinoxYears: Set<Int> = [2027, 2031, 2035, 2039, 2043, 2047]
    private static let earlyAutumnEquinoxYears: Set<Int> = [2028, 2032, 2036, 2040, 2044, 2045, 2048, 2049]
}
