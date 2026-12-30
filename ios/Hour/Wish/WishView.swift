import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct WishListView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @State private var showingEditor = false
    @State private var plannedWish: WishEntry?
    @State private var selectedTag: Int?
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""

    private var tags: [EventTag] { EventTag.decode(tagsJSON).filter { !$0.name.isEmpty } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GroupHeader().padding(.horizontal, 16)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                filterButton(nil)
                                ForEach(tags) { item in
                                    filterButton(item)
                                }
                            }
                        }
                        if let error = store.loadError { Text(error).foregroundStyle(theme.rust) }
                        if store.wishes.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("まだWishはありません。").font(typography.font(.headline))
                                Text("お店や行きたい場所、そのリンクを保存できます。")
                                    .font(typography.font(.subheadline)).foregroundStyle(theme.muted)
                                Button("最初のWishを追加") { showingEditor = true }
                                    .frame(minHeight: 44).disabled(store.loadError != nil)
                            }.padding(.vertical, 24).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        ForEach(store.wishes.filter { selectedTag == nil || $0.tag == selectedTag }) { wish in
                            wishCard(wish)
                        }
                        if !store.wishes.isEmpty, let selectedTag, !store.wishes.contains(where: { $0.tag == selectedTag }) {
                            Text("このタグのWishはありません。")
                                .font(typography.font(.subheadline)).foregroundStyle(theme.muted).padding(.vertical, 24)
                        }
                    }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
                        .frame(maxWidth: 700).frame(maxWidth: .infinity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HourAddButton(title: "Wishを追加", identifier: "addWish", enabled: store.loadError == nil) { showingEditor = true }
            }
            .background(theme.paper).foregroundStyle(theme.ink)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingEditor) { WishEditorView() }
            .sheet(item: $plannedWish) { wish in
                EventEditorView(selectedDay: Date(), draft: wish.eventDraft) { _ in }
            }
            .onChange(of: tags) { _, values in
                if let selectedTag, !values.contains(where: { $0.id == selectedTag }) { self.selectedTag = nil }
            }
        }
    }

    private func filterButton(_ tag: EventTag?) -> some View {
        let selected = selectedTag == tag?.id
        return Button { selectedTag = tag?.id } label: {
            Group {
                if let tag { HourTagLabel(tag: tag) }
                else { Text("すべて") }
            }
            .font(typography.font(.subheadline).weight(selected ? .semibold : .regular))
            .padding(.horizontal, 8).frame(minHeight: 44)
            .background(theme.paper).contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle().fill(selected ? theme.ink : .clear).frame(height: 2).allowsHitTesting(false)
            }
        }
        .buttonStyle(.plain).accessibilityLabel(tag.map { $0.label + "で絞り込む" } ?? "すべてのWish")
        .accessibilityIdentifier(tag.map { "wishFilter-\($0.id)" } ?? "wishFilter-all")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func wishCard(_ wish: WishEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink { WishDetailView(id: wish.id) } label: {
                VStack(alignment: .leading, spacing: 12) {
                    if wish.photoFilename != nil {
                        Color.clear.frame(height: 210)
                            .overlay { LocalPhoto(url: store.photoURL(for: wish), contentMode: .fill) }
                            .clipped().clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    if let tag = tags.first(where: { $0.id == wish.tag }) {
                        HourTagLabel(tag: tag).font(typography.font(.caption))
                    }
                    HStack(alignment: .firstTextBaseline) {
                        Text(wish.title).font(typography.font(.headline))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(theme.muted)
                    }
                    if !wish.place.isEmpty {
                        Label(wish.place, systemImage: "mappin").font(typography.font(.subheadline))
                            .foregroundStyle(theme.muted).lineLimit(2)
                    }
                    if !wish.note.isEmpty {
                        Text(wish.note).font(typography.font(.subheadline)).lineLimit(2)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("wishRow-" + wish.id.uuidString)
            HStack {
                if let host = HourLink.url(wish.link)?.host {
                    Text(host).font(typography.font(.caption))
                        .lineLimit(1).foregroundStyle(theme.muted)
                }
                Spacer(minLength: 8)
                Button { plannedWish = wish } label: {
                    Label("予定を立てる", systemImage: "calendar")
                        .font(typography.font(.subheadline)).frame(minHeight: 44)
                }.disabled(store.loadError != nil)
                    .accessibilityIdentifier("planWish-" + wish.id.uuidString)
            }.padding(.top, 4)
        }
        .padding(.vertical, 8).padding(.bottom, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 0.5) }
    }

}

struct WishDetailView: View {
    @Environment(\.hourTypography) private var typography
    @EnvironmentObject private var store: EventStore
    @Environment(\.hourPalette) private var theme
    @Environment(\.openURL) private var openURL
    @State private var editing = false
    @State private var planning = false
    @State private var showingMaps = false
    @State private var selectedEvent: HourEvent?
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    let id: UUID

    private var wish: WishEntry? { store.wishes.first { $0.id == id } }

    var body: some View {
        Group {
            if let wish {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if wish.photoFilename != nil {
                            LocalPhoto(url: store.photoURL(for: wish)).frame(maxHeight: 260).clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        Text(wish.title).font(typography.font(.title2).weight(.semibold))
                        if let tag = EventTag.decode(tagsJSON).first(where: { $0.id == wish.tag }), !tag.label.isEmpty {
                            HourTagLabel(tag: tag).accessibilityIdentifier("wishDetailTag")
                        }
                        if !wish.note.isEmpty { Text(wish.note).textSelection(.enabled) }
                        if let url = HourLink.url(wish.link) { Link("元のリンクを開く", destination: url) }
                        if !wish.place.isEmpty {
                            Label(wish.place, systemImage: "mappin.and.ellipse")
                            if let address = wish.mapPlace?.address { Text(address).font(.caption).foregroundStyle(theme.muted) }
                            Button("地図で開く") { showingMaps = true }
                        }
                        Button("予定を立てる") { planning = true }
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
        .toolbar(.hidden, for: .tabBar)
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
            HourPage {
                TextField("タイトル", text: $draft.title).font(typography.font(.title2).weight(.semibold))
                    .frame(minHeight: 52).accessibilityIdentifier("wishTitle")
                HourRule()
                HourTagPicker(selection: Binding(get: { draft.tag ?? -1 }, set: {
                    draft.tag = $0 < 0 ? nil : $0; draft.category = ""
                }), identifier: "wishTag")
                HourRule()
                HStack(spacing: 10) {
                    Image(systemName: "link").frame(width: 22).foregroundStyle(theme.muted)
                    TextField("リンクを貼り付け", text: $draft.link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .frame(minHeight: 44).accessibilityIdentifier("wishLink")
                }
                HourRule()
                HourPlaceField(name: $draft.place, location: $draft.mapPlace, fieldIdentifier: "wishPlace",
                               searchIdentifier: "searchWishPlace") { search = true }
                HourRule()
                Label("メモ", systemImage: "text.alignleft").foregroundStyle(theme.muted)
                MemoryNoteInput(text: $draft.note, focused: $noteFocused, textColor: UIColor(theme.ink), fontDesign: typography.id)
                    .frame(height: 110)
                HourRule()
                HStack(spacing: 16) {
                    if let preview { Image(uiImage: preview).resizable().scaledToFit().frame(width: 90, height: 90) }
                    else if !removed, draft.photoFilename != nil { LocalPhoto(url: store.photoURL(for: draft)).frame(width: 90, height: 90) }
                    VStack(alignment: .leading, spacing: 8) {
                        Button { noteFocused = false; pickingPhoto = true } label: { Label("写真を選ぶ", systemImage: "photo") }
                            .frame(minHeight: 44).disabled(loading)
                        if loading { ProgressView("写真を読み込んでいます…") }
                        if replacement != nil || !removed && draft.photoFilename != nil {
                            Button("写真を外す", role: .destructive) { cancelPhoto(); replacement = nil; preview = nil; removed = true }.frame(minHeight: 44)
                        }
                    }
                }
                if let error { Text(error).foregroundStyle(theme.rust) }
                if editing { HourRule(); Button("Wishを削除", role: .destructive) { confirmingDelete = true }.frame(minHeight: 44) }
            }
            .navigationTitle(editing ? "Wishを編集" : "Wishを追加").navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden).background(theme.paper).foregroundStyle(theme.ink)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { cancelPhoto(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save).buttonStyle(HourSaveButtonStyle()).disabled(loading || (try? draft.validated()) == nil || store.loadError != nil)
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
        }.hourAppearance()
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
