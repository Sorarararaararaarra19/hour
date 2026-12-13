import SwiftUI

struct MemoryListView: View {
    @EnvironmentObject private var store: EventStore
    @State private var showingEditor = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GroupHeader()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        Text("memory").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        if let error = store.loadError {
                            Text(error).foregroundStyle(HourTheme.rust)
                        }
                        if store.memories.isEmpty {
                            Text("記録はありません。").foregroundStyle(HourTheme.muted)
                        }
                        ForEach(store.memories) { entry in
                            NavigationLink(value: entry.id) {
                                HStack(alignment: .center, spacing: 12) {
                                    if entry.photoFilename != nil {
                                        LocalPhoto(url: store.photoURL(for: entry))
                                            .frame(width: 88, height: 88).clipped()
                                            .background(HourTheme.wash, in: RoundedRectangle(cornerRadius: 6))
                                    }
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(entry.date.formatted(date: .abbreviated, time: .omitted)).font(.headline)
                                        Text(entry.note.isEmpty ? "写真の記録" : entry.note)
                                            .font(.subheadline).lineLimit(2).foregroundStyle(HourTheme.muted)
                                        Text("自分").font(.caption).foregroundStyle(HourTheme.muted)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption)
                                }
                                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                .background(HourTheme.white, in: RoundedRectangle(cornerRadius: 9))
                                .overlay { RoundedRectangle(cornerRadius: 9).stroke(HourTheme.line) }
                            }.buttonStyle(.plain)
                        }
                    }.padding(16).frame(maxWidth: 700).frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(HourTheme.ink).background(HourTheme.paper)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in MemoryDetailView(id: id) }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { showingEditor = true } label: { Label("記録を追加", systemImage: "plus") }
                    .buttonStyle(HourPrimaryButton()).disabled(store.loadError != nil)
                    .accessibilityIdentifier("addMemory")
                    .padding(.horizontal, 16).padding(.vertical, 10).background(HourTheme.paper)
            }
            .sheet(isPresented: $showingEditor) { MemoryEditorView() }
        }
    }
}
