import SwiftUI

struct MemoryListView: View {
    var widgetRequest: WidgetRequest? = nil

    @Environment(\.hourPalette) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.hourTypography) private var typography
    @EnvironmentObject private var store: EventStore
    @AppStorage("hour.memoryLayout", store: HourPreferences.defaults) private var layout = "diary"
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    @State private var showingEditor = false
    @State private var dateFilter: Date?
    @State private var pickerDate = Date()
    @State private var showingDatePicker = false
    @State private var navigationPath: [UUID] = []
    @State private var enlargedPhoto: MemoryEntry?
    private var calendar: Calendar { MonthCalendar.gregorian() }
    private var visible: [MemoryEntry] {
        store.memories.filter { entry in
            guard let dateFilter else { return true }
            return calendar.startOfDay(for: entry.date) <= calendar.startOfDay(for: dateFilter)
        }
    }
    private var days: [Date] { Array(Set(visible.map { calendar.startOfDay(for: $0.date) })).sorted(by: >) }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            VStack(spacing: 0) {
                GroupHeader(addTitle: "記録を追加", addIdentifier: "addMemory", isAddEnabled: store.loadError == nil) { showingEditor = true }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        Button { pickerDate = dateFilter ?? Date(); showingDatePicker = true } label: {
                            HStack {
                                Text((dateFilter ?? Date()).formatted(.dateTime.year().month()))
                                Image(systemName: "chevron.down").font(.caption)
                            }.frame(minHeight: 32)
                        }
                            .buttonStyle(.bordered).accessibilityIdentifier("memoryDateFilter")
                        if let dateFilter {
                            Text(dateFilter.formatted(date: .abbreviated, time: .omitted) + " 以前")
                                .font(typography.font(.caption)).foregroundStyle(theme.muted)
                            Button("最新へ戻る") { self.dateFilter = nil }
                        }
                        if let error = store.loadError { Text(error).foregroundStyle(theme.rust) }
                        if visible.isEmpty { Text("記録はありません。").foregroundStyle(theme.muted) }
                        ForEach(Array(days.enumerated()), id: \.element) { index, day in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(day.formatted(.dateTime.month().day().weekday())).font(typography.font(.headline))
                                ForEach(visible.filter { calendar.isDate($0.date, inSameDayAs: day) }) { entry in
                                    memoryCard(entry, photoRight: index % 2 == 1)
                                }
                            }
                        }
                    }.padding(16).frame(maxWidth: 700).frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(theme.ink).background(theme.paper)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in MemoryDetailView(id: id) }
            .onChange(of: widgetRequest, initial: true) { _, request in
                guard let request, case .memory(let id) = request.route else { return }
                showingEditor = false
                showingDatePicker = false
                enlargedPhoto = nil
                dateFilter = nil
                if let id, store.memories.contains(where: { $0.id == id }) { navigationPath = [id] }
                else { navigationPath = [] }
            }
            .sheet(isPresented: $showingEditor) { MemoryEditorView(initialDate: dateFilter ?? Date()) }
            .sheet(isPresented: $showingDatePicker) {
                MemoryDatePicker(selection: $pickerDate, records: store.memories) { date in
                    dateFilter = date
                }
            }
            .fullScreenCover(item: $enlargedPhoto) { entry in
                MemoryPhotoZoom(url: store.photoURL(for: entry))
            }
        }
    }

    @ViewBuilder private func memoryCard(_ entry: MemoryEntry, photoRight: Bool) -> some View {
        if layout == "compact" {
            HStack(alignment: .top, spacing: 12) {
                if entry.photoFilename != nil { photo(entry).frame(width: 72, height: 72).clipped() }
                caption(entry, compact: true)
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.white, in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).stroke(theme.line) }
        } else if layout == "diary" || typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                if entry.photoFilename != nil { photo(entry) }
                caption(entry, compact: false).padding(.horizontal, 16).padding(.bottom, 16)
            }
            .background(theme.white, in: RoundedRectangle(cornerRadius: 16))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(theme.line.opacity(0.7)) }
        } else {
            HStack(alignment: .top, spacing: 16) {
                if !photoRight, entry.photoFilename != nil { photo(entry).frame(maxWidth: .infinity) }
                caption(entry, compact: false).frame(maxWidth: .infinity, alignment: .leading)
                if photoRight, entry.photoFilename != nil { photo(entry).frame(maxWidth: .infinity) }
            }
        }
    }
    private func photo(_ entry: MemoryEntry) -> some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay { LocalPhoto(url: store.photoURL(for: entry), contentMode: .fill) }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .gesture(LongPressGesture(minimumDuration: 0.5).exclusively(before: TapGesture())
                .onEnded { result in
                    switch result {
                    case .first: enlargedPhoto = entry
                    case .second: navigationPath.append(entry.id)
                    }
                })
            .accessibilityIdentifier("memoryListPhoto")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("長押しで拡大")
            .accessibilityAction { navigationPath.append(entry.id) }
            .accessibilityAction(named: Text("写真を拡大")) { enlargedPhoto = entry }
    }
    private func caption(_ entry: MemoryEntry, compact: Bool) -> some View {
        NavigationLink(value: entry.id) {
            VStack(alignment: .leading, spacing: 8) {
                Text(entry.date.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits)))
                    .font(typography.font(.caption)).foregroundStyle(theme.green)
                Text(entry.note.isEmpty ? "写真の記録" : entry.note)
                    .font(typography.font(.body)).lineLimit(compact ? 2 : nil).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(String((memberName.isEmpty ? "自分" : memberName).prefix(1)))
                        .padding(4).background(theme.wash, in: Circle()).accessibilityHidden(true)
                    Text(memberName.isEmpty ? "自分" : memberName)
                }
                .font(typography.font(.caption)).foregroundStyle(theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct MemoryDatePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Binding var selection: Date
    let onApply: (Date) -> Void
    @State private var month: Date
    private let calendar = MonthCalendar.gregorian()
    private let recordedDays: Set<Date>

    init(selection: Binding<Date>, records: [MemoryEntry], onApply: @escaping (Date) -> Void) {
        _selection = selection
        let calendar = MonthCalendar.gregorian()
        _month = State(initialValue: MonthCalendar.firstDay(of: selection.wrappedValue, calendar: calendar))
        recordedDays = Set(records.map { calendar.startOfDay(for: $0.date) })
        self.onApply = onApply
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    HStack {
                        Button { moveMonth(-1) } label: {
                            Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
                        }.accessibilityLabel("前の月")
                        Spacer()
                        Text(month.formatted(.dateTime.year().month())).font(typography.font(.headline))
                        Spacer()
                        Button { moveMonth(1) } label: {
                            Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
                        }.disabled(calendar.isDate(month, equalTo: Date(), toGranularity: .month))
                            .accessibilityLabel("次の月")
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                        ForEach(["日", "月", "火", "水", "木", "金", "土"], id: \.self) {
                            Text($0).font(typography.font(.caption)).lineLimit(1).minimumScaleFactor(0.5)
                        }
                        ForEach(MonthCalendar.days(in: month, calendar: calendar), id: \.self) { dateCell($0) }
                    }
                    Label("記録がある日", systemImage: "circle.fill")
                        .font(typography.font(.caption)).foregroundStyle(theme.green)
                }.padding(12)
            }
            .background(theme.paper).foregroundStyle(theme.ink)
            .navigationTitle("日付を選ぶ").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("表示") { onApply(selection); dismiss() }.accessibilityIdentifier("applyMemoryDate")
                }
            }
        }
    }

    private func dateCell(_ date: Date) -> some View {
        let recorded = recordedDays.contains(date)
        let selected = calendar.isDate(date, inSameDayAs: selection)
        let future = date > Date()
        let dimmed = future || !calendar.isDate(date, equalTo: month, toGranularity: .month)
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return Button { selection = date } label: {
            VStack(spacing: 3) {
                Text(verbatim: String(calendar.component(.day, from: date)))
                    .font(typography.font(.body)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                Circle().fill(recorded ? theme.green : .clear).frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(dimmed ? theme.muted : theme.ink)
            .background(selected ? theme.wash : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(date.formatted(.dateTime.year().month().day()))
        .accessibilityValue(recorded ? "記録あり" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("memoryDate-\(components.year!)-\(components.month!)-\(components.day!)")
    }

    private func moveMonth(_ offset: Int) {
        if let next = calendar.date(byAdding: .month, value: offset, to: month) { month = next }
    }
}
