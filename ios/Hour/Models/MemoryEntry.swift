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

enum LibraryError: LocalizedError {
    case emptyMemory, noteTooLong, invalidPhoto, photoTooLarge, missingRecord
    case unsupportedVersion, duplicateID, missingPhoto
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
        }
    }
}
