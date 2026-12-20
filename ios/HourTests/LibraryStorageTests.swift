import XCTest
#if SWIFT_PACKAGE
@testable import HourCore
#else
@testable import Hour
#endif

final class LibraryStorageTests: XCTestCase {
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
