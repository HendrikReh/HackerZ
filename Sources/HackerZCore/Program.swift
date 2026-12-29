/// What a program does.
public enum Payload: String, Codable, CaseIterable, Sendable {
    /// Opens locks.
    case breaker
    /// Copies data.
    case leech
    /// Puts ICE to sleep.
    case lull
    /// Finds out what a place is. For networks that nobody has shown you.
    case surveyor
}

/// How a program hides.
public enum Mask: String, Codable, CaseIterable, Sendable {
    /// Nothing. Fast and loud, and the ICE studies the payload twice as quickly.
    case bare
    /// Poses as a member of staff. Needs a badge, and only works where staff may go.
    case mirror
    /// Slow and quiet.
    case drift
}

/// How a program reaches its target.
public enum Delivery: String, Codable, CaseIterable, Sendable {
    /// From next door. Stops when you walk away.
    case direct
    /// Keeps running when you walk away. A planted Lull waits for ICE.
    case delayed
    /// Reaches one node further.
    case relay
}

/// One learnable piece of a program. ICE studies pieces, not whole programs.
public enum Part: String, Codable, CaseIterable, Sendable, CodingKeyRepresentable {
    case breaker, leech, lull, surveyor
    case bare, mirror, drift
    case direct, delayed, relay

    public init(_ payload: Payload) { self = Part(rawValue: payload.rawValue)! }
    public init(_ mask: Mask) { self = Part(rawValue: mask.rawValue)! }
    public init(_ delivery: Delivery) { self = Part(rawValue: delivery.rawValue)! }

    /// The word the game uses for it.
    public var word: String { self == .delayed ? "planted" : rawValue }

    /// What the part takes up, on disk and in memory.
    public var size: Int {
        switch self {
        case .breaker: 3
        case .leech, .lull, .surveyor: 2
        case .bare, .direct: 0
        case .mirror, .drift, .delayed: 1
        case .relay: 2
        }
    }

    /// `bare` and `direct` are the absence of a trick, and a Surveyor only listens. There is nothing to learn.
    public var canBeLearned: Bool { self != .bare && self != .direct && self != .surveyor }
}

public struct Program: Codable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let payload: Payload
    public let mask: Mask
    public let delivery: Delivery
    /// Built by somebody else: found on another copy, or bought. Takes no disk space.
    public let isGift: Bool
    public private(set) var circuit: Circuit?

    init(id: Int, circuit: Circuit, isGift: Bool = false) {
        self.init(id: id, .surveyor, .bare, .direct, isGift: isGift)
        self.circuit = circuit
    }

    func recovered(id: Int) -> Program {
        if let circuit { return Program(id: id, circuit: circuit, isGift: true) }
        return Program(id: id, payload, mask, delivery, isGift: true)
    }

    public init(id: Int, _ payload: Payload, _ mask: Mask, _ delivery: Delivery, isGift: Bool = false) {
        self.id = id
        self.payload = payload
        self.mask = mask
        self.delivery = delivery
        self.isGift = isGift
    }

    public var parts: [Part] { [Part(payload), Part(mask), Part(delivery)] }
    /// What it takes up on disk.
    public var size: Int { isGift ? 0 : footprint }
    /// What it takes up in memory while it runs. Even gifts do.
    public var footprint: Int { circuit?.cost ?? parts.reduce(0) { $0 + $1.size } }

    /// How far away the target may be.
    public var reach: Int {
        if let circuit { return circuit.reach }
        let base = payload == .leech ? 0 : 1
        return delivery == .relay ? base + 1 : base
    }
}

/// How well the ICE knows a part.
public enum Familiarity: Int, Codable, Comparable, Sendable {
    case unknown, noted, profiled, blocked

    public init(uses: Int) {
        switch uses {
        case ..<Balance.notedAt: self = .unknown
        case ..<Balance.profiledAt: self = .noted
        case ..<Balance.blockedAt: self = .profiled
        default: self = .blocked
        }
    }

    public var noiseFactor: Double {
        switch self {
        case .unknown: 1
        case .noted: 1.5
        case .profiled: 2.25
        case .blocked: .infinity
        }
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Every number worth tuning, in one place.
public enum Balance {
    public static let notedAt = 3, profiledAt = 5, blockedAt = 7
    /// What the ICE forgets overnight, per part.
    public static let forgottenPerDay = 2

    public static let lockdownTrace = 100
    /// The trace grows by one every so many ticks, even if you do nothing.
    public static let ticksPerTrace = 2
    public static let wrongPhraseNoise = 14
    public static let browseTime = 2, browseNoise = 2
    public static let sentryContactNoise = 18
    public static let sentryReportTicks = 3

    /// Noise this loud makes sentries come and look, if they are close enough to hear it.
    public static let audibleNoise = 9, hearingRange = 3, searchTicks = 2

    public static let sentrySleep = 7, blackSleep = 6
    public static let patrolPace = 2, huntPace = 1
    /// How many ticks ahead you can tell what the ICE will do.
    public static let foresight = 3
    /// How many steps away you hear ICE in the dark.
    public static let hearing = 2

    public static func noise(_ payload: Payload) -> Double {
        switch payload {
        case .breaker: 14
        case .leech: 8
        case .lull: 5
        case .surveyor: 3
        }
    }

    /// Units of work for one lock or one copy. A core does one per tick.
    public static let breakerWork = 7, leechWork = 2, recordWork = 3, lootWork = 3, surveyWork = 2, nimbleSaves = 1
    public static let driftFactor = 1.5, relayWork = 1
    /// Ticks by which these shorten a Lull.
    public static let driftSleep = 2, relaySleep = 1

    /// What a job is worth on top, as a share of its reputation, if nobody has seen you.
    public static let cleanBonus = 0.5
    public static let reputationPerPlace = 1

    /// What a Lull leaves of the noise at its node.
    public static let coverNoise = 0.5
    public static let driftNoise = 0.45, mirrorNoise = 0.35, badBadgeNoise = 1.5
}

/// Small, seedable and saved with the game, so a run can be replayed exactly.
public struct SplitMix64: RandomNumberGenerator, Codable, Equatable, Sendable {
    var state: UInt64
    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
