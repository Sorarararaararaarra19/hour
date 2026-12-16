import SwiftUI

struct MemoryListView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var store: EventStore
    @AppStorage("hour.memoryLayout", store: HourPreferences.defaults) private var layout = "alternate"
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    @State private var showingEditor = false
    @State private var dateFilter: Date?
    @State private var pickerDate = Date()
    @State private var showingDatePicker = false
    private var calendar: Calendar { MonthCalendar.gregorian() }
    private var visible: [MemoryEntry] {
        store.memories.filter { entry in
            guard let dateFilter else { return true }
            return calendar.startOfDay(for: entry.date) <= calendar.startOfDay(for: dateFilter)
        }
    }
    private var days: [Date] { Array(Set(visible.map { calendar.startOfDay(for: $0.date) })).sorted(by: >) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GroupHeader()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        Text("memory").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Button("日付を選ぶ") { pickerDate = dateFilter ?? Date(); showingDatePicker = true }
                            .buttonStyle(.bordered).accessibilityIdentifier("memoryDateFilter")
                        if let dateFilter {
                            Text(dateFilter.formatted(date: .abbreviated, time: .omitted) + " 以前")
                                .font(.caption).foregroundStyle(theme.muted)
                            Button("最新へ戻る") { self.dateFilter = nil }
                        }
                        if let error = store.loadError { Text(error).foregroundStyle(theme.rust) }
                        if visible.isEmpty { Text("記録はありません。").foregroundStyle(theme.muted) }
                        ForEach(Array(days.enumerated()), id: \.element) { index, day in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(day.formatted(.dateTime.month().day().weekday())).font(.headline)
                                ForEach(visible.filter { calendar.isDate($0.date, inSameDayAs: day) }) { entry in
                                    NavigationLink(value: entry.id) {
                                        memoryCard(entry, photoRight: index % 2 == 1)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }.padding(16).frame(maxWidth: 700).frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(theme.ink).background(theme.paper)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in MemoryDetailView(id: id) }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { showingEditor = true } label: { Label("記録を追加", systemImage: "plus") }
                    .buttonStyle(HourPrimaryButton()).disabled(store.loadError != nil)
                    .accessibilityIdentifier("addMemory")
                    .padding(.horizontal, 16).padding(.vertical, 10).background(theme.paper)
            }
            .sheet(isPresented: $showingEditor) { MemoryEditorView() }
            .sheet(isPresented: $showingDatePicker) {
                NavigationStack {
                    DatePicker("この日以前の記録", selection: $pickerDate, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical).padding()
                        .navigationTitle("日付を選ぶ").navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { showingDatePicker = false } }
                            ToolbarItem(placement: .confirmationAction) { Button("表示") { dateFilter = pickerDate; showingDatePicker = false } }
                        }
                }.presentationDetents([.large])
            }
        }
    }

    @ViewBuilder private func memoryCard(_ entry: MemoryEntry, photoRight: Bool) -> some View {
        if layout == "compact" {
            HStack(alignment: .top, spacing: 12) {
                if entry.photoFilename != nil { photo(entry).frame(width: 72, height: 72).clipped() }
                caption(entry, compact: true)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.white, in: RoundedRectangle(cornerRadius: 9))
                .overlay { RoundedRectangle(cornerRadius: 9).stroke(theme.line) }
        } else if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                if entry.photoFilename != nil { photo(entry) }
                caption(entry, compact: false)
            }
        } else {
            HStack(alignment: .top, spacing: 16) {
                if !photoRight, entry.photoFilename != nil { photo(entry).frame(maxWidth: .infinity) }
                caption(entry, compact: false).frame(maxWidth: .infinity, alignment: .leading)
                if photoRight, entry.photoFilename != nil { photo(entry).frame(maxWidth: .infinity) }
            }
        }
    }
    private func photo(_ entry: MemoryEntry) -> some View {
        LocalPhoto(url: store.photoURL(for: entry)).clipShape(RoundedRectangle(cornerRadius: 8))
    }
    private func caption(_ entry: MemoryEntry, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.note.isEmpty ? "写真の記録" : entry.note)
                .font(.body).lineLimit(compact ? 2 : nil).fixedSize(horizontal: false, vertical: true)
            Text(memberName.isEmpty ? "自分" : memberName).font(.caption).foregroundStyle(theme.muted)
        }
    }
}
