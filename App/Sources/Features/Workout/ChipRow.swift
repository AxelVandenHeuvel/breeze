import BreezeKit
import SwiftUI

/// Set type, RPE and note for the next set.
struct ChipRow: View {
    @Bindable var session: WorkoutSession
    let hapticsEnabled: Bool

    @State private var choosingRPE = false
    @State private var editingNote = false
    @State private var noteDraft = ""

    var body: some View {
        Group {
            if choosingRPE {
                RPEPicker(rpe: $session.rpe, hapticsEnabled: hapticsEnabled) {
                    choosingRPE = false
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                chips
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.2), value: choosingRPE)
        .frame(height: 44)
        .alert("Note", isPresented: $editingNote) {
            TextField("Paused reps, belt, tempo…", text: $noteDraft)
            Button("Save") {
                let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                session.note = trimmed.isEmpty ? nil : trimmed
            }
            if session.note != nil {
                Button("Remove", role: .destructive) { session.note = nil }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The note carries forward to the next set.")
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            Chip(isActive: session.setType != .working) {
                session.setType = session.setType.next
            } label: {
                Text(session.setType.label)
            }
            .accessibilityIdentifier("setTypeChip")
            .accessibilityHint("Changes the set type")
            .sensoryFeedback(.selection, trigger: session.setType) { _, _ in hapticsEnabled }

            Chip(isActive: session.rpe != nil) {
                choosingRPE = true
            } label: {
                if let rpe = session.rpe {
                    Text("RPE \(rpe.label)")
                } else {
                    Text("RPE")
                }
            }
            .accessibilityIdentifier("rpeChip")

            Chip(isActive: session.note != nil) {
                noteDraft = session.note ?? ""
                editingNote = true
            } label: {
                Label {
                    Text(session.note ?? String(localized: "Note"))
                } icon: {
                    Image(systemName: "text.bubble")
                }
                .labelStyle(.titleAndIcon)
            }
            .accessibilityIdentifier("noteChip")
        }
        .frame(maxWidth: .infinity)
    }
}

/// A capsule button in the chip row.
private struct Chip<Label: View>: View {
    let isActive: Bool
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: action) {
            label
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minWidth: 64, minHeight: 40)
                .foregroundStyle(isActive ? Color.accentColor : .primary)
                .background(
                    Capsule().fill(isActive ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemFill))
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Tap a value or drag across the strip to choose an RPE.
private struct RPEPicker: View {
    @Binding var rpe: RPE?
    let hapticsEnabled: Bool
    let done: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button {
                rpe = nil
                done()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color(.tertiarySystemFill)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear RPE")

            GeometryReader { geometry in
                let width = geometry.size.width / CGFloat(RPE.all.count)
                HStack(spacing: 0) {
                    ForEach(RPE.all, id: \.self) { value in
                        Text(value.label)
                            .font(.subheadline.weight(value == rpe ? .bold : .medium))
                            .monospacedDigit()
                            .foregroundStyle(value == rpe ? Color.white : .primary)
                            .frame(width: width, height: 40)
                            .background {
                                if value == rpe {
                                    Capsule().fill(Color.accentColor)
                                }
                            }
                    }
                }
                .background(Capsule().fill(Color(.tertiarySystemFill)))
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let index = Int(value.location.x / width)
                            rpe = RPE.all[min(max(index, 0), RPE.all.count - 1)]
                        }
                        .onEnded { _ in
                            done()
                        }
                )
            }
            .frame(height: 40)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("RPE")
            .accessibilityValue(rpe.map { "\($0.label), \($0.repsInReserve.formatted()) in reserve" } ?? String(localized: "None"))
            .accessibilityAdjustableAction { direction in
                let all = RPE.all
                let index = rpe.flatMap(all.firstIndex(of:)) ?? (direction == .increment ? -1 : all.count)
                let next = index + (direction == .increment ? 1 : -1)
                if all.indices.contains(next) { rpe = all[next] }
            }
        }
        .overlay(alignment: .top) {
            if let rpe {
                Text("\(rpe.repsInReserve.formatted()) in reserve")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .offset(y: -16)
                    .accessibilityHidden(true)
            }
        }
        .sensoryFeedback(trigger: rpe) { _, _ in hapticsEnabled ? .selection : nil }
    }
}
