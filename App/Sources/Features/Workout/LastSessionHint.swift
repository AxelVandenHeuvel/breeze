import BreezeKit
import SwiftUI

/// "Last: 225 × 8", expanding to last session's full set list.
struct LastSessionHint: View {
    let session: WorkoutSession
    @State private var expanded = false

    var body: some View {
        if let hint = session.hintSet, let first = session.lastSession.first {
            let equipment = session.selectedExerciseID.map(session.library.equipment(for:)) ?? .other
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text("Last: \(SetFormat.summary(hint, unit: session.unit, step: session.weightStep, equipment: equipment))")
                            .monospacedDigit()
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                        Spacer(minLength: 0)
                        if let date = first.entry?.workout?.startedAt {
                            Text(SetFormat.day(date))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("lastSessionHint")

                if expanded {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(session.lastSession.enumerated()), id: \.offset) { index, set in
                            HStack(spacing: 10) {
                                Text(index + 1, format: .number)
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 18, alignment: .leading)
                                Text(
                                    SetFormat.summaryWithUnit(
                                        set.snapshot, unit: session.unit, step: session.weightStep, equipment: equipment))
                                if let badge = set.setType.badge {
                                    Text(badge).foregroundStyle(.tertiary)
                                }
                                if let rpe = set.rpe {
                                    Text("RPE \(rpe.label)").foregroundStyle(.tertiary)
                                }
                            }
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.horizontal)
            .onChange(of: session.selectedExerciseID) { expanded = false }
        }
    }
}
