import BreezeKit
import SwiftUI

/// The workout's exercises top to bottom, each with its sets beside it.
/// The selected exercise opens up to show its sets as rows: tap one to edit
/// it, swipe to delete. Tap another exercise to switch, long-press to
/// reorder or remove, "Add movement" at the end.
struct ExerciseList: View {
    let session: WorkoutSession
    let onAdd: () -> Void
    let onRemove: (String) -> Void

    var body: some View {
        let ids = session.exerciseIDs
        ScrollViewReader { proxy in
            List {
                ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                    header(for: id, at: index, of: ids)
                    if id == session.selectedExerciseID {
                        selectedSets(for: id)
                    }
                }
                addRow
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .contentMargins(.top, 0, for: .scrollContent)
            .contentMargins(.bottom, 16, for: .scrollContent)
            // Rows scrolling past the bottom fade out instead of being cut.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 20)
                }
            }
            // The list opens at the top, so on appearing it only scrolls when
            // the selection is further down (for example, reopening the editor
            // of an ended workout).
            .onChange(
                of: ScrollTarget(exerciseID: session.selectedExerciseID, setCount: session.currentSets.count),
                initial: true
            ) { old, new in
                if old == new, new.exerciseID == ids.first { return }
                if old.exerciseID == new.exerciseID, old.setCount != new.setCount {
                    guard let last = session.currentSets.last else { return }
                    withAnimation(.snappy) { proxy.scrollTo(last.persistentModelID, anchor: .bottom) }
                } else if let id = new.exerciseID {
                    withAnimation(.snappy) { proxy.scrollTo(id, anchor: .top) }
                }
            }
        }
    }

    /// What the list scrolls to: the selected exercise when it changes, or
    /// its last set when a set is logged or deleted.
    private struct ScrollTarget: Equatable {
        let exerciseID: String?
        let setCount: Int
    }

    // MARK: Exercise rows

    private func header(for id: String, at index: Int, of ids: [String]) -> some View {
        let isSelected = id == session.selectedExerciseID
        let sets = session.sets(for: id)
        let name = session.library.name(for: id)
        let summary = SetFormat.compact(
            sets, unit: session.unit, step: session.library.weightStep(for: id, in: session.unit),
            equipment: session.library.equipment(for: id))
        return Button {
            withAnimation(.snappy) { session.select(id) }
        } label: {
            ExerciseHeaderLabel(name: name, setCount: sets.count, summary: summary, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .id(id)
        .listRowInsets(EdgeInsets(top: 10, leading: Self.contentInset, bottom: isSelected ? 2 : 10, trailing: Self.contentInset))
        .listRowSeparator(.hidden)
        .listRowBackground(groupBackground(isSelected ? .top : nil))
        .accessibilityLabel(name)
        .accessibilityValue(sets.isEmpty ? String(localized: "No sets yet") : summary)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isHeader] : [])
        .accessibilityIdentifier(isSelected ? "currentExerciseName" : "exerciseRow")
        .draggable(id)
        .dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first, dragged != id, ids.contains(dragged) else { return false }
            withAnimation(.snappy) { session.moveExercise(dragged, to: index) }
            return true
        }
        .contextMenu {
            if index > 0 {
                Button("Move Up", systemImage: "arrow.up") {
                    withAnimation(.snappy) { session.moveExercise(id, to: index - 1) }
                }
            }
            if index < ids.count - 1 {
                Button("Move Down", systemImage: "arrow.down") {
                    withAnimation(.snappy) { session.moveExercise(id, to: index + 1) }
                }
            }
            Button("Remove", systemImage: "trash", role: .destructive) {
                onRemove(id)
            }
        }
    }

    /// The selected exercise's sets, or a prompt when it has none yet.
    @ViewBuilder
    private func selectedSets(for id: String) -> some View {
        let sets = session.currentSets
        if sets.isEmpty {
            Text(session.lastSession.isEmpty ? "First time? Dial it in below." : "No sets yet")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .listRowInsets(EdgeInsets(top: 2, leading: Self.contentInset, bottom: 12, trailing: Self.contentInset))
                .listRowSeparator(.hidden)
                .listRowBackground(groupBackground(.bottom))
        } else {
            ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, set in
                setRow(set, number: index + 1, id: id, isLast: index == sets.count - 1)
                    .id(set.persistentModelID)
            }
        }
    }

    private func setRow(_ set: LoggedSet, number: Int, id: String, isLast: Bool) -> some View {
        let isEditing = session.editingSet == set
        return Button {
            if isEditing { session.cancelEdit() } else { session.beginEdit(set) }
        } label: {
            SetRowLabel(
                set: set, number: number, unit: session.unit, step: session.weightStep,
                equipment: session.library.equipment(for: id), isEditing: isEditing)
        }
        .buttonStyle(.plain)
        .listRowBackground(
            ZStack {
                groupBackground(isLast ? .bottom : .middle)
                if isEditing {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .padding(.horizontal, Self.cardInset + 6)
                        .padding(.vertical, 1)
                }
            }
        )
        .listRowInsets(EdgeInsets(top: 6, leading: Self.contentInset - 8, bottom: isLast ? 12 : 6, trailing: Self.contentInset + 8))
        .listRowSeparator(.hidden)
        .accessibilityIdentifier("setRow")
        .accessibilityHint("Edits this set")
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) {
                withAnimation { session.delete(set) }
            }
        }
    }

    private var addRow: some View {
        Button(action: onAdd) {
            Label("Add movement", systemImage: "plus")
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .listRowInsets(EdgeInsets(top: 12, leading: Self.contentInset, bottom: 12, trailing: Self.contentInset))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .accessibilityIdentifier("addExerciseButton")
    }

    // MARK: Selected group background

    /// The card's edges line up with the pad below it.
    private static let cardInset: CGFloat = 16
    /// Text sits this far in, inside the card.
    private static let contentInset: CGFloat = 30

    private enum GroupPosition { case top, middle, bottom }

    /// One rounded card behind the selected exercise and its sets, drawn a
    /// row at a time: round corners on top, square in the middle, round at
    /// the bottom.
    @ViewBuilder
    private func groupBackground(_ position: GroupPosition?) -> some View {
        if let position {
            let radius: CGFloat = 18
            UnevenRoundedRectangle(
                topLeadingRadius: position == .top ? radius : 0,
                bottomLeadingRadius: position == .bottom ? radius : 0,
                bottomTrailingRadius: position == .bottom ? radius : 0,
                topTrailingRadius: position == .top ? radius : 0,
                style: .continuous
            )
            .fill(Color(.secondarySystemBackground))
            .padding(.horizontal, Self.cardInset)
        } else {
            Color.clear
        }
    }
}

/// An exercise's name and set count, with its sets on one line underneath
/// unless it is selected and shows them as rows instead.
private struct ExerciseHeaderLabel: View {
    let name: String
    let setCount: Int
    let summary: String
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(name)
                    .font(isSelected ? .title3.weight(.bold) : .body.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                if setCount > 0 {
                    Text("^[\(setCount) set](inflect: true)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            if !isSelected {
                Text(setCount == 0 ? String(localized: "No sets yet") : summary)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(setCount == 0 ? .tertiary : .secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
