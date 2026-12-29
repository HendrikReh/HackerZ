import Foundation
import HackerZContent
@testable import HackerZCore
import Testing

@Suite struct LivingTests {
    private func start() throws -> Game {
        let main = try Contract.record026()
        let jobs = try Contract.jobs(memories: main.memories) + Contract.leads(memories: main.memories)
        return Game(main, jobs: jobs, seed: 1)
    }

    @Test(arguments: [true, false]) func aResponseCanComeBeforeOrAfterRepair(early: Bool) throws {
        var p = Player(try start())
        let repair = Action.workshop(.repair("Bit", .balance))
        if early { p.perform(repair) }
        let first = p.watchMoth(intervene: false)
        try #require(first)
        #expect(p.game.state.workshop.pet?.learned != true)
        let second = p.watchMoth(intervene: true)
        try #require(second)
        if !early { p.perform(repair) }
        let pet = try #require(p.game.state.workshop.pet)
        #expect(pet.learned)
        #expect(p.game.objection(to: repair) != nil)
        #expect(pet.name == "Bit")
        let data = try JSONEncoder().encode(p.game.state)
        #expect(try JSONDecoder().decode(GameState.self, from: data).workshop.pet == pet)
        let again = p.watchMoth(intervene: false)
        #expect(again)
        #expect(p.game.state.workshop.pet == pet)
    }

    @Test func aPaidRunCanCarryAScope() throws {
        var p = Player(try start())
        let pawn = try #require(p.game.world.jobs.first { $0.id == "pawnshop" })
        let won = p.work(on: pawn, scope: Circuit())
        #expect(won)
        #expect(p.game.state.hardware == Hardware())
        #expect(p.game.state.career.credits == 250)
        let recordings = try #require(p.game.state.machineEvidence[pawn.id]?["moth"])
        #expect(recordings.first.readings.contains { $0.output != nil })
    }

    @Test func commandsRoundTripIncludingSeveralSurveyors() throws {
        var game = try start()
        game.apply(.choose("pawnshop"))
        game.apply(.build(.surveyor, .bare, .direct))
        game.apply(.jackIn)
        let actions: [Action] = [.workshop(.compile(Circuit())), .use(2, at: "door"), .wait, .workshop(.plant)]
        for action in actions {
            let cmd = try #require(Shell.command(for: action, in: game))
            #expect(Shell.read(cmd, in: game) == .act([action]))
            #expect(game.objection(to: action) == nil)
            game.apply(action)
        }
        #expect(game.state.workshop.station != nil)
    }

    @Test(arguments: [false, true]) func homeIsSafeAfterManualOrDelegatedDefence(automatic: Bool) throws {
        var p = Player(try start())
        let first = p.watchMoth(intervene: false)
        try #require(first)
        var game = p.game
        let invalid = WorkshopAction.wire(HomeLayout(archive: 2, gate: 2))
        #expect(game.objection(to: .workshop(invalid)) != nil)
        game.apply(.workshop(.wire(HomeLayout())))
        game.apply(.workshop(.save(Circuit())))
        game.apply(.sleep)
        #expect(game.state.workshop.home.archived == 1)
        game.apply(.workshop(.wire(HomeLayout(feed: .direct))))
        let ice = Guardian(eye: .seal, response: .shelter, delegates: automatic)
        #expect(ice.decision(sealed: true) == .shelter)
        #expect(ice.decision(sealed: false) == .refuse)
        game.apply(.workshop(.install(ice)))
        game.apply(.sleep)
        #expect(game.state.workshop.home.archived == 3)
        let data = try JSONEncoder().encode(game.state)
        let restored = try JSONDecoder().decode(GameState.self, from: data)
        #expect(restored == game.state)
        if !automatic {
            #expect(game.state.workshop.home.visit == .knocking)
            game.apply(.workshop(.reply(.ask)))
            #expect(game.state.workshop.home.visit == .talking)
            game.apply(.workshop(.reply(.shelter)))
            game.apply(.sleep)
            #expect(game.state.workshop.home.archived == 3)
        }
        game.apply(.sleep)
        #expect(game.state.workshop.home.visit == (automatic ? .refused : .sheltered))
        #expect(game.state.workshop.home.archived == 5)
        #expect(game.state.workshop.home.mismatches(Circuit()).isEmpty)
        #expect(game.state.workshop.home.mismatches(Circuit([.init(.either)])).count == 3)
        #expect(game.state.workshop.blueprint == Circuit())
    }

    @Test func aSketchIsHearsayAndTheBuyerPaysOnce() throws {
        var p = Player(try start())
        let job = try #require(p.game.world.jobs.first { $0.id == "pawnshop" })
        let paid = p.work(on: job)
        try #require(paid)
        var game = p.game
        let lead = try #require(game.marketLead)
        let price = game.chartPrice
        game.apply(.workshop(.buyChart))
        #expect(game.state.career.credits == 250 - price)
        let node = try #require(game.state.workshop.market.rumour)
        #expect(game.insight(node, in: lead) == .named)
        #expect(game.state.chart.surveyed.isEmpty)
        game.apply(.sleep)
        #expect(game.chartReport?.contains("old report") == true)
        game.apply(.sleep)
        #expect(game.chartReport == nil)
        #expect(game.insight(node, in: lead) == .none)
        #expect(game.objection(to: .workshop(.sellChart)) != nil)
        var s = game.state
        s.chart.surveyed = Set(lead.nodes.prefix(3).map { lead.id + "/" + $0.id })
        game = Game(game.world.main, jobs: game.world.jobs, state: s)
        let bid = game.buyerPrice
        game.apply(.workshop(.sellChart))
        #expect(game.state.career.credits == s.career.credits + bid)
        #expect(game.objection(to: .workshop(.sellChart)) != nil)
        #expect(game.state.chart == s.chart)
    }

    @Test func aPassWorksOnceAndOnlyOnTheRightLock() throws {
        let fresh = try start()
        var state = fresh.state
        state.career.credits = 250
        var game = Game(fresh.world.main, jobs: fresh.world.jobs, state: state)
        game.apply(.workshop(.buyPass))
        game.apply(.choose("pawnshop"))
        game.apply(.jackIn)
        game.apply(.move("counter"))
        game.apply(.move("back"))
        #expect(game.passTargets == ["cellar"])
        #expect(game.objection(to: .workshop(.usePass("safe"))) != nil)
        let cmd = try #require(Shell.command(for: .workshop(.usePass("cellar")), in: game))
        #expect(Shell.read(cmd, in: game) == .act([.workshop(.usePass("cellar"))]))
        let events = game.apply(.workshop(.usePass("cellar")))
        #expect(events.contains(.unlocked("cellar")))
        #expect(game.state.run?.tick == 3)
        #expect(game.passTargets.isEmpty)
        game.apply(.move("cellar"))
        game.apply(.forget(game.state.memories.last))
        try #require(game.state.phase == .desk)
        game.apply(.workshop(.buyPass))
        game.apply(.sleep)
        game.apply(.sleep)
        #expect(game.state.workshop.market.passUntil < game.state.day)
        #expect(game.isOffered(game.world.main))
    }
}
