/// Record the observations separately from a player's reconstruction.
/// Keep one witness per input so a short later visit cannot erase a discovery.
public struct ShoreEvidence: Codable, Equatable, Sendable {
    public struct Witness: Codable, Equatable, Sendable {
        public let day: Int
        public let reading: MachineReading
    }

    public private(set) var moth: [Witness] = []
    public private(set) var relay: [Witness] = []
    public var paired: Witness? { moth.first { $0.reading.isLit } }
    public var single: Witness? { moth.first { $0.reading.a != $0.reading.b } }
    public var ready: Bool { paired != nil && single != nil && !relay.isEmpty }

    mutating func recover(_ evidence: [String: [String: MachineEvidence]]) {
        func collect(_ tape: MachineEvidence?, into samples: inout [Witness]) {
            guard let tape else { return }
            for visit in [tape.first, tape.latestReturn].compactMap({ $0 }) {
                for reading in visit.readings where !samples.contains(where: { $0.reading.pattern == reading.pattern }) {
                    samples.append(Witness(day: visit.day, reading: reading))
                }
            }
        }
        collect(evidence["pawnshop"]?["moth"], into: &moth)
        collect(evidence["concord"]?["relay"], into: &relay)
    }
}

public enum Shore: String, Codable, CaseIterable, Sendable {
    case pools = "Mirror Pools", reeds = "Copper Reeds"
    public var clock: String { self == .pools ? "paired wings" : "either wing" }
    public var settlement: String { self == .pools ? "Stillwater" : "The Chimes" }
    public var institution: String { self == .pools ? "Keepers of the tide tables" : "Guild of hollow reeds" }
    public var invention: String { self == .pools ? "Moon wells catch the missing tide." : "Wind combs carry a call over the marsh." }

    // The local simulation and isolated visits use the same weather.
    func nextCensus(_ population: Int, at time: Int, seed: UInt64) -> (population: Int, seasons: Int) {
        var weather = SplitMix64(seed: seed &+ UInt64(time))
        let wind = 1 + Int(weather.next() % 3)
        let growth = (wind == 1 ? 0 : 1) + (time >= 8 ? 1 : 0)
        return (min(self == .pools ? 48 : 72, population + growth), time + (self == .pools ? 1 : wind))
    }

    /// The engineer can use any equivalent circuit, including packed designs.
    public func fits(_ circuit: Circuit) -> Bool {
        guard circuit.valid else { return false }
        return (0...3).allSatisfy { bits in
            let sample = MachineReading(id: "bench", tick: 0, a: bits & 2 != 0, b: bits & 1 != 0)
            return circuit.trace(sample).last == (self == .pools ? sample.isLit : bits > 0)
        }
    }
}

/// Named residents stay here. Beyond the home gate only a census and
/// a handful of turning points are simulated, regardless of elapsed days.
public struct Sanctuary: Codable, Equatable, Sendable {
    public struct Pupil: Codable, Equatable, Identifiable, Sendable {
        public let name: String
        public var id: String { name }
        public internal(set) var attempt: Int?
        public internal(set) var learned: Int?
        public internal(set) var teacher: String?
    }

    public enum Milestone: String, Codable, CaseIterable, Sendable {
        case hatch, demonstration, imitation, teaching, crossing, guild, discovery
    }

    public struct Memory: Codable, Equatable, Sendable {
        public let day: Int
        public let season: Int
        public let event: Milestone
    }

    public let shore: Shore
    public let mark: Int
    public let regulator: Circuit
    public private(set) var season = 0
    public private(set) var food = 3
    public private(set) var residents = 3
    public private(set) var pupils = [Pupil(name: "Ash"), Pupil(name: "Rue")]
    public private(set) var tradition: Companion.Repair?
    public private(set) var memories: [Memory] = []
    public private(set) var outpost = 0
    public private(set) var localTime = 0
    public private(set) var discovery = false
    public private(set) var guild = false
    public var crest: String { Self.crest(mark) }

    public static func crest(_ mark: Int) -> String {
        switch mark { case 0: "◈"; case 1: "✧"; case 2: "◉"; default: "◇" }
    }

    init(_ shore: Shore, mark: Int, circuit: Circuit, day: Int) {
        self.shore = shore
        self.mark = mark
        regulator = circuit
        remember(.hatch, day)
    }

    private mutating func remember(_ event: Milestone, _ day: Int) {
        memories.append(Memory(day: day, season: season, event: event))
    }

    mutating func advance(day: Int, capacity: Int, mentor: Companion?, lantern: Bool, seed: UInt64) {
        // The regulator feeds the home brood first. Spare energy buys
        // subjective time. A suspended archive cannot starve the brood.
        if capacity > 0 {
            let harvest = shore == .reeds ? 2 : 1 + (season % 2)
            food = min(8, food + harvest + capacity - 1 + (lantern ? 1 : 0))
            let turns = min(capacity + (lantern ? 1 : 0), food)
            food -= turns
            for _ in 0..<turns {
                season += 1
                if residents < 12 && season.isMultiple(of: shore == .pools ? 3 : 2) { residents += 1 }
                if let mentor, mentor.learned { teach(mentor, day: day) }
                if outpost == 0, pupils[1].learned != nil, residents >= 6 {
                    residents -= 2
                    outpost = 2
                    remember(.crossing, day)
                }
            }
        }
        guard outpost > 0 else { return }
        // Independent of the archive from the crossing onward.
        (outpost, localTime) = shore.nextCensus(outpost, at: localTime, seed: seed)
        if !guild, localTime >= 3 { guild = true; remember(.guild, day) }
        if !discovery, localTime >= 8 { discovery = true; remember(.discovery, day) }
    }

    private mutating func teach(_ mentor: Companion, day: Int) {
        guard let i = pupils.firstIndex(where: { $0.learned == nil }) else { return }
        if tradition == nil {
            tradition = mentor.repair
            remember(.demonstration, day)
        } else if pupils[i].attempt == nil {
            pupils[i].attempt = day
            pupils[i].teacher = i == 0 ? mentor.name : pupils[0].name
        } else {
            pupils[i].learned = day
            remember(i == 0 ? .imitation : .teaching, day)
        }
    }

    public func projection(days: Int, from day: Int, capacity: Int, mentor: Companion?, lantern: Bool, seed: UInt64) -> Self {
        var copy = self
        for offset in 0..<min(30, max(0, days)) {
            copy.advance(day: day + offset + 1, capacity: capacity, mentor: mentor, lantern: lantern, seed: seed)
        }
        return copy
    }
}

public enum ArchiveAction: Equatable, Codable, Sendable {
    case restore(Shore)
    case reconstruct(Shore), report
    case verify(Companion.Repair), echoTradition(Bool)
    case contact(History, History.Selection)
}

public struct Archive: Codable, Equatable, Sendable {
    public internal(set) var evidence = ShoreEvidence()
    public internal(set) var sanctuary: Sanctuary?
    public internal(set) var hypothesis: Shore?
    public internal(set) var lantern = false
    public internal(set) var published = false
    public internal(set) var inherited: History?
    public internal(set) var sightings = 0
    public internal(set) var verified = false
    public internal(set) var echoes = false
    public internal(set) var contacts: [History.Encounter] = []

    public init() {}

    mutating func observe(_ job: String, run: Run, evidence: [String: [String: MachineEvidence]]) {
        guard job == "pawnshop" || job == "concord" else { return }
        self.evidence.recover(evidence)
        if inherited != nil, job == "pawnshop", run.machineLogs["moth"]?.readings.isEmpty == false {
            sightings = min(2, sightings + 1)
        }
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: Archive.Type, forKey key: Key) throws -> Archive {
        try decodeIfPresent(type, forKey: key) ?? Archive()
    }
}

extension Game {
    public var shoreEvidence: ShoreEvidence {
        var proof = state.archive.evidence
        proof.recover(state.machineEvidence)
        return proof
    }

    /// An optional second gesture. It never replaces a local repair or skill.
    public var ancestralPose: Companion? {
        guard state.archive.verified, state.archive.echoes, let visitor = state.archive.inherited,
              let pet = state.workshop.pet else { return nil }
        return Companion(name: pet.name, repair: visitor.tradition, learned: true)
    }

    public func forecastShore(days: Int) -> Sanctuary? {
        let home = state.workshop.home
        return state.archive.sanctuary?.projection(days: days, from: state.day, capacity: home.layout?.capacity ?? 0,
            mentor: state.workshop.pet, lantern: state.archive.lantern, seed: branchID)
    }

    func objectionToArchive(_ action: ArchiveAction) -> String? {
        guard state.phase == .desk, !scenario.isPractice else { return "Return to your own desk." }
        let book = state.archive
        switch action {
        case .restore(let shore):
            guard book.sanctuary == nil else { return "The colony already has a home." }
            guard shoreEvidence.ready else { return "Bring a paired and a single wing from Ottoline’s and a relay sample from Concord." }
            guard state.workshop.home.layout != nil else { return "Connect your home archive in Network." }
            guard let circuit = state.workshop.blueprint, shore.fits(circuit) else {
                return "Save a circuit that signals on \(shore.clock) and stays dark otherwise."
            }
        case .reconstruct:
            guard !book.lantern else { return "The tide lantern is already restored." }
            guard shoreEvidence.ready else { return "The museum needs both fragments and a counterexample." }
            guard book.sanctuary?.outpost ?? 0 > 0 else { return "Find a crossing trail in the settlement first." }
        case .report:
            guard book.lantern && !book.published else { return "Restore the lantern before sending a single report." }
        case .echoTradition(let enabled):
            guard book.verified, state.workshop.pet != nil, book.echoes != enabled else { return "Verify the capsule and repair your companion first." }
        case .verify:
            guard book.inherited != nil, book.sightings == 2, !book.verified else { return "Follow the visitor on two expeditions first." }
        case .contact(let history, let selection):
            guard history.valid, history.path.last != branchID else { return "This is not a separate visiting branch." }
            guard book.contacts.count < 8 else { return "The visitor book is full." }
            guard !book.contacts.contains(where: { $0.path.last == history.path.last }) else { return "Already recorded. This branch cannot replace an earlier encounter." }
            guard selection != .design || history.design != nil else { return "No shared design." }
            guard selection != .relic || history.lantern else { return "No shared relic." }
        }
        return nil
    }
}

extension GameState {
    mutating func archiveAction(_ action: ArchiveAction) {
        switch action {
        case .restore(let shore):
            guard let design = workshop.blueprint else { return }
            archive.evidence.recover(machineEvidence)
            let mark = archive.verified ? archive.inherited?.mark : nil
            archive.sanctuary = Sanctuary(shore, mark: mark ?? Int(city.seed % 4), circuit: design, day: day)
        case .reconstruct(let place):
            archive.evidence.recover(machineEvidence)
            archive.hypothesis = place
            // The old lantern follows the recorded light, not the modern habitat.
            archive.lantern = archive.evidence.ready && archive.evidence.moth.allSatisfy { sample in
                let r = sample.reading
                let predicted = place == .pools ? r.a && r.b : r.a || r.b
                return predicted == r.isLit
            }
        case .report:
            archive.published = true
            city.record(day, "Museum accession • A tide lantern from the lost ferry. The porters add a page to their tide tables.")
        case .echoTradition(let enabled): archive.echoes = enabled
        case .verify(let motion):
            archive.verified = archive.inherited?.tradition == motion
            if archive.verified { city.record(day, "The capsule seal matches the visitor’s steps. A new generation is confirmed.") }
        case .contact(let history, let selection):
            archive.contacts.append(History.Encounter(history, selection: selection))
            city.record(day, "Museum exchange • \(selection.rawValue) from branch \(history.label).")
        }
    }
}
