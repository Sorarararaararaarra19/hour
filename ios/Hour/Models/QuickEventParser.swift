import Foundation

enum QuickEventParser {
    private static let datePattern = regex(#"(?<!\S)(明後日|明日|今日|[日月火水木金土]曜(?:日)?|(?:[0-9]{4}/)?[0-9]{1,2}/[0-9]{1,2}(?![0-9/]))"#)
    private static let placePattern = regex(#"(?<!\S)@(?:"([^"]+)"|「([^」]+)」|([^\s@"「」]+))"#)
    private static let allDayPattern = regex(#"(?<!\S)終日(?!\S)"#)
    private static let clockPattern = #"(?:(午前|午後)\s*)?([0-9]{1,2})\s*(?:時(?:\s*(?:([0-9]{1,2})\s*分|(半)))?|:\s*([0-9]{2})時?)(?![0-9:])"#
    private static let barePattern = #"(?:(午前|午後)\s*)?([0-9]{1,2})(?![0-9:])"#
    private static let separatorPattern = #"\s*(?:から|[-−‐‑‒–—―ー~〜])\s*"#
    private static let clock = regex("^" + clockPattern)
    private static let bareStart = regex("^" + barePattern + "(?=" + separatorPattern + ")")
    private static let separator = regex("^" + separatorPattern)
    private static let timeBoundary = regex(#"(?<!\S)(?="# + clockPattern + "|" + barePattern + separatorPattern + ")")

    /// Weekdays and relative dates use the preview's clock. A time without a date uses the selected day.
    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = MonthCalendar.gregorian(),
                      selectedDay: Date? = nil, tag: Int? = nil) throws -> HourEvent {
        // Accept full-width digits and punctuation commonly produced by Japanese keyboards.
        let syntax = "０１２３４５６７８９／：＠－～"
        var text = input.map { character in
            syntax.contains(character) ? String(character).precomposedStringWithCompatibilityMapping : String(character)
        }.joined().trimmingCharacters(in: .whitespacesAndNewlines)

        var place: String?
        if let match = match(placePattern, in: text) {
            place = (1...3).compactMap { capture($0, of: match, in: text) }.first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            remove(match, from: &text)
        }

        let defaultDay = selectedDay ?? now
        var day = calendar.startOfDay(for: defaultDay)
        if let match = match(datePattern, in: text), let token = capture(1, of: match, in: text) {
            day = try date(for: token, now: now, defaultDay: defaultDay, calendar: calendar)
            remove(match, from: &text)
        }

        if let match = match(allDayPattern, in: text) {
            remove(match, from: &text)
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { throw HourError.invalidQuickDate }
            return try HourEvent(title: text, start: day, end: nextDay, allDay: true, place: place, tag: tag).validated()
        }

        guard let boundary = match(timeBoundary, in: text), let index = Range(boundary.range, in: text)?.lowerBound else {
            throw HourError.invalidQuickInput
        }
        let titlePrefix = String(text[..<index])
        text = String(text[index...])
        let start = try readTime(from: &text, on: day, calendar: calendar, allowsBareStart: true)
        let end: Date
        if let separator = match(separator, in: text) {
            remove(separator, from: &text)
            end = try readTime(from: &text, on: day, calendar: calendar)
            guard end > start else { throw HourError.invalidTime }
        } else {
            guard let nextHour = calendar.date(byAdding: .hour, value: 1, to: start) else { throw HourError.invalidTime }
            end = nextHour
        }
        let title = [titlePrefix, text].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        return try HourEvent(title: title, start: start, end: end, place: place, tag: tag).validated()
    }

    private static func date(for token: String, now: Date, defaultDay: Date, calendar: Calendar) throws -> Date {
        let today = calendar.startOfDay(for: now)
        let offset: Int
        if let relative = ["今日", "明日", "明後日"].firstIndex(of: token) {
            offset = relative
        } else if token.contains("曜"), let character = token.first,
                  let weekday = Array("日月火水木金土").firstIndex(of: character) {
            offset = (weekday + 8 - calendar.component(.weekday, from: today)) % 7
        } else {
            let parts = token.split(separator: "/").compactMap { Int($0) }
            guard parts.count == 2 || parts.count == 3 else { throw HourError.invalidQuickDate }
            let year = parts.count == 3 ? parts[0] : calendar.component(.year, from: defaultDay)
            let month = parts[parts.count - 2]
            let day = parts[parts.count - 1]
            let fields = DateComponents(year: year, month: month, day: day)
            guard (1000...9999).contains(year), let date = calendar.date(from: fields) else {
                throw HourError.invalidQuickDate
            }
            let actual = calendar.dateComponents([.year, .month, .day], from: date)
            guard actual.year == year, actual.month == month, actual.day == day else {
                throw HourError.invalidQuickDate
            }
            return calendar.startOfDay(for: date)
        }
        guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { throw HourError.invalidQuickDate }
        return date
    }

    private static func readTime(from text: inout String, on day: Date, calendar: Calendar,
                                 allowsBareStart: Bool = false) throws -> Date {
        guard let match = match(clock, in: text) ?? (allowsBareStart ? match(bareStart, in: text) : nil),
              let digits = capture(2, of: match, in: text), var hour = Int(digits) else { throw HourError.invalidTime }
        let minute = (capture(3, of: match, in: text) ?? capture(5, of: match, in: text)).flatMap(Int.init)
            ?? (capture(4, of: match, in: text) == "半" ? 30 : 0)
        if let period = capture(1, of: match, in: text) {
            guard (1...12).contains(hour) else { throw HourError.invalidTime }
            hour = hour % 12 + (period == "午後" ? 12 : 0)
        }
        guard (0...23).contains(hour), (0...59).contains(minute),
              let result = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day,
                                         matchingPolicy: .strict),
              calendar.isDate(result, inSameDayAs: day) else { throw HourError.invalidTime }
        remove(match, from: &text)
        return result
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }

    private static func match(_ regex: NSRegularExpression, in text: String) -> NSTextCheckingResult? {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func capture(_ index: Int, of match: NSTextCheckingResult, in text: String) -> String? {
        guard index < match.numberOfRanges, let range = Range(match.range(at: index), in: text) else { return nil }
        return String(text[range])
    }

    private static func remove(_ match: NSTextCheckingResult, from text: inout String) {
        guard let range = Range(match.range, in: text) else { return }
        text.replaceSubrange(range, with: " ")
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
