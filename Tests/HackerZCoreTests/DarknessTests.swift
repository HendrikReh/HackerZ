import Foundation
import Testing
@testable import HackerZCore

/// The small house, but nobody has shown it to you.
private func dark(ice: String = "", documents: [Scenario.Document] = [note, record], memories: Bool = false, more: String = "") -> Scenario {
    small(ice: ice, documents: documents, memories: memories, more: #""dark":true,"# + more)
}

@Suite("Darkness") struct DarknessTests {
    @Test func whereNobodyHidesAnythingYouKnowItAll() {
        let game = inside(small(ice: black))
        #expect(!game.isDark)
        #expect(game.scenario.nodes.allSatisfy { game.insight($0.id) == .surveyed })
        #expect(game.state.run!.ice.allSatisfy { game.sense($0) == .seen })
        #expect(game.state.chart == Chart())
    }

    @Test func youSeeWhereYouStandAndWhereTheLinesGo() {
        var game = Game(dark(), seed: 1)
        #expect(game.scenario.nodes.allSatisfy { game.insight($0.id) == .none })
        let events = game.apply(.jackIn)
        #expect(events.contains(.surveyed("door")))
        #expect(game.insight("door") == .surveyed)
        #expect(game.insight("hall") == .glimpsed)
        // The one-way door of the safe ends here, and that can be seen from this side too.
        #expect(game.insight("safe") == .glimpsed)
        #expect(game.insight("side") == .none)
        #expect(!game.isKnown(game.scenario.edges[1]))
        game.apply(.move("hall"))
        #expect(game.insight("side") == .glimpsed)
        #expect(Set(game.looseEnds(in: game.scenario)) == ["side", "safe"])
    }

    @Test func aPaperPutsAPlaceOnTheMap() {
        let letter = Scenario.Document(id: "letter", title: "l", sender: "s", place: "inbox", fromDay: 1, untilDay: nil, body: "b", mentions: ["side"])
        var game = Game(dark(documents: [note, record, letter]), seed: 1)
        #expect(game.insight("side") == .none)
        game.apply(.read("letter"))
        #expect(game.insight("side") == .named)
        // To know of a place is not to know what is in it.
        game.apply(.jackIn)
        game.apply(.move("hall"))
        #expect(game.insight("side") == .named)
        game.apply(.move("side"))
        #expect(game.insight("side") == .surveyed)
    }

    @Test func whatYouHaveSeenOutlivesYou() {
        var game = inside(dark(ice: black, memories: true), [(.breaker, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.use(1, at: "safe"))
        for _ in 0..<60 where game.state.phase == .run { game.apply(.wait); if game.state.run?.locks["safe"] == 0 { game.apply(.move("safe")) } }
        #expect(game.state.phase == .flatline)
        game.apply(.forget("a"))
        #expect(game.insight("hall") == .surveyed)
        #expect(game.insight("side") == .glimpsed)
    }

    @Test func aSurveyorLooksAheadOfYou() {
        var game = inside(dark(), [(.surveyor, .bare, .direct)])
        #expect(game.objection(to: .use(1, at: "door")) != nil)
        #expect(game.objection(to: .use(1, at: "hall")) == nil)
        // Out of reach comes first, so nothing gives away that there is a side room.
        #expect(game.objection(to: .use(1, at: "side")) == "Out of reach.")
        game.apply(.use(1, at: "hall"))
        let events = game.finish()
        #expect(events.contains(.surveyed("hall")))
        #expect(game.state.run?.position == "door")
        #expect(game.insight("side") == .glimpsed)
        #expect(game.state.run?.running.isEmpty == true)
        #expect(Double(game.state.run?.trace ?? 0) >= Balance.noise(.surveyor))
    }

    @Test func aPlantedSurveyorStaysAndWatches() throws {
        var game = inside(dark(ice: sentry), [(.surveyor, .bare, .delayed)])
        game.apply(.move("hall"))
        game.apply(.use(1, at: "hall"))
        game.wait(for: 6)
        let eye = try #require(game.state.run?.running.first)
        #expect(eye.stage == .watching)
        let guardIce = try #require(game.state.run?.ice.first)
        #expect(guardIce.position == "side")
        #expect(game.sense(guardIce) == .heard)
        #expect(game.ticksLeft[1] == nil)
        #expect(game.memoryUsed == eye.program.footprint)
    }

    @Test func aProgramNeedsToKnowWhereItGoes() {
        var game = inside(dark(), [(.breaker, .bare, .direct), (.leech, .bare, .relay), (.surveyor, .bare, .relay)])
        #expect(game.objection(to: .use(2, at: "side"))?.contains("side") == false)
        #expect(game.objection(to: .use(2, at: "hall")) == "You can't tell what is there.")
        // A locked door can be felt from next to it.
        game.apply(.move("hall"))
        #expect(game.objection(to: .use(1, at: "safe")) == nil)
        #expect(game.objection(to: .use(3, at: "side")) == nil)
    }

    @Test func aSurveyorIsOfNoUseWhereYouKnowEverything() {
        let game = inside(small(), [(.surveyor, .bare, .direct)])
        #expect(game.objection(to: .use(1, at: "hall")) == "You know your way around here.")
    }

    @Test func iceIsHeardBeforeItIsSeen() throws {
        var game = inside(dark(ice: sentry))
        func sense() -> Sense { game.sense(game.state.run!.ice[0]) }
        #expect(sense() == .heard)
        #expect(game.bearing(of: game.state.run!.ice[0])?.node == "hall")
        #expect(game.bearing(of: game.state.run!.ice[0])?.isBeyond == true)
        game.apply(.move("hall"))
        // Next door, but nobody has ever looked in there.
        #expect(sense() == .heard)
        #expect(game.bearing(of: game.state.run!.ice[0])?.isBeyond == false)
        #expect(!game.upcoming().contains { if case .iceMoved = $0.event { true } else { false } })
    }

    /// Whatever catches you has been noticed before it moved in.
    @Test(arguments: 1...40) func nothingComesOutOfNowhere(seed: UInt64) {
        let walker = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall","door","hall"]}"#
        let hunter = #"{"id":"black","name":"B","kind":"black","loop":["safe","hall"]}"#
        var game = Game(dark(ice: walker + "," + hunter), seed: seed), dice = SplitMix64(seed: seed)
        for _ in 0..<400 {
            guard let action = game.options().randomElement(using: &dice) else { break }
            let before = game
            for event in game.apply(action) {
                let culprit: String? = switch event { case .caught(let id), .flatlined(let id, _): id; default: nil }
                guard let culprit, let ice = before.state.run?.ice.first(where: { $0.id == culprit }) else { continue }
                if case .browse = action { continue }
                #expect(before.sense(ice) > .none)
            }
        }
    }

    @Test func savesFromBeforeTheDarkStillOpen() throws {
        var game = Game(small(), seed: 1)
        game.apply(.build(.breaker, .bare, .direct))
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(game.state)) as? [String: Any])
        json["chart"] = nil
        json["reports"] = nil
        let state = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(state == game.state)
    }
}

/// Mail for the case, two papers, and three people who want to hear about it.
private let case_ = #"""
"id":"case","inquiry":{"title":"C","question":"q","statement":"{who} took it {where}.","fromDay":2,
 "facts":[{"from":"note","text":"later"},{"from":"note","time":"02:00","text":"two"},{"from":"ask","time":"01:00","text":"one"}],
 "blanks":[{"id":"who","hint":"Somebody","answer":"cook","words":[{"id":"cook","text":"The cook","from":"note"},{"id":"cat","text":"The cat","from":"ask"}]},
           {"id":"where","hint":"somewhere","answer":"home","words":[{"id":"home","text":"home","from":"ask"},{"id":"away","text":"away","from":"ask"}]}],
 "listeners":[{"id":"honest","name":"H","from":"ask","credits":100,"reputation":10,"truth":"right","error":"wrong"},
              {"id":"vain","name":"V","from":"ask","credits":50,"reputation":3,"wants":{"who":"cat"},"truth":"oh","pleased":"ha","error":"no"},
              {"id":"late","name":"L","from":"note","credits":1,"reputation":1,"truth":"right","error":"wrong"}]},
"""#

@Suite("Inquiry") struct InquiryTests {
    private let lead: Scenario = {
        let ask = Scenario.Document(id: "ask", title: "a", sender: "s", place: "inbox", fromDay: 2, untilDay: nil, body: "b")
        return small(documents: [note, record, ask], more: case_, hasStaff: false)
    }()

    /// On day 2, with everything read that is lying around.
    private var ready: Game {
        var game = Game(errand("main"), jobs: [lead], seed: 1)
        game.apply(.sleep)
        game.apply(.choose("case"))
        game.apply(.read("ask"))
        game.apply(.jackIn)
        game.apply(.move("hall"))
        game.apply(.move("side"))
        game.apply(.browse)
        game.apply(.read("note"))
        game.apply(.move("hall"))
        game.apply(.move("door"))
        game.apply(.jackOut)
        return game
    }

    @Test func itIsSound() { #expect(lead.problems().filter { !$0.contains("black") && !$0.contains("Nobody comes") } == []) }

    @Test func nobodyKnowsAboutItTooEarly() {
        var game = Game(errand("main"), jobs: [lead], seed: 1)
        #expect(!game.isOffered(lead))
        #expect(!game.options().contains(.choose("case")))
        #expect(!game.state.library.contains("ask"))
        game.apply(.sleep)
        #expect(game.isOffered(lead))
        #expect(game.state.library.contains("ask"))
    }

    @Test func theCaseGrowsWithWhatYouHaveRead() {
        var game = Game(errand("main"), jobs: [lead], seed: 1)
        game.apply(.sleep)
        #expect(game.facts(of: lead).isEmpty)
        game.apply(.read("ask"))
        #expect(game.facts(of: lead).map(\.text) == ["one"])
        #expect(game.words(for: lead.inquiry!.blanks[0]).map(\.id) == ["cat"])
        #expect(ready.facts(of: lead).map(\.text) == ["one", "two", "later"])
    }

    @Test func youCannotSayWhatYouHaveNotReadAbout() {
        var game = Game(errand("main"), jobs: [lead], seed: 1)
        game.apply(.sleep)
        game.apply(.choose("case"))
        game.apply(.read("ask"))
        #expect(game.apply(.tell("honest", ["who": "cook", "where": "home"])).refused)
        #expect(game.apply(.tell("honest", ["who": "cat"])).refused)
        #expect(game.apply(.tell("late", ["who": "cat", "where": "home"])).refused)
        #expect(!game.apply(.tell("honest", ["who": "cat", "where": "home"])).refused)
    }

    @Test func whetherItWasRightTurnsOutTheNextMorning() throws {
        var game = ready
        let before = game.state.career
        #expect(game.apply(.tell("honest", ["who": "cook", "where": "home"])) == [.told("honest")])
        #expect(game.apply(.tell("honest", ["who": "cat", "where": "home"])).refused)
        let report = try #require(game.report(to: "honest", about: lead))
        #expect(game.headline(of: report) == nil)
        #expect(game.wasPaid(report) == nil)
        #expect(game.state.career.credits == before.credits)
        let events = game.apply(.sleep)
        #expect(events.contains { if case .paid(let payday) = $0 { payday.tips == 100 && payday.fame == 10 } else { false } })
        #expect(game.state.career.credits == before.credits + 100)
        #expect(game.headline(of: report) == "right")
        #expect(game.headlines == ["right"])
        #expect(game.isDone(lead))
        // Old news.
        game.apply(.sleep)
        #expect(game.headlines.isEmpty)
    }

    @Test func whoWantsToHearSomethingElsePaysForThat() throws {
        var game = ready
        let before = game.state.career
        game.apply(.tell("vain", ["who": "cat", "where": "away"]))
        game.apply(.tell("honest", ["who": "cat", "where": "away"]))
        game.apply(.sleep)
        // Money, but it does nothing for your name. And it is not solved.
        #expect(game.state.career.credits == before.credits + 50)
        #expect(game.state.career.reputation == before.reputation)
        #expect(!game.isDone(lead))
        #expect(game.headline(of: try #require(game.report(to: "vain", about: lead))) == "ha")
        #expect(game.wasPaid(try #require(game.report(to: "honest", about: lead))) == false)
        #expect(Set(game.headlines) == ["ha", "wrong"])
    }

    @Test func theProofIsNotADelivery() {
        var game = ready
        game.apply(.build(.leech, .bare, .direct))
        game.apply(.jackIn)
        game.apply(.move("hall"))
        // It is the third day by now.
        #expect(game.apply(.say("WORD2")).contains(.unlocked("safe")))
        game.apply(.move("safe"))
        #expect(game.holdsRecord("safe"))
        game.apply(.use(game.state.deck[0].id, at: "safe"))
        game.finish()
        game.apply(.move("door"))
        game.apply(.jackOut)
        // Home again, with a paper more, still on the same case.
        #expect(game.state.phase == .desk)
        #expect(game.state.job == "case")
        #expect(game.state.library.contains("record"))
        #expect(!game.isDone(lead))
        game.apply(.jackIn)
        #expect(!game.holdsRecord("safe"))
    }

    @Test func aReportSurvivesTheNightInside() {
        var game = ready
        game.apply(.tell("honest", ["who": "cook", "where": "home"]))
        let credits = game.state.career.credits
        game.apply(.jackIn)
        #expect(game.state.career.credits == credits)
        game.apply(.jackOut)
        #expect(game.state.career.credits == credits + 100)
    }
}
