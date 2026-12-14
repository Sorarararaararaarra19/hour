import SwiftUI
import PhotosUI
import UIKit

struct MemoryEditorView: View {
    @Environment(\.hourPalette) private var theme
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var note: String
    @State private var selection: PhotosPickerItem?
    @State private var replacement: Data?
    @State private var removed = false
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var confirmingDelete = false
    private let original: MemoryEntry?

    init(entry: MemoryEntry? = nil) {
        original = entry
        _date = State(initialValue: entry?.date ?? Date())
        _note = State(initialValue: entry?.note ?? "")
    }

    private var hasPhoto: Bool { replacement != nil || !removed && original?.photoFilename != nil }
    private var canSave: Bool {
        !loading && note.count <= 5000 && (!note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || hasPhoto)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("出来事の日付") { DatePicker("日付", selection: $date, displayedComponents: .date) }
                    .listRowBackground(theme.white)
                Section("写真") {
                    if let replacement, let image = UIImage(data: replacement) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 260).accessibilityLabel("選択した写真")
                    } else if !removed, let original, original.photoFilename != nil {
                        LocalPhoto(url: store.photoURL(for: original)).frame(maxHeight: 260)
                    }
                    PhotosPicker(selection: $selection, matching: .images) {
                        Label(hasPhoto ? "写真を選び直す" : "写真を選ぶ", systemImage: "photo")
                    }.disabled(loading)
                    if loading { ProgressView("写真を読み込んでいます…") }
                    if hasPhoto {
                        Button("写真を外す") { replacement = nil; removed = true; selection = nil; errorMessage = nil }
                    }
                    Text("写真はこのアプリ内にコピーして保存します。")
                        .font(.caption).foregroundStyle(theme.muted)
                }.listRowBackground(theme.white)
                Section("メモ") {
                    TextEditor(text: $note).frame(minHeight: 150).accessibilityIdentifier("memoryNoteInput")
                    Text("\(note.count) / 5000文字").font(.caption)
                        .foregroundStyle(note.count > 5000 ? theme.rust : theme.muted)
                }.listRowBackground(theme.white)
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(theme.rust) }.listRowBackground(theme.white)
                }
                Section {
                    Button("保存", action: save).buttonStyle(HourPrimaryButton())
                        .disabled(!canSave).opacity(canSave ? 1 : 0.5)
                        .accessibilityIdentifier("saveMemory").listRowInsets(EdgeInsets())
                }.listRowBackground(Color.clear)
                if original != nil {
                    Section {
                        Button("記録を削除", role: .destructive) { confirmingDelete = true }
                            .disabled(loading || store.loadError != nil)
                    }
                }
            }
            .scrollContentBackground(.hidden).background(theme.paper).foregroundStyle(theme.ink)
            .navigationTitle(original == nil ? "記録を追加" : "記録を編集").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } } }
            .task(id: selection) { await loadPhoto() }
            .interactiveDismissDisabled(loading)
            .scrollDismissesKeyboard(.interactively)
            .confirmationDialog("この記録を削除しますか？ 元に戻せません。", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("削除する", role: .destructive) {
                    do { if let original { try store.deleteMemory(original.id); dismiss() } }
                    catch { errorMessage = error.localizedDescription }
                }
                Button("キャンセル", role: .cancel) { }
            }
        }
    }

    @MainActor
    private func loadPhoto() async {
        guard let selection else { return }
        loading = true; errorMessage = nil
        defer { loading = false }
        do {
            guard let data = try await selection.loadTransferable(type: Data.self) else { throw LibraryError.invalidPhoto }
            let jpeg = try await Task.detached(priority: .userInitiated) { try PhotoProcessor.jpeg(from: data) }.value
            try Task.checkCancellation()
            replacement = jpeg; removed = false
        } catch is CancellationError { }
        catch { errorMessage = error.localizedDescription }
    }

    private func save() {
        do {
            let entry = MemoryEntry(id: original?.id ?? UUID(), date: date, note: note, photoFilename: original?.photoFilename)
            let change: PhotoChange = replacement.map { .replace($0) } ?? (removed ? .remove : .keep)
            try store.saveMemory(entry, photo: change, editing: original != nil)
            dismiss()
        } catch { errorMessage = "保存できませんでした。\(error.localizedDescription)" }
    }
}
