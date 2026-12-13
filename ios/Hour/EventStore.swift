import SwiftUI

@MainActor
final class EventStore: ObservableObject {
    @Published private(set) var events: [HourEvent] = []
    @Published private(set) var loadError: String?
    private var storage: EventFileStorage?

    init() {
        do {
            let storage = try EventFileStorage.applicationStorage()
            self.storage = storage
            events = try storage.load()
        } catch {
            loadError = HourError.unreadableStorage.localizedDescription
        }
    }

    func add(_ event: HourEvent) throws {
        guard loadError == nil, let storage else { throw HourError.unreadableStorage }
        let validated = try event.validated()
        let next = (events + [validated]).sorted { $0.start < $1.start }
        try storage.save(next)
        events = next
    }

    func events(on day: Date, calendar: Calendar) -> [HourEvent] {
        events.filter { $0.occurs(on: day, calendar: calendar) }
            .sorted { $0.start < $1.start }
    }
}
