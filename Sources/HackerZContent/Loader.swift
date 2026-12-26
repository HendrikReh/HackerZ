import Foundation
import HackerZCore

public enum ContentError: Error, CustomStringConvertible {
    case missing(String)
    case malformed(String, String)
    case unplayable([String])

    public var description: String {
        switch self {
        case .missing(let name): "Missing content: \(name)"
        case .malformed(let name, let why): "Cannot read \(name): \(why)"
        case .unplayable(let problems): "The contract cannot be played:\n" + problems.joined(separator: "\n")
        }
    }
}

public enum Contract {
    /// Loads and checks a contract. `folder` replaces the built-in one, for trying out changes without a rebuild.
    public static func record026(folder: URL? = nil) throws -> Scenario {
        try load(folder ?? resource("Record026"), "Record026")
    }

    /// The small jobs, the easiest first. You bring your own memories to them.
    public static func jobs(memories: [Scenario.Memory]) throws -> [Scenario] {
        try all(in: "Jobs", memories).sorted { ($0.terms?.needs ?? 0) < ($1.terms?.needs ?? 0) }
    }

    /// Houses that nobody pays you to enter. There is something to find out in each of them.
    public static func leads(memories: [Scenario.Memory]) throws -> [Scenario] {
        try all(in: "Leads", memories).sorted { ($0.inquiry?.fromDay ?? 0) < ($1.inquiry?.fromDay ?? 0) }
    }

    private static func all(in name: String, _ memories: [Scenario.Memory]) throws -> [Scenario] {
        guard let folder = resource(name) else { throw ContentError.missing(name) }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            .map { try load($0, $0.lastPathComponent) { $0.memories = memories } }
    }

    /// The job the tutorial takes place in. You bring the memories you have in the real one.
    public static func practice(memories: [Scenario.Memory]) throws -> Scenario {
        try load(resource("Practice"), "Practice") { $0.memories = memories }
    }

    private static func load(_ folder: URL?, _ name: String, _ prepare: (inout Scenario) -> Void = { _ in }) throws -> Scenario {
        guard let root = folder else { throw ContentError.missing(name) }
        let file = root.appending(path: "scenario.json")
        var scenario: Scenario
        do {
            scenario = try JSONDecoder().decode(Scenario.self, from: Data(contentsOf: file))
        } catch { throw ContentError.malformed("scenario.json", "\(error)") }

        let texts = try FileManager.default.contentsOfDirectory(at: root.appending(path: "Documents"), includingPropertiesForKeys: nil)
        scenario.documents = try texts.filter { $0.pathExtension == "md" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { try document(id: $0.deletingPathExtension().lastPathComponent, text: String(contentsOf: $0, encoding: .utf8)) }

        prepare(&scenario)
        let problems = scenario.problems()
        guard problems.isEmpty else { throw ContentError.unplayable(problems) }
        return scenario
    }

    /// Reads a text with a small header between two `---` lines.
    static func document(id: String, text: String) throws -> Scenario.Document {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else {
            throw ContentError.malformed(id, "no header")
        }
        var header: [String: String] = [:]
        for line in lines[1..<end] {
            guard let colon = line.firstIndex(of: ":") else { throw ContentError.malformed(id, "header line \"\(line)\"") }
            header[String(line[..<colon])] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        func field(_ key: String) throws -> String {
            guard let value = header[key], !value.isEmpty else { throw ContentError.malformed(id, "no \(key)") }
            return value
        }
        func day(_ key: String) throws -> Int? {
            guard let value = header[key] else { return nil }
            guard let number = Int(value) else { throw ContentError.malformed(id, "\(key) is not a number") }
            return number
        }
        return try .init(id: id, title: field("title"), sender: field("from"), place: field("place"),
                         fromDay: day("from-day") ?? 1, untilDay: day("until-day"),
                         body: lines[(end + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines),
                         mentions: (header["mentions"] ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
    }

    /// `Bundle.module` stops the app if the bundle is not where the build left it, so look for it by hand.
    static func resource(_ name: String) -> URL? {
        let places = [Bundle.main.resourceURL, Bundle.main.bundleURL, Bundle(for: Marker.self).resourceURL,
                      Bundle(for: Marker.self).bundleURL.deletingLastPathComponent()]
        for place in places.compactMap({ $0 }) {
            let bundle = place.appending(path: "HackerZ_HackerZContent.bundle")
            for candidate in [bundle.appending(path: name), bundle.appending(path: "Contents/Resources/\(name)")]
            where FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    private final class Marker {}
}
