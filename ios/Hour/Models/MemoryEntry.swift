import Foundation

struct MemoryEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var date: Date
    var note: String
    var photoFilename: String?
    // Optional snapshot: old v1 archives remain readable, and deleting or
    // changing a plan must never rewrite the memory of what happened.
    var eventSource: MemoryEventSource? = nil

    func validated() throws -> MemoryEntry {
        var result = self
        result.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.note.count <= 5000 else { throw LibraryError.noteTooLong }
        guard !result.note.isEmpty || result.photoFilename != nil else { throw LibraryError.emptyMemory }
        if let source = eventSource {
            guard !source.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  source.title.count <= 100, (source.place?.count ?? 0) <= 150 else { throw HourError.invalidDetails }
        }
        if let name = result.photoFilename {
            let simple = name == id.uuidString + ".jpg"
            let revision = name.hasPrefix(id.uuidString + "-") && name.hasSuffix(".jpg") &&
                UUID(uuidString: String(name.dropFirst(37).dropLast(4))) != nil
            guard simple || revision else { throw LibraryError.invalidPhoto }
        }
        return result
    }
}

struct MemoryEventSource: Codable, Equatable {
    var eventID: UUID
    // Single events keep their identity when rescheduled. A recurring series
    // has a separate memory for each occurrence.
    var occurrenceStart: Date?
    var title: String
    var place: String?
    var wishID: UUID?

    init(event: HourEvent) {
        eventID = event.id
        occurrenceStart = event.isRecurring ? event.start : nil
        title = event.title
        place = event.place
        wishID = event.wishID
    }

    func matches(_ event: HourEvent) -> Bool {
        eventID == event.id && (occurrenceStart == nil || occurrenceStart == event.start)
    }

    func representsSameOccurrence(as other: MemoryEventSource) -> Bool {
        eventID == other.eventID && occurrenceStart == other.occurrenceStart
    }
}

struct HourLibrary: Codable, Equatable {
    var version = 1
    var events: [HourEvent] = []
    var memories: [MemoryEntry] = []
    var wishes: [WishEntry] = []

    enum CodingKeys: String, CodingKey { case version, events, memories, wishes }

    init(version: Int = 1, events: [HourEvent] = [], memories: [MemoryEntry] = [], wishes: [WishEntry] = []) {
        self.version = version
        self.events = events
        self.memories = memories
        self.wishes = wishes
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        version = try values.decode(Int.self, forKey: .version)
        events = try values.decode([HourEvent].self, forKey: .events)
        memories = try values.decode([MemoryEntry].self, forKey: .memories)
        wishes = try values.decodeIfPresent([WishEntry].self, forKey: .wishes) ?? []
    }

    var photoRecords: [MemoryEntry] {
        memories + wishes.map { MemoryEntry(id: $0.id, date: $0.createdAt, note: $0.title, photoFilename: $0.photoFilename) }
    }

    func validated() throws -> HourLibrary {
        guard version == 1 else { throw LibraryError.unsupportedVersion }
        let events = try events.map { try $0.validated() }
        let memories = try memories.map { try $0.validated() }
        let wishes = try wishes.map { try $0.validated() }
        guard Set(events.map(\.id)).count == events.count,
              Set(memories.map(\.id)).count == memories.count,
              Set(wishes.map(\.id)).count == wishes.count,
              Set(memories.map(\.id)).isDisjoint(with: Set(wishes.map(\.id))) else { throw LibraryError.duplicateID }
        return HourLibrary(events: events, memories: memories, wishes: wishes)
    }
}

struct WishEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var category = ""
    var tag: Int? = nil
    var link = ""
    var place = ""
    var mapPlace: EventMapPlace?
    var note = ""
    var photoFilename: String?
    var createdAt = Date()

    func validated() throws -> WishEntry {
        var result = self
        result.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        result.link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.title.isEmpty, result.title.count <= 100,
              category.count <= 40, tag == nil || tag! >= 0, place.count <= 150, note.count <= 3000,
              mapPlace?.isValid != false else { throw HourError.invalidDetails }
        guard result.link.isEmpty || HourLink.url(result.link) != nil else { throw HourError.invalidLink }
        _ = try MemoryEntry(id: id, date: createdAt, note: result.title, photoFilename: photoFilename).validated()
        return result
    }

    var eventDraft: HourEvent {
        let calendar = MonthCalendar.gregorian()
        let start = calendar.date(bySettingHour: 11, minute: 0, second: 0, of: Date()) ?? Date()
        return HourEvent(title: title, start: start, end: start.addingTimeInterval(3600),
                         note: note, place: place, tag: tag, recurrence: EventRecurrence(), mapPlace: mapPlace,
                         relatedLinks: link.isEmpty ? nil : link, wishID: id)
    }
}

struct EventTag: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
    var emoji: String = ""
    var hex: UInt32
    var label: String { [emoji, name].filter { !$0.isEmpty }.joined(separator: " ") }
    static let defaults: [EventTag] = {
        let colors: [UInt32] = [0x41834e,0xc45078,0x347db0,0xc66a24,0x8057ad,0xb28b18,0x238a83,0x936147,0xad66a1,0x596fc1,0xd35449,0x687078]
        let names = ["家族","","お出かけ","","","","","","","仕事","","その他"]
        return colors.indices.map { EventTag(id: $0, name: names[$0], hex: colors[$0]) }
    }()
    static func decode(_ value: String) -> [EventTag] {
        guard let data = value.data(using: .utf8), let tags = try? JSONDecoder().decode([EventTag].self, from: data),
              Set(tags.map(\.id)).count == tags.count, tags.allSatisfy({ $0.id >= 0 && $0.hex <= 0xFFFFFF }) else { return defaults }
        return tags
    }
    static func encode(_ tags: [EventTag]) -> String {
        (try? JSONEncoder().encode(tags)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }

    // Preserve old category names and reuse existing IDs/colors. A removed tag
    // must not be recreated from the legacy category on the next launch.
    static func migratingWishCategories(in source: HourLibrary, tags: [EventTag], nextID: Int)
        -> (library: HourLibrary, tags: [EventTag], nextID: Int) {
        var library = source
        var tags = tags
        var nextID = max(nextID, (tags.map(\.id).max() ?? -1) + 1)
        for index in library.wishes.indices where library.wishes[index].tag == nil {
            let name = library.wishes[index].category.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            if let existing = tags.first(where: { $0.name == name }) {
                library.wishes[index].tag = existing.id
            } else {
                let id = nextID
                nextID += 1
                tags.append(EventTag(id: id, name: name, hex: defaults[id % defaults.count].hex))
                library.wishes[index].tag = id
            }
        }
        return (library, tags, nextID)
    }
}

enum HourLink {
    static func url(_ text: String) -> URL? {
        guard text.count <= 2000, let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        return url
    }

    static func urls(_ text: String) -> [URL]? {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard lines.count <= 10 else { return nil }
        let urls = lines.compactMap(url)
        return urls.count == lines.count ? urls : nil
    }
}

enum PhotoChange { case keep, remove, replace(Data) }

struct Milestone: Codable, Identifiable, Equatable {
    enum Frequency: String, Codable, CaseIterable { case monthly = "毎月表示", yearly = "年ごと表示" }
    var id = UUID()
    var title: String
    var date: Date
    var birthday = false
    var annual = true
    var countMonths = false
    var frequency: Frequency?

    func occurs(on day: Date, calendar: Calendar) -> Bool {
        let base = calendar.startOfDay(for: date)
        let target = calendar.startOfDay(for: day)
        guard target >= base else { return false }
        if !birthday, frequency == .monthly {
            let number = min(calendar.component(.day, from: base), calendar.range(of: .day, in: .month, for: target)!.count)
            return calendar.component(.day, from: target) == number
        }
        if !annual && frequency == nil { return target == base }
        let month = calendar.component(.month, from: base)
        var number = calendar.component(.day, from: base)
        if month == 2, number == 29, calendar.range(of: .day, in: .month, for: day)?.count == 28 { number = 28 }
        return calendar.component(.month, from: target) == month && calendar.component(.day, from: target) == number
    }

    func caption(on day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: day))
        if birthday { return "\(title) · \(calendar.component(.year, from: day) - calendar.component(.year, from: date))歳" }
        if frequency == .yearly { return "\(title) · \(calendar.component(.year, from: day) - calendar.component(.year, from: date))周年" }
        if frequency == .monthly {
            if countMonths {
                let months = (calendar.component(.year, from: day) - calendar.component(.year, from: date)) * 12
                    + calendar.component(.month, from: day) - calendar.component(.month, from: date)
                return "\(title) · \(months)ヶ月"
            }
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: day)).day ?? 0
            return "\(title) · \((days + 1).formatted(.number.locale(Locale(identifier: "ja_JP"))))日目"
        }
        if countMonths { return "\(title) · \(parts.year ?? 0)年\(parts.month ?? 0)ヶ月目" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: day)).day ?? 0
        return "\(title) · \((days + 1).formatted(.number.locale(Locale(identifier: "ja_JP"))))日目"
    }

    static func decode(_ value: String) -> [Milestone] {
        value.data(using: .utf8).flatMap { try? JSONDecoder().decode([Milestone].self, from: $0) } ?? []
    }
    static func encode(_ rows: [Milestone]) -> String {
        (try? JSONEncoder().encode(rows)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

/// Stable color values rather than palette positions keep existing preferences
/// and tag IDs intact when a newer palette is presented.
enum HourColorPalette {
    struct Swatch: Identifiable, Equatable {
        let name: String
        let hex: UInt32
        var id: UInt32 { hex }
    }
    static let swatches: [Swatch] = [
        .init(name: "ネイビー", hex: 0x4e6184), .init(name: "スレート", hex: 0x667180),
        .init(name: "グレー", hex: 0xadb3ba), .init(name: "ブラウン", hex: 0x92715b),
        .init(name: "レッド", hex: 0xb65353), .init(name: "ローズ", hex: 0xc77f96),
        .init(name: "コーラル", hex: 0xde977f), .init(name: "オレンジ", hex: 0xcd8a45),
        .init(name: "マスタード", hex: 0xb79c45), .init(name: "オリーブ", hex: 0x879353),
        .init(name: "セージ", hex: 0x4f8c63), .init(name: "グリーン", hex: 0x9ab99b),
        .init(name: "ティール", hex: 0x4e9793), .init(name: "ブルー", hex: 0x5e94c6),
        .init(name: "インディゴ", hex: 0x777db0), .init(name: "ラベンダー", hex: 0xa18ebb)
    ]
    static func name(for hex: UInt32) -> String { swatches.first { $0.hex == hex }?.name ?? "以前の色" }
    static func usesDarkText(on hex: UInt32) -> Bool {
        func linear(_ value: UInt32) -> Double {
            let channel = Double(value) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        let light = 0.2126 * linear((hex >> 16) & 255) + 0.7152 * linear((hex >> 8) & 255) + 0.0722 * linear(hex & 255)
        // Choose the stronger contrast against black or white.
        return (light + 0.05) / 0.05 > 1.05 / (light + 0.05)
    }
}

enum LibraryError: LocalizedError {
    case emptyMemory, noteTooLong, invalidPhoto, photoTooLarge, missingRecord
    case unsupportedVersion, duplicateID, missingPhoto, invalidBackup, backupTooLarge, duplicateEventMemory
    var errorDescription: String? {
        switch self {
        case .emptyMemory: return "写真かメモを追加してください。"
        case .noteTooLong: return "メモは5000文字以内で入力してください。"
        case .invalidPhoto: return "写真を読み込めませんでした。別の写真を選んでください。"
        case .photoTooLarge: return "写真が大きすぎます。別の写真を選んでください。"
        case .missingRecord: return "編集するデータが見つかりませんでした。"
        case .unsupportedVersion: return "この保存データの形式には対応していません。"
        case .duplicateID: return "保存データのIDが重複しています。"
        case .duplicateEventMemory: return "この予定の思い出は保存済みです。「思い出を見る」から開いてください。"
        case .missingPhoto: return "保存済みの写真が見つかりません。"
        case .invalidBackup: return "hourのバックアップファイルを読み込めません。"
        case .backupTooLarge: return "バックアップ容量が上限を超えています。"
        }
    }
}
