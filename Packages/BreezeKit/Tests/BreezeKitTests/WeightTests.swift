import Testing

@testable import BreezeKit

struct WeightTests {
    @Test func poundsRoundTripExactly() {
        for pounds in stride(from: 0.0, through: 1_000, by: 2.5) {
            let weight = Weight(pounds, .pounds)
            #expect(weight.displayValue(in: .pounds, step: 2.5) == pounds)
        }
    }

    @Test func storesKilograms() {
        #expect(Weight(225, .pounds).kilograms.isApproximately(102.058_283_25))
        #expect(Weight(100, .kilograms).kilograms == 100)
    }

    @Test func convertsBetweenUnits() {
        #expect(Weight(100, .kilograms).displayValue(in: .pounds, step: 0) == 220.46)
        #expect(Weight(225, .pounds).displayValue(in: .kilograms, step: 2.5) == 102.5)
    }

    @Test func roundsToStep() {
        #expect(Weight(227, .pounds).displayValue(in: .pounds, step: 5) == 225)
        #expect(Weight(228, .pounds).displayValue(in: .pounds, step: 5) == 230)
        #expect(Weight(61.3, .kilograms).displayValue(in: .kilograms, step: 1.25) == 61.25)
    }

    @Test func formatsWithoutTrailingZeros() {
        #expect(Weight(225, .pounds).formatted(in: .pounds, step: 5) == "225")
        #expect(Weight(102.5, .kilograms).formatted(in: .kilograms, step: 2.5) == "102.5")
        #expect(Weight(1_000, .pounds).formatted(in: .pounds, step: 5) == "1000")
    }
}

extension Double {
    func isApproximately(_ other: Double, tolerance: Double = 1e-9) -> Bool {
        abs(self - other) <= tolerance
    }
}
