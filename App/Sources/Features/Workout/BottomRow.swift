import FoundationModels
import SwiftUI

/// "Log set" under the thumb, with the mic beside it. Mirrors for the left hand.
struct BottomRow: View {
    let session: WorkoutSession
    let hand: Hand

    var body: some View {
        GeometryReader { geometry in
            let spacing: CGFloat = 10
            let logWidth = (geometry.size.width - spacing) * 0.75
            HStack(spacing: spacing) {
                if hand == .left {
                    logButton.frame(width: logWidth)
                    secondaryButton
                } else {
                    secondaryButton
                    logButton.frame(width: logWidth)
                }
            }
        }
        .frame(height: 60)
    }

    private var isEditing: Bool { session.editingSet != nil }

    private var logButton: some View {
        Button {
            withAnimation(.snappy) { session.logSet() }
        } label: {
            Text(isEditing ? "Save set" : "Log set")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule())
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .disabled(session.selectedExerciseID == nil)
        .accessibilityIdentifier("logSetButton")
    }

    @ViewBuilder private var secondaryButton: some View {
        if isEditing {
            Button {
                withAnimation(.snappy) { session.cancelEdit() }
            } label: {
                Image(systemName: "xmark")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Capsule())
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityLabel("Cancel editing")
        } else {
            MicButton()
        }
    }
}

/// Opens natural-language logging. Without Apple Intelligence it looks
/// disabled and explains the requirement when tapped.
struct MicButton: View {
    @State private var message: MicMessage?

    private var availability: SystemLanguageModel.Availability {
        SystemLanguageModel.default.availability
    }

    private var isShowingMessage: Binding<Bool> {
        Binding(get: { message != nil }, set: { if !$0 { message = nil } })
    }

    var body: some View {
        let isAvailable = availability == .available
        Button {
            message = isAvailable ? .comingSoon : .unavailable(availability)
        } label: {
            Image(systemName: isAvailable ? "mic.fill" : "mic.slash")
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule())
                .opacity(isAvailable ? 1 : 0.45)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("Speak or type sets")
        .accessibilityIdentifier("micButton")
        .alert(message?.title ?? "", isPresented: isShowingMessage, presenting: message) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message.body)
        }
    }
}

private enum MicMessage: Identifiable {
    case comingSoon
    case unavailable(SystemLanguageModel.Availability)

    var id: String { title }

    var title: String {
        switch self {
        case .comingSoon: String(localized: "Voice logging is on the way")
        case .unavailable: String(localized: "Needs Apple Intelligence")
        }
    }

    var body: String {
        switch self {
        case .comingSoon:
            return String(localized: "Speaking and typing sets arrives in a later build.")
        case .unavailable(let availability):
            let requirement = String(localized: "Speaking and typing sets uses Apple Intelligence on iOS 26 or later.")
            guard case .unavailable(let reason) = availability else { return requirement }
            switch reason {
            case .deviceNotEligible:
                return requirement + " " + String(localized: "This device doesn't support it, but everything else in Breeze works.")
            case .appleIntelligenceNotEnabled:
                return requirement + " " + String(localized: "Turn it on in Settings > Apple Intelligence & Siri.")
            case .modelNotReady:
                return String(localized: "Apple Intelligence is still getting ready. Try again in a little while.")
            @unknown default:
                return requirement
            }
        }
    }
}

/// "Logged 225 × 8 · Undo", shown for about 5 seconds after each set.
struct UndoBanner: View {
    let session: WorkoutSession

    static let duration: Duration = .seconds(5)

    var body: some View {
        if let set = session.undoableSet, let exerciseID = set.entry?.exerciseID {
            let equipment = session.library.equipment(for: exerciseID)
            let step = session.library.weightStep(for: exerciseID, in: session.unit)
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(
                    "Logged \(SetFormat.summaryWithUnit(set.snapshot, unit: session.unit, step: step, equipment: equipment))"
                )
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .lineLimit(1)
                Spacer(minLength: 0)
                Button("Undo") {
                    withAnimation(.snappy) { session.undo() }
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("undoButton")
            }
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .frame(height: 44)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: session.undoGeneration) {
                let generation = session.undoGeneration
                // A cancelled timer means the banner left the screen early; leave it be.
                guard (try? await Task.sleep(for: Self.duration)) != nil else { return }
                withAnimation(.snappy) { session.expireUndo(generation: generation) }
            }
        }
    }
}
