import BreezeKit
import SwiftUI

/// The thumb pad: drag vertically for weight, horizontally for reps.
struct PadView: View {
    let session: WorkoutSession
    let hapticsEnabled: Bool

    @State private var tracker: PadTracker?
    @State private var tick = 0
    @State private var milestoneTick = 0

    private var activeAxis: PadTracker.Axis? { tracker?.axis }

    private var equipment: Equipment {
        session.selectedExerciseID.map(session.library.equipment(for:)) ?? .other
    }

    private var weightText: String {
        SetFormat.weight(session.pad.weight, unit: session.unit, step: session.weightStep, equipment: equipment)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(Color(.secondarySystemBackground))
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(activeAxis == nil ? 0 : 0.35), lineWidth: 2)

            VStack(spacing: 4) {
                Image(systemName: "chevron.compact.up")
                    .foregroundStyle(axisColor(.weight))
                weightLabel
                Image(systemName: "chevron.compact.down")
                    .foregroundStyle(axisColor(.weight))
                    .padding(.bottom, 10)
                repsLabel
            }
            .font(.title2)
            .imageScale(.large)
        }
        .contentShape(.rect(cornerRadius: 32))
        .gesture(drag)
        .animation(.snappy(duration: 0.15), value: activeAxis)
        .sensoryFeedback(trigger: tick) { _, _ in hapticsEnabled ? .selection : nil }
        .sensoryFeedback(trigger: milestoneTick) { _, _ in hapticsEnabled ? .impact(weight: .medium, intensity: 0.9) : nil }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("pad")
        .accessibilityLabel("Weight and reps")
        .accessibilityValue(accessibilityValue)
        .accessibilityHint("Swipe up or down to change the weight. Use actions to change reps.")
        .accessibilityAdjustableAction { direction in
            session.adjustWeight(bySteps: direction == .increment ? 1 : -1)
        }
        .accessibilityAction(named: "More reps") { session.adjustReps(bySteps: 1) }
        .accessibilityAction(named: "Fewer reps") { session.adjustReps(bySteps: -1) }
    }

    private var weightLabel: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(weightText)
                .font(.system(size: 64, weight: .semibold, design: .rounded))
                .contentTransition(.numericText(value: session.displayWeight))
            if SetFormat.showsUnit(session.pad.weight, equipment: equipment) {
                Text(session.unit.symbol)
                    .font(.title2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .foregroundStyle(activeAxis == .weight ? Color.accentColor : .primary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityIdentifier("padWeight")
    }

    private var repsLabel: some View {
        HStack(spacing: 18) {
            Image(systemName: "chevron.compact.left")
                .foregroundStyle(axisColor(.reps))
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(session.pad.reps, format: .number)
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .contentTransition(.numericText(value: Double(session.pad.reps)))
                    .foregroundStyle(activeAxis == .reps ? Color.accentColor : .primary)
                Text(session.pad.reps == 1 ? "rep" : "reps")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .accessibilityIdentifier("padReps")
            Image(systemName: "chevron.compact.right")
                .foregroundStyle(axisColor(.reps))
        }
    }

    private func axisColor(_ axis: PadTracker.Axis) -> some ShapeStyle {
        activeAxis == axis ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary)
    }

    private var accessibilityValue: String {
        let unitText = SetFormat.showsUnit(session.pad.weight, equipment: equipment) ? " \(session.unit.symbol)" : ""
        return String(localized: "\(weightText)\(unitText), \(session.pad.reps) reps")
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                var current = tracker ?? PadTracker()
                let steps = current.update(
                    translationX: value.translation.width, translationY: value.translation.height,
                    velocityX: value.velocity.width, velocityY: value.velocity.height)
                tracker = current
                guard steps != 0, let axis = current.axis else { return }
                apply(steps: steps, on: axis)
            }
            .onEnded { _ in tracker = nil }
    }

    /// Applies steps one at a time so each gets its own haptic tick and
    /// milestones are never skipped.
    private func apply(steps: Int, on axis: PadTracker.Axis) {
        let direction = steps > 0 ? 1 : -1
        withAnimation(.snappy(duration: 0.12)) {
            for _ in 0..<abs(steps) {
                switch axis {
                case .weight:
                    guard session.adjustWeight(bySteps: direction) else { return }
                    if PadValues.isWeightMilestone(session.displayWeight, step: session.weightStep) {
                        milestoneTick += 1
                    } else {
                        tick += 1
                    }
                case .reps:
                    guard session.adjustReps(bySteps: direction) else { return }
                    if PadValues.isRepsMilestone(session.pad.reps) {
                        milestoneTick += 1
                    } else {
                        tick += 1
                    }
                }
            }
        }
    }
}
