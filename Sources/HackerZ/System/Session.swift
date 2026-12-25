import HackerZContent
import HackerZCore
import SwiftUI

/// Connects the rules to everything you see and hear.
@Observable
final class Session {
    struct Line: Identifiable {
        let id: Int
        let text: String
        let color: Color
    }

    let scenario: Scenario
    let scene: MatrixScene
    let widgets: WidgetBoard
    @ObservationIgnored let sound = Sound()
    @ObservationIgnored private let file: SaveFile
    @ObservationIgnored let options: Options

    private(set) var game: Game
    /// Lags behind the game while its events are played out.
    private(set) var shownPhase: GameState.Phase
    private(set) var shownTrace = 0
    private(set) var isPlayingOut = false
    private(set) var isWaitingOn = false
    private(set) var lines: [Line] = []
    /// Why the last thing did not work.
    private(set) var objection: String?
    private(set) var saveProblem: String?

    var asksForNewGame = false
    /// Jacking in without a single program is allowed, but hardly ever meant.
    var asksToGoUnarmed = false
    var openDocument: String?
    /// Reading inside the network. Costs no time.
    var showsFiles = false
    /// A program that is waiting for a target.
    var armed: Int? { didSet { focus = nil; refreshScene() } }
    /// The node the pointer or the arrow keys are on.
    var focus: NodeID?

    init(_ scenario: Scenario, options: Options) {
        self.scenario = scenario
        self.options = options
        scene = MatrixScene(scenario)
        let scratch = options.demo == nil ? nil : URL.temporaryDirectory.appending(path: "hackerz-demo.json")
        file = SaveFile(options.save ?? scratch)
        widgets = WidgetBoard(file.url.deletingLastPathComponent().appending(path: options.demo == nil ? "widgets.json" : "hackerz-demo-widgets.json"))
        let fresh = Game(scenario, seed: options.seed ?? .random(in: 1 ... .max))
        let saved = options.demo == nil ? file.load() : nil
        let start = saved.map { Game(scenario, state: $0) } ?? fresh
        game = start
        shownPhase = start.state.phase
        openDocument = saved == nil ? "contract" : nil
        sound.start()
        settle()
        if game.state.phase == .run { say("Back where you left off.", Theme.dim) }
    }

    var state: GameState { game.state }

    func name(_ node: NodeID) -> String { scenario.node(node)?.name ?? node }
    func iceName(_ id: String) -> String { scenario.ice.first { $0.id == id }?.name ?? id }
    func memoryTitle(_ id: String) -> String { scenario.memories.first { $0.id == id }?.title ?? id }
    static func label(_ version: Int) -> String { "Z." + (version < 10 ? "0" : "") + String(version) }

    // MARK: Doing things

    /// Does something and plays out what follows. Ignored while the last thing is still playing out.
    func perform(_ action: Action) {
        isWaitingOn = false
        Task { await carryOut(action) }
    }

    func jackIn() {
        if state.deck.isEmpty { asksToGoUnarmed = true } else { perform(.jackIn) }
    }

    /// Waits until something happens that is worth a decision. Doing anything else ends it.
    func waitForNews() {
        guard !isWaitingOn, !isPlayingOut else { isWaitingOn = false; return }
        isWaitingOn = true
        Task {
            for _ in 0..<12 where isWaitingOn {
                let events = await carryOut(.wait)
                if events.isEmpty || shownPhase != .run || isInDanger || events.contains(where: Self.isNews) { break }
            }
            isWaitingOn = false
        }
    }

    private static func isNews(_ event: HackerZCore.Event) -> Bool {
        switch event {
        case .ticked, .iceMoved, .noise: false
        default: true
        }
    }

    /// Whether ICE could be here within two ticks.
    private var isInDanger: Bool {
        guard let run = state.run else { return false }
        return run.ice.contains { ice in
            guard ice.isAwake, scenario.hops(from: ice.position, to: run.position) <= 1 else { return false }
            return !game.has(.foresight) || game.nextStep(of: ice) == run.position
        }
    }

    @discardableResult
    private func carryOut(_ action: Action) async -> [HackerZCore.Event] {
        guard !isPlayingOut else { return [] }
        let before = game
        let events = game.apply(action)
        if case .refused(let reason)? = events.first {
            objection = reason
            sound.play(events[0])
            return []
        }
        objection = nil
        store()
        guard !events.isEmpty else { return [] }

        isPlayingOut = true
        if case .use = action { armed = nil }
        focus = nil
        if case .jackIn = action {
            lines = []
            shownTrace = 0
            showsFiles = false
            scene.arrange(game, targets: Set(targets))
            shownPhase = .run
            sound.isInside = true
        }
        for event in events {
            narrate(event)
            sound.play(event)
            count(event, before)
            await scene.show(event, pace: options.pace)
        }
        let wasInside = before.state.phase == .run
        settle()
        isPlayingOut = false
        guard options.demo == nil else { return events }
        // Put what was just found in front of the player.
        if wasInside, shownPhase == .desk || events.contains(where: { if case .found = $0 { true } else { false } }) {
            openDocument = state.library.last { !state.read.contains($0) } ?? openDocument
            showsFiles = shownPhase == .run
        }
        return events
    }

    /// Brings everything that lags behind up to date.
    private func settle() {
        shownPhase = game.state.phase
        if let run = game.state.run { shownTrace = run.trace }
        sound.isInside = shownPhase == .run
        sound.tension = shownPhase == .run ? min(1, Double(shownTrace) / 100) : 0
        if shownPhase == .run { scene.arrange(game, targets: Set(targets)) }
        if shownPhase == .desk, openDocument == nil { openDocument = state.library.last { !state.read.contains($0) } ?? state.library.first }
    }

    private func refreshScene() {
        scene.highlight(Set(targets), game)
    }

    private func count(_ event: HackerZCore.Event, _ before: Game) {
        switch event {
        case .ticked(let tick): if before.leavesTrace(tick) { shownTrace += 1 }
        case .noise(let noise, _): shownTrace += noise
        case .caught: shownTrace += Balance.sentryContactNoise
        default: break
        }
        sound.tension = min(1, Double(shownTrace) / 100)
    }

    private func store() {
        do {
            try file.store(game.state)
            saveProblem = nil
        } catch { saveProblem = "Not saved: \(error.localizedDescription)" }
    }

    func startAgain() {
        guard !isPlayingOut else { return }
        game = Game(scenario, seed: options.seed ?? .random(in: 1 ... .max))
        lines = []
        armed = nil
        objection = nil
        openDocument = "contract"
        store()
        settle()
    }

    /// Reading is free and works at any time, even while something else is still playing out.
    func markAsRead(_ document: String) {
        guard !state.read.contains(document), !game.apply(.read(document)).contains(where: { if case .refused = $0 { true } else { false } }) else { return }
        store()
    }

    // MARK: Inside

    /// Nodes that make sense for the armed program, or that you can walk to.
    var targets: [NodeID] {
        guard state.phase == .run else { return [] }
        return scenario.nodes.map(\.id).filter { node in
            game.objection(to: armed.map { .use($0, at: node) } ?? .move(node)) == nil
        }
    }

    func choose(_ node: NodeID) {
        perform(armed.map { .use($0, at: node) } ?? .move(node))
    }

    func arm(_ program: Int) {
        objection = nil
        if state.run?.running.contains(where: { $0.id == program }) == true {
            armed = nil
            objection = "Already running.\nX stops the last one you started."
        } else {
            armed = armed == program ? nil : program
        }
    }

    func moveFocus(by step: Int) {
        // Left to right on screen, whatever the camera does.
        let ordered = targets.sorted { scene.view.side(scene.position($0)) < scene.view.side(scene.position($1)) }
        guard !ordered.isEmpty else { return }
        let index = focus.flatMap(ordered.firstIndex)
        focus = ordered[index.map { ($0 + step + ordered.count) % ordered.count } ?? (step > 0 ? 0 : ordered.count - 1)]
    }

    /// Returns whether the key meant something.
    func press(_ key: KeyEquivalent) -> Bool {
        guard shownPhase == .run else { return false }
        if isWaitingOn {
            isWaitingOn = false
            return true
        }
        if showsFiles {
            guard key == .escape || key == "f" else { return false }
            showsFiles = false
            return true
        }
        switch key {
        case .leftArrow, .upArrow: moveFocus(by: -1)
        case .rightArrow, .downArrow: moveFocus(by: 1)
        case .return: if let focus { choose(focus) }
        case .escape: armed = nil; objection = nil
        case .space: perform(.wait)
        case "w": waitForNews()
        case "x": if let last = state.run?.running.last { perform(.stop(last.id)) }
        case "b": perform(.browse)
        case "j": perform(.jackOut)
        case "f": showsFiles = true
        case "c": scene.recentre()
        case "h": widgets.isCleared.toggle()
        default:
            guard let number = key.character.wholeNumberValue, number >= 1, state.deck.indices.contains(number - 1) else { return false }
            arm(state.deck[number - 1].id)
        }
        return true
    }

    // MARK: Telling the story

    private func say(_ text: String, _ color: Color = Theme.text) {
        lines.append(Line(id: (lines.last?.id ?? 0) + 1, text: text, color: color))
        if lines.count > 60 { lines.removeFirst(lines.count - 60) }
    }

    private func narrate(_ event: HackerZCore.Event) {
        switch event {
        case .jackedIn: say("\(Self.label(state.version)) is in. The city goes quiet.", Theme.cyan)
        case .jackedOut(let node, let record): say(record ? "Out through the \(name(node)), with the record." : "Out through the \(name(node)).", Theme.green)
        case .moved(_, let node): say("→ \(name(node))", Theme.dim)
        case .found(let ids): for id in ids { say("Found: \(scenario.document(id)?.title ?? id)", Theme.green) }
        case .noise(let noise, let node): say("Noise +\(noise) at \(name(node))", noise >= Balance.audibleNoise ? Theme.amber : Theme.dim)
        case .started(let program, let node): say("\(program.name) → \(name(node))", Theme.cyan)
        case .stopped(let program, let node): say("\(program.name) at \(name(node)) stopped before it was done.", Theme.amber)
        case .faded(let program, let node): say("\(program.name) at \(name(node)) has ended.", Theme.dim)
        case .fizzled(let program, let node): say("\(program.name) finds nothing to do at \(name(node)).", Theme.dim)
        case .lockWeakened(let node, let left): say("\(name(node)): lock holds, \(left) to go.", Theme.amber)
        case .unlocked(let node): say("\(name(node)) is open.", Theme.green)
        case .phraseRejected: say("\"That is not today's phrase.\"", Theme.red)
        case .recordTaken: say("Record 026 is yours. Now leave.", Theme.violet)
        case .learned(let part, let level): say("They know \(part.name): \(level.label).", level.color)
        case .badgeFlagged(let id): say("\(scenario.identities.first { $0.id == id }?.name ?? id) is not supposed to be here. Badge flagged.", Theme.red)
        case .iceSlept(let id, let ticks): say("\(iceName(id)) sleeps for \(ticks) ticks.", Theme.green)
        case .iceWoke(let id): say("\(iceName(id)) is back.", Theme.amber)
        case .iceHeard(let id, let node): say("\(iceName(id)) heard that and heads for \(name(node)).", Theme.amber)
        case .caught(let id): say("\(iceName(id)) sees you and reports it. Trace +\(Balance.sentryContactNoise)", Theme.red)
        case .lockdown: say("LOCKDOWN. The Mortician is off the leash.", Theme.red)
        case .exitClosed(let node): say("\(name(node)) has closed.", Theme.red)
        case .flatlined: say("—", Theme.red)
        case .echoReached(let version, let memory):
            say("You find \(Self.label(version)), still kneeling.", Theme.violet)
            if let memory { say("You remember again: \(memoryTitle(memory)).", Theme.violet) }
        case .relicFound(let name): say("Someone was here before you: \(name).", Theme.violet)
        default: break
        }
    }

    // MARK: Demo

    func runDemo() async {
        guard let route = options.demo else { return }
        let scenario = scenario, seed = options.seed ?? 1
        let plan = await Task.detached { route.play(scenario, seed: seed) }.value
        game = plan.player.start
        settle()
        var actions = plan.player.actions
        // Show the end of the story as well.
        switch plan.player.game.state.phase {
        case .verdict: actions.append(.deliver("keep"))
        case .flatline: actions += [.forget(scenario.memories[2].id), .jackIn]
        default: break
        }
        for action in actions {
            let isPause = switch action { case .deliver, .forget, .jackIn: true; default: false }
            try? await Task.sleep(for: .seconds((isPause ? 3 : 0.35) * options.pace))
            if case .use(let program, let node) = action {
                armed = program
                focus = node
                try? await Task.sleep(for: .seconds(0.6 * options.pace))
            }
            await carryOut(action)
        }
    }
}
