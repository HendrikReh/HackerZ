import Testing
@testable import HackerZContent
import HackerZCore

/// The network that talks back.
@Suite struct Hospitality {
    let scenario: Scenario
    init() throws { scenario = try Contract.record026() }

    /// Something the screen shows too, and that tells the network about you.
    private func givesAway(_ events: [Event], _ game: Game) -> Bool {
        (game.state.run?.trace ?? 0) >= 50 || events.contains {
            switch $0 { case .iceHeard, .caught, .phraseRejected, .badgeFlagged, .lockdown, .flatlined: true; default: false }
        }
    }

    private func isStart(_ events: [Event]) -> Bool { events.contains { if case .jackedIn = $0 { true } else { false } } }

    /// Its one promise: while it is silent, nobody knows. And it speaks up as soon as somebody does.
    @Test func silenceMeansNobodyKnows() {
        var house = House(), isKnown = false
        func check(_ events: [Event], _ game: Game) {
            if isStart(events) { isKnown = false }
            let line = house.react(to: events, in: game), wasKnown = isKnown
            isKnown = isKnown || givesAway(events, game)
            if let line { #expect(isKnown, "\(line)") } else { #expect(wasKnown || !isKnown, "silent about \(events)") }
        }
        for route in Route.allCases {
            for seed in 1...3 as ClosedRange<UInt64> {
                let player = play(route, seed)
                var game = player.start
                for action in player.actions { check(game.apply(action), game) }
            }
        }
        for seed in 1...6 as ClosedRange<UInt64> { playClumsily(scenario, seed, check) }
    }

    /// All of it is said sooner or later, no line twice in one night, and nobody is greeted twice.
    @Test func everyLineHasItsMoment() {
        var house = House(), heard: Set<String> = [], tonight: Set<String> = [], greetings: [Int: Int] = [:]
        func listen(_ events: [Event], _ game: Game) {
            if isStart(events) { tonight = [] }
            guard let line = house.react(to: events, in: game) else { return }
            #expect(tonight.insert(line).inserted, "twice: \(line)")
            if House.Moment.acquaintance.lines.contains(line) { greetings[game.state.version, default: 0] += 1 }
            heard.insert(line)
        }
        // Six nights on which everything goes wrong. In three of them you stay until the end.
        var game = Game(scenario, seed: 1)
        let mishaps: [Event] = [
            .iceHeard("usher", at: "hub"), .caught(by: "usher"), .phraseRejected, .badgeFlagged("reed"), .recordTaken, .echoReached(version: 1, memory: nil),
            .learned(.breaker, .noted), .learned(.breaker, .profiled), .learned(.breaker, .blocked),
        ]
        for night in 1...6 {
            listen(game.apply(.jackIn), game)
            for _ in 0..<4 { for event in mishaps { listen([event], game) } }
            if (2...4).contains(night) {
                while game.state.phase == .run { listen(game.apply(.wait), game) }
                game.apply(.forget(game.state.memories.first))
            } else {
                if night == 5 { listen([.jackedOut("dock", withRecord: true)], game) }
                listen(game.apply(.jackOut), game)
            }
        }
        #expect(greetings == [2: 1, 3: 1, 4: 1])

        // And ordinary trouble.
        for seed in 1...12 as ClosedRange<UInt64> {
            (house, greetings) = (House(), [:])
            playClumsily(scenario, seed, listen)
            #expect(greetings[1] == nil && greetings.values.allSatisfy { $0 == 1 }, "\(greetings)")
        }
        let script = Set(House.script)
        #expect(script.count == 35 && House.script.count == 35)
        #expect(script.subtracting(heard).isEmpty, "never said: \(script.subtracting(heard).sorted())")
    }

    /// It is on the other side, but it does not spoil anything either.
    @Test func itGivesNothingAway() {
        let text = House.script.joined(separator: " ").uppercased()
        for day in 1...14 { #expect(!text.contains(scenario.vault.phrase(on: day).filter(\.isLetter))) }
        for identity in scenario.identities {
            for word in identity.name.uppercased().split(separator: " ") { #expect(!text.contains(word)) }
        }
        // The names it does use have to be real.
        #expect(scenario.ice.contains { $0.name == "Mortician" } && scenario.nodes.contains { $0.name == "Compliance" })
    }

    /// Coming back to a saved run, it still knows what can be seen.
    @Test func itRemembersAfterABreak() {
        var game = Game(scenario, seed: 1)
        game.apply(.jackIn)
        #expect(!House(joining: game).knows)
        while game.state.run!.trace < 60 { game.apply(.wait) }
        var house = House(joining: game)
        let words = house.react(to: game.apply(.wait), in: game)
        #expect(house.knows && words == nil)
    }
}
