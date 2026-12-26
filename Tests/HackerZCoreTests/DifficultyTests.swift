import Foundation
import Testing
@testable import HackerZCore

@Suite("Difficulty") struct DifficultyTests {
    private func played(on level: Difficulty, _ actions: [Action]) -> Game {
        var game = Game(small(), seed: 1)
        game.apply(.build(.breaker, .bare, .direct))
        game.apply(.play(level))
        for action in [.jackIn] + actions { game.apply(action) }
        return game
    }

    @Test func theTraceGrowsFasterOrSlower() {
        #expect(Difficulty.allCases.map { played(on: $0, Array(repeating: .wait, count: 6)).state.run!.trace } == [2, 3, 3])
        let noises = Difficulty.allCases.map { level in
            let game = played(on: level, [.move("hall")])
            return game.forecast(game.program(1)!, at: "safe").noise
        }
        #expect(noises == [10, 14, 18])
        #expect(Difficulty.allCases.map { played(on: $0, []).contactNoise } == [13, 18, 23])
        #expect(Difficulty.allCases.map { played(on: $0, []).browseNoise } == [2, 2, 3])
    }

    /// What the numbers promise is what happens, on every level.
    @Test(arguments: Difficulty.allCases) func theForecastIsRight(level: Difficulty) {
        var game = played(on: level, [.move("hall")])
        let plan = game.forecast(game.program(1)!, at: "safe")
        var noise = 0
        for event in game.apply(.use(1, at: "safe")) { if case .noise(let amount, _) = event { noise += amount } }
        for _ in 0..<plan.time { for event in game.apply(.wait) { if case .noise(let amount, at: "safe") = event { noise += amount } } }
        #expect(noise == plan.noise * plan.results)
    }

    @Test func itCanBeChangedAtAnyTime() {
        var game = played(on: .easy, [.wait, .wait, .wait])
        let before = game.state.run
        #expect(game.apply(.play(.hard)).isEmpty)
        #expect(game.state.difficulty == .hard && game.state.run == before)
    }

    @Test func oldAndStrangeSavesPlayOnNormal() throws {
        let state = played(on: .hard, []).state
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        #expect(try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json)).difficulty == .hard)
        json["difficulty"] = "nightmare"
        #expect(try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json)).difficulty == .normal)
        json["difficulty"] = nil
        #expect(try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json)).difficulty == .normal)
    }
}
