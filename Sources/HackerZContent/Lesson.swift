import HackerZControls
import HackerZCore

/// One thing the tutorial teaches, and how it knows that you have done it.
public struct Lesson: Identifiable, Sendable {
    /// What lights up on the screen.
    public enum Spot: Hashable, Sendable {
        case memories, build, jackIn
        case document(String), part(Part)
        case trace, next, system, knowledge
        case wait, browse, files, phrase, leave
        case program(Payload)
        case node(NodeID)
    }

    public let id: String
    public let title: String
    /// Marrow speaking. May use bold and italics, and names commands instead of keys, as in `{waitOn}`.
    private let words: String
    /// What to do. `nil` if it is enough to read.
    private let work: String?
    public let spots: Set<Spot>
    /// Whether this happens inside the network.
    public let isInside: Bool
    /// The answer, for those who ask for it.
    public let answer: String?
    /// Something to add in some situations.
    private let remark: @Sendable (Game) -> String?
    public let isDone: @Sendable (Game) -> Bool
    /// There is something to read when it is done, so the tutorial does not hurry on by itself.
    public private(set) var pauses = false
    /// Nobody undoes this one inside the network. Who has done it has left everything before it behind.
    public private(set) var isMilestone = false

    // MARK: In words

    /// As Marrow has recorded it: with the keys and the mouse everybody starts with.
    public var text: String { text(Hints()) }
    public var task: String? { task(Hints()) }

    /// As it is on the screen, for whatever you have in your hands.
    public func text(_ hints: Hints) -> String { hints.fill(hints.pad == nil ? words : Self.onPad[id]?.text ?? words) }
    public func task(_ hints: Hints) -> String? { (hints.pad == nil ? work : Self.onPad[id]?.task ?? work).map(hints.fill) }
    public func note(_ game: Game, _ hints: Hints = Hints()) -> String? { remark(game).map(hints.fill) }

    /// First what it is about, then what to do.
    var spoken: [String] { [text] + (task.map { [$0] } ?? []) }
    /// Only what is still true. Marrow knows nothing of a key you have changed, or of a controller.
    func spoken(_ hints: Hints) -> [String] {
        [(text, text(hints)), (task, task(hints))].compactMap { recorded, shown in recorded == shown ? recorded : nil }
    }

    fileprivate func pausing() -> Lesson { var lesson = self; lesson.pauses = true; return lesson }
    fileprivate func milestone() -> Lesson { var lesson = self; lesson.isMilestone = true; return lesson }

    /// Something to do.
    init(_ id: String, _ title: String, _ text: String, task: String?, spots: Set<Spot> = [], isInside: Bool = true, answer: String? = nil,
         note: @escaping @Sendable (Game) -> String? = { _ in nil }, isDone: @escaping @Sendable (Game) -> Bool) {
        self.id = id
        self.title = title
        words = text
        work = task
        self.spots = spots
        self.isInside = isInside
        self.answer = answer
        remark = note
        self.isDone = isDone
    }

    /// Something to read. Never done by itself.
    init(_ id: String, _ title: String, _ text: String, spots: Set<Spot> = [], isInside: Bool = true) {
        self.init(id, title, text, task: nil, spots: spots, isInside: isInside) { _ in false }
    }
}

extension Game {
    fileprivate var position: NodeID? { state.run?.position }
    fileprivate func isOpen(_ node: NodeID) -> Bool { state.run.map { ($0.locks[node] ?? 0) == 0 } ?? false }
    fileprivate func isRunning(_ payload: Payload, at node: NodeID) -> Bool {
        state.run?.running.contains { $0.program.payload == payload && $0.node == node } == true
    }
    /// A Mirror is no use here, there is no badge to go with it.
    fileprivate func hasUsable(_ payload: Payload) -> Bool { state.deck.contains { $0.payload == payload && $0.mask != .mirror } }
    fileprivate var mirrorNote: String? {
        state.deck.contains { $0.mask == .mirror } ? "A Mirror needs the badge of somebody who works there, and nobody does. Choose it in the list and pick another way to hide." : nil
    }

    /// Whether everything is on the disk that the practice job takes.
    public var isPackedForPractice: Bool { [.breaker, .leech, .lull].allSatisfy(hasUsable) }
}

extension Lesson {
    /// The tutorial, from the first mail to the way out.
    public static let practice: [Lesson] = [
        Lesson("welcome", "What this is about",
               "You are Z. People pay you to break into networks, copy one thing and get out again. Let me show you once, from the first mail to the way out. Nothing in here touches your real game.",
               isInside: false),
        Lesson("mail", "Read first",
               "Every job starts in the mail, and many are solved there. What you read out here is what you know in there.",
               task: "Click \"The ferry ledger\" on the left.", spots: [.document("job")], isInside: false) { $0.state.read.contains("job") }.pausing(),
        Lesson("leech", "Something to copy with",
               "Programs are your tools. Each one has three parts: what it does, how it hides, and how it gets there. A **Leech** copies things. Without one you come home with nothing. **Drift** keeps it quiet.",
               task: "Pick Leech, Drift and Direct, then Build.", spots: [.part(.leech), .part(.drift), .part(.direct), .build], isInside: false,
               note: { $0.mirrorNote }) { $0.hasUsable(.leech) },
        Lesson("breaker", "Something for locked doors",
               "A **Breaker** opens locks. The sizes add up: 3 for the Breaker and 1 for Drift, so it takes 4 of your disk, and 4 of your memory while it runs.",
               task: "Pick Breaker, Drift and Direct, then Build.", spots: [.part(.breaker), .part(.drift), .part(.direct), .build], isInside: false,
               note: { $0.mirrorNote }) { $0.hasUsable(.breaker) },
        Lesson("lull", "Something for quiet",
               "A **Lull** puts ICE to sleep and covers up noise. Take it **Bare** this time: nothing hides it, but it lasts longer. And if you ever want other parts, click a program in the list below.",
               task: "Pick Lull, Bare and Direct, then Build.", spots: [.part(.lull), .part(.bare), .part(.direct), .build], isInside: false,
               note: { $0.mirrorNote }) { $0.hasUsable(.lull) },
        Lesson("memories", "What you remember",
               "Five things you still know, and each one helps you. *Eleven floors in the dark* shows you where the ICE goes next. If you die in there, you wake up a day later, and one of these is gone.",
               spots: [.memories], isInside: false),
        Lesson("jackIn", "In you go",
               "One program to copy, one for doors, one for quiet. That is all you need today.",
               task: "Jack in, at the top right.", spots: [.jackIn], isInside: false,
               note: { $0.isPackedForPractice ? nil : "Something is missing. You need a Leech, a Breaker and a Lull." }) { $0.state.phase == .run },

        Lesson("look", "The network",
               "The white ring is you. Blue is open, amber is locked, green is a way out, and red is trouble. {look} to look around, {zoom} to come closer. **{recentre}** puts everything back."),
        Lesson("trace", "Time and trace",
               "Nothing moves until you do, so think as long as you like. Whatever you do takes *ticks*. Time and noise both feed the trace, and at 100% they lock the house. Your first 8 ticks are free, because you still remember the harbour.",
               spots: [.trace]),
        Lesson("wait", "Watch the Conductor",
               "The round ones are sentries. They don't hurt you, they tell on you, and that is 18% trace every time. **Next Ticks** says what is coming: soon the Conductor stands in the Waiting Room, right next to you.",
               task: "Let it come. Press {waitTick} or click Wait, twice.", spots: [.next, .wait]) { game in
            game.state.run?.ice.contains { $0.id == "conductor" && $0.position == "hall" } == true
        },
        Lesson("sleep", "Put it to sleep",
               "Your programs are at the bottom. Most of them reach as far as the node next door. First pick the program, then the place.",
               task: "Click the Lull, then the Waiting Room.", spots: [.program(.lull), .node("hall")],
               note: { $0.state.run?.ice.contains { $0.id == "conductor" && $0.position != "hall" } == true ? "The Conductor has walked on. Wait until it is back in the Waiting Room." : nil }) { game in
            game.state.run?.ice.contains { $0.id == "conductor" && !$0.isAwake && !$0.isReporting } == true
        },
        Lesson("office", "Walk past it",
               "Sleeping ICE sees nothing. Its label counts the ticks until it wakes up.",
               task: "Go to the Waiting Room, then to the Ticket Office.", spots: [.node("hall"), .node("office")]) { $0.position == "office" },
        Lesson("browse", "Look around",
               "A small page next to a name means there are files. Going through them takes two ticks and makes a little noise.",
               task: "Press {readHere} or click Read Files.", spots: [.browse]) { Set($0.state.library).isSuperset(of: ["note", "timetable"]) }.milestone(),
        Lesson("read", "People are softer than locks",
               "Reading costs no time at all, so read both. The safe is going to ask you about them. **{files}** opens your files again whenever you need them.",
               task: "Read both papers, then go back to work.", spots: [.files, .document("note"), .document("timetable")]) {
            $0.state.read.isSuperset(of: ["note", "timetable"])
        }.pausing(),
        Lesson("underpass", "Move on",
               "The Conductor does not sleep forever, so go now. Should it be awake already, watch Next Ticks and pick your moment.",
               task: "Go back to the Waiting Room, then on to the Underpass.", spots: [.node("hall"), .node("underpass")]) { $0.position == "underpass" },
        Lesson("black", "The other kind",
               "The tall one in the Boiler Room is black ICE. It tells nobody anything. It kills you. This one stays where it is, unless the trace reaches 100%. Then it comes and finds you.",
               spots: [.node("boiler")]),
        Lesson("break", "Open the door",
               "The Engine Room is locked. A Breaker takes a while, but it works on its own while you do other things. Just don't walk too far away.",
               task: "Click the Breaker, then the Engine Room.", spots: [.program(.breaker), .node("engine")]) {
            $0.isRunning(.breaker, at: "engine") || $0.isOpen("engine")
        },
        Lesson("cover", "Two at once",
               "A lock makes noise when it breaks. A Lull on the same door covers that up. The Breaker takes 4 memory and the Lull 2, and you have 6. More does not fit at the same time.",
               task: "Click the Lull, then the Engine Room.", spots: [.program(.lull), .node("engine")],
               note: { game in
                   if game.isRunning(.lull, at: "hall") { return "Your Lull is still busy in the Waiting Room. Press {waitTick} until it is done." }
                   let free = game.state.hardware.memory - game.memoryUsed
                   let fits = game.state.deck.contains { $0.payload == .lull && $0.footprint <= free }
                   return fits ? nil : "Yours does not fit next to the Breaker. Then we do without: press {waitOn} and wait for the door."
               }) { $0.isRunning(.lull, at: "engine") || $0.isOpen("engine") },
        Lesson("system", "Let it work",
               "This is your machine: one processor core, no graphics chip, 6 memory. Everything that runs shares the core. The number is how many ticks are left.",
               task: "Press {waitOn} or click Wait On. It waits until something happens.", spots: [.system, .wait]) { $0.isOpen("engine") }.milestone(),
        Lesson("learn", "They learn",
               "The ICE has watched you, and it remembers *parts*. What you use often gets louder, and in the end it stops working. So change your tricks, or sleep for a night. They forget a little.",
               spots: [.knowledge]),
        Lesson("engine", "Next door",
               "A door you have opened stays open until you leave.",
               task: "Go to the Engine Room.", spots: [.node("engine")]) { $0.position == "engine" || $0.isOpen("safe") },
        Lesson("phrase", "Just ask",
               "Two heavy locks. Breaking them takes long, and everybody hears it. But the safe also opens to a phrase, and you have read what it is made of: the ferry that still runs, then her pier.",
               task: "Type the phrase on the right and say it.", spots: [.phrase], answer: "MARIGOLD4") { $0.isOpen("safe") }.milestone(),
        Lesson("take", "Take it",
               "A Leech has to be in the same room as the thing it copies. So go in first, then start it, then wait until it is done.",
               task: "Go to The Safe. Click the Leech, then The Safe. Then wait.", spots: [.node("safe"), .program(.leech), .wait]) { $0.state.run?.hasRecord == true }.milestone(),
        Lesson("leave", "Get out",
               "It is worth nothing until you are outside. The arrows mark a door that only opens one way, out to the Slipway. Every green node is a way out.",
               task: "Go to the Slipway and press {jackOut}, or click Jack Out.", spots: [.node("slip"), .leave]) { $0.state.phase == .verdict },
    ]

    /// What is different without a mouse. Nobody reads these out.
    private static let onPad: [String: (text: String?, task: String?)] = [
        "mail": (nil, "Lean to the left with {leanLeft}, and press {press} on \"The ferry ledger\"."),
        "leech": (nil, "Lean to the right with {leanRight}. Pick Leech, Drift and Direct, then Build."),
        "lull": ("A **Lull** puts ICE to sleep and covers up noise. Take it **Bare** this time: nothing hides it, but it lasts longer. And if you ever want other parts, choose a program in the list below.", nil),
        "jackIn": (nil, "Jack in with {jackIn}."),
        "look": ("The white ring is you. Blue is open, amber is locked, green is a way out, and red is trouble. {look} looks around, {zoomIn} and {zoomOut} come closer and step back. **{recentre}** puts everything back.", nil),
        "wait": (nil, "Let it come. Press {waitTick}, twice."),
        "sleep": (nil, "Pick the Lull with {nextProgram}, the Waiting Room with {places}, then press {go}."),
        "office": (nil, "Pick the Waiting Room with {places} and press {go}. Then the same with the Ticket Office."),
        "browse": (nil, "Press {readHere}."),
        "read": (nil, "Read both papers, then go back to work with {back}."),
        "break": (nil, "Pick the Breaker with {nextProgram}, the Engine Room with {places}, then press {go}."),
        "cover": (nil, "Pick the Lull with {nextProgram}, the Engine Room with {places}, then press {go}."),
        "system": (nil, "Press {waitOn}. It waits until something happens."),
        "phrase": (nil, "Press {panels} for the widgets. Press {press} on the line that asks for the phrase, write it, and say it."),
        "take": (nil, "Go to The Safe. Pick the Leech with {nextProgram}, then The Safe with {go}. Then wait."),
        "leave": (nil, "Go to the Slipway and press {jackOut}."),
    ]

    /// How somebody who listens gets through each lesson. Proves that it works, and drives the demo.
    public static let walkthrough: [String: [Action]] = [
        "mail": [.read("job")],
        "leech": [.build(.leech, .drift, .direct)],
        "breaker": [.build(.breaker, .drift, .direct)],
        "lull": [.build(.lull, .bare, .direct)],
        "jackIn": [.jackIn],
        "wait": [.wait, .wait],
        "sleep": [.use(3, at: "hall")],
        "office": [.move("hall"), .move("office")],
        "browse": [.browse],
        "read": [.read("note"), .read("timetable")],
        "underpass": [.move("hall"), .move("underpass")],
        "break": [.use(2, at: "engine")],
        "cover": [.wait, .use(3, at: "engine")],
        "system": Array(repeating: .wait, count: 6),
        "engine": [.move("engine")],
        "phrase": [.say("Marigold 4")],
        "take": [.move("safe"), .use(1, at: "safe"), .wait, .wait, .wait, .wait],
        "leave": [.move("slip"), .jackOut],
    ]
}
