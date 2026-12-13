import Foundation

struct HourEvent: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var start: Date
    var end: Date

    func validated() throws -> HourEvent {
        var result = self
        result.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.title.isEmpty, result.title.count <= 100 else {
            throw HourError.invalidTitle
        }
        guard end > start else { throw HourError.invalidRange }
        return result
    }

    func occurs(on day: Date, calendar: Calendar) -> Bool {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return false }
        return start < interval.end && end > interval.start
    }
}

enum HourError: LocalizedError {
    case invalidTitle, invalidRange, invalidQuickInput, invalidTime, unreadableStorage

    var errorDescription: String? {
        switch self {
        case .invalidTitle: return "予定名を1〜100文字で入力してください。"
        case .invalidRange: return "終了は開始より後にしてください。"
        case .invalidQuickInput: return "「明日11–13時 ランチ」の形式で入力してください。今日・明日・明後日に対応しています。"
        case .invalidTime: return "0〜23時、0〜59分の時刻を入力してください。同日の終了は開始より後にしてください。"
        case .unreadableStorage: return "保存データを読み込めませんでした。データを保護するため新しい保存を停止しています。アプリを再起動して確認してください。"
        }
    }
}
