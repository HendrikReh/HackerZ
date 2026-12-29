import Foundation
@testable import HackerZContent
@testable import HackerZCore
import Testing

@Suite struct CityTests {
    let main: Scenario
    let jobs: [Scenario]

    init() throws {
        main = try Contract.record026()
        jobs = try Contract.jobs(memories: main.memories)
    }

    private func start(_ seed: UInt64 = 1) -> Game {
        var game = Game(main, jobs: jobs, seed: seed)
        game.apply(.choose("pawnshop"))
        return game
    }

    private func reloaded(_ game: Game) throws -> Game {
        let data = try JSONEncoder().encode(game.state)
        let state = try JSONDecoder().decode(GameState.self, from: data)
        #expect(state == game.state)
        return Game(main, jobs: jobs, state: state)
    }

    @Test(arguments: [true, false]) func surveyFollowsEvidence(witnessed: Bool) throws {
        for seed in UInt64(1)...3 {
            var game = start(seed)
            let old = game.scenario.node("window")?.position
            game.apply(.jackIn)
            var state = game.state
            state.run?.visited.insert("counter")
            state.run?.haul.wasSeen = witnessed
            game = Game(main, jobs: jobs, state: state)
            game.apply(.jackOut)
            let plan = try #require(game.state.city.changes.last)
            #expect(plan.witnessed == witnessed)
            #expect(game.state.library.contains(plan.id))
            #expect(game.document(plan.id)?.body.contains(plan.headline) == true)
            #expect(game.headlines.contains(plan.headline))
            #expect(game.outdatedPlan)
            #expect(game.scenario.node("window")?.position == old)
            game = try reloaded(game)
            var player = Player(game)
            let success = player.work(on: jobs[0])
            #expect(success)
            #expect(player.game.isDone(jobs[0]))
            game.apply(.jackIn)
            #expect(!game.outdatedPlan)
            #expect(game.scenario.node("window")?.position != old)
            #expect(game.scenario.neighbors(of: "door").contains("window") == !witnessed)
            #expect(game.scenario.neighbors(of: "back").contains("window") == witnessed)
            #expect(game.scenario.problems().isEmpty)
            let same = try reloaded(game)
            #expect(same.scenario.nodes.map(\.position) == game.scenario.nodes.map(\.position))
        }
    }

    @Test(arguments: [true, false]) func rivalUsesAnImmutableCopy(gift: Bool) throws {
        var game = start()
        let design = Circuit([.init(.either)])
        game.apply(.workshop(.save(design)))
        let payment = gift ? 0 : game.licencePrice
        game.apply(.city(.licence(gift: gift)))
        game.apply(.workshop(.save(Circuit())))
        #expect(game.objection(to: .city(.licence(gift: !gift))) != nil)
        #expect(game.state.career.credits == payment)
        game.apply(.city(.commission(.light)))
        game.apply(.jackIn)
        game.apply(.wait)
        game.apply(.wait)
        #expect(game.state.city.lastReading?.contains("light") == true)
        #expect(game.state.city.lastReading?.contains(gift ? "sends" : "Undertow") == true)
        // The copied circuit fires at t2. The real lamp needs both wings at t6.
        for _ in 3...6 { game.apply(.wait) }
        game.apply(.jackOut)
        game = try reloaded(game)
        #expect(game.state.city.meetings == 1)
        #expect(game.state.city.trade?.pattern == design)
        #expect(game.state.city.history.contains { $0.contains("your circuit") })
        #expect(game.state.career.credits == payment + FerryRow.Project.light.fee)
        #expect(game.objection(to: .city(.commission(.light))) != nil)
        #expect(game.objection(to: .city(.licence(gift: false))) != nil)
        var state = game.state
        state.version = 2
        game = Game(main, jobs: jobs, state: state)
        game.apply(.jackIn)
        #expect(game.state.run?.rivalName?.contains("stray copy") == true)
    }

    @Test func oldEpilogueKeepsChoiceAndCannotPayAgain() throws {
        var state = start().state
        state.phase = .verdict
        state.job = nil
        let ending = try #require(main.endings.first { ($0.pays ?? 0) > 0 })
        var game = Game(main, jobs: jobs, state: state)
        game.apply(.deliver(ending.id))
        let data = try JSONEncoder().encode(game.state)
        var raw = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        raw["city"] = nil
        raw["nursery"] = nil
        let old = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: raw))
        game = Game(main, jobs: jobs, state: old)
        game.apply(.city(.resume))
        game.apply(.jackIn)
        #expect(!game.holdsRecord(main.recordNode))
        game.apply(.jackOut)
        game.apply(.city(.commission(.light)))
        game.apply(.choose("pawnshop"))
        game.apply(.city(.review))
        #expect(game.state.phase == .epilogue)
        #expect(game.state.ending == ending.id)
        #expect(game.objection(to: .deliver(ending.id)) != nil)
        game.apply(.city(.resume))
        #expect(game.state.phase == .desk)
        #expect(game.state.job == "pawnshop")
        #expect(game.state.city.closing?.day == old.day)
        #expect(game.state.city.project == .light)
        #expect(game.state.career.credits == ending.pays)
    }

    private func ready(cores: Int = 1) -> Game {
        var state = start().state
        state.hardware.gpu = cores
        var game = Game(main, jobs: jobs, state: state)
        game.apply(.agent(.family(73)))
        game.apply(.agent(.hatch(0)))
        return game
    }

    @Test func designsBranchWithoutChangingLives() throws {
        var a = ready(), b = ready()
        for i in 0..<6 {
            a.apply(.agent(.branch(i)))
            b.apply(.agent(.branch(i)))
        }
        let family = a.state.nursery.designs
        #expect(family == b.state.nursery.designs)
        #expect(family.count == 9)
        for child in family.dropFirst(3) {
            let parent = family[try #require(child.parent)]
            #expect(parent.mark == child.mark)
            #expect(zip(child.calls, parent.calls).filter { $0 != $1 }.count == 1)
        }
        let life = a.state.nursery.individual
        #expect(family[0].evaluate(.dusk).score > family[1].evaluate(.dusk).score)
        #expect(family[0].evaluate(.storm).score < family[1].evaluate(.storm).score)
        #expect(a.objection(to: .agent(.hatch(1))) != nil)
        #expect(a.state.nursery.individual == life)
        #expect(ready(cores: 0).state.nursery.individual == nil)
    }

    @Test func recordingsUseTicksMemoryAndOnlyLocalEvidence() throws {
        var game = ready(cores: 2)
        game.apply(.jackIn)
        game.apply(.wait)
        game.apply(.jackOut)
        game.apply(.jackIn)
        let teach = Action.agent(.teach("pawnshop", "moth", 1, true))
        #expect(game.objection(to: .agent(.teach("pawnshop", "moth", 90, true))) != nil)
        game.apply(teach)
        #expect(game.memoryUsed == 2)
        #expect(game.objection(to: .agent(.watch)) != nil)
        game.apply(.wait)
        game = try reloaded(game)
        #expect(game.state.nursery.remaining == 2)
        #expect(game.state.nursery.individual?.response(to: 0).signal == false)
        game.apply(.wait)
        #expect(game.memoryUsed == 0)
        game.apply(.agent(.watch))
        game.apply(.wait)
        let last = try #require(game.state.nursery.individual?.replay.last)
        #expect(last.pattern == 0 && last.signal)
        #expect(last.reason.contains("D1 t1"))
        game.apply(.jackOut)
        #expect(game.memoryUsed == 0)
        game.apply(.choose(nil))
        game.apply(.jackIn)
        game.apply(.agent(.watch))
        game.apply(.wait)
        #expect(game.state.nursery.individual?.replay.last == last)
    }

    @Test func insufficientMemoryAndExpiredQuotesChangeNothing() {
        var state = ready().state
        state.hardware.memory = 1
        state.day = 3
        var game = Game(main, jobs: jobs, state: state)
        game.apply(.workshop(.save(Circuit())))
        let desk = game.state
        game.apply(.city(.licence(gift: false)))
        #expect(desk == game.state)
        game.apply(.jackIn)
        let field = game.state
        game.apply(.agent(.watch))
        #expect(field == game.state)
        game.apply(.jackOut)
        #expect(game.buyerHere)
    }

    @Test func mentorshipAndRepairKeepOneIdentity() throws {
        var p = Player(ready(cores: 4))
        p.perform(.workshop(.repair("Bit", .spring)))
        let first = p.watchMoth(intervene: false)
        let second = p.watchMoth(intervene: true)
        try #require(first && second)
        var game = p.game
        game.apply(.jackIn)
        game.apply(.agent(.follow))
        game.apply(.wait)
        game.apply(.jackOut)
        game.apply(.agent(.backup))
        game.apply(.workshop(.wire(HomeLayout())))
        let life = try #require(game.state.nursery.individual)
        #expect(life.response(to: 2).source.contains("Bit"))
        game.apply(.agent(.transfer))
        #expect(game.state.nursery.individual?.home == .archive)
        game.apply(.agent(.transfer))
        game.apply(.jackIn)
        game.apply(.agent(.watch))
        var state = game.state
        state.phase = .flatline
        game = Game(main, jobs: jobs, state: state)
        game.apply(.forget(state.memories.first))
        #expect(game.state.nursery.individual?.damaged == true)
        game.apply(.agent(.repair))
        #expect(game.state.nursery.individual?.lessons == life.lessons)
        #expect(game.state.nursery.individual?.name == life.name)
    }

    @Test func leavingAndReturningDoesNotChargeThePlayer() throws {
        var game = ready()
        game.apply(.jackIn)
        game.apply(.agent(.watch))
        for _ in 1...3 { game.apply(.wait) }
        game.apply(.jackOut)
        let nib = try #require(game.state.nursery.individual)
        #expect(nib.innovation != nil)
        #expect(nib.asksToLeave)
        game.apply(.agent(.release))
        game.apply(.sleep)
        game = try reloaded(game)
        #expect(game.state.nursery.individual?.home == .away)
        #expect(game.objection(to: .agent(.transfer)) != nil)
        game.apply(.jackIn)
        #expect(game.objection(to: .agent(.watch)) != nil)
        game.apply(.jackOut)
        #expect(game.state.nursery.individual?.home == .visiting)
        #expect(game.state.city.history.last?.contains("moth at tick 1") == true)
        #expect(game.memoryUsed == 0 && game.state.career.credits == 0)
    }

    @Test func wickHasNoPrivateMapOrLostForecast() throws {
        let dark = try #require(Contract.leads(memories: main.memories).first)
        var state = start().state
        state.day = 20
        state.memories = []
        state.job = dark.id
        var game = Game(main, jobs: [dark], state: state)
        game.apply(.jackIn)
        let reply = Wick.map.answer(in: game)
        for node in dark.nodes where game.insight(node.id) < .named {
            #expect(!reply.contains(node.name))
        }
        #expect(!Wick.danger.answer(in: game).contains("headed"))
        #expect(Shell.read("ask map", in: game) == .show([.init("Wick   " + reply, .special)]))
    }
}
