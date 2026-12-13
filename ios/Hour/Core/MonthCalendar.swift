import Foundation

enum MonthCalendar {
    static func gregorian(timeZone: TimeZone = .current) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ja_JP")
        calendar.timeZone = timeZone
        calendar.firstWeekday = 1
        return calendar
    }

    static func firstDay(of date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)!.start
    }

    static func days(in month: Date, calendar: Calendar) -> [Date] {
        let first = firstDay(of: month, calendar: calendar)
        let offset = calendar.component(.weekday, from: first) - 1
        let count = calendar.range(of: .day, in: .month, for: first)!.count
        let cellCount = ((offset + count + 6) / 7) * 7
        return (0..<cellCount).map {
            calendar.date(byAdding: .day, value: $0 - offset, to: first)!
        }
    }
}
