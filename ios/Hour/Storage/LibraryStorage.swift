import Foundation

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

    func savingMemory(_ entry: MemoryEntry, photo: PhotoChange, editing: Bool, in library: HourLibrary) throws -> HourLibrary {
        var entry = entry
        let old = library.memories.first(where: { $0.id == entry.id })
        guard !editing || old != nil else { throw LibraryError.missingRecord }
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
        for memory in library.memories where memory.photoFilename != nil {
            guard let url = photoURL(for: memory), FileManager.default.fileExists(atPath: url.path) else {
                throw LibraryError.missingPhoto
            }
        }
    }
}
