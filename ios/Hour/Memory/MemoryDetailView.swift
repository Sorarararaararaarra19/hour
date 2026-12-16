import SwiftUI

struct MemoryDetailView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: EventStore
    @State private var showingEditor = false
    @State private var zoomPhoto = false
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    let id: UUID
    private var entry: MemoryEntry? { store.library.memories.first { $0.id == id } }

    var body: some View {
        ScrollView {
            if let entry {
                VStack(alignment: .leading, spacing: 20) {
                    Text(entry.date.formatted(.dateTime.year().month().day().weekday()))
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if entry.photoFilename != nil {
                        LocalPhoto(url: store.photoURL(for: entry))
                            .frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 8))
                            .onTapGesture { zoomPhoto = true }
                            .accessibilityAddTraits(.isButton).accessibilityHint("タップして拡大")
                    }
                    Text(entry.note).lineSpacing(7).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("memoryNote")
                    Text(memberName.isEmpty ? "自分" : memberName).font(.caption).foregroundStyle(theme.muted)
                }
                .padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
            } else { Text("記録が見つかりません。").padding() }
        }
        .background(theme.paper).foregroundStyle(theme.ink)
        .navigationTitle("日記").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("編集") { showingEditor = true }.disabled(entry == nil || store.loadError != nil)
                    .accessibilityIdentifier("editMemory")
            }
        }
        .sheet(isPresented: $showingEditor) { if let entry { MemoryEditorView(entry: entry) } }
        .onChange(of: entry == nil) { _, missing in if missing { dismiss() } }
        .fullScreenCover(isPresented: $zoomPhoto) {
            NavigationStack {
                ScrollView([.horizontal, .vertical]) {
                    if let entry { LocalPhoto(url: store.photoURL(for: entry)).frame(minWidth: 300, minHeight: 300) }
                }.navigationTitle("写真").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { zoomPhoto = false } } }
            }
        }
    }
}
