import BreezeKit
import SwiftData
import SwiftUI

/// Lists templates with the one unused for the longest at the top, so splits
/// rotate naturally.
struct StartTemplateSheet: View {
    let onStart: (WorkoutTemplate) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<WorkoutTemplate> { $0.archivedAt == nil }) private var templates: [WorkoutTemplate]

    private var ordered: [WorkoutTemplate] {
        WorkoutRules.templatesByLongestUnused(templates, lastUsed: \.lastUsed, name: \.name)
    }

    var body: some View {
        NavigationStack {
            Group {
                if templates.isEmpty {
                    ContentUnavailableView(
                        "No templates yet", systemImage: "list.bullet.rectangle",
                        description: Text("Create one in the Templates tab to start your split in one tap."))
                } else {
                    List(ordered) { template in
                        Button {
                            onStart(template)
                            dismiss()
                        } label: {
                            TemplateRow(template: template)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("Start template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A template's color, name, size and when it was last done.
struct TemplateRow: View {
    let template: WorkoutTemplate

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(template.color.hex))
                .frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(template.name)
                    .font(.body.weight(.semibold))
                let count = template.orderedExercises.count
                Group {
                    if let lastUsed = template.lastUsed {
                        Text("^[\(count) exercise](inflect: true) · last \(lastUsed, format: .relative(presentation: .named))")
                    } else {
                        Text("^[\(count) exercise](inflect: true) · not done yet")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

extension WorkoutTemplate {
    /// When a workout from this template last started.
    var lastUsed: Date? {
        (workouts ?? []).map(\.startedAt).max()
    }
}
