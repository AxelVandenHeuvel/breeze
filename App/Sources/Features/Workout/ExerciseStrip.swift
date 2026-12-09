import SwiftUI

/// The workout's exercises in a horizontal row. Tap to switch, long-press to
/// reorder or remove, "+" to add.
struct ExerciseStrip: View {
    let session: WorkoutSession
    let onAdd: () -> Void
    let onRemove: (String) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Array(session.exerciseIDs.enumerated()), id: \.element) { index, id in
                        chip(for: id, at: index)
                    }
                    Button(action: onAdd) {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Color(.tertiarySystemFill)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add movement")
                    .accessibilityIdentifier("addExerciseButton")
                }
                .padding(.horizontal)
            }
            .scrollIndicators(.hidden)
            .onChange(of: session.selectedExerciseID, initial: true) { _, id in
                guard let id else { return }
                withAnimation(.snappy) { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .frame(height: 44)
    }

    private func chip(for id: String, at index: Int) -> some View {
        let isSelected = id == session.selectedExerciseID
        let count = session.setCount(for: id)
        let ids = session.exerciseIDs
        return Button {
            session.select(id)
        } label: {
            HStack(spacing: 6) {
                Text(session.library.name(for: id))
                    .lineLimit(1)
                if count > 0 {
                    Text(count, format: .number)
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(isSelected ? Color.white.opacity(0.25) : Color(.quaternarySystemFill)))
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? Color.white : .primary)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Capsule().fill(isSelected ? Color.accentColor : Color(.tertiarySystemFill)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .id(id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(Text("^[\(count) set](inflect: true)"))
        .draggable(id)
        .dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first, dragged != id, ids.contains(dragged) else { return false }
            withAnimation(.snappy) { session.moveExercise(dragged, to: index) }
            return true
        }
        .contextMenu {
            if index > 0 {
                Button("Move Left", systemImage: "arrow.left") {
                    withAnimation(.snappy) { session.moveExercise(id, to: index - 1) }
                }
            }
            if index < ids.count - 1 {
                Button("Move Right", systemImage: "arrow.right") {
                    withAnimation(.snappy) { session.moveExercise(id, to: index + 1) }
                }
            }
            Button("Remove", systemImage: "trash", role: .destructive) {
                onRemove(id)
            }
        }
    }
}
