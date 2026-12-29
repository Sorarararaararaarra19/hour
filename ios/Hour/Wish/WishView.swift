import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct WishListView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @State private var showingEditor = false
    @State private var plannedWish: WishEntry?
    @State private var category = "すべて"

    private var categories: [String] {
        ["すべて"] + Set(store.wishes.map(\.category).filter { !$0.isEmpty && $0 != "すべて" }).sorted()
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GroupHeader(addTitle: "Wishを追加", addIdentifier: "addWish", isAddEnabled: store.loadError == nil) { showingEditor = true }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(categories, id: \.self) { value in
                                    Button { category = value } label: {
                                        Text(value).font(typography.font(.subheadline).weight(.medium))
                                            .padding(.horizontal, 18).frame(minHeight: 44)
                                            .foregroundStyle(category == value ? theme.buttonText : theme.ink)
                                            .background(category == value ? theme.green : theme.white, in: Capsule())
                                            .overlay { Capsule().stroke(category == value ? .clear : theme.line) }
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(category == value ? [.isSelected] : [])
                                }
                            }
                        }
                        if let error = store.loadError { Text(error).foregroundStyle(theme.rust) }
                        if store.wishes.isEmpty {
                            ContentUnavailableView {
                                Label("まだWishがありません", systemImage: "star")
                            } description: {
                                Text("行きたい場所やリンクを保存しましょう。")
                            } actions: {
                                Button("最初のWishを追加") { showingEditor = true }.buttonStyle(HourPrimaryButton())
                                    .disabled(store.loadError != nil)
                            }
                        }
                        ForEach(store.wishes.filter { category == "すべて" || $0.category == category }) { wish in
                            wishCard(wish)
                        }
                    }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
                        .frame(maxWidth: 700).frame(maxWidth: .infinity)
                }
            }
            .background(theme.paper).foregroundStyle(theme.ink)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingEditor) { WishEditorView() }
            .sheet(item: $plannedWish) { wish in
                EventEditorView(selectedDay: Date(), draft: wish.eventDraft) { _ in }
            }
            .onChange(of: categories) { _, values in if !values.contains(category) { category = "すべて" } }
        }
    }

    private func wishCard(_ wish: WishEntry) -> some View {
        let hasPhoto = wish.photoFilename != nil
        return VStack(spacing: 0) {
            NavigationLink { WishDetailView(id: wish.id) } label: {
                ZStack(alignment: .bottomLeading) {
                    if hasPhoto {
                        Color.clear.frame(height: 230)
                            .overlay { LocalPhoto(url: store.photoURL(for: wish), contentMode: .fill) }
                            .clipped()
                        LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                    } else {
                        theme.wash
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        if !wish.category.isEmpty {
                            Text(wish.category).font(typography.font(.caption).weight(.medium))
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .foregroundStyle(theme.ink).background(theme.white, in: Capsule())
                        }
                        HStack(alignment: .firstTextBaseline) {
                            Text(wish.title).font(typography.font(.headline))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        if !hasPhoto, !wish.note.isEmpty {
                            Text(wish.note).font(typography.font(.subheadline)).lineLimit(2)
                        }
                    }
                    .foregroundStyle(hasPhoto ? Color.white : theme.ink)
                    .padding(16)
                }
                .frame(minHeight: hasPhoto ? 230 : 100)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore).accessibilityLabel(wish.title)
            HStack {
                if let host = HourLink.url(wish.link)?.host {
                    Label(host, systemImage: "link").font(typography.font(.caption))
                        .lineLimit(1).foregroundStyle(theme.muted)
                }
                Spacer(minLength: 0)
                Button { plannedWish = wish } label: {
                    Label("予定を立てる", systemImage: "calendar")
                        .font(typography.font(.subheadline).weight(.semibold))
                        .frame(minHeight: 44)
                }
                .disabled(store.loadError != nil)
                .accessibilityIdentifier("planWish-" + wish.id.uuidString)
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
        }
        .background(theme.white, in: RoundedRectangle(cornerRadius: 16))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(theme.line.opacity(0.6)) }
    }
}

struct WishDetailView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.hourPalette) private var theme
    @Environment(\.openURL) private var openURL
    @State private var editing = false
    @State private var planning = false
    @State private var showingMaps = false
    @State private var selectedEvent: HourEvent?
    let id: UUID

    private var wish: WishEntry? { store.wishes.first { $0.id == id } }

    var body: some View {
        Group {
            if let wish {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if wish.photoFilename != nil {
                            LocalPhoto(url: store.photoURL(for: wish)).frame(maxHeight: 260).clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        Text(wish.title).font(.title2.bold())
                        if !wish.category.isEmpty { Label(wish.category, systemImage: "tag").foregroundStyle(theme.muted) }
                        if !wish.note.isEmpty { Text(wish.note).textSelection(.enabled) }
                        if let url = HourLink.url(wish.link) { Link("元のリンクを開く", destination: url) }
                        if !wish.place.isEmpty {
                            Label(wish.place, systemImage: "mappin.and.ellipse")
                            if let address = wish.mapPlace?.address { Text(address).font(.caption).foregroundStyle(theme.muted) }
                            Button("地図で開く") { showingMaps = true }
                        }
                        Button("この場所で予定を立てる") { planning = true }
                            .buttonStyle(HourPrimaryButton()).disabled(store.loadError != nil)
                            .accessibilityIdentifier("planWish")
                        Text("関連する予定").font(.headline)
                        let events = store.events.filter { $0.wishID == wish.id }.sorted { $0.start < $1.start }
                        if events.isEmpty { Text("まだ予定はありません。").foregroundStyle(theme.muted) }
                        ForEach(events) { event in
                            Button { selectedEvent = event } label: {
                                VStack(alignment: .leading) { Text(event.title); Text(event.dateCaption()).font(.caption) }
                            }.padding(.vertical, 6)
                        }
                    }.padding(16).frame(maxWidth: 700).frame(maxWidth: .infinity)
                }
                .sheet(isPresented: $editing) { WishEditorView(wish: wish) }
                .sheet(isPresented: $planning) {
                    EventEditorView(selectedDay: Date(), draft: wish.eventDraft) { _ in }
                }
                .sheet(item: $selectedEvent) { event in EventDetailView(occurrence: event) { _ in } }
                .confirmationDialog("地図で開く", isPresented: $showingMaps, titleVisibility: .visible) {
                    if let url = wish.eventDraft.appleMapsURL { Button("Appleマップ") { openURL(url) } }
                    if let url = wish.eventDraft.googleMapsURL { Button("Google マップ") { openURL(url) } }
                    Button("キャンセル", role: .cancel) { }
                }
            } else { ContentUnavailableView("Wishが見つかりません", systemImage: "heart") }
        }
        .background(theme.paper).foregroundStyle(theme.ink)
        .navigationTitle("Wishの詳細").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) {
            Button("編集") { editing = true }.disabled(wish == nil || store.loadError != nil)
        } }
    }
}

struct WishEditorView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @State private var draft: WishEntry
    @State private var search = false
    @State private var pickingPhoto = false
    @State private var replacement: Data?
    @State private var preview: UIImage?
    @State private var removed = false
    @State private var loading = false
    @State private var task: Task<Void, Never>?
    @State private var progress: Progress?
    @State private var requestID = UUID()
    @State private var error: String?
    @State private var confirmingDelete = false
    @State private var noteFocused = false
    private let editing: Bool

    init(wish: WishEntry? = nil) {
        _draft = State(initialValue: wish ?? WishEntry(title: ""))
        editing = wish != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("タイトル", text: $draft.title).accessibilityIdentifier("wishTitle")
                    TextField("カテゴリー", text: $draft.category).accessibilityIdentifier("wishCategory")
                    TextField("リンク（任意）", text: $draft.link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("wishLink")
                    Button { search = true } label: {
                        LabeledContent("場所", value: draft.place.isEmpty ? "場所を選ぶ" : draft.place)
                    }.accessibilityIdentifier("wishPlace")
                    if !draft.place.isEmpty {
                        Button("場所を外す") { draft.place = ""; draft.mapPlace = nil }
                    }
                }.listRowBackground(theme.white)
                Section("メモ") {
                    MemoryNoteInput(text: $draft.note, focused: $noteFocused, textColor: UIColor(theme.ink), fontDesign: typography.id)
                        .frame(height: 140)
                }.listRowBackground(theme.white)
                Section("写真") {
                    if let preview { Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: 220) }
                    else if !removed, draft.photoFilename != nil { LocalPhoto(url: store.photoURL(for: draft)).frame(maxHeight: 220) }
                    Button("写真を選ぶ") { noteFocused = false; pickingPhoto = true }.disabled(loading)
                    if loading { ProgressView("写真を読み込んでいます…") }
                    if replacement != nil || !removed && draft.photoFilename != nil {
                        Button("写真を外す") { cancelPhoto(); replacement = nil; preview = nil; removed = true }
                    }
                }.listRowBackground(theme.white)
                if let error { Text(error).foregroundStyle(theme.rust) }
                if editing { Button("Wishを削除", role: .destructive) { confirmingDelete = true } }
            }
            .navigationTitle(editing ? "Wishを編集" : "Wishを追加").navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden).background(theme.paper).foregroundStyle(theme.ink)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { cancelPhoto(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).disabled(loading || (try? draft.validated()) == nil || store.loadError != nil)
                        .accessibilityIdentifier("saveWish")
                }
            }
            .sheet(isPresented: $search) {
                EventPlaceSearchView(query: draft.place.isEmpty ? draft.title : draft.place) { name, place in
                    draft.place = name
                    draft.mapPlace = place
                }
            }
            .sheet(isPresented: $pickingPhoto) { MemoryPhotoPicker { receivePhoto($0) }.ignoresSafeArea() }
            .interactiveDismissDisabled(loading)
            .scrollDismissesKeyboard(.interactively)
            .onDisappear { cancelPhoto() }
            .confirmationDialog("このWishを削除しますか？", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("削除する", role: .destructive) {
                    do { try store.deleteWish(draft.id); dismiss() }
                    catch { self.error = error.localizedDescription }
                }
                Button("キャンセル", role: .cancel) { }
            }
        }
    }

    private func save() {
        do {
            let photo: PhotoChange = replacement.map { .replace($0) } ?? (removed ? .remove : .keep)
            try store.saveWish(draft, photo: photo, editing: editing)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    @MainActor private func receivePhoto(_ provider: NSItemProvider?) {
        pickingPhoto = false
        guard let provider else { return }
        cancelPhoto()
        let currentID = UUID()
        requestID = currentID
        loading = true
        task = Task { @MainActor in
            defer { if requestID == currentID { loading = false; task = nil; progress = nil } }
            do {
                let data: Data = try await withCheckedThrowingContinuation { continuation in
                    progress = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                        if let error { continuation.resume(throwing: error) }
                        else if let data { continuation.resume(returning: data) }
                        else { continuation.resume(throwing: LibraryError.invalidPhoto) }
                    }
                }
                try Task.checkCancellation()
                let jpeg = try await Task.detached(priority: .userInitiated) { try PhotoProcessor.jpeg(from: data) }.value
                try Task.checkCancellation()
                guard requestID == currentID else { return }
                replacement = jpeg
                preview = UIImage(data: jpeg)
                removed = false
            } catch is CancellationError { }
            catch { if requestID == currentID { self.error = error.localizedDescription } }
        }
    }

    private func cancelPhoto() {
        requestID = UUID()
        task?.cancel()
        progress?.cancel()
        task = nil
        progress = nil
        loading = false
    }
}
