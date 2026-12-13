import SwiftUI

struct CalendarView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedDay = Date()
    @State private var displayedMonth = Date()
    @State private var showingEditor = false
    @State private var editingEvent: HourEvent?
    @State private var today = Date()
    private var calendar: Calendar { MonthCalendar.gregorian() }
    private let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    var body: some View {
        VStack(spacing: 0) {
            GroupHeader()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack {
                        Text("月").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 20).padding(.vertical, 8)
                            .background(HourTheme.white, in: RoundedRectangle(cornerRadius: 6))
                            .overlay { RoundedRectangle(cornerRadius: 6).stroke(HourTheme.line) }
                        Spacer()
                        Button("今日") { selectedDay = Date(); displayedMonth = selectedDay; today = selectedDay }
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    monthPanel
                    agenda
                    if let error = store.loadError {
                        Text(error).font(.subheadline).foregroundStyle(HourTheme.rust)
                            .accessibilityIdentifier("storageError")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 16)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
        }
        .background(HourTheme.paper)
        .foregroundStyle(HourTheme.ink)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button { showingEditor = true } label: { Label("予定を追加", systemImage: "plus") }
                .buttonStyle(HourPrimaryButton())
                .disabled(store.loadError != nil)
                .opacity(store.loadError == nil ? 1 : 0.5)
                .accessibilityIdentifier("addEvent")
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(HourTheme.paper)
        }
        .sheet(isPresented: $showingEditor) {
            EventEditorView(selectedDay: selectedDay) { event in
                selectedDay = event.start
                displayedMonth = event.start
            }
        }
        .sheet(item: $editingEvent) { event in
            EventEditorView(selectedDay: event.start, event: event) { saved in
                selectedDay = saved.start
                displayedMonth = saved.start
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { today = Date() } }
    }

    private var monthPanel: some View {
        VStack(spacing: 0) {
            HStack {
                Button { moveMonth(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .accessibilityLabel("前の月")
                Spacer()
                Text("\(calendar.component(.year, from: displayedMonth))/\(calendar.component(.month, from: displayedMonth))")
                    .font(.headline).monospacedDigit().accessibilityAddTraits(.isHeader)
                Spacer()
                Button { moveMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    .accessibilityLabel("次の月")
            }
            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { index, day in
                    Text(day).font(.caption).frame(maxWidth: .infinity).padding(.vertical, 8)
                        .foregroundStyle(index == 0 ? HourTheme.rust : index == 6 ? HourTheme.blue : HourTheme.muted)
                }
            }.background(HourTheme.paper)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(MonthCalendar.days(in: displayedMonth, calendar: calendar), id: \.self) { day in
                    dayCell(day)
                }
            }
        }
        .background(HourTheme.white)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(HourTheme.line) }
    }

    private func dayCell(_ day: Date) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let inMonth = calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
        let weekday = calendar.component(.weekday, from: day)
        let entries = store.events(on: day, calendar: calendar)
        return Button {
            selectedDay = day
            if !inMonth { displayedMonth = day }
        } label: {
            VStack(spacing: 5) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.body).monospacedDigit().frame(width: 28, height: 28)
                    .foregroundStyle(isToday ? HourTheme.white : weekday == 1 ? HourTheme.rust : weekday == 7 ? HourTheme.blue : HourTheme.ink)
                    .background(isToday ? HourTheme.green : .clear, in: Circle())
                HStack(spacing: 3) {
                    ForEach(0..<min(entries.count, 3), id: \.self) { _ in
                        Circle().fill(HourTheme.member).frame(width: 6, height: 6)
                    }
                }.frame(height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .opacity(inMonth ? 1 : 0.45)
            .background(isSelected ? HourTheme.wash : inMonth ? HourTheme.white : HourTheme.paper)
            .overlay(alignment: .top) { Rectangle().fill(HourTheme.line).frame(height: 0.5) }
            .overlay(alignment: .trailing) { Rectangle().fill(HourTheme.line).frame(width: 0.5) }
            .overlay { if isSelected { Rectangle().stroke(HourTheme.green, lineWidth: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("day-\(calendar.component(.year, from: day))-\(calendar.component(.month, from: day))-\(calendar.component(.day, from: day))")
        .accessibilityLabel("\(day.formatted(.dateTime.year().month().day().weekday())), 予定\(entries.count)件")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var agenda: some View {
        let entries = store.events(on: selectedDay, calendar: calendar)
        return VStack(alignment: .leading, spacing: 12) {
            Text(selectedDay.formatted(.dateTime.month(.defaultDigits).day().weekday(.abbreviated)))
                .font(.headline).accessibilityAddTraits(.isHeader)
            if entries.isEmpty {
                Text("予定はありません。").font(.subheadline).foregroundStyle(HourTheme.muted)
                    .padding(.vertical, 8)
            }
            ForEach(entries) { event in
                Button { editingEvent = event } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Circle().fill(HourTheme.member).frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Text(event.start.formatted(date: .omitted, time: .shortened) + "–" +
                             event.end.formatted(date: calendar.isDate(event.start, inSameDayAs: event.end) ? .omitted : .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(HourTheme.muted)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(HourTheme.muted)
                }.padding(.vertical, 12)
                    .overlay(alignment: .top) { Rectangle().fill(HourTheme.line).frame(height: 1) }
                }.buttonStyle(.plain).disabled(store.loadError != nil)
                    .accessibilityHint("タップして予定を編集")
            }
        }
    }

    private func moveMonth(_ offset: Int) {
        let first = MonthCalendar.firstDay(of: displayedMonth, calendar: calendar)
        guard let next = calendar.date(byAdding: .month, value: offset, to: first) else { return }
        displayedMonth = next
        selectedDay = next
    }
}
