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
            Form {
                if let event {
                    Section {
                        Text(event.title).font(typography.font(.title2).bold())
                            .accessibilityIdentifier("eventDetailTitle")
                        Text(event.dateCaption()).accessibilityIdentifier("eventDetailDate")
                        LabeledContent("共有設定", value: event.shared == true ? "オン（共有機能は準備中）" : "オフ")
                        if let rule = event.recurrence, rule.kind != .none {
                            LabeledContent("繰り返し", value: rule.kind == .custom
                                           ? "\(rule.interval)\(rule.unit.rawValue)ごと" : rule.kind.rawValue)
                        }
                        if let tag = EventTag.decode(tagsJSON).first(where: { $0.id == event.tag }), !tag.label.isEmpty {
                            Label(tag.label, systemImage: "tag").foregroundStyle(tag.color)
                                .accessibilityIdentifier("eventDetailTag")
                        }
                    }.listRowBackground(theme.white)
                    if let place = event.place, !place.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Section("場所") {
                            Text(place).accessibilityIdentifier("eventDetailPlace")
                            if let address = event.mapPlace?.address, !address.isEmpty, address != place {
                                Text(address).foregroundStyle(theme.muted)
                            }
                            if let appleURL = event.appleMapsURL, let googleURL = event.googleMapsURL {
                                Button {
                                    showingMapOptions = true
                                } label: {
                                    Label("地図で開く", systemImage: "map")
                                }
                                .accessibilityIdentifier("openEventMap")
                                .confirmationDialog("地図で開く", isPresented: $showingMapOptions, titleVisibility: .visible) {
                                    Button("Appleマップ") { openURL(appleURL) }
                                    Button("Google マップ") { openURL(googleURL) }
                                    Button("キャンセル", role: .cancel) { }
                                }
                            }
                        }.listRowBackground(theme.white)
                    }
                    if let note = event.note, !note.isEmpty {
                        Section("メモ") { Text(note).textSelection(.enabled) }.listRowBackground(theme.white)
                    }
                    if let links = event.relatedLinks, let urls = HourLink.urls(links), !urls.isEmpty {
                        Section("関連リンク") {
                            ForEach(urls, id: \.absoluteString) { url in Link(url.absoluteString, destination: url) }
                        }.listRowBackground(theme.white)
                    }
                    if let id = event.wishID, let wish = store.wishes.first(where: { $0.id == id }) {
                        Section("関連するWish") { Text(wish.title) }.listRowBackground(theme.white)
                    }
                } else {
                    Text("予定が見つかりません。")
                }
            }
            .scrollContentBackground(.hidden).background(theme.paper)
            .foregroundStyle(theme.ink)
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
        }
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
