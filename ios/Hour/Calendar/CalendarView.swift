import SwiftUI

struct CalendarView: View {
    var widgetRequest: WidgetRequest? = nil

    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @EnvironmentObject private var store: EventStore
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var dayNumberHeight: CGFloat = 28
    @ScaledMetric(relativeTo: .body) private var hourHeight: CGFloat = 60
    @ScaledMetric(relativeTo: .caption) private var bandHeight: CGFloat = 24
    @ScaledMetric(relativeTo: .caption2) private var scaledMonthBandHeight: CGFloat = 18
    @ScaledMetric(relativeTo: .caption2) private var scaledMonthMarkerHeight: CGFloat = 10
    @AppStorage("hour.holidayTheme", store: HourPreferences.defaults) private var holidayTheme = false
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestonesJSON = ""
    @State private var mode = "月"
    @State private var showingMonthPicker = false
    @State private var selectedDay = Date()
    @State private var displayedMonth = Date()
    @State private var newEventDraft: NewEventDraft?
    @State private var viewingEvent: HourEvent?
    @State private var today = Date()
    private var calendar: Calendar { MonthCalendar.gregorian() }
    private var monthBandHeight: CGFloat { min(scaledMonthBandHeight, 24) }
    private var monthMarkerHeight: CGFloat { min(scaledMonthMarkerHeight, 14) }
    private let weekdays = ["日", "月", "火", "水", "木", "金", "土"]

    private struct NewEventDraft: Identifiable {
        let day: Date
        var suggestedStart: Date? = nil
        var id: Date { suggestedStart ?? day }
    }

    var body: some View {
        VStack(spacing: 0) {
            GroupHeader(addTitle: "予定を追加", addIdentifier: "addEvent", isAddEnabled: store.loadError == nil) {
                newEventDraft = NewEventDraft(day: selectedDay)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Picker("表示期間", selection: $mode) {
                            ForEach(["日", "週", "月"], id: \.self) { Text($0) }
                        }.pickerStyle(.segmented).frame(maxWidth: .infinity).accessibilityIdentifier("calendarMode")
                        Spacer()
                        Button("今日") { selectedDay = Date(); displayedMonth = selectedDay; today = selectedDay }
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    if mode == "月" { monthPanel }
                    else { timePanel }
                    agenda
                    if let error = store.loadError {
                        Text(error).font(typography.font(.subheadline)).foregroundStyle(theme.rust)
                            .accessibilityIdentifier("storageError")
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 20)
                .frame(maxWidth: 700)
                .frame(maxWidth: .infinity)
            }
        }
        .background(theme.paper)
        .foregroundStyle(theme.ink)
        .sheet(item: $newEventDraft) { draft in
            EventEditorView(selectedDay: draft.day, suggestedStart: draft.suggestedStart) { event in
                selectedDay = event.start
                displayedMonth = event.start
            }
        }
        .sheet(item: $viewingEvent) { event in
            EventDetailView(occurrence: event) { saved in
                if !saved.occurs(on: selectedDay, calendar: calendar) {
                    selectedDay = saved.start
                    displayedMonth = saved.start
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { today = Date() } }
        .onChange(of: mode) { _, _ in displayedMonth = selectedDay }
        .onChange(of: widgetRequest, initial: true) { _, request in
            guard let request else { return }
            switch request.route {
            case .calendar(let date):
                selectedDay = date ?? Date()
                displayedMonth = selectedDay
                viewingEvent = nil
            case .event(let id, let start):
                selectedDay = start
                displayedMonth = start
                viewingEvent = store.events.first { $0.id == id }?.occurrence(starting: start, calendar: calendar)
            case .memory:
                return
            }
            showingMonthPicker = false
            newEventDraft = nil
        }
        .sheet(isPresented: $showingMonthPicker) {
            MonthJumpView(selected: selectedDay) { date in selectedDay = date; displayedMonth = date }
        }
    }

    private var monthPanel: some View {
        VStack(spacing: 0) {
            HStack {
                Button { moveMonth(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .accessibilityLabel("前の月")
                Spacer()
                Button { showingMonthPicker = true } label: {
                    Text(verbatim: "\(calendar.component(.year, from: displayedMonth))年\(calendar.component(.month, from: displayedMonth))月")
                    .font(typography.font(.headline)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.5).layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                }.buttonStyle(.plain).accessibilityLabel("年月を選ぶ")
                Spacer()
                Button { moveMonth(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    .accessibilityLabel("次の月")
            }
            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { index, day in
                    Text(day).font(typography.font(.caption)).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .foregroundStyle(index == 0 ? theme.rust : index == 6 ? theme.blue : theme.muted)
                }
            }.background(theme.paper)
            let dates = MonthCalendar.days(in: displayedMonth, calendar: calendar)
            ForEach(Array(stride(from: 0, to: dates.count, by: 7)), id: \.self) { first in
                monthWeek(Array(dates[first..<(first + 7)]))
            }
        }
        .background(theme.white)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(theme.line) }
    }

    private func monthWeek(_ days: [Date]) -> some View {
        let entries = days.map { store.events(on: $0, calendar: calendar) }
        let allBands = MonthCalendar.eventBands(days: days, entries: entries, calendar: calendar)
        let bands = allBands.filter { $0.lane == 0 }
        return HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element) { column, day in
                let dots = entries[column].filter { !MonthCalendar.isMultiDay($0, calendar: calendar) }
                let overflow = allBands.filter { $0.lane > 0 && ($0.firstColumn...$0.lastColumn).contains(column) }.count
                dayCell(day, eventCount: entries[column].count, dots: dots, overflow: overflow, hasBand: !bands.isEmpty)
            }
        }
        .overlay(alignment: .top) {
            eventBands(bands, identifier: "monthEventBand", laneHeight: monthBandHeight, isMonth: true)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.top, dayNumberHeight)
        }
    }

    private func dayCell(_ day: Date, eventCount: Int, dots: [HourEvent], overflow: Int, hasBand: Bool) -> some View {
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let inMonth = calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
        let hasMilestone = !milestones(on: day).isEmpty
        let dotLimit = overflow > 0 ? (hasMilestone ? 1 : 2) : 3
        let cellHeight = max(56, dayNumberHeight + monthMarkerHeight + monthBandHeight)
        return Button {
            selectedDay = day
            if !inMonth { displayedMonth = day }
        } label: {
            VStack(spacing: 0) {
                // Use the full column width: a fixed 28pt badge truncates
                // two-digit dates when Dynamic Type increases the body font.
                Text(verbatim: "\(calendar.component(.day, from: day))")
                    .font(typography.font(.body)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.35)
                    .frame(maxWidth: .infinity)
                    .frame(height: dayNumberHeight)
                    .foregroundStyle(isSelected ? theme.buttonText : dayColor(day))
                    .background(isSelected ? theme.green : .clear, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(alignment: .bottom) {
                        if isToday && !isSelected { Capsule().fill(theme.green).frame(width: 12, height: 2) }
                    }
                    .padding(.horizontal, 2)
                HStack(spacing: 3) {
                    ForEach(0..<min(dots.count, dotLimit), id: \.self) { index in
                        Circle().fill(eventColor(dots[index])).frame(width: 6, height: 6)
                    }
                    if hasMilestone {
                        Image(systemName: "heart").resizable().scaledToFit()
                            .frame(width: monthMarkerHeight, height: monthMarkerHeight)
                            .foregroundStyle(theme.green)
                    }
                    if overflow > 0 {
                        Text(verbatim: overflow > 99 ? "+99+" : "+\(overflow)")
                            .font(typography.font(.caption2).weight(.semibold))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                            .foregroundStyle(theme.muted)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    }
                }
                .frame(height: monthMarkerHeight)
                .padding(.horizontal, 2)
                .padding(.top, hasBand ? monthBandHeight : 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: cellHeight, alignment: .top)
            .opacity(inMonth ? 1 : 0.45)
            .background(inMonth ? theme.white : theme.paper)
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 0.5) }
            .overlay(alignment: .trailing) { Rectangle().fill(theme.line).frame(width: 0.5) }

            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("day-\(calendar.component(.year, from: day))-\(calendar.component(.month, from: day))-\(calendar.component(.day, from: day))")
        .accessibilityLabel("\(day.formatted(.dateTime.year().month().day().weekday())), 予定\(eventCount)件")
        .accessibilityValue(overflow > 0 ? "帯に収まらない連日予定\(overflow)件" : "")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func eventBands(
        _ bands: [MonthCalendar.EventBand],
        identifier: String,
        laneHeight: CGFloat,
        isMonth: Bool = false
    ) -> some View {
        if let lastLane = bands.map(\.lane).max() {
            GeometryReader { geometry in
                let columnWidth = geometry.size.width / 7
                ForEach(Array(bands.enumerated()), id: \.offset) { _, band in
                    Button { viewingEvent = band.event } label: {
                        HStack(spacing: 3) {
                            if band.continuesBefore { Image(systemName: "chevron.left").accessibilityHidden(true) }
                            Text(band.event.title).lineLimit(1).minimumScaleFactor(0.65)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if band.continuesAfter { Image(systemName: "chevron.right").accessibilityHidden(true) }
                        }
                        .font(typography.font(.caption2).weight(.semibold))
                        .foregroundStyle(theme.ink)
                        .padding(.horizontal, 4)
                        .frame(maxHeight: .infinity)
                        .background(eventColor(band.event).opacity(isMonth ? 0.16 : 0.18),
                                    in: RoundedRectangle(cornerRadius: 4))
                        .overlay(alignment: .top) {
                            if !isMonth {
                                Rectangle().fill(eventColor(band.event)).frame(height: 2)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .frame(width: max(0, CGFloat(band.lastColumn - band.firstColumn + 1) * columnWidth - 4),
                           height: laneHeight - 2)
                    .offset(x: CGFloat(band.firstColumn) * columnWidth + 2, y: CGFloat(band.lane) * laneHeight + 1)
                    .accessibilityIdentifier(identifier)
                    .accessibilityLabel(band.event.title)
                    .accessibilityValue(band.event.dateCaption(calendar: calendar))
                }
            }
            .frame(height: laneHeight * CGFloat(lastLane + 1))
        }
    }

    private var agenda: some View {
        let entries = store.events(on: selectedDay, calendar: calendar)
        return VStack(alignment: .leading, spacing: 12) {
            Text(selectedDay.formatted(.dateTime.month(.defaultDigits).day().weekday(.abbreviated)))
                .font(typography.font(.headline)).accessibilityAddTraits(.isHeader)
            ForEach(milestones(on: selectedDay)) { item in
                Text(item.caption(on: selectedDay, calendar: calendar)).foregroundStyle(theme.green)
            }
            if entries.isEmpty {
                Text("予定はありません。").font(typography.font(.subheadline)).foregroundStyle(theme.muted)
                    .padding(.vertical, 8)
            }
            ForEach(entries) { event in
                Button { viewingEvent = event } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    RoundedRectangle(cornerRadius: 2).fill(eventColor(event)).frame(width: 3, height: 42)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title).font(typography.font(.body).weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                        Text(event.allDay == true ? "終日" : event.start.formatted(date: .omitted, time: .shortened) + "–" +
                             event.end.formatted(date: calendar.isDate(event.start, inSameDayAs: event.end) ? .omitted : .abbreviated, time: .shortened))
                            .font(typography.font(.caption)).foregroundStyle(theme.muted)
                        if let tag = event.tag, let item = EventTag.decode(tagsJSON).first(where: { $0.id == tag }), !item.label.isEmpty {
                            Text(item.label).font(typography.font(.caption)).foregroundStyle(item.color)
                        }
                        if let place = event.place, !place.isEmpty { Label(place, systemImage: "mappin").font(typography.font(.caption)) }
                        if let note = event.note, !note.isEmpty { Text(note).font(typography.font(.subheadline)).foregroundStyle(theme.muted) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(typography.font(.caption)).foregroundStyle(theme.muted)
                }.padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 1) }
                }.buttonStyle(.plain).disabled(store.loadError != nil)
                    .accessibilityHint("タップして予定の詳細を表示")
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(theme.line.opacity(0.8)) }
    }

    private func moveMonth(_ offset: Int) {
        let first = MonthCalendar.firstDay(of: displayedMonth, calendar: calendar)
        guard let next = calendar.date(byAdding: .month, value: offset, to: first) else { return }
        displayedMonth = next
        selectedDay = next
    }

    private func eventColor(_ event: HourEvent) -> Color {
        EventTag.decode(tagsJSON).first(where: { $0.id == event.tag })?.color ?? theme.member
    }
    private func milestones(on date: Date) -> [Milestone] {
        Milestone.decode(milestonesJSON).filter { $0.occurs(on: date, calendar: calendar) }
    }
    private func dayColor(_ date: Date) -> Color {
        let day = calendar.component(.weekday, from: date)
        let holiday = MonthCalendar.isJapaneseHoliday(date, calendar: calendar)
        if day == 1 || day == 7 || holiday {
            if holidayTheme { return theme.green }
            return day == 7 && !holiday ? theme.blue : theme.rust
        }
        return theme.ink
    }
    private var timelineDays: [Date] {
        let first = calendar.startOfDay(for: selectedDay)
        let offset = (calendar.component(.weekday, from: first) + 5) % 7
        let start = mode == "週" ? calendar.date(byAdding: .day, value: -offset, to: first)! : first
        return (0..<(mode == "週" ? 7 : 1)).map { calendar.date(byAdding: .day, value: $0, to: start)! }
    }
    private var timePanel: some View {
        let days = timelineDays
        let entries = days.map { store.events(on: $0, calendar: calendar) }
        let weekly = mode == "週"
        let width: CGFloat = weekly ? 140 : 280
        let bands = weekly ? MonthCalendar.eventBands(days: days, entries: entries, calendar: calendar) : []
        let allDayEntries = entries.map { rows in
            rows.filter { $0.allDay == true && (!weekly || !MonthCalendar.isMultiDay($0, calendar: calendar)) }
        }
        let dayMilestones = days.map { milestones(on: $0) }
        let allDayRowCount = days.indices.map { allDayEntries[$0].count + dayMilestones[$0].count }.max() ?? 0
        return VStack(spacing: 0) {
            HStack {
                Button { movePeriod(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("前の期間")
                Spacer()
                Button(selectedDay.formatted(.dateTime.year().month().day())) { showingMonthPicker = true }
                    .font(typography.font(.headline)).lineLimit(1).minimumScaleFactor(0.5)
                Spacer()
                Button { movePeriod(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("次の期間")
            }
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text("時刻").frame(width: 48).foregroundStyle(theme.muted)
                        ForEach(days, id: \.self) { day in
                            timelineHeading(day).frame(width: width)
                        }
                    }
                    if !bands.isEmpty {
                        eventBands(bands, identifier: "weekEventBand", laneHeight: bandHeight)
                            .frame(width: width * 7)
                            .padding(.leading, 48)
                    }
                    if allDayRowCount > 0 {
                        HStack(spacing: 0) {
                            ForEach(Array(days.enumerated()), id: \.element) { column, day in
                                timelineAllDay(day, entries: allDayEntries[column], milestones: dayMilestones[column])
                                    .frame(width: width, height: bandHeight * CGFloat(min(allDayRowCount, 3)))
                            }
                        }
                        .padding(.leading, 48)
                    }
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24) { hour in
                                Text("\(hour):00").font(typography.font(.caption))
                                    .frame(width: 48, height: hourHeight, alignment: .top)
                            }
                        }.foregroundStyle(theme.muted)
                        ForEach(Array(days.enumerated()), id: \.element) { column, day in
                            timelineColumn(day, entries: entries[column], width: width)
                        }
                    }
                }
            }
        }.background(theme.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).stroke(theme.line) }
    }
    private func timelineHeading(_ day: Date) -> some View {
        Button(day.formatted(.dateTime.month().day().weekday(.abbreviated))) { selectedDay = day }
            .font(typography.font(.subheadline).bold()).foregroundStyle(dayColor(day))
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.vertical, 3)
            .background(calendar.isDate(day, inSameDayAs: selectedDay) ? theme.wash : theme.paper)
            .overlay(alignment: .trailing) { Rectangle().fill(theme.line).frame(width: 0.5) }
    }

    private func timelineAllDay(_ day: Date, entries: [HourEvent], milestones: [Milestone]) -> some View {
        ScrollView {
            ForEach(milestones) { Text($0.caption(on: day, calendar: calendar)).font(typography.font(.caption2)) }
            ForEach(entries) { event in
                Button(event.title) { viewingEvent = event }.font(typography.font(.caption)).foregroundStyle(eventColor(event))
            }
        }
        .background(calendar.isDate(day, inSameDayAs: selectedDay) ? theme.wash : theme.paper)
        .overlay(alignment: .trailing) { Rectangle().fill(theme.line).frame(width: 0.5) }
    }

    private func timelineColumn(_ day: Date, entries: [HourEvent], width: CGFloat) -> some View {
        let timed = timelinePlacements(entries.filter { $0.allDay != true })
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<48) { slot in
                    Group {
                        if let start = MonthCalendar.timeSlot(slot, on: day, calendar: calendar) {
                            Button {
                                newEventDraft = NewEventDraft(day: day, suggestedStart: start)
                            } label: {
                                Color.clear.contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(store.loadError != nil)
                            .accessibilityLabel("\(start.formatted(date: .abbreviated, time: .shortened))から予定を追加")
                            .accessibilityIdentifier("timeSlot-\(calendar.component(.year, from: day))-\(calendar.component(.month, from: day))-\(calendar.component(.day, from: day))-\(slot)")
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: width, height: hourHeight / 2)
                    .overlay(alignment: .top) {
                        if slot.isMultiple(of: 2) { Rectangle().fill(theme.line).frame(height: 0.5).allowsHitTesting(false) }
                    }
                }
            }
            if let interval = calendar.dateInterval(of: .day, for: day) {
                ForEach(timed, id: \.event.id) { position in
                    let event = position.event
                    let start = MonthCalendar.timelineHour(event.start, in: interval, calendar: calendar)
                    let finish = MonthCalendar.timelineHour(event.end, in: interval, calendar: calendar)
                    Button { viewingEvent = event } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).font(typography.font(.caption).bold())
                            Text(event.start.formatted(date: .omitted, time: .shortened)).font(typography.font(.caption2))
                        }.padding(4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .background(eventColor(event).opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
                            .overlay(alignment: .leading) { Rectangle().fill(eventColor(event)).frame(width: 3) }
                    }.buttonStyle(.plain)
                        .frame(width: (width - 8) / CGFloat(position.count), height: max(28, CGFloat(finish - start) * hourHeight))
                        .offset(x: CGFloat(position.lane) * ((width - 8) / CGFloat(position.count)) + 4, y: CGFloat(start) * hourHeight)
                }
            }
        }
        .frame(width: width, height: 24 * hourHeight)
        .overlay(alignment: .trailing) { Rectangle().fill(theme.line).frame(width: 0.5).allowsHitTesting(false) }
    }
    private func movePeriod(_ offset: Int) {
        selectedDay = calendar.date(byAdding: .day, value: offset * (mode == "週" ? 7 : 1), to: selectedDay)!
        displayedMonth = selectedDay
    }
    private struct TimelinePosition {
        var event: HourEvent
        var lane: Int
        var count: Int
    }
    private func timelinePlacements(_ rows: [HourEvent]) -> [TimelinePosition] {
        var result: [TimelinePosition] = []
        var group: [TimelinePosition] = []
        var ends: [Date] = []
        for event in rows.sorted(by: { $0.start < $1.start }) {
            if let last = ends.max(), event.start >= last {
                result += group.map { TimelinePosition(event: $0.event, lane: $0.lane, count: ends.count) }
                group = []; ends = []
            }
            let lane = ends.firstIndex(where: { $0 <= event.start }) ?? ends.count
            if lane == ends.count { ends.append(event.end) } else { ends[lane] = event.end }
            group.append(TimelinePosition(event: event, lane: lane, count: 1))
        }
        result += group.map { TimelinePosition(event: $0.event, lane: $0.lane, count: ends.count) }
        return result
    }
}

struct MonthJumpView: View {
    @Environment(\.hourTypography) private var typography
    @Environment(\.dismiss) private var dismiss
    @State private var year: Int
    @State private var month: Int
    @State private var annual = false
    let onSelect: (Date) -> Void
    init(selected: Date, onSelect: @escaping (Date) -> Void) {
        let calendar = MonthCalendar.gregorian()
        _year = State(initialValue: calendar.component(.year, from: selected))
        _month = State(initialValue: calendar.component(.month, from: selected))
        self.onSelect = onSelect
    }
    var body: some View {
        NavigationStack {
            Form {
                Stepper("\(String(year))年", value: $year, in: 1000...9999)
                Picker("月", selection: $month) { ForEach(1...12, id: \.self) { Text("\($0)月").tag($0) } }
                Toggle("年間一覧", isOn: $annual)
                if annual {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        ForEach(1...12, id: \.self) { number in
                            Button { select(number) } label: { miniatureMonth(number) }.buttonStyle(.plain)
                        }
                    }
                }
                Button("移動") { select(month) }
            }.navigationTitle("年月を選ぶ").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } } }
        }
    }
    private func select(_ month: Int) {
        if let date = MonthCalendar.gregorian().date(from: DateComponents(year: year, month: month, day: 1)) {
            onSelect(date); dismiss()
        }
    }
    private func miniatureMonth(_ month: Int) -> some View {
        let calendar = MonthCalendar.gregorian()
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
        return VStack(spacing: 6) {
            Text("\(month)月").font(typography.font(.headline))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 3) {
                ForEach(MonthCalendar.days(in: first, calendar: calendar), id: \.self) { day in
                    Text(String(calendar.component(.day, from: day))).font(typography.font(.caption2)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.4)
                        .opacity(calendar.component(.month, from: day) == month ? 1 : 0.25)
                }
            }
        }.padding(.vertical, 8).accessibilityLabel("\(String(year))年\(month)月へ移動")
    }
}
