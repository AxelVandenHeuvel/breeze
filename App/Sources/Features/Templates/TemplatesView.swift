import BreezeKit
import SwiftData
import SwiftUI

/// The Templates tab: your split, one template per row. Tap to edit, "+" to
/// make a new one, swipe to delete.
struct TemplatesView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutTemplate> { $0.archivedAt == nil }) private var templates: [WorkoutTemplate]
    @State private var editing: EditorTarget?
    @State private var pendingDeletion: WorkoutTemplate?
    @State private var saveFailed = false

    /// What the editor sheet is open for.
    private enum EditorTarget: Identifiable {
        case new
        case existing(WorkoutTemplate)

        /// Nil for a new template.
        var id: PersistentIdentifier? {
            switch self {
            case .new: nil
            case .existing(let template): template.persistentModelID
            }
        }
    }

    private var sorted: [WorkoutTemplate] {
        templates.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var store: TemplateStore {
        TemplateStore(context: context)
    }

    var body: some View {
        NavigationStack {
            Group {
                if templates.isEmpty {
                    ContentUnavailableView {
                        Label("No templates yet", systemImage: "list.bullet.rectangle")
                    } description: {
                        Text("Save your split, like Push, Pull and Legs, to start a workout in one tap.")
                    } actions: {
                        Button("New Template") { editing = .new }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("emptyNewTemplateButton")
                    }
                } else {
                    List {
                        ForEach(sorted) { template in
                            Button {
                                editing = .existing(template)
                            } label: {
                                TemplateRow(template: template)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("template-\(template.name)")
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    pendingDeletion = template
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Templates")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Template", systemImage: "plus") { editing = .new }
                        .accessibilityIdentifier("newTemplateButton")
                }
            }
        }
        .sheet(item: $editing) { target in
            switch target {
            case .new:
                TemplateEditor(
                    title: "New Template",
                    initial: (try? store.newDraft()) ?? TemplateDraft(name: "", color: .blue, exerciseIDs: []),
                    takenColors: colors(excluding: nil),
                    onSave: { try store.create($0) })
            case .existing(let template):
                TemplateEditor(
                    title: "Edit Template", initial: template.draft, takenColors: colors(excluding: template),
                    onSave: { try store.update(template, with: $0) },
                    onDelete: { try store.archive(template) })
            }
        }
        .confirmationDialog(
            deletionTitle, isPresented: isConfirmingDeletion, titleVisibility: .visible, presenting: pendingDeletion
        ) { template in
            Button("Delete Template", role: .destructive) {
                do { try store.archive(template) } catch { saveFailed = true }
            }
        } message: { _ in
            Text("Past workouts keep its name and color.")
        }
        .alert("Couldn't delete the template", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again.")
        }
    }

    /// Colors used by templates other than `template`.
    private func colors(excluding template: WorkoutTemplate?) -> Set<TemplateColor> {
        Set(templates.filter { $0 != template }.map(\.color))
    }

    private var deletionTitle: String {
        String(localized: "Delete \(pendingDeletion?.name ?? "")?")
    }

    private var isConfirmingDeletion: Binding<Bool> {
        Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
    }
}
