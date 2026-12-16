import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

struct MemoryEditorView: View {
    @Environment(\.hourPalette) private var theme
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var note: String
    @State private var showingPhotoPicker = false
    @State private var photoLoadTask: Task<Void, Never>?
    @State private var photoLoadProgress: Progress?
    @State private var photoRequestID = UUID()
    @State private var noteFocused = false
    @ScaledMetric(relativeTo: .body) private var noteHeight: CGFloat = 150
    @AppStorage("hour.font", store: HourPreferences.defaults) private var fontDesign = "標準"
    @State private var replacement: Data?
    @State private var replacementPreview: UIImage?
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
                    if let image = replacementPreview {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 260).accessibilityLabel("選択した写真")
                    } else if !removed, let original, original.photoFilename != nil {
                        LocalPhoto(url: store.photoURL(for: original)).frame(maxHeight: 260)
                    }
                    Button {
                        noteFocused = false
                        showingPhotoPicker = true
                    } label: {
                        Label(hasPhoto ? "写真を選び直す" : "写真を選ぶ", systemImage: "photo")
                    }.disabled(loading).accessibilityIdentifier("chooseMemoryPhoto")
                    if loading { ProgressView("写真を読み込んでいます…") }
                    if hasPhoto {
                        Button("写真を外す") {
                            cancelPhotoLoad(); replacement = nil; replacementPreview = nil; removed = true; errorMessage = nil
                        }
                    }
                    Text("写真はこのアプリ内にコピーして保存します。")
                        .font(.caption).foregroundStyle(theme.muted)
                }.listRowBackground(theme.white)
                Section("メモ") {
                    MemoryNoteInput(text: $note, focused: $noteFocused,
                                    textColor: UIColor(theme.ink), fontDesign: fontDesign)
                        .frame(height: min(noteHeight, 260))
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
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("キャンセル") { cancelPhotoLoad(); dismiss() }
            } }
            .sheet(isPresented: $showingPhotoPicker) {
                MemoryPhotoPicker { provider in receivePhoto(provider) }
                    .ignoresSafeArea()
            }
            .onDisappear { cancelPhotoLoad() }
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
    private func receivePhoto(_ provider: NSItemProvider?) {
        showingPhotoPicker = false
        guard let provider else { return } // Cancelling keeps the saved/draft photo.
        cancelPhotoLoad()
        let requestID = UUID()
        photoRequestID = requestID
        loading = true; errorMessage = nil
        photoLoadTask = Task { @MainActor in
            defer {
                if photoRequestID == requestID { loading = false; photoLoadProgress = nil; photoLoadTask = nil }
            }
            do {
                let data: Data = try await withCheckedThrowingContinuation { continuation in
                    photoLoadProgress = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                        if let error { continuation.resume(throwing: error) }
                        else if let data { continuation.resume(returning: data) }
                        else { continuation.resume(throwing: LibraryError.invalidPhoto) }
                    }
                }
                try Task.checkCancellation()
                let jpeg = try await Task.detached(priority: .userInitiated) { try PhotoProcessor.jpeg(from: data) }.value
                try Task.checkCancellation()
                guard photoRequestID == requestID else { return }
                guard let preview = UIImage(data: jpeg) else { throw LibraryError.invalidPhoto }
                replacement = jpeg; replacementPreview = preview; removed = false
            } catch is CancellationError { }
            catch {
                if photoRequestID == requestID { errorMessage = error.localizedDescription }
            }
        }
    }

    private func cancelPhotoLoad() {
        photoRequestID = UUID()
        photoLoadTask?.cancel(); photoLoadProgress?.cancel()
        photoLoadTask = nil; photoLoadProgress = nil; loading = false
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

/// A fixed scrolling viewport avoids Form row-height changes while typing.
/// Do not reset UIKit text, selection or Japanese marked text on each SwiftUI update.
struct MemoryNoteInput: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    var textColor: UIColor
    var fontDesign: String

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.isScrollEnabled = true
        view.adjustsFontForContentSizeCategory = true
        view.allowsEditingTextAttributes = false
        view.accessibilityIdentifier = "memoryNoteInput"
        view.accessibilityLabel = "メモ"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        context.coordinator.view = view
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 0, height: 44))
        let done = UIBarButtonItem(title: "完了", style: .done, target: context.coordinator,
                                  action: #selector(Coordinator.finishEditing))
        done.accessibilityIdentifier = "finishMemoryNote"
        toolbar.items = [UIBarButtonItem(systemItem: .flexibleSpace), done]
        view.inputAccessoryView = toolbar
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        Self.synchronizeText(text, in: view)
        let design: UIFontDescriptor.SystemDesign = fontDesign == "丸ゴシック" ? .rounded : fontDesign == "明朝" ? .serif : fontDesign == "等幅" ? .monospaced : .default
        let base = UIFont.preferredFont(forTextStyle: .body)
        let font = UIFont(descriptor: base.fontDescriptor.withDesign(design) ?? base.fontDescriptor, size: 0)
        if view.markedTextRange == nil {
            if view.font != font { view.font = font }
            if view.textColor?.resolvedColor(with: view.traitCollection) != textColor.resolvedColor(with: view.traitCollection) {
                view.textColor = textColor
            }
        }
        if !focused, view.isFirstResponder { view.resignFirstResponder() }
    }

    static func synchronizeText(_ text: String, in view: UITextView) {
        guard view.markedTextRange == nil, view.text != text else { return }
        let range = view.selectedRange
        view.text = text
        let count = (text as NSString).length
        let location = min(range.location, count)
        view.selectedRange = NSRange(location: location, length: min(range.length, count - location))
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MemoryNoteInput
        weak var view: UITextView?
        init(_ parent: MemoryNoteInput) { self.parent = parent }
        @objc func finishEditing() { view?.resignFirstResponder() }
        func textViewDidChange(_ view: UITextView) {
            if parent.text != view.text { parent.text = view.text ?? "" }
        }
        func textViewDidBeginEditing(_ view: UITextView) {
            if !parent.focused { parent.focused = true }
        }
        func textViewDidEndEditing(_ view: UITextView) {
            textViewDidChange(view)
            if parent.focused { parent.focused = false }
        }
    }
}

/// Explicit presentation from the editor rather than PhotosPicker's implicit
/// presentation inside a Form row. Selection/cancel is delivered once.
private struct MemoryPhotoPicker: UIViewControllerRepresentable {
    let onResult: (NSItemProvider?) -> Void
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: PHPickerViewController, context: Context) { }
    func makeCoordinator() -> Coordinator { Coordinator(onResult) }
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onResult: (NSItemProvider?) -> Void
        private var completed = false
        init(_ onResult: @escaping (NSItemProvider?) -> Void) { self.onResult = onResult }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard !completed else { return }
            completed = true
            onResult(results.first?.itemProvider)
        }
    }
}
