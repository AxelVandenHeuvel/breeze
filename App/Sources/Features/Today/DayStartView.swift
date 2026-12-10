import BreezeKit
import SwiftUI

/// A day with no live workout: its workouts, then big thumb-zone buttons to
/// start another. Today uses it when nothing is live, and so does every
/// earlier day opened from the calendar.
struct DayStartView: View {
    let workouts: [Workout]
    let sectionTitle: LocalizedStringKey
    let isDayFull: Bool
    let onStartTemplate: () -> Void
    let onAddMovement: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if workouts.isEmpty {
                ContentUnavailableView {
                    Label("Ready when you are", systemImage: "figure.strengthtraining.traditional")
                } description: {
                    Text("Start from a template or add your first movement.")
                }
            } else {
                List {
                    Section(sectionTitle) {
                        ForEach(workouts) { workout in
                            NavigationLink(value: workout) { WorkoutSummaryRow(workout: workout) }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }

            VStack(spacing: 12) {
                if isDayFull {
                    Text("That's \(WorkoutRules.maxWorkoutsPerDay) workouts, the daily limit. Add to one above.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)
                } else {
                    Button(action: onStartTemplate) {
                        Label("Start template", systemImage: "list.bullet.rectangle")
                            .font(.title3.weight(.semibold))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .frame(height: 60)
                    .accessibilityIdentifier("startTemplateButton")

                    HStack(spacing: 10) {
                        Button(action: onAddMovement) {
                            Label("Add movement", systemImage: "plus")
                                .font(.title3.weight(.semibold))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .accessibilityIdentifier("addMovementButton")

                        MicButton()
                            .frame(width: 76)
                    }
                    .frame(height: 60)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
        // Match the grouped list so the buttons don't sit on a separate band.
        .background(workouts.isEmpty ? Color(.systemBackground) : Color(.systemGroupedBackground))
    }
}
