import HackerZCore

/// The terminal: everything the mouse can do inside a network, in words.
///
/// It only turns words into actions and knowledge into words. What it prints is never more than you know,
/// so places you have not found have an address and no name.
public enum Shell {
    public struct Line: Equatable, Sendable {
        public enum Tone: Sendable { case plain, dim, good, warning, danger, special }
        public let text: String
        public let tone: Tone

        init(_ text: String, _ tone: Tone = .plain) { (self.text, self.tone) = (text, tone) }
    }

    public enum Reply: Equatable, Sendable {
        /// One after the other, until something comes up.
        case act([Action])
        /// Until something happens.
        case waitOn
        case show([Line])
        /// The files, and maybe one of them.
        case files(String?)
        case clear
    }

    /// Everything it understands.
    public enum Command: String, CaseIterable, Sendable {
        case ask, wire, plant, pass, inspect, delay, go, scan, run, take, read, say, stop, wait, out, look, map, who, ps, deck, files, `case`, help, clear

        /// What others call it, or what one would guess.
        var aliases: [String] {
            switch self {
            case .ask, .wire, .plant, .pass: []
            case .inspect: []
            case .delay: []
            case .go: ["cd", "move", "walk"]
            case .scan: ["survey", "nmap", "probe"]
            case .run: ["use", "start", "exec"]
            case .take: ["copy", "cp", "steal"]
            case .read: ["browse", "cat", "open"]
            case .say: ["speak", "phrase"]
            case .stop: ["kill", "abort"]
            case .wait: ["sleep"]
            case .out: ["exit", "quit", "leave", "logout", "jackout"]
            case .look: ["ls", "here", "whereami"]
            case .map: ["net"]
            case .who: ["ice", "listen"]
            case .ps: ["top", "running"]
            case .deck: ["programs", "tools"]
            case .files: ["papers", "library"]
            case .case: ["notes", "facts"]
            case .help: ["?", "man"]
            case .clear: ["cls"]
            }
        }

        var usage: String {
            switch self {
            case .ask: "ask map | danger | signal | work"
            case .wire: "wire eyes 1 0 / both 0 1 / record • build a scope"
            case .plant: "plant • turn a watching scope into a local station for one tick"
            case .pass: "pass <place> • use a brass pass"
            case .inspect: "inspect [machine] • recent measurements here"
            case .delay: "delay [machine] • hold the next B pulse one tick"
            case .go: "go <place>: walks there, by the way you know"
            case .scan: "scan <place>: sends a Surveyor"
            case .run: "run <program> <place>: a name or a number"
            case .take: "take: starts a Leech right here"
            case .read: "read: the files here. read <paper>: one you have"
            case .say: "say <phrase>: to a door that asks for one"
            case .stop: "stop <program>"
            case .wait: "wait, wait 5, wait on"
            case .out: "out: jacks out, where there is an exit"
            case .look: "look <place>: what you know of it"
            case .map: "map: what you have found, and what not yet"
            case .who: "who: who else is in here"
            case .ps: "ps: what is running"
            case .deck: "deck: your programs"
            case .files: "files: everything you have read or not"
            case .case: "case: what you know so far"
            case .help: "help <command>"
            case .clear: "clear"
            }
        }

        static func named(_ word: String) -> Command? { allCases.first { $0.rawValue == word || $0.aliases.contains(word) } }
    }

    // MARK: Reading

    public static func read(_ input: String, in game: Game) -> Reply {
        var words = input.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first, let run = game.state.run else { return .show([]) }
        guard let command = Command.named(first) else {
            // "leech" and "2 dispatch" are clear enough.
            if first.wholeNumber != nil || !programs(first, in: game).isEmpty { return start(words, in: game) }
            return fail("\"\(first)\"? Nobody in here speaks like that. Try help.")
        }
        words.removeFirst()
        let rest = words.joined(separator: " ")
        switch command {
        case .ask:
            guard let topic = Wick(rawValue: rest) else { return .show([Line(Command.ask.usage)]) }
            return .show([Line("Wick   " + topic.answer(in: game), .special)])
        case .wire:
            guard rest.utf8.count <= 256 else { return fail(Command.wire.usage) }
            let source = rest.split(separator: "/").joined(separator: "\n")
            guard let circuit = Circuit(source: source) else { return fail(Command.wire.usage) }
            return .act([.workshop(.compile(circuit))])
        case .plant: return rest.isEmpty ? .act([.workshop(.plant)]) : fail(Command.plant.usage)
        case .pass: return aim(rest, in: game) { .act([.workshop(.usePass($0))]) }
        case .inspect, .delay:
            let ids = game.localMachineIDs
            guard let id = ids.first(where: { $0.lowercased() == rest || rest.isEmpty && ids.count == 1 }),
                  let inspection = game.inspectMachine(id) else {
                return fail(ids.isEmpty ? "No machine here." : "Choose " + ids.joined(separator: ", "))
            }
            if command == .delay { return .act([.delayPulse(id)]) }
            return .show([Line("\(game.name(of: run.position)) • \(id) • tick \(run.tick)", .special),
                          Line(game.machineHint(id)), Line(inspection.delayWarning, .warning)]
                         + inspection.readings.map { Line($0.summary, $0.isLit ? .good : .plain) })
        case .go:
            guard !rest.isEmpty else { return fail("Where to? " + ways(game, run)) }
            return aim(rest, in: game) { node in
                if node == run.position { return fail("You are there.") }
                if game.scenario.neighbors(of: run.position).contains(node) { return .act([.move(node)]) }
                return route(to: node, game, run).map { .act($0.map(Action.move)) } ?? fail("You know of no way there that is open.")
            }
        case .scan:
            guard game.state.deck.contains(where: { $0.payload == .surveyor && $0.circuit == nil }) else { return fail("You have no Surveyor.") }
            guard !rest.isEmpty else { return fail("Scan what? " + ways(game, run)) }
            return start(["surveyor"] + words, in: game)
        case .run: return words.isEmpty ? fail("Run what? \(Command.run.usage).") : start(words, in: game)
        case .take:
            guard game.state.deck.contains(where: { $0.payload == .leech }) else { return fail("You have no Leech.") }
            return start(["leech"], in: game)
        case .read:
            if rest.isEmpty { return .act([.browse]) }
            return paper(rest, in: game)
        case .say: return rest.isEmpty ? fail("Say what?") : .act([.say(rest)])
        case .stop:
            guard !run.running.isEmpty else { return fail("Nothing is running.") }
            guard !words.isEmpty else { return .act([.stop(run.running.last!.id)]) }
            let ids = programs(rest, in: game).map(\.id)
            guard let item = run.running.first(where: { ids.contains($0.id) }) else { return fail("That is not running.") }
            return .act([.stop(item.id)])
        case .wait:
            if rest.isEmpty { return .act([.wait]) }
            if let ticks = rest.wholeNumber { return ticks > 0 ? .act(Array(repeating: .wait, count: min(ticks, 20))) : .show([]) }
            return rest == "on" ? .waitOn : fail(Command.wait.usage + ".")
        case .out: return .act([.jackOut])
        case .look: return rest.isEmpty ? .show(look(at: run.position, game, run)) : aim(rest, in: game) { .show(look(at: $0, game, run)) }
        case .map: return .show(map(game))
        case .who: return .show(who(game, run))
        case .ps: return .show(running(game, run))
        case .deck: return .show(deck(game, run))
        case .files: return rest.isEmpty ? .files(nil) : paper(rest, in: game)
        case .case: return .show(notes(game))
        case .help:
            if let command = Command.named(rest) { return .show([Line(command.usage)]) }
            return .show([Line("go scan run take read say stop wait out"), Line("look map who ps deck files case inspect delay"), Line("wire plant pass ask"),
                          Line("\"help go\" tells you more. Tab completes, ↑ repeats.", .dim)])
        case .clear: return .clear
        }
    }

    private static func fail(_ text: String) -> Reply { .show([Line(text, .warning)]) }

    /// "leech", "drift leech here", "2 dispatch".
    private static func start(_ words: [String], in game: Game) -> Reply {
        guard let run = game.state.run else { return .show([]) }
        // The program is as many words as still fit one, the rest is the place.
        let count = (1...words.count).last { !programs(words.prefix($0).joined(separator: " "), in: game).isEmpty }
        guard let count else { return fail("You have no such program. \"deck\" lists them.") }
        let candidates = programs(words.prefix(count).joined(separator: " "), in: game)
        let place = words.dropFirst(count).filter { $0 != "at" && $0 != "to" }.joined(separator: " ")
        return aim(place.isEmpty ? "here" : place, in: game) { node in
            // Of several that fit, the first one that can.
            let best = candidates.first { game.objection(to: .use($0.id, at: node)) == nil }
                ?? candidates.first { item in !run.running.contains { $0.id == item.id } } ?? candidates[0]
            return .act([.use(best.id, at: node)])
        }
    }

    /// Programs that these words could mean: a number, or some of their parts.
    private static func programs(_ words: String, in game: Game) -> [Program] {
        let deck = game.state.deck
        if let number = words.wholeNumber { return deck.indices.contains(number - 1) ? [deck[number - 1]] : [] }
        if words.hasPrefix("scope") { return deck.filter { $0.circuit != nil && words == self.words(for: $0) } }
        let words = words.split(separator: " ")
        guard !words.isEmpty else { return [] }
        return deck.filter { program in program.circuit == nil && words.allSatisfy { word in word.count >= 3 && program.parts.contains { $0.word.hasPrefix(word) } } }
    }

    private static func aim(_ words: String, in game: Game, _ then: (NodeID) -> Reply) -> Reply {
        let found = places(words, in: game)
        switch found.count {
        case 0: return fail("You know of no such place. \"map\" lists the ones you know.")
        case 1: return then(found[0])
        default: return fail("Which one? " + found.map(game.name(of:)).joined(separator: ", ") + ".")
        }
    }

    /// Places these words could mean, among those you know of.
    private static func places(_ words: String, in game: Game) -> [NodeID] {
        guard let run = game.state.run else { return [] }
        if words == "here" || words == "." { return [run.position] }
        let addresses = game.scenario.addresses, words = words.hasPrefix("unknown ") ? String(words.dropFirst(8)) : words
        let known = game.scenario.nodes.filter { game.insight($0.id) > .none }
        if let node = known.first(where: { addresses[$0.id]?.lowercased() == words }) { return [node.id] }
        let named = known.filter { game.insight($0.id) >= .named }.map { (id: $0.id, name: plain($0.name)) }, wanted = plain(words)
        for fits in [{ (name: String) in name == wanted },
                     { $0.hasPrefix(wanted) },
                     { $0.split(separator: " ").contains { $0.hasPrefix(wanted) } }] {
            let found = named.filter { fits($0.name) }
            if !found.isEmpty { return found.map(\.id) }
        }
        return []
    }

    private static func paper(_ words: String, in game: Game) -> Reply {
        let papers = game.state.library.reversed().compactMap(game.document)
        let found = papers.first { $0.title.lowercased() == words } ?? papers.first { $0.title.lowercased().hasPrefix(words) } ?? papers.first { $0.title.lowercased().contains(words) }
        return found.map { .files($0.id) } ?? fail("You have no paper called that.")
    }

    /// Through open doors, and only by lines you have seen.
    private static func route(to goal: NodeID, _ game: Game, _ run: Run) -> [NodeID]? {
        var before: [NodeID: NodeID] = [run.position: run.position], queue = [run.position][...]
        while let here = queue.popFirst() {
            if here == goal { break }
            guard game.insight(here) == .surveyed else { continue }
            for next in game.scenario.neighbors(of: here) where before[next] == nil && (run.locks[next] ?? 0) == 0 {
                before[next] = here
                queue.append(next)
            }
        }
        guard before[goal] != nil else { return nil }
        var way: [NodeID] = [], at = goal
        while at != run.position { way.append(at); at = before[at]! }
        return way.reversed()
    }

    // MARK: Printing

    private static func ways(_ game: Game, _ run: Run) -> String {
        "From here: " + game.scenario.neighbors(of: run.position).map(game.name(of:)).joined(separator: ", ") + "."
    }

    private static func look(at node: NodeID, _ game: Game, _ run: Run) -> [Line] {
        let address = game.scenario.addresses[node] ?? "", insight = game.insight(node), info = game.scenario.node(node)
        var lines = [Line(insight >= .named ? "\(game.name(of: node)) [\(address)]" : game.name(of: node), .special)]
        guard insight == .surveyed else {
            lines.append(Line(insight == .named ? "You have read about it. Nobody has looked yet." : "A line goes there. That is all you know.", .dim))
            let lock = game.lock(of: node)
            if lock > 0 { lines.append(Line("Locked, \(lock) to go.", .warning)) }
            return lines
        }
        let next = game.scenario.neighbors(of: node).map { game.name(of: $0) + (game.lock(of: $0) > 0 ? " (locked)" : "") }
        lines.append(Line("Lines to " + next.joined(separator: ", ") + "."))
        let lock = game.lock(of: node), papers = game.documents(at: node).count
        if lock > 0 { lines.append(Line("Locked, \(lock) to go.", .warning)) }
        if papers > 0 { lines.append(Line(papers == 1 ? "One file you don't have." : "\(papers) files you don't have.", .good)) }
        for loot in game.knownLoot where loot.node == node { lines.append(Line("\(loot.name), worth \(loot.worth).", .warning)) }
        if node == run.position {
            for id in game.localMachineIDs { lines.append(Line("inspect \(id) • " + game.machineHint(id), .special)) }
        }
        if info?.exitClosesAfter != nil { lines.append(game.exitIsOpen(node) ? Line("There is a way out.", .good) : Line("There was a way out.", .danger)) }
        return lines
    }

    private static func map(_ game: Game) -> [Line] {
        let places = game.scenario.nodes.map(\.id), seen = places.filter { game.insight($0) == .surveyed }, open = game.looseEnds(in: game.scenario)
        guard game.isDark else { return [Line("\(places.count) places. You have the plans of this house.")] }
        var lines = [Line("\(seen.count) \(seen.count == 1 ? "place" : "places") drawn, \(open.count) \(open.count == 1 ? "loose end" : "loose ends").")]
        let named = open.filter { game.insight($0) == .named }, glimpsed = open.filter { game.insight($0) == .glimpsed }
        if !named.isEmpty { lines.append(Line("Only read about: " + named.map(game.name(of:)).joined(separator: ", ") + ".", .special)) }
        if !glimpsed.isEmpty { lines.append(Line("A line and nothing else: " + glimpsed.compactMap { game.scenario.addresses[$0] }.joined(separator: ", ") + ".", .dim)) }
        return lines
    }

    private static func who(_ game: Game, _ run: Run) -> [Line] {
        let all = run.ice.compactMap { ice -> Line? in
            switch game.sense(ice) {
            case .none: return nil
            case .seen:
                let state = ice.isReporting ? "reporting you" : !ice.isAwake ? "asleep, \(ice.idleTicks)" : ice.mode == .hunt ? "hunting you" : "awake"
                return Line("\(game.name(ofICE: ice.id)) at \(game.name(of: ice.position)), \(state).", ice.isAwake ? .danger : .dim)
            case .heard: return game.bearing(of: ice).map { Line("Something moves \($0.isBeyond ? "beyond" : "at") \(game.name(of: $0.node)).", .warning) }
            }
        }
        return all.isEmpty ? [Line("Nobody you can hear. That is not the same as nobody.", .dim)] : all
    }

    private static func running(_ game: Game, _ run: Run) -> [Line] {
        let left = game.ticksLeft
        return run.running.isEmpty ? [Line("Nothing is running.", .dim)] : run.running.map { item in
            let state = item.stage == .watching ? "watching" : left[item.id].map { $0 == 1 ? "1 tick" : "\($0) ticks" } ?? "waiting"
            return Line("\(words(for: item.program)) at \(game.name(of: item.node)), \(state).")
        }
    }

    private static func deck(_ game: Game, _ run: Run) -> [Line] {
        game.state.deck.isEmpty ? [Line("Empty.", .dim)] : game.state.deck.enumerated().map { index, program in
            let isRunning = run.running.contains { $0.id == program.id }, isBlocked = game.state.familiarity(program) == .blocked
            return Line("\(index + 1) \(words(for: program))\(isRunning ? ", running" : isBlocked ? ", blocked" : "")", isRunning ? .good : isBlocked ? .dim : .plain)
        }
    }

    private static func notes(_ game: Game) -> [Line] {
        guard let inquiry = game.scenario.inquiry else { return [Line("No questions here. Copy \(game.scenario.prizeName) and get out.", .dim)] }
        let facts = game.facts(of: game.scenario)
        return [Line(inquiry.question, .special)] + (facts.isEmpty ? [Line("You know nothing yet.", .dim)] : facts.map { Line(($0.time.map { $0 + " " } ?? "") + $0.text) })
    }

    // MARK: Writing

    /// What you would have typed for this. `nil` for what the terminal cannot do.
    public static func command(for action: Action, in game: Game) -> String? {
        switch action {
        case .move(let node): return "go " + word(for: node, in: game)
        case .workshop(.plant): return "plant"
        case .workshop(.compile(let circuit)): return "wire " + circuit.source.split(separator: "\n").joined(separator: " / ")
        case .workshop(.usePass(let node)): return "pass " + word(for: node, in: game)
        case .delayPulse(let id): return "delay " + id
        case .wait: return "wait"
        case .browse: return "read"
        case .use(let id, let node):
            guard let program = game.program(id) else { return nil }
            let place = node == game.state.run?.position ? "here" : word(for: node, in: game)
            // Only as much as it takes to tell it from the others.
            if program.circuit != nil { return "run " + words(for: program) + " " + place }
            if program.payload == .surveyor, game.state.deck.count(where: { $0.payload == .surveyor && $0.circuit == nil }) == 1 { return "scan " + place }
            return "run \(words(for: program)) \(place)"
        case .stop(let id): return game.program(id).map { "stop " + words(for: $0) }
        case .say(let phrase): return "say " + phrase.lowercased()
        case .jackOut: return "out"
        default: return nil
        }
    }

    static func words(for program: Program) -> String {
        if program.circuit != nil { return "scope\(program.id)" }
        let hides = program.mask == .bare ? nil : Part(program.mask).word, gets = program.delivery == .direct ? nil : Part(program.delivery).word
        return [hides, gets, Part(program.payload).word].compactMap { $0 }.joined(separator: " ")
    }

    private static func word(for node: NodeID, in game: Game) -> String {
        game.insight(node) >= .named ? plain(game.name(of: node)) : (game.scenario.addresses[node] ?? node).lowercased()
    }

    private static func plain(_ name: String) -> String {
        let name = name.lowercased()
        return name.hasPrefix("the ") ? String(name.dropFirst(4)) : name
    }

    /// Whole lines that this could become, the most likely first.
    public static func completions(of input: String, in game: Game) -> [String] {
        let input = String(input.lowercased().drop(while: \.isWhitespace))
        guard let space = input.firstIndex(of: " ") else {
            return Command.allCases.map(\.rawValue).filter { $0.hasPrefix(input) && $0 != input }
        }
        guard let command = Command.named(String(input[..<space])), let run = game.state.run else { return [] }
        let start = String(input[...space]), rest = String(input[input.index(after: space)...])
        // Next door comes first, and what makes no sense not at all.
        let next = game.scenario.neighbors(of: run.position), known = next + game.scenario.nodes.map(\.id).filter { game.insight($0) > .none && !next.contains($0) && $0 != run.position }
        func complete(_ all: [String], _ typed: String, _ before: String) -> [String] {
            all.filter { $0.hasPrefix(typed) && $0 != typed }.map { before + $0 }
        }
        let places = known.map { word(for: $0, in: game) }
        switch command {
        case .pass: return complete(game.passTargets.map { word(for: $0, in: game) }, rest, start)
        case .inspect, .delay: return complete(game.localMachineIDs, rest, start)
        case .go, .look: return complete(places, rest, start)
        case .scan: return complete(known.filter { game.insight($0) < .surveyed }.map { word(for: $0, in: game) }, rest, start)
        case .run:
            let all = game.state.deck.map(words(for:))
            if let program = all.filter({ rest.hasPrefix($0 + " ") }).max(by: { $0.count < $1.count }) {
                return complete(["here"] + places, String(rest.dropFirst(program.count + 1)), start + program + " ")
            }
            return complete(all, rest, start)
        case .stop: return complete(run.running.map { words(for: $0.program) }, rest, start)
        case .read, .files: return complete(game.state.library.reversed().compactMap { game.document($0)?.title.lowercased() }, rest, start)
        case .wait: return complete(["on"], rest, start)
        case .help: return complete(Command.allCases.map(\.rawValue), rest, start)
        default: return []
        }
    }
}

extension String {
    fileprivate var wholeNumber: Int? { !isEmpty && allSatisfy(\.isNumber) ? Int(self) : nil }
}
