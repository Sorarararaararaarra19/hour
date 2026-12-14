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

    // Same 2026–2027 holiday data as the existing Web app. No network request.
    static func isWebHoliday(_ date: Date, calendar: Calendar) -> Bool {
        let year = calendar.component(.year, from: date)
        guard year == 2026 || year == 2027 else { return false }
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let key = month * 100 + day
        let fixed: Set<Int> = [101,211,223,429,503,504,505,811,923,1103,1123]
        let extra: Set<Int> = year == 2026 ? [112,320,506,720,921,922,1012] : [111,321,322,719,920,1011]
        return fixed.contains(key) || extra.contains(key)
    }
}
