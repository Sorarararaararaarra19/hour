import Foundation

enum SampleData {
    /// Entirely fictional test fixtures; never inserted by normal first launch.
    static func library(now: Date = Date(), calendar: Calendar = MonthCalendar.gregorian()) -> HourLibrary {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        func event(_ name: String, _ day: Date, _ hour: Int) -> HourEvent {
            let start = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
            return HourEvent(title: name, start: start, end: calendar.date(byAdding: .hour, value: 1, to: start)!)
        }
        return HourLibrary(events: [event("サンプル：公園を散歩", today, 9), event("サンプル：ランチ", tomorrow, 11)],
                           memories: [MemoryEntry(date: yesterday, note: "架空のサンプル日記。\n公園でひと休み。やさしい緑に、気持ちもゆっくり。"),
                                      MemoryEntry(date: today, note: "架空のサンプル日記。\n今日は新しい予定を立てた日。")])
    }
}
