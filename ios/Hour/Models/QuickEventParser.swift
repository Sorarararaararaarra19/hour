import Foundation

enum QuickEventParser {
    /// Relative days always use now, never the currently selected calendar cell.
    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = MonthCalendar.gregorian()) throws -> HourEvent {
        let text = input.precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(今日|明日|明後日)\s*([0-9]{1,2})(?::([0-9]{2}))?\s*時?\s*[-–—−ー~〜～]\s*([0-9]{1,2})(?::([0-9]{2}))?\s*時\s+(.+)$"#
        let regex = try NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else {
            throw HourError.invalidQuickInput
        }
        func capture(_ index: Int) -> String {
            guard let range = Range(match.range(at: index), in: text) else { return "" }
            return String(text[range])
        }
        let offset = ["今日": 0, "明日": 1, "明後日": 2][capture(1)]!
        let startHour = Int(capture(2))!, startMinute = Int(capture(3)) ?? 0
        let endHour = Int(capture(4))!, endMinute = Int(capture(5)) ?? 0
        guard (0...23).contains(startHour), (0...23).contains(endHour),
              (0...59).contains(startMinute), (0...59).contains(endMinute),
              endHour * 60 + endMinute > startHour * 60 + startMinute else {
            throw HourError.invalidTime
        }
        let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
        func time(_ hour: Int, _ minute: Int) throws -> Date {
            var components = calendar.dateComponents([.year, .month, .day], from: day)
            components.hour = hour
            components.minute = minute
            guard let date = calendar.date(from: components),
                  calendar.component(.hour, from: date) == hour,
                  calendar.component(.minute, from: date) == minute else {
                throw HourError.invalidTime
            }
            return date
        }
        return try HourEvent(title: capture(6), start: time(startHour, startMinute), end: time(endHour, endMinute)).validated()
    }
}
