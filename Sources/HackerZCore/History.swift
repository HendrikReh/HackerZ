/// Portable public history. No game state, player text, companion names,
/// executable programs, machine tapes, map, reports or live individuals.
public struct History: Equatable, Codable, Sendable {
    public static let maxDepth = 16
    public let version: Int
    public let path: [UInt64]
    /// One public description per earlier branch, ordered like the path.
    /// No earlier branch's optional circuit is forwarded.
    public struct Predecessor: Equatable, Codable, Sendable {
        public let shore: Shore
        public let mark: Int
        public let tradition: Companion.Repair
        public let lantern: Bool
    }
    public let predecessors: [Predecessor]
    public let mark: Int
    public let shore: Shore
    public let tradition: Companion.Repair
    public let population: Int
    public let seasons: Int
    public let memories: [Sanctuary.Memory]
    public let lantern: Bool
    public let design: Circuit?

    public enum Selection: String, Codable, CaseIterable, Sendable {
        case dance = "Dance", relic = "Lantern", design = "Circuit"
    }

    /// Retain only what the player selected, including its attribution.
    public struct Encounter: Equatable, Codable, Sendable {
        public let path: [UInt64]
        public let selection: Selection
        public let motion: Companion.Repair?
        public let design: Circuit?

        init(_ record: History, selection: Selection) {
            path = record.path
            self.selection = selection
            motion = selection == .dance ? record.tradition : nil
            design = selection == .design ? record.design : nil
        }
    }

    public static func label(_ branch: UInt64) -> String { String(branch, radix: 16, uppercase: true) }
    public var label: String { path.last.map(Self.label) ?? "?" }
    public var valid: Bool {
        guard version == 1, (1...Self.maxDepth).contains(path.count), Set(path).count == path.count,
              predecessors.count == path.count - 1, predecessors.allSatisfy({ (0...3).contains($0.mark) }),
              (0...3).contains(mark), (2...(shore == .pools ? 48 : 72)).contains(population),
              (1...100_000_000).contains(seasons), design?.valid != false,
              (5...7).contains(memories.count), memories.map(\.event) == Array(Sanctuary.Milestone.allCases.prefix(memories.count)) else { return false }
        var day = 0, season = 0
        for memory in memories {
            guard (1...100_000_000).contains(memory.day), memory.day >= day,
                  (season...100_000_000).contains(memory.season) else { return false }
            day = memory.day
            season = memory.season
        }
        return memories.first?.season == 0 && memories[4].season >= 6 &&
            (seasons >= 3) == (memories.count >= 6) && (seasons >= 8) == (memories.count == 7)
    }

    /// A preview has no handle on a player's game or files.
    public func visit(after days: Int) -> (population: Int, seasons: Int) {
        var result = (population: population, seasons: seasons)
        for _ in 0..<max(0, min(30, days)) {
            result = shore.nextCensus(result.population, at: result.seasons, seed: path.last ?? 0)
        }
        return result
    }
}

extension Game {
    public var branchID: UInt64 {
        var stream = SplitMix64(seed: state.city.seed ^ 0x4B455353454C)
        return stream.next()
    }

    public var lineage: [UInt64] { (state.archive.inherited?.path ?? []) + [branchID] }

    /// A descendant belongs to this branch. Its local identity is distinct
    /// from both the original mentor and other recipients of the same capsule.
    public var descendant: Companion? {
        guard let parent = state.archive.inherited, state.archive.sightings > 0 else { return nil }
        return Companion(name: "Drift " + History.label(branchID).suffix(5), repair: parent.tradition, learned: true)
    }

    public func history(includeDesign: Bool = false) -> History? {
        let book = state.archive
        guard lineage.count <= History.maxDepth, book.inherited == nil || book.verified else { return nil }
        var prior = book.inherited?.predecessors ?? []
        if let source = book.inherited {
            prior.append(.init(shore: source.shore, mark: source.mark, tradition: source.tradition, lantern: source.lantern))
        }
        if let colony = book.sanctuary, colony.outpost > 0, let motion = colony.tradition {
            return History(version: 1, path: lineage, predecessors: prior, mark: colony.mark, shore: colony.shore, tradition: motion,
                           population: colony.outpost, seasons: colony.localTime, memories: colony.memories,
                           lantern: book.lantern, design: includeDesign ? colony.regulator : nil)
        }
        guard let parent = book.inherited, book.verified else { return nil }
        return History(version: 1, path: lineage, predecessors: prior, mark: parent.mark, shore: parent.shore, tradition: parent.tradition,
                       population: parent.population, seasons: parent.seasons, memories: parent.memories,
                       lantern: parent.lantern, design: nil)
    }

}
