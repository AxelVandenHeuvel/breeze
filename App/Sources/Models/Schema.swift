import BreezeKit
import Foundation
import SwiftData

// CloudKit-backed SwiftData rules that shape every model here:
// - No @Attribute(.unique). CloudKit cannot enforce uniqueness, so code that
//   reads by a natural key must tolerate and merge duplicates.
// - Every stored property is optional or has a default value.
// - Every relationship is optional and has an inverse.
// - Relationship arrays are unordered, so ordered children carry `order`.
// - Enums are stored as raw strings so new cases never break old records.

enum BreezeSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Workout.self,
            ExerciseEntry.self,
            LoggedSet.self,
            WorkoutTemplate.self,
            TemplateExercise.self,
            CustomExercise.self,
            ExerciseOverlay.self,
        ]
    }

    /// One training session. A calendar day holds up to
    /// `WorkoutRules.maxWorkoutsPerDay` of these.
    @Model final class Workout {
        var startedAt: Date = Date.distantPast
        /// Nil while the workout is live. At most one workout is live at a time.
        var endedAt: Date?
        /// The template this workout was started from, for its name and color.
        /// Nil for a workout with no template, which shows as gray.
        var template: WorkoutTemplate?
        @Relationship(deleteRule: .cascade, inverse: \ExerciseEntry.workout)
        var entries: [ExerciseEntry]? = []

        init(startedAt: Date, template: WorkoutTemplate? = nil) {
            self.startedAt = startedAt
            self.template = template
        }

        var isLive: Bool { endedAt == nil }

        var orderedEntries: [ExerciseEntry] {
            (entries ?? []).sorted { $0.order < $1.order }
        }

        var allSets: [LoggedSet] {
            (entries ?? []).flatMap { $0.sets ?? [] }
        }

        /// When the most recent set was logged, or nil for a workout with no sets.
        var lastSetAt: Date? {
            allSets.map(\.loggedAt).max()
        }
    }

    /// One exercise within a workout, holding its sets.
    @Model final class ExerciseEntry {
        /// A built-in catalog ID or a custom exercise ID (`custom:<uuid>`).
        var exerciseID: String = ""
        var order: Int = 0
        var workout: Workout?
        @Relationship(deleteRule: .cascade, inverse: \LoggedSet.entry)
        var sets: [LoggedSet]? = []

        init(exerciseID: String, order: Int) {
            self.exerciseID = exerciseID
            self.order = order
        }

        var orderedSets: [LoggedSet] {
            (sets ?? []).sorted { $0.order < $1.order }
        }
    }

    @Model final class LoggedSet {
        /// Always kilograms. Convert with `Weight` only for display.
        /// For bodyweight exercises this is added weight.
        var weightKilograms: Double = 0
        var reps: Int = 0
        var setTypeRaw: String = SetType.working.rawValue
        var rpeValue: Double?
        var note: String?
        var loggedAt: Date = Date.distantPast
        var order: Int = 0
        var entry: ExerciseEntry?

        init(weight: Weight, reps: Int, setType: SetType = .working, rpe: RPE? = nil, note: String? = nil, loggedAt: Date, order: Int) {
            self.weightKilograms = weight.kilograms
            self.reps = reps
            self.setTypeRaw = setType.rawValue
            self.rpeValue = rpe?.value
            self.note = note
            self.loggedAt = loggedAt
            self.order = order
        }

        var weight: Weight {
            get { Weight(kilograms: weightKilograms) }
            set { weightKilograms = newValue.kilograms }
        }

        var setType: SetType {
            get { SetType(rawValue: setTypeRaw) ?? .working }
            set { setTypeRaw = newValue.rawValue }
        }

        var rpe: RPE? {
            get { rpeValue.flatMap(RPE.init) }
            set { rpeValue = newValue?.value }
        }

        var snapshot: SetSnapshot {
            SetSnapshot(weight: weight, reps: reps, setType: setType)
        }
    }

    /// A named, colored, ordered list of exercises. Applying it copies the
    /// list into a new workout, so editing it never changes past workouts.
    @Model final class WorkoutTemplate {
        var name: String = ""
        var colorRaw: String = TemplateColor.blue.rawValue
        var createdAt: Date = Date.distantPast
        /// Deleting a template archives it so past workouts keep their name and color.
        var archivedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \TemplateExercise.template)
        var exercises: [TemplateExercise]? = []
        @Relationship(deleteRule: .nullify, inverse: \Workout.template)
        var workouts: [Workout]? = []

        init(name: String, color: TemplateColor, createdAt: Date) {
            self.name = name
            self.colorRaw = color.rawValue
            self.createdAt = createdAt
        }

        var color: TemplateColor {
            get { TemplateColor(rawValue: colorRaw) ?? .blue }
            set { colorRaw = newValue.rawValue }
        }

        var orderedExercises: [TemplateExercise] {
            (exercises ?? []).sorted { $0.order < $1.order }
        }
    }

    @Model final class TemplateExercise {
        var exerciseID: String = ""
        var order: Int = 0
        var template: WorkoutTemplate?

        init(exerciseID: String, order: Int) {
            self.exerciseID = exerciseID
            self.order = order
        }
    }

    /// A user-created exercise. Its `exerciseID` is `custom:<uuid>`.
    @Model final class CustomExercise {
        var exerciseID: String = ""
        var name: String = ""
        var equipmentRaw: String = Equipment.other.rawValue
        var aliases: [String] = []
        /// Overrides the equipment's default weight step, in `weightStepUnitRaw`.
        private(set) var weightStep: Double?
        /// The `WeightUnit` raw value `weightStep` was set in.
        private(set) var weightStepUnitRaw: String?
        var createdAt: Date = Date.distantPast

        init(name: String, equipment: Equipment, createdAt: Date) {
            self.exerciseID = CatalogExercise.customID()
            self.name = name
            self.equipmentRaw = equipment.rawValue
            self.createdAt = createdAt
        }

        var equipment: Equipment {
            get { Equipment(rawValue: equipmentRaw) ?? .other }
            set { equipmentRaw = newValue.rawValue }
        }

        var catalogExercise: CatalogExercise {
            CatalogExercise(id: exerciseID, name: name, equipment: equipment, aliases: aliases)
        }

        func setWeightStep(_ step: Double?, unit: WeightUnit) {
            weightStep = step
            weightStepUnitRaw = step == nil ? nil : unit.rawValue
        }

        /// The weight step override and the unit it was set in, if any.
        var weightStepOverride: (step: Double, unit: WeightUnit)? {
            guard let weightStep, let unit = weightStepUnitRaw.flatMap(WeightUnit.init(rawValue:)) else { return nil }
            return (weightStep, unit)
        }
    }

    /// User additions to a built-in exercise: extra aliases and a weight step
    /// override. Keyed by built-in ID. Two devices can create overlays for the
    /// same ID before syncing, so readers merge every overlay for an ID.
    @Model final class ExerciseOverlay {
        var exerciseID: String = ""
        var aliases: [String] = []
        /// Overrides the equipment's default weight step, in `weightStepUnitRaw`.
        private(set) var weightStep: Double?
        /// The `WeightUnit` raw value `weightStep` was set in.
        private(set) var weightStepUnitRaw: String?
        var updatedAt: Date = Date.distantPast

        init(exerciseID: String, updatedAt: Date) {
            self.exerciseID = exerciseID
            self.updatedAt = updatedAt
        }

        func setWeightStep(_ step: Double?, unit: WeightUnit) {
            weightStep = step
            weightStepUnitRaw = step == nil ? nil : unit.rawValue
        }

        /// The weight step override and the unit it was set in, if any.
        var weightStepOverride: (step: Double, unit: WeightUnit)? {
            guard let weightStep, let unit = weightStepUnitRaw.flatMap(WeightUnit.init(rawValue:)) else { return nil }
            return (weightStep, unit)
        }
    }
}

enum BreezeMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [BreezeSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

typealias Workout = BreezeSchemaV1.Workout
typealias ExerciseEntry = BreezeSchemaV1.ExerciseEntry
typealias LoggedSet = BreezeSchemaV1.LoggedSet
typealias WorkoutTemplate = BreezeSchemaV1.WorkoutTemplate
typealias TemplateExercise = BreezeSchemaV1.TemplateExercise
typealias CustomExercise = BreezeSchemaV1.CustomExercise
typealias ExerciseOverlay = BreezeSchemaV1.ExerciseOverlay
