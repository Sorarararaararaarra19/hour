import Foundation

struct LibraryBackup: Codable {
    static let maximumPhotoBytes = 96 * 1024 * 1024
    static let maximumFileBytes = 128 * 1024 * 1024
    private(set) var version = 1
    let library: HourLibrary
    let photos: [String: Data]

    init(library: HourLibrary, photos: [String: Data]) {
        self.library = library
        self.photos = photos
    }

    func validatedLibrary() throws -> HourLibrary {
        guard version == 1 else { throw LibraryError.unsupportedVersion }
        let valid = try library.validated()
        guard Set(valid.photoRecords.compactMap(\.photoFilename)) == Set(photos.keys) else {
            throw LibraryError.invalidBackup
        }
        var totalBytes = 0
        for photo in photos.values {
            guard !photo.isEmpty, photo.count <= LibraryStorage.maximumPhotoBytes else {
                throw LibraryError.invalidPhoto
            }
            totalBytes += photo.count
            guard totalBytes <= Self.maximumPhotoBytes else { throw LibraryError.backupTooLarge }
        }
        return valid
    }

    func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(self)
        guard data.count <= Self.maximumFileBytes else { throw LibraryError.backupTooLarge }
        return data
    }

    static func read(from url: URL) throws -> LibraryBackup {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, let size = values.fileSize else { throw LibraryError.invalidBackup }
        guard size <= maximumFileBytes else { throw LibraryError.backupTooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: maximumFileBytes + 1), !data.isEmpty else {
            throw LibraryError.invalidBackup
        }
        guard data.count <= maximumFileBytes else { throw LibraryError.backupTooLarge }
        guard let backup = try? PropertyListDecoder().decode(Self.self, from: data) else {
            throw LibraryError.invalidBackup
        }
        return backup
    }
}

struct LibraryStorage {
    static let maximumPhotoBytes = 12 * 1024 * 1024
    let directory: URL
    var archiveURL: URL { directory.appendingPathComponent("library-v1.json") }
    var photosURL: URL { directory.appendingPathComponent("photos", isDirectory: true) }

    static func applicationStorage() throws -> LibraryStorage {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        return LibraryStorage(directory: root.appendingPathComponent("hour", isDirectory: true))
    }

    func load() throws -> HourLibrary? {
        guard FileManager.default.fileExists(atPath: archiveURL.path) else { return nil }
        let library = try JSONDecoder().decode(HourLibrary.self, from: Data(contentsOf: archiveURL)).validated()
        try requirePhotos(in: library)
        return library
    }

    /// A new installation starts empty. Existing archives, including an empty
    /// archive or a legacy sample library, are never replaced or re-seeded.
    func loadOrCreateEmpty() throws -> HourLibrary {
        if let saved = try load() { return saved }
        let empty = HourLibrary()
        try save(empty)
        return empty
    }

    func photoURL(for memory: MemoryEntry) -> URL? {
        guard let valid = try? memory.validated(), let name = valid.photoFilename else { return nil }
        return photosURL.appendingPathComponent(name)
    }

    func save(_ library: HourLibrary) throws {
        let valid = try library.validated()
        try requirePhotos(in: valid)
        let data = try JSONEncoder().encode(valid)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: archiveURL, options: .atomic)
    }

    func backup(of library: HourLibrary) throws -> LibraryBackup {
        let library = try library.validated()
        var photos: [String: Data] = [:]
        var totalBytes = 0
        for memory in library.photoRecords {
            guard let name = memory.photoFilename, let url = photoURL(for: memory) else { continue }
            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size > 0, size <= Self.maximumPhotoBytes else { throw LibraryError.invalidPhoto }
            totalBytes += size
            guard totalBytes <= LibraryBackup.maximumPhotoBytes else { throw LibraryError.backupTooLarge }
            photos[name] = try Data(contentsOf: url)
        }
        return LibraryBackup(library: library, photos: photos)
    }

    func restoring(_ backup: LibraryBackup, into library: HourLibrary) throws -> HourLibrary {
        let incoming = try backup.validatedLibrary()
        let eventIDs = Set(library.events.map(\.id))
        let memoryIDs = Set(library.memories.map(\.id))
        let wishIDs = Set(library.wishes.map(\.id))
        var next = library
        next.events += incoming.events.filter { !eventIDs.contains($0.id) }
        let additions = incoming.memories.filter { !memoryIDs.contains($0.id) }
        let wishAdditions = incoming.wishes.filter { !wishIDs.contains($0.id) }
        guard next.events.count != library.events.count || !additions.isEmpty || !wishAdditions.isEmpty else { return library }
        var written: [URL] = []
        do {
            for var memory in additions {
                if let name = memory.photoFilename, let photo = backup.photos[name] {
                    // Use a fresh filename so an unreferenced file from a prior operation cannot be overwritten.
                    memory.photoFilename = memory.id.uuidString + "-" + UUID().uuidString + ".jpg"
                    guard let url = photoURL(for: memory) else { throw LibraryError.invalidPhoto }
                    try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
                    try photo.write(to: url, options: .atomic)
                    written.append(url)
                }
                next.memories.append(memory)
            }
            for var wish in wishAdditions {
                if let name = wish.photoFilename, let photo = backup.photos[name] {
                    wish.photoFilename = wish.id.uuidString + "-" + UUID().uuidString + ".jpg"
                    let url = photosURL.appendingPathComponent(wish.photoFilename!)
                    try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
                    try photo.write(to: url, options: .atomic)
                    written.append(url)
                }
                next.wishes.append(wish)
            }
            try save(next)
            return next
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }

    func savingEvent(_ event: HourEvent, editing: Bool, in library: HourLibrary) throws -> HourLibrary {
        let event = try event.validated()
        var next = library
        if editing {
            guard let index = next.events.firstIndex(where: { $0.id == event.id }) else { throw LibraryError.missingRecord }
            next.events[index] = event
        } else { next.events.append(event) }
        try save(next)
        return next
    }

    func changingOccurrence(in library: HourLibrary, seriesID: UUID, start: Date, replacement: HourEvent?,
                            calendar: Calendar) throws -> HourLibrary {
        var next = library
        guard let seriesIndex = library.events.firstIndex(where: { $0.id == seriesID }),
              let index = library.events[seriesIndex].recurrenceIndex(of: start, calendar: calendar) else {
            throw LibraryError.missingRecord
        }
        var exclusions = next.events[seriesIndex].excludedOccurrenceIndices ?? []
        exclusions.insert(index)
        next.events[seriesIndex].excludedOccurrenceIndices = exclusions
        if var replacement {
            replacement.recurrence = nil
            replacement.excludedOccurrenceIndices = nil
            next.events.append(replacement)
        }
        try save(next)
        return next
    }

    func savingMemory(_ entry: MemoryEntry, photo: PhotoChange, editing: Bool, in library: HourLibrary) throws -> HourLibrary {
        var entry = entry
        let old = library.memories.first(where: { $0.id == entry.id })
        guard !editing || old != nil else { throw LibraryError.missingRecord }
        if let source = entry.eventSource,
           library.memories.contains(where: { $0.id != entry.id && $0.eventSource?.representsSameOccurrence(as: source) == true }) {
            throw LibraryError.duplicateEventMemory
        }
        var newPhoto: URL?
        switch photo {
        case .keep: entry.photoFilename = old?.photoFilename
        case .remove: entry.photoFilename = nil
        case .replace(let data):
            guard !data.isEmpty else { throw LibraryError.invalidPhoto }
            guard data.count <= Self.maximumPhotoBytes else { throw LibraryError.photoTooLarge }
            entry.photoFilename = entry.id.uuidString + "-" + UUID().uuidString + ".jpg"
            entry = try entry.validated()
            try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
            let url = photosURL.appendingPathComponent(entry.photoFilename!)
            try data.write(to: url, options: .atomic)
            newPhoto = url
        }
        do {
            entry = try entry.validated()
            var next = library
            if let index = next.memories.firstIndex(where: { $0.id == entry.id }) {
                guard editing else { throw LibraryError.duplicateID }
                next.memories[index] = entry
            } else { next.memories.append(entry) }
            try save(next)
            // Keep old photos until the replacement archive is committed.
            if let old, let oldURL = photoURL(for: old), old.photoFilename != entry.photoFilename {
                try? FileManager.default.removeItem(at: oldURL)
            }
            return next
        } catch {
            if let newPhoto { try? FileManager.default.removeItem(at: newPhoto) }
            throw error
        }
    }

    func deletingEvent(_ id: UUID, in library: HourLibrary) throws -> HourLibrary {
        guard library.events.contains(where: { $0.id == id }) else { throw LibraryError.missingRecord }
        var next = library
        next.events.removeAll { $0.id == id }
        try save(next)
        return next
    }

    func savingWish(_ wish: WishEntry, photo: PhotoChange, editing: Bool, in library: HourLibrary) throws -> HourLibrary {
        var wish = wish
        let old = library.wishes.first { $0.id == wish.id }
        guard editing == (old != nil) else { throw LibraryError.missingRecord }
        var written: URL?
        switch photo {
        case .keep: wish.photoFilename = old?.photoFilename
        case .remove: wish.photoFilename = nil
        case .replace(let data):
            guard !data.isEmpty, data.count <= Self.maximumPhotoBytes else { throw LibraryError.photoTooLarge }
            wish.photoFilename = wish.id.uuidString + "-" + UUID().uuidString + ".jpg"
            _ = try wish.validated()
            try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
            let url = photosURL.appendingPathComponent(wish.photoFilename!)
            try data.write(to: url, options: .atomic)
            written = url
        }
        do {
            wish = try wish.validated()
            var next = library
            if let index = next.wishes.firstIndex(where: { $0.id == wish.id }) { next.wishes[index] = wish }
            else { next.wishes.append(wish) }
            try save(next)
            if let name = old?.photoFilename, name != wish.photoFilename {
                try? FileManager.default.removeItem(at: photosURL.appendingPathComponent(name))
            }
            return next
        } catch {
            if let written { try? FileManager.default.removeItem(at: written) }
            throw error
        }
    }

    func deletingWish(_ id: UUID, in library: HourLibrary) throws -> HourLibrary {
        guard let old = library.wishes.first(where: { $0.id == id }) else { throw LibraryError.missingRecord }
        var next = library
        next.wishes.removeAll { $0.id == id }
        try save(next)
        if let name = old.photoFilename { try? FileManager.default.removeItem(at: photosURL.appendingPathComponent(name)) }
        return next
    }

    func deletingMemory(_ id: UUID, in library: HourLibrary) throws -> HourLibrary {
        guard let old = library.memories.first(where: { $0.id == id }) else { throw LibraryError.missingRecord }
        var next = library
        next.memories.removeAll { $0.id == id }
        try save(next)
        // Delete only after the new archive is safely written.
        if let photo = photoURL(for: old) { try? FileManager.default.removeItem(at: photo) }
        return next
    }

    func seed(_ sample: HourLibrary, photo: Data) throws -> HourLibrary {
        guard try load() == nil else { throw LibraryError.duplicateID }
        guard !photo.isEmpty, photo.count <= Self.maximumPhotoBytes else { throw LibraryError.invalidPhoto }
        var sample = sample
        var written: [URL] = []
        do {
            try FileManager.default.createDirectory(at: photosURL, withIntermediateDirectories: true)
            for index in sample.memories.indices {
                let name = sample.memories[index].id.uuidString + ".jpg"
                sample.memories[index].photoFilename = name
                let url = photosURL.appendingPathComponent(name)
                try photo.write(to: url, options: .atomic)
                written.append(url)
            }
            try save(sample)
            return sample
        } catch {
            for url in written { try? FileManager.default.removeItem(at: url) }
            throw error
        }
    }

    private func requirePhotos(in library: HourLibrary) throws {
        for memory in library.photoRecords where memory.photoFilename != nil {
            guard let url = photoURL(for: memory), FileManager.default.fileExists(atPath: url.path) else {
                throw LibraryError.missingPhoto
            }
        }
    }
}
