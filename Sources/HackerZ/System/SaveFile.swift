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

    func store(_ state: GameState) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(state).write(to: url, options: .atomic)
    }
}
