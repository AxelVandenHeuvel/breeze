import Foundation

/// The kind of equipment an exercise uses. Sets the default weight step.
public enum Equipment: String, Codable, CaseIterable, Sendable {
    case barbell
    case dumbbell
    case machine
    case cable
    case bodyweight
    case other

    /// The default weight step in the given unit, before user overrides.
    public func defaultStep(in unit: WeightUnit) -> Double {
        switch unit {
        case .pounds: 5
        case .kilograms: self == .barbell ? 2.5 : 2
        }
    }

    /// The effective weight step in the account unit.
    ///
    /// An override applies only while the account unit matches the unit it
    /// was set in. Gym increments do not convert neatly between units, so in
    /// any other unit the step falls back to the equipment default, and the
    /// override applies again if the account unit switches back.
    public func step(in unit: WeightUnit, override: Double?, overrideUnit: WeightUnit?) -> Double {
        guard let override, overrideUnit == unit else { return defaultStep(in: unit) }
        return override
    }
}

/// What kind of set was performed.
public enum SetType: String, Codable, CaseIterable, Sendable {
    case working
    case warmUp
    case drop
    case failure

    /// The next type when cycling with a tap on the set type chip.
    public var next: SetType {
        let all = Self.allCases
        let index = all.firstIndex(of: self)!
        return all[(index + 1) % all.count]
    }
}

/// Rate of perceived exertion, 6 to 10 in half steps.
public struct RPE: Hashable, Comparable, Codable, Sendable {
    public static let range: ClosedRange<Double> = 6...10
    public static let step = 0.5

    public let value: Double

    /// Returns nil when the value is outside 6...10 or not a half step.
    public init?(_ value: Double) {
        guard Self.range.contains(value), (value / Self.step).rounded() * Self.step == value else {
            return nil
        }
        self.value = value
    }

    /// Clamps and rounds any value to the nearest valid RPE.
    public init(clamping value: Double) {
        let clamped = min(max(value, Self.range.lowerBound), Self.range.upperBound)
        self.value = (clamped / Self.step).rounded() * Self.step
    }

    /// Every valid RPE, ascending.
    public static let all: [RPE] = stride(from: 6.0, through: 10.0, by: 0.5).map { RPE(clamping: $0) }

    /// Reps in reserve implied by this RPE: 10 - value.
    public var repsInReserve: Double { Self.range.upperBound - value }

    public static func < (lhs: RPE, rhs: RPE) -> Bool { lhs.value < rhs.value }
}
