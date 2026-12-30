import SwiftUI

struct EventEditorView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var start: Date
    @State private var end: Date
    @State private var allDay: Bool
    @State private var note: String
    @State private var place: String
    @State private var mapPlace: EventMapPlace?
    @State private var tag: Int
    @State private var recurrence: EventRecurrence
    @State private var shared: Bool
    @State private var relatedLinks: String
    @State private var showingPlaceSearch = false
    @State private var showingRecurrence = false
    @State private var dateTarget: DateTarget?
    @State private var showNote: Bool
    @State private var showLinks: Bool
    @State private var errorMessage: String?
    @State private var confirmingDelete = false
    let onSave: (HourEvent) -> Void
    private let original: HourEvent?
    private let sourceWishID: UUID?
    private let editingSingleOccurrence: Bool
    private enum DateTarget: String, Identifiable { case start, end; var id: String { rawValue } }
    private var calendar: Calendar { MonthCalendar.gregorian() }

    init(selectedDay: Date, event: HourEvent? = nil, draft: HourEvent? = nil, suggestedStart: Date? = nil,
         editingSingleOccurrence: Bool = false, onSave: @escaping (HourEvent) -> Void) {
        original = event
        let value = event ?? draft
        let calendar = MonthCalendar.gregorian()
        let initial = suggestedStart ?? calendar.date(bySettingHour: 9, minute: 0, second: 0, of: selectedDay)!
        _title = State(initialValue: value?.title ?? "")
        _start = State(initialValue: value?.start ?? initial)
        let last = value?.end ?? calendar.date(byAdding: .hour, value: 1, to: initial)!
        _end = State(initialValue: value?.allDay == true ? calendar.date(byAdding: .day, value: -1, to: last)! : last)
        _allDay = State(initialValue: value?.allDay ?? false)
        _note = State(initialValue: value?.note ?? "")
        _place = State(initialValue: value?.place ?? "")
        _mapPlace = State(initialValue: value?.mapPlace)
        _tag = State(initialValue: value?.tag ?? -1)
        _recurrence = State(initialValue: value?.recurrence ?? EventRecurrence())
        _shared = State(initialValue: value?.shared ?? false)
        _relatedLinks = State(initialValue: value?.relatedLinks ?? "")
        _showNote = State(initialValue: !(value?.note ?? "").isEmpty)
        _showLinks = State(initialValue: !(value?.relatedLinks ?? "").isEmpty)
        sourceWishID = value?.wishID
        self.editingSingleOccurrence = editingSingleOccurrence
        self.onSave = onSave
    }

    private var canSave: Bool {
        let validRange = allDay ? calendar.startOfDay(for: end) >= calendar.startOfDay(for: start) : end > start
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 100 && validRange
            && note.count <= 3000 && place.count <= 150 && HourLink.urls(relatedLinks) != nil
            && recurrence.isValid && store.loadError == nil
    }
    private var recurrenceCaption: String {
        if editingSingleOccurrence { return "この回のみ" }
        if recurrence.kind == .none { return "しない" }
        return recurrence.kind == .custom ? "\(recurrence.interval)\(recurrence.unit.rawValue)ごと" : recurrence.kind.rawValue
    }

    var body: some View {
        NavigationStack {
            HourPage {
                TextField("予定名", text: $title)
                    .font(typography.font(.title2).weight(.semibold)).frame(minHeight: 52)
                    .accessibilityIdentifier("eventTitle")
                HourRule()
                HStack(spacing: 12) {
                    if !allDay {
                        Button { dateTarget = .start } label: {
                            Label(start.formatted(.dateTime.month().day().weekday(.abbreviated)), systemImage: "calendar")
                                .font(typography.font(.subheadline).weight(.semibold))
                                .frame(minHeight: 44)
                        }.buttonStyle(.plain).accessibilityIdentifier("eventDate")
                    }
                    Spacer(minLength: 0)
                    Toggle("終日", isOn: $allDay).fixedSize().accessibilityIdentifier("eventAllDay")
                }
                if allDay {
                    dateRow("開始", value: start, target: .start)
                    dateRow("終了", value: end, target: .end)
                } else {
                    HStack(spacing: 12) {
                        timeButton("開始", value: start, target: .start)
                        Image(systemName: "arrow.right").foregroundStyle(theme.muted).accessibilityHidden(true)
                        timeButton("終了", value: end, target: .end)
                    }
                    if !calendar.isDate(start, inSameDayAs: end) {
                        Text("終了：" + end.formatted(.dateTime.year().month().day()))
                            .font(typography.font(.caption)).foregroundStyle(theme.muted)
                    }
                }
                if !allDay && end <= start {
                    Text("終了は開始より後にしてください。").foregroundStyle(theme.rust)
                }
                HourRule()
                HourTagPicker(selection: $tag, identifier: "eventTag")
                HourRule()
                HourPlaceField(name: $place, location: $mapPlace, fieldIdentifier: "eventPlace",
                               searchIdentifier: "searchEventPlace") { showingPlaceSearch = true }
                HourRule()
                DisclosureGroup(isExpanded: $showNote) {
                    TextField("メモ", text: $note, axis: .vertical).lineLimit(3...8)
                        .padding(.vertical, 8).accessibilityIdentifier("eventNote")
                } label: { Label(note.isEmpty ? "メモを追加" : "メモ", systemImage: "text.alignleft").frame(minHeight: 44) }
                HourRule()
                DisclosureGroup(isExpanded: $showLinks) {
                    TextField("関連リンク（1行に1件）", text: $relatedLinks, axis: .vertical)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .lineLimit(1...4).accessibilityIdentifier("eventLinks")
                } label: { Label("関連リンク", systemImage: "link").frame(minHeight: 44) }
                HourRule()
                Button { showingRecurrence = true } label: {
                    HStack {
                        Label("繰り返し", systemImage: "repeat")
                        Spacer()
                        Text(recurrenceCaption).foregroundStyle(theme.muted)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(theme.muted)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(editingSingleOccurrence).accessibilityIdentifier("eventRecurrence")
                HourRule()
                Toggle(isOn: $shared) { Label("共有", systemImage: "square.and.arrow.up") }
                    .frame(minHeight: 44).accessibilityIdentifier("shareEvent")
                if shared {
                    Text("共有機能は準備中です。共有する設定をこの端末に保存します。")
                        .font(typography.font(.caption)).foregroundStyle(theme.muted)
                }
                if original?.isRecurring == true {
                    Text(editingSingleOccurrence ? "この回だけを個別の予定として保存します。" : "個別に保存した回を除き、シリーズ全体に適用します。")
                        .font(typography.font(.caption)).foregroundStyle(theme.muted)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(theme.rust).accessibilityIdentifier("eventSaveError") }
                if original != nil {
                    HourRule()
                    Button("予定を削除", role: .destructive) { confirmingDelete = true }.frame(minHeight: 44)
                }
            }
            .navigationTitle(editingSingleOccurrence ? "この回を編集" : original == nil ? "予定を追加" : "予定を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).buttonStyle(HourSaveButtonStyle())
                        .disabled(!canSave).accessibilityIdentifier("saveEvent")
                }
            }
            .sheet(isPresented: $showingPlaceSearch) {
                EventPlaceSearchView(query: place) { name, location in place = name; mapPlace = location }
            }
            .sheet(item: $dateTarget) { target in
                dateEditor(target)
            }
            .sheet(isPresented: $showingRecurrence) { HourRecurrenceEditor(selection: $recurrence) }
            .onChange(of: start) { old, value in
                if allDay, calendar.startOfDay(for: end) < calendar.startOfDay(for: value) { end = value }
                else if !allDay, end <= value { end = value.addingTimeInterval(max(3600, end.timeIntervalSince(old))) }
            }
            .onChange(of: allDay) { _, value in
                if !value, end <= start { end = start.addingTimeInterval(3600) }
            }
            .confirmationDialog(deletePrompt, isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("削除する", role: .destructive) {
                    do {
                        guard let original else { return }
                        if editingSingleOccurrence { try store.changeOccurrence(original, replacement: nil) }
                        else { try store.deleteEvent(original.id) }
                        dismiss()
                    } catch { errorMessage = error.localizedDescription }
                }
                Button("キャンセル", role: .cancel) { }
            }
        }.hourAppearance()
    }
    private func dateRow(_ label: String, value: Date, target: DateTarget) -> some View {
        Button { dateTarget = target } label: {
            HStack { Text(label).foregroundStyle(theme.muted); Spacer(); Text(value.formatted(.dateTime.year().month().day().weekday(.abbreviated))) }
                .frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("eventDate-" + target.rawValue)
    }
    private func timeButton(_ label: String, value: Date, target: DateTarget) -> some View {
        Button { dateTarget = target } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(typography.font(.caption)).foregroundStyle(theme.muted)
                Text(value.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                    .font(typography.font(.largeTitle).weight(.medium)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }.frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("eventTime-" + target.rawValue)
            .accessibilityLabel(label + " " + value.formatted(date: .abbreviated, time: .shortened))
    }
    private func dateEditor(_ target: DateTarget) -> some View {
        NavigationStack {
            HourPage {
                Text(target == .start ? "開始" : "終了").font(typography.font(.headline))
                let binding = target == .start ? $start : $end
                DatePicker("日付", selection: binding, displayedComponents: .date)
                    .datePickerStyle(.graphical).accessibilityIdentifier("eventDatePicker")
                if !allDay {
                    DatePicker("時刻", selection: binding, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden().accessibilityIdentifier("eventTimePicker")
                }
            }.navigationTitle("日時").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) {
                    Button("完了") { dateTarget = nil }.accessibilityIdentifier("finishEventDate")
                } }
        }.hourAppearance()
    }
    private var deletePrompt: String {
        if editingSingleOccurrence { return "この回だけ削除しますか？" }
        if original?.isRecurring == true { return "シリーズ全体を削除しますか？ 個別に保存した回は残ります。" }
        return "この予定を削除しますか？"
    }


    private func save() {
        do {
            let first = allDay ? calendar.startOfDay(for: start) : start
            let last = allDay ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: end))! : end
            let event = try HourEvent(id: editingSingleOccurrence ? UUID() : original?.id ?? UUID(),
                title: title, start: first, end: last, allDay: allDay, note: note, place: place,
                tag: tag < 0 ? nil : tag, recurrence: editingSingleOccurrence ? nil : recurrence, mapPlace: mapPlace,
                excludedOccurrenceIndices: editingSingleOccurrence ? nil : original?.excludedOccurrenceIndices,
                shared: shared, relatedLinks: relatedLinks, wishID: sourceWishID).validated()
            if editingSingleOccurrence, let original { try store.changeOccurrence(original, replacement: event) }
            else { try store.saveEvent(event, editing: original != nil) }
            onSave(event); dismiss()
        } catch { errorMessage = "保存できませんでした。\(error.localizedDescription)" }
    }
}

private struct HourRecurrenceEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hourPalette) private var theme
    @Binding private var selection: EventRecurrence
    @State private var draft: EventRecurrence
    init(selection: Binding<EventRecurrence>) {
        _selection = selection; _draft = State(initialValue: selection.wrappedValue)
    }
    var body: some View {
        NavigationStack {
            List {
                Picker("繰り返し", selection: $draft.kind) {
                    ForEach(EventRecurrence.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.inline).accessibilityIdentifier("recurrenceKind")
                if draft.kind == .custom {
                    Stepper("間隔 \(draft.interval)", value: $draft.interval, in: 1...999)
                    Picker("単位", selection: $draft.unit) {
                        ForEach(EventRecurrence.Unit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }
            }.listStyle(.plain).scrollContentBackground(.hidden).background(theme.paper)
                .navigationTitle("繰り返し").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("完了") { selection = draft; dismiss() } }
                }
        }.hourAppearance()
    }
}
