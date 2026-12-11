import Foundation
import Testing

@testable import BreezeKit

struct WorkoutRulesTests {
    let start = Date(timeIntervalSinceReferenceDate: 0)
    let hour: TimeInterval = 3_600

    @Test func staysLiveWithinInterval() {
        let lastSet = start.addingTimeInterval(hour)
        #expect(WorkoutRules.autoEndDate(startedAt: start, lastSetAt: lastSet, now: lastSet.addingTimeInterval(3.9 * hour)) == nil)
    }

    @Test func endsAndBackdatesToLastSet() {
        let lastSet = start.addingTimeInterval(hour)
        let ended = WorkoutRules.autoEndDate(startedAt: start, lastSetAt: lastSet, now: lastSet.addingTimeInterval(4 * hour))
        #expect(ended == lastSet)
    }

    @Test func emptyWorkoutBackdatesToStart() {
        #expect(WorkoutRules.autoEndDate(startedAt: start, lastSetAt: nil, now: start.addingTimeInterval(5 * hour)) == start)
    }

    @Test func respectsCustomInterval() {
        #expect(
            WorkoutRules.autoEndDate(startedAt: start, lastSetAt: nil, now: start.addingTimeInterval(2 * hour), interval: 2 * hour) == start
        )
    }

    @Test func capsWorkoutsPerDay() {
        #expect(WorkoutRules.canAddWorkout(toDayWith: 3))
        #expect(!WorkoutRules.canAddWorkout(toDayWith: 4))
    }

    @Test func unlinkRemovesOnlyEmptyEntries() {
        let removed = WorkoutRules.entriesToRemoveOnTemplateUnlink([
            (id: "bench", loggedSetCount: 3),
            (id: "fly", loggedSetCount: 0),
            (id: "dip", loggedSetCount: 0),
        ])
        #expect(removed == ["fly", "dip"])
    }

    @Test func ordersTemplatesByLongestUnused() {
        let templates: [(name: String, lastUsed: Date?)] = [
            ("Push", start.addingTimeInterval(3 * hour)),
            ("Pull", start.addingTimeInterval(hour)),
            ("Legs", nil),
            ("Arms", nil),
        ]
        let ordered = WorkoutRules.templatesByLongestUnused(templates, lastUsed: \.lastUsed, name: \.name).map(\.name)
        #expect(ordered == ["Arms", "Legs", "Pull", "Push"])
    }

    @Test func luminanceMatchesWCAGReferencePoints() {
        // Reference values from the WCAG 2 relative luminance definition.
        #expect(TemplateColor.Hex.relativeLuminance(0x000000) == 0)
        #expect(abs(TemplateColor.Hex.relativeLuminance(0xFFFFFF) - 1) < 0.0001)
        #expect(abs(TemplateColor.Hex.relativeLuminance(0xFF0000) - 0.2126) < 0.0001)
        #expect(abs(TemplateColor.Hex.relativeLuminance(0x808080) - 0.2159) < 0.0001)
    }

    @Test func lightSwatchesGetADarkMark() {
        let hex = TemplateColor.Hex(light: 0x3E63DD, dark: 0xF5E147)
        #expect(!hex.wantsDarkMark(inDarkMode: false), "white reads best on a deep blue")
        #expect(hex.wantsDarkMark(inDarkMode: true), "white disappears on a pale yellow")
    }

    @Test func suggestsUnusedColor() {
        #expect(TemplateColor.suggestion(excluding: []) == .red)
        #expect(TemplateColor.suggestion(excluding: [.red, .orange]) == .amber)
        let allOnceButBlue = TemplateColor.allCases + TemplateColor.allCases.filter { $0 != .blue }
        #expect(TemplateColor.suggestion(excluding: allOnceButBlue) == .blue)
    }
}
