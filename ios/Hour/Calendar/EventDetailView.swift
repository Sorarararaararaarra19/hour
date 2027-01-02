import SwiftUI
import EventKit
import EventKitUI

struct EventDetailView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: EventStore
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @State private var editingEvent: EditTarget?
    @State private var showingMapOptions = false
    @State private var addingMemory = false
    @State private var showingMemory = false
    @State private var exportingCalendar = false
    let occurrence: HourEvent
    let onSave: (HourEvent) -> Void

    private struct EditTarget: Identifiable {
        let event: HourEvent
        let singleOccurrence: Bool
        var id: UUID { event.id }
    }

    private var original: HourEvent? { store.events.first { $0.id == occurrence.id } }
    private var linkedMemory: MemoryEntry? {
        store.memories.first { $0.eventSource?.matches(occurrence) == true }
    }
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
                    Text(event.displayedDates()).font(typography.font(.subheadline)).foregroundStyle(theme.muted)
                        .accessibilityIdentifier("eventDetailDate")
                    Text(event.allDay == true ? "終日" : HourTimeText.range(from: event.start, to: event.end))
                        .font(typography.font(.title).weight(.medium)).monospacedDigit()
                        .accessibilityIdentifier("eventDetailTime")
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
                        NavigationLink { WishDetailView(id: wish.id) } label: {
                            Label(wish.title, systemImage: "star").font(typography.font(.subheadline))
                        }.frame(minHeight: 44)
                    }
                    HourRule()
                    Button {
                        if linkedMemory != nil { showingMemory = true } else { addingMemory = true }
                    } label: {
                        Label(linkedMemory == nil ? "思い出を残す" : "思い出を見る", systemImage: "photo.on.rectangle")
                            .frame(minHeight: 44)
                    }.disabled(store.loadError != nil).accessibilityIdentifier("eventMemory")
                    Button { exportingCalendar = true } label: {
                        Label("カレンダーに書き出す", systemImage: "calendar.badge.plus").frame(minHeight: 44)
                    }.accessibilityIdentifier("exportEventCalendar")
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
            .sheet(isPresented: $addingMemory) {
                if let event { MemoryEditorView(sourceEvent: event) }
            }
            .sheet(isPresented: $exportingCalendar) {
                if let event { SystemCalendarExport(event: event) }
            }
            .sheet(isPresented: $showingMemory) {
                NavigationStack {
                    Group {
                        if let linkedMemory { MemoryDetailView(id: linkedMemory.id) }
                    }.toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("閉じる") { showingMemory = false } }
                    }
                }.hourAppearance()
            }
        }.hourAppearance()
    }
}

/// The system editor performs the final save. This exports one occurrence;
/// it does not request full calendar access or create a background sync.
private struct SystemCalendarExport: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let event: HourEvent

    func makeCoordinator() -> Coordinator { Coordinator { dismiss() } }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        let eventStore = EKEventStore()
        controller.eventStore = eventStore
        let draft = EKEvent(eventStore: eventStore)
        draft.title = event.title
        draft.startDate = event.start
        draft.endDate = event.end
        draft.isAllDay = event.allDay == true
        draft.location = event.place
        draft.notes = event.note
        draft.url = event.relatedLinks.flatMap { HourLink.urls($0)?.first }
        // No alarms: notification preferences remain global in hour.
        draft.alarms = []
        controller.event = draft
        controller.editViewDelegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) { }
    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let finish: () -> Void
        init(finish: @escaping () -> Void) { self.finish = finish }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) { finish() }
    }
}
