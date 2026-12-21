import Foundation

struct WidgetSnapshot: Codable, Equatable {
    struct Memory: Codable, Equatable {
        let id: UUID
        let date: Date
        let note: String
        let thumbnail: Data?
    }

    let themeIndex: Int
    let dark: Bool
    let events: [HourEvent]
    let milestones: [Milestone]
    let memory: Memory?

    func events(on day: Date, calendar: Calendar) -> [HourEvent] {
        events.compactMap { $0.occurrence(on: day, calendar: calendar) }.sorted {
            if ($0.allDay == true) != ($1.allDay == true) { return $0.allDay == true }
            return $0.start < $1.start
        }
    }

    func nextEvent(after date: Date, calendar: Calendar) -> HourEvent? {
        events.compactMap { $0.nextOccurrence(after: date, calendar: calendar) }.min { $0.start < $1.start }
    }

    func nextMilestone(from date: Date, calendar: Calendar) -> (item: Milestone, date: Date, days: Int)? {
        let today = calendar.startOfDay(for: date)
        var next: (item: Milestone, date: Date, days: Int)?
        for item in milestones {
            let base = calendar.startOfDay(for: item.date)
            var candidate = base
            if item.annual && base < today {
                let year = calendar.component(.year, from: today)
                guard let thisYear = anniversary(of: item, year: year, calendar: calendar) else { continue }
                if thisYear >= today { candidate = thisYear }
                else if let followingYear = anniversary(of: item, year: year + 1, calendar: calendar) {
                    candidate = followingYear
                } else { continue }
            }
            guard candidate >= today, next.map({ candidate < $0.date }) ?? true else { continue }
            let days = calendar.dateComponents([.day], from: today, to: candidate).day ?? 0
            next = (item, candidate, days)
        }
        return next
    }

    private func anniversary(of item: Milestone, year: Int, calendar: Calendar) -> Date? {
        let fields = calendar.dateComponents([.month, .day], from: item.date)
        guard let month = fields.month, let day = fields.day,
              let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: first) else { return nil }
        return calendar.date(byAdding: .day, value: min(day, range.count) - 1, to: first)
    }
}

enum WidgetRoute: Equatable {
    case calendar(Date?)
    case event(UUID, Date)
    case memory(UUID?)

    static let scheme = "hour-calendar"

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .calendar(let date):
            components.host = "calendar"
            components.queryItems = date.map { [Self.dateItem($0)] }
        case .event(let id, let date):
            components.host = "event"
            components.path = "/" + id.uuidString
            components.queryItems = [Self.dateItem(date)]
        case .memory(let id):
            components.host = "memory"
            components.path = id.map { "/" + $0.uuidString } ?? ""
        }
        return components.url!
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let id = UUID(uuidString: String(parts.path.dropFirst()))
        let rawDate = parts.queryItems?.first { $0.name == "date" }?.value
        let date = rawDate.flatMap { TimeInterval($0) }
            .flatMap { $0.isFinite && abs($0) < 260_000_000_000 ? Date(timeIntervalSince1970: $0) : nil }
        switch parts.host {
        case "calendar" where parts.path.isEmpty: self = .calendar(date)
        case "event": guard let id, let date else { return nil }; self = .event(id, date)
        case "memory" where parts.path.isEmpty || id != nil: self = .memory(id)
        default: return nil
        }
    }

    private static func dateItem(_ date: Date) -> URLQueryItem {
        URLQueryItem(name: "date", value: String(date.timeIntervalSince1970))
    }
}

struct WidgetRequest: Equatable {
    let id = UUID()
    let route: WidgetRoute
}

enum WidgetSharedStorage {
    static let group = "group.com.sorarararaararaarra19.hour"

    static var snapshotURL: URL? {
        #if os(iOS)
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("widget-snapshot-v1.json")
        #else
        nil
        #endif
    }
}
