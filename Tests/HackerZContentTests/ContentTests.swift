import Foundation
import Testing
@testable import HackerZContent
import HackerZCore

@Suite struct Record026 {
    let scenario: Scenario
    init() throws { scenario = try Contract.record026() }

    @Test func isPlayable() {
        #expect(scenario.problems().isEmpty)
        #expect(scenario.nodes.count == 12 && scenario.memories.count == 5 && scenario.endings.count == 3)
    }

    /// Every day has to be solvable from what lies around, and no text may give the answer away.
    @Test(arguments: 1...14) func thePhraseCanBeWorkedOutButIsNeverWritten(day: Int) {
        let phrase = scenario.vault.phrase(on: day)
        let texts = scenario.documents.filter { $0.exists(on: day) }.map { $0.body.uppercased() }
        #expect(!texts.contains { $0.contains(phrase) })
        #expect(texts.contains { $0.contains(phrase.filter(\.isLetter)) })
        #expect(texts.contains { $0.contains(phrase.filter(\.isNumber)) && $0.contains("COOLANT") })
        #expect(scenario.documents.filter { $0.id.hasPrefix("ticket") && $0.exists(on: day) }.count == 1)
    }

    @Test func onlyThePorterHolds() {
        #expect(scenario.identities.filter(\.holds).map(\.id) == ["lindqvist"])
    }

    @Test func brokenContentIsReported() throws {
        #expect(throws: ContentError.self) { try Contract.document(id: "x", text: "no header") }
        #expect(throws: ContentError.self) { try Contract.document(id: "x", text: "---\ntitle: a\n---\nbody") }
        var broken = scenario
        broken.documents.removeAll { $0.id == "directory" }
        #expect(broken.problems().contains("Nothing reveals Nils Lindqvist"))
    }

    @Test(arguments: [1, 2, 3] as [UInt64]) func readingFirstWins(seed: UInt64) {
        let result = Route.quiet.play(scenario, seed: seed)
        #expect(result.won)
        #expect(result.player.game.state.day == 2 && result.player.game.state.version == 1)
    }

    @Test func bruteForceWinsOnce() {
        #expect(Route.loud.play(scenario, seed: 1).won)
        var player = Player(Game(scenario, seed: 1))
        let practised = player.practiseLoudly()
        #expect(practised)
        // Three locks to break, but the ICE only lets two more through.
        #expect(player.game.state.seen[.breaker] == 4)
    }

    @Test func theMorticianKills() {
        let result = Route.doomed.play(scenario, seed: 1)
        #expect(result.won && result.player.game.state.phase == .flatline)
    }
}
