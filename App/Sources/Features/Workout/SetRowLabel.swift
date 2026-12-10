import BreezeKit
import SwiftUI

/// Set number, weight × reps, type and RPE badges, and the note.
struct SetRowLabel: View {
    let set: LoggedSet
    let number: Int
    let unit: WeightUnit
    let step: Double
    let equipment: Equipment
    var isEditing = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number, format: .number)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 22, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(SetFormat.summaryWithUnit(set.snapshot, unit: unit, step: step, equipment: equipment))
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                    if let badge = set.setType.badge {
                        Text(badge)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(.tertiarySystemFill)))
                    }
                    if let rpe = set.rpe {
                        Text("RPE \(rpe.label)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                if let note = set.note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if isEditing {
                Text("Editing")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .contentShape(Rectangle())
    }
}

extension SetFormat {
    /// Every set on one line: "135 × 10 · 185 × 8 · 185 × 8".
    static func compact(_ sets: [LoggedSet], unit: WeightUnit, step: Double, equipment: Equipment) -> String {
        sets.map { summary($0.snapshot, unit: unit, step: step, equipment: equipment) }.joined(separator: " · ")
    }
}
