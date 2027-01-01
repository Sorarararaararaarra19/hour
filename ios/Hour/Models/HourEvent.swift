import Foundation

struct HourEvent: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var start: Date
    var end: Date
    // Optional additions keep the original v1 archive readable without
    // replacing or re-seeding any existing events or photos.
    var allDay: Bool? = nil
    var note: String? = nil
    var place: String? = nil
    var tag: Int? = nil
    var recurrence: EventRecurrence? = nil
    var mapPlace: EventMapPlace? = nil
    var excludedOccurrenceIndices: Set<Int>? = nil
    var shared: Bool? = nil
    var relatedLinks: String? = nil
    var wishID: UUID? = nil

    var isRecurring: Bool {
        guard let rule = recurrence else { return false }
        return rule.kind != .none && rule.isValid
    }

    var appleMapsURL: URL? {
        guard let placeName else { return nil }
        var query = [URLQueryItem(name: "q", value: placeName)]
        if let mapPlace, mapPlace.isValid {
            query.append(URLQueryItem(name: "ll", value: "\(mapPlace.latitude),\(mapPlace.longitude)"))
        }
        return mapURL(host: "maps.apple.com", path: "/", query: query)
    }

    var googleMapsURL: URL? {
        guard let placeName else { return nil }
        // Google resolves the saved place name in its own search.
        return mapURL(host: "www.google.com", path: "/maps/search/", query: [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "query", value: placeName)
        ])
    }

    private var placeName: String? {
        guard let value = place?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    private func mapURL(host: String, path: String, query: [URLQueryItem]) -> URL? {
        var url = URLComponents()
        url.scheme = "https"
        url.host = host
        url.path = path
        url.queryItems = query
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return url.url
    }

    func validated() throws -> HourEvent {
        var result = self
        result.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.title.isEmpty, result.title.count <= 100 else {
            throw HourError.invalidTitle
        }
        guard end > start else { throw HourError.invalidRange }
        guard (note?.count ?? 0) <= 3000, (place?.count ?? 0) <= 150,
              mapPlace?.isValid != false,
              excludedOccurrenceIndices?.allSatisfy({ $0 >= 0 }) != false,
              tag == nil || tag! >= 0,
              relatedLinks == nil || HourLink.urls(relatedLinks!) != nil,
              recurrence == nil || recurrence!.isValid else { throw HourError.invalidDetails }
        return result
    }

    func occurs(on day: Date, calendar: Calendar) -> Bool {
        occurrence(on: day, calendar: calendar) != nil
    }

    func recurrenceIndex(of occurrenceStart: Date, calendar: Calendar) -> Int? {
        guard let rule = recurrence, isRecurring, occurrenceStart >= start else { return nil }
        let (unit, step) = rule.step
        let days = calendar.dateComponents([unit], from: calendar.startOfDay(for: start),
                                           to: calendar.startOfDay(for: occurrenceStart))
        guard let distance = days.value(for: unit), distance.isMultiple(of: step) else { return nil }
        let index = distance / step
        guard calendar.date(byAdding: unit, value: distance, to: start) == occurrenceStart,
              excludedOccurrenceIndices?.contains(index) != true else { return nil }
        return index
    }

    func occurrence(on day: Date, calendar: Calendar) -> HourEvent? {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return nil }
        guard let rule = recurrence, rule.kind != .none, rule.isValid else {
            return start < interval.end && end > interval.start ? self : nil
        }
        guard interval.end > start else { return nil }
        let (unit, step) = rule.step
        let first = calendar.startOfDay(for: start)
        let durationDays = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: end)).day ?? 0
        let earliest = calendar.date(byAdding: .day, value: -durationDays - 1, to: interval.start)!
        let lower = max(0, (calendar.dateComponents([unit], from: first, to: earliest).value(for: unit) ?? 0) / step - 1)
        let upper = max(0, (calendar.dateComponents([unit], from: first, to: interval.start).value(for: unit) ?? 0) / step + 1)
        for index in (lower...upper).reversed() {
            if let occurrence = scheduledOccurrence(index: index, unit: unit, step: step, durationDays: durationDays, calendar: calendar),
               occurrence.start < interval.end, occurrence.end > interval.start {
                return occurrence
            }
        }
        return nil
    }

    func nextOccurrence(after date: Date, calendar: Calendar) -> HourEvent? {
        guard isRecurring, let recurrence else { return start >= date ? self : nil }
        let (unit, step) = recurrence.step
        let first = calendar.startOfDay(for: start)
        let distance = calendar.dateComponents([unit], from: first, to: calendar.startOfDay(for: date)).value(for: unit) ?? 0
        let durationDays = calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: end)).day ?? 0
        var index = max(0, distance / step - 1)
        while let candidate = calendar.date(byAdding: unit, value: index * step, to: start),
              calendar.component(.year, from: candidate) <= 9999 {
            if candidate >= date,
               let occurrence = scheduledOccurrence(index: index, unit: unit, step: step, durationDays: durationDays, calendar: calendar) {
                return occurrence
            }
            index += 1
        }
        return nil
    }

    func occurrence(starting date: Date, calendar: Calendar) -> HourEvent? {
        guard isRecurring, let recurrence else { return start == date ? self : nil }
        guard let index = recurrenceIndex(of: date, calendar: calendar) else { return nil }
        let (unit, step) = recurrence.step
        let durationDays = calendar.dateComponents([.day], from: calendar.startOfDay(for: start),
                                                   to: calendar.startOfDay(for: end)).day ?? 0
        return scheduledOccurrence(index: index, unit: unit, step: step, durationDays: durationDays, calendar: calendar)
    }

    private func scheduledOccurrence(index: Int, unit: Calendar.Component, step: Int, durationDays: Int,
                                     calendar: Calendar) -> HourEvent? {
        guard excludedOccurrenceIndices?.contains(index) != true,
              let date = calendar.date(byAdding: unit, value: index * step, to: start) else { return nil }
        // Monthly and yearly recurrences skip dates that do not exist.
        if (unit == .month || unit == .year), calendar.component(.day, from: date) != calendar.component(.day, from: start) { return nil }
        if unit == .year, calendar.component(.month, from: date) != calendar.component(.month, from: start) { return nil }
        let clock = calendar.dateComponents([.hour, .minute, .second], from: end)
        guard let endDay = calendar.date(byAdding: .day, value: durationDays, to: calendar.startOfDay(for: date)),
              let finish = calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0,
                                         second: clock.second ?? 0, of: endDay) else { return nil }
        var result = self
        result.start = date
        result.end = finish
        return result
    }
}

struct EventMapPlace: Codable, Equatable {
    var address: String
    var latitude: Double
    var longitude: Double

    var isValid: Bool {
        address.count <= 500 && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

struct EventRecurrence: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case none = "繰り返さない", daily = "毎日", weekly = "毎週", biweekly = "隔週", monthly = "毎月", yearly = "毎年", custom = "カスタム"
    }
    enum Unit: String, Codable, CaseIterable { case day = "日", week = "週", month = "月", year = "年" }
    var kind = Kind.none
    var interval = 1
    var unit = Unit.week
    var isValid: Bool { (1...999).contains(interval) }
    var step: (Calendar.Component, Int) {
        switch kind {
        case .none, .daily: return (.day, 1)
        case .weekly: return (.day, 7)
        case .biweekly: return (.day, 14)
        case .monthly: return (.month, 1)
        case .yearly: return (.year, 1)
        case .custom:
            switch unit {
            case .day: return (.day, interval)
            case .week: return (.day, interval * 7)
            case .month: return (.month, interval)
            case .year: return (.year, interval)
            }
        }
    }
}

enum HourError: LocalizedError {
    case invalidTitle, invalidRange, invalidQuickInput, invalidQuickDate, invalidTime, unreadableStorage, invalidDetails, invalidLink

    var errorDescription: String? {
        switch self {
        case .invalidTitle: return "予定名を1〜100文字で入力してください。"
        case .invalidLink: return "リンクはhttpまたはhttpsから始まるURLを入力してください。"
        case .invalidRange: return "終了は開始より後にしてください。"
        case .invalidDetails: return "メモ・場所・タグ・繰り返しの入力内容を確認してください。"
        case .invalidQuickInput: return "開始時刻または「終日」と、予定名を入力してください。"
        case .invalidQuickDate: return "日付を確認してください。"
        case .invalidTime: return "0〜23時、0〜59分の時刻を入力してください。同日の終了は開始より後にしてください。"
        case .unreadableStorage: return "保存データを読み込めませんでした。データを保護するため新しい保存を停止しています。アプリを再起動して確認してください。"
        }
    }
}

/// A bounded, deterministic queue. Rebuilt on edits, preference changes and
/// foregrounding; no network or per-event notification fields are required.
enum HourNotificationPlan {
    struct Item: Equatable, Identifiable {
        let id: String
        let title: String
        let fireDate: Date
    }
    static let prefix = "hour.event."
    static let leadMinutes = [0, 10, 30, 60]

    static func items(events: [HourEvent], enabled: Bool, minutes: Int, now: Date,
                      calendar: Calendar) -> [Item] {
        guard enabled else { return [] }
        let lead = leadMinutes.contains(minutes) ? minutes : 10
        let horizon = calendar.date(byAdding: .day, value: 90, to: now) ?? now
        var items: [Item] = []
        for event in events {
            let allDay = event.allDay == true
            var cursor = allDay ? calendar.startOfDay(for: now) : now.addingTimeInterval(Double(lead) * 60)
            for _ in 0..<60 {
                guard let occurrence = event.nextOccurrence(after: cursor, calendar: calendar),
                      occurrence.start <= horizon else { break }
                let fireDate = allDay
                    ? calendar.date(bySettingHour: 9, minute: 0, second: 0, of: occurrence.start)
                    : occurrence.start.addingTimeInterval(-Double(lead) * 60)
                if let fireDate, fireDate > now {
                    items.append(Item(id: prefix + event.id.uuidString + "." + String(occurrence.start.timeIntervalSince1970),
                                      title: occurrence.title, fireDate: fireDate))
                }
                guard event.isRecurring else { break }
                cursor = occurrence.start.addingTimeInterval(1)
            }
        }
        return Array(items.sorted { $0.fireDate == $1.fireDate ? $0.id < $1.id : $0.fireDate < $1.fireDate }.prefix(60))
    }
}
