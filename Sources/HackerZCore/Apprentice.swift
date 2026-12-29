/// A design knows four gestures, indexed by the two wings. A trial has no
/// access to an individual's memories, the hardware or the real network.
public struct Strain: Codable, Equatable, Identifiable, Sendable {
    public let id: Int
    public let parent: Int?
    public let mark: String
    public let calls: [Bool]

    public enum Habitat: String, CaseIterable, Codable, Sendable {
        case dusk = "Dusk", storm = "Storm"
        public var brief: String { self == .dusk ? "Catch even a single wing." : "Only signal paired wings." }
    }

    public struct Trial: Equatable, Sendable {
        public let hits, misses, falseCalls: Int
        public var score: Int { hits * 2 - misses * 2 - falseCalls }
    }

    public func evaluate(_ habitat: Habitat) -> Trial {
        var hits = 0, misses = 0, falseCalls = 0
        for (i, call) in calls.enumerated() {
            if habitat == .dusk ? i > 0 : i == 3 {
                if call { hits += 1 } else { misses += 1 }
            } else if call { falseCalls += 1 }
        }
        return Trial(hits: hits, misses: misses, falseCalls: falseCalls)
    }

    static func founders(_ seed: UInt64) -> [Strain] {
        var rng = SplitMix64(seed: seed)
        let marks = ["◇", "△", "○", "✧"]
        let offset = Int(rng.next() % 4)
        return [[false, true, true, true], [false, false, false, true], (0..<4).map { _ in rng.next() & 1 == 1 }]
            .enumerated().map { Strain(id: $0.offset, parent: nil, mark: marks[(offset + $0.offset) % 4], calls: $0.element) }
    }

    func offspring(id: Int, seed: UInt64) -> Strain {
        var rng = SplitMix64(seed: seed &+ UInt64(id))
        var child = calls
        child[Int(rng.next() % 4)].toggle()
        return Strain(id: id, parent: self.id, mark: mark, calls: child)
    }
}

public struct Apprentice: Codable, Equatable, Sendable {
    public enum Home: String, Codable, Sendable { case deck, archive, away, visiting }
    public struct Lesson: Codable, Equatable, Sendable {
        public let pattern: Int
        public let signal: Bool
        public let source: String
    }
    public struct Decision: Codable, Equatable, Sendable {
        public let day, tick, pattern: Int
        public let machine: String
        public let signal: Bool
        public let reason: String
    }
    public let design: Strain
    public let birth: Int
    public private(set) var home = Home.deck
    public private(set) var lessons: [Int: Lesson] = [:]
    public private(set) var replay: [Decision] = []
    public private(set) var memories: [String] = []
    public private(set) var backup: [Int: Lesson]?
    public private(set) var trust = 0
    public private(set) var damaged = false
    public private(set) var left: Int?
    public private(set) var innovation: Lesson?
    public var name: String { "\(design.mark) Nib • \(birth).\(design.id)" }
    public var asksToLeave: Bool { trust >= 3 && home == .deck && !damaged && left == nil }

    mutating func remember(_ day: Int, _ words: String) {
        memories.append("D\(day)   " + words)
        if memories.count > 40 { memories.remove(at: 1) }
    }

    public func response(to pattern: Int) -> Lesson {
        if let lesson = lessons[pattern] { return lesson }
        if let innovation, innovation.pattern == pattern { return innovation }
        return Lesson(pattern: pattern, signal: design.calls.indices.contains(pattern) && design.calls[pattern],
                      source: "inherited from design \(design.id)")
    }

    mutating func observe(_ sample: MachineReading, day: Int) {
        let choice = response(to: sample.pattern)
        replay.append(Decision(day: day, tick: sample.tick, pattern: sample.pattern, machine: sample.id,
                               signal: choice.signal, reason: choice.source))
        if replay.count > 24 { replay.removeFirst() }
        if trust == 0 { remember(day, "We watched \(sample.id) together at tick \(sample.tick).") }
        trust += 1
        if innovation == nil, choice.signal != sample.isLit, lessons[sample.pattern] == nil {
            innovation = Lesson(pattern: sample.pattern, signal: sample.isLit, source: "self-correction at \(sample.id) t\(sample.tick)")
            remember(day, "My call disagreed with the lamp. I invented a new response to \(sample.wings).")
        }
        if trust == 3 { remember(day, "I know the way to Ferry Row. I want to try it alone.") }
    }

    mutating func learn(_ examples: [Lesson], day: Int) {
        for example in examples { lessons[example.pattern] = example }
        if let source = examples.first?.source { remember(day, "Learned from \(source).") }
    }

    mutating func move(_ action: AgentAction, day: Int) {
        switch action {
        case .backup: backup = lessons; remember(day, "Saved my lessons. There is only one of me.")
        case .transfer:
            home = home == .deck ? .archive : .deck
            remember(day, "Moved to the \(home.rawValue) with all my memories.")
        case .repair:
            damaged = false
            lessons = backup ?? [:]
            remember(day, backup == nil ? "Repaired from design. My training was lost." : "Repaired using my lesson backup.")
        case .release:
            home = .away
            left = day
            remember(day, "Left with the porters. No keys to your deck.")
        case .farewell:
            home = .away
            left = day
            remember(day, "Back on the road.")
        default: break
        }
    }

    mutating func hurt(day: Int) {
        damaged = true
        remember(day, "Caught in the flatline while working. I need repair.")
    }

    mutating func returnToRow(day: Int) -> String? {
        guard home == .away, let left, day - left >= 2 else { return nil }
        home = .visiting
        let first = replay.first
        let memory = first.map { "Remember \($0.machine) at tick \($0.tick) on day \($0.day)?" } ?? "Remember our first walk?"
        remember(day, "I found my way back. \(memory)")
        return "\(name) visits from Ferry Row. \(memory)"
    }
}

extension MachineReading {
    public var pattern: Int { (a ? 2 : 0) + (b ? 1 : 0) }
    public var wings: String { ["––", "–B", "A–", "AB"][pattern] }
}

public enum AgentAction: Codable, Equatable, Sendable {
    case family(UInt64), branch(Int), hatch(Int)
    case teach(String, String, Int, Bool), follow, watch, stop
    case backup, repair, transfer, release, farewell
}

public struct Nursery: Codable, Equatable, Sendable {
    public private(set) var seed: UInt64 = 0
    public private(set) var designs: [Strain] = []
    public internal(set) var individual: Apprentice?
    public private(set) var remaining = 0
    public private(set) var watching = false
    private var batch: [Apprentice.Lesson] = []
    public var busy: Bool { remaining > 0 || watching }
    public var memory: Int { busy ? 2 : 0 }

    mutating func act(_ action: AgentAction, lessons: [Apprentice.Lesson], day: Int) {
        switch action {
        case .family(let number): seed = number; designs = Strain.founders(seed)
        case .branch(let i): designs.append(designs[i].offspring(id: designs.count, seed: seed))
        case .hatch(let i):
            individual = Apprentice(design: designs[i], birth: day)
            individual?.remember(day, "Woke up on your deck.")
        case .teach, .follow: remaining = 4; batch = lessons
        case .watch: watching = true
        case .stop: cancel()
        default: individual?.move(action, day: day)
        }
    }

    mutating func cancel() { remaining = 0; watching = false; batch = [] }

    mutating func tick(day: Int, cores: Int, sample: MachineReading?) {
        guard cores > 0, individual?.home == .deck, individual?.damaged == false else { return }
        if remaining > 0 {
            remaining = max(0, remaining - cores)
            if remaining == 0 { individual?.learn(batch, day: day); batch = [] }
        } else if watching, let sample { individual?.observe(sample, day: day) }
    }
}

extension Game {
    func examples(_ action: AgentAction) -> [Apprentice.Lesson] {
        switch action {
        case .teach(let job, let id, let tick, let signal):
            guard let tape = state.machineEvidence[job]?[id]?.first,
                  let sample = tape.readings.first(where: { $0.tick == tick }) else { return [] }
            return [.init(pattern: sample.pattern, signal: signal, source: "Z • \(job)/\(id) D\(tape.day) t\(tick)")]
        case .follow:
            guard let pet = state.workshop.pet, pet.learned else { return [] }
            return (0...3).map { .init(pattern: $0, signal: $0 == 3, source: "\(pet.name)’s glow gesture") }
        default: return []
        }
    }

    func objectionToAgent(_ action: AgentAction) -> String? {
        let lab = state.nursery, desk = state.phase == .desk
        guard !scenario.isPractice, desk || state.phase == .run else { return "The lab is offline." }
        switch action {
        case .family: return desk && lab.individual == nil ? nil : "A living family keeps its tree. Start at the desk."
        case .branch(let i): return desk && lab.designs.indices.contains(i) && lab.designs.count < 32 ? nil : "Pick a design at the desk. Limit 32."
        case .hatch(let i):
            guard state.hardware.gpu > 0 else { return "Fit a GPU from the Chandlery." }
            return desk && lab.designs.indices.contains(i) && lab.individual == nil ? nil : "One individual on this deck."
        case .stop: return lab.busy ? nil : "Nothing is running."
        default: break
        }
        guard let nib = lab.individual else { return "Wake a design at the desk." }
        switch action {
        case .repair: return desk && nib.damaged ? nil : "Only damaged agents need repair at home."
        case .transfer:
            return desk && !nib.damaged && state.workshop.home.layout != nil && (nib.home == .deck || nib.home == .archive) ? nil : "Connect a home archive first. Only residents can move."
        case .backup: return desk && nib.home == .deck && !nib.damaged ? nil : "Back up a healthy resident at the desk."
        case .release: return desk && nib.asksToLeave ? nil : "Wait until Nib asks to leave."
        case .farewell: return desk && nib.home == .visiting ? nil : "Nobody is visiting."
        case .watch, .teach, .follow:
            guard !desk, !lab.busy, nib.home == .deck, !nib.damaged else { return "Start one job inside a network with a healthy resident." }
            guard state.hardware.gpu > 0, memoryUsed + 2 <= state.hardware.memory else { return "Needs a GPU and two free memory." }
            if action != .watch && examples(action).isEmpty { return "Bring a recording or a trained mentor." }
            return nil
        default: return "Unavailable."
        }
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: Nursery.Type, forKey key: Key) throws -> Nursery {
        try decodeIfPresent(type, forKey: key) ?? Nursery()
    }
}
