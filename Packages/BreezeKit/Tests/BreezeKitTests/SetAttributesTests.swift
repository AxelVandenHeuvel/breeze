import Testing

@testable import BreezeKit

struct SetAttributesTests {
    @Test func rpeAcceptsHalfStepsInRange() {
        #expect(RPE(6) != nil)
        #expect(RPE(8.5) != nil)
        #expect(RPE(10) != nil)
        #expect(RPE(5.5) == nil)
        #expect(RPE(10.5) == nil)
        #expect(RPE(8.25) == nil)
    }

    @Test func rpeClamps() {
        #expect(RPE(clamping: 3).value == 6)
        #expect(RPE(clamping: 12).value == 10)
        #expect(RPE(clamping: 8.3).value == 8.5)
    }

    @Test func rpeMapsToRepsInReserve() {
        #expect(RPE(8)?.repsInReserve == 2)
        #expect(RPE(10)?.repsInReserve == 0)
        #expect(RPE.all.count == 9)
    }

    @Test func setTypeCyclesThroughAllCases() {
        var type = SetType.working
        var seen: [SetType] = []
        for _ in SetType.allCases {
            seen.append(type)
            type = type.next
        }
        #expect(type == .working)
        #expect(Set(seen) == Set(SetType.allCases))
    }

    @Test func equipmentDefaultSteps() {
        #expect(Equipment.barbell.defaultStep(in: .pounds) == 5)
        #expect(Equipment.barbell.defaultStep(in: .kilograms) == 2.5)
        #expect(Equipment.dumbbell.defaultStep(in: .kilograms) == 2)
    }
}
