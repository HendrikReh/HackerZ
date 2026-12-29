import HackerZControls
import HackerZCore

/// How far somebody is in the tutorial. Watches the game and never changes it.
public struct Course: Sendable {
    public let lessons = Lesson.practice
    public private(set) var index = 0
    /// The game as it was at the start of every lesson so far.
    private var starts: [Game]

    public init(_ game: Game) { starts = [game] }

    public var lesson: Lesson { lessons[index] }

    /// Whether the task is done, and only the reader holds things up.
    public func isDone(_ game: Game) -> Bool { lesson.task != nil && lesson.isDone(game) }

    /// Whether it takes a click to go on.
    public func canContinue(_ game: Game) -> Bool {
        index < lessons.count - 1 && trouble(in: game) == nil && (lesson.task == nil || lesson.pauses && isDone(game))
    }

    /// Goes on as far as the game allows. Call it after everything that happens.
    public mutating func follow(_ game: Game, isReading: Bool) {
        while index < lessons.count - 1, isBehind(game, isReading) { advance(game) }
    }

    private func isBehind(_ game: Game, _ isReading: Bool) -> Bool {
        if !lesson.isInside { if game.state.phase == .run { return true } } else if game.state.phase != .run { return false }
        guard lesson.task != nil else { return false }
        return isDone(game) && !(lesson.pauses && isReading) || lessons[(index + 1)...].contains { $0.isMilestone && $0.isDone(game) }
    }

    /// The player has read enough.
    public mutating func proceed(_ game: Game) {
        guard canContinue(game) else { return }
        advance(game)
        follow(game, isReading: false)
    }

    private mutating func advance(_ game: Game) {
        index += 1
        starts.append(game)
    }

    /// Back to the start of this lesson, or of the one before if nothing has happened since. Returns the game to go on with.
    public mutating func stepBack(from game: Game) -> Game {
        if index > 0, game.state == starts[index].state {
            index -= 1
            starts.removeLast()
        }
        return starts[index]
    }

    /// What Marrow says when it has gone wrong. Stepping back is the way out.
    public func trouble(in game: Game) -> String? {
        switch game.state.phase {
        case .flatline: Self.died
        case .desk where lesson.isInside: Self.leftEarly
        case .run where game.state.run?.isLockedDown == true: Self.lockdown
        default: nil
        }
    }

    private static let died = "That was the Stoker. Outside of practice you would wake up a day later now, as the next copy, with one memory less. Here we just take a step back."
    private static let leftEarly = "You are outside again, but the ledger is still in there. Leaving early is no shame, and on some days it is the best move you have. Take a step back and we go on."
    private static let lockdown = "The trace is at 100%. That is a **lockdown**: the exits close one after the other, and the Stoker comes looking for you. You can run for a way out, or take a step back."
    /// When you are out with the ledger. One paragraph each.
    public static let farewell = ["That was all of it. The rest is doing it where they mean it.", "Keep the ledger if you like. Somebody ought to."]

    // MARK: Out loud

    /// What Marrow reads out right now. All of it is on the screen too, word for word.
    public func spoken(in game: Game, _ hints: Hints = Hints()) -> [String] {
        if game.state.phase == .verdict { return Self.farewell }
        return trouble(in: game).map { [$0] } ?? lesson.spoken(hints)
    }

    /// Everything Marrow ever reads out. voices/make_voices.py records it.
    public static var script: [String] { Lesson.practice.flatMap(\.spoken) + [died, leftEarly, lockdown] + farewell }
}
