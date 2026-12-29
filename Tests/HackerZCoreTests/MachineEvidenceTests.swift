import Foundation
import Testing
@testable import HackerZCore

@Suite struct MachineEvidenceTests {
    private let dial = #"{"id":"dial","node":"door","a":{"period":2,"offset":0},"b":{"period":3,"offset":0}}"#
    private var machines: String { #""machines":[\#(dial)],"# }

    @Test func firstRecordingSurvivesSleepAndTheChangeHappensOnlyOnce() throws {
        let job = errand(more: machines)
        var game = inside(small(), jobs: [job], job: job.id)
        game.wait(for: 6)
        let first = try #require(game.inspectMachine("dial")).readings
        #expect(first.filter(\.isLit).map(\.tick) == [6])
        #expect(game.state.machineEvidence.isEmpty)
        game.apply(.jackOut)
        #expect(!game.isDone(job))
        #expect(game.state.career.credits == 0)
        let saved = try #require(game.state.machineEvidence[job.id]?["dial"])
        #expect(saved.first.day == 1)
        #expect(saved.first.readings == first)
        #expect(saved.latestReturn == nil)

        for _ in 0..<3 {
            game.apply(.sleep)
            let day = game.state.day
            game.apply(.jackIn)
            game.wait(for: 6)
            let next = try #require(game.inspectMachine("dial")).readings
            #expect(next.map(\.a) == first.map(\.a))
            #expect(next.filter(\.b).map(\.tick) == [1, 4])
            #expect(next.filter(\.isLit).map(\.tick) == [4])
            game.apply(.jackOut)
            let evidence = try #require(game.state.machineEvidence[job.id]?["dial"])
            #expect(evidence.first == saved.first)
            #expect(evidence.latestReturn?.day == day)
            #expect(evidence.latestReturn?.readings == next)
        }
    }

    @Test func aPaidExitFilesReadingsBeforeChangingJobs() throws {
        let job = errand(more: machines)
        var game = inside(small(more: machines), jobs: [job], job: job.id, [(.leech, .bare, .direct)])
        game.wait(for: 6)
        game.apply(.move("hall"))
        game.apply(.say(job.vault.phrase(on: game.state.day)))
        game.apply(.move("safe"))
        game.apply(.use(1, at: "safe"))
        game.finish()
        game.apply(.move("door"))
        let recorded = try #require(game.inspectMachine("dial")).readings
        game.apply(.jackOut)
        try #require(game.isDone(job))
        #expect(game.state.job == nil)
        #expect(game.state.machineEvidence[job.id]?["dial"]?.first.readings == recorded)
        #expect(game.state.machineEvidence[game.scenario.id] == nil)
        #expect(game.state.career.credits == 100)
        let career = game.state.career

        game.apply(.choose(job.id))
        game.apply(.jackIn)
        #expect(!game.holdsRecord("safe"))
        game.wait(for: 6)
        let exit = game.apply(.jackOut)
        #expect(!exit.contains { if case .paid = $0 { true } else { false } })
        #expect(game.state.career == career)
        let evidence = try #require(game.state.machineEvidence[job.id]?["dial"])
        #expect(evidence.latestReturn?.readings.filter(\.isLit).map(\.tick) == [4])

        game.apply(.choose(nil))
        game.apply(.jackIn)
        game.wait(for: 6)
        #expect(game.inspectMachine("dial")?.readings.filter(\.isLit).map(\.tick) == [6])
    }

    @Test func deathKeepsTheMapAndOnlyRecordingsAlreadyAtHome() throws {
        var game = inside(small(ice: black, more: #""dark":true,"# + machines))
        func dieAndRetry() throws {
            game.apply(.move("hall"))
            let phrase = game.scenario.vault.phrase(on: game.state.day)
            try #require(game.apply(.say(phrase)).contains(.unlocked("safe")))
            game.apply(.move("safe"))
            try #require(game.state.phase == .flatline)
            game.apply(.forget(nil))
            #expect(game.insight("hall") == .surveyed)
            game.apply(.jackIn)
        }

        game.wait(for: 3)
        try dieAndRetry()
        #expect(game.state.machineEvidence.isEmpty)
        game.wait(for: 6)
        #expect(game.inspectMachine("dial")?.readings.filter(\.isLit).map(\.tick) == [6])
        game.apply(.jackOut)
        let home = try #require(game.state.machineEvidence[game.scenario.id]?["dial"])
        game.apply(.jackIn)
        game.wait(for: 6)
        let onReturn = try #require(game.inspectMachine("dial")).readings
        #expect(onReturn.filter(\.isLit).map(\.tick) == [4])
        try dieAndRetry()
        #expect(game.state.machineEvidence[game.scenario.id]?["dial"] == home)
        game.wait(for: 6)
        #expect(game.inspectMachine("dial")?.readings == onReturn)
    }

    @Test func onlyObservedMachinesChangeAndEmptyExitsLeaveEvidenceAlone() throws {
        let other = #"{"id":"other","node":"hall","a":{"period":2,"offset":0},"b":{"period":3,"offset":0}}"#
        let scenario = small(more: #""machines":[\#(dial),\#(other)],"#)
        var game = inside(scenario)
        game.apply(.jackOut)
        game.apply(.sleep)
        #expect(game.state.machineEvidence.isEmpty)
        game.apply(.jackIn)
        game.wait(for: 6)
        game.apply(.jackOut)
        let home = try #require(game.state.machineEvidence[scenario.id])
        #expect(home.count == 1 && home["other"] == nil)
        game.apply(.jackIn)
        game.apply(.jackOut)
        #expect(game.state.machineEvidence[scenario.id] == home)
        game.apply(.jackIn)
        game.apply(.move("hall"))
        game.wait(for: 5)
        #expect(game.inspectMachine("other")?.readings.filter(\.isLit).map(\.tick) == [6])
    }

    @Test func resumePreservesBothTheBaselineAndAnExperimentOnReturn() throws {
        let scenario = small(more: machines)
        var game = inside(scenario)
        game.wait(for: MachineLog.capacity + 6)
        game.apply(.jackOut)
        let first = try #require(game.state.machineEvidence[scenario.id]?["dial"]).first
        #expect(first.readings.count == MachineLog.capacity)
        #expect(first.readings.first?.tick == 7)
        game.apply(.jackIn)
        game.apply(.delayPulse("dial"))
        let data = try JSONEncoder().encode(game.state)
        var resumed = Game(scenario, state: try JSONDecoder().decode(GameState.self, from: data))
        #expect(resumed.wait(for: 5) == game.wait(for: 5))
        #expect(resumed.apply(.jackOut) == game.apply(.jackOut))
        #expect(resumed.state == game.state)
        let evidence = try #require(resumed.state.machineEvidence[scenario.id]?["dial"])
        #expect(evidence.first == first)
        let readings = try #require(evidence.latestReturn).readings
        try #require(readings.count == 6)
        #expect(readings.first?.intervention == .held)
        #expect(readings[1].intervention == .released)
        #expect(readings.filter(\.isLit).map(\.tick) == [2, 4])
    }

    @Test func aSaveWithoutEvidenceStartsOnTheOriginalCycle() throws {
        let scenario = small(more: machines)
        var game = inside(scenario)
        game.wait(for: 2)
        let data = try JSONEncoder().encode(game.state)
        var root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        root.removeValue(forKey: "machineEvidence")
        let legacy = try JSONSerialization.data(withJSONObject: root)
        var restored = Game(scenario, state: try JSONDecoder().decode(GameState.self, from: legacy))
        #expect(restored.state == game.state)
        restored.wait(for: 4)
        restored.apply(.jackOut)
        let first = try #require(restored.state.machineEvidence[scenario.id]?["dial"]).first
        #expect(first.readings.filter(\.isLit).map(\.tick) == [6])
    }

    @Test func anAlwaysOnChannelStartsOneTickLaterOnReturn() throws {
        let continuous = machines.replacingOccurrences(of: #""period":3"#, with: #""period":1"#)
        var game = inside(small(more: continuous))
        game.wait(for: 2)
        #expect(game.inspectMachine("dial")?.readings.map(\.b) == [true, true])
        game.apply(.jackOut)
        game.apply(.jackIn)
        game.wait(for: 2)
        #expect(game.inspectMachine("dial")?.readings.map(\.b) == [false, true])
    }

    @Test func practiceDoesNotBankReadings() {
        var game = inside(small(more: #""practice":true,"# + machines))
        game.wait(for: 3)
        #expect(game.inspectMachine("dial")?.readings.count == 3)
        #expect(!game.apply(.jackOut).refused)
        #expect(game.state.machineEvidence.isEmpty)
    }
}
