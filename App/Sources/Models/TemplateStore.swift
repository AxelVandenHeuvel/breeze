import BreezeKit
import Foundation
import SwiftData

/// The fields the template editor changes.
struct TemplateDraft: Equatable {
    var name: String
    var color: TemplateColor
    var exerciseIDs: [String]

    /// The name without surrounding spaces. A template needs one to be saved.
    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var canSave: Bool {
        !trimmedName.isEmpty
    }
}

/// Creates, edits and archives templates. Every change is saved before
/// returning so it reaches iCloud promptly.
@MainActor
struct TemplateStore {
    let context: ModelContext
    var now: () -> Date = { Date() }

    /// Templates that aren't archived, by name.
    func activeTemplates() throws -> [WorkoutTemplate] {
        try context.fetch(FetchDescriptor<WorkoutTemplate>(predicate: #Predicate { $0.archivedAt == nil }))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// A fresh draft with the first color no active template uses.
    func newDraft() throws -> TemplateDraft {
        TemplateDraft(name: "", color: TemplateColor.suggestion(excluding: try activeTemplates().map(\.color)), exerciseIDs: [])
    }

    @discardableResult
    func create(_ draft: TemplateDraft) throws -> WorkoutTemplate {
        let template = WorkoutTemplate(name: draft.trimmedName, color: draft.color, createdAt: now())
        context.insert(template)
        replaceExercises(of: template, with: draft.exerciseIDs)
        try context.save()
        return template
    }

    /// Changes a template. Past workouts copied its exercise list when they
    /// started, so they never change.
    func update(_ template: WorkoutTemplate, with draft: TemplateDraft) throws {
        template.name = draft.trimmedName
        template.color = draft.color
        if template.orderedExercises.map(\.exerciseID) != draft.exerciseIDs {
            for exercise in template.exercises ?? [] {
                context.delete(exercise)
            }
            replaceExercises(of: template, with: draft.exerciseIDs)
        }
        try context.save()
    }

    /// Hides a template from the Templates tab and "Start template". It stays
    /// stored so past workouts keep its name and color.
    func archive(_ template: WorkoutTemplate) throws {
        template.archivedAt = now()
        try context.save()
    }

    private func replaceExercises(of template: WorkoutTemplate, with exerciseIDs: [String]) {
        var seen = Set<String>()
        for (order, id) in exerciseIDs.filter({ seen.insert($0).inserted }).enumerated() {
            let exercise = TemplateExercise(exerciseID: id, order: order)
            context.insert(exercise)
            exercise.template = template
        }
    }
}

extension WorkoutTemplate {
    var draft: TemplateDraft {
        TemplateDraft(name: name, color: color, exerciseIDs: orderedExercises.map(\.exerciseID))
    }
}
