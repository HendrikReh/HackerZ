import HackerZContent
import HackerZControls
import HackerZCore
import SwiftUI

/// Connects the rules to everything you see and hear.
@Observable
final class Session {
    struct Line: Identifiable {
        let id: Int
        let text: String
        let color: Color
        /// A command, by you or as a translation of what you clicked.
        var isCommand = false
    }

    /// What the two smaller screens on the desk can show.
    enum DeskTab {
        // The world, on the left.
        case files, jobs, news
        // Yourself, on the right.
        case bench, cases, shop

        var seat: Flat.Seat {
            switch self {
            case .files, .jobs, .news: .left
            case .bench, .cases, .shop: .right
            }
        }
    }

    /// The contract the story is about.
    let main: Scenario
    let jobs: [Scenario]
    /// What nobody pays you for.
    let leads: [Scenario]
    /// The job on the screen. Like everything here it lags behind the game while its events are played out.
    private(set) var scenario: Scenario
    /// One for every job. They take turns in the one 3D view.
    private var scenes: [String: MatrixScene]
    /// Where you are when you are not inside.
    let flat: Flat
    let widgets: WidgetBoard
    @ObservationIgnored let sound: Sound
    @ObservationIgnored let controls: Controls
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
    private(set) var shownTick = 0
    private(set) var readings: [String: [MachineReading]] = [:]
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
    var showsSettings = false
    var showsWorkshop = false
    var workshopPage = WorkshopView.Page.deck
    var scopeDraft: Circuit?

    func openWorkshop(_ page: WorkshopView.Page, circuit: Circuit? = nil) {
        guard course == nil, !isPlayingOut else { return }
        isWaitingOn = false
        objection = nil
        workshopPage = page
        scopeDraft = circuit
        showsWorkshop = true
    }
    /// Jacking in without a single program is allowed, but hardly ever meant.
    var asksToGoUnarmed = false
    var openDocument: String? { didSet { if openDocument != nil { leftTab = .files } } }
    private(set) var leftTab = DeskTab.files
    private(set) var rightTab = DeskTab.bench
    /// Reading inside the network. Costs no time.
    var showsFiles = false { didSet { if oldValue, !showsFiles { followCourse() } } }
    /// A program that is waiting for a target.
    var armed: Int? { didSet { focus = nil; refreshScene() } }
    /// The node the pointer or the arrow keys are on.
    var focus: NodeID?

    /// What is being typed in the terminal, and whether anybody is typing.
    var prompt = ""
    var isTyping = false
    @ObservationIgnored private var history: [String] = []
    @ObservationIgnored private var recalled: Int?
    /// What Tab goes through.
    @ObservationIgnored private var completions: (all: [String], index: Int)?
    /// Commands wait for each other, so one can type ahead.
    @ObservationIgnored private var typed: Task<Void, Never>?

    /// The practice job, with a tutor. It borrows what there may only be one of from the real game and leaves the rest alone.
    init(_ scenario: Scenario, options: Options, beside main: Session) {
        self.main = scenario
        self.scenario = scenario
        jobs = []
        leads = []
        self.options = options
        sound = main.sound
        controls = main.controls
        flat = main.flat
        scenes = [scenario.id: MatrixScene(scenario, mood: main.scene.mood, flat: flat)]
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

    init(_ main: Scenario, jobs: [Scenario], leads: [Scenario], options: Options) {
        self.main = main
        self.jobs = jobs
        self.leads = leads
        self.options = options
        sound = Sound()
        controls = Controls()
        let mood = Glow.Mood(), flat = Flat()
        self.flat = flat
        scenes = Dictionary(uniqueKeysWithValues: ([main] + jobs + leads).map { ($0.id, MatrixScene($0, mood: mood, flat: flat)) })
        let scratch = options.demo == nil ? nil : URL.temporaryDirectory.appending(path: "hackerz-demo.json")
        let file = SaveFile(options.save ?? scratch)
        self.file = file
        widgets = WidgetBoard(file.neighbor("widgets"))
        endingsSeen = file.loadEndings()
        var fresh = Game(main, jobs: jobs + leads, seed: options.seed ?? .random(in: 1 ... .max))
        if options.demo == nil { fresh.apply(.play(Self.usualDifficulty)) }
        let saved = options.demo == nil ? file.load() : nil
        let start = saved.map { Game(main, jobs: jobs + leads, state: $0) } ?? fresh
        game = start
        scenario = start.scenario
        shownCredits = start.state.career.credits
        adviser = Adviser(joining: start)
        house = House(joining: start)
        shownPhase = start.state.phase
        isAtStart = options.demo == nil
        hasGame = saved != nil
        openDocument = saved == nil ? "contract" : nil
        refreshRow()
        sound.start()
        settle()
        if game.state.phase == .run { say("Back where you left off.", Theme.dim) }
    }

    var state: GameState { game.state }
    /// The network in the picture. The start screen shows the one the story is about.
    var scene: MatrixScene { scenes[isAtStart ? main.id : scenario.id]! }
    /// Whether this is about the contract the story is about. Only that house talks to you.
    private var isOnMain: Bool { course == nil && scenario.id == main.id }
    /// The network is the background of the start and end screens too, and on the large screen at home.
    var showsNetwork: Bool { isAtStart || shownPhase == .run || shownPhase == .epilogue || shownPhase == .desk }

    /// In the dark, places without a name go by their address.
    func name(_ node: NodeID) -> String { isUpToDate ? game.name(of: node) : scenario.node(node)?.name ?? node }
    /// Whether the job on the screen is still the one the game is about.
    private var isUpToDate: Bool { scenario.id == game.scenario.id }
    /// Where the last body lies, also if it is in another house.
    func resting(_ echo: Echo) -> String {
        let job = (jobs + leads).first { $0.id == echo.job } ?? main, place = job.node(echo.node)?.name ?? echo.node
        return job.id == scenario.id ? place : "\(place), \(job.target)"
    }
    func reduceMotion(_ isOn: Bool) { for scene in scenes.values { scene.reducesMotion = isOn }; flat.reducesMotion = isOn }
    func iceName(_ id: String) -> String { isUpToDate ? game.name(ofICE: id) : scenario.ice.first { $0.id == id }?.name ?? id }
    func memoryTitle(_ id: String) -> String { scenario.memories.first { $0.id == id }?.title ?? id }
    /// What you came for, at the start of a sentence.
    var prizeAtStart: String { scenario.prizeName.prefix(1).uppercased() + scenario.prizeName.dropFirst() }
    static func label(_ version: Int) -> String { "Z." + (version < 10 ? "0" : "") + String(version) }

    // MARK: The start screen

    // The survey belongs to the save. Only rebuild the changed network,
    // leaving the flat, the camera effect and the RealityView in place.
    private func refreshRow() {
        guard let job = jobs.first(where: { $0.id == "pawnshop" }), let old = scenes[job.id] else { return }
        let plan = game.charted(job)
        guard !old.matches(plan) else { return }
        let next = MatrixScene(plan, mood: old.mood, flat: flat)
        next.reducesMotion = old.reducesMotion
        scenes[job.id] = next
    }

    func continueGame() {
        isAtStart = false
        settle()
    }

    /// Starts a new game, but asks first if that would erase something.
    func newGame() {
        let isUntouched = state.runs == 0 && state.day == 1 && state.deck.isEmpty && state.workshop == Workshop() && state.archive == Archive()
        if hasGame, !isUntouched { asksForNewGame = true } else { startAgain() }
    }

    /// Loads the network the game goes on in, while you are still at the start.
    func prepare() async {
        await flat.build()
        await scenes[scenario.id]?.build()
    }

    /// Which job the next run is about. Loads its network, so that it is there when you jack in.
    func choose(_ job: Scenario) {
        // You want to see where that is.
        flat.lean(to: .middle)
        flat.tune(true)
        perform(.choose(job.id == main.id ? nil : job.id))
        let next = scenes[job.id]
        Task { await next?.build() }
    }

    func dismissReceipt() { receipt = nil }

    // MARK: At the desk

    /// Leans over to the screen that shows this.
    func open(_ tab: DeskTab) {
        if tab.seat == .left { leftTab = tab } else { rightTab = tab }
        flat.lean(to: tab.seat)
    }

    /// Puts something to read on the left screen.
    func read(_ document: String) {
        openDocument = document
        flat.lean(to: .left)
    }

    /// The most useful things to do now. The tutorial has a tutor for that.
    var errands: [Errand] { course == nil ? game.errands : [] }

    func run(_ errand: Errand) {
        switch errand {
        case .read:
            openDocument = state.library.last { !state.read.contains($0) } ?? openDocument
            open(.files)
        case .choose, .fetch: open(.jobs)
        case .pack(let payload):
            wished = payload
            open(.bench)
        case .build, .replace: open(.bench)
        case .buy: open(.shop)
        case .goIn: jackIn()
        }
    }

    /// What the workbench should have ready.
    var wished: Payload?

    /// The lamp goes out, and somebody else's morning begins.
    func sleep() {
        guard !isPlayingOut else { return }
        Task {
            if !scene.reducesMotion, options.demo == nil {
                flat.lean(to: .middle)
                flat.turnLamp(false)
                try? await Task.sleep(for: .seconds(1.3))
            }
            await carryOut(.sleep)
            flat.turnLamp(true)
        }
    }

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
        // The recording has the usual keys in it. Where yours are others, the card is enough.
        sound.voice.read(course.spoken(in: game, controls.hints))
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
    func waitForNews(isTyped: Bool = false) {
        guard !isWaitingOn, !isPlayingOut else { isWaitingOn = false; return }
        isWaitingOn = true
        if !isTyped { say("wait on", Theme.dim, isCommand: true) }
        Task {
            for _ in 0..<12 where isWaitingOn {
                // One command for all of it is enough.
                let events = await carryOut(.wait, isTyped: true)
                if events.isEmpty || shownPhase != .run || isInDanger || events.contains(where: { $0.interruptsWaiting }) { break }
            }
            isWaitingOn = false
        }
    }

    /// Whether ICE could be here within two ticks.
    private var isInDanger: Bool {
        guard let run = state.run else { return false }
        return run.ice.contains { ice in
            guard ice.isAwake, scenario.hops(from: ice.position, to: run.position) <= 1 else { return false }
            // Nobody waits to find out what that was.
            if game.sense(ice) < .seen { return true }
            return !game.has(.foresight) || game.nextStep(of: ice) == run.position
        }
    }

    /// `isTyped` if it is on the screen already.
    @discardableResult
    private func carryOut(_ action: Action, isTyped: Bool = false) async -> [HackerZCore.Event] {
        guard !isPlayingOut else { return [] }
        let before = game, words = isTyped ? nil : Shell.command(for: action, in: before)
        let events = game.apply(action)
        if case .refused(let reason)? = events.first {
            objection = reason
            sound.play(events[0])
            if isTyped { say(reason, Theme.amber) }
            return []
        }
        objection = nil
        // Everything has a command, and this is how one gets to know them.
        if let words { say(words, Theme.dim, isCommand: true) }
        store()
        receipt = nil
        if before.state.city.observed != state.city.observed {
            scenario = game.scenario
            refreshRow()
        }
        guard !events.isEmpty else {
            if shownPhase != state.phase { settle() }
            shownCredits = state.career.credits
            if scenario.id != game.scenario.id {
                scenario = game.scenario
                if shownPhase == .desk { scene.rest(game) }
            }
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
            readings = [:]
            shownTick = 0
            showsFiles = false
            if flat.seat != .middle {
                flat.lean(to: .middle)
                try? await Task.sleep(for: .seconds(0.6 * options.pace))
            }
            // Usually long done.
            await scene.build()
            scene.arrange(game, targets: Set(targets), isAboutToEnter: true)
            shownPhase = .run
            sound.isInside = true
        }
        for event in events {
            narrate(event)
            sound.play(event)
            count(event, before)
            if case .iceMoved(let id, _, _) = event, let ice = state.run?.ice.first(where: { $0.id == id }), game.sense(ice) == .heard {
                sound.playFootsteps(isClose: scenario.hops(from: ice.position, to: state.run!.position) <= 1)
            }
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
        let wasDead = shownPhase == .flatline
        shownPhase = game.state.phase
        scenario = game.scenario
        shownCredits = state.career.credits
        shownTick = state.run?.tick ?? 0
        readings = game.observations
        if let run = game.state.run { shownTrace = run.trace }
        let isInside = shownPhase == .run && !isAtStart
        sound.isInside = isInside
        sound.tension = isInside ? min(1, Double(shownTrace) / 100) : 0
        if isInside { scene.arrange(game, targets: Set(targets)) } else if shownPhase == .desk, !isAtStart {
            scene.rest(game, flying: true)
            if wasDead { flat.wake() }
        } else if showsNetwork { scene.pose() }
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
        case .machineReading(let sample):
            readings[sample.id, default: []].append(sample)
        case .ticked(let tick):
            shownTick = tick
            if before.leavesTrace(tick) { shownTrace += 1 }
        case .noise(let noise, _): shownTrace += noise
        case .caught: shownTrace += before.contactNoise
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
        do { try switchCareer(.fresh) }
        catch { saveProblem = "Career unchanged. \(error.localizedDescription)" }
    }

    enum CareerChoice {
        case fresh, inherit(History), reopen(UUID)
    }

    func shelf() throws -> [SaveFile.Snapshot] { try file?.snapshots() ?? [] }

    func switchCareer(_ choice: CareerChoice) throws {
        guard let file, course == nil, !isPlayingOut else { throw CocoaError(.fileWriteUnknown) }
        let seed = options.seed ?? UInt64.random(in: 1 ... .max)
        var next: Game
        switch choice {
        case .fresh:
            next = Game(main, jobs: jobs + leads, seed: seed)
            next.apply(.play(Self.usualDifficulty))
        case .inherit(let record):
            guard let branch = Game(main, jobs: jobs + leads, seed: .random(in: 1 ... .max), inheriting: record)
            else { throw HistoryFile.Problem.malformed }
            next = branch
            next.apply(.play(Self.usualDifficulty))
        case .reopen(let id):
            next = Game(main, jobs: jobs + leads, state: try file.reopen(id))
        }
        try file.switchCareer(to: next.state)
        typed?.cancel()
        typed = nil
        isWaitingOn = false
        prompt = ""
        history = []
        recalled = nil
        completions = nil
        theories = [:]
        scopeDraft = nil
        wished = nil
        showsFiles = false
        isTyping = false
        showsWorkshop = false
        saveProblem = nil
        leftTab = .files
        rightTab = .bench
        isAtStart = false
        hasGame = true
        game = next
        scenario = next.scenario
        adviser = Adviser(joining: next)
        house = House(joining: next)
        refreshRow()
        receipt = nil
        lines = []
        armed = nil
        objection = nil
        openDocument = nil
        shownTrace = state.run?.trace ?? 0
        flat.lean(to: .middle)
        settle()
    }

    /// What a new game starts with: whatever was chosen last.
    private static var usualDifficulty: Difficulty { UserDefaults.standard.string(forKey: "difficulty").flatMap(Difficulty.init) ?? .normal }

    /// From now on, also in the middle of a run. It belongs to the game, so every save keeps its own.
    func play(_ difficulty: Difficulty) {
        UserDefaults.standard.set(difficulty.rawValue, forKey: "difficulty")
        game.apply(.play(difficulty))
        if hasGame { store() }
    }

    /// Reading is free and works at any time, even while something else is still playing out.
    func markAsRead(_ document: String) {
        guard !state.read.contains(document), !game.apply(.read(document)).contains(where: { if case .refused = $0 { true } else { false } }) else { return }
        store()
        // It may have mentioned a place.
        if shownPhase == .run, !isPlayingOut { scene.chart(game, isNew: true) }
        followCourse()
    }

    /// Whether any house nobody pays for is known by now.
    var hasLeads: Bool { leads.contains(where: game.isOffered) }
    /// What you would say about each of them, as far as you have thought about it. Until then, what you said last.
    private var theories: [String: [String: String]] = [:]
    func theory(_ lead: Scenario) -> [String: String] { theories[lead.id] ?? state.reports.last { $0.job == lead.id }?.words ?? [:] }
    func think(_ blank: String, _ word: String, about lead: Scenario) { theories[lead.id] = theory(lead).merging([blank: word]) { $1 } }

    func tell(_ listener: Inquiry.Listener, about lead: Scenario) {
        isWaitingOn = false
        Task {
            if scenario.id != lead.id { await carryOut(.choose(lead.id)) }
            await carryOut(.tell(listener.id, theory(lead)))
        }
    }

    /// How far you have got in there.
    func progress(of lead: Scenario) -> String {
        let drawn = lead.nodes.count { game.insight($0.id, in: lead) == .surveyed }, open = game.looseEnds(in: lead).count
        if let day = solved(lead) { return "\(lead.target). You found out on day \(day)." }
        return "\(lead.target). " + (drawn == 0 ? "You have never been there, and nobody has a map." : "\(drawn) \(drawn == 1 ? "place" : "places") on your map, \(open) loose \(open == 1 ? "end" : "ends").")
    }

    /// The day on which you told somebody the truth. Nobody can know that before the next morning.
    func solved(_ lead: Scenario) -> Int? { state.career.done[lead.id].flatMap { $0 < state.day ? $0 : nil } }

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
            objection = "Already running.\n" + controls.hints.fill("{stopLast} stops the last one you started.")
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

    /// To the place that lies there on the screen, from the last one or from where you are.
    func moveFocus(_ direction: Direction) {
        guard let window = scene.window, let from = focus ?? state.run?.position else { return }
        func spot(_ node: NodeID) -> CGRect? { scene.view.project(scene.position(node), in: window).map { CGRect(x: $0.x - 20, y: $0.y - 14, width: 40, height: 28) } }
        let places = targets.filter { $0 != from }.compactMap { node in spot(node).map { (node: node, frame: $0) } }
        guard let start = spot(from), let index = Focus.next(from: start, direction, among: places.map(\.frame)) else { return }
        focus = places[index].node
    }

    /// Goes through the programs that are not running, round and round.
    private func armNext(by step: Int) {
        let free = state.deck.map(\.id).filter { id in state.run?.running.contains { $0.id == id } != true }
        guard !free.isEmpty, !isPlayingOut else { return }
        objection = nil
        armed = free[armed.flatMap(free.firstIndex).map { ($0 + step + free.count) % free.count } ?? (step > 0 ? 0 : free.count - 1)]
        // Right here if that makes sense, or where nothing else does.
        let targets = targets, here = state.run?.position
        focus = targets.first { $0 == here } ?? (targets.count == 1 ? targets[0] : nil)
    }

    /// What the mouse is on, also if that is not a name.
    func point(at place: CGPoint) { focus = scene.window.flatMap { scene.pick(place, in: $0, game: game) } }

    /// Does what a command means in here. Returns whether it means anything.
    func obey(_ command: Command) -> Bool {
        guard shownPhase == .run, !isAtStart else { return false }
        switch command {
        case .go: if let focus { choose(focus) } else if !isPlayingOut { proceed() }
        case .putAway: armed = nil; objection = nil
        case .previousPlace: moveFocus(by: -1)
        case .nextPlace: moveFocus(by: 1)
        case .placeLeft: moveFocus(.left)
        case .placeRight: moveFocus(.right)
        case .placeAbove: moveFocus(.up)
        case .placeBelow: moveFocus(.down)
        case .previousProgram: armNext(by: -1)
        case .nextProgram: armNext(by: 1)
        case .waitTick: perform(.wait)
        case .waitOn: waitForNews()
        case .instrument: openWorkshop(.scope)
        case .delay: if let id = game.localMachineIDs.first { perform(.delayPulse(id)) }
        case .stopLast: if let last = state.run?.running.last { perform(.stop(last.id)) }
        case .readHere: perform(.browse)
        case .jackOut: perform(.jackOut)
        case .files: showsFiles.toggle()
        case .recentre: scene.recentre()
        case .clearView: widgets.isCleared.toggle()
        case .type:
            if !widgets.isShown(.log) || widgets.isCleared { widgets.show(.log, true) }
            isTyping = true
        default:
            guard let place = command.program, state.deck.indices.contains(place) else { return false }
            arm(state.deck[place].id)
        }
        return true
    }

    /// Turns the view or comes closer, as far as a mouse would for so many points.
    func look(_ command: Command, by points: Float) {
        guard shownPhase == .run, !isAtStart, !scene.isCrossing else { return }
        switch command {
        case .turnLeft: scene.turn(points, 0)
        case .turnRight: scene.turn(-points, 0)
        case .turnUp: scene.turn(0, -points)
        case .turnDown: scene.turn(0, points)
        case .zoomIn: scene.zoom(exp(-points * 0.004))
        case .zoomOut: scene.zoom(exp(points * 0.004))
        default: break
        }
    }

    // MARK: The terminal

    /// Does what the line in the terminal says.
    func enter() {
        let input = prompt.trimmingCharacters(in: .whitespaces)
        prompt = ""
        (recalled, completions) = (nil, nil)
        guard !input.isEmpty else { return }
        if history.last != input { history.append(input) }
        isWaitingOn = false
        typed = Task { [before = typed] in
            await before?.value
            while isPlayingOut && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(20)) }
            guard !Task.isCancelled else { return }
            await follow(input)
        }
    }

    private func follow(_ input: String) async {
        // The last one may have been the way out.
        guard shownPhase == .run, !isAtStart else { return }
        say(input, Theme.cyan, isCommand: true)
        switch Shell.read(input, in: game) {
        case .show(let answer): for line in answer { say(line.text, line.tone.color) }
        case .files(let paper):
            if let paper { openDocument = paper }
            isTyping = false
            showsFiles = true
        case .clear: lines = []
        case .waitOn: waitForNews(isTyped: true)
        case .act(let actions):
            armed = nil
            for (index, action) in actions.enumerated() {
                let events = await carryOut(action, isTyped: true)
                // Whoever types ahead still wants to know when something comes up.
                if events.isEmpty || shownPhase != .run || index < actions.count - 1 && (isInDanger || events.contains(where: Self.isTrouble)) {
                    if index < actions.count - 1, shownPhase == .run { say("Stopped there.", Theme.amber) }
                    break
                }
            }
            if shownPhase != .run { isTyping = false }
        }
    }

    private static func isTrouble(_ event: HackerZCore.Event) -> Bool {
        switch event {
        case .caught, .lockdown, .iceHeard, .badgeFlagged, .echoReached: true
        default: false
        }
    }

    /// Keys that a line of text has no use for. Returns whether this was one.
    func pressWhileTyping(_ key: Key) -> Bool {
        switch key.name {
        case "up", "down":
            guard !history.isEmpty else { return true }
            let next = (recalled ?? history.count) + (key.name == "up" ? -1 : 1)
            recalled = min(history.count, max(0, next))
            prompt = history.indices.contains(recalled!) ? history[recalled!] : ""
            completions = nil
        case "tab": complete()
        case "escape": isTyping = false
        default: return false
        }
        return true
    }

    /// Finishes the word, or offers the next one that would fit.
    func complete() {
        if let (all, index) = completions, prompt == all[index] {
            completions = (all, (index + 1) % all.count)
        } else {
            let all = Shell.completions(of: prompt, in: game)
            guard !all.isEmpty else { return }
            completions = (all, 0)
        }
        prompt = completions!.all[completions!.index]
    }

    // MARK: Telling the story

    private func say(_ text: String, _ color: Color = Theme.text, isCommand: Bool = false) {
        lines.append(Line(id: (lines.last?.id ?? 0) + 1, text: text, color: color, isCommand: isCommand))
        if lines.count > 60 { lines.removeFirst(lines.count - 60) }
    }

    private func narrate(_ event: HackerZCore.Event) {
        switch event {
        case .machineReading(let reading):
            if reading.isLit || reading.intervention != nil { say(reading.id + " • " + reading.summary, Theme.cyan) }
        case .jackedIn: say("\(Self.label(state.version)) is in. The city goes quiet.", Theme.cyan)
        case .jackedOut(let node, let record): say(record ? "Out through the \(name(node)), with \(scenario.prizeName)." : "Out through the \(name(node)).", Theme.green)
        case .found(let ids): for id in ids { say("Found: \(game.document(id)?.title ?? id)", Theme.green) }
        case .looted(let ids): for loot in scenario.loot where ids.contains(loot.id) { say("Copied: \(loot.name). Worth \(loot.worth.inCredits).", Theme.amber) }
        case .noise(let noise, let node): say("Noise +\(noise) at \(name(node))", noise >= Balance.audibleNoise ? Theme.amber : Theme.dim)
        case .stopped(let program, let node): say("\(program.name) at \(name(node)) stopped before it was done.", Theme.amber)
        case .faded(let program, let node): say("\(program.name) at \(name(node)) has ended.", Theme.dim)
        case .fizzled(let program, let node): say("\(program.name) finds nothing to do at \(name(node)).", Theme.dim)
        case .lockWeakened(let node, let left): say("\(name(node)): lock holds, \(left) to go.", Theme.amber)
        case .unlocked(let node): say("\(name(node)) is open.", Theme.green)
        case .surveyed(let node):
            let ways = scenario.neighbors(of: node).count
            say("\(name(node)) is on the map. \(ways) \(ways == 1 ? "line" : "lines").", Theme.blue)
        case .phraseRejected: say("\"That is not today's phrase.\"", Theme.red)
        case .recordTaken: say("\(prizeAtStart) is yours. Now leave.", Theme.violet)
        case .learned(let part, let level): say("They know \(part.name): \(level.label).", level.color)
        case .badgeFlagged(let id): say("\(scenario.identities.first { $0.id == id }?.name ?? id) is not supposed to be here. Badge flagged.", Theme.red)
        case .iceSlept(let id, let ticks): say("\(iceName(id)) sleeps for \(ticks) ticks.", Theme.green)
        case .iceWoke(let id): say("\(iceName(id)) is back.", Theme.amber)
        case .iceHeard(let id, let node): say("\(iceName(id)) heard that and heads for \(name(node)).", Theme.amber)
        case .caught(let id): say("\(iceName(id)) sees you and reports it. Trace +\(game.contactNoise)", Theme.red)
        case .lockdown: say(scenario.isDark ? "LOCKDOWN. Something is off the leash." : "LOCKDOWN. The \(scenario.ice.first { $0.kind == .black }?.name ?? "ICE") is off the leash.", Theme.red)
        case .exitClosed(let node) where game.insight(node) >= .named: say("\(name(node)) has closed.", Theme.red)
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

extension Shell.Line.Tone {
    fileprivate var color: Color {
        switch self {
        case .plain: Theme.text
        case .dim: Theme.dim
        case .good: Theme.green
        case .warning: Theme.amber
        case .danger: Theme.red
        case .special: Theme.blue
        }
    }
}
