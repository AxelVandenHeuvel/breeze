import Foundation
import Testing

@testable import BreezeKit

struct MonthGridTests {
    func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    func dayNumbers(_ grid: MonthGrid, _ calendar: Calendar) -> [[Int?]] {
        grid.weeks.map { $0.map { $0.map { calendar.component(.day, from: $0) } } }
    }

    // December 2026 starts on a Tuesday and has 31 days.
    @Test func sundayFirstMonthStartsAfterTwoBlanks() {
        let calendar = calendar(firstWeekday: 1)
        let grid = MonthGrid(containing: date(2026, 12, 17, hour: 15, in: calendar), calendar: calendar)

        #expect(grid.month == date(2026, 12, 1, in: calendar))
        #expect(
            dayNumbers(grid, calendar) == [
                [nil, nil, 1, 2, 3, 4, 5],
                [6, 7, 8, 9, 10, 11, 12],
                [13, 14, 15, 16, 17, 18, 19],
                [20, 21, 22, 23, 24, 25, 26],
                [27, 28, 29, 30, 31, nil, nil],
            ])
    }

    @Test func mondayFirstMonthStartsAfterOneBlank() {
        let calendar = calendar(firstWeekday: 2)
        let grid = MonthGrid(containing: date(2026, 12, 1, in: calendar), calendar: calendar)

        #expect(dayNumbers(grid, calendar).first == [nil, 1, 2, 3, 4, 5, 6])
        #expect(dayNumbers(grid, calendar).last == [28, 29, 30, 31, nil, nil, nil])
    }

    // February 2026 starts on a Sunday and has 28 days: exactly four weeks.
    @Test func monthThatFillsWholeWeeksHasNoBlanks() {
        let calendar = calendar(firstWeekday: 1)
        let grid = MonthGrid(containing: date(2026, 2, 10, in: calendar), calendar: calendar)

        #expect(grid.weeks.count == 4)
        #expect(grid.weeks.allSatisfy { $0.allSatisfy { $0 != nil } })
    }

    @Test func monthOffsetCrossesYears() {
        let calendar = calendar(firstWeekday: 1)
        let grid = MonthGrid(containing: date(2026, 12, 9, in: calendar), calendar: calendar)

        #expect(grid.month(offsetBy: 1, calendar: calendar) == date(2027, 1, 1, in: calendar))
        #expect(grid.month(offsetBy: -12, calendar: calendar) == date(2025, 12, 1, in: calendar))
    }

    @Test func weekdaySymbolsFollowFirstWeekday() {
        let symbols = ["S", "M", "T", "W", "T", "F", "S"]
        #expect(MonthGrid.weekdaySymbols(symbols, calendar: calendar(firstWeekday: 1)) == symbols)
        #expect(MonthGrid.weekdaySymbols(symbols, calendar: calendar(firstWeekday: 2)) == ["M", "T", "W", "T", "F", "S", "S"])
    }
}

struct DayRingTests {
    @Test func noWorkoutsDrawNoRing() {
        #expect(DayRing.segments(count: 0, gap: 0.05).isEmpty)
    }

    @Test func oneWorkoutFillsTheRingWithoutAGap() {
        #expect(DayRing.segments(count: 1, gap: 0.05) == [.init(start: 0, end: 1)])
    }

    @Test func workoutsSplitTheRingEquallyWithGapsBetween() {
        let segments = DayRing.segments(count: 4, gap: 0.04)

        #expect(segments.count == 4)
        for (index, segment) in segments.enumerated() {
            #expect(abs(segment.end - segment.start - 0.21) < 1e-9)
            #expect(abs(segment.start - (Double(index) * 0.25 + 0.02)) < 1e-9)
        }
    }

    @Test func oversizedGapNeverInvertsAnArc() {
        let segments = DayRing.segments(count: 2, gap: 2)
        #expect(segments.allSatisfy { $0.end >= $0.start })
    }
}
