import Foundation

/// The days of one month laid out in week rows, following the calendar's
/// first weekday.
public struct MonthGrid: Equatable, Sendable {
    /// The first instant of the month.
    public let month: Date
    /// Week rows of seven cells. A nil cell belongs to the neighboring month.
    public let weeks: [[Date?]]

    public init(containing date: Date, calendar: Calendar) {
        let month = calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
        let dayCount = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        let leading = (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7

        var cells: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<dayCount {
            cells.append(calendar.date(byAdding: .day, value: offset, to: month))
        }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)

        self.month = month
        self.weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    /// The first instant of the month `offset` months away from this one.
    public func month(offsetBy offset: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .month, value: offset, to: month) ?? month
    }

    /// Weekday symbols in column order, starting from the calendar's first weekday.
    public static func weekdaySymbols(_ symbols: [String], calendar: Calendar) -> [String] {
        guard symbols.count == 7 else { return symbols }
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}

/// The arcs of a day's ring: one equal arc per workout, clockwise from the top.
public enum DayRing {
    /// A part of the ring as fractions of a full turn, measured clockwise from the top.
    public struct Segment: Equatable, Sendable {
        public let start: Double
        public let end: Double
    }

    /// Splits the ring into `count` equal arcs with `gap` (a fraction of a
    /// full turn) between neighbors. A single workout gets the whole ring.
    public static func segments(count: Int, gap: Double) -> [Segment] {
        guard count > 0 else { return [] }
        guard count > 1 else { return [Segment(start: 0, end: 1)] }
        let span = 1 / Double(count)
        let halfGap = min(max(gap, 0), span) / 2
        return (0..<count).map { index in
            Segment(start: Double(index) * span + halfGap, end: Double(index + 1) * span - halfGap)
        }
    }
}
