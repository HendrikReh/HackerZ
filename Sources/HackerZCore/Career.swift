/// All the jobs there are. The main contract ends the story, the others pay for the way there.
public final class World: Sendable {
    public let main: Scenario
    public let jobs: [Scenario]

    init(_ main: Scenario, _ jobs: [Scenario]) {
        self.main = main
        self.jobs = jobs
    }

    /// `nil` stands for the main contract.
    func scenario(_ job: String?) -> Scenario? { job == nil ? main : jobs.first { $0.id == job } }

    public var all: [Scenario] { [main] + jobs }
}

/// What nobody can take from you, not even by killing you.
public struct Career: Codable, Equatable, Sendable {
    public internal(set) var credits = 0
    public internal(set) var reputation = 0
    /// Jobs you have delivered, and the day you did.
    public internal(set) var done: [String: Int] = [:]
    /// Loot you have got out with. It is gone for good.
    public internal(set) var sold: Set<String> = []
    /// Places you have seen and lived to tell about.
    public internal(set) var places: Set<String> = []
    /// How often you have died, by job.
    public internal(set) var deaths: [String: Int] = [:]

    public init() {}

    public var rank: Rank { Rank(reputation: reputation) }
}

/// What they call you. It opens doors that money doesn't.
public enum Rank: Int, CaseIterable, Comparable, Sendable {
    case nobody, rumour, name, legend

    public init(reputation: Int) { self = Self.allCases.last { $0.reputation <= reputation } ?? .nobody }

    /// How much it takes.
    public var reputation: Int {
        switch self {
        case .nobody: 0
        case .rumour: 10
        case .name: 30
        case .legend: 60
        }
    }

    public var next: Rank? { Rank(rawValue: rawValue + 1) }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// What a run has brought so far. It counts once you are out.
public struct Haul: Codable, Equatable, Sendable {
    /// Loot that has been copied, by id.
    public internal(set) var loot: [String] = []
    public internal(set) var wasSeen = false

    public init() {}
}

/// What getting out was worth.
public struct Payday: Equatable, Sendable {
    /// What you were paid for, if you brought what you came for.
    public internal(set) var job: String?
    public internal(set) var pay = 0
    public internal(set) var haul = 0
    /// For what you have told somebody.
    public internal(set) var tips = 0
    /// Reputation for the job, for never being seen while doing it, and for every place that was new to you.
    public internal(set) var fame = 0, clean = 0, places = 0

    public var credits: Int { pay + haul + tips }
    public var reputation: Int { fame + clean + places }
    var isNothing: Bool { credits == 0 && reputation == 0 }
}

// Saves from before there was money start with none.
extension KeyedDecodingContainer {
    func decode(_ type: Career.Type, forKey key: Key) throws -> Career {
        try decodeIfPresent(type, forKey: key) ?? Career()
    }

    func decode(_ type: Haul.Type, forKey key: Key) throws -> Haul {
        try decodeIfPresent(type, forKey: key) ?? Haul()
    }
}
