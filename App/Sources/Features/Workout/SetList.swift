import BreezeKit
import SwiftUI

/// The selected exercise's sets in this workout. Tap to edit, swipe to delete.
struct SetList: View {
    let session: WorkoutSession

    var body: some View {
        let sets = session.currentSets
        if sets.isEmpty {
            Text(session.lastSession.isEmpty ? "First time? Dial it in below." : "No sets yet")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                List {
                    ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, set in
                        row(set, number: index + 1)
                            .id(set.persistentModelID)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.vertical, 0, for: .scrollContent)
                .onChange(of: sets.count, initial: true) {
                    guard let last = sets.last else { return }
                    withAnimation { proxy.scrollTo(last.persistentModelID, anchor: .bottom) }
                }
            }
        }
    }

    private func row(_ set: LoggedSet, number: Int) -> some View {
        let isEditing = session.editingSet == set
        return Button {
            if isEditing { session.cancelEdit() } else { session.beginEdit(set) }
        } label: {
            SetRowLabel(session: session, set: set, number: number, isEditing: isEditing)
        }
        .buttonStyle(.plain)
        .listRowBackground(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isEditing ? Color.accentColor.opacity(0.12) : Color.clear)
                .padding(.horizontal, 8)
        )
        .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 20))
        .listRowSeparator(.hidden)
        .accessibilityIdentifier("setRow")
        .accessibilityHint("Edits this set")
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) {
                withAnimation { session.delete(set) }
            }
        }
    }
}

/// Set number, weight × reps, type and RPE badges, and the note.
private struct SetRowLabel: View {
    let session: WorkoutSession
    let set: LoggedSet
    let number: Int
    let isEditing: Bool

    var body: some View {
        let equipment = session.selectedExerciseID.map(session.library.equipment(for:)) ?? .other
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number, format: .number)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 22, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(SetFormat.summaryWithUnit(set.snapshot, unit: session.unit, step: session.weightStep, equipment: equipment))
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
