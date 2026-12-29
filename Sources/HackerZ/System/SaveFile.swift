import Foundation
import HackerZCore

/// One game, saved after every move.
struct SaveFile {
    let url: URL

    init(_ url: URL? = nil) {
        self.url = url ?? .applicationSupportDirectory.appending(path: "HackerZ/save.json")
    }

    func load() -> GameState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let state = try? JSONDecoder().decode(GameState.self, from: data) { return state }
        // From another version, or damaged. Keep it out of the way instead of overwriting it.
        let stamp = Int(Date.now.timeIntervalSince1970)
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(stamp).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        return nil
    }

    /// A file next to the save, for what belongs to the player and not to one game.
    func neighbor(_ name: String) -> URL {
        let prefix = url.lastPathComponent == "save.json" ? "" : url.deletingPathExtension().lastPathComponent + "-"
        return url.deletingLastPathComponent().appending(path: prefix + name + ".json")
    }

    func loadEndings() -> Set<String> {
        (try? JSONDecoder().decode(Set<String>.self, from: Data(contentsOf: neighbor("endings")))) ?? []
    }

    func storeEndings(_ endings: Set<String>) {
        try? JSONEncoder().encode(endings.sorted()).write(to: neighbor("endings"), options: .atomic)
    }

    struct Snapshot: Identifiable {
        let id: UUID
        let date: Date
    }

    private var shelf: URL { url.deletingPathExtension().appendingPathExtension("careers") }

    func snapshots() throws -> [Snapshot] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: shelf.path) else { return [] }
        let items = try fm.contentsOfDirectory(at: shelf, includingPropertiesForKeys: [.creationDateKey])
        return items.compactMap { item -> Snapshot? in
            guard item.pathExtension == "json",
                  let id = UUID(uuidString: item.deletingPathExtension().lastPathComponent),
                  let date = try? item.resourceValues(forKeys: [.creationDateKey]).creationDate else { return nil }
            return Snapshot(id: id, date: date)
        }.sorted { $0.date > $1.date }
    }

    func reopen(_ id: UUID) throws -> GameState {
        let item = shelf.appending(path: id.uuidString + ".json")
        return try JSONDecoder().decode(GameState.self, from: Data(contentsOf: item))
    }

    /// Keep a byte-for-byte, private copy before replacing the active slot.
    /// A failed copy aborts the switch. Reopening never edits the shelf.
    func switchCareer(to next: GameState) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            try fm.createDirectory(at: shelf, withIntermediateDirectories: true)
            let snapshot = shelf.appending(path: UUID().uuidString + ".json")
            try fm.copyItem(at: url, to: snapshot)
        }
        try store(next)
    }

    func store(_ state: GameState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(state).write(to: url, options: .atomic)
    }
}
