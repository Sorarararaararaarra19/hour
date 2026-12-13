import SwiftUI

struct MemoryDetailView: View {
    @EnvironmentObject private var store: EventStore
    @State private var showingEditor = false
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
                    }
                    Text(entry.note).lineSpacing(7).frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("memoryNote")
                    Text("自分").font(.caption).foregroundStyle(HourTheme.muted)
                }
                .padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
            } else { Text("記録が見つかりません。").padding() }
        }
        .background(HourTheme.paper).foregroundStyle(HourTheme.ink)
        .navigationTitle("日記").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("編集") { showingEditor = true }.disabled(entry == nil || store.loadError != nil)
                    .accessibilityIdentifier("editMemory")
            }
        }
        .sheet(isPresented: $showingEditor) { if let entry { MemoryEditorView(entry: entry) } }
    }
}
