/// The rules. Feed it actions, show the events.
public struct Game: Sendable {
    public let world: World
    /// The job the next run is about, or the one you are on.
    public private(set) var scenario: Scenario
    public private(set) var state: GameState

    /// Only the sealed historical object crosses into a fresh career.
    public init?(_ main: Scenario, jobs: [Scenario], seed: UInt64, inheriting history: History) {
        self.init(main, jobs: jobs, seed: seed)
        guard history.valid, history.path.count < History.maxDepth, !history.path.contains(branchID) else { return nil }
        state.archive.inherited = history
    }

    public init(_ main: Scenario, jobs: [Scenario] = [], seed: UInt64) {
        world = World(main, jobs)
        scenario = main
        state = GameState(memories: main.memories.map(\.id), random: SplitMix64(seed: seed))
        state.city.seed = seed
        state.library = mail
    }

    /// Continue a saved game.
    public init(_ main: Scenario, jobs: [Scenario] = [], state: GameState) {
        world = World(main, jobs)
        self.state = state
        if let chosen = world.scenario(state.job) { scenario = chosen.surveyedPlan(state.city) } else {
            // The job is no longer part of the game, so whoever was on it is home again.
            scenario = main
            self.state.job = nil
            if state.run != nil { (self.state.run, self.state.phase) = (nil, .desk) }
        }
        // Before there were several jobs, everybody died on the main one.
        let counted = state.career.deaths.values.reduce(0, +)
        if counted < state.version - 1 { self.state.career.deaths[main.id, default: 0] += state.version - 1 - counted }
        // Mail that has come with a newer version.
        if self.state.phase == .desk { self.state.library += mail.filter { !state.library.contains($0) } }
    }

    /// Does one thing. An action that is not allowed changes nothing and returns `refused`.
    @discardableResult
    public mutating func apply(_ action: Action) -> [Event] {
        if let reason = objection(to: action) { return [.refused(reason)] }
        var events: [Event] = []
        switch action {
        case .archive(let action): state.archiveAction(action)
        case .agent(let action):
            let lessons = examples(action)
            state.nursery.act(action, lessons: lessons, day: state.day)
        case .city(let action):
            switch action {
            case .resume:
                if state.city.closing == nil { state.city.closing = FerryRow.Closing(state, jobs: world.jobs) }
                if let job = state.city.previousJob { choose(job) }
                state.city.previousJob = nil
                state.phase = .desk
            case .review:
                state.city.previousJob = state.job
                choose(nil)
                state.phase = .epilogue
            case .commission(let project): state.city.project = project
            case .licence(let gift):
                if let design = state.workshop.blueprint {
                    let price = gift ? 0 : licencePrice
                    state.city.trade = FerryRow.Trade(day: state.day, pattern: design, price: price)
                    state.career.credits += price
                    state.city.record(state.day, gift ? "Rill accepted your gift. Future readings go to you." :
                        "Undertow bought your design for Rill • +\(price) cr. Future readings go public.")
                }
            }
        case .workshop(let action): workshop(action, &events)
        case .read(let id): read(id)
        case .build(let payload, let mask, let delivery):
            state.deck.append(Program(id: takeProgramID(), payload, mask, delivery))
        case .rebuild(let id, let payload, let mask, let delivery):
            if let index = state.deck.firstIndex(where: { $0.id == id }) { state.deck[index] = Program(id: id, payload, mask, delivery) }
        case .scrap(let id): state.deck.removeAll { $0.id == id }
        case .wear(let id): state.badge = id
        case .choose(let job): choose(job)
        case .buy(let ware): buy(ware, &events)
        case .play(let difficulty): state.difficulty = difficulty
        case .tell(let listener, let words): tell(listener, words, &events)
        case .sleep: startNewDay(&events)
        case .jackIn: jackIn(&events)
        case .move(let node): move(to: node, &events)
        case .wait: pass(1, &events)
        case .delayPulse(let id):
            state.run?.machineLogs[id, default: MachineLog()].delay = .armed
            pass(1, &events)
        case .browse: browse(&events)
        case .use(let id, let node):
            if let program = program(id) { start(program, at: node, &events) }
        case .stop(let id): stop(id, &events)
        case .say(let phrase): say(phrase, &events)
        case .jackOut: jackOut(&events)
        case .forget(let memory): reboot(losing: memory, &events)
        case .deliver(let id):
            state.ending = id
            state.phase = .epilogue
            if let pay = scenario.endings.first(where: { $0.id == id })?.pays, pay > 0 {
                state.career.credits += pay
                var payday = Payday()
                payday.pay = pay
                events.append(.paid(payday))
            }
            state.city.closing = FerryRow.Closing(state, jobs: world.jobs)
            events.append(.ended(id))
        }
        return events
    }

    // MARK: Questions the app asks

    public func has(_ perk: Scenario.Perk) -> Bool {
        scenario.memories.contains { $0.perk == perk && state.memories.contains($0.id) }
    }

    /// Nobody offers a job to someone they have never heard of. And some things have not happened yet.
    public func isOffered(_ job: Scenario) -> Bool {
        state.career.reputation >= job.terms?.needs ?? 0 && state.day >= job.inquiry?.fromDay ?? 1
    }
    public func isDone(_ job: Scenario) -> Bool { job.isMain ? state.ending != nil : state.career.done[job.id] != nil }

    /// Texts from every job, not only from this one.
    public func document(_ id: String) -> Scenario.Document? {
        if id.hasPrefix("ferry-row-") { return state.city.changes.first { $0.id == id }?.notice }
        for scenario in world.all { if let document = scenario.document(id) { return document } }
        return nil
    }

    /// What a haul will bring.
    public func worth(_ loot: [String]) -> Int { world.all.flatMap(\.loot).filter { loot.contains($0.id) }.reduce(0) { $0 + $1.worth } }
    /// What you are carrying right now. Not yours yet.
    public var haul: Int { state.run.map { worth($0.haul.loot) } ?? 0 }

    /// Your last body, if it lies in this network.
    public var echo: Echo? { state.echo?.job == state.job ? state.echo : nil }

    public var disk: Int { state.hardware.disk + (has(.deckSpace) ? 2 : 0) }
    public var diskUsed: Int { state.deck.reduce(0) { $0 + $1.size } }
    public var memoryUsed: Int { state.nursery.memory + (state.run?.running.reduce(0) { $0 + $1.program.footprint } ?? 0) }

    /// Ticks until each running program is done, by program id.
    public var ticksLeft: [Int: Int] { state.run?.schedule(on: state.hardware.cores) ?? [:] }

    /// Programs that would stop if you went there, because you would be too far away.
    public func stopped(byMovingTo node: NodeID) -> [Running] {
        state.run?.running.filter { item in
            item.stage != .holding && item.range.map { scenario.hops(from: node, to: item.node) > $0 } == true
        } ?? []
    }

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

    public func holdsRecord(_ node: NodeID) -> Bool {
        if scenario.isMain && state.ending != nil { return false }
        guard node == scenario.recordNode, state.run?.hasRecord == false else { return false }
        // Whoever has guessed right may still want to read it.
        return scenario.inquiry == nil ? !isDone(scenario) : !state.library.contains(scenario.recordDocument)
    }

    /// What is worth money at a node. If a dead copy has it, you find it there and not here.
    public func loot(at node: NodeID) -> [Scenario.Loot] {
        scenario.loot.filter { $0.node == node && isThere($0) }
    }

    /// Loot in places you have been to, now or on an earlier run.
    public var knownLoot: [Scenario.Loot] {
        scenario.loot.filter { isThere($0) && (state.run?.visited.contains($0.node) == true || hasSeen($0, in: scenario)) }
    }

    /// Loot you have seen in this house and left there.
    public func knownLoot(in job: Scenario) -> [Scenario.Loot] {
        job.loot.filter { isThere($0) && hasSeen($0, in: job) }
    }

    private func hasSeen(_ loot: Scenario.Loot, in job: Scenario) -> Bool {
        job.isDark ? insight(loot.node, in: job) == .surveyed : state.career.places.contains(job.id + "/" + loot.node)
    }

    private func isThere(_ loot: Scenario.Loot) -> Bool {
        !state.career.sold.contains(loot.id) && state.run?.haul.loot.contains(loot.id) != true && state.echo?.haul.loot.contains(loot.id) != true
    }

    private func place(_ node: NodeID) -> String { scenario.id + "/" + node }
    private func hasData(_ node: NodeID) -> Bool { holdsRecord(node) || !documents(at: node).isEmpty || !loot(at: node).isEmpty }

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
        /// Ticks until it is done, next to everything else that is running. For a Lull, how long it holds.
        public let time: Int
        /// Trace it adds with every result.
        public let noise: Int
        /// How many results it takes. A vault has more than one lock.
        public let results: Int
        /// A Lull keeps nearby ICE from hearing it.
        public let isCovered: Bool
        /// Mirror is only as good as the badge.
        public let dependsOnBadge: Bool
    }

    public func forecast(_ program: Program, at node: NodeID) -> Forecast {
        var time = 0
        if program.payload == .lull {
            time = hold(program, at: node)
        } else if var run = state.run {
            if !run.running.contains(where: { $0.id == program.id }) { run.running.append(prepared(program, at: node)) }
            time = run.schedule(on: state.hardware.cores)[program.id] ?? 0
        }
        let noise = noise(of: program, at: node)
        return Forecast(time: time, noise: noise.amount,
                        results: program.payload == .breaker ? max(1, state.run?.locks[node] ?? 1) : 1,
                        isCovered: state.run?.isQuiet(node) == true, dependsOnBadge: noise.showsBadge)
    }

    /// Why an action is not possible right now. `nil` if it is.
    public func objection(to action: Action) -> String? {
        switch action {
        case .archive(let action): return objectionToArchive(action)
        case .agent(let action): return objectionToAgent(action)
        case .city(let action): return objectionToCity(action)
        case .workshop(let action): return objectionToWorkshop(action)
        case .read(let id):
            return state.library.contains(id) ? nil : "You do not have that file."
        case .build(let payload, let mask, let delivery):
            guard state.phase == .desk else { return "You can only build at the desk." }
            let size = Program(id: 0, payload, mask, delivery).size
            return diskUsed + size <= disk ? nil : "Not enough disk space."
        case .rebuild(let id, let payload, let mask, let delivery):
            guard state.phase == .desk else { return "You can only change the deck at the desk." }
            guard let old = program(id) else { return "That program is not in the deck." }
            guard !old.isGift else { return "Somebody else built this one. You can't change it." }
            let new = Program(id: id, payload, mask, delivery)
            guard new != old else { return "Those are the parts it has now." }
            return diskUsed - old.size + new.size <= disk ? nil : "Not enough disk space."
        case .scrap(let id):
            guard state.phase == .desk else { return "You can only change the deck at the desk." }
            return program(id) == nil ? "That program is not in the deck." : nil
        case .wear(let id):
            guard state.phase == .desk else { return "Badges are set at the desk." }
            guard let id else { return nil }
            return knownIdentities.contains { $0.id == id } ? nil : "You know nobody by that name."
        case .choose(let id):
            guard state.phase == .desk else { return "Not from here." }
            guard let job = world.scenario(id), job.inquiry == nil || isOffered(job) else { return "Nobody knows about that job." }
            guard isOffered(job) else { return "Nobody asks you yet. Takes \(job.terms?.needs ?? 0) reputation." }
            return state.job == id ? "That is where you are going." : nil
        case .buy(let ware): return objectionToBuy(ware)
        // The tutorial counts along, so it only knows one.
        case .play: return scenario.isPractice ? "The tutorial is the same for everybody." : nil
        case .tell(let listener, let words): return objectionToTell(listener, words)
        case .sleep, .jackIn:
            return state.phase == .desk ? nil : "Not from here."
        case .move(let node): return objectionToMove(node)
        case .wait: return state.phase == .run ? nil : "Not from here."
        case .delayPulse(let id):
            guard let inspection = inspectMachine(id) else { return "No such machine here." }
            return inspection.delayPending ? inspection.delayWarning : nil
        case .browse:
            guard let run = state.run, state.phase == .run else { return "Not from here." }
            if !documents(at: run.position).isEmpty { return nil }
            return holdsRecord(run.position) ? "The record is too large to read here. Copy it with a Leech." : "Nothing new to read here."
        case .use(let id, let node): return objectionToUse(id, node)
        case .stop(let id):
            guard let run = state.run, state.phase == .run else { return "Not from here." }
            return run.running.contains { $0.id == id } ? nil : "That is not running."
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
            guard state.phase == .verdict, state.ending == nil else { return "You have nothing to deliver." }
            return scenario.endings.contains { $0.id == id } ? nil : "Nobody by that name wants it."
        }
    }

    /// Everything you could do right now, except typing a phrase.
    public func options() -> [Action] {
        var all: [Action]
        switch state.phase {
        case .desk:
            all = [.sleep, .jackIn] + knownIdentities.map { .wear($0.id) } + Ware.allCases.map { .buy($0) }
            all += [.choose(nil)] + world.jobs.map { .choose($0.id) }
            // Without a dark network, a Surveyor is only dead weight.
            for payload in Payload.allCases where payload != .surveyor || world.all.contains(where: \.isDark) { for mask in Mask.allCases { for delivery in Delivery.allCases {
                all.append(.build(payload, mask, delivery))
            } } }
        case .run:
            all = [.wait, .browse, .jackOut] + scenario.nodes.map { .move($0.id) }
            all += localMachineIDs.map(Action.delayPulse)
            for program in state.deck { all += scenario.nodes.map { .use(program.id, at: $0.id) } + [.stop(program.id)] }
        case .flatline: all = state.memories.isEmpty ? [.forget(nil)] : state.memories.map { .forget($0) }
        case .verdict: all = scenario.endings.map { .deliver($0.id) }
        case .epilogue: all = [.city(.resume)]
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

    /// What happens if you stay where you are and wait. Never gives away what the ICE will do,
    /// except to those who remember the stairwell, and to them only a few ticks ahead.
    public func upcoming(within ticks: Int = 12) -> [Upcoming] {
        guard state.phase == .run, let run = state.run else { return [] }
        var ahead = self
        var all: [Upcoming] = []
        let holding = Set(run.running.filter { $0.stage == .holding }.map(\.id))
        // In the dark this is only about those you see right now.
        let inSight = Set(run.ice.filter { sense($0) == .seen }.map(\.id))
        var idle = Set(run.ice.filter { !$0.isAwake && inSight.contains($0.id) }.map(\.id))
        var isDisturbed = false
        for tick in 1...ticks where ahead.state.phase == .run {
            let seesIce = has(.foresight) && tick <= Balance.foresight
            for event in ahead.apply(.wait) {
                let isShown: Bool
                switch event {
                case .lockWeakened, .unlocked, .recordTaken, .fizzled, .surveyed: isShown = true
                case .exitClosed(let node): isShown = insight(node) >= .named
                case .fired(let program, _): isShown = program.payload == .leech
                // A trap that ends, or a sentry that is done reporting, means ICE was there before.
                case .faded(let program, _): isShown = holding.contains(program.id) || seesIce
                case .iceWoke(let id): isShown = idle.remove(id) != nil || seesIce && inSight.contains(id)
                case .lockdown: isShown = !isDisturbed || seesIce
                case .iceMoved(let id, _, _), .flatlined(let id, _): isShown = seesIce && inSight.contains(id)
                case .caught(let id):
                    isShown = seesIce && inSight.contains(id)
                    isDisturbed = true
                default: isShown = false
                }
                if isShown { all.append(Upcoming(ticks: tick, event: event)) }
            }
        }
        return all
    }

    // MARK: Desk

    private mutating func workshop(_ action: WorkshopAction, _ events: inout [Event]) {
        switch action {
        case .repair(let name, let repair):
            state.workshop.pet = Companion(name: name, repair: repair)
            state.workshop.notice(state.machineEvidence)
        case .save(let circuit): state.workshop.blueprint = circuit
        case .package(var circuit):
            circuit.packed = circuit.gates.count
            state.workshop.component = circuit
        case .compile(let circuit):
            let id = takeProgramID()
            state.deck.append(Program(id: id, circuit: circuit))
        case .plant:
            guard let item = stationProgram, let circuit = item.program.circuit, let id = localMachineIDs.first else { return }
            state.workshop.station = Station(job: scenario.id, node: item.node, machine: id, circuit: circuit)
            stop(item.id, &events)
            pass(1, &events)
        case .recall: state.workshop.station = nil
        case .recharge:
            startNewDay(&events)
            state.workshop.station?.charge = 3
        case .wire(let layout): state.workshop.home.layout = layout
        case .install(let ice):
            if state.workshop.home.firstInstalled == nil { state.workshop.home.firstInstalled = state.day }
            state.workshop.home.deployments += 1
            state.workshop.home.guardICE = ice
            state.workshop.home.note(state.day, "\(ice.mark) Installed \(ice.eye.rawValue) → \(ice.response.rawValue)")
        case .reply(let response): state.workshop.home.respond(response, day: state.day)
        case .buyPass:
            state.career.credits -= passPrice
            state.workshop.market.passUntil = state.day + 1
        case .buyChart:
            guard let lead = marketLead else { return }
            let choices = lead.neighbors(of: lead.start)
            let node = choices[state.day % choices.count]
            state.career.credits -= chartPrice
            state.workshop.market.chartUntil = state.day + 1
            state.workshop.market.chartJob = lead.id
            state.workshop.market.rumour = node
        case .sellChart:
            if let lead = marketLead {
                state.workshop.market.sold.insert(lead.id)
                state.career.credits += buyerPrice
            }
        case .usePass(let node):
            state.workshop.market.passUntil = 0
            state.run?.locks[node] = 0
            events.append(.unlocked(node))
            make(noise: loudness(Balance.noise(.breaker)), at: node, &events)
            pass(1, &events)
        }
    }

    private mutating func takeProgramID() -> Int {
        defer { state.nextProgram += 1 }
        return state.nextProgram
    }

    /// Reading a paper about a place puts it on the map.
    private mutating func read(_ id: String) {
        guard state.read.insert(id).inserted else { return }
        for job in world.all where job.isDark {
            for node in job.document(id)?.mentions ?? [] { state.chart.named.insert(job.id + "/" + node) }
        }
    }

    private mutating func tell(_ listener: String, _ words: [String: String], _ events: inout [Event]) {
        state.reports.append(Report(job: scenario.id, listener: listener, words: words, day: state.day))
        events.append(.told(listener))
        // Nobody says so, but that was it.
        if scenario.inquiry?.isTrue(words) == true { state.career.done[scenario.id] = state.career.done[scenario.id] ?? state.day }
    }

    /// `payday` is what the night has brought already.
    private mutating func startNewDay(_ events: inout [Event], with payday: Payday = Payday()) {
        var payday = payday
        let tips = settle(state.day)
        payday.tips += tips.tips
        payday.fame += tips.fame
        state.career.credits += payday.credits
        state.career.reputation += payday.reputation
        if !payday.isNothing { events.append(.paid(payday)) }
        if let station = state.workshop.station {
            let returning = state.machineEvidence[station.job]?[station.machine] != nil
            state.workshop.station?.advance(day: state.day, world: world, returning: returning)
        }
        state.day += 1
        if let greeting = state.nursery.individual?.returnToRow(day: state.day) { state.city.record(state.day, greeting) }
        if state.archive.sanctuary != nil {
            let home = state.workshop.home
            let capacity = home.paused ? 0 : home.layout?.capacity ?? 0
            let before = state.archive.sanctuary?.outpost
            let weather = branchID
            state.archive.sanctuary?.advance(day: state.day, capacity: capacity, mentor: state.workshop.pet,
                                             lantern: state.archive.lantern, seed: weather)
            if before == 0, let colony = state.archive.sanctuary, colony.outpost > 0 {
                state.city.record(state.day, "Two lantern moths crossed the gate. First lights at " + colony.shore.settlement + ".")
            }
        }
        if state.workshop.home.layout != nil {
            state.workshop.home.advance(day: state.day, evidence: state.machineEvidence)
        }
        state.phase = .desk
        state.run = nil
        state.flagged = []
        state.seen = state.seen.mapValues { max(0, $0 - Balance.forgottenPerDay) }.filter { $0.value > 0 }
        events.append(.dayPassed(state.day))
        add(mail, &events)
        if let plan = state.city.changes.last, plan.day == state.day { add([plan.id], &events) }
    }

    /// Everything anybody has reason to send you today.
    private var mail: [String] {
        world.all.filter(isOffered).flatMap(\.documents).filter { $0.place == "inbox" && $0.exists(on: state.day) }.map(\.id)
    }

    private mutating func choose(_ job: String?) {
        guard let next = world.scenario(job) else { return }
        state.job = job
        scenario = next.surveyedPlan(state.city)
    }

    private mutating func buy(_ ware: Ware, _ events: inout [Event]) {
        guard let offer = offer(ware) else { return }
        state.career.credits -= offer.price
        if let part = ware.part { state.hardware[keyPath: part] = offer.to }
        if let new = ware.program { state.deck.append(Program(id: takeProgramID(), new.payload, new.mask, new.delivery, isGift: true)) }
        events.append(.bought(ware))
    }

    private mutating func add(_ documents: [String], _ events: inout [Event]) {
        let new = documents.filter { !state.library.contains($0) }
        guard !new.isEmpty else { return }
        state.library += new
        events.append(.found(new))
    }

    private mutating func jackIn(_ events: inout [Event]) {
        if outdatedPlan {
            state.city.observed = state.city.changes.last
            choose(state.job)
        }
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
        state.enterRow()
        state.phase = .run
        state.runs += 1
        events.append(.jackedIn(scenario.start))
        survey(scenario.start, &events)
        pickUp(&events)
    }

    // MARK: Inside

    private mutating func survey(_ node: NodeID, _ events: inout [Event]) {
        guard isDark, state.chart.surveyed.insert(place(node)).inserted else { return }
        events.append(.surveyed(node))
    }

    private func objectionToMove(_ node: NodeID) -> String? {
        guard let run = state.run, state.phase == .run else { return "Not from here." }
        guard scenario.neighbors(of: run.position).contains(node) else {
            return scenario.adjacent(to: run.position).contains(node) ? "That door only opens from the other side." : "No direct line to that node."
        }
        return (run.locks[node] ?? 0) == 0 ? nil : "Locked."
    }

    private func objectionToUse(_ id: Int, _ node: NodeID) -> String? {
        guard let run = state.run, state.phase == .run else { return "Not from here." }
        guard let program = program(id) else { return "That program is not on the disk." }
        guard scenario.node(node) != nil else { return "No such node." }
        guard !run.running.contains(where: { $0.id == id }) else { return "Already running." }
        if let part = program.parts.first(where: { state.familiarity($0) == .blocked }) {
            return "The ICE blocks everything with \(part.word) in it."
        }
        let distance = scenario.hops(from: run.position, to: node), insight = insight(node)
        guard distance <= reach(of: program, at: node) else { return "Out of reach." }
        guard insight > .none else { return "You know of no such place." }
        if program.mask == .mirror {
            guard let badge = state.badge else { return "Mirror needs a badge. Set one at the desk." }
            guard scenario.identities.contains(where: { $0.id == badge }) else { return "Nobody here knows that badge." }
            if state.flagged.contains(badge) { return "That badge has been flagged." }
        }
        let locked = (run.locks[node] ?? 0) > 0
        let others = run.running.filter { $0.node == node }
        let reason: String? = switch program.payload {
        // A lock can be seen from next door.
        case .breaker where insight < .surveyed && distance > 1, .leech where insight < .surveyed: "You can't tell what is there."
        case .breaker: locked ? nil : "Nothing to break there."
        case .leech:
            if locked { run.isBreaking(node) ? nil : "Locked." }
            else { hasData(node) ? nil : "Nothing to copy there." }
        case .lull:
            if program.delivery == .delayed || run.ice.contains(where: { $0.position == node && $0.isAwake }) { nil }
            // A Lull also covers up what your own programs are doing.
            else { others.contains { $0.stage != .holding && $0.program.payload != .lull } ? nil : "Nothing there to quiet." }
        case .surveyor:
            if let circuit = program.circuit {
                if !circuit.valid || node != run.position || localMachineIDs.isEmpty { "Set up beside a machine." }
                else { nil }
            } else if !isDark { "You know your way around here." }
            // A planted one stays and watches.
            else { insight < .surveyed || program.delivery == .delayed ? nil : "You know that place." }
        }
        if let reason { return reason }
        if others.contains(where: { $0.program.payload == program.payload }) { return "One \(program.payload.rawValue) is enough there." }
        let free = state.hardware.memory - memoryUsed
        return program.footprint <= free ? nil : "Needs \(program.footprint) memory, \(free) is free."
    }

    /// While a Breaker works on a door, a Leech can wait next to it and slip through.
    private func reach(of program: Program, at node: NodeID) -> Int {
        let slipsThrough = program.payload == .leech && (state.run?.locks[node] ?? 0) > 0 && state.run?.isBreaking(node) == true
        return program.reach + (slipsThrough ? 1 : 0)
    }

    private mutating func move(to node: NodeID, _ events: inout [Event]) {
        guard let from = state.run?.position else { return }
        state.run?.position = node
        state.run?.visited.insert(node)
        events.append(.moved(from: from, to: node))
        survey(node, &events)
        checkContact(&events)
        if state.phase == .run { pickUp(&events) }
        for item in stopped(byMovingTo: node) { stop(item.id, &events) }
        pass(1, &events)
    }

    /// Echoes and relics come to you as soon as you arrive.
    private mutating func pickUp(_ events: inout [Event]) {
        guard let here = state.run?.position else { return }
        if let echo, echo.node == here {
            state.echo = nil
            state.run?.haul.loot += echo.haul.loot
            if let memory = echo.memory { state.memories.append(memory) }
            for old in echo.programs {
                state.deck.append(old.recovered(id: takeProgramID()))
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
        make(noise: browseNoise, at: here, &events)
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
            make(noise: loudness(Double(Balance.wrongPhraseNoise)), at: vault, &events)
        }
        pass(1, &events)
    }

    private mutating func jackOut(_ events: inout [Event]) {
        guard let run = state.run else { return }
        events.append(.jackedOut(run.position, withRecord: run.hasRecord))
        state.nursery.cancel()
        state.keepRecordings(from: run, in: scenario)
        if !scenario.isPractice { state.archive.observe(scenario.id, run: run, evidence: state.machineEvidence) }
        if !scenario.isPractice, scenario.machines != nil { state.workshop.notice(state.machineEvidence) }
        if run.hasRecord { add([scenario.recordDocument], &events) }
        let payday = cashIn(run)
        if run.hasRecord, scenario.terms == nil, scenario.inquiry == nil {
            state.career.credits += payday.credits
            state.career.reputation += payday.reputation
            if !payday.isNothing { events.append(.paid(payday)) }
            state.escape = Escape(exit: run.position, ticks: run.tick, trace: run.trace)
            state.run = nil
            state.phase = .verdict
        } else {
            // What is done is done. Back to what this is all about.
            if run.hasRecord, scenario.inquiry == nil { choose(nil) }
            startNewDay(&events, with: payday)
        }
    }

    /// You are out, so now it is yours: the pay, the haul, and what people say about you.
    private mutating func cashIn(_ run: Run) -> Payday {
        var payday = Payday()
        guard !scenario.isPractice else { return payday }
        if run.hasRecord, let terms = scenario.terms {
            payday.job = scenario.id
            payday.pay = terms.credits
            payday.fame = terms.reputation
            if run.isClean { payday.clean = terms.bonus }
            state.career.done[scenario.id] = state.day
        }
        if scenario.id == "pawnshop" { payday.tips += state.city.finish(run, day: state.day, survived: true) }
        payday.haul = worth(run.haul.loot)
        state.career.sold.formUnion(run.haul.loot)
        for node in run.visited where state.career.places.insert(place(node)).inserted { payday.places += Balance.reputationPerPlace }
        return payday
    }

    // MARK: Programs

    /// Trace that one result adds, and whether the badge matters for it.
    private func noise(of program: Program, at node: NodeID, badgeHolds: Bool = true) -> (amount: Int, showsBadge: Bool) {
        // Staff have no business where badges mean nothing, so there Mirror is as loud as no mask.
        let mirrored = program.mask == .mirror && scenario.node(node)?.staff == true
        var noise = Balance.noise(program.payload) * state.familiarity(program).noiseFactor
        if program.mask == .drift { noise *= Balance.driftNoise }
        if mirrored { noise *= badgeHolds ? Balance.mirrorNoise : Balance.badBadgeNoise }
        if program.payload != .lull, state.run?.isQuiet(node) == true { noise *= Balance.coverNoise }
        return (noise.isFinite ? loudness(noise) : 0, mirrored)
    }

    /// How long a Lull holds a node: as long as the last piece of ICE there sleeps.
    private func hold(_ program: Program, at node: NodeID) -> Int {
        let there = state.run?.ice.filter { $0.position == node } ?? []
        return there.map { hold(program, $0.kind) }.max() ?? hold(program, .sentry)
    }

    /// Ticks a Lull lasts.
    private func hold(_ program: Program, _ kind: Scenario.IceKind) -> Int {
        var ticks = (kind == .black ? Balance.blackSleep : Balance.sentrySleep) + (has(.lullaby) ? 2 : 0)
        if program.mask == .drift { ticks -= Balance.driftSleep }
        if program.delivery == .relay { ticks -= Balance.relaySleep }
        return max(1, ticks)
    }

    /// The program as it looks right after it was loaded into memory.
    private func prepared(_ program: Program, at node: NodeID) -> Running {
        var work = switch program.payload {
        case .breaker: Double(Balance.breakerWork - (has(.nimble) ? Balance.nimbleSaves : 0))
        case .leech: Double(holdsRecord(node) ? Balance.recordWork : loot(at: node).isEmpty ? Balance.leechWork : Balance.lootWork)
        case .lull: 0.0
        case .surveyor: Double(program.circuit?.work ?? Balance.surveyWork)
        }
        if program.mask == .drift { work *= Balance.driftFactor }
        if program.delivery == .relay, program.payload != .lull { work += Double(Balance.relayWork) }
        let isLocked = (state.run?.locks[node] ?? 0) > 0
        let waits = program.payload == .lull || (program.payload == .leech && isLocked)
        let amount = Int((work * Double(Running.unit)).rounded(.up))
        return Running(program: program, node: node, stage: waits ? .waiting : .working, work: amount, left: amount,
                       range: program.delivery == .delayed ? nil : reach(of: program, at: node))
    }

    /// Loads a program into memory. That takes the tick in which it also starts to work.
    private mutating func start(_ program: Program, at node: NodeID, _ events: inout [Event]) {
        let item = prepared(program, at: node)
        state.run?.running.append(item)
        events.append(.started(program, at: node))
        // Sleep comes first, so the ICE cannot walk away while you aim.
        if program.payload == .lull, program.delivery != .delayed { sing(item.id, &events) }
        pass(1, &events)
        checkTrace(&events)
    }

    private mutating func stop(_ id: Int, _ events: inout [Event]) {
        guard let item = remove(id) else { return }
        events.append(.stopped(item.program, at: item.node))
        guard item.stage == .holding, let run = state.run else { return }
        for index in run.ice.indices where run.ice[index].position == item.node && !run.ice[index].isAwake && !run.ice[index].isReporting {
            state.run!.ice[index].idleTicks = 0
            events.append(.iceWoke(run.ice[index].id))
        }
    }

    @discardableResult
    private mutating func remove(_ id: Int) -> Running? {
        guard let index = state.run?.running.firstIndex(where: { $0.id == id }) else { return nil }
        return state.run?.running.remove(at: index)
    }

    /// One tick of computing for everything in memory.
    private mutating func compute(_ events: inout [Event]) {
        guard let run = state.run else { return }
        let share = run.share(of: state.hardware.cores)
        for item in run.running {
            guard let index = state.run?.running.firstIndex(where: { $0.id == item.id }) else { continue }
            let isLocked = (state.run!.locks[item.node] ?? 0) > 0
            switch item.stage {
            case .watching: continue
            case .holding:
                state.run!.running[index].left -= Running.unit
                if state.run!.running[index].left <= 0 {
                    remove(item.id)
                    events.append(.faded(item.program, at: item.node))
                }
            case .waiting:
                guard item.program.payload == .leech else { continue }
                if !isLocked { state.run!.running[index].stage = .working }
                else if !state.run!.isBreaking(item.node) { fizzle(item, &events) }
            case .working:
                state.run!.running[index].left -= share
                while let now = state.run?.running.first(where: { $0.id == item.id }), now.left <= 0 { produce(now, &events) }
            }
        }
    }

    private mutating func fizzle(_ item: Running, _ events: inout [Event]) {
        remove(item.id)
        events.append(.fizzled(item.program, at: item.node))
    }

    /// A Breaker or Leech has done its work. A Breaker goes on if there is another lock.
    private mutating func produce(_ item: Running, _ events: inout [Event]) {
        if item.program.payload == .surveyor { return lookAround(item, &events) }
        let node = item.node
        let locks = state.run?.locks[node] ?? 0
        let isUseful = item.program.payload == .breaker
            ? locks > 0 : locks == 0 && hasData(node)
        // The ICE may have learned to block it since it was started.
        guard isUseful, state.familiarity(item.program) != .blocked else { return fizzle(item, &events) }
        announce(item.program, at: node, &events)

        if item.program.payload == .breaker {
            state.run?.locks[node] = locks - 1
            events.append(locks == 1 ? .unlocked(node) : .lockWeakened(node, left: locks - 1))
        } else {
            if holdsRecord(node) {
                state.run?.hasRecord = true
                events.append(.recordTaken)
            }
            add(documents(at: node).map(\.id), &events)
            let loot = loot(at: node).map(\.id)
            if !loot.isEmpty {
                state.run?.haul.loot += loot
                events.append(.looted(loot))
            }
        }
        learn(item.program, &events)
        if item.program.payload == .breaker, locks > 1, let index = state.run?.running.firstIndex(where: { $0.id == item.id }) {
            state.run!.running[index].left += item.work
        } else {
            remove(item.id)
        }
    }

    /// A Surveyor has seen it all. A planted one stays, to see who comes by.
    private mutating func lookAround(_ item: Running, _ events: inout [Event]) {
        let stays = item.program.delivery == .delayed || item.program.circuit != nil
        guard stays || insight(item.node) < .surveyed, state.familiarity(item.program) != .blocked else { return fizzle(item, &events) }
        announce(item.program, at: item.node, &events)
        survey(item.node, &events)
        learn(item.program, &events)
        if stays, let index = state.run?.running.firstIndex(where: { $0.id == item.id }) {
            state.run!.running[index].stage = .watching
            state.run!.running[index].left = item.work
        } else {
            remove(item.id)
        }
    }

    /// A Lull starts to hold its node: ICE there falls asleep, and nothing there is heard.
    private mutating func sing(_ id: Int, _ events: inout [Event]) {
        guard let index = state.run?.running.firstIndex(where: { $0.id == id }) else { return }
        let item = state.run!.running[index]
        guard state.familiarity(item.program) != .blocked else { return fizzle(item, &events) }
        state.run!.running[index].stage = .holding
        state.run!.running[index].left = hold(item.program, at: item.node) * Running.unit
        announce(item.program, at: item.node, &events)
        for index in state.run!.ice.indices where state.run!.ice[index].position == item.node {
            let ice = state.run!.ice[index], ticks = hold(item.program, ice.kind)
            state.run!.ice[index].idleTicks = ticks
            state.run!.ice[index].isReporting = false
            events.append(.iceSlept(ice.id, ticks: ticks))
        }
        learn(item.program, &events)
    }

    /// Every result makes noise, and shows the badge if there is one.
    private mutating func announce(_ program: Program, at node: NodeID, _ events: inout [Event]) {
        let holder = scenario.identities.first { $0.id == state.badge }
        let noise = noise(of: program, at: node, badgeHolds: holder?.holds ?? false)
        events.append(.fired(program, at: node))
        make(noise: noise.amount, at: node, &events)
        if noise.showsBadge, let holder, !holder.holds, state.flagged.insert(holder.id).inserted {
            events.append(.badgeFlagged(holder.id))
        }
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

    /// Whether this tick adds to the trace all by itself.
    public func leavesTrace(_ tick: Int) -> Bool {
        tick.isMultiple(of: state.difficulty.ticksPerTrace) && !(has(.coldHands) && tick <= 8)
    }

    private mutating func tick(_ events: inout [Event]) {
        guard var run = state.run else { return }
        run.tick += 1
        if leavesTrace(run.tick) { run.trace += 1 }
        state.run = run
        events.append(.ticked(run.tick))

        compute(&events)
        if let machines = scenario.machines {
            let evidence = state.machineEvidence[scenario.id] ?? [:]
            state.run?.readMachines(machines, evidence: evidence, &events)
        }
        if state.nursery.busy {
            let sample = localMachineIDs.first.flatMap { state.run?.machineLogs[$0]?.readings.last }
            state.nursery.tick(day: state.day, cores: state.hardware.gpu, sample: sample)
        }
        state.moveRival()
        moveIce(&events)
        springTraps(&events)
        checkContact(&events)
        checkTrace(&events)
        closeExits(&events)
    }

    private mutating func springTraps(_ events: inout [Event]) {
        guard let run = state.run else { return }
        for item in run.running where item.stage == .waiting && item.program.payload == .lull {
            if run.ice.contains(where: { $0.position == item.node && $0.isAwake }) { sing(item.id, &events) }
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
        guard noise >= Balance.audibleNoise, !state.run!.isQuiet(node) else { return }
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
            state.run!.haul.wasSeen = true
            state.run!.trace += contactNoise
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
        if state.nursery.busy { state.nursery.individual?.hurt(day: state.day); state.nursery.cancel() }
        if scenario.id == "pawnshop" { _ = state.city.finish(run, day: state.day, survived: false) }
        if let old = state.echo { events.append(.echoLost(memory: old.memory)) }
        state.memories.removeAll { $0 == memory }
        // What the last one was carrying is back where it came from. What this one was carrying stays with it.
        var haul = Haul()
        haul.loot = run.haul.loot
        state.echo = Echo(node: run.position, version: state.version, memory: memory, programs: state.deck, job: state.job, haul: haul)
        state.career.deaths[scenario.id, default: 0] += 1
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
