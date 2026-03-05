import Foundation

struct EnvFile: Identifiable, Hashable {
    let id = UUID()
    let path: String
    let fileName: String
    let location: EnvLocation
    let content: String
    let isExample: Bool

    var relativePath: String {
        path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(path)
    }

    static func == (lhs: EnvFile, rhs: EnvFile) -> Bool {
        lhs.path == rhs.path
    }
}

enum EnvLocation: String, CaseIterable {
    case root = "Root"
    case web = "Web"
    case server = "Server/API"
    case mobile = "Mobile"
    case other = "Other"

    var icon: String {
        switch self {
        case .root: return "folder.fill"
        case .web: return "globe"
        case .server: return "server.rack"
        case .mobile: return "iphone"
        case .other: return "doc.fill"
        }
    }
}

struct Project: Identifiable, Hashable {
    static func == (lhs: Project, rhs: Project) -> Bool {
        lhs.basePath == rhs.basePath
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(basePath)
    }

    let id = UUID()
    let name: String
    let basePath: String
    var envFiles: [EnvFile]

    var filesByLocation: [EnvLocation: [EnvFile]] {
        Dictionary(grouping: envFiles, by: \.location)
    }

    var actualEnvCount: Int {
        envFiles.filter { !$0.isExample }.count
    }

    var fileTree: FolderNode {
        let root = FolderNode(name: name)
        for file in envFiles {
            // Get path relative to project base
            let relative = String(file.path.dropFirst(basePath.count + 1))
            let components = relative.split(separator: "/").map(String.init)
            root.insert(components: components, file: file)
        }
        return root
    }
}

class FolderNode: Identifiable, ObservableObject {
    let id = UUID()
    let name: String
    var children: [FolderNode] = []
    var files: [EnvFile] = []

    var isEmpty: Bool { children.isEmpty && files.isEmpty }

    init(name: String) {
        self.name = name
    }

    func insert(components: [String], file: EnvFile) {
        if components.count == 1 {
            files.append(file)
        } else {
            let folderName = components[0]
            let remaining = Array(components.dropFirst())
            if let existing = children.first(where: { $0.name == folderName }) {
                existing.insert(components: remaining, file: file)
            } else {
                let child = FolderNode(name: folderName)
                child.insert(components: remaining, file: file)
                children.append(child)
            }
        }
        // Sort children alphabetically
        children.sort { $0.name < $1.name }
    }
}
