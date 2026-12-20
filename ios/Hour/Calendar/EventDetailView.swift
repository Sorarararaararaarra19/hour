import SwiftUI

struct EventDetailView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: EventStore
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @State private var editingEvent: HourEvent?
    @State private var showingMapOptions = false
    let occurrence: HourEvent
    let onSave: (HourEvent) -> Void

    private var original: HourEvent? { store.events.first { $0.id == occurrence.id } }
    private var isRecurring: Bool {
        guard let kind = original?.recurrence?.kind else { return false }
        return kind != .none
    }
    private var event: HourEvent? {
        guard let original else { return nil }
        return original.occurrence(on: occurrence.start, calendar: MonthCalendar.gregorian()) ?? original
    }

    var body: some View {
        NavigationStack {
            Form {
                if let event {
                    Section {
                        Text(event.title).font(typography.font(.title2).bold())
                            .accessibilityIdentifier("eventDetailTitle")
                        Text(event.dateCaption()).accessibilityIdentifier("eventDetailDate")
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
                    Button(isRecurring ? "シリーズを編集" : "編集") {
                        editingEvent = original
                    }.disabled(original == nil || store.loadError != nil).accessibilityIdentifier("editEvent")
                }
            }
            .sheet(item: $editingEvent, onDismiss: {
                if original == nil { dismiss() }
            }) { original in
                // An occurrence is viewed at its actual date, while edits apply to the saved series.
                EventEditorView(selectedDay: original.start, event: original, onSave: onSave)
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
