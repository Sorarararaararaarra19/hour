import Foundation

enum HourCloudError: LocalizedError {
    case configurationRequired, unavailableAccount, changedAccount, conflict, invalidSnapshot, readOnly
    var errorDescription: String? {
        switch self {
        case .configurationRequired: return "iCloudの接続設定を準備中です。端末内のデータはそのまま使えます。"
        case .unavailableAccount: return "iCloudにサインインしているか、iPhoneの設定を確認してください。"
        case .changedAccount: return "iCloudアカウントが変わりました。以前のアカウントとは自動で統合せず、同期を停止しました。"
        case .conflict: return "端末とiCloudの両方で同じ内容が変更されています。自動で上書きせず、同期を停止しました。バックアップを保存してください。"
        case .invalidSnapshot: return "iCloudのデータを確認できませんでした。端末のデータは変更していません。"
        case .readOnly: return "相手の内容は閲覧専用です。自分の内容だけ編集・削除できます。"
        }
    }
}

struct HourCloudState: Codable, Equatable {
    var library: HourLibrary
    var tags: [EventTag]
    var milestones: [Milestone]
    var displayName: String

    func validated() throws -> Self {
        _ = try library.validated()
        guard displayName.count <= 24, Set(tags.map(\.id)).count == tags.count,
              tags.allSatisfy({ $0.id >= 0 && $0.name.count <= 100 && $0.emoji.count <= 20 && $0.hex <= 0xffffff }),
              Set(milestones.map(\.id)).count == milestones.count,
              milestones.allSatisfy({ $0.title.count <= 100 }) else { throw HourCloudError.invalidSnapshot }
        return self
    }

    /// Do not leak a private event's snapshot through a shared memory.
    /// The person explicitly shares all Wish/memory and only shared=true events.
    var sharedProjection: Self {
        let events = library.events.filter { $0.shared == true }
        let eventIDs = Set(events.map(\.id))
        var memories = library.memories
        for index in memories.indices {
            if let source = memories[index].eventSource, !eventIDs.contains(source.eventID) {
                memories[index].eventSource = nil
            }
        }
        let tagIDs = Set(events.compactMap(\.tag) + library.wishes.compactMap(\.tag))
        return Self(library: HourLibrary(events: events, memories: memories, wishes: library.wishes),
                    tags: tags.filter { tagIDs.contains($0.id) }, milestones: milestones, displayName: displayName)
    }

    /// Three-way merge: one-sided edits/deletions flow through; simultaneous
    /// changes to the same item stop the whole operation without overwriting.
    static func merging(base: Self?, local: Self, remote: Self) throws -> Self {
        _ = try local.validated(); _ = try remote.validated(); _ = try base?.validated()
        func merge<T: Identifiable & Equatable>(_ before: [T], _ lhs: [T], _ rhs: [T]) throws -> [T] where T.ID: Hashable {
            let old = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
            let left = Dictionary(uniqueKeysWithValues: lhs.map { ($0.id, $0) })
            let right = Dictionary(uniqueKeysWithValues: rhs.map { ($0.id, $0) })
            // Preserve local ordering, then append remote-only identities.
            let order = lhs.map(\.id) + rhs.map(\.id).filter { left[$0] == nil }
            return try order.compactMap { id in
                if left[id] == right[id] { return left[id] }
                if left[id] == old[id] { return right[id] }
                if right[id] == old[id] { return left[id] }
                throw HourCloudError.conflict
            }
        }
        func scalar<T: Equatable>(_ before: T?, _ lhs: T, _ rhs: T) throws -> T {
            if lhs == rhs || rhs == before { return lhs }
            if lhs == before { return rhs }
            throw HourCloudError.conflict
        }
        let merged = try HourLibrary(
            events: merge(base?.library.events ?? [], local.library.events, remote.library.events),
            memories: merge(base?.library.memories ?? [], local.library.memories, remote.library.memories),
            wishes: merge(base?.library.wishes ?? [], local.library.wishes, remote.library.wishes))
        return try Self(library: merged,
                        tags: merge(base?.tags ?? EventTag.defaults, local.tags, remote.tags),
                        milestones: merge(base?.milestones ?? [], local.milestones, remote.milestones),
                        displayName: scalar(base?.displayName ?? "自分", local.displayName, remote.displayName)).validated()
    }
}

struct HourCloudSnapshot: Codable {
    var version = 1
    var state: HourCloudState
    var photos: [String: Data]

    func validated() throws -> Self {
        guard version == 1 else { throw HourCloudError.invalidSnapshot }
        _ = try state.validated()
        _ = try LibraryBackup(library: state.library, photos: photos).validatedLibrary()
        return self
    }
    func encoded() throws -> Data {
        _ = try validated()
        let encoder = PropertyListEncoder(); encoder.outputFormat = .binary
        let bytes = try encoder.encode(self)
        guard bytes.count <= LibraryBackup.maximumFileBytes else { throw LibraryError.backupTooLarge }
        return bytes
    }
    static func read(_ url: URL) throws -> Self {
        let size = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard size.isRegularFile == true, let count = size.fileSize, count <= LibraryBackup.maximumFileBytes else {
            throw HourCloudError.invalidSnapshot
        }
        let handle = try FileHandle(forReadingFrom: url); defer { try? handle.close() }
        guard let bytes = try handle.read(upToCount: LibraryBackup.maximumFileBytes + 1),
              bytes.count <= LibraryBackup.maximumFileBytes else { throw HourCloudError.invalidSnapshot }
        return try PropertyListDecoder().decode(Self.self, from: bytes).validated()
    }
    func projectedForSharing() throws -> Self {
        let shared = state.sharedProjection
        let names = Set(shared.library.photoRecords.compactMap(\.photoFilename))
        return try Self(state: shared, photos: photos.filter { names.contains($0.key) }).validated()
    }
    static func combining(state: HourCloudState, local: Self, remote: Self) throws -> Self {
        var photos: [String: Data] = [:]
        for name in Set(state.library.photoRecords.compactMap(\.photoFilename)) {
            if let lhs = local.photos[name], let rhs = remote.photos[name], lhs != rhs { throw HourCloudError.conflict }
            guard let data = local.photos[name] ?? remote.photos[name] else { throw LibraryError.missingPhoto }
            photos[name] = data
        }
        return try Self(state: state, photos: photos).validated()
    }
}

/// No cloud cache is merged into the person's editable library by this identity.
struct HourCloudOrigin: Codable, Equatable, Identifiable {
    let owner: String
    let zone: String
    var id: String {
        // An encoded tuple avoids separators/path traversal and owner collisions.
        Data("\(owner.utf8.count):\(owner)\(zone)".utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "=", with: "")
    }
    func requirePersonalOwner(_ currentOwner: String) throws {
        guard owner == currentOwner else { throw HourCloudError.readOnly }
    }
}

struct HourCloudAnchor: Codable {
    var owner: String
    var baseline: HourCloudState?
    var pendingRevision: String?
    var pendingState: HourCloudState?
}
