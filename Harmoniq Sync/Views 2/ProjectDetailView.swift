import SwiftUI
import SwiftData
import HarmoniqSyncShared

struct ProjectDetailView: View {
    @Bindable var project: Project
    @Environment(\.appState) private var appState
    @State private var showingImportDialog = false
    @State private var isImporting = false
    @State private var importProgress: Double = 0.0
    @StateObject private var mediaImporter = MediaImporter()
    
    var body: some View {
        VStack(spacing: 0) {
            if isImporting {
                importProgressView
            } else if project.clips.isEmpty {
                emptyClipsState
            } else {
                clipsList
            }
        }
        .navigationTitle(project.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Import Media", systemImage: "plus") {
                    showingImportDialog = true
                }
                .disabled(isImporting)
                .accessibilityLabel("Import media files")
                .accessibilityHint("Opens a file picker to select audio or video files to add to this project")
            }
        }
        .fileImporter(
            isPresented: $showingImportDialog,
            allowedContentTypes: [.audio, .movie],
            allowsMultipleSelection: true
        ) { result in
            handleFileImport(result)
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers: providers)
        }
    }
    
    private var emptyClipsState: some View {
        VStack(spacing: 16) {
            Image(systemName: "waveform")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            
            VStack(spacing: 8) {
                Text("No Media Files")
                    .font(.title2)
                    .fontWeight(.semibold)
                
                Text("Import audio or video files to start synchronization")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Button("Import Files") {
                showingImportDialog = true
            }
            .buttonStyle(.primary)
            .accessibilityLabel("Import media files to sync")
            .accessibilityHint("Opens a file picker to select audio or video files")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers: providers)
        }
    }
    
    private var importProgressView: some View {
        VStack(spacing: 16) {
            ProgressView("Importing Media Files...", value: importProgress, total: 1.0)
                .progressViewStyle(.linear)
                .frame(maxWidth: 300)
            
            Text("Processing metadata and calculating checksums")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
    
    private var clipsList: some View {
        List {
            Section("Media Files") {
                ForEach(project.clips) { clip in
                    ClipRowView(clip: clip)
                }
                .onDelete(perform: deleteClips)
            }
            
            if !project.jobs.isEmpty {
                Section("Sync Jobs") {
                    ForEach(project.jobs) { job in
                        JobRowView(job: job)
                    }
                }
            }
        }
    }
    
    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            Task {
                await importFiles(urls)
            }
        case .failure(let error):
            appState?.showError(error)
        }
    }
    
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let supportedTypes = providers.filter { $0.canLoadObject(ofClass: URL.self) }
        guard !supportedTypes.isEmpty else { return false }
        
        Task {
            var urls: [URL] = []
            
            for provider in supportedTypes {
                do {
                    let url: URL = try await withCheckedThrowingContinuation { continuation in
                        _ = provider.loadObject(ofClass: URL.self) { (object, error) in
                            if let error = error {
                                continuation.resume(throwing: error)
                            } else if let url = object {
                                continuation.resume(returning: url)
                            } else {
                                continuation.resume(throwing: NSError(domain: "DropError", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load URL"]))
                            }
                        }
                    }
                    urls.append(url)
                } catch {
                    // Skip failed items
                    continue
                }
            }
            
            if !urls.isEmpty {
                await importFiles(urls)
            }
        }
        
        return true
    }
    
    private func importFiles(_ urls: [URL]) async {
        guard let appState else { return }
        
        // Filter to supported files only
        let supportedFiles = mediaImporter.filterSupportedFiles(urls)
        
        guard !supportedFiles.isEmpty else {
            appState.showError(MediaImportError.unsupportedFormat("No supported media files found"))
            return
        }
        
        isImporting = true
        importProgress = 0.0
        
        defer {
            isImporting = false
            importProgress = 0.0
        }
        
        do {
            var importedClips: [Clip] = []
            let totalFiles = supportedFiles.count
            
            for (index, url) in supportedFiles.enumerated() {
                // Update progress
                importProgress = Double(index) / Double(totalFiles)
                
                // Extract metadata
                let metadata = try await mediaImporter.extractMetadata(from: url)
                
                // Create security-scoped bookmark
                let bookmark = try BookmarkHelper.makeBookmark(for: url)
                
                // Create clip with metadata
                let clip = Clip(
                    fileURL: url,
                    bookmarkData: bookmark,
                    checksum: metadata.checksum,
                    durationSeconds: metadata.duration,
                    sampleRate: metadata.sampleRate,
                    channelCount: metadata.channelCount,
                    project: project
                )
                
                importedClips.append(clip)
            }
            
            // Complete progress
            importProgress = 1.0
            
            // Save all clips to database
            appState.handleError {
                for clip in importedClips {
                    appState.projectStore.modelContext.insert(clip)
                }
                project.updatedAt = .now
                try appState.projectStore.modelContext.save()
            }
            
        } catch {
            appState.showError(error)
        }
    }
    
    private func deleteClips(offsets: IndexSet) {
        guard let appState else { return }
        
        for index in offsets {
            let clip = project.clips[index]
            appState.handleError {
                try appState.projectStore.deleteClip(clip)
            }
        }
    }
}

struct ClipRowView: View {
    let clip: Clip
    
    var body: some View {
        HStack {
            Image(systemName: iconForFile)
                .foregroundStyle(colorForFile)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(clip.fileURL.lastPathComponent)
                    .font(.headline)
                    .lineLimit(1)
                
                HStack {
                    if let duration = clip.durationSeconds {
                        Text(formatDuration(duration))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    if let sampleRate = clip.sampleRate {
                        Text("\(sampleRate) Hz")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    if let channels = clip.channelCount {
                        Text("\(channels)ch")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    if let checksum = clip.checksum {
                        Text("✓")
                            .font(.caption2)
                            .foregroundStyle(.green)
                            .help("Checksum: \(String(checksum.prefix(8)))...")
                    }
                }
            }
            
            Spacer()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Media file \(clip.fileURL.lastPathComponent)")
        .accessibilityValue(accessibilityDescription)
    }
    
    private var iconForFile: String {
        let ext = clip.fileURL.pathExtension.lowercased()
        switch ext {
        case "mov", "mp4", "m4v", "avi", "mkv", "webm":
            return "video"
        default:
            return "waveform"
        }
    }
    
    private var colorForFile: Color {
        let ext = clip.fileURL.pathExtension.lowercased()
        switch ext {
        case "mov", "mp4", "m4v", "avi", "mkv", "webm":
            return .purple
        default:
            return .blue
        }
    }
    
    private func formatDuration(_ seconds: Double) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.minute, .second]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: seconds) ?? "\(Int(seconds))s"
    }
    
    private var accessibilityDescription: String {
        var description: [String] = []
        if let duration = clip.durationSeconds {
            description.append("Duration \(formatDuration(duration))")
        }
        if let sampleRate = clip.sampleRate {
            description.append("Sample rate \(sampleRate) hertz")
        }
        if let channels = clip.channelCount {
            let channelText = channels == 1 ? "mono" : channels == 2 ? "stereo" : "\(channels) channels"
            description.append(channelText)
        }
        if clip.checksum != nil {
            description.append("verified")
        }
        return description.joined(separator: ", ")
    }
}

struct JobRowView: View {
    let job: Job
    
    var body: some View {
        HStack {
            Image(systemName: statusIcon)
                .foregroundStyle(statusColor)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Sync Job")
                    .font(.headline)
                
                Text(job.startedAt, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            StatusBadge(text: job.status.rawValue.capitalized, color: statusColor)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sync job \(job.status.rawValue)")
        .accessibilityValue("Started \(job.startedAt.formatted(.relative(presentation: .named)))")
    }
    
    private var statusIcon: String {
        switch job.status {
        case .queued: return "clock"
        case .running: return "gear"
        case .done: return "checkmark.circle"
        case .failed: return "exclamationmark.triangle"
        }
    }
    
    private var statusColor: Color {
        switch job.status {
        case .queued: return AppTheme.warningColor
        case .running: return AppTheme.primaryColor
        case .done: return AppTheme.successColor
        case .failed: return AppTheme.errorColor
        }
    }
}

#Preview {
    let container = try! PersistenceController.makeContainer(inMemory: true)
    let context = ModelContext(container)
    
    let project = Project(name: "Sample Project")
    context.insert(project)
    try! context.save()
    
    return ProjectDetailView(project: project)
        .modelContainer(container)
}

#Preview("With Content") {
    let container = try! PersistenceController.makeContainer(inMemory: true)
    let context = ModelContext(container)
    
    let project = Project(name: "Wedding Video")
    let clip1 = Clip(fileURL: URL(fileURLWithPath: "/path/to/camera1.mov"), project: project)
    let clip2 = Clip(fileURL: URL(fileURLWithPath: "/path/to/audio.wav"), project: project)
    let job = Job(status: .done, project: project)
    
    context.insert(project)
    context.insert(clip1)
    context.insert(clip2)
    context.insert(job)
    try! context.save()
    
    return ProjectDetailView(project: project)
        .modelContainer(container)
}
