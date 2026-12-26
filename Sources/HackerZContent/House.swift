import HackerZCore

/// The voice of the network you break into: Meridian, polite like a receptionist.
///
/// It says nothing until something gives you away, so silence means that nobody knows. The places of the small jobs are not on speaking terms with you.
/// From then on it also remarks on what you do. It never says more than the screen shows.
public struct House: Sendable {
    /// What it has something to say about. When there is more than one, the first of these counts.
    enum Moment: Int, CaseIterable, Sendable {
        case death, escape, leaving, lockdown, frontCloses, hatchCloses, record
        /// It notices you for the first time since you died here.
        case acquaintance
        case seen, seenAgain, phrase, badge, halfTrace, highTrace, body, blocked, profiled, noted, noise

        /// After this it knows that somebody is here.
        var givesYouAway: Bool {
            switch self {
            case .acquaintance, .seen, .seenAgain, .phrase, .badge, .halfTrace, .highTrace, .noise, .lockdown: true
            default: false
            }
        }

        var lines: [String] {
            switch self {
            case .noise: ["Did somebody drop something?", "Is somebody there? It is past visiting hours."]
            case .seen: ["Good evening. You are not on my list.", "There you are. May I ask who you are visiting?", "Visiting hours are from two to four."]
            case .seenAgain: ["You are still here.", "Please stop walking about. You are upsetting the staff.", "I have asked you politely."]
            case .acquaintance: ["We have met. You did not survive it.", "You again. You looked much worse last time."]
            case .phrase: ["That is not the phrase. Please do not guess.", "Compliance has sent three reminders about this.", "No. But now I know which door you want."]
            case .badge: ["That badge belongs to somebody else.", "You are not who your badge says you are."]
            case .noted: ["You have done that before.", "I am taking notes."]
            case .profiled: ["That again.", "I know how you do that now."]
            case .blocked: ["That will not work on me again tonight."]
            case .halfTrace: ["I know which floor you are on."]
            case .highTrace: ["I know which room. Please do not run."]
            case .record: ["Please put that back.", "That does not leave the house."]
            case .lockdown: ["I am closing the doors now. Please stay where you are.", "The Mortician will see you now."]
            case .frontCloses: ["The front door is closed."]
            case .hatchCloses: ["And that was the other one."]
            case .body: ["You left something here. We did not like to touch it."]
            case .leaving: ["Thank you for your visit.", "Do come again. Everybody does."]
            case .escape: ["You have something of ours. We will be in touch."]
            case .death: ["There. All quiet again.", "Visiting hours are over.", "You were in good hands."]
            }
        }
    }

    /// Everything it can say, for the recordings.
    public static var script: [String] { Moment.allCases.flatMap(\.lines) }

    /// It knows that you are here.
    private(set) var knows = false
    /// What it has said in this run.
    private var said: Set<String> = []
    private var timesSeen = 0
    /// How many of your deaths it has brought up.
    private var greeted = 0
    private var calledTrace = 0

    public init() {}

    /// Picks up in the middle of a run, as far as one can tell what has happened.
    public init(joining game: Game) {
        guard let run = game.state.run else { return }
        calledTrace = Self.mark(run.trace)
        knows = calledTrace > 0 || !game.state.flagged.isEmpty || run.ice.contains { $0.isReporting || ($0.kind == .sentry && $0.mode != .patrol) }
        if knows { greeted = Self.deaths(game) }
    }

    /// Call it after everything that happens in the real game. At most one line, or it would be a conversation.
    public mutating func react(to events: [Event], in game: Game) -> String? {
        if events.contains(where: { if case .jackedIn = $0 { true } else { false } }) {
            (knows, said, timesSeen, calledTrace) = (false, [], 0, 0)
        }
        let knew = knows
        var moments = events.compactMap { moment($0, game) } + [traceCall(game)].compactMap { $0 }
        knows = knew || moments.contains(where: \.givesYouAway)
        moments.removeAll { !knew && !$0.givesYouAway && $0 != .death }
        // It only wonders about a noise as long as it does not know.
        if knew { moments.removeAll { $0 == .noise } }
        if knows, !knew, Self.deaths(game) > greeted {
            greeted = Self.deaths(game)
            timesSeen = max(timesSeen, 1)
            moments.append(.acquaintance)
        }
        for moment in moments.sorted(by: { $0.rawValue < $1.rawValue }) {
            if let line = pick(moment, game.state.runs) { return line }
        }
        return nil
    }

    /// How often you have died in its house. What happens elsewhere is none of its business.
    private static func deaths(_ game: Game) -> Int { game.state.career.deaths[game.scenario.id] ?? 0 }

    /// Starts with another line every night, and says none twice.
    private mutating func pick(_ moment: Moment, _ runs: Int) -> String? {
        // These only make sense in this order.
        let first = moment == .seenAgain ? 0 : max(0, runs - 1)
        let line = moment.lines.indices.map { moment.lines[(first + $0) % moment.lines.count] }.first { !said.contains($0) }
        if let line { said.insert(line) }
        return line
    }

    private mutating func moment(_ event: Event, _ game: Game) -> Moment? {
        switch event {
        case .flatlined: return .death
        case .jackedOut(_, let withRecord): return withRecord ? .escape : .leaving
        case .lockdown: return .lockdown
        case .exitClosed: return (game.state.run?.closedExits.count ?? 0) > 1 ? .hatchCloses : .frontCloses
        case .recordTaken: return .record
        case .caught:
            timesSeen += 1
            return timesSeen > 1 ? .seenAgain : .seen
        case .phraseRejected: return .phrase
        case .badgeFlagged: return .badge
        case .echoReached: return .body
        case .learned(_, .noted): return .noted
        case .learned(_, .profiled): return .profiled
        case .learned(_, .blocked): return .blocked
        case .iceHeard: return .noise
        default: return nil
        }
    }

    private mutating func traceCall(_ game: Game) -> Moment? {
        guard game.state.phase == .run, let run = game.state.run, !run.isLockedDown, Self.mark(run.trace) > calledTrace else { return nil }
        calledTrace = Self.mark(run.trace)
        return calledTrace == 50 ? .halfTrace : .highTrace
    }

    private static func mark(_ trace: Int) -> Int { trace >= 75 ? 75 : trace >= 50 ? 50 : 0 }
}
