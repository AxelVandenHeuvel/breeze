import BreezeKit
import SwiftData
import SwiftUI

/// An earlier day opened from the calendar: the same screen as Today with no
/// live workout. Its workouts open read-only with Edit for changes, and more
/// can be added.
struct CalendarDayView: View {
    let day: Date

    @Environment(\.modelContext) private var context
    @Query private var workouts: [Workout]
    @State private var addingExercise = false
    @State private var choosingTemplate = false
    /// A new workout or draft for this day, pushed on top.
    @State private var opened: WorkoutSession?
    @State private var alert: SessionAlert?

    init(day: Date) {
        let start = Calendar.current.startOfDay(for: day)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        self.day = start
        _workouts = Query(filter: #Predicate { $0.startedAt >= start && $0.startedAt < end }, sort: \.startedAt)
    }

    var body: some View {
        DayStartView(
            workouts: workouts, sectionTitle: "Workouts",
            isDayFull: !WorkoutRules.canAddWorkout(toDayWith: workouts.count),
            onStartTemplate: { choosingTemplate = true },
            onAddMovement: { addingExercise = true }
        )
        .navigationTitle(SetFormat.day(day))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: isShowingOpened) {
            if let opened { PastWorkoutView(session: opened, startsEditing: true) }
        }
        .sheet(isPresented: $addingExercise) {
            ExercisePicker(suggestions: suggestions, current: []) { id in
                opened = WorkoutSession(workout: nil, draftExerciseIDs: [id], draftDay: day)
            }
        }
        .sheet(isPresented: $choosingTemplate) {
            StartTemplateSheet { template in
                do {
                    opened = WorkoutSession(workout: try WorkoutStore(context: context).startWorkout(from: template, on: day))
                } catch {
                    alert = SessionAlert(error)
                }
            }
        }
        .sessionAlert($alert)
    }

    private var suggestions: [String] {
        WorkoutStore(context: context).exerciseSuggestions(current: nil, excluding: [])
    }

    private var isShowingOpened: Binding<Bool> {
        Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })
    }
}
