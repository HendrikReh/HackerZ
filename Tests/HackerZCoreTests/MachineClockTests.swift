import Foundation
import Testing
@testable import HackerZCore

@Suite struct MachineClock {
    private func dial(_ id: String = "dial", at node: String = "door", period: Int = 2, offset: Int = 0) -> String {
        #"{"id":"\#(id)","node":"\#(node)","a":{"period":\#(period),"offset":0},"b":{"period":3,"offset":\#(offset)}}"#
    }

    private func fixture(offset: Int = 0) -> Scenario {
        small(ice: black, more: #""machines":[\#(dial(offset: offset))],"#)
    }

    @Test func aReadingEveryTickIncludingSilence() {
        let scenario = fixture()
        #expect(scenario.problems().isEmpty)
        var game = inside(scenario)
        let table = [
            (false, false, false),
            (true,  false, false),
            (false, true,  false),
            (true,  false, false),
            (false, false, false),
            (true,  true,  true),
        ]
        for (index, row) in table.enumerated() {
            let tick = index + 1
            let reading = MachineReading(id: "dial", tick: tick, a: row.0, b: row.1)
            #expect(game.apply(.wait) == [.ticked(tick), .machineReading(reading)])
            #expect(reading.isLit == row.2)
        }
    }

    @Test func shiftingTheSecondChannelChangesTheCoincidence() {
        var game = inside(fixture(offset: 1))
        let readings = game.wait(for: 6).compactMap { event -> MachineReading? in
            if case .machineReading(let reading) = event { return reading }
            return nil
        }
        #expect(readings.filter(\.a).map(\.tick) == [2, 4, 6])
        #expect(readings.filter(\.b).map(\.tick) == [1, 4])
        #expect(readings.filter(\.isLit).map(\.tick) == [4])
    }

    @Test func replayAndResumeAgreeWithUninterruptedPlay() throws {
        let scenario = fixture()
        var game = inside(scenario)
        let first = game.wait(for: 3)
        let data = try JSONEncoder().encode(game.state)
        var resumed = Game(scenario, state: try JSONDecoder().decode(GameState.self, from: data))
        var replay = inside(scenario)
        let rest = game.wait(for: 9)
        #expect(resumed.wait(for: 9) == rest)
        #expect(replay.wait(for: 12) == first + rest)
        #expect(resumed.state == game.state)
        #expect(replay.state == game.state)
    }

    @Test func aSavedRunNeedsOnlyItsOriginalClock() throws {
        var original = inside(small(ice: black))
        #expect(original.wait(for: 3) == [.ticked(1), .ticked(2), .ticked(3)])
        let data = try JSONEncoder().encode(original.state)
        let state = try JSONDecoder().decode(GameState.self, from: data)
        var updated = Game(fixture(), state: state)
        #expect(updated.apply(.wait) == [.ticked(4), .machineReading(.init(id: "dial", tick: 4, a: true, b: false))])
        #expect(original.apply(.wait) == [.ticked(4)])
        #expect(updated.inspectMachine("dial")?.readings.map(\.tick) == [4])
        var withoutRecording = updated.state
        withoutRecording.run?.machineLogs = [:]
        #expect(withoutRecording == original.state)
    }

    @Test func onlyLocalReadingsArriveInStableOrder() {
        let machines = [dial("z"), dial("other", at: "side"), dial("a")].joined(separator: ",")
        var game = inside(small(more: #""dark":true,"machines":[\#(machines)],"#))
        #expect(game.upcoming().isEmpty)
        #expect(game.apply(.wait) == [
            .ticked(1),
            .machineReading(.init(id: "a", tick: 1, a: false, b: false)),
            .machineReading(.init(id: "z", tick: 1, a: false, b: false)),
        ])
        #expect(game.apply(.move("hall")).last == .ticked(2))
        #expect(game.apply(.move("side")).last == .machineReading(.init(id: "other", tick: 3, a: false, b: true)))
    }

    @Test func readsAfterComputingAndBeforeMovingIce() throws {
        let patrol = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall"]}"#
        let scenario = small(ice: patrol, more: #""dark":true,"machines":[\#(dial())],"#)
        var game = inside(scenario, [(.surveyor, .bare, .direct)])
        game.apply(.use(1, at: "hall"))
        let events = game.apply(.wait)
        let surveyed = try #require(events.firstIndex(of: .surveyed("hall")))
        let reading = try #require(events.firstIndex(of: .machineReading(.init(id: "dial", tick: 2, a: true, b: false))))
        let moved = try #require(events.firstIndex(of: .iceMoved("guard", from: "side", to: "hall")))
        #expect(surveyed < reading && reading < moved)
    }

    @Test func badDefinitionsAreReportedBeforePlay() {
        func problems(_ entries: String) -> [String] {
            small(ice: black, more: #""machines":[\#(entries)],"#).problems()
        }
        #expect(problems(dial() + "," + dial()) == ["Duplicate machine id"])
        #expect(problems(dial(" ")) == ["A machine needs an id"])
        #expect(problems(dial(at: "missing")) == ["Machine dial is nowhere"])
        for period in [-1, 0, 4097] {
            #expect(problems(dial(period: period)) == ["Machine dial has invalid timing for channel A"])
        }
        for offset in [-1, 3] {
            #expect(problems(dial(offset: offset)) == ["Machine dial has invalid timing for channel B"])
        }
        let many = (1...33).map { dial("dial\($0)") }.joined(separator: ",")
        #expect(problems(many) == ["More than 32 machines"])
    }
}
