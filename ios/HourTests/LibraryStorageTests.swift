import XCTest
#if SWIFT_PACKAGE
@testable import HourCore
#else
@testable import Hour
#endif

final class LibraryStorageTests: XCTestCase {
    func testCloudSnapshotRoundTripAndReceivedCacheDoNotChangePersonalArchive() throws {
        let personal = storage()
        let mine = try personal.seed(SampleData.library(), photo: photo)
        let before = try Data(contentsOf: personal.archiveURL)
        let entry = MemoryEntry(date: Date(), note: "相手の架空の記録", photoFilename: nil)
        let state = HourCloudState(library: HourLibrary(memories: [entry]), tags: [], milestones: [], displayName: "相手")
        let snapshot = HourCloudSnapshot(state: state, photos: [:])
        let file = personal.directory.appendingPathComponent("cloud-test.plist")
        try snapshot.encoded().write(to: file)
        let decoded = try HourCloudSnapshot.read(file)
        let cloud = CloudLocalStorage(directory: personal.directory.appendingPathComponent("cloud-test"))
        let cache = cloud.cache(for: HourCloudOrigin(owner: "other-owner", zone: "zone"))
        _ = try cache.applyingCloudSnapshot(decoded)
        XCTAssertEqual(try cache.load()?.memories, [entry])
        XCTAssertEqual(try personal.load(), mine)
        XCTAssertEqual(try Data(contentsOf: personal.archiveURL), before)
    }

    func testCloudApplyRetainsRecoveryArchiveAndExistingPhotoBytes() throws {
        let disk = storage()
        let mine = try disk.seed(SampleData.library(), photo: photo)
        let before = try Data(contentsOf: disk.archiveURL)
        let oldPhoto = try XCTUnwrap(disk.photoURL(for: mine.memories[0]))
        let state = HourCloudState(library: HourLibrary(), tags: [], milestones: [], displayName: "自分")
        XCTAssertEqual(try disk.applyingCloudSnapshot(HourCloudSnapshot(state: state, photos: [:])), HourLibrary())
        XCTAssertEqual(try Data(contentsOf: disk.directory.appendingPathComponent("before-cloud.json")), before)
        XCTAssertEqual(try Data(contentsOf: oldPhoto), photo)
        XCTAssertEqual(try disk.load(), HourLibrary())
    }

    func testCloudApplyFailureRollsBackNewPhotosWithoutRemovingOldOnes() throws {
        let disk = storage()
        let mine = try disk.seed(SampleData.library(), photo: photo)
        let oldPhoto = try XCTUnwrap(disk.photoURL(for: mine.memories[0]))
        let entry = MemoryEntry(date: Date(), note: "新しい記録")
        var state = HourCloudState(library: HourLibrary(memories: [entry]), tags: [], milestones: [], displayName: "自分")
        let name = entry.id.uuidString + ".jpg"; state.library.memories[0].photoFilename = name
        try FileManager.default.removeItem(at: disk.archiveURL)
        try FileManager.default.createDirectory(at: disk.archiveURL, withIntermediateDirectories: true)
        XCTAssertThrowsError(try disk.applyingCloudSnapshot(HourCloudSnapshot(state: state, photos: [name: photo])))
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.photosURL.appendingPathComponent(name).path))
        XCTAssertEqual(try Data(contentsOf: oldPhoto), photo)
    }

    func testCloudAnchorCannotBeReusedByAnotherAccount() throws {
        let root = storage().directory
        let disk = CloudLocalStorage(directory: root)
        try disk.saveAnchor(HourCloudAnchor(owner: "first"))
        let bytes = try Data(contentsOf: disk.anchorURL)
        XCTAssertThrowsError(try disk.loadAnchor(owner: "second"))
        XCTAssertEqual(try Data(contentsOf: disk.anchorURL), bytes)
    }

    func testLinkedMemoryPreservesSnapshotPhotoAndRelationsAcrossBackupAndEventDeletion() throws {
        let disk = storage()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let wish = WishEntry(title: "架空のカフェ")
        var event = HourEvent(title: wish.title, start: start, end: start.addingTimeInterval(3600),
                              place: "架空の場所", wishID: wish.id)
        let source = MemoryEventSource(event: event)
        let memory = MemoryEntry(date: start, note: "架空の出来事", eventSource: source)
        var library = HourLibrary(events: [event], wishes: [wish])
        library = try disk.savingMemory(memory, photo: .replace(photo), editing: false, in: library)
        let photoURL = try XCTUnwrap(disk.photoURL(for: library.memories[0]))
        XCTAssertEqual(try disk.load()?.memories[0].eventSource, source)
        event.title = "後から変更"
        library = try disk.savingEvent(event, editing: true, in: library)
        library = try disk.deletingEvent(event.id, in: library)
        library = try disk.deletingWish(wish.id, in: library)
        XCTAssertEqual(library.memories.first?.eventSource?.title, "架空のカフェ")
        XCTAssertEqual(try Data(contentsOf: photoURL), photo)
        let target = storage()
        let restored = try target.restoring(disk.backup(of: library), into: HourLibrary())
        XCTAssertEqual(restored.memories.first?.eventSource, source)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(target.photoURL(for: restored.memories[0]))), photo)
    }

    func testDuplicateLinkedMemoryFailsWithoutChangingArchiveOrPhotos() throws {
        let disk = storage()
        let event = HourEvent(title: "架空の予定", start: Date(), end: Date().addingTimeInterval(3600))
        let source = MemoryEventSource(event: event)
        let entry = MemoryEntry(date: event.start, note: "記録", eventSource: source)
        let library = try disk.savingMemory(entry, photo: .replace(photo), editing: false, in: HourLibrary(events: [event]))
        let bytes = try Data(contentsOf: disk.archiveURL)
        let photos = try FileManager.default.contentsOfDirectory(atPath: disk.photosURL.path)
        let duplicate = MemoryEntry(date: event.start, note: "重複", eventSource: source)
        XCTAssertThrowsError(try disk.savingMemory(duplicate, photo: .replace(photo), editing: false, in: library))
        XCTAssertEqual(try Data(contentsOf: disk.archiveURL), bytes)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: disk.photosURL.path), photos)
        var edit = library.memories[0]
        edit.note = "編集済み"
        XCTAssertEqual(try disk.savingMemory(edit, photo: .keep, editing: true, in: library).memories[0].note, "編集済み")
    }

    func testFreshLibraryIsPersistedEmptyAndNeverReSeeded() throws {
        let disk = storage()
        XCTAssertEqual(try disk.loadOrCreateEmpty(), HourLibrary())
        let bytes = try Data(contentsOf: disk.archiveURL)
        XCTAssertEqual(try disk.load(), HourLibrary())
        XCTAssertEqual(try disk.loadOrCreateEmpty(), HourLibrary())
        XCTAssertEqual(try Data(contentsOf: disk.archiveURL), bytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.photosURL.path))
    }

    func testInitializationPreservesLegacySamplesAndPhotoBytes() throws {
        let disk = storage()
        let original = try disk.seed(SampleData.library(), photo: photo)
        let bytes = try Data(contentsOf: disk.archiveURL)
        XCTAssertEqual(try disk.loadOrCreateEmpty(), original)
        XCTAssertEqual(try Data(contentsOf: disk.archiveURL), bytes)
        for memory in original.memories {
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(disk.photoURL(for: memory))), photo)
        }
    }

    func testInitializationDoesNotReplaceAnUnreadableArchive() throws {
        let disk = storage()
        try FileManager.default.createDirectory(at: disk.directory, withIntermediateDirectories: true)
        let invalid = Data("not a library".utf8)
        try invalid.write(to: disk.archiveURL)
        XCTAssertThrowsError(try disk.loadOrCreateEmpty())
        XCTAssertEqual(try Data(contentsOf: disk.archiveURL), invalid)
    }

    func testWishPhotoSaveEditRelaunchBackupAndRestore() throws {
        let disk = storage()
        var wish = WishEntry(title: "架空のカフェ", category: "カフェ", tag: 12, link: "https://example.com/cafe")
        var library = try disk.savingWish(wish, photo: .replace(photo), editing: false, in: HourLibrary())
        wish = try XCTUnwrap(library.wishes.first)
        let name = try XCTUnwrap(wish.photoFilename)
        XCTAssertEqual(try disk.load(), library)
        wish.note = "次の休日に"
        library = try disk.savingWish(wish, photo: .keep, editing: true, in: library)
        XCTAssertEqual(library.wishes.first?.photoFilename, name)
        let backup = try disk.backup(of: library)
        XCTAssertEqual(backup.photos[name], photo)
        let target = storage()
        let restored = try target.restoring(backup, into: HourLibrary())
        XCTAssertEqual(restored.wishes.first?.note, wish.note)
        XCTAssertEqual(restored.wishes.first?.tag, 12)
        XCTAssertEqual(restored.wishes.first?.eventDraft.tag, 12)
        XCTAssertNotEqual(restored.wishes.first?.photoFilename, name)
        XCTAssertEqual(try target.load(), restored)
        XCTAssertEqual(try target.restoring(backup, into: restored), restored)
        library = try disk.deletingWish(wish.id, in: library)
        XCTAssertTrue(library.wishes.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: disk.photosURL.appendingPathComponent(name).path))
    }

    func testFailedWishEditPreservesPhotoAndArchive() throws {
        let disk = storage()
        let original = try disk.savingWish(WishEntry(title: "保存済み"), photo: .replace(photo), editing: false, in: HourLibrary())
        var invalid = try XCTUnwrap(original.wishes.first)
        invalid.title = ""
        XCTAssertThrowsError(try disk.savingWish(invalid, photo: .replace(photo), editing: true, in: original))
        XCTAssertEqual(try disk.load(), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: disk.photosURL.path).count, 1)
    }

    private var directories: [URL] = []
    private let photo = Data([0xff, 0xd8, 0xff, 0xd9])
    private func storage() -> LibraryStorage {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hour-tests-" + UUID().uuidString)
        directories.append(url)
        return LibraryStorage(directory: url)
    }
    override func tearDownWithError() throws {
        for url in directories where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    func testSeedAndRelaunchPreserveAllData() throws {
        let disk = storage()
        XCTAssertNil(try disk.load())
        let original = try disk.seed(SampleData.library(), photo: photo)
        let relaunched = LibraryStorage(directory: disk.directory)
        XCTAssertEqual(try relaunched.load(), original)
        for entry in original.memories {
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(disk.photoURL(for: entry))), photo)
        }
        XCTAssertThrowsError(try disk.seed(SampleData.library(), photo: photo))
    }

    func testEventAdditionAndEditDoNotDuplicate() throws {
        let disk = storage()
        var library = HourLibrary()
        var event = HourEvent(title: "架空の予定", start: Date(), end: Date().addingTimeInterval(3600))
        library = try disk.savingEvent(event, editing: false, in: library)
        event.title = "変更した予定"
        library = try disk.savingEvent(event, editing: true, in: library)
        XCTAssertEqual(library.events, [event])
        XCTAssertEqual(try disk.load(), library)
        XCTAssertThrowsError(try disk.savingEvent(event, editing: false, in: library))
    }

    func testChangeAndDeleteOneRecurringOccurrenceSurvivesRelaunch() throws {
        let disk = storage()
        let calendar = MonthCalendar.gregorian(timeZone: try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo")))
        let start = try XCTUnwrap(calendar.date(from: DateComponents(year: 2028, month: 1, day: 31, hour: 10)))
        let series = HourEvent(title: "架空の定例", start: start, end: start.addingTimeInterval(3600),
                               recurrence: EventRecurrence(kind: .monthly))
        let library = try disk.savingEvent(series, editing: false, in: HourLibrary())
        let march = try XCTUnwrap(calendar.date(byAdding: .month, value: 2, to: start))
        let may = try XCTUnwrap(calendar.date(byAdding: .month, value: 4, to: start))
        let july = try XCTUnwrap(calendar.date(byAdding: .month, value: 6, to: start))
        let edited = HourEvent(title: "この回だけ変更", start: march.addingTimeInterval(3600),
                               end: march.addingTimeInterval(7200))
        var changed = try disk.changingOccurrence(in: library, seriesID: series.id, start: march,
                                                  replacement: edited, calendar: calendar)
        changed = try disk.changingOccurrence(in: changed, seriesID: series.id, start: may,
                                              replacement: nil, calendar: calendar)
        let reloaded = try XCTUnwrap(disk.load())
        let recurring = try XCTUnwrap(reloaded.events.first { $0.id == series.id })
        XCTAssertEqual(changed, reloaded)
        XCTAssertTrue(recurring.occurs(on: start, calendar: calendar))
        XCTAssertFalse(recurring.occurs(on: march, calendar: calendar))
        XCTAssertFalse(recurring.occurs(on: may, calendar: calendar))
        XCTAssertTrue(recurring.occurs(on: july, calendar: calendar))
        XCTAssertEqual(reloaded.events.last, edited)
        XCTAssertThrowsError(try disk.changingOccurrence(in: reloaded, seriesID: series.id, start: march,
                                                         replacement: edited, calendar: calendar))
        XCTAssertEqual(try disk.load(), reloaded)
    }

    func testBackupRoundTripMergesWithoutOverwritingOrDuplicating() throws {
        let source = storage()
        let target = storage()
        let start = Date()
        let event = HourEvent(title: "架空の予定", start: start, end: start.addingTimeInterval(3600))
        let memory = MemoryEntry(date: start, note: "架空のメモ")
        var original = try source.savingEvent(event, editing: false, in: HourLibrary())
        original = try source.savingMemory(memory, photo: .replace(photo), editing: false, in: original)
        let backupFile = source.directory.appendingPathComponent("backup.plist")
        try source.backup(of: original).encoded().write(to: backupFile)
        let backup = try LibraryBackup.read(from: backupFile)
        var local = event
        local.title = "端末側で変更した予定"
        let before = try target.savingEvent(local, editing: false, in: HourLibrary())
        let restored = try target.restoring(backup, into: before)
        XCTAssertEqual(restored.events, [local])
        XCTAssertEqual(restored.memories.map(\.note), [memory.note])
        let restoredPhoto = try XCTUnwrap(restored.memories.first.flatMap(target.photoURL(for:)))
        XCTAssertEqual(try Data(contentsOf: restoredPhoto), photo)
        XCTAssertEqual(try target.restoring(backup, into: restored), restored)
        XCTAssertEqual(try target.load(), restored)
        let incomplete = LibraryBackup(library: original, photos: [:])
        XCTAssertThrowsError(try target.restoring(incomplete, into: restored))
        XCTAssertEqual(try target.load(), restored)
    }

    func testMissingEditTargetIsRejected() throws {
        let disk = storage()
        let event = HourEvent(title: "予定", start: Date(), end: Date().addingTimeInterval(3600))
        XCTAssertThrowsError(try disk.savingEvent(event, editing: true, in: HourLibrary()))
        XCTAssertThrowsError(try disk.savingMemory(MemoryEntry(date: Date(), note: "メモ"), photo: .keep, editing: true, in: HourLibrary()))
    }

    func testTextOnlyAndPhotoOnlyRecords() throws {
        let disk = storage()
        var library = try disk.savingMemory(MemoryEntry(date: Date(), note: "メモだけ"), photo: .keep, editing: false, in: HourLibrary())
        library = try disk.savingMemory(MemoryEntry(date: Date(), note: ""), photo: .replace(photo), editing: false, in: library)
        XCTAssertEqual(library.memories.count, 2)
        XCTAssertEqual(try disk.load(), library)
    }

    func testEditKeepsReplacesAndRemovesPhoto() throws {
        let disk = storage()
        let initial = MemoryEntry(date: Date(), note: "最初のメモ")
        var library = try disk.savingMemory(initial, photo: .replace(photo), editing: false, in: HourLibrary())
        let firstURL = try XCTUnwrap(disk.photoURL(for: library.memories[0]))
        var edited = library.memories[0]; edited.note = "編集したメモ"
        library = try disk.savingMemory(edited, photo: .keep, editing: true, in: library)
        XCTAssertEqual(disk.photoURL(for: library.memories[0]), firstURL)
        let replacement = Data([1, 2, 3])
        library = try disk.savingMemory(edited, photo: .replace(replacement), editing: true, in: library)
        XCTAssertFalse(FileManager.default.fileExists(atPath: firstURL.path))
        let secondURL = try XCTUnwrap(disk.photoURL(for: library.memories[0]))
        XCTAssertEqual(try Data(contentsOf: secondURL), replacement)
        library = try disk.savingMemory(library.memories[0], photo: .remove, editing: true, in: library)
        XCTAssertNil(library.memories[0].photoFilename)
        XCTAssertFalse(FileManager.default.fileExists(atPath: secondURL.path))
        XCTAssertEqual(try disk.load(), library)
    }

    func testEmptyAndOverlongNotesRejected() throws {
        let disk = storage()
        for note in ["  ", String(repeating: "あ", count: 5001)] {
            XCTAssertThrowsError(try disk.savingMemory(MemoryEntry(date: Date(), note: note), photo: .keep, editing: false, in: HourLibrary()))
        }
        XCTAssertThrowsError(try disk.savingMemory(MemoryEntry(date: Date(), note: ""), photo: .replace(Data()), editing: false, in: HourLibrary()))
    }

    func testInvalidSaveKeepsArchive() throws {
        let disk = storage()
        let library = try disk.seed(SampleData.library(), photo: photo)
        let before = try Data(contentsOf: disk.archiveURL)
        let bad = HourEvent(title: "", start: Date(), end: Date())
        XCTAssertThrowsError(try disk.savingEvent(bad, editing: false, in: library))
        XCTAssertEqual(try Data(contentsOf: disk.archiveURL), before)
    }

    func testPhotoReplacementFailureKeepsOldPhotoAndCleansNewPhoto() throws {
        let disk = storage()
        let library = try disk.savingMemory(MemoryEntry(date: Date(), note: "元の記録"), photo: .replace(photo), editing: false, in: HourLibrary())
        let oldURL = try XCTUnwrap(disk.photoURL(for: library.memories[0]))
        // Make the archive destination unwritable by replacing it with a directory.
        try FileManager.default.removeItem(at: disk.archiveURL)
        try FileManager.default.createDirectory(at: disk.archiveURL, withIntermediateDirectories: true)
        XCTAssertThrowsError(try disk.savingMemory(library.memories[0], photo: .replace(Data([5])), editing: true, in: library))
        XCTAssertEqual(try Data(contentsOf: oldURL), photo)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: disk.photosURL.path).count, 1)
    }

    func testCorruptAndUnknownArchiveNotSilentlyReset() throws {
        let disk = storage()
        try FileManager.default.createDirectory(at: disk.directory, withIntermediateDirectories: true)
        for content in ["broken archive", #"{"version":2,"events":[],"memories":[]}"#] {
            let data = Data(content.utf8)
            try data.write(to: disk.archiveURL)
            XCTAssertThrowsError(try disk.load())
            XCTAssertEqual(try Data(contentsOf: disk.archiveURL), data)
            XCTAssertThrowsError(try disk.seed(SampleData.library(), photo: photo))
        }
    }

    func testMissingPhotoIsReported() throws {
        let disk = storage()
        let library = try disk.seed(SampleData.library(), photo: photo)
        try FileManager.default.removeItem(at: XCTUnwrap(disk.photoURL(for: library.memories[0])))
        XCTAssertThrowsError(try disk.load())
    }

    func testPhotoTraversalAndDuplicateIDsRejected() throws {
        let entry = MemoryEntry(date: Date(), note: "メモ", photoFilename: "../../outside.jpg")
        XCTAssertThrowsError(try entry.validated())
        let event = HourEvent(title: "予定", start: Date(), end: Date().addingTimeInterval(100))
        XCTAssertThrowsError(try HourLibrary(events: [event, event]).validated())
    }

    func testOversizedPhotoAndBlockedDirectory() throws {
        let disk = storage()
        let entry = MemoryEntry(date: Date(), note: "写真")
        XCTAssertThrowsError(try disk.savingMemory(entry, photo: .replace(Data(count: LibraryStorage.maximumPhotoBytes + 1)), editing: false, in: HourLibrary()))
        try Data([1]).write(to: disk.directory)
        XCTAssertThrowsError(try disk.save(HourLibrary()))
    }

    func testExtendedEventDetailsSurviveRelaunch() throws {
        let disk = storage()
        let event = HourEvent(title: "予定", start: Date(), end: Date().addingTimeInterval(3600), allDay: false,
                              note: "詳細", place: "公園", tag: 2, recurrence: EventRecurrence(kind: .weekly),
                              mapPlace: EventMapPlace(address: "架空の住所", latitude: 35.0, longitude: 139.0))
        let library = try disk.savingEvent(event, editing: false, in: HourLibrary())
        XCTAssertEqual(try disk.load(), library)
    }

    func testDeletionPreservesOtherRecordsAndRemovesOnlyOwnedPhoto() throws {
        let disk = storage()
        var library = try disk.seed(SampleData.library(), photo: photo)
        let removed = library.memories[0], kept = library.memories[1]
        let removedURL = try XCTUnwrap(disk.photoURL(for: removed))
        let keptURL = try XCTUnwrap(disk.photoURL(for: kept))
        library = try disk.deletingMemory(removed.id, in: library)
        XCTAssertFalse(FileManager.default.fileExists(atPath: removedURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: keptURL.path))
        XCTAssertEqual(library.memories, [kept])
        let event = library.events[0]
        library = try disk.deletingEvent(event.id, in: library)
        XCTAssertFalse(library.events.contains { $0.id == event.id })
        XCTAssertEqual(try disk.load(), library)
        XCTAssertThrowsError(try disk.deletingMemory(removed.id, in: library))
    }

    func testFailedMemoryDeletionKeepsPhoto() throws {
        let disk = storage()
        let library = try disk.seed(SampleData.library(), photo: photo)
        let entry = library.memories[0]
        let oldURL = try XCTUnwrap(disk.photoURL(for: entry))
        try FileManager.default.removeItem(at: disk.archiveURL)
        try FileManager.default.createDirectory(at: disk.archiveURL, withIntermediateDirectories: true)
        XCTAssertThrowsError(try disk.deletingMemory(entry.id, in: library))
        XCTAssertEqual(try Data(contentsOf: oldURL), photo)
    }
}
