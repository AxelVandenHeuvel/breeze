import BreezeKit
import SwiftData
import SwiftUI

/// Picks an exercise: suggestions first, then search across the catalog,
/// custom exercises and alternative names. Can create a custom exercise.
struct ExercisePicker: View {
    let suggestions: [String]
    /// Exercises already in the workout, marked with a checkmark.
    let current: Set<String>
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.exerciseLibrary) private var library
    @State private var query = ""
    @State private var creatingCustom = false
    @FocusState private var searchFocused: Bool

    private var results: [CatalogExercise] {
        library.index.search(query)
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty, !suggestions.isEmpty {
                    Section("Suggested") {
                        ForEach(suggestions, id: \.self) { id in
                            if let exercise = library.exercise(id: id) { row(exercise) }
                        }
                    }
                }
                Section(query.isEmpty ? "All exercises" : "Results") {
                    ForEach(results) { row($0) }
                }
                Section {
                    Button {
                        creatingCustom = true
                    } label: {
                        Label(
                            query.isEmpty ? String(localized: "Create custom exercise") : String(localized: "Create “\(query)”"),
                            systemImage: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("createCustomExerciseButton")
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .searchFocused($searchFocused)
            .navigationTitle("Add movement")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
            .sheet(isPresented: $creatingCustom) {
                CustomExerciseForm(initialName: query) { id in
                    pick(id)
                }
            }
        }
    }

    private func row(_ exercise: CatalogExercise) -> some View {
        Button {
            pick(exercise.id)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .foregroundStyle(.primary)
                    Text(exercise.equipment.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if current.contains(exercise.id) {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel("In this workout")
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("exercise-\(exercise.id)")
    }

    private func pick(_ id: String) {
        // Lower the keyboard first, so it doesn't leave with the sheet
        // halfway through its own animation.
        searchFocused = false
        onPick(id)
        dismiss()
    }
}

/// Creates a custom exercise: name and equipment. Alternative names and
/// weight steps are edited later in the exercise library.
struct CustomExerciseForm: View {
    let initialName: String
    let onCreate: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.exerciseLibrary) private var library
    @State private var name = ""
    @State private var equipment = Equipment.barbell
    @FocusState private var nameFocused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// An existing exercise with this name or alternative name.
    private var existing: CatalogExercise? {
        trimmedName.isEmpty ? nil : library.index.resolve(trimmedName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .focused($nameFocused)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit(create)
                    Picker("Equipment", selection: $equipment) {
                        ForEach(Equipment.allCases, id: \.self) { Text($0.label) }
                    }
                } footer: {
                    if let existing {
                        Text("“\(existing.name)” already exists. Pick it instead, or use a different name.")
                    }
                }
            }
            .navigationTitle("New exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: create)
                        .disabled(trimmedName.isEmpty || existing != nil)
                }
            }
            .onAppear {
                name = initialName
                nameFocused = true
            }
        }
        .presentationDetents([.medium])
    }

    private func create() {
        guard !trimmedName.isEmpty, existing == nil else { return }
        let exercise = CustomExercise(name: trimmedName, equipment: equipment, createdAt: .now)
        context.insert(exercise)
        try? context.save()
        onCreate(exercise.exerciseID)
        dismiss()
    }
}

extension Equipment {
    var label: LocalizedStringResource {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .machine: "Machine"
        case .cable: "Cable"
        case .bodyweight: "Bodyweight"
        case .other: "Other"
        }
    }
}
