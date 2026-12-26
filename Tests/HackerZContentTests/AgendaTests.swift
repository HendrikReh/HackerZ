import Testing
@testable import HackerZContent
@testable import HackerZCore

/// What the notebook on the desk says is next.
@Suite struct Agenda {
    let main: Scenario, jobs: [Scenario]
    let game: Game

    init() throws {
        main = try Contract.record026()
        jobs = try Contract.jobs(memories: main.memories) + Contract.leads(memories: main.memories)
        game = Game(main, jobs: jobs, seed: 7)
    }

    /// The same game, if things had gone differently.
    private func game(_ game: Game, with change: (inout GameState) -> Void) -> Game {
        var state = game.state
        change(&state)
        return Game(main, jobs: jobs, state: state)
    }

    @Test func aNewGameStartsWithTheMail() {
        var game = game
        #expect(game.errands.first == .read(game.state.library.count))
        for document in game.state.library { game.apply(.read(document)) }
        #expect(game.errands == [.build, .goIn])
    }

    @Test func nobodyGoesInWithoutALeech() {
        var game = game
        for document in game.state.library { game.apply(.read(document)) }
        game.apply(.build(.lull, .drift, .direct))
        #expect(game.errands == [.pack(.leech), .goIn])
        game.apply(.build(.leech, .drift, .direct))
        #expect(game.errands == [.goIn])
        // What the ICE stops at the door is as good as nothing.
        #expect(self.game(game) { $0.seen[.leech] = Balance.blockedAt }.errands.first == .replace(1))
    }

    @Test func theDarkNeedsASurveyor() throws {
        var game = game(game) { $0.day = 40 }
        let lead = try #require(jobs.first { $0.isDark })
        game.apply(.choose(lead.id))
        game.apply(.build(.leech, .drift, .direct))
        #expect(game.errands.contains(.pack(.surveyor)))
        game.apply(.build(.surveyor, .drift, .direct))
        #expect(!game.errands.contains(.pack(.surveyor)))
    }

    @Test func aJobThatIsDoneIsNoPlaceToGo() {
        var game = game
        let job = game.world.jobs[0]
        game.apply(.choose(job.id))
        #expect(!game.errands.contains(.choose))
        #expect(self.game(game) { $0.career.done[job.id] = 1 }.errands.contains(.choose))
    }

    @Test func moneyIsForTheMachine() {
        #expect(!game.errands.contains { if case .buy = $0 { true } else { false } })
        #expect(game(game) { $0.career.credits = 150 }.errands.contains(.buy(.disk)))
    }

    @Test func nothingToDoAtTheDeskWhileYouAreInside() {
        var game = game
        game.apply(.build(.leech, .drift, .direct))
        game.apply(.jackIn)
        #expect(game.errands.isEmpty)
    }
}
