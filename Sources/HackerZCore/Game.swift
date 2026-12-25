/// The rules. Feed it actions, show the events.
public struct Game: Sendable {
    public let scenario: Scenario
    public private(set) var state: GameState

    public init(_ scenario: Scenario, seed: UInt64) {
        self.scenario = scenario
        state = GameState(memories: scenario.memories.map(\.id), random: SplitMix64(seed: seed))
        state.library = scenario.documents.filter { $0.place == "inbox" && $0.exists(on: 1) }.map(\.id)
    }

    /// Continue a saved game.
    public init(_ scenario: Scenario, state: GameState) {
        self.scenario = scenario
        self.state = state
    }

    /// Does one thing. An action that is not allowed changes nothing and returns `refused`.
    @discardableResult
    public mutating func apply(_ action: Action) -> [Event] {
        if let reason = objection(to: action) { return [.refused(reason)] }
        var events: [Event] = []
        switch action {
        case .read(let id): state.read.insert(id)
        case .build(let payload, let mask, let delivery):
            state.deck.append(Program(id: takeProgramID(), payload, mask, delivery))
        case .scrap(let id): state.deck.removeAll { $0.id == id }
        case .wear(let id): state.badge = id
        case .sleep: startNewDay(&events)
        case .jackIn: jackIn(&events)
        case .move(let node): move(to: node, &events)
        case .wait: pass(1, &events)
        case .browse: browse(&events)
        case .use(let id, let node):
            if let program = program(id) { use(program, at: node, &events) }
        case .say(let phrase): say(phrase, &events)
        case .jackOut: jackOut(&events)
        case .forget(let memory): reboot(losing: memory, &events)
        case .deliver(let id):
            state.ending = id
            state.phase = .epilogue
            events.append(.ended(id))
        }
        return events
    }

    // MARK: Questions the app asks

    public func has(_ perk: Scenario.Perk) -> Bool {
        scenario.memories.contains { $0.perk == perk && state.memories.contains($0.id) }
    }

    public var deckMemory: Int { scenario.deckMemory + (has(.deckSpace) ? 2 : 0) }
    public var deckUsed: Int { state.deck.reduce(0) { $0 + $1.size } }

    public func program(_ id: Int) -> Program? { state.deck.first { $0.id == id } }

    /// People whose badge you have read about.
    public var knownIdentities: [Scenario.Identity] {
        scenario.identities.filter { state.library.contains($0.knownFrom) }
    }

    /// Texts at a node that you do not have yet.
    public func documents(at node: NodeID) -> [Scenario.Document] {
        scenario.documents.filter {
            $0.place == node && $0.id != scenario.recordDocument && $0.exists(on: state.day)
                && !state.library.contains($0.id) && !scenario.relics.map(\.document).contains($0.id)
        }
    }

    public func holdsRecord(_ node: NodeID) -> Bool { node == scenario.recordNode && state.run?.hasRecord == false }

    public func exitIsOpen(_ node: NodeID) -> Bool {
        scenario.node(node)?.exitClosesAfter != nil && state.run?.closedExits.contains(node) == false
    }

    /// Ticks until this exit closes, once there is a lockdown.
    public func ticksUntilClosed(_ node: NodeID) -> Int? {
        guard let run = state.run, let at = run.lockdownAt, let after = scenario.node(node)?.exitClosesAfter,
              exitIsOpen(node) else { return nil }
        return at + after - run.tick
    }

    /// The price of using a program, as far as you can know it.
    public struct Forecast: Equatable, Sendable {
        /// Ticks you are busy.
        public let time: Int
        /// Trace it adds when it goes off.
        public let noise: Int
        /// Ticks until a planted program goes off. `nil` if it works right away or waits for ICE.
        public let fuse: Int?
        /// Mirror is only as good as the badge.
        public let dependsOnBadge: Bool
    }

    public func forecast(_ program: Program, at node: NodeID) -> Forecast {
        forecast(program, at: node, badgeHolds: true)
    }

    /// Why an action is not possible right now. `nil` if it is.
    public func objection(to action: Action) -> String? {
        switch action {
        case .read(let id):
            return state.library.contains(id) ? nil : "You do not have that file."
        case .build(let payload, let mask, let delivery):
            guard state.phase == .desk else { return "You can only build at the desk." }
            let size = Program(id: 0, payload, mask, delivery).size
            return deckUsed + size <= deckMemory ? nil : "Not enough deck memory."
        case .scrap(let id):
            guard state.phase == .desk else { return "You can only change the deck at the desk." }
            return program(id) == nil ? "That program is not in the deck." : nil
        case .wear(let id):
            guard state.phase == .desk else { return "Badges are set at the desk." }
            guard let id else { return nil }
            return knownIdentities.contains { $0.id == id } ? nil : "You know nobody by that name."
        case .sleep, .jackIn:
            return state.phase == .desk ? nil : "Not from here."
        case .move(let node): return objectionToMove(node)
        case .wait: return state.phase == .run ? nil : "Not from here."
        case .browse:
            guard let run = state.run, state.phase == .run else { return "Not from here." }
            if !documents(at: run.position).isEmpty { return nil }
            return holdsRecord(run.position) ? "The record is too large to read here. Copy it with a Leech." : "Nothing new to read here."
        case .use(let id, let node): return objectionToUse(id, node)
        case .say:
            guard let run = state.run, state.phase == .run else { return "Not from here." }
            guard (run.locks[scenario.vault.node] ?? 0) > 0 else { return "The vault is already open." }
            return scenario.neighbors(of: run.position).contains(scenario.vault.node) ? nil : "Nobody here is asking for a phrase."
        case .jackOut:
            guard let run = state.run, state.phase == .run else { return "Not from here." }
            guard scenario.node(run.position)?.exitClosesAfter != nil else { return "There is no way out here." }
            return exitIsOpen(run.position) ? nil : "This exit is closed."
        case .forget(let id):
            guard state.phase == .flatline else { return "Nobody is asking." }
            guard let id else { return state.memories.isEmpty ? nil : "Something has to go." }
            return state.memories.contains(id) ? nil : "You no longer have that."
        case .deliver(let id):
            guard state.phase == .verdict else { return "You have nothing to deliver." }
            return scenario.endings.contains { $0.id == id } ? nil : "Nobody by that name wants it."
        }
    }

    /// Everything you could do right now, except typing a phrase.
    public func options() -> [Action] {
        var all: [Action]
        switch state.phase {
        case .desk:
            all = [.sleep, .jackIn] + knownIdentities.map { .wear($0.id) }
            for payload in Payload.allCases { for mask in Mask.allCases { for delivery in Delivery.allCases {
                all.append(.build(payload, mask, delivery))
            } } }
        case .run:
            all = [.wait, .browse, .jackOut] + scenario.nodes.map { .move($0.id) }
            for program in state.deck { all += scenario.nodes.map { .use(program.id, at: $0.id) } }
        case .flatline: all = state.memories.isEmpty ? [.forget(nil)] : state.memories.map { .forget($0) }
        case .verdict: all = scenario.endings.map { .deliver($0.id) }
        case .epilogue: all = []
        }
        return all.filter { objection(to: $0) == nil }
    }

    /// Where a piece of ICE goes when it next moves. `nil` if it stays.
    public func nextStep(of ice: Ice) -> NodeID? {
        guard let run = state.run, let spec = scenario.ice.first(where: { $0.id == ice.id }) else { return nil }
        func towards(_ goal: NodeID) -> NodeID? { scenario.path(from: ice.position, to: goal)?.dropFirst().first }
        switch ice.mode {
        case .hunt: return towards(run.position)
        case .investigate(let node): return towards(node)
        case .search: return nil
        case .patrol:
            let goal = spec.loop[ice.loopIndex]
            if goal != ice.position { return towards(goal) }
            let next = spec.loop[(ice.loopIndex + 1) % spec.loop.count]
            return next == ice.position ? nil : towards(next)
        }
    }

    /// Ticks until it takes that step.
    public func ticksUntilStep(of ice: Ice) -> Int { ice.idleTicks + max(1, pace(ice) - ice.stride) }

    // MARK: Desk

    private mutating func takeProgramID() -> Int {
        defer { state.nextProgram += 1 }
        return state.nextProgram
    }

    private mutating func startNewDay(_ events: inout [Event]) {
        state.day += 1
        state.phase = .desk
        state.run = nil
        state.flagged = []
        state.seen = state.seen.mapValues { max(0, $0 - Balance.forgottenPerDay) }.filter { $0.value > 0 }
        events.append(.dayPassed(state.day))
        add(scenario.documents.filter { $0.place == "inbox" && $0.exists(on: state.day) }.map(\.id), &events)
    }

    private mutating func add(_ documents: [String], _ events: inout [Event]) {
        let new = documents.filter { !state.library.contains($0) }
        guard !new.isEmpty else { return }
        state.library += new
        events.append(.found(new))
    }

    private mutating func jackIn(_ events: inout [Event]) {
        var ice: [Ice] = []
        for spec in scenario.ice where spec.fromDay <= state.day {
            // Never start on top of the player or right next door.
            let spots = spec.loop.indices.filter { scenario.hops(from: spec.loop[$0], to: scenario.start) > 1 }
            let index = spots.randomElement(using: &state.random) ?? 0
            ice.append(Ice(id: spec.id, kind: spec.kind, position: spec.loop[index], loopIndex: index))
        }
        let locks = scenario.nodes.filter { $0.lock > 0 }.map { ($0.id, $0.lock) }
        state.run = Run(position: scenario.start, locks: Dictionary(uniqueKeysWithValues: locks), ice: ice,
                        visited: [scenario.start])
        state.phase = .run
        state.runs += 1
        events.append(.jackedIn(scenario.start))
        pickUp(&events)
    }

    // MARK: Inside

    private func objectionToMove(_ node: NodeID) -> String? {
        guard let run = state.run, state.phase == .run else { return "Not from here." }
        guard scenario.neighbors(of: run.position).contains(node) else {
            return scenario.adjacent(to: run.position).contains(node) ? "That door only opens from the other side." : "No direct line to that node."
        }
        return (run.locks[node] ?? 0) == 0 ? nil : "Locked."
    }

    private func objectionToUse(_ id: Int, _ node: NodeID) -> String? {
        guard let run = state.run, state.phase == .run else { return "Not from here." }
        guard let program = program(id) else { return "That program is not in the deck." }
        guard scenario.node(node) != nil else { return "No such node." }
        if let part = program.parts.first(where: { state.familiarity($0) == .blocked }) {
            return "The ICE blocks everything with \(part.rawValue) in it."
        }
        guard scenario.hops(from: run.position, to: node) <= program.reach else { return "Out of reach." }
        if program.mask == .mirror {
            guard let badge = state.badge else { return "Mirror needs a badge. Set one at the desk." }
            if state.flagged.contains(badge) { return "That badge has been flagged." }
        }
        let locked = (run.locks[node] ?? 0) > 0
        switch program.payload {
        case .breaker:
            return locked ? nil : "Nothing to break there."
        case .leech:
            if locked { return "Locked." }
            return holdsRecord(node) || !documents(at: node).isEmpty ? nil : "Nothing to copy there."
        case .lull:
            if program.delivery == .delayed {
                return run.charges.contains { $0.node == node && $0.firesAt == nil } ? "There is already a trap there." : nil
            }
            return run.ice.contains { $0.position == node && $0.isAwake } ? nil : "No ICE awake there."
        }
    }

    private mutating func move(to node: NodeID, _ events: inout [Event]) {
        guard let from = state.run?.position else { return }
        state.run?.position = node
        state.run?.visited.insert(node)
        events.append(.moved(from: from, to: node))
        checkContact(&events)
        if state.phase == .run { pickUp(&events) }
        pass(1, &events)
    }

    /// Echoes and relics come to you as soon as you arrive.
    private mutating func pickUp(_ events: inout [Event]) {
        guard let here = state.run?.position else { return }
        if let echo = state.echo, echo.node == here {
            state.echo = nil
            if let memory = echo.memory { state.memories.append(memory) }
            for old in echo.programs {
                state.deck.append(Program(id: takeProgramID(), old.payload, old.mask, old.delivery, isGift: true))
            }
            events.append(.echoReached(version: echo.version, memory: echo.memory))
        }
        for relic in scenario.relics where relic.node == here && !state.relicsTaken.contains(relic.name) {
            state.relicsTaken.insert(relic.name)
            state.deck.append(Program(id: takeProgramID(), relic.payload, relic.mask, relic.delivery, isGift: true))
            events.append(.relicFound(relic.name))
            add([relic.document], &events)
        }
    }

    private mutating func browse(_ events: inout [Event]) {
        guard let here = state.run?.position else { return }
        pass(Balance.browseTime, &events)
        guard state.phase == .run else { return }
        make(noise: Balance.browseNoise, at: here, &events)
        add(documents(at: here).map(\.id), &events)
        checkTrace(&events)
    }

    private mutating func say(_ phrase: String, _ events: inout [Event]) {
        let vault = scenario.vault.node
        if scenario.vault.accepts(phrase, on: state.day) {
            state.run?.locks[vault] = 0
            events.append(.unlocked(vault))
        } else {
            events.append(.phraseRejected)
            make(noise: Balance.wrongPhraseNoise, at: vault, &events)
        }
        pass(1, &events)
    }

    private mutating func jackOut(_ events: inout [Event]) {
        guard let run = state.run else { return }
        events.append(.jackedOut(run.position, withRecord: run.hasRecord))
        if run.hasRecord {
            add([scenario.recordDocument], &events)
            state.run = nil
            state.phase = .verdict
        } else {
            startNewDay(&events)
        }
    }

    // MARK: Programs

    private func forecast(_ program: Program, at node: NodeID, badgeHolds: Bool) -> Forecast {
        var work = Balance.time(program.payload)
        if program.payload == .breaker, has(.nimble) { work -= 1 }
        if program.payload == .leech, holdsRecord(node) { work += Balance.recordTime }
        if program.mask == .drift { work += Balance.driftTime }
        if program.delivery == .relay { work += Balance.relayTime }

        // Staff have no business where badges mean nothing, so there Mirror is as loud as no mask.
        let mirrored = program.mask == .mirror && scenario.node(node)?.staff == true
        var noise = Balance.noise(program.payload) * state.familiarity(program).noiseFactor
        if program.mask == .drift { noise *= Balance.driftNoise }
        if mirrored { noise *= badgeHolds ? Balance.mirrorNoise : Balance.badBadgeNoise }

        let planted = program.delivery == .delayed
        return Forecast(time: planted ? Balance.plantTime : work,
                        noise: noise.isFinite ? Int(noise.rounded(.up)) : 0,
                        fuse: planted && program.payload != .lull ? work + Balance.fuse : nil,
                        dependsOnBadge: mirrored)
    }

    private mutating func use(_ program: Program, at node: NodeID, _ events: inout [Event]) {
        let plan = forecast(program, at: node)
        if program.delivery == .delayed {
            let due = plan.fuse.map { (state.run?.tick ?? 0) + $0 }
            state.run?.charges.append(Charge(program: program, node: node, firesAt: due))
            events.append(.planted(program, at: node))
            pass(plan.time, &events)
        } else if program.payload == .lull {
            // Sleep comes first, so the ICE cannot walk away while you aim.
            fire(program, at: node, &events)
            pass(plan.time, &events)
        } else {
            pass(plan.time, &events)
            if state.phase == .run { fire(program, at: node, &events) }
        }
        checkTrace(&events)
    }

    private mutating func fire(_ program: Program, at node: NodeID, _ events: inout [Event]) {
        guard state.run != nil else { return }
        let holder = scenario.identities.first { $0.id == state.badge }
        let price = forecast(program, at: node, badgeHolds: holder?.holds ?? false)
        events.append(.fired(program, at: node))
        make(noise: price.noise, at: node, &events)
        if price.dependsOnBadge, let holder, !holder.holds, state.flagged.insert(holder.id).inserted {
            events.append(.badgeFlagged(holder.id))
        }

        switch program.payload {
        case .breaker:
            let left = max(0, (state.run?.locks[node] ?? 0) - 1)
            state.run?.locks[node] = left
            events.append(left == 0 ? .unlocked(node) : .lockWeakened(node, left: left))
        case .leech:
            if holdsRecord(node) {
                state.run?.hasRecord = true
                events.append(.recordTaken)
            }
            add(documents(at: node).map(\.id), &events)
        case .lull:
            for index in state.run!.ice.indices where state.run!.ice[index].position == node {
                let ice = state.run!.ice[index]
                let ticks = (ice.kind == .black ? Balance.blackSleep : Balance.sentrySleep) + (has(.lullaby) ? 2 : 0)
                state.run!.ice[index].idleTicks = ticks
                state.run!.ice[index].isReporting = false
                events.append(.iceSlept(ice.id, ticks: ticks))
            }
        }
        learn(program, &events)
    }

    private mutating func learn(_ program: Program, _ events: inout [Event]) {
        for part in program.parts where part.canBeLearned {
            let before = state.familiarity(part)
            // Without a mask the ICE gets a clear look at the payload.
            let isBarePayload = program.mask == .bare && part == Part(program.payload)
            state.seen[part, default: 0] += isBarePayload ? 2 : 1
            let after = state.familiarity(part)
            if after != before { events.append(.learned(part, after)) }
        }
    }

    // MARK: Time

    private mutating func pass(_ ticks: Int, _ events: inout [Event]) {
        for _ in 0..<ticks where state.phase == .run { tick(&events) }
    }

    private mutating func tick(_ events: inout [Event]) {
        guard var run = state.run else { return }
        run.tick += 1
        if !(has(.coldHands) && run.tick <= 8) { run.trace += Balance.tracePerTick }
        state.run = run
        events.append(.ticked(run.tick))

        fireCharges(&events)
        moveIce(&events)
        springTraps(&events)
        checkContact(&events)
        checkTrace(&events)
        closeExits(&events)
    }

    private mutating func fireCharges(_ events: inout [Event]) {
        guard let run = state.run else { return }
        let due = run.charges.filter { ($0.firesAt ?? .max) <= run.tick }
        state.run?.charges.removeAll { ($0.firesAt ?? .max) <= run.tick }
        for charge in due {
            let locked = (state.run?.locks[charge.node] ?? 0) > 0
            let useful = charge.program.payload == .breaker
                ? locked : !locked && (holdsRecord(charge.node) || !documents(at: charge.node).isEmpty)
            // The ICE may have learned to block it since it was planted.
            if useful && state.familiarity(charge.program) != .blocked {
                fire(charge.program, at: charge.node, &events)
            } else {
                events.append(.fizzled(charge.program, at: charge.node))
            }
        }
    }

    private mutating func springTraps(_ events: inout [Event]) {
        guard let run = state.run else { return }
        for charge in run.charges where charge.firesAt == nil {
            guard run.ice.contains(where: { $0.position == charge.node && $0.isAwake }) else { continue }
            state.run?.charges.removeAll { $0 == charge }
            if state.familiarity(charge.program) == .blocked {
                events.append(.fizzled(charge.program, at: charge.node))
            } else {
                fire(charge.program, at: charge.node, &events)
            }
        }
    }

    private func pace(_ ice: Ice) -> Int { ice.mode == .hunt ? Balance.huntPace : Balance.patrolPace }

    private mutating func moveIce(_ events: inout [Event]) {
        guard let count = state.run?.ice.count else { return }
        for index in 0..<count {
            var ice = state.run!.ice[index]
            if ice.idleTicks > 0 {
                ice.idleTicks -= 1
                if ice.idleTicks == 0 {
                    ice.isReporting = false
                    events.append(.iceWoke(ice.id))
                }
                state.run!.ice[index] = ice
                continue
            }
            if case .search(let left) = ice.mode {
                ice.mode = left > 1 ? .search(ticksLeft: left - 1) : .patrol
                state.run!.ice[index] = ice
                continue
            }
            ice.stride += 1
            if ice.stride >= pace(ice) {
                ice.stride = 0
                if let next = nextStep(of: ice) {
                    let loop = scenario.ice.first { $0.id == ice.id }!.loop
                    // Only advance along the route when standing on it. After a detour it walks back first.
                    if ice.mode == .patrol, ice.position == loop[ice.loopIndex] {
                        ice.loopIndex = (ice.loopIndex + 1) % loop.count
                    }
                    events.append(.iceMoved(ice.id, from: ice.position, to: next))
                    ice.position = next
                }
                if case .investigate(let goal) = ice.mode, ice.position == goal {
                    ice.mode = .search(ticksLeft: Balance.searchTicks)
                }
            }
            state.run!.ice[index] = ice
        }
    }

    // MARK: Consequences

    private mutating func make(noise: Int, at node: NodeID, _ events: inout [Event]) {
        guard noise > 0, state.run != nil else { return }
        state.run!.trace += noise
        events.append(.noise(noise, at: node))
        guard noise >= Balance.audibleNoise else { return }
        for index in state.run!.ice.indices {
            let ice = state.run!.ice[index]
            guard ice.kind == .sentry, ice.isAwake, scenario.hops(from: ice.position, to: node) <= Balance.hearingRange
            else { continue }
            state.run!.ice[index].mode = ice.position == node ? .search(ticksLeft: Balance.searchTicks) : .investigate(node)
            events.append(.iceHeard(ice.id, at: node))
        }
    }

    private mutating func checkContact(_ events: inout [Event]) {
        guard state.phase == .run, let run = state.run else { return }
        for (index, ice) in run.ice.enumerated() where ice.position == run.position && ice.isAwake {
            if ice.kind == .black {
                state.phase = .flatline
                events.append(.flatlined(by: ice.id, at: run.position))
                return
            }
            events.append(.caught(by: ice.id))
            state.run!.trace += Balance.sentryContactNoise
            state.run!.ice[index].idleTicks = Balance.sentryReportTicks
            state.run!.ice[index].isReporting = true
            state.run!.ice[index].mode = .patrol
        }
    }

    private mutating func checkTrace(_ events: inout [Event]) {
        guard state.phase == .run, let run = state.run, run.trace >= Balance.lockdownTrace, !run.isLockedDown else { return }
        state.run!.lockdownAt = run.tick
        for index in run.ice.indices where run.ice[index].kind == .black { state.run!.ice[index].mode = .hunt }
        events.append(.lockdown)
    }

    private mutating func closeExits(_ events: inout [Event]) {
        guard state.phase == .run, let run = state.run, let since = run.lockdownAt else { return }
        for node in scenario.nodes {
            guard let after = node.exitClosesAfter, run.tick - since >= after,
                  state.run!.closedExits.insert(node.id).inserted else { continue }
            events.append(.exitClosed(node.id))
        }
    }

    private mutating func reboot(losing memory: String?, _ events: inout [Event]) {
        guard let run = state.run else { return }
        if let old = state.echo { events.append(.echoLost(memory: old.memory)) }
        state.memories.removeAll { $0 == memory }
        state.echo = Echo(node: run.position, version: state.version, memory: memory, programs: state.deck)
        state.deck = []
        state.version += 1
        events.append(.rebooted(version: state.version, lost: memory))
        startNewDay(&events)
    }
}

extension GameState {
    init(memories: [String], random: SplitMix64) {
        self.memories = memories
        self.random = random
    }
}
