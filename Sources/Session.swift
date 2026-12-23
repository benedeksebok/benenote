// The open tabs, stored on disk so they come back after quitting (or a crash).
// session.json lists the tabs; the text of modified and never saved tabs is in backup/<id>.txt.
import Foundation

struct SessionTab: Codable {
    var id: UUID
    var path: String?
    var untitledName: String?
    var modified: Bool
    var format: TextFormat
    var stamp: FileStamp?
    var selectionStart = 0
    var selectionLength = 0
    var topCharacter = 0
}

struct Session: Codable {
    var version = 1
    var selected = 0
    var tabs: [SessionTab] = []
}

final class SessionStore {
    let folder: URL
    private var backups: URL { folder.appendingPathComponent("backup") }
    private var file: URL { folder.appendingPathComponent("session.json") }

    init(folder: URL) { self.folder = folder }

    static var standard: SessionStore {
        // Tests and experiments can use a separate folder.
        if let path = ProcessInfo.processInfo.environment["BENENOTE_DATA"] { return SessionStore(folder: URL(fileURLWithPath: path)) }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return SessionStore(folder: support.appendingPathComponent("BeneNote++"))
    }

    private func backupURL(_ id: UUID) -> URL { backups.appendingPathComponent(id.uuidString + ".txt") }

    func load() -> Session {
        guard FileManager.default.fileExists(atPath: file.path) else { return Session() }
        do {
            return try JSONDecoder().decode(Session.self, from: Data(contentsOf: file))
        } catch {
            // Never overwrite a session that cannot be read: the backups in it may be the only copy of a text.
            let aside = folder.deletingLastPathComponent()
                .appendingPathComponent("\(folder.lastPathComponent) damaged \(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.moveItem(at: folder, to: aside)
            return Session()
        }
    }

    func backup(_ id: UUID) -> String? {
        (try? Data(contentsOf: backupURL(id))).flatMap { String(data: $0, encoding: .utf8) }
    }

    func writeBackup(_ id: UUID, _ text: String) throws {
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: backupURL(id), options: .atomic)
    }

    /// Call after the backups are written. Backups of tabs that are closed or saved are deleted last.
    func save(_ session: Session) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(session).write(to: file, options: .atomic)
        let needed = Set(session.tabs.filter(\.modified).map { $0.id.uuidString + ".txt" })
        for name in (try? FileManager.default.contentsOfDirectory(atPath: backups.path)) ?? []
        where name.hasSuffix(".txt") && !needed.contains(name) {
            try? FileManager.default.removeItem(at: backups.appendingPathComponent(name))
        }
    }
}
