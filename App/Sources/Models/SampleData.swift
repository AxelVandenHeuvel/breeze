#if DEBUG
    import BreezeKit
    import Foundation
    import SwiftData

    /// Templates and past workouts for UI tests and previews, so the calendar
    /// has colored rings to show. Debug builds only.
    enum SampleData {
        /// Launch argument that fills the in-memory UI testing store.
        static let launchArgument = "-sample-data"

        static var isRequested: Bool {
            ProcessInfo.processInfo.arguments.contains(launchArgument)
        }

        /// Days before today and the templates trained on each, in order. Nil is
        /// a workout without a template.
        static let schedule: [(daysAgo: Int, templates: [String?])] = [
            (1, ["Push"]),
            (2, ["Pull", nil]),
            (4, ["Legs"]),
            (5, ["Push", "Pull", "Legs", nil]),
            (8, [nil]),
            (9, ["Pull", "Legs", "Push"]),
        ]

        @MainActor
        static func insert(into context: ModelContext, now: Date = .now, calendar: Calendar = .current) {
            let templates: [String: (TemplateColor, [String])] = [
                "Push": (.blue, ["bench-press", "overhead-press"]),
                "Pull": (.green, ["deadlift", "barbell-row"]),
                "Legs": (.orange, ["back-squat", "romanian-deadlift"]),
            ]
            var made: [String: WorkoutTemplate] = [:]
            for (name, (color, exerciseIDs)) in templates.sorted(by: { $0.key < $1.key }) {
                let template = WorkoutTemplate(name: name, color: color, createdAt: now)
                context.insert(template)
                for (order, id) in exerciseIDs.enumerated() {
                    let exercise = TemplateExercise(exerciseID: id, order: order)
                    context.insert(exercise)
                    exercise.template = template
                }
                made[name] = template
            }

            let today = calendar.startOfDay(for: now)
            for (daysAgo, names) in schedule {
                guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) else { continue }
                for (index, name) in names.enumerated() {
                    let start = day.addingTimeInterval(TimeInterval(7 + index * 3) * 3600)
                    let workout = Workout(startedAt: start)
                    context.insert(workout)
                    workout.endedAt = start.addingTimeInterval(3600)
                    workout.template = name.flatMap { made[$0] }
                    let exerciseIDs = workout.template?.orderedExercises.map(\.exerciseID) ?? ["bench-press"]
                    for (order, id) in exerciseIDs.enumerated() {
                        let entry = ExerciseEntry(exerciseID: id, order: order)
                        context.insert(entry)
                        entry.workout = workout
                        for setOrder in 0..<3 {
                            let set = LoggedSet(
                                weight: Weight(135, .pounds), reps: 8, loggedAt: start.addingTimeInterval(TimeInterval(setOrder * 180)),
                                order: setOrder)
                            context.insert(set)
                            set.entry = entry
                        }
                    }
                }
            }
            try? context.save()
        }
    }
#endif
