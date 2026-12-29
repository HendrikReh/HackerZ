/// Everything that is saved. The scenario itself is not part of it.
public struct GameState: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        /// At home: read, build, plan.
        case desk
        /// Inside the network.
        case run
        /// Dead. A memory has to go before the next copy wakes up.
        case flatline
        /// Out with the record. Someone gets it.
        case verdict
        case epilogue
    }

    public internal(set) var phase = Phase.desk
    public internal(set) var nursery = Nursery()
    public internal(set) var archive = Archive()
    public internal(set) var city = FerryRow()
    public internal(set) var workshop = Workshop()
    public internal(set) var day = 1
    /// Z.01, Z.02 and so on.
    public internal(set) var version = 1
    public internal(set) var difficulty = Difficulty.normal
    public internal(set) var hardware = Hardware()
    /// Money, name and everything else that outlives you.
    public internal(set) var career = Career()
    /// Where the next run goes, or where you are. `nil` is the main contract.
    public internal(set) var job: String?
    /// What is on the disk.
    public internal(set) var deck: [Program] = []
    /// The staff badge that Mirror programs use.
    public internal(set) var badge: String?
    /// Badges the clinic has flagged today.
    public internal(set) var flagged: Set<String> = []
    /// Texts found so far, oldest first.
    public internal(set) var library: [String] = []
    public internal(set) var read: Set<String> = []
    public internal(set) var memories: [String]
    /// What the ICE has seen, per part. Outlives you, and gets around: every network in the city learns from the others.
    public internal(set) var seen: [Part: Int] = [:]
    /// Your last body, if nobody has reached it yet.
    public internal(set) var echo: Echo?
    public internal(set) var relicsTaken: Set<String> = []
    /// Your own maps of networks that nobody has shown you.
    public internal(set) var chart = Chart()
    /// Recordings brought home, by job and then by machine.
    public internal(set) var machineEvidence: [String: [String: MachineEvidence]] = [:]
    /// What you have told people, oldest first.
    public internal(set) var reports: [Report] = []
    public internal(set) var run: Run?
    public internal(set) var ending: String?
    /// How you got out with the record. Missing in saves from before this was kept.
    public internal(set) var escape: Escape?
    public internal(set) var runs = 0
    var nextProgram = 1
    var random: SplitMix64

    public func familiarity(_ part: Part) -> Familiarity { Familiarity(uses: seen[part] ?? 0) }
    public func familiarity(_ program: Program) -> Familiarity { program.parts.map(familiarity).max() ?? .unknown }
}

/// What a dead copy leaves at the place where it died.
public struct Echo: Codable, Equatable, Sendable {
    public let node: NodeID
    public let version: Int
    public let memory: String?
    public let programs: [Program]
    /// The job it died on. `nil` is the main contract.
    public let job: String?
    /// What it was carrying.
    public let haul: Haul
}

/// The end of the run that brought the record home.
public struct Escape: Codable, Equatable, Sendable {
    public let exit: NodeID
    public let ticks: Int
    public let trace: Int
}

public struct Run: Codable, Equatable, Sendable {
    public internal(set) var position: NodeID
    public internal(set) var tick = 0
    public internal(set) var trace = 0
    /// Remaining strength of every lock that is still closed.
    public internal(set) var locks: [NodeID: Int]
    public internal(set) var ice: [Ice]
    /// What is in memory right now, in the order it was started.
    public internal(set) var running: [Running] = []
    public internal(set) var rivalName: String?
    public internal(set) var rivalNode: NodeID?
    var metRivalFlag: Bool?
    var metRival: Bool {
        get { metRivalFlag == true }
        set { metRivalFlag = newValue }
    }
    var machineLogs: [String: MachineLog] = [:]
    public internal(set) var lockdownAt: Int?
    public internal(set) var closedExits: Set<NodeID> = []
    public internal(set) var visited: Set<NodeID>
    public internal(set) var hasRecord = false
    public internal(set) var haul = Haul()

    public var isLockedDown: Bool { lockdownAt != nil }
    /// Nobody will ever know who it was.
    public var isClean: Bool { !haul.wasSeen && !isLockedDown }
}

public struct Ice: Codable, Hashable, Identifiable, Sendable {
    public enum Mode: Codable, Hashable, Sendable {
        case patrol
        /// Heard something and is on its way to look.
        case investigate(NodeID)
        case search(ticksLeft: Int)
        case hunt
    }

    public let id: String
    public let kind: Scenario.IceKind
    public internal(set) var position: NodeID
    public internal(set) var loopIndex: Int
    public internal(set) var mode = Mode.patrol
    /// Asleep, or busy reporting you.
    public internal(set) var idleTicks = 0
    public internal(set) var isReporting = false
    /// Counts up to its pace, then it moves.
    var stride = 0

    public var isAwake: Bool { idleTicks == 0 }
}

public enum Action: Codable, Equatable, Sendable {
    // At the desk
    case archive(ArchiveAction)
    case agent(AgentAction)
    case city(CityAction)
    case workshop(WorkshopAction)
    case read(String)
    case build(Payload, Mask, Delivery)
    /// Gives a finished program other parts. It keeps its place in the deck.
    case rebuild(Int, Payload, Mask, Delivery)
    case scrap(Int)
    case wear(String?)
    /// Which job the next run is about. `nil` is the main contract.
    case choose(String?)
    case buy(Ware)
    /// Tells somebody what you think has happened: a word for every gap in the statement.
    case tell(String, [String: String])
    case sleep
    case jackIn
    /// Another difficulty, from now on. Possible at any time, and takes none.
    case play(Difficulty)
    // Inside
    case move(NodeID)
    case wait
    /// Delay just the next pulse on channel B of a local machine.
    case delayPulse(String)
    case browse
    /// Starts a program. It works while you do other things.
    case use(Int, at: NodeID)
    /// Takes a running program out of memory.
    case stop(Int)
    case say(String)
    case jackOut
    // Afterwards
    case forget(String?)
    case deliver(String)
}

/// What was visible on one tick, including a tick with neither pulse.
public struct MachineReading: Codable, Equatable, Sendable {
    public enum Intervention: String, Codable, Sendable { case held, released }

    public let id: String
    public let tick: Int
    public let a: Bool
    public let b: Bool
    public internal(set) var intervention: Intervention?
    public internal(set) var output: Bool?
    public var isLit: Bool { a && b }
}

/// What happened, in order. The app animates and narrates these.
public enum Event: Equatable, Sendable {
    case refused(String)
    case found([String])
    case dayPassed(Int)
    case jackedIn(NodeID)
    case jackedOut(NodeID, withRecord: Bool)
    case moved(from: NodeID, to: NodeID)
    case ticked(Int)
    case machineReading(MachineReading)
    case noise(Int, at: NodeID)
    case started(Program, at: NodeID)
    /// It has a result: a lock gives way, a copy is complete, ICE falls asleep.
    case fired(Program, at: NodeID)
    /// There was nothing left to do for it.
    case fizzled(Program, at: NodeID)
    /// It was stopped before it was done.
    case stopped(Program, at: NodeID)
    /// A Lull is over.
    case faded(Program, at: NodeID)
    case lockWeakened(NodeID, left: Int)
    case unlocked(NodeID)
    /// Now you know what this place is and where its lines go.
    case surveyed(NodeID)
    /// Somebody has heard your story. What it was worth turns out the next morning.
    case told(String)
    case phraseRejected
    case recordTaken
    /// Something that sells was copied.
    case looted([String])
    /// You are out, and now it is yours.
    case paid(Payday)
    case bought(Ware)
    case learned(Part, Familiarity)
    case badgeFlagged(String)
    case iceMoved(String, from: NodeID, to: NodeID)
    case iceSlept(String, ticks: Int)
    case iceWoke(String)
    case iceHeard(String, at: NodeID)
    case caught(by: String)
    case lockdown
    case exitClosed(NodeID)
    case flatlined(by: String, at: NodeID)
    case echoReached(version: Int, memory: String?)
    case echoLost(memory: String?)
    case relicFound(String)
    case rebooted(version: Int, lost: String?)
    case ended(String)
}
