import Foundation

struct CloudLocalStorage {
    let directory: URL
    var anchorURL: URL { directory.appendingPathComponent("anchor-v1.json") }
    func loadAnchor(owner: String) throws -> HourCloudAnchor {
        guard FileManager.default.fileExists(atPath: anchorURL.path) else { return HourCloudAnchor(owner: owner) }
        let anchor = try JSONDecoder().decode(HourCloudAnchor.self, from: Data(contentsOf: anchorURL))
        guard anchor.owner == owner else { throw HourCloudError.changedAccount }
        _ = try anchor.baseline?.validated(); _ = try anchor.pendingState?.validated()
        return anchor
    }
    func saveAnchor(_ anchor: HourCloudAnchor) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(anchor).write(to: anchorURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    func cache(for origin: HourCloudOrigin) -> LibraryStorage {
        LibraryStorage(directory: directory.appendingPathComponent("received", isDirectory: true)
            .appendingPathComponent(origin.id, isDirectory: true))
    }
}

extension LibraryStorage {
    /// Both personal sync and a received cache use their own directory. Stage
    /// new photos, retain old bytes and a recovery JSON, then atomically commit.
    func applyingCloudSnapshot(_ snapshot: HourCloudSnapshot) throws -> HourLibrary {
        let snapshot = try snapshot.validated()
        try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
        var written: [URL] = []
        do {
            for (name, bytes) in snapshot.photos {
                let url = photosURL.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: url.path) {
                    guard try Data(contentsOf: url) == bytes else { throw HourCloudError.conflict }
                } else {
                    try bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
                    written.append(url)
                }
            }
            if FileManager.default.fileExists(atPath: archiveURL.path) {
                try Data(contentsOf: archiveURL).write(to: directory.appendingPathComponent("before-cloud.json"), options: .atomic)
            }
            try save(snapshot.state.library)
            // Deliberately retain unreferenced old photos for recovery in this
            // first cloud implementation; no file cleanup precedes the commit.
            return snapshot.state.library
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }
}
