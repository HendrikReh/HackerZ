/// What a program does.
public enum Payload: String, Codable, CaseIterable, Sendable {
    /// Opens locks.
    case breaker
    /// Copies data.
    case leech
    /// Puts ICE to sleep.
    case lull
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
    /// From next door, right now.
    case direct
    /// Planted now, goes off later. You can be somewhere else by then.
    case delayed
    /// Reaches one node further.
    case relay
}

/// One learnable piece of a program. ICE studies pieces, not whole programs.
public enum Part: String, Codable, CaseIterable, Sendable, CodingKeyRepresentable {
    case breaker, leech, lull
    case bare, mirror, drift
    case direct, delayed, relay

    public init(_ payload: Payload) { self = Part(rawValue: payload.rawValue)! }
    public init(_ mask: Mask) { self = Part(rawValue: mask.rawValue)! }
    public init(_ delivery: Delivery) { self = Part(rawValue: delivery.rawValue)! }

    /// Memory the part takes up in the deck.
    public var size: Int {
        switch self {
        case .breaker: 3
        case .leech, .lull: 2
        case .bare, .direct: 0
        case .mirror, .drift, .delayed: 1
        case .relay: 2
        }
    }

    /// `bare` and `direct` are the absence of a trick, so there is nothing to learn.
    public var canBeLearned: Bool { self != .bare && self != .direct }
}

public struct Program: Codable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let payload: Payload
    public let mask: Mask
    public let delivery: Delivery
    /// Found on another copy. Takes no memory.
    public let isGift: Bool

    public init(id: Int, _ payload: Payload, _ mask: Mask, _ delivery: Delivery, isGift: Bool = false) {
        self.id = id
        self.payload = payload
        self.mask = mask
        self.delivery = delivery
        self.isGift = isGift
    }

    public var parts: [Part] { [Part(payload), Part(mask), Part(delivery)] }
    public var size: Int { isGift ? 0 : parts.reduce(0) { $0 + $1.size } }

    /// How far away the target may be.
    public var reach: Int {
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
    public static let tracePerTick = 1
    public static let wrongPhraseNoise = 14
    public static let browseTime = 2, browseNoise = 2
    public static let sentryContactNoise = 18
    public static let sentryReportTicks = 3

    /// Noise this loud makes sentries come and look, if they are close enough to hear it.
    public static let audibleNoise = 9, hearingRange = 3, searchTicks = 2

    public static let sentrySleep = 5, blackSleep = 4
    public static let patrolPace = 2, huntPace = 1

    public static func noise(_ payload: Payload) -> Double {
        switch payload {
        case .breaker: 14
        case .leech: 8
        case .lull: 6
        }
    }

    public static func time(_ payload: Payload) -> Int { payload == .breaker ? 2 : 1 }
    public static let driftTime = 2, relayTime = 1, recordTime = 1
    public static let plantTime = 1, fuse = 2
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
