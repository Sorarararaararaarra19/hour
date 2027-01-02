import SwiftUI

struct CalendarView: View {
    var widgetRequest: WidgetRequest? = nil
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @EnvironmentObject private var store: EventStore
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var dayNumberHeight: CGFloat = 28
    @ScaledMetric(relativeTo: .body) private var hourHeight: CGFloat = 60
    @ScaledMetric(relativeTo: .caption2) private var scaledMonthBandHeight: CGFloat = 18
    @AppStorage("hour.holidayTheme", store: HourPreferences.defaults) private var holidayTheme = false
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestonesJSON = ""
    @AppStorage("hour.firstWeekday", store: HourPreferences.defaults) private var firstWeekday = 2
    @State private var mode = "月"
    @State private var showingMonthPicker = false
    @State private var selectedDay = Date()
    @State private var displayedMonth = Date()
    @State private var newEventDraft: NewEventDraft?
    @State private var viewingEvent: HourEvent?
    @State private var today = Date()
    private var calendar: Calendar { MonthCalendar.gregorian(firstWeekday: firstWeekday) }
    private var monthBandHeight: CGFloat { min(scaledMonthBandHeight, 24) }
    private var weekdays: [String] { MonthCalendar.weekdayLabels(calendar: calendar) }
    private struct NewEventDraft: Identifiable {
        let day: Date
        var suggestedStart: Date? = nil
        var id: Date { suggestedStart ?? day }
    }
    var body: some View {
        VStack(spacing: 0) {
            heading.padding(.horizontal, 20).padding(.top, 6)
            periodControls.padding(.horizontal, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if mode == "月" { monthPanel; agenda }
                    else if mode == "週" { weekPanel }
                    else { dayPanel }
                    if let error = store.loadError {
                        Text(error).font(typography.font(.subheadline)).foregroundStyle(theme.rust).accessibilityIdentifier("storageError")
                    }
                }.padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 16)
                    .frame(maxWidth: 700).frame(maxWidth: .infinity)
            }
            HourAddButton(title: "予定を追加", identifier: "addEvent", enabled: store.loadError == nil) {
                newEventDraft = NewEventDraft(day: selectedDay)
            }
        }
        .background(theme.paper).foregroundStyle(theme.ink)
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { value in
            guard abs(value.translation.width) > 80, abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
            movePeriod(value.translation.width < 0 ? 1 : -1)
        })
        .sheet(item: $newEventDraft) { draft in
            EventEditorView(selectedDay: draft.day, suggestedStart: draft.suggestedStart) { event in
                selectedDay = event.start; displayedMonth = event.start
            }
        }
        .sheet(item: $viewingEvent) { event in
            EventDetailView(occurrence: event) { saved in
                if !saved.occurs(on: selectedDay, calendar: calendar) { selectedDay = saved.start; displayedMonth = saved.start }
            }
        }
        .sheet(isPresented: $showingMonthPicker) {
            MonthJumpView(selected: selectedDay) { date in selectedDay = date; displayedMonth = date }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { today = Date() } }
        .onChange(of: mode) { _, _ in displayedMonth = selectedDay }
        .onChange(of: widgetRequest, initial: true) { _, request in
            guard let request else { return }
            switch request.route {
            case .calendar(let date): selectedDay = date ?? Date(); displayedMonth = selectedDay; viewingEvent = nil
            case .event(let id, let start):
                selectedDay = start; displayedMonth = start
                viewingEvent = store.events.first { $0.id == id }?.occurrence(starting: start, calendar: calendar)
            case .memory: return
            }
            showingMonthPicker = false; newEventDraft = nil
        }
    }
    private var heading: some View {
        HStack(alignment: .top) {
            Button { showingMonthPicker = true } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "\(calendar.component(.year, from: selectedDay))年")
                        .font(typography.font(.subheadline)).foregroundStyle(theme.muted)
                    Text(periodTitle).font(typography.font(.title).weight(.semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("年月を選ぶ").accessibilityIdentifier("calendarPeriodTitle")
            GroupHeader().frame(width: 44)
        }
    }
    private var periodTitle: String {
        if mode == "月" { return "\(calendar.component(.month, from: displayedMonth))月" }
        if mode == "日" { return HourDateText.date(selectedDay, calendar: calendar) }
        let days = weekDays
        return HourDateText.week(from: days[0], through: days[6], calendar: calendar)
    }
    private var periodControls: some View {
        HStack(spacing: 8) {
            Button { movePeriod(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel(mode == "月" ? "前の月" : "前の期間")
            HStack(spacing: 8) {
                ForEach(["月", "週", "日"], id: \.self) { item in
                    Button { mode = item } label: {
                        Text(item).font(typography.font(.subheadline).weight(mode == item ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(mode == item ? theme.ink : theme.muted)
                            .background(theme.paper).contentShape(Rectangle())
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(mode == item ? theme.green : .clear).frame(height: 2).allowsHitTesting(false)
                            }
                    }.buttonStyle(.plain).accessibilityIdentifier("calendarMode-" + item)
                        .accessibilityAddTraits(mode == item ? [.isSelected] : [])
                }
            }.accessibilityElement(children: .contain).accessibilityIdentifier("calendarMode")
            Button { movePeriod(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .accessibilityLabel(mode == "月" ? "次の月" : "次の期間")
            Button("今日") { selectedDay = Date(); displayedMonth = selectedDay; today = selectedDay }
                .font(typography.font(.subheadline)).frame(minWidth: 44, minHeight: 44)
        }
    }
    private var monthPanel: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { index, day in
                    Text(day).font(typography.font(.caption)).frame(maxWidth: .infinity).padding(.vertical, 8)
                        .foregroundStyle(day == "日" ? theme.rust : day == "土" ? theme.blue : theme.muted)
                }
            }
            let dates = MonthCalendar.days(in: displayedMonth, calendar: calendar)
            ForEach(Array(stride(from: 0, to: dates.count, by: 7)), id: \.self) { first in
                monthWeek(Array(dates[first..<(first + 7)]))
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("monthGrid")
    }
    private func monthWeek(_ days: [Date]) -> some View {
        let entries = days.map { store.events(on: $0, calendar: calendar) }
        let bands = MonthCalendar.eventBands(days: days, entries: entries, calendar: calendar).filter { $0.lane < 2 }
        return HStack(spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element) { column, day in
                dayCell(day, entries: entries[column], bands: bands.filter { ($0.firstColumn...$0.lastColumn).contains(column) })
            }
        }
        .overlay(alignment: .top) {
            eventBands(bands, identifier: "monthEventBand", laneHeight: monthBandHeight, isMonth: true)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge).padding(.top, dayNumberHeight)
        }
    }
    private func dayCell(_ day: Date, entries: [HourEvent], bands: [MonthCalendar.EventBand]) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: selectedDay)
        let inMonth = calendar.isDate(day, equalTo: displayedMonth, toGranularity: .month)
        let available = (0..<2).filter { lane in !bands.contains { $0.lane == lane } }
        let singles = entries.filter { !MonthCalendar.isMultiDay($0, calendar: calendar) }
        let items = milestones(on: day)
        // Keep special days visible before single-day events where the band lanes allow it.
        let shownMilestones = Array(items.prefix(available.count))
        let shown = Array(singles.prefix(available.count - shownMilestones.count))
        let eventOverflow = max(0, entries.count - bands.count - shown.count)
        let milestoneOverflow = items.count - shownMilestones.count
        let overflow = eventOverflow + milestoneOverflow
        let milestoneSummary = items.map(\.title).joined(separator: "、")
        let overflowSummary = [
            eventOverflow > 0 ? "表示しきれない予定\(eventOverflow)件" : nil,
            milestoneOverflow > 0 ? "表示しきれない記念日・誕生日\(milestoneOverflow)件" : nil
        ].compactMap { $0 }.joined(separator: "、")
        // Both event lanes and the overflow line are reserved for EVERY cell.
        // Row height does not depend on event count, bands, or anniversaries.
        let height = dayNumberHeight + 2 * monthBandHeight + 14
        return Button {
            selectedDay = day
            if !inMonth { displayedMonth = day }
        } label: {
            VStack(spacing: 0) {
                Text(verbatim: String(calendar.component(.day, from: day)))
                    .font(typography.font(.subheadline).weight(selected ? .semibold : .regular)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.4).frame(maxWidth: .infinity).frame(height: dayNumberHeight)
                    .foregroundStyle(selected ? theme.buttonText : dayColor(day))
                    .background {
                        if selected { Circle().fill(theme.green).frame(maxWidth: dayNumberHeight, maxHeight: dayNumberHeight).aspectRatio(1, contentMode: .fit) }
                    }
                    .overlay(alignment: .bottom) {
                        if calendar.isDate(day, inSameDayAs: today), !selected { Rectangle().fill(theme.green).frame(width: 12, height: 2) }
                    }
                ForEach(0..<2) { lane in
                    Group {
                        if let index = available.firstIndex(of: lane), index < shownMilestones.count {
                            MilestoneLabel(title: shownMilestones[index].title)
                                .font(typography.font(.caption2)).lineLimit(1).minimumScaleFactor(0.6)
                                .foregroundStyle(theme.green)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 2)
                                .background(theme.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 3))
                        } else if let index = available.firstIndex(of: lane), index - shownMilestones.count < shown.count {
                            let event = shown[index - shownMilestones.count]
                            Text(event.title).font(typography.font(.caption2)).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 2)
                                .background(eventColor(event).opacity(0.2), in: RoundedRectangle(cornerRadius: 3))
                        } else { Color.clear }
                    }.frame(height: monthBandHeight - 2).padding(.vertical, 1).padding(.horizontal, 2)
                }
                HStack(spacing: 2) {
                    if overflow > 0 { Text("+\(overflow)件").font(.system(size: 9)).lineLimit(1).minimumScaleFactor(0.5) }
                }.foregroundStyle(theme.muted).frame(height: 14)
            }
            .frame(maxWidth: .infinity).frame(height: height, alignment: .top)
            .opacity(inMonth ? 1 : 0.45)
            .background(selected ? theme.wash.opacity(0.65) : theme.paper)
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 0.5) }
            .overlay(alignment: .trailing) { Rectangle().fill(theme.line.opacity(0.6)).frame(width: 0.5) }
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityIdentifier("day-\(calendar.component(.year, from: day))-\(calendar.component(.month, from: day))-\(calendar.component(.day, from: day))")
            .accessibilityLabel("\(HourDateText.date(day, includeYear: true, calendar: calendar)), 予定\(entries.count)件" + (items.isEmpty ? "" : "、記念日・誕生日：\(milestoneSummary)"))
            .accessibilityValue(overflowSummary)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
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
            HourRule()
            HStack {
                Text(HourDateText.date(selectedDay, calendar: calendar))
                    .font(typography.font(.headline)).accessibilityAddTraits(.isHeader)
                Spacer(); Text("\(entries.count)件").font(typography.font(.caption)).foregroundStyle(theme.muted)
            }.padding(.top, 6)
            ForEach(milestones(on: selectedDay)) { item in
                MilestoneLabel(title: item.caption(on: selectedDay, calendar: calendar))
                    .font(typography.font(.subheadline)).foregroundStyle(theme.green)
                    .accessibilityIdentifier("calendarMilestoneCaption")
            }
            if entries.isEmpty {
                if store.events.isEmpty, store.loadError == nil {
                    HourEmptyState(title: "予定はありません。", detail: "右下の＋から予定を追加できます。", identifier: "calendarEmptyState")
                } else {
                    Text("予定はありません。").font(typography.font(.subheadline)).foregroundStyle(theme.muted).padding(.vertical, 12)
                }
            }
            ForEach(entries) { event in eventRow(event); HourRule() }
        }
    }
    private func eventRow(_ event: HourEvent, compact: Bool = false) -> some View {
        Button { viewingEvent = event } label: {
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2).fill(eventColor(event)).frame(width: 3, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.allDay == true ? "終日" : HourTimeText.string(event.start))
                        .font(typography.font(.subheadline).weight(.medium)).monospacedDigit()
                    if event.allDay != true { Text(HourTimeText.string(event.end)).font(typography.font(.caption)).foregroundStyle(theme.muted) }
                }.frame(width: 54, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title).font(typography.font(.body).weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    if !compact, let place = event.place, !place.isEmpty { Text(place).font(typography.font(.caption)).foregroundStyle(theme.muted) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(store.loadError != nil).accessibilityHint("予定の詳細を表示")
            .accessibilityIdentifier("calendarEvent-" + event.id.uuidString + "-" + String(event.start.timeIntervalSince1970))
    }
    private var weekDays: [Date] {
        let first = calendar.startOfDay(for: selectedDay)
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let start = calendar.date(byAdding: .day, value: -offset, to: first)!
        return (0..<7).map { calendar.date(byAdding: .day, value: $0, to: start)! }
    }
    private var weekPanel: some View {
        VStack(spacing: 0) {
            ForEach(weekDays, id: \.self) { day in
                HStack(alignment: .top, spacing: 16) {
                    Button { selectedDay = day; mode = "日" } label: {
                        VStack(spacing: 3) {
                            Text(verbatim: String(calendar.component(.day, from: day)))
                                .font(typography.font(.title2).weight(.semibold)).monospacedDigit()
                                .foregroundStyle(calendar.isDate(day, inSameDayAs: selectedDay) ? theme.buttonText : dayColor(day))
                                .frame(minWidth: 38, minHeight: 38)
                                .background(calendar.isDate(day, inSameDayAs: selectedDay) ? theme.green : .clear, in: Circle())
                            Text(HourDateText.weekday(day, calendar: calendar)).font(typography.font(.caption)).foregroundStyle(theme.muted)
                        }.frame(width: 44).frame(minHeight: 56)
                    }.buttonStyle(.plain).accessibilityLabel(HourDateText.date(day, calendar: calendar) + "の日表示")
                        .accessibilityIdentifier("weekDay-\(calendar.component(.year, from: day))-\(calendar.component(.month, from: day))-\(calendar.component(.day, from: day))")
                    VStack(alignment: .leading, spacing: 2) {
                        let rows = store.events(on: day, calendar: calendar)
                        ForEach(milestones(on: day)) { item in
                            MilestoneLabel(title: item.caption(on: day, calendar: calendar))
                                .font(typography.font(.caption)).foregroundStyle(theme.green)
                                .accessibilityIdentifier("calendarMilestoneCaption")
                        }
                        if rows.isEmpty { Text("予定はありません。").font(typography.font(.subheadline)).foregroundStyle(theme.muted).padding(.vertical, 16) }
                        ForEach(rows) { eventRow($0, compact: true) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.vertical, 12)
                HourRule()
            }
        }.accessibilityElement(children: .contain).accessibilityIdentifier("weekAgenda")
    }
    private var dayPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                ForEach(weekDays, id: \.self) { day in
                    Button { selectedDay = day } label: {
                        VStack(spacing: 6) {
                            Text(HourDateText.weekday(day, calendar: calendar)).font(typography.font(.caption)).foregroundStyle(theme.muted)
                            Text(verbatim: String(calendar.component(.day, from: day))).font(typography.font(.subheadline)).monospacedDigit()
                                .frame(minWidth: 30, minHeight: 32)
                                .foregroundStyle(calendar.isDate(day, inSameDayAs: selectedDay) ? theme.buttonText : dayColor(day))
                                .background(calendar.isDate(day, inSameDayAs: selectedDay) ? theme.green : .clear, in: Circle())
                        }.frame(maxWidth: .infinity, minHeight: 60)
                    }.buttonStyle(.plain)
                }
            }
            ForEach(milestones(on: selectedDay)) { item in
                MilestoneLabel(title: item.caption(on: selectedDay, calendar: calendar))
                    .font(typography.font(.subheadline)).foregroundStyle(theme.green)
                    .accessibilityIdentifier("calendarMilestoneCaption")
            }
            let entries = store.events(on: selectedDay, calendar: calendar)
            let allDay = entries.filter { $0.allDay == true }
            if !allDay.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Text("終日").font(typography.font(.caption)).foregroundStyle(theme.muted).frame(width: 40).frame(minHeight: 36)
                    VStack(spacing: 4) {
                        ForEach(allDay) { event in
                            Button { viewingEvent = event } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(event.title).font(typography.font(.subheadline).weight(.semibold))
                                    if MonthCalendar.isMultiDay(event, calendar: calendar) { Text(event.dateCaption()).font(typography.font(.caption)) }
                                }.padding(10).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                                    .background(eventColor(event).opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
                            }.buttonStyle(.plain).accessibilityIdentifier("dayAllDayEvent")
                        }
                    }
                }.accessibilityElement(children: .contain).accessibilityIdentifier("dayAllDayLane")
            }
            HourRule()
            GeometryReader { geometry in
                let width = max(200, geometry.size.width - 48)
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        HStack(alignment: .top, spacing: 0) {
                            VStack(spacing: 0) {
                                ForEach(0..<24) { hour in
                                    Text(String(format: "%02d:00", hour)).font(typography.font(.caption)).monospacedDigit()
                                        .frame(width: 48, height: hourHeight, alignment: .top)
                                        .id("timeline-hour-\(hour)")
                                }
                            }.foregroundStyle(theme.muted)
                            timelineColumn(selectedDay, entries: entries, width: width)
                        }
                    }.accessibilityIdentifier("dayTimeline")
                        .onAppear { proxy.scrollTo("timeline-hour-8", anchor: .top) }
                }
            }.frame(height: 430).id(calendar.startOfDay(for: selectedDay))
        }
    }
    private func movePeriod(_ offset: Int) {
        if mode == "月" {
            let first = MonthCalendar.firstDay(of: displayedMonth, calendar: calendar)
            guard let month = calendar.date(byAdding: .month, value: offset, to: first) else { return }
            let number = min(calendar.component(.day, from: selectedDay), calendar.range(of: .day, in: .month, for: month)!.count)
            selectedDay = calendar.date(byAdding: .day, value: number - 1, to: month)!
            displayedMonth = month
        } else {
            selectedDay = calendar.date(byAdding: .day, value: offset * (mode == "週" ? 7 : 1), to: selectedDay)!
            displayedMonth = selectedDay
        }
    }
    private func eventColor(_ event: HourEvent) -> Color { EventTag.decode(tagsJSON).first { $0.id == event.tag }?.color ?? theme.green }
    private func milestones(on date: Date) -> [Milestone] { Milestone.decode(milestonesJSON).filter { $0.occurs(on: date, calendar: calendar) } }
    private func dayColor(_ date: Date) -> Color {
        let weekday = calendar.component(.weekday, from: date)
        let holiday = MonthCalendar.isJapaneseHoliday(date, calendar: calendar)
        if weekday == 1 || weekday == 7 || holiday {
            if holidayTheme { return theme.green }
            return weekday == 7 && !holiday ? theme.blue : theme.rust
        }
        return theme.ink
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
                            .accessibilityLabel("\(HourDateText.date(start, includeYear: true, calendar: calendar) + " " + HourTimeText.string(start, calendar: calendar))から予定を追加")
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
                    let blockHeight = max(28, CGFloat(finish - start) * hourHeight)
                    Button { viewingEvent = event } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title).font(typography.font(.subheadline).weight(.semibold)).lineLimit(blockHeight > 90 ? 2 : 1)
                            if blockHeight > 70 { Text(HourTimeText.range(from: event.start, to: event.end, calendar: calendar)).font(typography.font(.caption)) }
                            if blockHeight > 110, let place = event.place, !place.isEmpty { Text(place).font(typography.font(.caption)).foregroundStyle(theme.muted).lineLimit(1) }
                        }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).clipped()
                            .background(eventColor(event).opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
                            .overlay(alignment: .leading) { Rectangle().fill(eventColor(event)).frame(width: 3) }
                    }.buttonStyle(.plain)
                        .frame(width: (width - 8) / CGFloat(position.count), height: blockHeight)
                        .offset(x: CGFloat(position.lane) * ((width - 8) / CGFloat(position.count)) + 4, y: CGFloat(start) * hourHeight)
                }
            }
        }
        .frame(width: width, height: 24 * hourHeight)
        .overlay(alignment: .trailing) { Rectangle().fill(theme.line).frame(width: 0.5).allowsHitTesting(false) }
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
    @Environment(\.calendar) private var calendar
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
            }.scrollContentBackground(.hidden).navigationTitle("年月を選ぶ").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } } }
        }
    }
    private func select(_ month: Int) {
        if let date = MonthCalendar.gregorian().date(from: DateComponents(year: year, month: month, day: 1)) {
            onSelect(date); dismiss()
        }
    }
    private func miniatureMonth(_ month: Int) -> some View {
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

// Use one monochrome, outline symbol for both anniversaries and birthdays.
// The icon is decorative and stays attached to its title in every presentation.
struct MilestoneLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "balloon")
                .imageScale(.small)
                .accessibilityHidden(true)
            Text(title)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
    }
}
