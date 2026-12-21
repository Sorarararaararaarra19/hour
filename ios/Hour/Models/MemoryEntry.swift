import Foundation

struct MemoryEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date
    var note: String
    var photoFilename: String?

    func validated() throws -> MemoryEntry {
        var result = self
        result.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.note.count <= 5000 else { throw LibraryError.noteTooLong }
        guard !result.note.isEmpty || result.photoFilename != nil else { throw LibraryError.emptyMemory }
        if let name = result.photoFilename {
            let simple = name == id.uuidString + ".jpg"
            let revision = name.hasPrefix(id.uuidString + "-") && name.hasSuffix(".jpg") &&
                UUID(uuidString: String(name.dropFirst(37).dropLast(4))) != nil
            guard simple || revision else { throw LibraryError.invalidPhoto }
        }
        return result
    }
}

struct HourLibrary: Codable, Equatable {
    var version = 1
    var events: [HourEvent] = []
    var memories: [MemoryEntry] = []

    func validated() throws -> HourLibrary {
        guard version == 1 else { throw LibraryError.unsupportedVersion }
        let events = try events.map { try $0.validated() }
        let memories = try memories.map { try $0.validated() }
        guard Set(events.map(\.id)).count == events.count,
              Set(memories.map(\.id)).count == memories.count else { throw LibraryError.duplicateID }
        return HourLibrary(events: events, memories: memories)
    }
}

enum PhotoChange { case keep, remove, replace(Data) }

struct Milestone: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var date: Date
    var birthday = false
    var annual = true
    var countMonths = false

    func occurs(on day: Date, calendar: Calendar) -> Bool {
        let base = calendar.startOfDay(for: date)
        let target = calendar.startOfDay(for: day)
        guard target >= base else { return false }
        if !annual { return target == base }
        let month = calendar.component(.month, from: base)
        var number = calendar.component(.day, from: base)
        if month == 2, number == 29, calendar.range(of: .day, in: .month, for: day)?.count == 28 { number = 28 }
        return calendar.component(.month, from: target) == month && calendar.component(.day, from: target) == number
    }

    func caption(on day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: day))
        if birthday { return "🎂 \(title) · \(calendar.component(.year, from: day) - calendar.component(.year, from: date))歳" }
        if countMonths { return "♡ \(title) · \(parts.year ?? 0)年\(parts.month ?? 0)ヶ月目" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: day)).day ?? 0
        return "♡ \(title) · \(days + 1)日目"
    }

    static func decode(_ value: String) -> [Milestone] {
        value.data(using: .utf8).flatMap { try? JSONDecoder().decode([Milestone].self, from: $0) } ?? []
    }
    static func encode(_ rows: [Milestone]) -> String {
        (try? JSONEncoder().encode(rows)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

enum LibraryError: LocalizedError {
    case emptyMemory, noteTooLong, invalidPhoto, photoTooLarge, missingRecord
    case unsupportedVersion, duplicateID, missingPhoto, invalidBackup, backupTooLarge
    var errorDescription: String? {
        switch self {
        case .emptyMemory: return "写真かメモを追加してください。"
        case .noteTooLong: return "メモは5000文字以内で入力してください。"
        case .invalidPhoto: return "写真を読み込めませんでした。別の写真を選んでください。"
        case .photoTooLarge: return "写真が大きすぎます。別の写真を選んでください。"
        case .missingRecord: return "編集するデータが見つかりませんでした。"
        case .unsupportedVersion: return "この保存データの形式には対応していません。"
        case .duplicateID: return "保存データのIDが重複しています。"
        case .missingPhoto: return "保存済みの写真が見つかりません。"
        case .invalidBackup: return "hourのバックアップファイルを読み込めません。"
        case .backupTooLarge: return "バックアップ容量が上限を超えています。"
        }
    }
}
