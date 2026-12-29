import Testing
@testable import HackerZContent
import HackerZControls
import HackerZCore

@Suite struct Practice {
    let scenario: Scenario
    let lessons = Lesson.practice

    init() throws { scenario = try Contract.practice(memories: Contract.record026().memories) }

    /// Plays the way the lessons say, and returns the game as it was at the start of each lesson.
    private func play(seed: UInt64) -> (starts: [Game], end: Game, events: [Event]) {
        var game = Game(scenario, seed: seed), starts: [Game] = [], events: [Event] = []
        for lesson in lessons {
            starts.append(game)
            #expect(!lesson.isDone(game), "\(lesson.id) is done before it begins")
            #expect(lesson.isInside == (game.state.phase == .run), "\(lesson.id) is in the wrong place")
            for action in Lesson.walkthrough[lesson.id] ?? [] where !lesson.isDone(game) { events += game.apply(action) }
            #expect(lesson.isDone(game) == (lesson.task != nil), "\(lesson.id) does not end as it should")
        }
        return (starts, game, events)
    }

    @Test(arguments: [1, 2, 3, 99] as [UInt64]) func everyLessonCanBeFollowed(seed: UInt64) throws {
        let (_, end, events) = play(seed: seed)
        #expect(end.state.phase == .verdict && end.state.version == 1 && end.state.day == 1)
        #expect(!events.contains { if case .refused = $0 { true } else { false } })
        #expect(!events.contains { if case .caught = $0 { true } else { false } })
        let escape = try #require(end.state.escape)
        #expect(escape.trace < 60, "\(escape.trace)")
    }

    @Test func theTextsMatchTheGame() {
        #expect(Set(lessons.map(\.id)).count == lessons.count)
        #expect(Set(Lesson.walkthrough.keys).isSubset(of: lessons.map(\.id)))
        for case .node(let node) in lessons.flatMap(\.spots) { #expect(scenario.node(node) != nil, "\(node)") }
        let answer = lessons.compactMap(\.answer)
        #expect(answer.count == 1 && scenario.vault.accepts(answer[0], on: 1))
        // The numbers Marrow mentions.
        #expect(Program(id: 0, .breaker, .drift, .direct).size == 4 && Program(id: 0, .lull, .bare, .direct).size == 2)
        #expect(Hardware().memory == 6 && Hardware().cores == 1 && Hardware().gpu == 0)
        #expect(Balance.sentryContactNoise == 18 && Balance.browseTime == 2 && Balance.lockdownTrace == 100)
        var start = Game(scenario, seed: 1)
        start.apply(.play(.hard))
        #expect(start.state.difficulty == .normal)
        #expect(!(1...8).contains(where: start.leavesTrace) && (9...10).contains(where: start.leavesTrace))
        #expect(scenario.memories.count == 5 && scenario.memories.contains { $0.perk == .foresight && $0.title == "Eleven floors in the dark" })
    }

    /// The same rule as in the real job.
    @Test func thePhraseIsNeverWritten() {
        #expect(!scenario.documents.contains { $0.body.uppercased().contains("MARIGOLD4") })
    }

    /// Whoever strays from the path can still finish, from the start of every lesson.
    @Test func noLessonIsADeadEnd() {
        for start in play(seed: 1).starts where start.state.phase == .run {
            var player = Player(start)
            let isOut = player.reach(at: "safe", saying: "MARIGOLD4") { $0.state.run?.hasRecord == true }
                && player.reach(at: "slip") { $0.state.phase == .verdict }
            #expect(isOut)
        }
    }

    /// Mistakes must not finish a lesson that is about something else.
    @Test func beingSeenIsNotTheSameAsPuttingItToSleep() throws {
        var game = Game(scenario, seed: 1)
        game.apply(.build(.lull, .bare, .direct))
        game.apply(.jackIn)
        game.apply(.wait)
        game.apply(.move("hall"))
        let ice = try #require(game.state.run?.ice.first { $0.id == "conductor" })
        #expect(ice.isReporting && !ice.isAwake)
        #expect(lessons.first { $0.id == "sleep" }?.isDone(game) == false)
    }

    @Test func aMirrorDoesNotCount() {
        var game = Game(scenario, seed: 1)
        game.apply(.build(.leech, .mirror, .direct))
        let lesson = lessons.first { $0.id == "leech" }!
        #expect(!lesson.isDone(game) && lesson.note(game) != nil && !game.isPackedForPractice)
        game.apply(.rebuild(1, .leech, .drift, .direct))
        #expect(lesson.isDone(game) && lesson.note(game) == nil)
    }

    // MARK: Course

    /// Plays by the book, one action at a time, and clicks on whenever nothing else is left to do.
    private func follow(until id: String) -> (course: Course, game: Game) {
        var game = Game(scenario, seed: 1), course = Course(game)
        while course.lesson.id != id {
            let index = course.index
            for action in Lesson.walkthrough[course.lesson.id] ?? [] where course.index == index {
                game.apply(action)
                course.follow(game, isReading: true)
            }
            if course.index == index { course.proceed(game) }
            guard course.index > index else { break }
        }
        return (course, game)
    }

    @Test func theCourseLeadsThroughEveryLesson() {
        let (course, game) = follow(until: "leave")
        #expect(course.lesson.id == "leave" && course.trouble(in: game) == nil)
    }

    @Test func marrowReadsOutWhatIsOnTheScreen() {
        var (course, game) = follow(until: "leave")
        #expect(course.spoken(in: game) == [course.lesson.text, course.lesson.task])
        for action in Lesson.walkthrough["leave"]! { game.apply(action) }
        #expect(game.state.phase == .verdict && course.spoken(in: game) == Course.farewell)

        (course, game) = follow(until: "look")
        #expect(course.spoken(in: game) == [course.lesson.text])
        game.apply(.jackOut)
        #expect(course.spoken(in: game) == [course.trouble(in: game)])
        #expect(Course.script.contains(course.spoken(in: game)[0]))
    }

    @Test func lessonsNameTheKeysThatAreSet() throws {
        let look = try #require(Lesson.practice.first { $0.id == "look" }), wait = try #require(Lesson.practice.first { $0.id == "wait" })
        #expect(look.text.contains("Drag to look around, scroll to come closer. **C** puts everything back."))
        #expect(wait.task == "Let it come. Press Space or click Wait, twice.")

        var bindings = Bindings.standard
        #expect(bindings.isStandard(.waitTick))
        let isSet = bindings.set(.key(try #require(Key("k"))), for: .waitTick, replacing: .key(try #require(Key("space"))))
        #expect(isSet && wait.task(Hints(bindings)) == "Let it come. Press K or click Wait, twice.")
        #expect(wait.task(Hints(bindings, pad: .playStation)) == "Let it come. Press □, twice.")
        #expect(wait.task(Hints(bindings, pad: .letters)) == "Let it come. Press X, twice.")
    }

    @Test(arguments: [PadKind.playStation, .letters]) func aControllerNeedsNoMouse(kind: PadKind) {
        for lesson in Lesson.practice {
            let words = [lesson.text(Hints(pad: kind)), lesson.task(Hints(pad: kind)) ?? ""].joined(separator: " ")
            for word in ["{", Hints.nothing, "Click", "click", "Drag ", "scroll", "Space"] { #expect(!words.contains(word), "\(lesson.id): \(words)") }
            #expect((lesson.task(Hints(pad: kind)) == nil) == (lesson.task == nil))
        }
    }

    /// The recording cannot know about it.
    @Test func marrowKeepsQuietAboutOtherKeys() {
        var (course, game) = follow(until: "wait")
        #expect(course.spoken(in: game, Hints()) == [course.lesson.text, course.lesson.task])
        #expect(course.spoken(in: game, Hints(pad: .playStation)) == [course.lesson.text])
        (course, game) = follow(until: "look")
        #expect(course.spoken(in: game, Hints(pad: .playStation)).isEmpty)
    }

    @Test func readersAreNotRushed() {
        var (course, game) = follow(until: "read")
        game.apply(.read("note"))
        game.apply(.read("timetable"))
        course.follow(game, isReading: true)
        #expect(course.lesson.id == "read" && course.isDone(game) && course.canContinue(game))
        course.follow(game, isReading: false)
        #expect(course.lesson.id == "underpass")
    }

    @Test func steppingBackUndoesTheLessonAndThenGoesFurtherBack() {
        var (course, game) = follow(until: "break")
        let start = game
        game.apply(.move("hall"))
        #expect(course.stepBack(from: game).state == start.state && course.lesson.id == "break")
        // Nothing has happened since, so this goes one lesson further.
        game = course.stepBack(from: start)
        #expect(course.lesson.id == "black" && game.state == start.state)
        game = course.stepBack(from: game)
        #expect(course.lesson.id == "underpass" && game.state.run?.position == "office")
    }

    @Test func leavingEarlyIsTrouble() {
        var (course, game) = follow(until: "look")
        #expect(course.trouble(in: game) == nil && course.canContinue(game))
        game.apply(.jackOut)
        course.follow(game, isReading: false)
        #expect(course.trouble(in: game) != nil && !course.canContinue(game) && course.lesson.id == "look")
        game = course.stepBack(from: game)
        #expect(game.state.phase == .run && course.trouble(in: game) == nil)
    }

    @Test func lockdownIsTroubleButNotTheEnd() {
        var (course, game) = follow(until: "wait")
        for _ in 0..<(Balance.lockdownTrace * Balance.ticksPerTrace + 20) where game.state.run?.isLockedDown == false { game.apply(.wait) }
        course.follow(game, isReading: false)
        #expect(game.state.run?.isLockedDown == true && course.trouble(in: game) != nil)
        #expect(course.trouble(in: course.stepBack(from: game)) == nil)
    }

    @Test func dyingIsTrouble() {
        var (course, game) = follow(until: "break")
        for action in [Action.move("boiler"), .wait, .wait] where game.state.phase == .run { game.apply(action) }
        course.follow(game, isReading: false)
        #expect(game.state.phase == .flatline && course.trouble(in: game) != nil && course.lesson.id == "break")
        #expect(course.stepBack(from: game).state.run?.position == "underpass")
    }

    /// Who runs ahead skips the tasks that are behind them, but still gets to read what matters.
    @Test func runningAheadIsFine() {
        var (course, game) = follow(until: "wait")
        for action in ["wait", "sleep", "office", "browse", "read", "underpass", "break", "cover", "system", "engine", "phrase"].flatMap({ Lesson.walkthrough[$0]! }) {
            game.apply(action)
        }
        course.follow(game, isReading: false)
        #expect(course.lesson.id == "black")
        course.proceed(game)
        #expect(course.lesson.id == "learn")
        course.proceed(game)
        #expect(course.lesson.id == "take")
    }
}
