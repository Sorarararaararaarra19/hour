import SwiftUI

struct EventDetailView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: EventStore
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @State private var editingEvent: EditTarget?
    @State private var showingMapOptions = false
    let occurrence: HourEvent
    let onSave: (HourEvent) -> Void

    private struct EditTarget: Identifiable {
        let event: HourEvent
        let singleOccurrence: Bool
        var id: UUID { event.id }
    }

    private var original: HourEvent? { store.events.first { $0.id == occurrence.id } }
    private var event: HourEvent? {
        guard let original else { return nil }
        return original.occurrence(starting: occurrence.start, calendar: MonthCalendar.gregorian()) ?? original
    }

    var body: some View {
        NavigationStack {
            HourPage {
                if let event {
                    HStack(alignment: .top) {
                        Text(event.title).font(typography.font(.title2).weight(.semibold))
                            .accessibilityIdentifier("eventDetailTitle")
                        Spacer(minLength: 12)
                        Image(systemName: "square.and.arrow.up").font(.title3)
                            .overlay { if event.shared != true { Image(systemName: "line.diagonal").foregroundStyle(theme.muted) } }
                            .frame(width: 44, height: 44)
                            .accessibilityLabel(event.shared == true ? "共有オン（準備中）" : "共有オフ")
                            .accessibilityIdentifier("eventSharingIndicator")
                    }
                    Text(dateText(event)).font(typography.font(.subheadline)).foregroundStyle(theme.muted)
                        .accessibilityLabel(event.dateCaption()).accessibilityIdentifier("eventDetailDate")
                    Text(event.allDay == true ? "終日" : event.start.formatted(date: .omitted, time: .shortened) + "–" + event.end.formatted(date: .omitted, time: .shortened))
                        .font(typography.font(.title).weight(.medium)).monospacedDigit()
                    if let tag = EventTag.decode(tagsJSON).first(where: { $0.id == event.tag }), !tag.label.isEmpty {
                        HourTagLabel(tag: tag).accessibilityIdentifier("eventDetailTag")
                    }
                    HourRule()
                    if let place = event.place, !place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Label(place, systemImage: "mappin.and.ellipse").accessibilityIdentifier("eventDetailPlace")
                        if let address = event.mapPlace?.address, !address.isEmpty, address != place {
                            Text(address).font(typography.font(.caption)).foregroundStyle(theme.muted)
                        }
                        if let appleURL = event.appleMapsURL, let googleURL = event.googleMapsURL {
                            Button { showingMapOptions = true } label: { Label("地図で開く", systemImage: "map").frame(minHeight: 44) }
                                .accessibilityIdentifier("openEventMap")
                                .confirmationDialog("地図で開く", isPresented: $showingMapOptions, titleVisibility: .visible) {
                                    Button("Appleマップ") { openURL(appleURL) }
                                    Button("Google マップ") { openURL(googleURL) }
                                    Button("キャンセル", role: .cancel) { }
                                }
                        }
                        HourRule()
                    }
                    if let note = event.note, !note.isEmpty {
                        Label { Text(note).textSelection(.enabled) } icon: { Image(systemName: "text.alignleft") }
                        HourRule()
                    }
                    if let rule = event.recurrence, rule.kind != .none {
                        Label(rule.kind == .custom ? "\(rule.interval)\(rule.unit.rawValue)ごと" : rule.kind.rawValue, systemImage: "repeat")
                            .foregroundStyle(theme.muted)
                    }
                    if let links = event.relatedLinks, let urls = HourLink.urls(links), !urls.isEmpty {
                        ForEach(urls, id: \.absoluteString) { url in Link(destination: url) { Label(url.host ?? url.absoluteString, systemImage: "link") }.frame(minHeight: 44) }
                    }
                    if let id = event.wishID, let wish = store.wishes.first(where: { $0.id == id }) {
                        Label(wish.title, systemImage: "star").font(typography.font(.subheadline))
                    }
                } else { Text("予定が見つかりません。") }
            }
            .navigationTitle("予定の詳細").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if let original, original.isRecurring {
                        Menu("編集") {
                            if let event, original.recurrenceIndex(of: event.start, calendar: MonthCalendar.gregorian()) != nil {
                                Button("この回だけ") { editingEvent = EditTarget(event: event, singleOccurrence: true) }
                            }
                            Button("シリーズ全体") { editingEvent = EditTarget(event: original, singleOccurrence: false) }
                        }.disabled(store.loadError != nil).accessibilityIdentifier("editEvent")
                    } else {
                        Button("編集") {
                            if let original { editingEvent = EditTarget(event: original, singleOccurrence: false) }
                        }.disabled(original == nil || store.loadError != nil).accessibilityIdentifier("editEvent")
                    }
                }
            }
            .sheet(item: $editingEvent, onDismiss: {
                guard let original else { dismiss(); return }
                if original.isRecurring && original.recurrenceIndex(of: occurrence.start, calendar: MonthCalendar.gregorian()) == nil {
                    dismiss()
                }
            }) { target in
                EventEditorView(selectedDay: target.event.start, event: target.event,
                                editingSingleOccurrence: target.singleOccurrence, onSave: onSave)
            }
        }.hourAppearance()
    }
    private func dateText(_ event: HourEvent) -> String {
        if event.allDay == true { return event.dateCaption().replacingOccurrences(of: " · 終日", with: "") }
        let first = event.start.formatted(.dateTime.year().month().day().weekday(.abbreviated))
        return MonthCalendar.gregorian().isDate(event.start, inSameDayAs: event.end) ? first
            : first + "–" + event.end.formatted(.dateTime.month().day().weekday(.abbreviated))
    }
}

extension HourEvent {
    func dateCaption(calendar: Calendar = MonthCalendar.gregorian()) -> String {
        if allDay == true {
            let last = calendar.date(byAdding: .day, value: -1, to: end) ?? start
            let firstCaption = start.formatted(date: .abbreviated, time: .omitted)
            let days = calendar.isDate(start, inSameDayAs: last)
                ? firstCaption : firstCaption + "–" + last.formatted(date: .abbreviated, time: .omitted)
            return days + " · 終日"
        }
        let endCaption = end.formatted(date: calendar.isDate(start, inSameDayAs: end) ? .omitted : .abbreviated,
                                       time: .shortened)
        return start.formatted(date: .abbreviated, time: .shortened) + "–" + endCaption
    }
}
