import SwiftUI
import SwiftData
import HarmoniqSyncShared

struct CreateProjectSheet: View {
    @Environment(\.appState) private var appState
    @Environment(\.dismiss) private var dismiss
    
    @State private var projectName = ""
    @FocusState private var isNameFieldFocused: Bool
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Project Name", text: $projectName)
                        .focused($isNameFieldFocused)
                        .accessibilityLabel("Project name")
                        .accessibilityHint("Enter a descriptive name for your sync project")
                } header: {
                    Text("Project Details")
                } footer: {
                    Text("Choose a descriptive name for your sync project")
                }
            }
            .navigationTitle("New Project")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .accessibilityLabel("Cancel project creation")
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        createProject()
                    }
                    .disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Create project")
                    .accessibilityHint("Creates a new sync project with the specified name")
                }
            }
            .onAppear {
                isNameFieldFocused = true
            }
        }
    }
    
    private func createProject() {
        guard let appState else { return }
        
        if appState.handleError({
            try appState.projectStore.createProject(name: projectName)
        }) != nil {
            dismiss()
        }
    }
}

#Preview {
    CreateProjectSheet()
        .modelContainer(try! PersistenceController.makeContainer(inMemory: true))
}
