import BreezeKit
import SwiftData
import SwiftUI

/// Edits a template's name, color and exercise list. Nothing is saved until
/// Save, and saving never changes past workouts.
struct TemplateEditor: View {
    let title: LocalizedStringKey
    let initial: TemplateDraft
    /// Colors other templates use, marked so a split stays easy to tell apart.
    let takenColors: Set<TemplateColor>
    let onSave: (TemplateDraft) throws -> Void
    var onDelete: (() throws -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.exerciseLibrary) private var library
    @State private var draft: TemplateDraft
    @State private var addingExercise = false
    @State private var confirmingDelete = false
    @State private var confirmingDiscard = false
    @State private var saveFailed = false
    @FocusState private var nameFocused: Bool

    init(
        title: LocalizedStringKey, initial: TemplateDraft, takenColors: Set<TemplateColor>,
        onSave: @escaping (TemplateDraft) throws -> Void, onDelete: (() throws -> Void)? = nil
    ) {
        self.title = title
        self.initial = initial
        self.takenColors = takenColors
        self.onSave = onSave
        self.onDelete = onDelete
        _draft = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Name, like Push or Legs", text: $draft.name)
                        .font(.title3.weight(.semibold))
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .accessibilityIdentifier("templateNameField")
                }
                Section("Color") {
                    ColorGrid(selection: $draft.color, taken: takenColors)
                        .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
                }
                Section {
                    ForEach(draft.exerciseIDs, id: \.self) { id in
                        Text(library.name(for: id))
                            .accessibilityIdentifier("templateExercise")
                    }
                    .onMove { draft.exerciseIDs.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { draft.exerciseIDs.remove(atOffsets: $0) }
                    Button {
                        addingExercise = true
                    } label: {
                        Label("Add Exercise", systemImage: "plus")
                    }
                    .accessibilityIdentifier("templateAddExerciseButton")
                } header: {
                    Text("Exercises")
                } footer: {
                    Text("Starting this template copies these exercises into the workout, in this order.")
                }
                if let onDelete {
                    Section {
                        Button("Delete Template", role: .destructive) { confirmingDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                    .confirmationDialog("Delete this template?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("Delete Template", role: .destructive) { perform(onDelete) }
                    } message: {
                        Text("Past workouts keep its name and color.")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) {
                        if draft == initial { dismiss() } else { confirmingDiscard = true }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { perform { try onSave(draft) } }
                        .disabled(!draft.canSave)
                        .accessibilityIdentifier("saveTemplateButton")
                }
            }
            .sheet(isPresented: $addingExercise) {
                ExercisePicker(suggestions: suggestions, current: Set(draft.exerciseIDs)) { id in
                    if !draft.exerciseIDs.contains(id) { draft.exerciseIDs.append(id) }
                }
            }
            .alert("Couldn't save the template", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Please try again.")
            }
            .onAppear { if initial.name.isEmpty { nameFocused = true } }
        }
        .interactiveDismissDisabled(draft != initial)
    }

    /// Recent exercises that follow the last one in the list.
    private var suggestions: [String] {
        WorkoutStore(context: context).exerciseSuggestions(current: draft.exerciseIDs.last, excluding: Set(draft.exerciseIDs))
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}

/// The 12 template colors. Colors other templates use get a small dot, so
/// picking a fresh one keeps the calendar easy to read.
private struct ColorGrid: View {
    @Binding var selection: TemplateColor
    let taken: Set<TemplateColor>

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 6), spacing: 14) {
            ForEach(TemplateColor.allCases, id: \.self) { color in
                let isSelected = color == selection
                let mark: Color = color.hex.wantsDarkMark(inDarkMode: colorScheme == .dark) ? .black.opacity(0.75) : .white
                Button {
                    selection = color
                } label: {
                    ZStack {
                        Circle()
                            .fill(Color(color.hex))
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.body.weight(.bold))
                                .foregroundStyle(mark)
                        } else if taken.contains(color) {
                            Circle()
                                .fill(mark.opacity(0.85))
                                .frame(width: 8, height: 8)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .padding(3)
                    .overlay {
                        if isSelected {
                            Circle().strokeBorder(Color(color.hex), lineWidth: 2)
                        }
                    }
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(color.label))
                .accessibilityValue(taken.contains(color) ? Text("Used by another template") : Text(""))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("color-\(color.rawValue)")
            }
        }
    }
}
