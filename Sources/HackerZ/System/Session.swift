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

    /// What the middle of the desk shows.
    enum DeskTab: CaseIterable { case files, jobs, shop }

    /// The contract the story is about.
    let main: Scenario
    let jobs: [Scenario]
    /// The job on the screen. Like everything here it lags behind the game while its events are played out.
    private(set) var scenario: Scenario
    /// One for every job. They take turns in the one 3D view.
    @ObservationIgnored private let scenes: [String: MatrixScene]
    let widgets: WidgetBoard
    @ObservationIgnored let sound: Sound
    /// Nothing about the tutorial is saved.
    @ObservationIgnored private let file: SaveFile?
    @ObservationIgnored let options: Options
    /// Decides what the voice says. In the tutorial the tutor does the talking.
    @ObservationIgnored private var adviser: Adviser
    /// Decides what the network says. It has nothing to do with the tutorial either.
    @ObservationIgnored private var house: House

    private(set) var game: Game
    /// How far you are in the tutorial. `nil` in the real game.
    private(set) var course: Course?
    /// What Marrow has read out last.
    @ObservationIgnored private var told: [String] = []
    var showsAnswer = false
    /// The start screen is in front of whatever the game is doing.
    private(set) var isAtStart: Bool
    /// Whether there is a game to go back to.
    private(set) var hasGame: Bool
    /// Endings reached so far, over all games.
    private(set) var endingsSeen: Set<String>
    /// Lags behind the game while its events are played out.
    private(set) var shownPhase: GameState.Phase
    private(set) var shownTrace = 0
    private(set) var shownCredits: Int
    /// What last night was worth, until you have seen it.
    private(set) var receipt: Payday?
    private(set) var isPlayingOut = false
    private(set) var isWaitingOn = false
    private(set) var lines: [Line] = []
    /// Why the last thing did not work.
    private(set) var objection: String?
    private(set) var saveProblem: String?

    var asksForNewGame = false
    var showsHelp = false
    /// Jacking in without a single program is allowed, but hardly ever meant.
    var asksToGoUnarmed = false
    var openDocument: String? { didSet { if openDocument != nil { deskTab = .files } } }
    var deskTab = DeskTab.files
    /// Reading inside the network. Costs no time.
    var showsFiles = false { didSet { if oldValue, !showsFiles { followCourse() } } }
    /// A program that is waiting for a target.
    var armed: Int? { didSet { focus = nil; refreshScene() } }
    /// The node the pointer or the arrow keys are on.
    var focus: NodeID?

    /// The practice job, with a tutor. It borrows what there may only be one of from the real game and leaves the rest alone.
    init(_ scenario: Scenario, options: Options, beside main: Session) {
        self.main = scenario
        self.scenario = scenario
        jobs = []
        self.options = options
        sound = main.sound
        scenes = [scenario.id: MatrixScene(scenario, mood: main.scene.mood)]
        file = nil
        widgets = WidgetBoard(nil)
        endingsSeen = []
        let start = Game(scenario, seed: 1)
        game = start
        adviser = Adviser()
        house = House()
        course = Course(start)
        shownPhase = start.state.phase
        shownCredits = 0
        isAtStart = false
        hasGame = true
        openDocument = Self.practiceMail
        settle()
        tell()
    }

    private static let practiceMail = "hello"

    init(_ main: Scenario, jobs: [Scenario], options: Options) {
        self.main = main
        self.jobs = jobs
        self.options = options
        sound = Sound()
        let mood = Glow.Mood()
        scenes = Dictionary(uniqueKeysWithValues: ([main] + jobs).map { ($0.id, MatrixScene($0, mood: mood)) })
        let scratch = options.demo == nil ? nil : URL.temporaryDirectory.appending(path: "hackerz-demo.json")
        let file = SaveFile(options.save ?? scratch)
        self.file = file
        widgets = WidgetBoard(file.neighbor("widgets"))
        endingsSeen = file.loadEndings()
        let fresh = Game(main, jobs: jobs, seed: options.seed ?? .random(in: 1 ... .max))
        let saved = options.demo == nil ? file.load() : nil
        let start = saved.map { Game(main, jobs: jobs, state: $0) } ?? fresh
        game = start
        scenario = start.scenario
        shownCredits = start.state.career.credits
        adviser = Adviser(joining: start)
        house = House(joining: start)
        shownPhase = start.state.phase
        isAtStart = options.demo == nil
        hasGame = saved != nil
        openDocument = saved == nil ? "contract" : nil
        sound.start()
        settle()
        if game.state.phase == .run { say("Back where you left off.", Theme.dim) }
    }

    var state: GameState { game.state }
    /// The network in the picture. The start screen shows the one the story is about.
    var scene: MatrixScene { scenes[isAtStart ? main.id : scenario.id]! }
    /// Whether this is about the contract the story is about. Only that house talks to you.
    private var isOnMain: Bool { course == nil && scenario.id == main.id }
    /// The network is the background of the start and end screens too.
    var showsNetwork: Bool { isAtStart || shownPhase == .run || shownPhase == .epilogue }

    func name(_ node: NodeID) -> String { scenario.node(node)?.name ?? node }
    /// Where the last body lies, also if it is in another house.
    func resting(_ echo: Echo) -> String {
        let job = jobs.first { $0.id == echo.job } ?? main, place = job.node(echo.node)?.name ?? echo.node
        return job.id == scenario.id ? place : "\(place), \(job.target)"
    }
    func reduceMotion(_ isOn: Bool) { for scene in scenes.values { scene.reducesMotion = isOn } }
    func iceName(_ id: String) -> String { scenario.ice.first { $0.id == id }?.name ?? id }
    func memoryTitle(_ id: String) -> String { scenario.memories.first { $0.id == id }?.title ?? id }
    /// What you came for, at the start of a sentence.
    var prizeAtStart: String { scenario.prizeName.prefix(1).uppercased() + scenario.prizeName.dropFirst() }
    static func label(_ version: Int) -> String { "Z." + (version < 10 ? "0" : "") + String(version) }

    // MARK: The start screen

    func continueGame() {
        isAtStart = false
        settle()
    }

    /// Starts a new game, but asks first if that would erase something.
    func newGame() {
        let isUntouched = state.runs == 0 && state.day == 1 && state.deck.isEmpty
        if hasGame, !isUntouched, state.phase != .epilogue { asksForNewGame = true } else { startAgain() }
    }

    /// Which job the next run is about. Loads its network, so that it is there when you jack in.
    func choose(_ job: Scenario) {
        perform(.choose(job.id == main.id ? nil : job.id))
        let next = scenes[job.id]
        Task { await next?.build() }
    }

    func dismissReceipt() { receipt = nil }

    /// Nothing is lost by this, the game is saved after every move.
    func standAside() {
        armed = nil
        showsFiles = false
        isAtStart = true
        settle()
    }

    /// Stops waiting and lets the last move play out.
    func finishMove() async {
        isWaitingOn = false
        while isPlayingOut { try? await Task.sleep(for: .milliseconds(50)) }
    }

    // MARK: The tutorial

    /// Looks whether the last thing you did was what the lesson is about.
    private func followCourse() {
        guard let before = course?.index else { return }
        course?.follow(game, isReading: showsFiles || shownPhase == .desk)
        turnPage(from: before)
        tell()
    }

    /// Has Marrow read out what is on the card now, but only once.
    func tell(again: Bool = false) {
        // Not before you have seen it happen.
        guard let course, !isPlayingOut else { return }
        let words = course.spoken(in: game)
        guard again || words != told else { return }
        told = words
        sound.voice.read(words)
    }

    func proceed() {
        guard let before = course?.index else { return }
        course?.proceed(game)
        turnPage(from: before)
        showsFiles = false
        tell()
    }

    private func turnPage(from before: Int) {
        guard let course, course.index != before else { return }
        showsAnswer = false
        sound.playStep()
        // What a lesson is about has to be in sight.
        for (spot, widget) in [(Lesson.Spot.next, Widget.next), (.system, .system), (.knowledge, .knowledge)] where course.lesson.spots.contains(spot) {
            if !widgets.isShown(widget) || widgets.isCleared { widgets.show(widget, true) }
        }
    }

    func stepBack() {
        guard !isPlayingOut, let past = course?.stepBack(from: game) else { return }
        isWaitingOn = false
        game = past
        lines = []
        armed = nil
        objection = nil
        showsAnswer = false
        showsFiles = false
        // Reading counts from the click, so nothing unread may be open.
        openDocument = past.state.phase == .desk ? Self.practiceMail : nil
        settle()
        say("One step back.", Theme.pink)
        tell(again: true)
    }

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
        receipt = nil
        guard !events.isEmpty else {
            scenario = game.scenario
            followCourse()
            return []
        }
        if let unheard = sound.voice.moveOn() { adviser.takeBack(unheard) }
        let advice = course == nil ? adviser.react(to: events, in: game) : nil
        let remark = isOnMain ? house.react(to: events, in: game) : nil

        isPlayingOut = true
        if case .use = action { armed = nil }
        focus = nil
        if case .jackIn = action {
            lines = []
            shownTrace = 0
            showsFiles = false
            // Usually long done.
            await scene.build()
            scene.arrange(game, targets: Set(targets))
            shownPhase = .run
            sound.isInside = true
        }
        for event in events {
            narrate(event)
            sound.play(event)
            count(event, before)
            // Too late for any advice.
            if case .flatlined = event { sound.voice.hush() }
            // The tip about the files here has done its work.
            if case .found = event, sound.voice.houseLine == nil, sound.voice.line?.weight == .advice { sound.voice.hush() }
            await scene.show(event, pace: options.pace)
        }
        let wasInside = before.state.phase == .run
        settle()
        isPlayingOut = false
        if let payday = events.compactMap({ if case .paid(let payday) = $0 { payday } else { nil } }).first, shownPhase == .desk {
            receipt = payday
        }
        countUp(from: before.state.career.credits)
        sound.voice.say(advice, after: remark)
        guard options.demo == nil else { return events }
        // Put what was just found in front of the player.
        if wasInside, shownPhase == .desk || events.contains(where: { if case .found = $0 { true } else { false } }) {
            openDocument = state.library.last { !state.read.contains($0) } ?? openDocument
            showsFiles = shownPhase == .run
        }
        followCourse()
        return events
    }

    /// Brings everything that lags behind up to date.
    private func settle() {
        shownPhase = game.state.phase
        scenario = game.scenario
        shownCredits = state.career.credits
        if let run = game.state.run { shownTrace = run.trace }
        let isInside = shownPhase == .run && !isAtStart
        sound.isInside = isInside
        sound.tension = isInside ? min(1, Double(shownTrace) / 100) : 0
        if isInside { scene.arrange(game, targets: Set(targets)) } else if showsNetwork { scene.pose() }
        if !isInside, course == nil { sound.voice.hush() }
        if shownPhase == .epilogue, let ending = state.ending, endingsSeen.insert(ending).inserted { file?.storeEndings(endingsSeen) }
        if shownPhase == .desk, openDocument == nil { openDocument = state.library.last { !state.read.contains($0) } ?? state.library.first }
    }

    /// What you brought home adds up before your eyes.
    private func countUp(from before: Int) {
        let after = state.career.credits
        guard after > before, shownPhase == .desk, !scene.reducesMotion, options.demo == nil else { return }
        shownCredits = before
        Task {
            try? await Task.sleep(for: .seconds(0.7))
            for step in 1...24 {
                // Whatever happens in the meantime has the last word.
                guard state.career.credits == after, shownCredits < after else { shownCredits = state.career.credits; return }
                shownCredits = before + (after - before) * step / 24
                sound.playCoin()
                try? await Task.sleep(for: .milliseconds(45))
            }
        }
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
            try file?.store(game.state)
            saveProblem = nil
        } catch { saveProblem = "Not saved: \(error.localizedDescription)" }
    }

    func startAgain() {
        guard !isPlayingOut else { return }
        isAtStart = false
        hasGame = true
        game = Game(main, jobs: jobs, seed: options.seed ?? .random(in: 1 ... .max))
        receipt = nil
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
        followCourse()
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
        guard shownPhase == .run, !isAtStart else { return false }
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
        case .return: if let focus { choose(focus) } else if !isPlayingOut { proceed() }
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
        case .jackedOut(let node, let record): say(record ? "Out through the \(name(node)), with \(scenario.prizeName)." : "Out through the \(name(node)).", Theme.green)
        case .moved(_, let node): say("→ \(name(node))", Theme.dim)
        case .found(let ids): for id in ids { say("Found: \(game.document(id)?.title ?? id)", Theme.green) }
        case .looted(let ids): for loot in scenario.loot where ids.contains(loot.id) { say("Copied: \(loot.name). Worth \(loot.worth.inCredits).", Theme.amber) }
        case .noise(let noise, let node): say("Noise +\(noise) at \(name(node))", noise >= Balance.audibleNoise ? Theme.amber : Theme.dim)
        case .started(let program, let node): say("\(program.name) → \(name(node))", Theme.cyan)
        case .stopped(let program, let node): say("\(program.name) at \(name(node)) stopped before it was done.", Theme.amber)
        case .faded(let program, let node): say("\(program.name) at \(name(node)) has ended.", Theme.dim)
        case .fizzled(let program, let node): say("\(program.name) finds nothing to do at \(name(node)).", Theme.dim)
        case .lockWeakened(let node, let left): say("\(name(node)): lock holds, \(left) to go.", Theme.amber)
        case .unlocked(let node): say("\(name(node)) is open.", Theme.green)
        case .phraseRejected: say("\"That is not today's phrase.\"", Theme.red)
        case .recordTaken: say("\(prizeAtStart) is yours. Now leave.", Theme.violet)
        case .learned(let part, let level): say("They know \(part.name): \(level.label).", level.color)
        case .badgeFlagged(let id): say("\(scenario.identities.first { $0.id == id }?.name ?? id) is not supposed to be here. Badge flagged.", Theme.red)
        case .iceSlept(let id, let ticks): say("\(iceName(id)) sleeps for \(ticks) ticks.", Theme.green)
        case .iceWoke(let id): say("\(iceName(id)) is back.", Theme.amber)
        case .iceHeard(let id, let node): say("\(iceName(id)) heard that and heads for \(name(node)).", Theme.amber)
        case .caught(let id): say("\(iceName(id)) sees you and reports it. Trace +\(Balance.sentryContactNoise)", Theme.red)
        case .lockdown: say("LOCKDOWN. The \(scenario.ice.first { $0.kind == .black }?.name ?? "ICE") is off the leash.", Theme.red)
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
