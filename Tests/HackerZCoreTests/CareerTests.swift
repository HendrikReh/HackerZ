import Foundation
import Testing
@testable import HackerZCore

private let leech = (Payload.leech, Mask.bare, Delivery.direct)

extension [Event] {
    fileprivate var payday: Payday? { compactMap { if case .paid(let payday) = $0 { payday } else { nil } }.first }
}

extension Game {
    /// Rich and famous, without having done anything for it.
    fileprivate mutating func become(credits: Int = 0, reputation: Int = 0) {
        var state = state
        state.career.credits = credits
        state.career.reputation = reputation
        self = Game(world.main, jobs: world.jobs, state: state)
    }

    fileprivate mutating func go(_ nodes: NodeID...) { for node in nodes { apply(.move(node)) } }

    /// Says the phrase, takes the record and leaves by the way that only opens from inside.
    @discardableResult
    fileprivate mutating func deliverPrize() -> [Event] {
        go("hall")
        apply(.say("WORD1"))
        go("safe")
        apply(.use(state.deck.first { $0.payload == .leech }!.id, at: "safe"))
        finish()
        go("door")
        return apply(.jackOut)
    }
}

@Suite struct Money {
    @Test func lootIsYoursOnceYouAreOut() {
        var game = inside(small(more: loot), [leech])
        #expect(game.apply(.browse).refused)
        game.go("hall", "side")
        #expect(game.loot(at: "side").map(\.id) == ["gem"] && game.knownLoot.map(\.id) == ["gem"])
        game.apply(.use(1, at: "side"))
        let events = game.finish()
        #expect(events.contains(.looted(["gem"])))
        #expect(game.haul == 50 && game.state.career.credits == 0 && game.loot(at: "side").isEmpty)
        // It takes longer than a file, and the file comes with it.
        #expect(game.state.run!.tick == 2 + Balance.lootWork && game.state.library.contains("note"))

        game.go("hall", "door")
        #expect(game.apply(.jackOut).payday?.haul == 50)
        #expect(game.state.career.credits == 50 && game.haul == 0 && game.state.day == 2)

        // Nobody buys it twice.
        game.apply(.jackIn)
        game.go("hall", "side")
        #expect(game.loot(at: "side").isEmpty && game.apply(.use(1, at: "side")).refused)
    }

    @Test func readingDoesNotTakeLoot() {
        var game = inside(small(more: loot))
        game.go("hall", "side")
        game.apply(.browse)
        #expect(game.haul == 0 && game.loot(at: "side").count == 1)
    }

    /// The dead keep what they carry, until somebody comes for it.
    @Test func theHaulStaysWithTheBody() {
        var game = inside(small(ice: black, memories: true, more: loot), [leech])
        game.go("hall", "side")
        game.apply(.use(1, at: "side"))
        game.finish()
        game.go("hall")
        game.apply(.say("WORD1"))
        game.go("safe")
        #expect(game.state.phase == .flatline)
        game.apply(.forget("a"))
        #expect(game.state.career.credits == 0 && game.state.echo?.haul.loot == ["gem"] && game.state.career.deaths == ["t": 1])

        // It is not in the side room any more, but where the body is.
        var second = game
        second.apply(.jackIn)
        #expect(second.haul == 0 && second.loot(at: "side").isEmpty)
        var state = second.state
        state.echo = Echo(node: "hall", version: 1, memory: "a", programs: [], job: nil, haul: state.echo!.haul)
        second = Game(second.scenario, state: state)
        second.go("hall")
        #expect(second.haul == 50 && second.state.echo == nil)
        second.go("door")
        second.apply(.jackOut)
        #expect(second.state.career.credits == 50)

        // Whoever dies again before that has lost it, and it is back where it came from.
        game.apply(.jackIn)
        game.go("hall")
        game.apply(.say("WORD1"))
        game.go("safe")
        game.apply(.forget("b"))
        #expect(game.state.echo?.haul.loot == [] && game.loot(at: "side").count == 1)
    }

    @Test func aJobPaysOnce() {
        var game = inside(small(), jobs: [errand()], job: "errand", [leech])
        let payday = game.deliverPrize().payday
        #expect(payday?.job == "errand" && payday?.pay == 100 && payday?.fame == 10)
        #expect(game.state.phase == .desk && game.state.day == 2 && game.state.library.contains("record"))
        #expect(game.isDone(game.world.jobs[0]) && game.state.career.credits == 100)
        // Back to what this is all about.
        #expect(game.state.job == nil && game.scenario.id == "t")

        // The door is still there, but there is nothing left to come for.
        game.apply(.choose("errand"))
        game.apply(.jackIn)
        #expect(!game.holdsRecord("safe"))
        #expect(game.apply(.jackOut).payday == nil && game.state.career.credits == 100)
    }

    @Test func cleanWorkIsWorthMore() {
        var clean = inside(small(), jobs: [errand()], job: "errand", [leech])
        #expect(clean.deliverPrize().payday?.clean == 5)

        var seen = inside(small(), jobs: [errand(ice: sentry)], job: "errand", [leech])
        seen.go("hall", "side")
        #expect(seen.state.run?.isClean == false)
        seen.go("hall", "door")
        #expect(seen.deliverPrize().payday?.clean == 0)
    }

    @Test func newPlacesMakeAName() {
        var game = inside(small())
        game.go("hall", "side", "hall", "door")
        #expect(game.apply(.jackOut).payday?.places == 3)
        #expect(game.state.career.reputation == 3)
        game.apply(.jackIn)
        #expect(game.apply(.jackOut).payday == nil)
        // The same name somewhere else is another place.
        #expect(game.state.career.places == ["t/door", "t/hall", "t/side"])
    }

    @Test func whoeverPaysForTheRecordPays() {
        let rich = small(more: loot)
        var game = inside(rich, [leech])
        #expect(game.deliverPrize().payday?.job == nil)
        // These endings pay nothing, so nothing is said about money.
        #expect(game.state.phase == .verdict && game.apply(.deliver("x")) == [.ended("x")])
    }
}

@Suite struct Jobs {
    @Test func aJobIsAnotherPlace() {
        var game = Game(small(), jobs: [errand(ice: sentry)], seed: 1)
        #expect(game.state.library == ["errand-mail"] && game.document("errand-mail") != nil)
        #expect(game.apply(.choose("errand")).isEmpty && game.scenario.ice.count == 1)
        #expect(game.apply(.choose("errand")).refused && game.apply(.choose("nowhere")).refused)
        game.apply(.jackIn)
        #expect(game.state.run?.ice.count == 1 && game.apply(.choose(nil)).refused)
    }

    @Test func nobodyAsksAStranger() {
        var game = Game(small(), jobs: [errand(needs: 10)], seed: 1)
        #expect(game.state.library.isEmpty && game.apply(.choose("errand")).refused)
        game.become(reputation: 10)
        #expect(game.state.library == ["errand-mail"] && !game.apply(.choose("errand")).refused)
    }

    /// A body lies where it died, not in the same room of another house.
    @Test func bodiesStayInTheirHouse() {
        var game = inside(small(), jobs: [errand(ice: black)], job: "errand", [leech])
        game.go("hall")
        game.apply(.say("WORD1"))
        game.go("safe")
        game.apply(.forget(nil))
        #expect(game.state.echo?.job == "errand" && game.echo != nil && game.state.career.deaths == ["errand": 1])
        game.apply(.choose(nil))
        #expect(game.echo == nil)
        game.apply(.jackIn)
        game.go("hall")
        game.apply(.say("WORD1"))
        game.go("safe")
        #expect(game.state.echo != nil && game.state.deck.isEmpty)
    }

    @Test func theIceGossips() {
        var game = inside(small(), jobs: [errand()], job: "errand", [leech])
        game.deliverPrize()
        #expect(game.state.job == nil && game.state.familiarity(.leech) == .unknown && game.state.seen[.leech] == nil)
        // A bare one counts twice, and one night forgets two.
        var again = inside(small(), jobs: [errand()], job: "errand", [(.leech, .bare, .direct), (.leech, .drift, .direct)])
        again.go("hall", "side")
        again.apply(.use(2, at: "side"))
        again.finish()
        again.go("hall", "door")
        again.deliverPrize()
        #expect(again.state.seen == [.leech: 1])
    }

    @Test func aBadgeMeansNothingElsewhere() {
        var game = Game(small(), jobs: [errand()], seed: 1)
        var state = game.state
        state.library.append("note")
        game = Game(small(), jobs: [errand()], state: state)
        game.apply(.wear("good"))
        game.apply(.build(.lull, .mirror, .delayed))
        var other = game
        game.apply(.jackIn)
        #expect(game.objection(to: .use(1, at: "hall")) == nil)
        other.apply(.choose("errand"))
        other.apply(.jackIn)
        #expect(other.objection(to: .use(1, at: "hall")) == "Nobody here knows that badge.")
    }
}

@Suite struct Shopping {
    @Test func hardwareComesInSteps() {
        var game = Game(small(), seed: 1)
        #expect(game.apply(.buy(.disk)).refused)
        game.become(credits: 10_000, reputation: 100)
        for ware in Ware.hardware {
            var sizes: [Int] = []
            while let offer = game.offer(ware) {
                let before = game.state.career.credits
                #expect(game.apply(.buy(ware)) == [.bought(ware)])
                #expect(game.state.career.credits == before - offer.price)
                sizes.append(offer.to)
            }
            #expect(sizes.count == 3 && sizes == sizes.sorted() && game.apply(.buy(ware)).refused)
        }
        #expect(game.state.hardware.disk == 24 && game.state.hardware.cores == 4 && game.state.hardware.memory == 12)
        #expect(game.state.hardware.gpu == 4)
    }

    @Test func moneyIsNotEnough() {
        var game = Game(small(), seed: 1)
        game.become(credits: 10_000)
        #expect(!game.apply(.buy(.cores)).refused)
        #expect(game.offer(.cores)?.rank == .rumour && game.apply(.buy(.cores)).refused)
        game.become(credits: 599, reputation: 10)
        #expect(game.objection(to: .buy(.cores)) == "You are 1 credits short.")
    }

    @Test func boughtProgramsTakeNoSpaceAndDieWithYou() {
        var game = Game(small(ice: black), seed: 1)
        game.become(credits: 1000, reputation: 100)
        for ware in Ware.programs {
            #expect(game.apply(.buy(ware)) == [.bought(ware)] && game.apply(.buy(ware)).refused)
        }
        #expect(game.diskUsed == 0 && game.state.deck.map(\.id) == [1, 2, 3])
        #expect(game.apply(.rebuild(1, .leech, .bare, .direct)).refused)
        // The first machine can run each of them.
        #expect(game.state.deck.allSatisfy { $0.footprint <= Hardware().memory })
        game.apply(.jackIn)
        game.go("hall")
        game.apply(.say("WORD1"))
        game.go("safe")
        game.apply(.forget(nil))
        #expect(game.state.deck.isEmpty && Ware.programs.allSatisfy { game.offer($0) != nil })
        #expect(game.state.echo?.programs.count == 3)
    }

    @Test func theMachineOutlivesYou() {
        var game = Game(small(ice: black), seed: 1)
        game.become(credits: 500)
        game.apply(.buy(.memory))
        game.apply(.jackIn)
        game.go("hall")
        game.apply(.say("WORD1"))
        game.go("safe")
        game.apply(.forget(nil))
        #expect(game.state.hardware.memory == 8 && game.state.career.credits == 300)
    }

    /// Money buys speed and choice. It never buys silence.
    @Test func nothingMakesYouQuieter() {
        for (payload, mask) in [(Payload.breaker, Mask.bare), (.breaker, .drift), (.leech, .bare)] {
            var plain = Game(small(), seed: 1), fitted = plain
            fitted.become(credits: 10_000, reputation: 100)
            for ware in Ware.hardware { while !fitted.apply(.buy(ware)).refused {} }
            func noise(_ game: inout Game) -> Int {
                game.apply(.build(payload, mask, .direct))
                game.apply(.jackIn)
                return game.forecast(game.state.deck[0], at: "safe").noise
            }
            #expect(noise(&plain) == noise(&fitted))
        }
    }

    @Test func ranksGoUp() {
        #expect([0, 9, 10, 29, 30, 60, 500].map { Rank(reputation: $0) } == [.nobody, .nobody, .rumour, .rumour, .name, .legend, .legend])
        #expect(Rank.legend.next == nil && Rank.nobody.next == .rumour)
    }
}

@Suite struct OldCareers {
    /// What a save from version 0.2.0 looks like: no career, no job, no haul.
    private func old(_ state: GameState) throws -> GameState {
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        json["career"] = nil
        json["job"] = nil
        for key in ["run", "echo"] {
            guard var part = json[key] as? [String: Any] else { continue }
            part["haul"] = nil
            part["job"] = nil
            json[key] = part
        }
        return try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func theyStartWithNothing() throws {
        var game = inside(small(ice: black), [leech])
        #expect(try old(game.state).run?.haul == Haul())
        game.go("hall")
        game.apply(.say("WORD1"))
        game.go("safe")
        game.apply(.forget(nil))
        let state = try old(game.state)
        #expect(state.career == Career() && state.job == nil && state.echo?.haul == Haul())

        // Whoever died before there were several jobs died on this one, and there is new mail.
        let again = Game(small(ice: black), jobs: [errand()], state: state)
        #expect(again.state.career.deaths == ["t": 1] && again.state.library.contains("errand-mail") && again.echo != nil)
        // Only once.
        #expect(Game(small(ice: black), jobs: [errand()], state: again.state).state == again.state)
    }

    @Test func aJobThatIsGoneSendsYouHome() {
        let game = inside(small(), jobs: [errand()], job: "errand")
        let home = Game(small(), state: game.state)
        #expect(home.state.phase == .desk && home.state.job == nil && home.state.run == nil)
    }
}
