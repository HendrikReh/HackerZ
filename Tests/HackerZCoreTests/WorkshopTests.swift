import Foundation
import Testing
@testable import HackerZCore

@Suite struct WorkshopTests {
    let machine = #""machines":[{"id":"dial","node":"door","a":{"period":2,"offset":0},"b":{"period":3,"offset":0}}],"#

    @Test func aComponentHasExactlyTheSameCostAndOutput() throws {
        let c = Circuit([.init(.differ), .init(.except, 0, 2)])
        #expect(Circuit(source: c.source) == c)
        for text in ["eyes 1 0\nboth 2 0\nrecord", "eyes 3 0\nboth 1 0\nrecord", "eyes 1 4\nrecord",
                     "eyes 1 0\nboth -1 0\nrecord", "eyes 1 0\nloop 0 1\nrecord", String(repeating: "a", count: 300)] {
            #expect(Circuit(source: text) == nil)
        }
        var game = Game(small(more: machine), seed: 1)
        for bad in [Circuit([]), Circuit(Array(repeating: .init(.both), count: 5)), Circuit([.init(.both, 2, 1)])] {
            #expect(game.apply(.workshop(.compile(bad))).refused)
        }
        game.apply(.workshop(.package(c)))
        let packed = try #require(game.state.workshop.component)
        #expect(packed.cost == c.cost)
        #expect(Circuit(source: packed.source) == packed)
        game.apply(.workshop(.compile(packed)))
        game.apply(.jackIn)
        game.apply(.use(1, at: "door"))
        game.wait(for: 6)
        for sample in try #require(game.observations["dial"]) {
            #expect(c.trace(sample) == packed.trace(sample))
            if sample.tick >= c.work { #expect(sample.output == sample.isLit) }
            else { #expect(sample.output == nil) }
        }
    }

    @Test func sharesCPUAndMemoryAndOnlySeesInsideRange() throws {
        var game = Game(small(more: machine), seed: 1)
        game.apply(.build(.breaker, .bare, .direct))
        game.apply(.workshop(.compile(Circuit())))
        game.apply(.build(.lull, .bare, .delayed))
        game.apply(.jackIn)
        game.apply(.use(2, at: "door"))
        game.apply(.move("hall"))
        #expect(game.observations["dial"]?.last?.output == false)
        game.apply(.use(1, at: "safe"))
        #expect(game.memoryUsed == 6)
        #expect(game.apply(.use(3, at: "hall")).refused)
        #expect(game.ticksLeft[1] == 13)
        game.apply(.move("side"))
        #expect(game.memoryUsed == 0)
        #expect(game.observations["dial"]?.last?.tick == 3)
        game.apply(.move("hall"))
        game.apply(.move("door"))
        #expect(game.observations["dial"]?.map(\.tick) == [1,2,3,6])
        game.apply(.use(2, at: "door"))
        game.apply(.stop(2))
        #expect(game.memoryUsed == 0)
        game.apply(.use(3, at: "door"))
        game.apply(.use(2, at: "door"))
        #expect(game.ticksLeft[2] == 1)
    }

    @Test func twoWorkersShareTheCore() {
        let scenario = small(more: machine)
        var upgraded = inside(scenario, [(.breaker, .bare, .direct)]).state
        upgraded.hardware.memory = 8
        var game = Game(scenario, state: upgraded)
        game.apply(.workshop(.compile(Circuit([.init(.both)], reach: 2))))
        game.apply(.use(2, at: "door"))
        game.apply(.move("hall"))
        game.apply(.use(1, at: "safe"))
        #expect(game.memoryUsed == 7)
        #expect(game.ticksLeft[2] == 1)
        #expect(game.ticksLeft[1] == 14)
        game.apply(.wait)
        #expect(game.observations["dial"]?.last?.output == false)
        #expect(game.ticksLeft[1] == 13)
    }

    @Test func activeProgramsAndEchoesKeepTheirOwnDesign() throws {
        let scenario = small(ice: black, more: machine)
        var game = Game(scenario, seed: 1)
        let old = Circuit(), new = Circuit([.init(.either)])
        game.apply(.workshop(.save(old)))
        game.apply(.workshop(.compile(old)))
        game.apply(.jackIn)
        game.apply(.use(1, at: "door"))
        let data = try JSONEncoder().encode(game.state)
        var resumed = Game(scenario, state: try JSONDecoder().decode(GameState.self, from: data))
        #expect(resumed.wait(for: 3) == game.wait(for: 3))
        game.apply(.move("hall"))
        game.apply(.say(scenario.vault.phrase(on: 1)))
        game.apply(.move("safe"))
        game.apply(.forget(nil))
        #expect(game.state.echo?.programs.first?.circuit == old)
        #expect(game.state.workshop.blueprint == old)
        game.apply(.workshop(.save(new)))
        game.apply(.workshop(.compile(new)))
        game.apply(.build(.lull, .bare, .direct))
        game.apply(.jackIn)
        game.apply(.move("hall"))
        game.apply(.say(scenario.vault.phrase(on: game.state.day)))
        game.apply(.use(3, at: "safe"))
        game.apply(.move("safe"))
        #expect(game.state.echo == nil)
        #expect(game.state.deck.compactMap(\.circuit) == [new, old])
    }

    @Test func stationHasFiniteChargeAndHistory() throws {
        let job = errand(more: machine)
        var game = inside(small(), jobs: [job], job: job.id)
        #expect(game.apply(.workshop(.plant)).refused)
        game.apply(.workshop(.compile(Circuit())))
        game.apply(.use(1, at: "door"))
        game.apply(.wait)
        game.apply(.workshop(.plant))
        #expect(game.memoryUsed == 0)
        game.apply(.jackOut)
        game.apply(.choose(nil))
        for _ in 0..<4 { game.apply(.sleep) }
        let first = try #require(game.state.workshop.station)
        #expect(first.records.map(\.day) == [1,2,3])
        #expect(first.charge == 0)
        for _ in 0..<5 {
            game.apply(.workshop(.recharge))
            for _ in 0..<3 { game.apply(.sleep) }
        }
        let data = try JSONEncoder().encode(game.state)
        let station = try #require(JSONDecoder().decode(GameState.self, from: data).workshop.station)
        #expect(station.records.count == 12)
        #expect(station.records.allSatisfy { $0.sample.output == $0.sample.isLit })
        game.apply(.workshop(.recall))
        #expect(game.state.workshop.station == nil)
    }

    @Test func oldSaveAndPractice() throws {
        let game = Game(small(), seed: 1)
        let data = try JSONEncoder().encode(game.state)
        var root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        root.removeValue(forKey: "workshop")
        let old = try JSONSerialization.data(withJSONObject: root)
        #expect(try JSONDecoder().decode(GameState.self, from: old) == game.state)
        var practice = Game(small(more: #""practice":true,"#), seed: 1)
        #expect(practice.apply(.workshop(.repair("Pip", .balance))).refused)
        #expect(practice.apply(.workshop(.compile(Circuit()))).refused)
        #expect(practice.state.workshop == Workshop())
    }
}
