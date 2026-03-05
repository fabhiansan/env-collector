import SwiftUI

enum ViewMode: String, CaseIterable {
    case scan = "Live Scan"
    case database = "Saved (SQLite)"
}

struct ContentView: View {
    @StateObject private var scanner = EnvScanner()
    @State private var selectedProject: Project?
    @State private var selectedFile: EnvFile?
    @State private var showAlert = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var viewMode: ViewMode = .scan
    @State private var savedProjects: [Project] = []

    private let db = DatabaseManager.shared

    var currentProjects: [Project] {
        viewMode == .scan ? scanner.projects : savedProjects
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            if let project = selectedProject {
                projectDetail(project)
            } else {
                ContentUnavailableView("Select a Project", systemImage: "folder", description: Text("Choose a project from the sidebar"))
            }
        } detail: {
            if let file = selectedFile {
                fileDetail(file)
            } else {
                ContentUnavailableView("Select a File", systemImage: "doc.text", description: Text("Choose an env file to view its contents"))
            }
        }
        .navigationTitle("Env Collector")
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("Mode", selection: $viewMode) {
                    ForEach(ViewMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: viewMode) {
                    selectedProject = nil
                    selectedFile = nil
                    if viewMode == .database {
                        loadFromDB()
                    }
                }
            }

            ToolbarItem(placement: .primaryAction) {
                if viewMode == .scan {
                    Button("Scan", systemImage: "arrow.clockwise") {
                        scanDefault()
                    }
                    .disabled(scanner.isScanning)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                if viewMode == .scan {
                    Button("Scan Folder...", systemImage: "folder.badge.questionmark") {
                        pickFolder()
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                if viewMode == .scan {
                    Button("Save to DB", systemImage: "externaldrive.fill.badge.plus") {
                        saveToDB()
                    }
                    .disabled(scanner.projects.isEmpty)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                if viewMode == .database {
                    Button("Reveal DB File", systemImage: "doc.zipper") {
                        NSWorkspace.shared.selectFile(db.dbFilePath, inFileViewerRootedAtPath: "")
                    }
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Export Files", systemImage: "square.and.arrow.up") {
                    exportAll()
                }
                .disabled(currentProjects.isEmpty)
            }
        }
        .alert(alertTitle, isPresented: $showAlert) {
            Button("OK") {}
        } message: {
            Text(alertMessage)
        }
        .onAppear {
            scanDefault()
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $selectedProject) {
            if viewMode == .scan && scanner.isScanning {
                ProgressView("Scanning...")
                    .padding()
            }

            if viewMode == .database {
                let stats = db.stats()
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("\(stats.projects) projects", systemImage: "folder.fill")
                        Label("\(stats.files) env files", systemImage: "doc.fill")
                        Label("DB size: \(stats.dbSize)", systemImage: "internaldrive")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                } header: {
                    Text("Database")
                }
            }

            Section("\(viewMode == .scan ? "Scanned" : "Saved") Projects (\(currentProjects.count))") {
                ForEach(currentProjects) { project in
                    Button {
                        selectedProject = project
                        selectedFile = nil
                    } label: {
                        HStack {
                            Image(systemName: viewMode == .scan ? "folder.fill" : "externaldrive.fill")
                                .foregroundStyle(viewMode == .scan ? .blue : .green)
                            VStack(alignment: .leading) {
                                Text(project.name)
                                    .font(.headline)
                                Text("\(project.envFiles.count) env files (\(project.actualEnvCount) actual)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if viewMode == .database {
                            Button("Delete from DB", role: .destructive) {
                                db.deleteProject(name: project.name)
                                loadFromDB()
                                if selectedProject == project {
                                    selectedProject = nil
                                    selectedFile = nil
                                }
                            }
                        }
                    }
                }
            }

            if viewMode == .scan && !scanner.scanPath.isEmpty {
                Section {
                    Text("Scanned: \(scanner.scanPath)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .listStyle(.sidebar)
        .frame(minWidth: 240)
    }

    // MARK: - Project Detail (Folder Tree)

    private func projectDetail(_ project: Project) -> some View {
        let tree = project.fileTree
        return List {
            FolderTreeView(node: tree, selectedFile: $selectedFile, depth: 0)
        }
        .frame(minWidth: 300)
        .navigationTitle(project.name)
    }

    // MARK: - File Detail

    private func fileDetail(_ file: EnvFile) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: file.isExample ? "doc.badge.gearshape" : "lock.doc.fill")
                    .font(.title2)
                    .foregroundStyle(file.isExample ? .gray : .orange)
                VStack(alignment: .leading) {
                    Text(file.fileName)
                        .font(.title3.monospaced().bold())
                    Text(file.relativePath)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Label(file.location.rawValue, systemImage: file.location.icon)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.blue.opacity(0.1))
                    .clipShape(Capsule())

                Button("Copy", systemImage: "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(file.content, forType: .string)
                }
                .buttonStyle(.bordered)

                Button("Reveal", systemImage: "folder") {
                    NSWorkspace.shared.selectFile(file.path, inFileViewerRootedAtPath: "")
                }
                .buttonStyle(.bordered)
            }
            .padding()

            Divider()

            EnvSyntaxView(content: file.content)
        }
        .frame(minWidth: 400)
    }

    // MARK: - Actions

    private func scanDefault() {
        let devPath = (NSHomeDirectory() as NSString).appendingPathComponent("development")
        scanner.scan(directory: devPath)
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            scanner.scan(directory: url.path)
        }
    }

    private func saveToDB() {
        let result = db.saveProjects(scanner.projects)
        alertTitle = "Saved to SQLite"
        alertMessage = "\(result.saved) new, \(result.updated) updated\n\nDB: \(db.dbFilePath)"
        showAlert = true
    }

    private func loadFromDB() {
        savedProjects = db.loadProjects()
    }

    private func exportAll() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export Here"
        panel.message = "Choose a folder to export all env files"

        if panel.runModal() == .OK, let url = panel.url {
            let exportDir = url.appendingPathComponent("env-backup-\(dateString())").path
            do {
                try scanner.exportEnvFiles(to: exportDir, projects: currentProjects)
                alertTitle = "Export Complete"
                alertMessage = "Exported \(currentProjects.flatMap(\.envFiles).count) files to:\n\(exportDir)"
            } catch {
                alertTitle = "Export Failed"
                alertMessage = error.localizedDescription
            }
            showAlert = true
        }
    }

    private func dateString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return f.string(from: Date())
    }
}
