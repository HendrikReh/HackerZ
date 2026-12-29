import HackerZContent
import HackerZCore
import Testing

@Suite struct MothTests {
    func setup() throws -> Game {
        let main = try Contract.record026()
        return Game(main, jobs: try Contract.jobs(memories: main.memories), seed: 1)
    }

    @Test func paidRouteCanIgnoreTheMothThenComeBack() throws {
        var player = Player(try setup())
        let job = try #require(player.game.world.jobs.first { $0.id == "pawnshop" })
        let paid = player.work(on: job)
        try #require(paid)
        #expect(!player.actions.contains(.delayPulse("moth")))
        #expect(player.game.state.hardware == Hardware())
        #expect(player.game.state.career.credits == 250)
        let watched = player.watchMoth(intervene: false)
        try #require(watched)
        #expect(player.game.state.career.credits == 250)
        #expect(player.game.isDone(job))
    }

    @Test(arguments: [false, true]) func missingTheOldLightIsRecoverable(intervene: Bool) throws {
        var player = Player(try setup())
        let watched = player.watchMoth(intervene: false)
        try #require(watched)
        let returned = player.watchMoth(intervene: intervene)
        try #require(returned)
        let home = try #require(player.game.state.machineEvidence["pawnshop"]?["moth"])
        #expect(home.first.readings.last?.tick == 6)
        #expect(home.latestReturn?.readings.last?.tick == (intervene ? 8 : 10))
        #expect(player.game.state.career.credits == 0)
        #expect(player.game.state.hardware == Hardware())
    }

    @Test func typedAndClickedInterventionsMatch() throws {
        var game = try setup()
        game.apply(.choose("pawnshop"))
        game.apply(.jackIn)
        let command = try #require(Shell.command(for: .delayPulse("moth"), in: game))
        #expect(Shell.completions(of: "delay m", in: game) == [command])
        guard case .act(let actions) = Shell.read(command, in: game) else { Issue.record("No delay"); return }
        var typed = game
        let first = game.apply(.delayPulse("moth"))
        #expect(actions.flatMap { typed.apply($0) } == first)
        #expect(!first.contains { $0.interruptsWaiting })
        game.apply(.wait)
        #expect(game.apply(.wait).contains { $0.interruptsWaiting })
        #expect(game.apply(.wait).contains { $0.interruptsWaiting })
        guard case .show(let lines) = Shell.read("inspect", in: game) else { Issue.record("No timeline"); return }
        #expect(lines.last?.text.contains("released") == true)
        game.apply(.move("counter"))
        #expect(Shell.completions(of: "delay ", in: game).isEmpty)
        #expect(game.inspectMachine("moth") == nil)
    }
}
