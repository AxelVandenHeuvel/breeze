import Foundation

/// The parts of a logged set that pre-fill and the "Last" hint need.
public struct SetSnapshot: Hashable, Sendable {
    public var weight: Weight
    public var reps: Int
    public var setType: SetType

    public init(weight: Weight, reps: Int, setType: SetType = .working) {
        self.weight = weight
        self.reps = reps
        self.setType = setType
    }
}

/// Chooses what the pad shows before the next set.
public enum SetPrefill {
    /// - Parameters:
    ///   - lastSession: The exercise's sets from its most recent earlier workout, in order.
    ///   - today: The exercise's sets already logged in this workout, in order.
    ///   - emptyDefaults: What to show for an exercise that has never been logged.
    /// - Returns: The matching set number from last session; once past last
    ///   session's set count, today's most recent set; otherwise the empty defaults.
    public static func values(lastSession: [SetSnapshot], today: [SetSnapshot], emptyDefaults: PadValues) -> PadValues {
        let source = lastSession.indices.contains(today.count) ? lastSession[today.count] : today.last
        guard let source else { return emptyDefaults }
        return PadValues(weight: source.weight, reps: source.reps)
    }

    /// Defaults for a never-logged exercise: the empty bar for barbell
    /// exercises, no weight otherwise.
    public static func emptyDefaults(equipment: Equipment, barWeight: Weight) -> PadValues {
        PadValues(weight: equipment == .barbell ? barWeight : .zero, reps: PadValues.defaultReps)
    }

    /// The set the collapsed "Last" hint shows: the one matching the next set
    /// number, or last session's final set once past its count.
    public static func hintSet(lastSession: [SetSnapshot], todayCount: Int) -> SetSnapshot? {
        guard !lastSession.isEmpty else { return nil }
        return lastSession[min(todayCount, lastSession.count - 1)]
    }
}

/// Bar weight defaults per unit, matching common gym bars.
public enum BarWeight {
    public static func standard(for unit: WeightUnit) -> Weight {
        switch unit {
        case .pounds: Weight(45, .pounds)
        case .kilograms: Weight(20, .kilograms)
        }
    }
}
