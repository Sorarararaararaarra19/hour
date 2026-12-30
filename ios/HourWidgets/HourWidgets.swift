import SwiftUI
import UIKit
import WidgetKit

@main
struct HourWidgets: WidgetBundle {
    var body: some Widget {
        HourWidget(kind: .agenda)
        HourWidget(kind: .agendaAndMilestone)
        HourWidget(kind: .nextEvent)
        HourWidget(kind: .milestone)
        HourWidget(kind: .memoryPhoto)
        HourWidget(kind: .memoryNote)
    }
}

private enum WidgetKind: String {
    case agenda, agendaAndMilestone, nextEvent, milestone, memoryPhoto, memoryNote

    var title: String {
        switch self {
        case .agenda: return "今日の予定"
        case .agendaAndMilestone: return "予定と記念日"
        case .nextEvent: return "次の予定"
        case .milestone: return "記念日カウントダウン"
        case .memoryPhoto: return "memory・写真"
        case .memoryNote: return "memory・写真とメモ"
        }
    }

    var description: String {
        switch self {
        case .agenda: return "今日の予定を時刻順に確認できます。"
        case .agendaAndMilestone: return "今日の予定と次の記念日を並べて表示します。"
        case .nextEvent: return "次の予定の時刻、名前、場所を表示します。"
        case .milestone: return "次の記念日までの日数を表示します。"
        case .memoryPhoto: return "最新のmemoryの写真と記録日を表示します。"
        case .memoryNote: return "最新のmemoryの写真とメモの冒頭を表示します。"
        }
    }

    var families: [WidgetFamily] {
        switch self {
        case .agenda, .agendaAndMilestone, .memoryNote: return [.systemMedium]
        case .memoryPhoto: return [.systemSmall]
        case .nextEvent, .milestone: return [.systemSmall, .systemMedium]
        }
    }
}

private struct HourWidget: Widget {
    let kind: WidgetKind

    init() {
        kind = .agenda
    }

    init(kind: WidgetKind) {
        self.kind = kind
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "hour." + kind.rawValue, provider: HourWidgetProvider()) { entry in
            HourWidgetContent(kind: kind, entry: entry)
        }
        .configurationDisplayName(kind.title)
        .description(kind.description)
        .supportedFamilies(kind.families)
        .contentMarginsDisabled()
    }
}

private struct HourWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
    let events: [HourEvent]
    let event: HourEvent?
    let milestone: (item: Milestone, date: Date, days: Int)?

    init(date: Date, snapshot: WidgetSnapshot?) {
        let calendar = MonthCalendar.gregorian()
        self.date = date
        self.snapshot = snapshot
        events = snapshot?.events(on: date, calendar: calendar) ?? []
        event = snapshot?.nextEvent(after: date, calendar: calendar)
        milestone = snapshot?.nextMilestone(from: date, calendar: calendar)
    }
}

private struct HourWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> HourWidgetEntry {
        example(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (HourWidgetEntry) -> Void) {
        let now = Date()
        completion(context.isPreview ? example(date: now) : HourWidgetEntry(date: now, snapshot: readSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HourWidgetEntry>) -> Void) {
        let now = Date()
        let calendar = MonthCalendar.gregorian()
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let end = calendar.date(byAdding: .day, value: 2, to: today) else {
            completion(Timeline(entries: [HourWidgetEntry(date: now, snapshot: readSnapshot())], policy: .after(now.addingTimeInterval(3600))))
            return
        }
        let snapshot = readSnapshot()
        var updates: Set<Date> = [now, tomorrow]
        if let snapshot {
            for day in [today, tomorrow] {
                for event in snapshot.events(on: day, calendar: calendar) where event.allDay != true {
                    let seconds = event.start.timeIntervalSince(now) + 1
                    guard seconds > 0 else { continue }
                    let update = now.addingTimeInterval((seconds / 300).rounded(.up) * 300)
                    if update < end { updates.insert(update) }
                }
            }
        }
        let dates = updates.sorted()
        completion(Timeline(entries: dates.map { HourWidgetEntry(date: $0, snapshot: snapshot) }, policy: .after(end)))
    }

    private func readSnapshot() -> WidgetSnapshot? {
        guard let url = WidgetSharedStorage.snapshotURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    private func example(date: Date) -> HourWidgetEntry {
        let calendar = MonthCalendar.gregorian()
        let start = date.addingTimeInterval(1800)
        let milestone = calendar.date(byAdding: .day, value: 3, to: date) ?? date
        let snapshot = WidgetSnapshot(themeIndex: 0, dark: false, events: [
            HourEvent(title: "ランチ", start: start, end: start.addingTimeInterval(3600), place: "駅前のカフェ")
        ], milestones: [Milestone(title: "ふたりの記念日", date: milestone)],
         memory: .init(id: UUID(), date: date, note: "公園でひと休み。帰り道に夕焼けを見た。",
                       thumbnail: Bundle.main.url(forResource: "sample-garden", withExtension: "png")
                        .flatMap { try? Data(contentsOf: $0) }))
        return HourWidgetEntry(date: date, snapshot: snapshot)
    }
}

private struct HourWidgetContent: View {
    @Environment(\.widgetFamily) private var family
    let kind: WidgetKind
    let entry: HourWidgetEntry
    private var palette: HourPalette { HourPalette(index: entry.snapshot?.themeIndex ?? 0, customHex: entry.snapshot?.accentHex) }
    private var compact: Bool { family == .systemSmall }
    private var calendar: Calendar { MonthCalendar.gregorian() }

    var body: some View {
        content
            .padding(kind == .memoryPhoto && entry.snapshot?.memory?.thumbnail != nil ? 0 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(palette.ink)
            .containerBackground(for: .widget) { palette.white }
            .environment(\.colorScheme, entry.snapshot?.dark == true ? .dark : .light)
            .environment(\.locale, Locale(identifier: "ja_JP"))
            .privacySensitive()
            .widgetURL(destination.url)
    }

    @ViewBuilder private var content: some View {
        if entry.snapshot == nil {
            VStack(alignment: .leading, spacing: 8) {
                heading(kind.title)
                Text("hourを開いてウィジェットを更新").font(.caption).foregroundStyle(palette.muted)
            }
        } else {
            switch kind {
            case .agenda:
                VStack(alignment: .leading, spacing: 8) {
                    heading(kind.title, date: entry.date)
                    Divider()
                    agenda(limit: 3)
                }
            case .agendaAndMilestone:
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        heading("今日の予定")
                        dateLabel(entry.date)
                        Divider()
                        agenda(limit: 2)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    Link(destination: WidgetRoute.calendar(entry.milestone?.date).url) {
                        milestoneContent
                            .padding(10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(palette.wash, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: 128)
                }
            case .nextEvent:
                nextEventContent
            case .milestone:
                milestoneContent
            case .memoryPhoto, .memoryNote:
                memoryContent
            }
        }
    }

    private var destination: WidgetRoute {
        switch kind {
        case .agenda, .agendaAndMilestone: return .calendar(entry.date)
        case .nextEvent: return entry.event.map { .event($0.id, $0.start) } ?? .calendar(entry.date)
        case .milestone: return .calendar(entry.milestone?.date)
        case .memoryPhoto, .memoryNote: return .memory(entry.snapshot?.memory?.id)
        }
    }

    private func heading(_ title: String, date: Date? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(palette.green)
                .lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            if let date {
                Spacer(minLength: 2)
                dateLabel(date)
            }
        }
    }

    private func dateLabel(_ date: Date) -> some View {
        Text(date.formatted(.dateTime.month(.defaultDigits).day().weekday(.abbreviated).locale(Locale(identifier: "ja_JP"))))
            .font(.caption.weight(.medium)).foregroundStyle(palette.muted).lineLimit(1).minimumScaleFactor(0.7)
    }

    @ViewBuilder private func agenda(limit: Int) -> some View {
        if entry.events.isEmpty {
            Text("今日は予定がありません").font(.caption).foregroundStyle(palette.muted)
        }
        ForEach(Array(entry.events.prefix(limit).enumerated()), id: \.offset) { _, event in
            Link(destination: WidgetRoute.event(event.id, event.start).url) {
                HStack(spacing: 7) {
                    Text(event.allDay == true ? "終日" : time(event.start))
                        .font(.caption.monospacedDigit().weight(.medium)).foregroundStyle(palette.muted)
                    Text(event.title).font(.footnote.weight(.semibold)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
        }
        if entry.events.count > limit {
            Text("ほか\(entry.events.count - limit)件").font(.caption2).foregroundStyle(palette.muted)
        }
    }

    private var nextEventContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading(kind.title, date: compact ? nil : entry.event?.start)
            if let event = entry.event {
                if compact { dateLabel(event.start) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.allDay == true ? "終日" : "\(time(event.start))–\(time(event.end))")
                        .font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(palette.green)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(event.title).font((compact ? Font.title3 : .title2).weight(.bold))
                        .lineLimit(2).minimumScaleFactor(0.75)
                    if let place = event.place, !place.isEmpty {
                        Text(place).font(.caption).foregroundStyle(palette.muted).lineLimit(1)
                    } else if compact, entry.events.contains(where: { $0.start > event.start }) {
                        Text("ほか\(entry.events.filter { $0.start > event.start }.count)件")
                            .font(.caption2).foregroundStyle(palette.muted)
                    }
                }
                .padding(compact ? 0 : 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(compact ? Color.clear : palette.wash, in: RoundedRectangle(cornerRadius: 12))
            } else {
                Text("次の予定はありません").font(.caption).foregroundStyle(palette.muted)
            }
        }
    }

    private var milestoneContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            heading(kind == .agendaAndMilestone ? "次の記念日" : kind.title)
            if let milestone = entry.milestone {
                if kind == .milestone, !compact {
                    Divider()
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(milestone.item.title).font(.title3.weight(.semibold)).lineLimit(2)
                            dateLabel(milestone.date)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            if milestone.days > 0 { Text("あと").font(.caption) }
                            Text(milestone.days == 0 ? "今日" : "\(milestone.days)日").font(.title2.bold())
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                        .foregroundStyle(palette.green)
                        .padding(10)
                        .frame(minWidth: 87, alignment: .leading)
                        .background(palette.wash, in: RoundedRectangle(cornerRadius: 10))
                    }.frame(maxHeight: .infinity, alignment: .center)
                } else {
                    Spacer(minLength: 0)
                    Text(milestone.item.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    dateLabel(milestone.date)
                    Text(milestone.days == 0 ? "今日" : "あと\(milestone.days)日")
                        .font((kind == .agendaAndMilestone ? Font.caption : .title2).weight(.bold))
                        .foregroundStyle(palette.green).lineLimit(1).minimumScaleFactor(0.6)
                }
            } else {
                Text("記念日がありません").font(.caption).foregroundStyle(palette.muted)
            }
        }
    }

    @ViewBuilder private var memoryContent: some View {
        if let memory = entry.snapshot?.memory {
            let image = memory.thumbnail.flatMap { UIImage(data: $0) }
            if kind == .memoryPhoto, let image {
                Color.clear.overlay {
                    Image(uiImage: image).resizable().scaledToFill()
                        .accessibilityHidden(true)
                }.clipped()
                    .overlay(alignment: .bottomLeading) {
                        dateLabel(memory.date).padding(.horizontal, 7).padding(.vertical, 4)
                            .background(palette.white, in: Capsule()).padding(10)
                    }
            } else {
                HStack(alignment: .top, spacing: 10) {
                    if let image {
                        Color.clear.frame(width: 122)
                            .overlay { Image(uiImage: image).resizable().scaledToFill().accessibilityHidden(true) }
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        heading("memory")
                        dateLabel(memory.date)
                        if !memory.note.isEmpty {
                            Text(memory.note).font(.footnote).lineLimit(compact ? 3 : 5)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                heading("memory")
                Text("まだ記録がありません").font(.caption).foregroundStyle(palette.muted)
            }
        }
    }

    private func time(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
