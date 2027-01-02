import SwiftUI
import UIKit
import ImageIO
import WidgetKit

@MainActor
final class EventStore: ObservableObject {
    @Published private(set) var library = HourLibrary()
    @Published private(set) var loadError: String?
    private var storage: LibraryStorage?
    var events: [HourEvent] { library.events }
    var wishes: [WishEntry] { library.wishes.sorted { $0.createdAt > $1.createdAt } }
    var memories: [MemoryEntry] { library.memories.sorted { $0.date > $1.date } }

    init() {
        do {
            var storage = try LibraryStorage.applicationStorage()
            #if DEBUG
            // UI tests use a separate sandbox directory and never reset normal data.
            if ProcessInfo.processInfo.environment["HOUR_UI_TESTING"] == "1" {
                storage = LibraryStorage(directory: storage.directory.appendingPathComponent("ui-test-fixture", isDirectory: true))
                if ProcessInfo.processInfo.environment["HOUR_RESET_SAMPLE"] == "1",
                   FileManager.default.fileExists(atPath: storage.directory.path) {
                    try FileManager.default.removeItem(at: storage.directory)
                }
            }
            #endif
            self.storage = storage
            if let saved = try storage.load() { library = saved }
            else {
                #if DEBUG
                let environment = ProcessInfo.processInfo.environment
                if environment["HOUR_UI_TESTING"] == "1", environment["HOUR_EMPTY_START"] != "1" {
                    guard let url = Bundle.main.url(forResource: "sample-garden", withExtension: "png"),
                          let image = UIImage(contentsOfFile: url.path), let jpeg = image.jpegData(compressionQuality: 0.85) else {
                        throw LibraryError.invalidPhoto
                    }
                    var sample = SampleData.library()
                    if environment["HOUR_UI_TESTING"] == "1", environment["HOUR_CALENDAR_BAND_FIXTURE"] == "1" {
                        let calendar = MonthCalendar.gregorian()
                        let today = calendar.startOfDay(for: Date())
                        let start = calendar.date(byAdding: .day, value: -7, to: today)!
                        let end = calendar.date(byAdding: .day, value: 8, to: today)!
                        sample.events.append(HourEvent(title: "架空の連日旅行", start: start, end: end, allDay: true))
                        let overlap = calendar.date(byAdding: .day, value: 3, to: today)!
                        sample.events.append(HourEvent(title: "架空の連日合宿", start: today, end: overlap, allDay: true))
                        sample.events.append(HourEvent(title: "架空の連日展示", start: today, end: overlap, allDay: true))
                    }
                    library = try storage.seed(sample, photo: jpeg)
                } else {
                    library = try storage.loadOrCreateEmpty()
                }
                #else
                library = try storage.loadOrCreateEmpty()
                #endif
            }
            try migrateLegacyWishTags()
        } catch {
            loadError = "保存データを読み込めませんでした。データ保護のため保存を停止しています。\n\(error.localizedDescription)"
        }
    }

    func saveEvent(_ event: HourEvent, editing: Bool) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        library = try storage.savingEvent(event, editing: editing, in: library)
    }

    func changeOccurrence(_ occurrence: HourEvent, replacement: HourEvent?) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        library = try storage.changingOccurrence(in: library, seriesID: occurrence.id, start: occurrence.start,
                                                 replacement: replacement, calendar: MonthCalendar.gregorian())
    }

    func saveMemory(_ entry: MemoryEntry, photo: PhotoChange, editing: Bool) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        library = try storage.savingMemory(entry, photo: photo, editing: editing, in: library)
    }

    func photoURL(for entry: MemoryEntry) -> URL? { storage?.photoURL(for: entry) }

    func photoURL(for wish: WishEntry) -> URL? {
        storage?.photoURL(for: MemoryEntry(id: wish.id, date: wish.createdAt, note: wish.title, photoFilename: wish.photoFilename))
    }

    func saveWish(_ wish: WishEntry, photo: PhotoChange, editing: Bool) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        library = try storage.savingWish(wish, photo: photo, editing: editing, in: library)
    }

    func deleteWish(_ id: UUID) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        library = try storage.deletingWish(id, in: library)
    }

    func backupData() throws -> Data {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        return try storage.backup(of: library).encoded()
    }

    func restore(_ backup: LibraryBackup) throws -> (events: Int, memories: Int, wishes: Int) {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        let before = library
        library = try storage.restoring(backup, into: before)
        try migrateLegacyWishTags()
        return (library.events.count - before.events.count, library.memories.count - before.memories.count,
                library.wishes.count - before.wishes.count)
    }

    var cloudState: HourCloudState {
        let defaults = HourPreferences.defaults
        return HourCloudState(library: library,
            tags: EventTag.decode(defaults.string(forKey: "hour.tags") ?? ""),
            milestones: Milestone.decode(defaults.string(forKey: "hour.milestones") ?? ""),
            displayName: defaults.string(forKey: "hour.memberName") ?? "自分")
    }

    func cloudDisk() throws -> CloudLocalStorage {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        return CloudLocalStorage(directory: storage.directory.appendingPathComponent("cloud-v1", isDirectory: true))
    }

    func cloudSnapshot() async throws -> HourCloudSnapshot {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        let state = cloudState
        return try await Task.detached(priority: .utility) {
            let backup = try storage.backup(of: state.library)
            return try HourCloudSnapshot(state: state, photos: backup.photos).validated()
        }.value
    }

    func applyCloud(_ snapshot: HourCloudSnapshot, expected: HourCloudState) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        guard cloudState == expected else { throw HourCloudError.conflict }
        _ = try snapshot.validated()
        if library != snapshot.state.library { library = try storage.applyingCloudSnapshot(snapshot) }
        let defaults = HourPreferences.defaults
        defaults.set(EventTag.encode(snapshot.state.tags), forKey: "hour.tags")
        defaults.set(Milestone.encode(snapshot.state.milestones), forKey: "hour.milestones")
        defaults.set(snapshot.state.displayName, forKey: "hour.memberName")
    }

    private func migrateLegacyWishTags() throws {
        guard let storage else { return }
        let defaults = HourPreferences.defaults
        let migration = EventTag.migratingWishCategories(in: library,
            tags: EventTag.decode(defaults.string(forKey: "hour.tags") ?? ""),
            nextID: max(12, defaults.integer(forKey: "hour.nextTagID")))
        guard migration.library != library else { return }
        // Persist the tag definitions first; retrying after an archive error
        // reuses those IDs rather than creating duplicate tags.
        defaults.set(EventTag.encode(migration.tags), forKey: "hour.tags")
        defaults.set(migration.nextID, forKey: "hour.nextTagID")
        try storage.save(migration.library)
        library = migration.library
    }

    func deleteEvent(_ id: UUID) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        library = try storage.deletingEvent(id, in: library)
    }

    func deleteMemory(_ id: UUID) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        library = try storage.deletingMemory(id, in: library)
    }

    func events(on day: Date, calendar: Calendar) -> [HourEvent] {
        events.compactMap { $0.occurrence(on: day, calendar: calendar) }
            .sorted { lhs, rhs in
                if (lhs.allDay == true) != (rhs.allDay == true) { return lhs.allDay == true }
                return lhs.start < rhs.start
            }
    }

    func updateWidgetSnapshot(themeIndex: Int, dark: Bool, milestones: [Milestone], accentHex: UInt32? = nil) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["HOUR_UI_TESTING"] == "1" { return }
        #endif
        guard let url = WidgetSharedStorage.snapshotURL else { return }
        let items = events.map { event in
            var item = event
            item.note = nil
            item.mapPlace = nil
            item.tag = nil
            item.relatedLinks = nil
            item.wishID = nil
            return item
        }
        let latest = memories.first.map { entry in
            WidgetSnapshot.Memory(id: entry.id, date: entry.date, note: String(entry.note.prefix(160)),
                                  thumbnail: photoURL(for: entry).flatMap(widgetThumbnail(from:)))
        }
        let snapshot = WidgetSnapshot(themeIndex: themeIndex, dark: dark, events: items,
                                      milestones: milestones, memory: latest, accentHex: accentHex)
        if let existing = try? Data(contentsOf: url),
           (try? JSONDecoder().decode(WidgetSnapshot.self, from: existing)) == snapshot { return }
        do {
            try JSONEncoder().encode(snapshot).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            // A widget write must not interrupt saving an event or a memory.
        }
    }

    private func widgetThumbnail(from url: URL) -> Data? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 360
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.78)
    }
}
