import SwiftUI
import SwiftData
import HarmoniqSyncShared

struct ProjectListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Project.updatedAt, order: .reverse) private var projects: [Project]
    @State private var showingCreateProject = false
    @State private var selectedProject: Project?
    
    var body: some View {
        NavigationSplitView {
            Group {
                if projects.isEmpty {
                    emptyState
                } else {
                    projectList
                }
            }
            .navigationTitle("Projects")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Project", systemImage: "plus") {
                        showingCreateProject = true
                    }
                    .accessibilityLabel("Create new project")
                    .accessibilityHint("Opens a dialog to create a new sync project")
                }
            }
            .sheet(isPresented: $showingCreateProject) {
                CreateProjectSheet()
            }
        } detail: {
            if let selectedProject {
                ProjectDetailView(project: selectedProject)
            } else {
                ContentUnavailableView(
                    "Select a Project",
                    systemImage: "folder",
                    description: Text("Choose a project from the sidebar to view its details")
                )
            }
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            
            VStack(spacing: 8) {
                Text("No Projects")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Create your first project to get started with audio synchronization")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Button("Create Project") {
                showingCreateProject = true
            }
            .buttonStyle(.primary)
            .accessibilityLabel("Create your first project")
            .accessibilityHint("Opens a dialog to create a new sync project")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    private var projectList: some View {
        List(projects, selection: $selectedProject) { project in
            ProjectRowView(project: project)
                .tag(project)
        }
        .listStyle(.sidebar)
    }
}

struct ProjectRowView: View {
    let project: Project
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(project.name)
                    .font(.headline)
                    .lineLimit(1)
                
                Spacer()
                
                if !project.clips.isEmpty {
                    Label("\(project.clips.count)", systemImage: "film")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            
            HStack {
                Text(project.updatedAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                if !project.jobs.isEmpty {
                    let runningJobs = project.jobs.filter { $0.status == .running }.count
                    let completedJobs = project.jobs.filter { $0.status == .done }.count
                    
                    if runningJobs > 0 {
                        StatusBadge(text: "\(runningJobs) running", color: AppTheme.warningColor)
                    } else if completedJobs > 0 {
                        StatusBadge(text: "\(completedJobs) synced", color: AppTheme.successColor)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Project \(project.name)")
        .accessibilityValue(accessibilityDescription)
    }
    
    private var accessibilityDescription: String {
        var description = "Last updated \(project.updatedAt.formatted(.relative(presentation: .named)))"
        if !project.clips.isEmpty {
            description += ", \(project.clips.count) media files"
        }
        if !project.jobs.isEmpty {
            let runningJobs = project.jobs.filter { $0.status == .running }.count
            let completedJobs = project.jobs.filter { $0.status == .done }.count
            if runningJobs > 0 {
                description += ", \(runningJobs) jobs running"
            } else if completedJobs > 0 {
                description += ", \(completedJobs) jobs completed"
            }
        }
        return description
    }
}

#Preview {
    ProjectListView()
        .modelContainer(try! PersistenceController.makeContainer(inMemory: true))
}

#Preview("With Projects") {
    let container = try! PersistenceController.makeContainer(inMemory: true)
    let context = ModelContext(container)
    
    let project1 = Project(name: "Wedding Ceremony")
    let project2 = Project(name: "Podcast Episode 42")
    context.insert(project1)
    context.insert(project2)
    
    try! context.save()
    
    return ProjectListView()
        .modelContainer(container)
}
