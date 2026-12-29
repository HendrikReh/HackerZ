/// Two movable devices on a two by two backplane. Socket zero is the deck.
/// A daisy chain has to share one line. Direct feeds give the archive a
/// second transfer and leave the gate free to answer a visitor.
public struct HomeLayout: Codable, Equatable, Sendable {
    public var archive: Int
    public var gate: Int
    public var feed: Feed
    public enum Feed: String, Codable, CaseIterable, Sendable {
        case direct, viaGate, viaArchive
        public var label: String {
            switch self { case .direct: "Direct"; case .viaGate: "Via gate"; case .viaArchive: "Via archive" }
        }
    }

    public init(archive: Int = 1, gate: Int = 2, feed: Feed = .viaGate) {
        self.archive = archive
        self.gate = gate
        self.feed = feed
    }

    public var links: [[Int]] {
        switch feed {
        case .direct: [[0, gate], [0, archive]]
        case .viaGate: [[0, gate], [gate, archive]]
        case .viaArchive: [[0, archive], [archive, gate]]
        }
    }

    public var valid: Bool { (1...3).contains(archive) && (1...3).contains(gate) && gate != archive }
    public var memory: Int { feed == .direct ? 4 : 3 }
    public var capacity: Int { feed == .direct ? 2 : 1 }
}

public struct Guardian: Codable, Equatable, Sendable {
    public enum Eye: String, Codable, CaseIterable, Sendable { case knock, seal }
    public enum Response: String, Codable, CaseIterable, Sendable { case ask, shelter, refuse }
    public var eye: Eye
    public var response: Response
    public var delegates: Bool
    public var mark: String { eye == .knock ? "◇" : "◉" }

    public init(eye: Eye = .knock, response: Response = .ask, delegates: Bool = false) {
        self.eye = eye
        self.response = response
        self.delegates = delegates
    }

    /// The guardian may inspect a knock or a seal, never the visitor's motive.
    public func decision(sealed: Bool) -> Response {
        eye == .seal && !sealed ? .refuse : response
    }
}

public struct Homestead: Codable, Equatable, Sendable {
    public enum Visit: String, Codable, Sendable { case quiet, knocking, talking, sheltered, refused }
    public internal(set) var layout: HomeLayout?
    public internal(set) var guardICE: Guardian?
    public internal(set) var visit = Visit.quiet
    public struct Indexed: Codable, Equatable, Sendable {
        public let job: String
        public let day: Int
        public let reading: MachineReading
    }

    /// The clerk keeps a small independent collection. A later recording can
    /// replace the return tape without erasing a sample the clerk has filed.
    public internal(set) var index: [Indexed] = []
    public var archived: Int { index.count }

    public func mismatches(_ circuit: Circuit) -> [Indexed] {
        index.filter { circuit.trace($0.reading).last != $0.reading.isLit }
    }

    mutating func file(_ evidence: [String: [String: MachineEvidence]], limit: Int) {
        var remaining = min(limit, 96 - index.count)
        guard remaining > 0 else { return }
        for job in evidence.keys.sorted() {
            guard let machines = evidence[job] else { continue }
            for id in machines.keys.sorted() {
                guard let e = machines[id] else { continue }
                for tape in [e.first, e.latestReturn].compactMap({ $0 }) {
                    for sample in tape.readings {
                        let entry = Indexed(job: job, day: tape.day, reading: sample)
                        guard !index.contains(entry) else { continue }
                        index.append(entry)
                        remaining -= 1
                        if remaining == 0 { return }
                    }
                }
            }
        }
    }

    public internal(set) var history: [String] = []
    public internal(set) var deployments = 0
    public internal(set) var firstInstalled: Int?
    public internal(set) var paused = false

    mutating func note(_ day: Int, _ line: String) {
        history.append("Day \(day)   " + line)
        history = Array(history.suffix(16))
    }

    mutating func respond(_ response: Guardian.Response, day: Int) {
        switch response {
        case .ask:
            visit = .talking
            note(day, "Ferry answers. “I carry one last letter. Will you keep it dry until morning?”")
        case .shelter:
            visit = .sheltered
            paused = true
            note(day, "Ferry takes shelter. The archive yields a shift to keep the letter safe.")
        case .refuse:
            visit = .refused
            note(day, "The gate closes. Ferry leaves for the public store.")
        }
    }

    mutating func advance(day: Int, evidence: [String: [String: MachineEvidence]]) {
        guard let layout else { return }
        if paused { paused = false; note(day, "Ferry collected the letter. The archive is free again.") }
        else { file(evidence, limit: layout.capacity) }
        guard let ice = guardICE, visit == .quiet else { return }
        visit = .knocking
        note(day, "A courier followed your archive beacon. Two knocks. No seal.")
        if ice.delegates {
            let choice = ice.decision(sealed: false)
            note(day, "\(ice.mark) Read \(ice.eye.rawValue) → \(choice.rawValue)")
            respond(choice, day: day)
        }
    }
}
