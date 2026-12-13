import SwiftUI

struct EventEditorView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    private enum InputMode: String, CaseIterable { case quick = "かんたん入力", details = "詳細入力" }
    @State private var mode = InputMode.quick
    @State private var quickText = ""
    @State private var title = ""
    @State private var start: Date
    @State private var end: Date
    @State private var errorMessage: String?
    @State private var parsingNow = Date()
    let onSave: (HourEvent) -> Void
    private let original: HourEvent?

    init(selectedDay: Date, event: HourEvent? = nil, onSave: @escaping (HourEvent) -> Void) {
        let calendar = MonthCalendar.gregorian()
        let date = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: selectedDay)!
        _start = State(initialValue: event?.start ?? date)
        _end = State(initialValue: event?.end ?? calendar.date(byAdding: .hour, value: 1, to: date)!)
        _title = State(initialValue: event?.title ?? "")
        _mode = State(initialValue: event == nil ? .quick : .details)
        original = event
        self.onSave = onSave
    }

    private var quickResult: Result<HourEvent, Error> {
        Result { try QuickEventParser.parse(quickText, now: parsingNow) }
    }

    private var canSave: Bool {
        if mode == .quick { if case .success = quickResult { return true }; return false }
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 100 && end > start
    }

    var body: some View {
        NavigationStack {
            Form {
                if original == nil { Section {
                    Picker("入力方法", selection: $mode) {
                        ForEach(InputMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                }.listRowBackground(HourTheme.paper) }
                if mode == .quick {
                    Section("かんたん入力") {
                        TextField("明日11–13時 ランチ", text: $quickText, axis: .vertical)
                            .accessibilityIdentifier("quickInput")
                        Text("今日・明日・明後日 ＋ 開始–終了時 ＋ 予定名")
                            .font(.caption).foregroundStyle(HourTheme.muted)
                    }.listRowBackground(HourTheme.white)
                    if !quickText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Section("保存する予定") {
                            switch quickResult {
                            case .success(let event):
                                Text(event.title).font(.headline)
                                Text(event.start.formatted(date: .abbreviated, time: .shortened) + "–" +
                                     event.end.formatted(date: .omitted, time: .shortened))
                                Button("詳細入力で調整") { useDetails(event) }
                            case .failure(let error):
                                Text(error.localizedDescription).foregroundStyle(HourTheme.rust)
                            }
                        }.listRowBackground(HourTheme.white)
                    }
                } else {
                    Section("予定") {
                        TextField("予定名", text: $title).accessibilityIdentifier("eventTitle")
                        DatePicker("開始", selection: $start)
                        DatePicker("終了", selection: $end)
                        if end <= start { Text("終了は開始より後にしてください。").foregroundStyle(HourTheme.rust) }
                    }.listRowBackground(HourTheme.white)
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(HourTheme.rust) }.listRowBackground(HourTheme.white)
                }
                Section {
                    Button("保存", action: save).buttonStyle(HourPrimaryButton())
                        .disabled(!canSave).opacity(canSave ? 1 : 0.5)
                        .accessibilityIdentifier("saveEvent")
                        .listRowInsets(EdgeInsets())
                }.listRowBackground(Color.clear)
                Section {
                    Text("予定はこの端末内に保存されます。")
                        .font(.caption).foregroundStyle(HourTheme.muted)
                }.listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden).background(HourTheme.paper)
            .foregroundStyle(HourTheme.ink)
            .navigationTitle(original == nil ? "予定を追加" : "予定を編集").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
            }
            .onChange(of: quickText) { _, _ in parsingNow = Date(); errorMessage = nil }
            .onChange(of: mode) { old, new in
                if old == .quick, new == .details, case .success(let event) = quickResult {
                    title = event.title; start = event.start; end = event.end
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func useDetails(_ event: HourEvent) {
        title = event.title; start = event.start; end = event.end
        mode = .details
    }

    private func save() {
        do {
            // Save exactly the dates shown in the preview, even if midnight passed.
            let event: HourEvent
            if mode == .quick {
                event = try quickResult.get()
            } else {
                event = try HourEvent(id: original?.id ?? UUID(), title: title, start: start, end: end).validated()
            }
            try store.saveEvent(event, editing: original != nil)
            onSave(event)
            dismiss()
        } catch {
            errorMessage = "保存できませんでした。\(error.localizedDescription)"
        }
    }
}
