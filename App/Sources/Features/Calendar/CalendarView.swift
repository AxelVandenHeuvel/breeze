import BreezeKit
import SwiftData
import SwiftUI

/// A day opened from the calendar.
struct CalendarDay: Hashable {
    /// The first instant of the day.
    let date: Date
}

/// The Calendar tab: a month of days, each with a ring of its workouts.
struct CalendarView: View {
    let openToday: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var today = Calendar.current.startOfDay(for: .now)
    @State private var month = MonthGrid(containing: .now, calendar: .current).month
    /// The side a newly shown month slides in from.
    @State private var monthEdge = Edge.trailing
    /// Days, then their workouts, so it holds more than one type.
    @State private var path = NavigationPath()

    private var calendar: Calendar { .current }

    private var currentMonth: Date {
        MonthGrid(containing: today, calendar: calendar).month
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    // The sliding month stays inside its own bounds.
                    ZStack {
                        MonthView(month: month, today: today, onSelect: open)
                            .id(month)
                            .transition(.push(from: monthEdge))
                    }
                    .clipped()
                    .contentShape(Rectangle())
                    .gesture(monthSwipe)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .navigationTitle("Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CalendarDay.self) { CalendarDayView(day: $0.date) }
            .navigationDestination(for: Workout.self) { PastWorkoutView(workout: $0) }
        }
        .task(id: scenePhase) {
            // Keep "today" right across midnight while the app stays open.
            guard scenePhase == .active else { return }
            repeat {
                let now = calendar.startOfDay(for: .now)
                if now != today {
                    if month == currentMonth { month = MonthGrid(containing: now, calendar: calendar).month }
                    today = now
                }
            } while (try? await Task.sleep(for: .seconds(60))) != nil
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text(month, format: .dateTime.month(.wide).year())
                .font(.title2.weight(.bold))
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("calendarMonth")
            Spacer()
            if month != currentMonth {
                Button("Today") { show(currentMonth) }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .padding(.trailing, 4)
            }
            monthButton("Previous Month", systemImage: "chevron.left", offset: -1)
            monthButton("Next Month", systemImage: "chevron.right", offset: 1)
                .disabled(month >= currentMonth)
        }
        .padding(.top, 4)
    }

    private func monthButton(_ title: LocalizedStringKey, systemImage: String, offset: Int) -> some View {
        Button(title, systemImage: systemImage) { step(by: offset) }
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                step(by: value.translation.width < 0 ? 1 : -1)
            }
    }

    /// Moves by whole months, never past the current one: later days hold no workouts.
    private func step(by offset: Int) {
        let target = MonthGrid(containing: month, calendar: calendar).month(offsetBy: offset, calendar: calendar)
        guard target <= currentMonth else { return }
        show(target)
    }

    private func show(_ target: Date) {
        guard target != month else { return }
        monthEdge = target > month ? .trailing : .leading
        withAnimation(.snappy) { month = target }
    }

    private func open(_ day: Date) {
        if calendar.isDate(day, inSameDayAs: today) {
            openToday()
        } else {
            path.append(CalendarDay(date: day))
        }
    }
}

/// One month's grid of days and a summary of its workouts.
private struct MonthView: View {
    let month: Date
    let today: Date
    let onSelect: (Date) -> Void

    @Query private var workouts: [Workout]

    private var calendar: Calendar { .current }

    init(month: Date, today: Date, onSelect: @escaping (Date) -> Void) {
        self.month = month
        self.today = today
        self.onSelect = onSelect
        let end = Calendar.current.date(byAdding: .month, value: 1, to: month) ?? month
        _workouts = Query(filter: #Predicate { $0.startedAt >= month && $0.startedAt < end }, sort: \.startedAt)
    }

    /// Each day's workouts in the order they started.
    private var workoutsByDay: [Date: [Workout]] {
        Dictionary(grouping: workouts) { calendar.startOfDay(for: $0.startedAt) }
    }

    var body: some View {
        let grid = MonthGrid(containing: month, calendar: calendar)
        let byDay = workoutsByDay
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
                ForEach(Array(grid.weeks.enumerated()), id: \.offset) { _, week in
                    HStack(spacing: 0) {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                            Group {
                                if let day {
                                    DayCell(
                                        day: day, workouts: byDay[day] ?? [],
                                        isToday: day == today, isFuture: day > today,
                                        onSelect: { onSelect(day) })
                                } else {
                                    Color.clear
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                        }
                    }
                }
            }
            MonthSummary(workouts: workouts)
        }
    }

    private var weekdaySymbols: [String] {
        MonthGrid.weekdaySymbols(calendar.veryShortStandaloneWeekdaySymbols, calendar: calendar)
    }
}

/// A day's number inside a ring of its workouts' colors.
private struct DayCell: View {
    let day: Date
    let workouts: [Workout]
    let isToday: Bool
    let isFuture: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            ZStack {
                if isToday {
                    Circle().fill(Color.accentColor.opacity(0.15)).padding(6)
                }
                DayRingView(colors: workouts.map(Color.workout))
                Text(day, format: .dateTime.day())
                    .font(.callout.weight(isToday ? .bold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? AnyShapeStyle(.tint) : isFuture ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityLabel(accessibilityLabel)
        // Local date, such as "day-2026-12-08".
        .accessibilityIdentifier("day-\(day.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()))")
    }

    private var accessibilityLabel: Text {
        let date = Text(day, format: .dateTime.weekday(.wide).month(.wide).day())
        guard !workouts.isEmpty else { return isToday ? Text("Today, \(date)") : date }
        let names = workouts.map(\.displayName).formatted(.list(type: .and))
        let summary = Text("^[\(workouts.count) workout](inflect: true): \(names)")
        return isToday ? Text("Today, \(date), \(summary)") : Text("\(date), \(summary)")
    }
}

/// A ring split into equal arcs, one per color, clockwise from the top.
struct DayRingView: View {
    let colors: [Color]
    var lineWidth: CGFloat = 4

    var body: some View {
        let segments = DayRing.segments(count: colors.count, gap: 0.04)
        ZStack {
            ForEach(Array(zip(segments.indices, colors)), id: \.0) { index, color in
                Circle()
                    .trim(from: segments[index].start, to: segments[index].end)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

/// The month's workout count, and how many of each template.
private struct MonthSummary: View {
    let workouts: [Workout]

    private struct Tally: Identifiable {
        /// The template, or nil for workouts without one.
        let id: ObjectIdentifier?
        let name: String
        let color: Color
        var count: Int
    }

    /// Workouts counted by template, most frequent first.
    private var tallies: [Tally] {
        var tallies: [Tally] = []
        for workout in workouts {
            let id = workout.template.map(ObjectIdentifier.init)
            if let index = tallies.firstIndex(where: { $0.id == id }) {
                tallies[index].count += 1
            } else {
                let name = workout.template == nil ? String(localized: "No template") : workout.displayName
                tallies.append(Tally(id: id, name: name, color: .workout(workout), count: 1))
            }
        }
        return tallies.sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(workouts.isEmpty ? "No workouts this month" : "^[\(workouts.count) workout](inflect: true) this month")
                .font(.headline)
                .accessibilityIdentifier("monthSummary")
            ForEach(tallies) { tally in
                HStack(spacing: 10) {
                    Circle().fill(tally.color).frame(width: 10, height: 10)
                    Text(tally.name)
                    Spacer()
                    Text(tally.count, format: .number)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(.secondarySystemBackground)))
    }
}
