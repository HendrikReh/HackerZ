/// A plan is public only after the next visit. Until then the desk displays
/// the last survey, even if a maintenance notice has arrived in the mail.
public struct FerryRow: Codable, Equatable, Sendable {
    public struct Revision: Codable, Equatable, Sendable {
        public let day: Int
        public let witnessed: Bool
        let east: Bool
        public var id: String { "ferry-row-\(day)" }
        public var headline: String {
            witnessed ? "Ottoline’s shutters the delivery lane after a sighting." :
                "No intruder on tape. Ottoline’s opens a collectors’ lane."
        }
        var notice: Scenario.Document {
            Scenario.Document(id: id, title: "Revised floor plan • Day \(day)", sender: "Ferry Row porters",
                place: "inbox", fromDay: day, untilDay: nil,
                body: headline + "\n\nWindow display moved. Our old plan is out of date. Check the brass directory at the Shop Door on your next visit.")
        }
    }

    public enum Project: String, Codable, CaseIterable, Sendable {
        case survey = "Window survey", light = "Lamp calibration"
        public var brief: String {
            switch self {
            case .survey: "Visit the Shop Window and make it out unseen."
            case .light: "Record the moth lit and unlit in one visit and get out."
            }
        }
        public var fee: Int { self == .survey ? 75 : 40 }
    }

    public struct Trade: Codable, Equatable, Sendable {
        public let day: Int
        public let pattern: Circuit
        public let price: Int
    }

    /// Freeze the score alongside the story. Later work can change a career.
    public struct Closing: Codable, Equatable, Sendable {
        public let day, runs, version, credits, reputation, memories, jobs: Int

        public init(_ state: GameState, jobs: [Scenario]) {
            day = state.day
            runs = state.runs
            version = state.version
            credits = state.career.credits
            reputation = state.career.reputation
            memories = state.memories.count
            self.jobs = jobs.count { $0.terms != nil && state.career.done[$0.id] != nil }
        }
    }

    public internal(set) var closing: Closing?
    var previousJob: String?
    public private(set) var changes: [Revision] = []
    public internal(set) var observed: Revision?
    public var stale: Bool { changes.last != observed }
    public private(set) var history: [String] = []
    public internal(set) var trade: Trade?
    public internal(set) var project: Project?
    public private(set) var completed: Set<Project> = []
    public private(set) var visits = 0
    public private(set) var meetings = 0
    public internal(set) var lastReading: String?
    public internal(set) var seed: UInt64 = 0

    mutating func record(_ day: Int, _ message: String) {
        history.append("D\(day)   " + message)
        if history.count > 80 { history.removeFirst() }
    }

    mutating func finish(_ run: Run, day: Int, survived: Bool) -> Int {
        visits += 1
        if run.metRival {
            meetings += 1
            record(day, "\(run.rivalName ?? "Rill") crossed your path. \(lastReading ?? "No instrument exchanged.")")
        }
        lastReading = nil
        var pay = 0
        if survived, let project {
            let tape = run.machineLogs["moth"]?.readings ?? []
            let success = project == .survey ? run.visited.contains("window") && run.isClean :
                tape.contains(where: \.isLit) && tape.contains { !$0.isLit }
            if success {
                completed.insert(project)
                pay = project.fee
                record(day, "\(project.rawValue) delivered to the porters • +\(pay) cr")
                self.project = nil
            }
        }
        guard !run.isClean || !survived || run.visited.count > 1 || run.hasRecord else { return pay }
        var rng = SplitMix64(seed: seed &+ UInt64(day))
        let revision = Revision(day: day + 1, witnessed: !survived || !run.isClean, east: rng.next() & 1 == 1)
        changes.append(revision)
        record(day + 1, revision.headline)
        return pay
    }
}

extension Scenario {
    func surveyedPlan(_ city: FerryRow) -> Scenario {
        guard id == "pawnshop", let plan = city.observed,
              let i = nodes.firstIndex(where: { $0.id == "window" }) else { return self }
        var result = self
        result.nodes[i].position = [plan.east ? 0.6 : -5.3, plan.witnessed ? 0.6 : 1.6, -4.5]
        // Keep every authored link and patrol loop. A sighting diverts
        // deliveries to the back. A quiet visit opens a public shortcut.
        result.edges.append(Edge(a: plan.witnessed ? "back" : "door", b: "window", oneWay: plan.witnessed))
        return result
    }
}

public enum CityAction: Codable, Equatable, Sendable {
    case resume, review
    case commission(FerryRow.Project?)
    case licence(gift: Bool)
}

extension Game {
    public func charted(_ job: Scenario) -> Scenario { job.surveyedPlan(state.city) }

    public var licencePrice: Int { 30 + 5 * (state.day % 3) }
    public var buyerHere: Bool { state.day % 3 != 0 }
    public var outdatedPlan: Bool { scenario.id == "pawnshop" && state.city.stale }

    func objectionToCity(_ action: CityAction) -> String? {
        guard !scenario.isPractice else { return "The city is outside the lesson." }
        if action == .resume {
            return state.phase == .epilogue && state.ending != nil ? nil : "No ending to return from."
        }
        guard state.phase == .desk else { return "Only at the desk." }
        switch action {
        case .resume: break
        case .review: return state.ending == nil ? "No ending yet." : nil
        case .commission(let job):
            guard world.scenario("pawnshop") != nil else { return "No porters here." }
            if let job, state.city.completed.contains(job) { return "Already paid." }
            if job == state.city.project { return "Already selected." }
        case .licence(let gift):
            guard state.workshop.blueprint?.valid == true else { return "Save a working design in the workshop." }
            guard state.city.trade == nil else { return "Rill already has your design." }
            if !gift && !buyerHere { return "The Undertow broker returns tomorrow." }
        }
        return nil
    }
}

extension GameState {
    mutating func enterRow() {
        guard job == "pawnshop" else { return }
        city.observed = city.changes.last
        if version > 1 && city.visits % 2 == 1 {
            run?.rivalName = "Z.\(version - 1) • stray copy"
        } else {
            run?.rivalName = "Rill"
        }
        run?.rivalNode = "window"
    }

    mutating func moveRival() {
        guard job == "pawnshop", let current = run, let name = current.rivalName else { return }
        let route = ["window", "counter", "door", "counter"]
        let rill = name == "Rill"
        let pace = rill && (city.trade != nil || city.meetings >= 2) ? 1 : 2
        let node = route[current.tick / pace % route.count]
        run?.rivalNode = node
        if node == current.position { run?.metRival = true }
        guard rill, node == "door", let deal = city.trade,
              let sample = current.machineLogs["moth"]?.readings.last, sample.tick == current.tick,
              let result = deal.pattern.trace(sample).last else { return }
        let reply = deal.price == 0 ? "Rill sends you the reading" : "Rill posts the reading to Undertow"
        city.lastReading = "\(reply) • t\(sample.tick) • your circuit says \(result ? "light" : "dark")."
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: FerryRow.Type, forKey key: Key) throws -> FerryRow {
        try decodeIfPresent(type, forKey: key) ?? FerryRow()
    }
}
