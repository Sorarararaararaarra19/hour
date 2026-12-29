import SwiftUI

struct EventEditorView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    private enum InputMode: String, CaseIterable { case quick = "かんたん入力", details = "詳細入力" }
    @State private var mode = InputMode.quick
    @State private var quickText = ""
    @State private var appliedQuickText: String?
    @State private var title = ""
    @State private var start: Date
    @State private var end: Date
    @State private var errorMessage: String?
    @State private var parsingNow = Date()
    @State private var allDay = false
    @State private var note = ""
    @State private var place = ""
    @State private var mapPlace: EventMapPlace?
    @State private var showingPlaceSearch = false
    @State private var tag = -1
    @State private var recurrence = EventRecurrence()
    @State private var shared = false
    @State private var relatedLinks = ""
    @State private var confirmingDelete = false
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    let onSave: (HourEvent) -> Void
    private let original: HourEvent?
    private let editingSingleOccurrence: Bool
    private let selectedDay: Date

    init(selectedDay: Date, event: HourEvent? = nil, draft: HourEvent? = nil, suggestedStart: Date? = nil,
         editingSingleOccurrence: Bool = false, onSave: @escaping (HourEvent) -> Void) {
        let existing = event
        let event = event ?? draft
        let calendar = MonthCalendar.gregorian()
        let date = suggestedStart ?? calendar.date(bySettingHour: 9, minute: 0, second: 0, of: selectedDay)!
        _start = State(initialValue: event?.start ?? date)
        _end = State(initialValue: event?.end ?? calendar.date(byAdding: .hour, value: 1, to: date)!)
        if event?.allDay == true, let event {
            _end = State(initialValue: calendar.date(byAdding: .day, value: -1, to: event.end)!)
        }
        _allDay = State(initialValue: event?.allDay ?? false)
        _note = State(initialValue: event?.note ?? "")
        _place = State(initialValue: event?.place ?? "")
        _mapPlace = State(initialValue: event?.mapPlace)
        _tag = State(initialValue: event?.tag ?? -1)
        _recurrence = State(initialValue: event?.recurrence ?? EventRecurrence())
        _title = State(initialValue: event?.title ?? "")
        _shared = State(initialValue: event?.shared ?? false)
        _relatedLinks = State(initialValue: event?.relatedLinks ?? "")
        _mode = State(initialValue: event == nil && suggestedStart == nil ? .quick : .details)
        original = existing
        sourceWishID = event?.wishID
        self.editingSingleOccurrence = editingSingleOccurrence
        self.selectedDay = selectedDay
        self.onSave = onSave
    }

    private let sourceWishID: UUID?

    private var quickResult: Result<HourEvent, Error> {
        Result { try QuickEventParser.parse(quickText, now: parsingNow, selectedDay: selectedDay, tag: tag < 0 ? nil : tag) }
    }

    private var canSave: Bool {
        if mode == .quick { if case .success = quickResult { return true }; return false }
        let rangeValid = allDay ? MonthCalendar.gregorian().startOfDay(for: end) >= MonthCalendar.gregorian().startOfDay(for: start) : end > start
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 100 && rangeValid && note.count <= 3000 && place.count <= 150 && HourLink.urls(relatedLinks) != nil && recurrence.isValid
    }

    var body: some View {
        NavigationStack {
            Form {
                if original == nil { Section {
                    Picker("入力方法", selection: $mode) {
                        ForEach(InputMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                }.listRowBackground(theme.paper) }
                if mode == .quick {
                    Section("かんたん入力") {
                        TextField("明日11–13時 ランチ", text: $quickText, axis: .vertical)
                            .accessibilityIdentifier("quickInput")
                        Text("例：土曜 10時 公園でピクニック / 12/25 終日 旅行")
                            .font(typography.font(.caption)).foregroundStyle(theme.muted)
                        tagPicker
                    }.listRowBackground(theme.white)
                    if !quickText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Section("保存する予定") {
                            switch quickResult {
                            case .success(let event):
                                Text(event.title).font(typography.font(.headline))
                                Text(event.dateCaption())
                                LabeledContent("繰り返し（必須）", value: "なし")
                                if let place = event.place { Label(place, systemImage: "mappin") }
                                Button("詳細入力で調整") { mode = .details }
                            case .failure(let error):
                                Text(error.localizedDescription).foregroundStyle(theme.rust)
                            }
                        }.listRowBackground(theme.white)
                    }
                } else {
                    Section("タイトル・日付・時間（必須）") {
                        TextField("予定名", text: $title).accessibilityIdentifier("eventTitle")
                        Toggle("終日", isOn: $allDay)
                        DatePicker("開始", selection: $start, displayedComponents: allDay ? [.date] : [.date, .hourAndMinute])
                        DatePicker("終了", selection: $end, displayedComponents: allDay ? [.date] : [.date, .hourAndMinute])
                        if !allDay && end <= start { Text("終了は開始より後にしてください。").foregroundStyle(theme.rust) }
                    }.listRowBackground(theme.white)
                    Section("繰り返し（必須）") {
                        if !editingSingleOccurrence {
                            Picker("繰り返し", selection: $recurrence.kind) {
                                ForEach(EventRecurrence.Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                            if recurrence.kind == .custom {
                                Stepper("間隔 \(recurrence.interval)", value: $recurrence.interval, in: 1...999)
                                Picker("単位", selection: $recurrence.unit) {
                                    ForEach(EventRecurrence.Unit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                            }
                        }
                        if editingSingleOccurrence { LabeledContent("繰り返し", value: "なし（この回のみ）") }
                    }.listRowBackground(theme.white)
                    Section {
                        Toggle("この予定を共有する", isOn: $shared).accessibilityIdentifier("shareEvent")
                    } footer: {
                        Text("共有機能は準備中です。現在は選択内容と予定をこの端末に保存します。")
                    }
                    Section("詳細（任意）") {
                        TextField("場所", text: Binding(get: { place }, set: { value in
                            if value != place { mapPlace = nil }
                            place = value
                        })).accessibilityIdentifier("eventPlace")
                        if let address = mapPlace?.address, !address.isEmpty, address != place {
                            Text(address).font(typography.font(.caption)).foregroundStyle(theme.muted)
                        }
                        Button("施設・住所を検索") { showingPlaceSearch = true }
                            .accessibilityIdentifier("searchEventPlace")
                        tagPicker
                        TextField("メモ", text: $note, axis: .vertical).lineLimit(3...8).accessibilityIdentifier("eventNote")
                        TextField("関連リンク（1行に1件）", text: $relatedLinks, axis: .vertical)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .accessibilityIdentifier("eventLinks")
                        if original?.isRecurring == true {
                            Text(editingSingleOccurrence ? "この回だけを個別の予定として保存します。" : "個別に保存した回を除き、シリーズ全体に適用します。")
                                .font(typography.font(.caption)).foregroundStyle(theme.muted)
                        }
                    }.listRowBackground(theme.white)
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(theme.rust) }.listRowBackground(theme.white)
                }
                if original != nil {
                    Section { Button("予定を削除", role: .destructive) { confirmingDelete = true } }
                }
                Section {
                    Text("予定はこの端末内に保存されます。")
                        .font(typography.font(.caption)).foregroundStyle(theme.muted)
                }.listRowBackground(Color.clear)
            }
            .id(mode)
            .scrollContentBackground(.hidden).background(theme.paper)
            .foregroundStyle(theme.ink)
            .navigationTitle(editingSingleOccurrence ? "この回を編集" : original == nil ? "予定を追加" : "予定を編集")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).disabled(!canSave).accessibilityIdentifier("saveEvent")
                }
            }
            .onChange(of: quickText) { _, _ in parsingNow = Date(); errorMessage = nil }
            .onChange(of: mode) { old, new in
                if old == .quick, new == .details, quickText != appliedQuickText {
                    if case .success(let event) = quickResult {
                        applyQuickDraft(event)
                    } else if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        title = String(quickText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
                    }
                    appliedQuickText = quickText
                }
            }
            .sheet(isPresented: $showingPlaceSearch) {
                EventPlaceSearchView(query: place) { name, location in
                    place = name
                    mapPlace = location
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .confirmationDialog(deletePrompt, isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("削除する", role: .destructive) {
                    do {
                        guard let original else { return }
                        if editingSingleOccurrence { try store.changeOccurrence(original, replacement: nil) }
                        else { try store.deleteEvent(original.id) }
                        dismiss()
                    }
                    catch { errorMessage = error.localizedDescription }
                }
                Button("キャンセル", role: .cancel) { }
            }
        }
    }

    private var deletePrompt: String {
        if editingSingleOccurrence { return "この回だけ削除しますか？" }
        if original?.isRecurring == true { return "シリーズ全体を削除しますか？ 個別に保存した回は残ります。" }
        return "この予定を削除しますか？"
    }

    private var tagPicker: some View {
        Picker("タグ", selection: $tag) {
            Text("なし").tag(-1)
            ForEach(EventTag.decode(tagsJSON).filter { !$0.name.isEmpty || $0.id == tag }) { item in
                Text(item.label.isEmpty ? "タグ \(item.id + 1)" : item.label).tag(item.id)
            }
        }.accessibilityIdentifier("eventTag")
    }

    private func applyQuickDraft(_ event: HourEvent) {
        title = event.title
        start = event.start
        allDay = event.allDay == true
        // The date-only editor displays the inclusive last day, while saved intervals exclude the end.
        if allDay {
            end = MonthCalendar.gregorian().date(byAdding: .day, value: -1, to: event.end) ?? event.start
        } else {
            end = event.end
        }
        let suggestedPlace = event.place ?? ""
        if place != suggestedPlace {
            place = suggestedPlace
            mapPlace = nil
        }
    }

    private func save() {
        do {
            // Save exactly the dates shown in the preview, even if midnight passed.
            var event: HourEvent
            if mode == .quick {
                event = try quickResult.get()
            } else {
                let calendar = MonthCalendar.gregorian()
                let first = allDay ? calendar.startOfDay(for: start) : start
                let last = allDay ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: end))! : end
                event = try HourEvent(id: editingSingleOccurrence ? UUID() : original?.id ?? UUID(),
                                      title: title, start: first, end: last,
                                      allDay: allDay, note: note, place: place, tag: tag < 0 ? nil : tag,
                                      recurrence: editingSingleOccurrence ? nil : recurrence, mapPlace: mapPlace,
                                      excludedOccurrenceIndices: editingSingleOccurrence ? nil : original?.excludedOccurrenceIndices,
                                      shared: shared, relatedLinks: relatedLinks, wishID: sourceWishID).validated()
            }
            event.shared = shared
            event.relatedLinks = relatedLinks
            event.wishID = sourceWishID
            if event.recurrence == nil { event.recurrence = EventRecurrence() }
            if editingSingleOccurrence, let original { try store.changeOccurrence(original, replacement: event) }
            else { try store.saveEvent(event, editing: original != nil) }
            onSave(event)
            dismiss()
        } catch {
            errorMessage = "保存できませんでした。\(error.localizedDescription)"
        }
    }
}
