import SwiftUI

struct FolderTreeView: View {
    let node: FolderNode
    @Binding var selectedFile: EnvFile?
    let depth: Int

    @State private var isExpanded = true

    var body: some View {
        // Files at this level
        ForEach(node.files) { file in
            fileRow(file)
                .padding(.leading, CGFloat(depth) * 16)
        }

        // Subfolders
        ForEach(node.children) { child in
            folderRow(child)
        }
    }

    private func folderRow(_ folder: FolderNode) -> some View {
        DisclosureGroup(isExpanded: Binding(
            get: { true },
            set: { _ in }
        )) {
            FolderTreeView(node: folder, selectedFile: $selectedFile, depth: depth + 1)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "folder.fill")
                    .foregroundStyle(folderColor(folder.name))
                    .font(.body)
                Text(folder.name)
                    .font(.body.monospaced())

                let fileCount = countFiles(in: folder)
                Text("\(fileCount)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.secondary.opacity(0.15))
                    .clipShape(Capsule())
            }
            .padding(.vertical, 2)
            .padding(.leading, CGFloat(depth) * 16)
        }
    }

    private func fileRow(_ file: EnvFile) -> some View {
        Button {
            selectedFile = file
        } label: {
            HStack(spacing: 6) {
                Image(systemName: file.isExample ? "doc.badge.gearshape" : "lock.doc.fill")
                    .foregroundStyle(file.isExample ? .gray : .orange)
                    .font(.body)

                Text(file.fileName)
                    .font(.body.monospaced())
                    .foregroundStyle(selectedFile == file ? .white : .primary)

                Spacer()

                if file.isExample {
                    badge("example", color: .gray)
                } else {
                    badge("secret", color: .orange)
                }

                Label(file.location.rawValue, systemImage: file.location.icon)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .background(selectedFile == file ? Color.accentColor.opacity(0.8) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.2))
            .clipShape(Capsule())
    }

    private func folderColor(_ name: String) -> Color {
        let lower = name.lowercased()
        if ["web", "frontend", "client"].contains(lower) { return .blue }
        if ["server", "api", "backend", "directus"].contains(lower) { return .green }
        if ["mobile", "ios", "android"].contains(lower) { return .purple }
        if lower == "apps" { return .indigo }
        if lower == "scripts" { return .orange }
        return .secondary
    }

    private func countFiles(in folder: FolderNode) -> Int {
        folder.files.count + folder.children.reduce(0) { $0 + countFiles(in: $1) }
    }
}
