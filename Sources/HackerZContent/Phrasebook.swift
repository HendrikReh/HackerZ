import HackerZCore

/// Everything the voice of your deck can say about one contract.
///
/// The voices are generated ahead of time, one recording per phrase. So every phrase has to be in `all`,
/// with all the names and numbers it can contain. The tests hold the adviser to it.
public struct Phrasebook: Sendable {
    let scenario: Scenario

    public init(_ scenario: Scenario) { self.scenario = scenario }

    /// Everything for all of these jobs, each phrase once.
    public static func script(for jobs: [Scenario]) -> [String] {
        var known: Set<String> = []
        return jobs.flatMap { Phrasebook($0).all }.filter { known.insert($0).inserted }
    }

    // MARK: Without names or numbers

    static let badgeBurnt = "That badge is burnt. No more Mirrors tonight."
    static let wrongPhrase = "Wrong phrase, and everybody heard it. The answer is in the files."
    static let echo = "You have your things back. Rest well, whoever that was."
    static let taken = "You have it. Now get out."
    static let traceHalf = "At a hundred they lock the house."
    static let traceHigh = "Know your way out."
    static let traceFull = "One loud thing, and they lock the house."
    static let take = "This is it. Start the Leech, and stay with it."
    static let takeNothing = "This is it, and you have no Leech. Remember the way, and come back with one."
    static let startUnarmed = "You are in, without a Leech. Then we are only looking today."
    static let watching = "I watch them, you watch the doors."
    static let files = "There are files here. They are worth two ticks."
    static let loot = "Something in here is worth money. A Leech would take it along."
    static let noWayOut = "I see no way out from here."
    static let wayOutHere = "The way out is right here."

    private static let fixed = [badgeBurnt, wrongPhrase, echo, taken, traceHalf, traceHigh, traceFull, take, takeNothing, startUnarmed, watching, files, loot, noWayOut, wayOutHere]

    /// What a speaker says to be compared with the others.
    public var sample: [String] { [Self.watching] + (scenario.ice.first { $0.kind == .sentry }.map { [comes($0.id, in: 2, 0)] } ?? []) }

    // MARK: In the dark

    static let startDark = "You are in. Nobody has a map of this place. So we draw one."
    static let survey = "A Surveyor can look into the next room before you do."
    static let footsteps = "Something moves out there. I hear it, but I can't see it."
    static let nextDoor = "Something is right next door. I can't tell what."
    static let stranger = "Something heard that, and it is coming to look."
    static let lockNextDoor = "There is a lock next door. Your Breaker can open it."
    static let unnamedVault = "This door wants a phrase. If you have read enough, just say it."
    static let lockdownInTheDark = "Lockdown. Whatever they keep in here is loose."
    static let huntedClosely = "Something is right behind you. Keep moving."
    static let hunted = "Something is two steps behind you. Keep moving."

    private static let dark = [startDark, survey, footsteps, nextDoor, stranger, lockNextDoor, unnamedVault, lockdownInTheDark, huntedClosely, hunted]

    // MARK: ICE

    func lockdown() -> String {
        scenario.isDark ? Self.lockdownInTheDark : "Lockdown. \(scenario.ice.first { $0.kind == .black }?.name ?? "ICE") is loose."
    }
    func caught(_ ice: String) -> String { "\(name(ice)) has seen you. You have \(ticks(Balance.sentryReportTicks)) to disappear." }
    func heard(_ ice: String, _ node: NodeID) -> String { "\(name(ice)) heard that and heads for \(place(node))." }
    func kills(_ ice: String, in time: Int) -> String {
        "\(name(ice)) gets you in \(ticks(time)). " + (time == 1 ? "Move. Now." : "Move, or put it to sleep.")
    }
    /// There are a few ways to say it, because it is said often.
    func comes(_ ice: String, in time: Int, _ way: Int) -> String {
        switch way % Self.waysToCome {
        case 0: "Careful. \(name(ice)) is here in \(ticks(time))."
        case 1: "\(name(ice)) is coming. \(ticks(time).capitalizedFirst)."
        default: "\(ticks(time).capitalizedFirst), then \(name(ice)) is here."
        }
    }
    private static let waysToCome = 3
    func returns(_ ice: String) -> String { "\(name(ice)) is back in one tick. Don't be here." }
    func hunts(_ ice: String, isClose: Bool) -> String { "\(name(ice)) is \(isClose ? "right" : "two steps") behind you. Keep moving." }
    func unclear(_ ice: String) -> String { "\(name(ice)) is next door. I can't tell where it is going." }
    func deadly(_ ice: String, isKnown: Bool) -> String { "\(name(ice)) is next door. " + (isKnown ? "Stay away from it." : "That one doesn't report you. It kills you.") }

    func learned(_ part: Part, _ level: Familiarity) -> String? {
        let name = part.word.capitalized
        // A Lull is a program, but Planted is only a way to use one.
        let thing = [.breaker, .leech, .lull].contains(part) ? name : "\(name) trick"
        return switch level {
        case .unknown: nil
        case .noted: "They have noticed your \(thing). It is louder now."
        case .profiled: "They know your \(thing) well. Use something else."
        case .blocked: "\(name) is blocked. It won't work again today."
        }
    }

    // MARK: Places

    func isAway(_ exit: NodeID, _ distance: Int) -> String { "\(place(exit)) is \(steps(distance)) away." }
    func hasClosed(_ exit: NodeID) -> String { "\(place(exit)) has closed." }
    func closes(_ exit: NodeID, in time: Int, _ distance: Int) -> String { "\(place(exit)) closes in \(ticks(time)), and it is \(steps(distance)) away. Run." }
    /// How much time may be left when it is said, on top of the steps to get there.
    static let sparedTicks = 1...2
    func startWithEcho(_ node: NodeID) -> String { "You are in. Your last body is still at \(place(node)). So are its programs." }
    func vault() -> String { "\(place(scenario.vault.node)) opens to a phrase. If you have read enough, just say it." }
    func locked(_ door: NodeID) -> String { "\(place(door)) is locked. Your Breaker can open it." }

    // MARK: Numbers

    func start(_ sentries: Int) -> String { "You are in. I count \(count(sentries, "sentry", "sentries")), and something worse." }
    func untilLockdown(_ time: Int) -> String { "\(ticks(time).capitalizedFirst) to lockdown." }
    func trace(_ trace: Int) -> String { "Trace is at \(trace)%." }
    /// The points at which the trace is called out.
    static let marks = [50, 75, 90]
    static let foresight = 1...Balance.foresight
    /// Guards are called out when they are this close.
    static let guardsAhead = 1...2

    // MARK: All of it

    public var all: [String] {
        let nodes = scenario.nodes.map(\.id), ice = scenario.ice
        let sentries = ice.filter { $0.kind == .sentry }.map(\.id), black = ice.filter { $0.kind == .black }.map(\.id)
        let distances = 1..<nodes.count
        var all = Self.fixed.filter { !scenario.isDark || $0 != Self.startUnarmed && $0 != Self.watching } + [vault()]
        if scenario.isDark { all += Self.dark } else {
            all += [lockdown()] + (ice.count { $0.kind == .sentry && $0.fromDay <= 1 }...sentries.count).map(start)
        }
        all += nodes.map(startWithEcho)
        all += (Self.marks[0]..<Balance.lockdownTrace).map(trace) + Self.foresight.map(untilLockdown)
        for id in sentries {
            all += [caught(id)] + nodes.map { heard(id, $0) }
            for time in Self.guardsAhead { all += (0..<Self.waysToCome).map { comes(id, in: time, $0) } }
        }
        // Only the worst of them ever hunts.
        for id in black { all += [hunts(id, isClose: true), hunts(id, isClose: false)] + Self.foresight.map { kills(id, in: $0) } + [deadly(id, isKnown: false), deadly(id, isKnown: true)] }
        for id in sentries + black { all += [returns(id), unclear(id)] }
        for part in Part.allCases where part.canBeLearned { all += [.noted, .profiled, .blocked].compactMap { learned(part, $0) } }
        for exit in scenario.nodes {
            guard let after = exit.exitClosesAfter else { continue }
            all += [hasClosed(exit.id)] + distances.map { isAway(exit.id, $0) }
            for distance in distances { all += Self.sparedTicks.map { $0 + distance }.filter { $0 <= after }.map { closes(exit.id, in: $0, distance) } }
        }
        all += scenario.nodes.filter { $0.lock > 0 }.map { locked($0.id) }
        return all
    }

    // MARK: Words

    private func name(_ ice: String) -> String { scenario.ice.first { $0.id == ice }?.name ?? "ICE" }
    private func place(_ node: NodeID) -> String { scenario.node(node)?.name ?? node }

    private func count(_ number: Int, _ one: String, _ many: String) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen"]
        return (words.indices.contains(number) ? words[number] : "\(number)") + " " + (number == 1 ? one : many)
    }

    private func ticks(_ number: Int) -> String { count(number, "tick", "ticks") }
    private func steps(_ number: Int) -> String { count(number, "step", "steps") }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
