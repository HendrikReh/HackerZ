/// How quickly a house finds you. Everything else is the same for everybody: the ICE and its rounds, the papers,
/// the prices and what they pay, so every way in that works on one level can be found on the others.
public enum Difficulty: String, Codable, CaseIterable, Identifiable, Sendable {
    /// The balance the game was made with is `normal`.
    case easy, normal, hard

    public var id: Self { self }

    /// What is left of every noise, or comes on top of it. Louder noises are also heard from further away.
    public var noise: Double {
        switch self {
        case .easy: 0.7
        case .normal: 1
        case .hard: 1.25
        }
    }

    /// The trace grows by one every so many ticks, even if you do nothing.
    public var ticksPerTrace: Int { self == .easy ? Balance.ticksPerTrace + 1 : Balance.ticksPerTrace }
}

extension Game {
    /// How much a noise adds to the trace here and now.
    public func loudness(_ noise: Double) -> Int { Int((noise * state.difficulty.noise).rounded(.up)) }
    /// Reading the files at a place.
    public var browseNoise: Int { loudness(Double(Balance.browseNoise)) }
    /// Being seen by a sentry.
    public var contactNoise: Int { loudness(Double(Balance.sentryContactNoise)) }
}

// Saves from before there was a choice were all played on normal.
extension KeyedDecodingContainer {
    func decode(_ type: Difficulty.Type, forKey key: Key) throws -> Difficulty {
        (try decodeIfPresent(String.self, forKey: key)).flatMap(Difficulty.init) ?? .normal
    }
}
