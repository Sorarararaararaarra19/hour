import Foundation

struct EventFileStorage {
    let fileURL: URL

    static func applicationStorage() throws -> EventFileStorage {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return EventFileStorage(fileURL: root.appendingPathComponent("hour", isDirectory: true)
            .appendingPathComponent("events-v1.json"))
    }

    private struct Archive: Codable {
        let version: Int
        let events: [HourEvent]
    }

    func load() throws -> [HourEvent] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: fileURL))
        guard archive.version == 1 else { throw HourError.unreadableStorage }
        let events = try archive.events.map { try $0.validated() }
        guard Set(events.map(\.id)).count == events.count else { throw HourError.unreadableStorage }
        return events
    }

    func save(_ events: [HourEvent]) throws {
        let validated = try events.map { try $0.validated() }
        let data = try JSONEncoder().encode(Archive(version: 1, events: validated))
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Replace the archive only after encoding and writing have succeeded.
        try data.write(to: fileURL, options: .atomic)
    }
}
