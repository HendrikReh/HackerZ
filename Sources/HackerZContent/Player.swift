import HackerZCore

/// Plays the game by its own rules. Used to balance it, to test it and to drive the demo.
public struct Player: Sendable {
    public let start: Game
    public private(set) var game: Game
    /// Everything done so far, ready to be replayed.
    public private(set) var actions: [Action] = []
    public private(set) var events: [Event] = []
    /// Whether the last failed search ran out of patience instead of possibilities.
    public private(set) var gaveUp = false

    public init(_ game: Game) {
        start = game
        self.game = game
    }

    public mutating func perform(_ action: Action) {
        actions.append(action)
        events += game.apply(action)
    }

    /// Finds the quietest way to reach a goal and takes it. Never walks into ICE. False if there is no way.
    /// - Parameters:
    ///   - node: where the goal is, if it is a place. Makes the search look there first.
    ///   - work: ticks of computing that are still ahead, as far as anyone can tell.
    ///   - isThorough: keeps apart situations that differ only in what the ICE has learned.
    ///     Needed to prove that there is no way, and much slower.
    @discardableResult
    public mutating func reach(at node: NodeID? = nil, using allowed: (Action) -> Bool = { _ in true },
                               saying phrase: String? = nil, work: (Game) -> Int = { _ in 0 },
                               limit: Int = 60_000, isThorough: Bool = false, _ goal: (Game) -> Bool) -> Bool {
        if goal(game) { return true }
        struct Key: Hashable {
            let position: NodeID, ice: [Ice], locks: [NodeID: Int], running: [Running], seen: [Part: Int]
            let library: Int, chart: Int, hasRecord: Bool
            init(_ state: GameState, _ run: Run, _ isThorough: Bool) {
                position = run.position
                ice = run.ice
                locks = run.locks
                running = run.running
                seen = isThorough ? state.seen : [:]
                library = state.library.count
                chart = state.chart.surveyed.count
                hasRecord = run.hasRecord
            }
        }
        var steps: [(game: Game, action: Action, parent: Int)] = []
        var open: [[(Game, Int)]] = [[(game, -1)]]
        var known: Set<Key> = []
        var cost = 0, expanded = 0
        func price(_ game: Game) -> Int {
            guard let run = game.state.run else { return 0 }
            let ahead = node.map { game.scenario.hops(from: run.position, to: $0) } ?? 0
            // Time counts extra. People do not wait ten ticks to save one point of trace.
            return run.trace + run.tick * 2 + (ahead + work(game)) * 3
        }
        let base = price(game)
        gaveUp = false

        while cost < open.count, expanded < limit {
            guard let (current, index) = open[cost].popLast() else { cost += 1; continue }
            if goal(current) {
                var path: [Action] = []
                var at = index
                while at >= 0 { path.append(steps[at].action); at = steps[at].parent }
                for action in path.reversed() { perform(action) }
                return true
            }
            guard current.state.phase == .run, let run = current.state.run, known.insert(Key(current.state, run, isThorough)).inserted
            else { continue }
            expanded += 1
            let spoken = phrase.map(Action.say).flatMap { current.objection(to: $0) == nil ? $0 : nil }
            for action in current.options().filter({ !$0.isExperiment && !$0.isStop && allowed($0) }) + [spoken].compactMap({ $0 }) {
                var next = current
                let events = next.apply(action)
                let hurt = events.contains {
                    // Nor does anyone sensible abandon a program halfway.
                    switch $0 { case .caught, .flatlined, .lockdown, .badgeFlagged, .stopped, .fizzled: true; default: false }
                }
                if hurt { continue }
                steps.append((next, action, index))
                let bucket = max(cost, price(next) - base)
                while open.count <= bucket { open.append([]) }
                open[bucket].append((next, steps.count - 1))
            }
        }
        gaveUp = expanded >= limit
        return false
    }

    public var trace: Int { game.state.run?.trace ?? 0 }
}

extension Action {
    /// Good players do not start what they are going to stop.
    fileprivate var isExperiment: Bool { if case .delayPulse = self { true } else { false } }
    fileprivate var isStop: Bool { if case .stop = self { true } else { false } }
}

/// Ways to play Record 026.
public enum Route: String, CaseIterable, Sendable {
    /// Read the mail first, steal second.
    case quiet
    /// No reading, no masks, one night.
    case loud
    /// Walk straight into the Mortician.
    case doomed

    /// Plays from a fresh start until the record is out, or the plan fails.
    public func play(_ scenario: Scenario, seed: UInt64, _ difficulty: Difficulty = .normal) -> (player: Player, won: Bool) {
        var player = Player(Game(scenario, seed: seed))
        if difficulty != .normal { player.perform(.play(difficulty)) }
        let won = switch self {
        case .quiet: player.scout() && player.stealQuietly()
        case .loud: player.stealLoudly()
        case .doomed: player.die()
        }
        return (player, won)
    }
}

extension Player {
    private func isOut(_ game: Game) -> Bool { game.state.phase == .verdict }

    /// First night: read everything that is not behind a lock, then leave.
    public mutating func scout() -> Bool {
        perform(.jackIn)
        for document in ["directory", "mailthread", "rosterweek", "ticket"] {
            let found = reach { game in game.state.library.contains { $0.hasPrefix(document) } }
            guard found else { return false }
        }
        return reach { $0.state.phase == .desk }
    }

    /// Wears the porter's badge and talks to the vault. Only knows what it has read.
    public mutating func stealQuietly(limit: Int = 200_000) -> Bool {
        let day = game.state.day
        let needed = ["mailthread", "rosterweek"] + game.scenario.documents
            .filter { $0.id.hasPrefix("ticket") && $0.exists(on: day) }.map(\.id)
        guard needed.allSatisfy(game.state.library.contains) else { return false }
        perform(.wear("lindqvist"))
        for program in game.state.deck { perform(.scrap(program.id)) }
        // Patrols cross the corridor too often to stand there and wait for the lock.
        perform(.build(.breaker, .drift, .delayed))
        perform(.build(.leech, .drift, .direct))
        perform(.build(.lull, .drift, .direct))
        perform(.build(.lull, .bare, .direct))
        perform(.jackIn)
        let vault = game.scenario.vault.node
        let direct = theft(open: ["cold"])
        let phrase = game.scenario.vault.phrase(on: day)
        return reach(at: vault, using: direct, saying: phrase, work: work(on: ["cold"]), limit: limit) { $0.state.run?.hasRecord == true }
            && reach(at: "dock", using: direct, isOut)
    }

    /// Leaves out everything that has nothing to do with the theft.
    private func theft(open locks: Set<NodeID>) -> (Action) -> Bool {
        let programs = Dictionary(uniqueKeysWithValues: game.state.deck.map { ($0.id, $0.payload) })
        let aside: Set<NodeID> = ["mail", "roster", "compliance", "dead"]
        return { action in
            switch action {
            case .move(let node): !aside.contains(node)
            case .browse: false
            case .use(let id, let node):
                switch programs[id] {
                case .breaker: locks.contains(node)
                case .leech: node == "vault"
                default: !aside.contains(node)
                }
            default: true
            }
        }
    }

    /// What there is left to compute until the record is copied.
    private func work(on locks: Set<NodeID>) -> (Game) -> Int {
        { game in
            guard let run = game.state.run, !run.hasRecord else { return 0 }
            let left = game.ticksLeft
            func ticks(_ payload: Payload, _ node: NodeID) -> Int {
                if let item = run.running.first(where: { $0.program.payload == payload && $0.node == node }) { return left[item.id] ?? 0 }
                guard let program = game.state.deck.first(where: { $0.payload == payload }) else { return 0 }
                return game.forecast(program, at: node).time
            }
            let doors = locks.filter { (run.locks[$0] ?? 0) > 0 }.map { ticks(.breaker, $0) }.reduce(0, +)
            return doors + ticks(.leech, game.scenario.recordNode)
        }
    }

    public mutating func stealLoudly(limit: Int = 60_000, isThorough: Bool = false) -> Bool {
        for program in game.state.deck { perform(.scrap(program.id)) }
        perform(.build(.breaker, .bare, .direct))
        perform(.build(.leech, .bare, .direct))
        perform(.build(.lull, .bare, .direct))
        perform(.jackIn)
        let vault = game.scenario.vault.node
        let direct = theft(open: ["cold", vault])
        return reach(at: vault, using: direct, work: work(on: ["cold", vault]), limit: limit, isThorough: isThorough) { $0.state.run?.hasRecord == true }
            && reach(at: "dock", using: direct, isOut)
    }

    /// Breaks everything a loud thief breaks, then leaves without the record.
    public mutating func practiseLoudly() -> Bool {
        perform(.build(.breaker, .bare, .direct))
        perform(.build(.leech, .bare, .direct))
        perform(.build(.lull, .bare, .direct))
        perform(.jackIn)
        let vault = game.scenario.vault.node
        let direct = theft(open: ["cold", vault])
        return reach(at: vault, using: direct) { $0.state.run?.locks[vault] == 0 }
            && reach(at: "dock", using: direct) { $0.state.phase == .desk }
    }

    /// Opens the Cold Aisle and waits for the end.
    public mutating func die() -> Bool {
        perform(.build(.breaker, .bare, .direct))
        perform(.build(.leech, .drift, .direct))
        perform(.build(.lull, .bare, .direct))
        perform(.jackIn)
        guard reach(at: "cold", { $0.state.run?.position == "cold" }) else { return false }
        for _ in 0..<40 where game.state.phase == .run { perform(.wait) }
        return game.state.phase == .flatline
    }
}

/// The small jobs. One way of playing fits them all.
extension Player {
    /// Takes the job, reads the clues on the way, talks to the door and leaves with what it came for.
    /// Only knows what it has read.
    public mutating func work(on job: Scenario, limit: Int = 60_000, scope: Circuit? = nil) -> Bool {
        var tools: [(Payload, Mask, Delivery)] = [(.leech, .drift, .direct), (.lull, .drift, .direct), (.lull, .bare, .direct)]
        if scope == nil { tools.insert((.breaker, .drift, .delayed), at: 0) }
        guard goBackIn(job, with: tools) else { return false }
        if let scope {
            perform(.workshop(.compile(scope)))
            guard let item = game.state.deck.last, item.circuit == scope else { return false }
            perform(.use(item.id, at: job.start))
            for _ in 0..<5 { perform(.wait) }
            perform(.stop(item.id))
        }
        let vault = job.vault.node, doors = doors(to: job.recordNode)
        let sensible = only(breaking: doors.subtracting([vault]), copying: job.recordNode)
        for clue in job.vault.clues ?? [] {
            guard let place = job.document(clue)?.place,
                  reach(at: place, using: sensible, limit: limit, { $0.state.library.contains(clue) }) else { return false }
        }
        let phrase = job.vault.phrase(on: game.state.day)
        return reach(at: vault, using: sensible, saying: phrase, work: Self.left(at: doors.subtracting([vault])), limit: limit) { $0.state.run?.hasRecord == true }
            && reach(using: sensible, limit: limit) { $0.state.phase == .desk }
    }

    /// Finds out what has happened, night after night, and tells everybody who has asked. Goes to the papers one by one,
    /// the closest first, and leaves before it gets hot. Returns the nights it took, or `nil` if it never found out.
    public mutating func solve(_ job: Scenario, nights: Int = 12, limit: Int = 60_000) -> Int? {
        guard let inquiry = job.inquiry else { return nil }
        func missing(_ game: Game) -> [Scenario.Document] {
            let answers = inquiry.blanks.compactMap { blank in blank.words.first { $0.id == inquiry.truth[blank.id] }?.from }
            // What proves it, what is needed to say it, and the clues to the vault.
            let wanted = Set(answers + (job.vault.clues ?? []))
            return job.documents.filter { wanted.contains($0.id) && $0.exists(on: game.state.day) && !game.state.library.contains($0.id) }
        }
        while !game.isOffered(job) { perform(.sleep) }
        for night in 1...nights {
            let papers = missing(game).filter { $0.place != "inbox" }
            guard !papers.isEmpty || !game.state.library.contains(job.recordDocument) else {
                for id in game.state.library where !game.state.read.contains(id) { perform(.read(id)) }
                for listener in game.listeners(of: job) { perform(.tell(listener.id, inquiry.truth)) }
                perform(.sleep)
                return night - 1
            }
            guard goBackIn(job, with: [(.breaker, .drift, .delayed), (.leech, .drift, .direct), (.lull, .drift, .direct), (.lull, .bare, .direct)]) else { return nil }
            // One thing at a time: the next paper, or the vault once there is nothing left to read.
            let goal = papers.min { game.scenario.hops(from: job.start, to: $0.place) < game.scenario.hops(from: job.start, to: $1.place) }
            let place = goal?.place ?? job.recordNode, doors = doors(to: place), sensible = only(breaking: goal == nil ? doors.subtracting([job.vault.node]) : doors, copying: place)
            let found = reach(at: place, using: sensible, saying: goal == nil ? job.vault.phrase(on: game.state.day) : nil, work: Self.left(at: doors), limit: limit) { game in
                goal.map { game.state.library.contains($0.id) } ?? (game.state.run?.hasRecord == true)
            }
            guard found, reach(using: sensible, limit: limit, { $0.state.phase == .desk }) else { return nil }
        }
        return nil
    }

    /// A night for one piece of loot and nothing else. Quiet if possible, or fast where something sleeps only for a moment.
    public mutating func fetch(_ loot: Scenario.Loot, from job: Scenario, limit: Int = 200_000) -> Bool {
        var isUnsure = false
        for mask in [Mask.drift, .bare] {
            var attempt = self
            if attempt.fetch(loot, from: job, mask, limit) { self = attempt; return true }
            isUnsure = isUnsure || attempt.gaveUp
        }
        gaveUp = isUnsure
        return false
    }

    private mutating func fetch(_ loot: Scenario.Loot, from job: Scenario, _ mask: Mask, _ limit: Int) -> Bool {
        guard goBackIn(job, with: [(.breaker, .drift, .delayed), (.leech, mask, .direct), (.lull, .drift, .direct), (.lull, .bare, .direct)]) else { return false }
        let doors = doors(to: loot.node), sensible = only(breaking: doors, copying: loot.node)
        return reach(at: loot.node, using: sensible, work: Self.left(at: doors), limit: limit) { $0.state.run?.haul.loot.contains(loot.id) == true }
            && reach(using: sensible, limit: limit) { $0.state.phase == .desk }
    }

    private mutating func goBackIn(_ job: Scenario, with programs: [(Payload, Mask, Delivery)]) -> Bool {
        // The main contract is chosen whenever nothing else is.
        perform(.choose(job.isMain ? nil : job.id))
        // Whoever comes with the same tricks every night finds them blocked.
        while (game.state.seen.values.max() ?? 0) >= Balance.notedAt - 1 { perform(.sleep) }
        for program in game.state.deck where !program.isGift { perform(.scrap(program.id)) }
        for (payload, mask, delivery) in programs { perform(.build(payload, mask, delivery)) }
        perform(.jackIn)
        return game.state.phase == .run && game.scenario.id == job.id
    }

    /// Locked places on the way, including the last one.
    private func doors(to node: NodeID) -> Set<NodeID> {
        let way = game.scenario.path(from: game.scenario.start, to: node) ?? []
        return Set(way.filter { (game.state.run?.locks[$0] ?? 0) > 0 })
    }

    private func only(breaking doors: Set<NodeID>, copying node: NodeID) -> (Action) -> Bool {
        let programs = Dictionary(uniqueKeysWithValues: game.state.deck.map { ($0.id, $0.payload) })
        return { action in
            guard case .use(let id, let target) = action else { return true }
            return switch programs[id] {
            case .breaker: doors.contains(target)
            case .leech: target == node
            default: true
            }
        }
    }

    /// What is still to be computed at a door counts, or the search would put it off forever.
    private static func left(at doors: Set<NodeID>) -> (Game) -> Int {
        { game in doors.reduce(0) { $0 + (game.state.run?.locks[$1] ?? 0) } * 8 }
    }
}
