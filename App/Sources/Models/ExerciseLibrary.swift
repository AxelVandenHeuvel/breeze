import BreezeKit
import SwiftData
import SwiftUI

/// Every exercise the user can pick: the bundled catalog plus their custom
/// exercises, with their extra aliases and weight step overrides applied.
struct ExerciseLibrary: Equatable {
    let index: ExerciseIndex
    private let stepOverrides: [String: (step: Double, unit: WeightUnit)]
    /// Each build is a new revision. The library is rebuilt only when custom
    /// exercises or overlays change, so this is a cheap change signal.
    private let revision = UUID()

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.revision == rhs.revision
    }

    init(customs: [CustomExercise] = [], overlays: [ExerciseOverlay] = []) {
        // CloudKit can deliver duplicate overlays for one ID, so merge them:
        // aliases from every overlay, the step from the most recent one that has one.
        var aliases: [String: [String]] = [:]
        var steps: [String: (step: Double, unit: WeightUnit)] = [:]
        for overlay in overlays.sorted(by: { $0.updatedAt < $1.updatedAt }) {
            aliases[overlay.exerciseID, default: []] += overlay.aliases
            if let step = overlay.weightStepOverride { steps[overlay.exerciseID] = step }
        }
        for custom in customs {
            if let step = custom.weightStepOverride { steps[custom.exerciseID] = step }
        }
        index = ExerciseIndex(customs: customs.map(\.catalogExercise), extraAliases: aliases)
        stepOverrides = steps
    }

    func exercise(id: String) -> CatalogExercise? {
        index.exercise(id: id)
    }

    /// The display name, or a placeholder for an exercise that no longer
    /// exists, such as a custom exercise deleted on another device.
    func name(for id: String) -> String {
        exercise(id: id)?.name ?? String(localized: "Unknown exercise")
    }

    func equipment(for id: String) -> Equipment {
        exercise(id: id)?.equipment ?? .other
    }

    /// The pad's weight step for an exercise in the account unit.
    func weightStep(for id: String, in unit: WeightUnit) -> Double {
        let override = stepOverrides[id]
        return equipment(for: id).step(in: unit, override: override?.step, overrideUnit: override?.unit)
    }
}

extension EnvironmentValues {
    @Entry var exerciseLibrary = ExerciseLibrary()
}

/// Keeps the environment's `ExerciseLibrary` in step with the synced store.
private struct ExerciseLibraryProvider: ViewModifier {
    @Query private var customs: [CustomExercise]
    @Query private var overlays: [ExerciseOverlay]

    func body(content: Content) -> some View {
        content.environment(\.exerciseLibrary, ExerciseLibrary(customs: customs, overlays: overlays))
    }
}

extension View {
    func providingExerciseLibrary() -> some View {
        modifier(ExerciseLibraryProvider())
    }
}
