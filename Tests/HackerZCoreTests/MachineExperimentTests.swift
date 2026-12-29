import Foundation
import Testing
@testable import HackerZCore

@Suite struct MachineExperiment {
    private let dial = #"{"id":"dial","node":"door","a":{"period":2,"offset":0},"b":{"period":3,"offset":0}}"#

    private func fixture() -> Scenario {
        small(ice: black, more: #""machines":[\#(dial)],"#)
    }

    @Test func inspectionIsFreeAndTheDelayCostsAnOrdinaryTick() throws {
        var game = inside(fixture())
        game.apply(.wait)
        let before = game.state
        let view = try #require(game.inspectMachine("dial"))
        #expect(view.readings.map(\.tick) == [1])
        #expect(!view.delayPending)
        #expect(view.traceFromTime == 1)
        #expect(view.delayWarning.contains("one tick") && view.delayWarning.contains("ICE"))
        #expect(game.options().contains(.delayPulse("dial")))
        #expect(game.state == before)

        var passive = game
        passive.apply(.wait)
        game.apply(.delayPulse("dial"))
        #expect(game.state.run?.tick == 2)
        #expect(game.state.run?.trace == passive.state.run?.trace)
        #expect(game.state.run?.ice == passive.state.run?.ice)
        #expect(game.inspectMachine("dial")?.delayPending == true)
        #expect(!game.options().contains(.delayPulse("dial")))
    }

    @Test func delayChangesOnlyOnePulseAndCanBeRetried() throws {
        var passive = inside(fixture())
        var active = passive
        passive.wait(for: 12)
        active.wait(for: 5)
        active.apply(.delayPulse("dial"))  // Miss the coincidence at 6.
        active.wait(for: 2)
        active.apply(.delayPulse("dial"))  // Move 9 to 10.
        active.wait(for: 3)
        let normal = try #require(passive.inspectMachine("dial"))
        let changed = try #require(active.inspectMachine("dial"))
        #expect(normal.readings.filter(\.isLit).map(\.tick) == [6, 12])
        #expect(changed.readings.filter(\.isLit).map(\.tick) == [10, 12])
        #expect(changed.readings.filter { $0.intervention == .held }.map(\.tick) == [6, 9])
        #expect(changed.readings.filter { $0.intervention == .released }.map(\.tick) == [7, 10])
        #expect(changed.readings.map(\.a) == normal.readings.map(\.a))
        #expect(!changed.delayPending)
    }

    @Test func refusalsLeaveTheEntireStateAlone() throws {
        var game = Game(fixture(), seed: 1)
        func refuse(_ id: String) throws {
            let before = game.state
            let action = Action.delayPulse(id)
            let reason = try #require(game.objection(to: action))
            #expect(game.apply(action) == [.refused(reason)])
            #expect(game.state == before)
        }
        try refuse("dial")
        game.apply(.jackIn)
        try refuse("absent")
        game.apply(.delayPulse("dial"))
        try refuse("dial")
        game.wait(for: 2)
        try refuse("dial")
        game.apply(.move("hall"))
        try refuse("dial")
    }

    @Test func aDelayRunsOutOfSightWithoutFillingInTheGap() throws {
        var game = inside(fixture())
        game.apply(.delayPulse("dial"))
        game.apply(.move("hall"))
        #expect(game.localMachineIDs.isEmpty)
        #expect(game.inspectMachine("dial") == nil)
        #expect(game.objection(to: .delayPulse("dial")) == game.objection(to: .delayPulse("absent")))
        #expect(game.wait(for: 2) == [.ticked(3), .ticked(4)])
        game.apply(.move("door"))
        game.apply(.wait)
        let view = try #require(game.inspectMachine("dial"))
        #expect(view.readings.map(\.tick) == [1, 5, 6])
        #expect(view.readings.last?.isLit == true)
        #expect(!view.delayPending)
    }

    @Test func aHiddenMachineCannotBeLocatedByGuessingItsID() {
        let hidden = dial.replacingOccurrences(of: "door", with: "side")
        var game = inside(small(more: #""dark":true,"machines":[\#(hidden)],"#))
        let before = game.state
        #expect(game.insight("side") == .none)
        #expect(game.localMachineIDs.isEmpty)
        #expect(game.inspectMachine("dial") == nil)
        #expect(game.apply(.delayPulse("dial")) == game.apply(.delayPulse("unknown")))
        #expect(game.state == before)
        #expect(game.wait(for: 3) == [.ticked(1), .ticked(2), .ticked(3)])
        game.apply(.move("hall"))
        game.apply(.move("side"))
        #expect(game.inspectMachine("dial")?.readings.map(\.tick) == [5])
    }

    @Test func eachMachineKeepsItsOwnRecentSamples() throws {
        let other = dial.replacingOccurrences(of: "dial", with: "second")
        var game = inside(small(more: #""machines":[\#(other),\#(dial)],"#))
        #expect(game.localMachineIDs == ["dial", "second"])
        game.apply(.delayPulse("dial"))
        game.wait(for: 2)
        #expect(game.inspectMachine("dial")?.readings.last?.b == false)
        #expect(game.inspectMachine("second")?.readings.last?.b == true)
        game.wait(for: MachineLog.capacity)
        for id in game.localMachineIDs {
            let view = try #require(game.inspectMachine(id))
            #expect(view.readings.map(\.tick) == Array(4...(MachineLog.capacity + 3)))
            #expect(view.readings.allSatisfy { $0.id == id })
        }
    }

    @Test(arguments: [1, 3])
    func resumeWhileArmedOrHolding(tick: Int) throws {
        let scenario = fixture()
        var game = inside(scenario)
        game.apply(.delayPulse("dial"))
        game.wait(for: tick - 1)
        let encoded = try JSONEncoder().encode(game.state)
        var resumed = Game(scenario, state: try JSONDecoder().decode(GameState.self, from: encoded))
        #expect(resumed.inspectMachine("dial") == game.inspectMachine("dial"))
        #expect(resumed.wait(for: 6) == game.wait(for: 6))
        #expect(resumed.state == game.state)
    }

    @Test func oldSavesStartWithAnEmptyLogAndExitClearsPendingWork() throws {
        let scenario = fixture()
        var game = inside(scenario)
        game.apply(.delayPulse("dial"))
        let data = try JSONEncoder().encode(game.state)
        var root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var run = try #require(root["run"] as? [String: Any])
        run.removeValue(forKey: "machineLogs")
        root["run"] = run
        let oldData = try JSONSerialization.data(withJSONObject: root)
        var restored = Game(scenario, state: try JSONDecoder().decode(GameState.self, from: oldData))
        #expect(restored.inspectMachine("dial")?.readings.isEmpty == true)
        #expect(restored.inspectMachine("dial")?.delayPending == false)
        restored.wait(for: 2)
        #expect(restored.inspectMachine("dial")?.readings.last?.b == true)

        game.apply(.jackOut)
        #expect(game.inspectMachine("dial") == nil)
        game.apply(.jackIn)
        #expect(game.inspectMachine("dial")?.readings.isEmpty == true)
        #expect(game.inspectMachine("dial")?.delayPending == false)
    }

    @Test func noForecastLeaksWhenForesightIsLost() throws {
        let patrol = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall"]}"#
        var scenario = small(ice: patrol + "," + black, more: #""machines":[\#(dial)],"#)
        scenario.memories = [.init(id: "sight", title: "", text: "", perk: .foresight, effect: "")]
        var game = inside(scenario)
        #expect(game.upcoming().contains { if case .iceMoved = $0.event { true } else { false } })
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        game.apply(.move("safe"))
        try #require(game.state.phase == .flatline)
        #expect(game.inspectMachine("dial") == nil)
        game.apply(.forget("sight"))
        game.apply(.jackIn)
        try #require(!game.has(.foresight))
        game.apply(.delayPulse("dial"))
        let before = game.state
        let view = try #require(game.inspectMachine("dial"))
        #expect(view.readings.map(\.tick) == [1])
        #expect(view.delayPending)
        #expect(game.upcoming().isEmpty)
        #expect(game.state == before)
    }
}
