import SwiftUI

struct MemoryDetailView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: EventStore
    @State private var showingEditor = false
    @State private var zoomPhoto = false
    @State private var sourceEvent: HourEvent?
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    let id: UUID
    private var entry: MemoryEntry? { store.library.memories.first { $0.id == id } }
    private func relatedEvent(_ source: MemoryEventSource) -> HourEvent? {
        guard let original = store.events.first(where: { $0.id == source.eventID }) else { return nil }
        guard let start = source.occurrenceStart else { return original }
        return original.occurrence(starting: start, calendar: MonthCalendar.gregorian())
    }

    var body: some View {
        ScrollView {
            if let entry {
                VStack(alignment: .leading, spacing: 20) {
                    Text(HourDateText.date(entry.date, includeYear: true))
                        .font(typography.font(.title2).bold()).accessibilityAddTraits(.isHeader)
                    if let source = entry.eventSource {
                        Text(source.title).font(typography.font(.headline))
                        if let place = source.place, !place.isEmpty { Label(place, systemImage: "mappin.and.ellipse") }
                        if let event = relatedEvent(source) {
                            Button { sourceEvent = event } label: { Label("元の予定を見る", systemImage: "calendar") }
                                .frame(minHeight: 44).accessibilityIdentifier("memorySourceEvent")
                        }
                        if let wishID = source.wishID, store.wishes.contains(where: { $0.id == wishID }) {
                            NavigationLink { WishDetailView(id: wishID) } label: { Label("元のWishを見る", systemImage: "star") }
                                .frame(minHeight: 44)
                        }
                    }
                    if entry.photoFilename != nil {
                        LocalPhoto(url: store.photoURL(for: entry))
                            .frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 8))
                            .onTapGesture { zoomPhoto = true }
                            .accessibilityAddTraits(.isButton).accessibilityHint("タップして拡大")
                    }
                    Text(entry.note).lineSpacing(7).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("memoryNote")
                }
                .padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
            } else { Text("記録が見つかりません。").padding() }
        }
        .background(theme.paper).foregroundStyle(theme.ink)
        .navigationTitle("記録の詳細").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("編集") { showingEditor = true }.disabled(entry == nil || store.loadError != nil)
                    .accessibilityIdentifier("editMemory")
            }
        }
        .sheet(isPresented: $showingEditor) { if let entry { MemoryEditorView(entry: entry) } }
        .sheet(item: $sourceEvent) { event in EventDetailView(occurrence: event) { _ in } }
        .onChange(of: entry == nil) { _, missing in if missing { dismiss() } }
        .fullScreenCover(isPresented: $zoomPhoto) {
            if let entry { MemoryPhotoZoom(url: store.photoURL(for: entry)) }
        }
    }
}

struct MemoryPhotoZoom: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hourPalette) private var theme
    let url: URL?

    var body: some View {
        NavigationStack {
            LocalPhoto(url: url)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.paper)
                .navigationTitle("写真").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("閉じる") { dismiss() } }
                }
                .accessibilityIdentifier("memoryPhotoZoom")
        }
    }
}
