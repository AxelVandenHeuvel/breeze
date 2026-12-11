import BreezeKit
import Foundation
import SwiftData
import Testing

@testable import Breeze

@MainActor
struct TemplateStoreTests {
    let container = Persistence.makeContainer(inMemory: true)
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    var store: TemplateStore {
        TemplateStore(context: container.mainContext, now: { start })
    }

    var workouts: WorkoutStore {
        WorkoutStore(context: container.mainContext, now: { start })
    }

    func draft(_ name: String, _ color: TemplateColor, _ exerciseIDs: [String]) -> TemplateDraft {
        TemplateDraft(name: name, color: color, exerciseIDs: exerciseIDs)
    }

    @Test func createsATemplateWithTrimmedNameAndOrderedExercises() throws {
        let template = try store.create(draft("  Push  ", .blue, ["bench-press", "overhead-press", "bench-press"]))

        #expect(template.name == "Push")
        #expect(template.color == .blue)
        // A repeated exercise is kept once, in its first position.
        #expect(template.orderedExercises.map(\.exerciseID) == ["bench-press", "overhead-press"])
    }

    @Test func aDraftNeedsANameToSave() {
        #expect(!draft("   ", .red, []).canSave)
        #expect(draft("Legs", .red, []).canSave)
    }

    @Test func newDraftsOfferAColorNoActiveTemplateUses() throws {
        try store.create(draft("Push", .red, []))
        try store.create(draft("Pull", .orange, []))
        let archived = try store.create(draft("Old", .amber, []))
        try store.archive(archived)

        // Red and orange are taken; amber is free again once archived.
        #expect(try store.newDraft().color == .amber)
    }

    @Test func activeTemplatesSkipArchivedOnesAndSortByName() throws {
        try store.create(draft("Pull", .green, []))
        try store.create(draft("legs", .orange, []))
        let old = try store.create(draft("Arms", .pink, []))
        try store.archive(old)

        #expect(try store.activeTemplates().map(\.name) == ["legs", "Pull"])
        #expect(old.archivedAt == start)
    }

    @Test func editingATemplateNeverChangesPastWorkouts() throws {
        let template = try store.create(draft("Push", .blue, ["bench-press", "overhead-press"]))
        let past = try workouts.startWorkout(from: template)

        try store.update(template, with: draft("Push Day", .indigo, ["overhead-press", "dips"]))

        #expect(template.name == "Push Day")
        #expect(template.color == .indigo)
        #expect(template.orderedExercises.map(\.exerciseID) == ["overhead-press", "dips"])
        #expect(past.orderedEntries.map(\.exerciseID) == ["bench-press", "overhead-press"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TemplateExercise>()) == 2)
    }

    @Test func archivedTemplatesKeepTheirNameAndColorOnPastWorkouts() throws {
        let template = try store.create(draft("Legs", .orange, ["back-squat"]))
        let past = try workouts.startWorkout(from: template)

        try store.archive(template)

        #expect(past.template == template)
        #expect(past.displayName == "Legs")
    }

    @Test func removingTheTemplateKeepsOnlyExercisesWithSets() throws {
        let template = try store.create(draft("Push", .blue, ["bench-press", "overhead-press", "dips"]))
        let workout = try workouts.startWorkout(from: template)
        try workouts.logSet(SetInput(weight: Weight(95, .pounds), reps: 8), exerciseID: "overhead-press", in: workout)

        try workouts.removeTemplate(from: workout)

        #expect(workout.template == nil)
        #expect(workout.orderedEntries.map(\.exerciseID) == ["overhead-press"])
        #expect(workout.orderedEntries.map(\.order) == [0])
        // The template itself is untouched.
        #expect(template.orderedExercises.count == 3)
    }

    @Test func sessionMovesOnWhenItsExerciseIsRemovedWithTheTemplate() throws {
        let template = try store.create(draft("Pull", .green, ["deadlift", "barbell-row"]))
        let workout = try workouts.startWorkout(from: template)
        try workouts.logSet(SetInput(weight: Weight(135, .pounds), reps: 8), exerciseID: "barbell-row", in: workout)
        let session = WorkoutSession(workout: workout)
        session.configure(store: workouts, library: ExerciseLibrary(), unit: .pounds, barWeight: Weight(45, .pounds))
        #expect(session.selectedExerciseID == "deadlift")

        session.removeTemplate()

        #expect(session.exerciseIDs == ["barbell-row"])
        #expect(session.selectedExerciseID == "barbell-row")
    }
}
