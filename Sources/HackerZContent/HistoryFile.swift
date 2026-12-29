import Foundation
import HackerZCore

/// The portable format is deliberately narrower than a save. Only inert,
/// validated records cross the file boundary, even when previewing a visit.
public enum HistoryFile {
    public static let limit = 16_384
    public enum Problem: Error, LocalizedError {
        case oversized, malformed, incompatible
        public var errorDescription: String? {
            switch self {
            case .oversized: "The capsule exceeds 16 KiB."
            case .malformed: "This capsule has unrecognised or inconsistent contents."
            case .incompatible: "This version of the capsule cannot be read."
            }
        }
    }

    public static func encode(_ record: History) throws -> Data {
        guard record.valid else { throw Problem.malformed }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let bytes = try encoder.encode(record)
        guard bytes.count <= limit else { throw Problem.oversized }
        return bytes
    }

    public static func decode(_ bytes: Data) throws -> History {
        guard bytes.count <= limit else { throw Problem.oversized }
        guard let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { throw Problem.malformed }
        guard object["version"] as? Int == 1 else { throw Problem.incompatible }
        guard let history = try? JSONDecoder().decode(History.self, from: bytes), history.valid else { throw Problem.malformed }
        // Reject unknown fields too. Codable alone silently discards them.
        let canonical = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        guard try encode(history) == canonical else { throw Problem.malformed }
        return history
    }
}
