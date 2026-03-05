import Foundation
import SQLite3

class DatabaseManager {
    static let shared = DatabaseManager()

    private var db: OpaquePointer?
    private let dbPath: String

    var dbFilePath: String { dbPath }

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("EnvCollector")
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        dbPath = appDir.appendingPathComponent("envs.db").path
        open()
        createTables()
    }

    private func open() {
        if sqlite3_open(dbPath, &db) != SQLITE_OK {
            print("Failed to open database: \(String(cString: sqlite3_errmsg(db)))")
        }
    }

    private func createTables() {
        let sql = """
        CREATE TABLE IF NOT EXISTS projects (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL UNIQUE,
            base_path TEXT NOT NULL,
            created_at TEXT DEFAULT (datetime('now')),
            updated_at TEXT DEFAULT (datetime('now'))
        );

        CREATE TABLE IF NOT EXISTS env_files (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            project_id INTEGER NOT NULL,
            file_name TEXT NOT NULL,
            original_path TEXT NOT NULL,
            location TEXT NOT NULL,
            content TEXT NOT NULL,
            is_example INTEGER DEFAULT 0,
            saved_at TEXT DEFAULT (datetime('now')),
            FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE,
            UNIQUE(project_id, original_path)
        );
        """
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    // MARK: - Save

    func saveProjects(_ projects: [Project]) -> (saved: Int, updated: Int) {
        var savedCount = 0
        var updatedCount = 0

        sqlite3_exec(db, "BEGIN TRANSACTION", nil, nil, nil)

        for project in projects {
            let projectId = upsertProject(name: project.name, basePath: project.basePath)
            guard projectId > 0 else { continue }

            for file in project.envFiles {
                let isNew = upsertEnvFile(projectId: projectId, file: file)
                if isNew { savedCount += 1 } else { updatedCount += 1 }
            }
        }

        sqlite3_exec(db, "COMMIT", nil, nil, nil)
        return (savedCount, updatedCount)
    }

    private func upsertProject(name: String, basePath: String) -> Int64 {
        // Try insert, on conflict update
        let sql = """
        INSERT INTO projects (name, base_path, updated_at) VALUES (?, ?, datetime('now'))
        ON CONFLICT(name) DO UPDATE SET base_path = excluded.base_path, updated_at = datetime('now')
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return -1 }
        sqlite3_bind_text(stmt, 1, (name as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 2, (basePath as NSString).utf8String, -1, nil)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)

        // Get project id
        let selectSql = "SELECT id FROM projects WHERE name = ?"
        guard sqlite3_prepare_v2(db, selectSql, -1, &stmt, nil) == SQLITE_OK else { return -1 }
        sqlite3_bind_text(stmt, 1, (name as NSString).utf8String, -1, nil)
        var projectId: Int64 = -1
        if sqlite3_step(stmt) == SQLITE_ROW {
            projectId = sqlite3_column_int64(stmt, 0)
        }
        sqlite3_finalize(stmt)
        return projectId
    }

    private func upsertEnvFile(projectId: Int64, file: EnvFile) -> Bool {
        // Check if exists
        let checkSql = "SELECT id FROM env_files WHERE project_id = ? AND original_path = ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, checkSql, -1, &stmt, nil) == SQLITE_OK else { return false }
        sqlite3_bind_int64(stmt, 1, projectId)
        sqlite3_bind_text(stmt, 2, (file.path as NSString).utf8String, -1, nil)
        let exists = sqlite3_step(stmt) == SQLITE_ROW
        sqlite3_finalize(stmt)

        if exists {
            let updateSql = """
            UPDATE env_files SET content = ?, file_name = ?, location = ?, is_example = ?, saved_at = datetime('now')
            WHERE project_id = ? AND original_path = ?
            """
            guard sqlite3_prepare_v2(db, updateSql, -1, &stmt, nil) == SQLITE_OK else { return false }
            sqlite3_bind_text(stmt, 1, (file.content as NSString).utf8String, -1, nil)
            sqlite3_bind_text(stmt, 2, (file.fileName as NSString).utf8String, -1, nil)
            sqlite3_bind_text(stmt, 3, (file.location.rawValue as NSString).utf8String, -1, nil)
            sqlite3_bind_int(stmt, 4, file.isExample ? 1 : 0)
            sqlite3_bind_int64(stmt, 5, projectId)
            sqlite3_bind_text(stmt, 6, (file.path as NSString).utf8String, -1, nil)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
            return false
        } else {
            let insertSql = """
            INSERT INTO env_files (project_id, file_name, original_path, location, content, is_example)
            VALUES (?, ?, ?, ?, ?, ?)
            """
            guard sqlite3_prepare_v2(db, insertSql, -1, &stmt, nil) == SQLITE_OK else { return false }
            sqlite3_bind_int64(stmt, 1, projectId)
            sqlite3_bind_text(stmt, 2, (file.fileName as NSString).utf8String, -1, nil)
            sqlite3_bind_text(stmt, 3, (file.path as NSString).utf8String, -1, nil)
            sqlite3_bind_text(stmt, 4, (file.location.rawValue as NSString).utf8String, -1, nil)
            sqlite3_bind_text(stmt, 5, (file.content as NSString).utf8String, -1, nil)
            sqlite3_bind_int(stmt, 6, file.isExample ? 1 : 0)
            sqlite3_step(stmt)
            sqlite3_finalize(stmt)
            return true
        }
    }

    // MARK: - Load

    func loadProjects() -> [Project] {
        let sql = "SELECT id, name, base_path FROM projects ORDER BY name"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }

        var projects: [Project] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let projectId = sqlite3_column_int64(stmt, 0)
            let name = String(cString: sqlite3_column_text(stmt, 1))
            let basePath = String(cString: sqlite3_column_text(stmt, 2))
            let files = loadEnvFiles(forProject: projectId)
            projects.append(Project(name: name, basePath: basePath, envFiles: files))
        }
        sqlite3_finalize(stmt)
        return projects
    }

    private func loadEnvFiles(forProject projectId: Int64) -> [EnvFile] {
        let sql = "SELECT file_name, original_path, location, content, is_example FROM env_files WHERE project_id = ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        sqlite3_bind_int64(stmt, 1, projectId)

        var files: [EnvFile] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let fileName = String(cString: sqlite3_column_text(stmt, 0))
            let path = String(cString: sqlite3_column_text(stmt, 1))
            let locationStr = String(cString: sqlite3_column_text(stmt, 2))
            let content = String(cString: sqlite3_column_text(stmt, 3))
            let isExample = sqlite3_column_int(stmt, 4) == 1
            let location = EnvLocation(rawValue: locationStr) ?? .other

            files.append(EnvFile(
                path: path,
                fileName: fileName,
                location: location,
                content: content,
                isExample: isExample
            ))
        }
        sqlite3_finalize(stmt)
        return files
    }

    // MARK: - Delete

    func deleteProject(name: String) {
        let sql = "DELETE FROM projects WHERE name = ?"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        sqlite3_bind_text(stmt, 1, (name as NSString).utf8String, -1, nil)
        sqlite3_step(stmt)
        sqlite3_finalize(stmt)
    }

    // MARK: - Stats

    func stats() -> (projects: Int, files: Int, dbSize: String) {
        var projectCount = 0
        var fileCount = 0
        var stmt: OpaquePointer?

        if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM projects", -1, &stmt, nil) == SQLITE_OK {
            if sqlite3_step(stmt) == SQLITE_ROW { projectCount = Int(sqlite3_column_int(stmt, 0)) }
        }
        sqlite3_finalize(stmt)

        if sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM env_files", -1, &stmt, nil) == SQLITE_OK {
            if sqlite3_step(stmt) == SQLITE_ROW { fileCount = Int(sqlite3_column_int(stmt, 0)) }
        }
        sqlite3_finalize(stmt)

        let attrs = try? FileManager.default.attributesOfItem(atPath: dbPath)
        let size = (attrs?[.size] as? Int64) ?? 0
        let sizeStr = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)

        return (projectCount, fileCount, sizeStr)
    }

    deinit {
        sqlite3_close(db)
    }
}
