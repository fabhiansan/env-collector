import Foundation

class EnvScanner: ObservableObject {
    @Published var projects: [Project] = []
    @Published var isScanning = false
    @Published var scanPath: String = ""

    private let excludedDirs: Set<String> = [
        "node_modules", ".git", "vendor", ".next", "__pycache__",
        ".venv", "venv", ".tox", "dist", "build", ".cache"
    ]

    func scan(directory: String) {
        isScanning = true
        projects = []
        scanPath = directory

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let found = self.findEnvFiles(in: directory)
            let grouped = self.groupByProject(files: found, baseDir: directory)

            DispatchQueue.main.async {
                self.projects = grouped.sorted { $0.name.lowercased() < $1.name.lowercased() }
                self.isScanning = false
            }
        }
    }

    private func findEnvFiles(in directory: String) -> [String] {
        var results: [String] = []

        results = findEnvFilesRecursive(in: directory, depth: 0, maxDepth: 5)
        return results
    }

    private func findEnvFilesRecursive(in dir: String, depth: Int, maxDepth: Int) -> [String] {
        guard depth <= maxDepth else { return [] }
        let fm = FileManager.default
        var results: [String] = []

        guard let contents = try? fm.contentsOfDirectory(atPath: dir) else { return [] }

        for item in contents {
            let fullPath = (dir as NSString).appendingPathComponent(item)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: fullPath, isDirectory: &isDir) else { continue }

            if isDir.boolValue {
                if excludedDirs.contains(item) || (item.hasPrefix(".") && item != ".env") {
                    continue
                }
                results += findEnvFilesRecursive(in: fullPath, depth: depth + 1, maxDepth: maxDepth)
            } else if item.hasPrefix(".env") {
                results.append(fullPath)
            }
        }

        return results
    }

    private func groupByProject(files: [String], baseDir: String) -> [Project] {
        var projectMap: [String: [EnvFile]] = [:]

        for filePath in files {
            let relative = String(filePath.dropFirst(baseDir.count + 1))
            let components = relative.split(separator: "/").map(String.init)

            let projectName = components.first ?? "unknown"
            let location = classifyLocation(components: components)
            let fileName = components.last ?? ""
            let isExample = fileName.contains("example") || fileName.contains("template")

            let content = (try? String(contentsOfFile: filePath, encoding: .utf8)) ?? ""

            let envFile = EnvFile(
                path: filePath,
                fileName: fileName,
                location: location,
                content: content,
                isExample: isExample
            )

            projectMap[projectName, default: []].append(envFile)
        }

        return projectMap.map { name, files in
            Project(name: name, basePath: (baseDir as NSString).appendingPathComponent(name), envFiles: files)
        }
    }

    private func classifyLocation(components: [String]) -> EnvLocation {
        let path = components.joined(separator: "/").lowercased()

        // If env file is directly in project root (only 2 components: project/.env*)
        if components.count == 2 {
            return .root
        }

        if path.contains("/web/") || path.contains("/frontend/") || path.contains("/client/") ||
           path.contains("apps/web") {
            return .web
        }

        if path.contains("/server/") || path.contains("/backend/") || path.contains("/api/") ||
           path.contains("apps/server") || path.contains("apps/api") || path.contains("/directus/") {
            return .server
        }

        if path.contains("/mobile/") || path.contains("/ios/") || path.contains("/android/") ||
           path.contains("-mobile") {
            return .mobile
        }

        return .other
    }

    func exportEnvFiles(to destination: String, projects: [Project]? = nil) throws {
        let fm = FileManager.default
        try fm.createDirectory(atPath: destination, withIntermediateDirectories: true)

        for project in (projects ?? self.projects) {
            let projectDir = (destination as NSString).appendingPathComponent(project.name)
            try fm.createDirectory(atPath: projectDir, withIntermediateDirectories: true)

            for file in project.envFiles {
                // Create subfolder based on location
                let locationDir = (projectDir as NSString).appendingPathComponent(file.location.rawValue)
                try fm.createDirectory(atPath: locationDir, withIntermediateDirectories: true)

                let destFile = (locationDir as NSString).appendingPathComponent(file.fileName)
                try file.content.write(toFile: destFile, atomically: true, encoding: .utf8)
            }
        }
    }
}
