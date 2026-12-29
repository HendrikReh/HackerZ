/// What the Chandlery sells. None of it makes you quieter: money buys speed and choice, not a way past the ICE.
public enum Ware: String, Codable, CaseIterable, Identifiable, Sendable {
    // Hardware, one step after the other. Stays with you when you die.
    case disk, cores, memory, gpu
    // Programs packed so tightly that they take no disk space. They die with you, like all programs.
    case nightcap, longArm, sleepwalker

    public var id: Self { self }

    public static let hardware: [Ware] = [.disk, .cores, .memory, .gpu]
    public static let programs: [Ware] = [.nightcap, .longArm, .sleepwalker]

    struct Step { let size: Int, price: Int, rank: Rank }

    /// Every number of the shop, in one place.
    var steps: [Step] {
        switch self {
        case .disk: [Step(size: 16, price: 150, rank: .nobody), Step(size: 20, price: 300, rank: .rumour), Step(size: 24, price: 600, rank: .name)]
        case .cores: [Step(size: 2, price: 250, rank: .nobody), Step(size: 3, price: 600, rank: .rumour), Step(size: 4, price: 1100, rank: .name)]
        case .gpu: [Step(size: 1, price: 180, rank: .nobody), Step(size: 2, price: 420, rank: .rumour), Step(size: 4, price: 850, rank: .name)]
        case .memory: [Step(size: 8, price: 200, rank: .nobody), Step(size: 10, price: 400, rank: .rumour), Step(size: 12, price: 800, rank: .name)]
        case .nightcap: [Step(size: 0, price: 120, rank: .nobody)]
        case .longArm: [Step(size: 0, price: 180, rank: .rumour)]
        case .sleepwalker: [Step(size: 0, price: 240, rank: .name)]
        }
    }

    /// The program you get, if it is one.
    public var program: Program? {
        switch self {
        case .disk, .cores, .memory, .gpu: nil
        case .nightcap: Program(id: 0, .lull, .drift, .delayed, isGift: true)
        case .longArm: Program(id: 0, .leech, .drift, .relay, isGift: true)
        case .sleepwalker: Program(id: 0, .breaker, .drift, .delayed, isGift: true)
        }
    }

    /// The part of the machine it replaces.
    var part: WritableKeyPath<Hardware, Int>? {
        switch self {
        case .disk: \.disk
        case .cores: \.cores
        case .gpu: \.gpu
        case .memory: \.memory
        case .nightcap, .longArm, .sleepwalker: nil
        }
    }
}

public struct Offer: Equatable, Sendable {
    public let price: Int
    /// Who has to know you before you can buy it.
    public let rank: Rank
    /// What you have now and what you would have. The same for programs, which have no size of their own.
    public let from: Int, to: Int
}

extension Game {
    /// What a ware costs you right now. `nil` if there is nothing better, or you already have it.
    public func offer(_ ware: Ware) -> Offer? {
        if let part = ware.part {
            let size = state.hardware[keyPath: part]
            return ware.steps.first { $0.size > size }.map { Offer(price: $0.price, rank: $0.rank, from: size, to: $0.size) }
        }
        guard let program = ware.program, !state.deck.contains(where: { $0.isGift && $0.parts == program.parts }) else { return nil }
        return ware.steps.first.map { Offer(price: $0.price, rank: $0.rank, from: 0, to: 0) }
    }

    func objectionToBuy(_ ware: Ware) -> String? {
        guard state.phase == .desk, !scenario.isPractice else { return "Nobody sells anything here." }
        guard let offer = offer(ware) else { return ware.part == nil ? "You have that one." : "There is nothing better." }
        guard state.career.rank >= offer.rank else { return "Not for strangers. Takes \(offer.rank.reputation) reputation." }
        let missing = offer.price - state.career.credits
        return missing > 0 ? "You are \(missing) credits short." : nil
    }
}
