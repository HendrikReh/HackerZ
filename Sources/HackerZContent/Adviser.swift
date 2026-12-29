import HackerZCore

/// The voice of your deck. Watches a run and decides what is worth saying.
///
/// It never knows more than the screen shows: what is coming is only what the Next Ticks widget lists,
/// so it stops seeing the ICE's next steps when you forget how to. In the dark it hears what you hear,
/// and it does not know the names of places you have not found.
public struct Adviser: Sendable {
    public enum Weight: Int, Comparable, Sendable {
        /// Good to know. Can wait, or be left out.
        case advice
        /// Something has changed for the worse.
        case warning
        /// Do something now.
        case danger

        public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    public struct Line: Equatable, Sendable {
        /// Phrases from the phrasebook, spoken one after the other.
        public let parts: [String]
        public let weight: Weight
        /// What it is about. The same thing is not said again right away.
        let topic: String

        public var text: String { parts.joined(separator: " ") }

        public init(_ weight: Weight, _ topic: String, _ parts: String...) { self.init(weight, topic, parts) }

        public init(_ weight: Weight, _ topic: String, _ parts: [String]) {
            self.parts = parts
            self.weight = weight
            self.topic = topic
        }
    }

    /// The tick at which something was last said, by topic.
    private var said: [String: Int] = [:]
    /// The highest trace that has been called out.
    private var calledTrace = 0
    /// You have what you came for, and nobody has said so yet.
    private var owesPraise = false

    public init() {}

    /// Picks up in the middle of a run without repeating what must have been said before.
    public init(joining game: Game) {
        guard let run = game.state.run else { return }
        calledTrace = Phrasebook.marks.last { $0 <= run.trace } ?? 0
        if run.tick > 0 { said = ["start": run.tick] }
    }

    /// Call it after everything that happens in a run. At most one line, the most urgent one.
    public mutating func react(to events: [Event], in game: Game) -> Line? {
        if events.contains(where: { if case .jackedIn = $0 { true } else { false } }) { self = Adviser() }
        guard game.state.phase == .run, let run = game.state.run else { return nil }

        if events.contains(where: { if case .recordTaken = $0 { true } else { false } }) { owesPraise = true }
        let book = Phrasebook(game.scenario), wayOut = Self.wayOut(game, run, book)
        var lines = happened(events, game, book, wayOut)
        if owesPraise { lines.append(Line(.warning, "record", Phrasebook.taken, wayOut)) }
        lines += ahead(game, run, book, wayOut)
        lines += [callTrace(run, book, wayOut)].compactMap { $0 }
        lines += surroundings(game, run, book)
        // The most urgent one, and among equals the first.
        let due = lines.filter { isDue($0, run.tick) }
        let best = due.map(\.weight).max().flatMap { weight in due.first { $0.weight == weight } }
        if let best { said[best.topic] = run.tick }
        if best?.topic == "record" { owesPraise = false }
        return best
    }

    /// The line was not heard after all. It may come again.
    public mutating func takeBack(_ line: Line) { said[line.topic] = nil }

    private func isDue(_ line: Line, _ tick: Int) -> Bool {
        guard let last = said[line.topic] else { return true }
        return switch line.weight {
        // Once per run.
        case .advice: false
        case .warning: tick - last >= 8
        case .danger: tick - last >= 2
        }
    }

    // MARK: What just happened

    private func happened(_ events: [Event], _ game: Game, _ book: Phrasebook, _ wayOut: String) -> [Line] {
        events.compactMap { event -> Line? in
            switch event {
            case .lockdown: Line(.danger, "lockdown", book.lockdown(), wayOut)
            case .caught(let id): Line(.danger, "caught", book.caught(id))
            case .badgeFlagged: Line(.warning, "badge", Phrasebook.badgeBurnt)
            case .phraseRejected: Line(.warning, "phrase", Phrasebook.wrongPhrase)
            case .iceHeard(let id, let node): Line(.warning, "heard", Self.isSeen(id, game) ? book.heard(id, node) : Phrasebook.stranger)
            case .learned(let part, let level): book.learned(part, level).map { Line(level == .noted ? .advice : .warning, "learned \(part.rawValue)", $0) }
            case .echoReached: Line(.advice, "echo", Phrasebook.echo)
            case .exitClosed(let node) where game.insight(node) >= .named: Line(.warning, "closed \(node)", book.hasClosed(node), wayOut)
            default: nil
            }
        }
    }

    // MARK: What is coming

    private func ahead(_ game: Game, _ run: Run, _ book: Phrasebook, _ wayOut: String) -> [Line] {
        var lines: [Line] = []
        for next in game.upcoming(within: Phrasebook.foresight.upperBound) {
            switch next.event {
            case .flatlined(let id, _): lines.append(Line(.danger, "death", book.kills(id, in: next.ticks)))
            // Whoever is here already is dealt with below.
            case .caught(let id) where Phrasebook.guardsAhead.contains(next.ticks) && run.ice.contains { $0.id == id && $0.position != run.position }:
                lines.append(Line(.danger, "contact \(id)", book.comes(id, in: next.ticks, run.tick)))
            case .lockdown: lines.append(Line(.danger, "lockdown soon", book.untilLockdown(next.ticks), wayOut))
            default: break
            }
        }
        for ice in run.ice where game.sense(ice) == .heard {
            let distance = game.scenario.hops(from: ice.position, to: run.position)
            if ice.mode == .hunt, distance <= 2 { lines.append(Line(.danger, "hunt", distance <= 1 ? Phrasebook.huntedClosely : Phrasebook.hunted)) }
            else if distance <= 1 { lines.append(Line(.warning, "near something", Phrasebook.nextDoor)) }
            else { lines.append(Line(.advice, "footsteps", Phrasebook.footsteps)) }
        }
        for ice in run.ice where game.sense(ice) == .seen {
            let distance = game.scenario.hops(from: ice.position, to: run.position)
            if distance == 0, ice.idleTicks == 1 {
                lines.append(Line(.danger, "contact \(ice.id)", book.returns(ice.id)))
            } else if ice.isAwake, ice.kind == .black, ice.mode == .hunt, distance <= 2 {
                lines.append(Line(.danger, "hunt", book.hunts(ice.id, isClose: distance <= 1)))
            } else if ice.isAwake, distance == 1, !game.has(.foresight) {
                // Without the stairwell nobody can tell where it goes next.
                lines.append(Line(.warning, "near \(ice.id)", book.unclear(ice.id)))
            } else if ice.isAwake, ice.kind == .black, distance == 1 {
                lines.append(Line(.warning, "near \(ice.id)", book.deadly(ice.id, isKnown: said["near \(ice.id)"] != nil)))
            }
        }
        if run.isLockedDown, let way = Self.nearestExit(game, run), way.steps > 0, let left = game.ticksUntilClosed(way.exit),
           Phrasebook.sparedTicks.contains(left - way.steps) {
            lines.append(Line(.danger, "closing", book.closes(way.exit, in: left, way.steps)))
        }
        return lines
    }

    // MARK: Trace

    private mutating func callTrace(_ run: Run, _ book: Phrasebook, _ wayOut: String) -> Line? {
        guard !run.isLockedDown, let mark = Phrasebook.marks.last(where: { $0 <= run.trace }), mark > calledTrace else { return nil }
        calledTrace = mark
        let trace = book.trace(run.trace)
        return switch mark {
        case 50: Line(.warning, "trace 50", trace, Phrasebook.traceHalf)
        case 75: Line(.warning, "trace 75", trace, Phrasebook.traceHigh, wayOut)
        default: Line(.danger, "trace 90", trace, Phrasebook.traceFull)
        }
    }

    // MARK: Where you are

    private func surroundings(_ game: Game, _ run: Run, _ book: Phrasebook) -> [Line] {
        var lines: [Line] = []
        let deck = game.state.deck, here = run.position, vault = game.scenario.vault.node
        func has(_ payload: Payload) -> Bool { deck.contains { $0.circuit == nil && $0.payload == payload && game.state.familiarity($0) < .blocked } }

        if game.holdsRecord(here), !run.running.contains(where: { $0.program.payload == .leech }) {
            lines.append(Line(.advice, "take", has(.leech) ? Phrasebook.take : Phrasebook.takeNothing))
        }
        if run.tick == 0 {
            if let echo = game.echo {
                lines.append(Line(.advice, "start", book.startWithEcho(echo.node)))
            } else if game.isDark {
                lines.append(Line(.advice, "start", Phrasebook.startDark))
            } else if !has(.leech) {
                lines.append(Line(.advice, "start", Phrasebook.startUnarmed))
            } else {
                lines.append(Line(.advice, "start", book.start(run.ice.count { $0.kind == .sentry }), Phrasebook.watching))
            }
        }
        // For as long as you have hardly seen anything of it.
        if game.isDark, has(.surveyor), game.scenario.nodes.count(where: { game.insight($0.id) == .surveyed }) <= 4,
           game.scenario.neighbors(of: here).contains(where: { game.insight($0) < .surveyed }) {
            lines.append(Line(.advice, "survey", Phrasebook.survey))
        }
        // The basics, for as long as they may still be new.
        guard game.state.runs <= 2 else { return lines }
        if !game.documents(at: here).isEmpty { lines.append(Line(.advice, "files", Phrasebook.files)) }
        if has(.leech), !game.loot(at: here).isEmpty { lines.append(Line(.advice, "loot", Phrasebook.loot)) }
        if (run.locks[vault] ?? 0) > 0, game.objection(to: .say("")) == nil {
            lines.append(Line(.advice, "vault", game.insight(vault) < .named ? Phrasebook.unnamedVault : book.vault()))
        } else if has(.breaker), !run.running.contains(where: { $0.program.payload == .breaker }),
                  let door = game.scenario.neighbors(of: here).first(where: { (run.locks[$0] ?? 0) > 0 }) {
            lines.append(Line(.advice, "door", game.insight(door) < .named ? Phrasebook.lockNextDoor : book.locked(door)))
        }
        return lines
    }

    private static func isSeen(_ ice: String, _ game: Game) -> Bool {
        game.state.run?.ice.first { $0.id == ice }.map { game.sense($0) == .seen } == true
    }

    // MARK: The way out

    /// The nearest open exit you can walk to right now, in time, as far as you know the way.
    static func nearestExit(_ game: Game, _ run: Run) -> (exit: NodeID, steps: Int)? {
        var distance = [run.position: 0], queue = [run.position][...]
        while let current = queue.popFirst() {
            let steps = distance[current]!
            if game.exitIsOpen(current), game.insight(current) >= .named, (game.ticksUntilClosed(current) ?? .max) > steps { return (current, steps) }
            guard game.insight(current) == .surveyed else { continue }
            for next in game.scenario.neighbors(of: current) where distance[next] == nil && (run.locks[next] ?? 0) == 0 {
                distance[next] = steps + 1
                queue.append(next)
            }
        }
        return nil
    }

    private static func wayOut(_ game: Game, _ run: Run, _ book: Phrasebook) -> String {
        guard let way = nearestExit(game, run) else { return Phrasebook.noWayOut }
        return way.steps == 0 ? Phrasebook.wayOutHere : book.isAway(way.exit, way.steps)
    }
}
