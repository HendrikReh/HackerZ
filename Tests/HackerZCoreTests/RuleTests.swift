import Foundation
import Testing
@testable import HackerZCore

@Suite struct Programs {
    @Test func sizesAddUpAndGiftsAreFree() {
        #expect(Program(id: 1, .breaker, .drift, .relay).size == 6)
        #expect(Program(id: 1, .lull, .bare, .direct).size == 2)
        #expect(Program(id: 1, .breaker, .drift, .relay, isGift: true).size == 0)
    }

    @Test func deckMemoryIsLimited() {
        var game = Game(small(), seed: 1)
        for _ in 0..<4 { #expect(!game.apply(.build(.breaker, .bare, .direct)).refused) }
        #expect(game.apply(.build(.lull, .bare, .direct)).refused)
        game.apply(.scrap(1))
        #expect(!game.apply(.build(.lull, .bare, .direct)).refused)
    }

    @Test func aWorkshopMemoryMakesRoom() {
        #expect(Game(small(memories: true), seed: 1).deckMemory == 14)
        #expect(Game(small(), seed: 1).deckMemory == 12)
    }

    @Test func masksTradeTimeForNoise() {
        let game = inside(small())
        let bare = game.forecast(Program(id: 1, .breaker, .bare, .direct), at: "safe")
        let drift = game.forecast(Program(id: 1, .breaker, .drift, .direct), at: "safe")
        #expect(bare.time == 2 && bare.noise == 14)
        #expect(drift.time == 4 && drift.noise == 7)
    }

    @Test func badgesOnlyHelpWhereStaffMayGo() {
        let game = inside(small())
        let mirror = Program(id: 1, .breaker, .mirror, .direct)
        #expect(game.forecast(mirror, at: "hall").noise == 5)
        #expect(game.forecast(mirror, at: "safe").noise == 14)
        #expect(!game.forecast(mirror, at: "safe").dependsOnBadge)
    }

    @Test func forecastMatchesWhatHappens() {
        var game = inside(small(), [(.breaker, .drift, .direct)])
        game.apply(.move("hall"))
        let plan = game.forecast(game.program(1)!, at: "safe")
        let before = game.state.run!
        game.apply(.use(1, at: "safe"))
        #expect(game.state.run!.tick - before.tick == plan.time)
        #expect(game.state.run!.trace - before.trace == plan.time + plan.noise)
    }
}

@Suite struct Learning {
    @Test func partsAreNotedThenProfiledThenBlocked() {
        #expect([0, 2, 3, 4, 5, 6, 7, 20].map { Familiarity(uses: $0) }
            == [.unknown, .unknown, .noted, .noted, .profiled, .profiled, .blocked, .blocked])
    }

    @Test func goingBareTeachesTwiceAsMuch() {
        var bare = inside(small(), [(.breaker, .bare, .direct)])
        bare.apply(.move("hall"))
        bare.apply(.use(1, at: "safe"))
        #expect(bare.state.seen == [.breaker: 2])

        var drift = inside(small(), [(.breaker, .drift, .direct)])
        drift.apply(.move("hall"))
        drift.apply(.use(1, at: "safe"))
        #expect(drift.state.seen == [.breaker: 1, .drift: 1])
    }

    @Test func knownPartsAreLouderAndBlockedPartsRefuse() {
        var game = inside(small(), [(.breaker, .bare, .direct)])
        game.apply(.move("hall"))
        let program = game.program(1)!
        var state = game.state
        state.seen = [.breaker: 3]
        #expect(Game(game.scenario, state: state).forecast(program, at: "safe").noise == 21)
        state.seen = [.breaker: 7]
        #expect(Game(game.scenario, state: state).objection(to: .use(1, at: "safe")) != nil)
    }

    @Test func theIceForgetsALittleEveryNight() {
        var game = Game(small(), seed: 1)
        var state = game.state
        state.seen = [.breaker: 7, .drift: 1]
        game = Game(game.scenario, state: state)
        game.apply(.sleep)
        #expect(game.state.seen == [.breaker: 5])
    }
}

@Suite struct Moving {
    @Test func locksAndOneWayDoors() {
        var game = inside(small())
        #expect(game.objection(to: .move("safe")) == "That door only opens from the other side.")
        game.apply(.move("hall"))
        #expect(game.objection(to: .move("safe")) == "Locked.")
        #expect(game.objection(to: .move("side")) == nil)
    }

    @Test func refusedActionsChangeNothing() {
        var game = inside(small(), [(.leech, .bare, .direct)])
        let before = game.state
        let nonsense: [Action] = [.move("safe"), .move("nowhere"), .use(9, at: "hall"), .use(1, at: "hall"), .browse, .say("x"),
                                  .sleep, .jackIn, .build(.lull, .bare, .direct), .forget(nil), .deliver("x"), .read("record")]
        for action in nonsense { #expect(game.apply(action).refused, "\(action)") }
        #expect(game.state == before)
    }

    @Test func browsingFindsTextsOnce() {
        var game = inside(small())
        game.apply(.move("hall"))
        game.apply(.move("side"))
        #expect(game.apply(.browse).contains(.found(["note"])))
        #expect(game.knownIdentities.count == 2)
        #expect(game.apply(.browse).refused)
    }
}

@Suite struct Vault {
    @Test func phraseFollowsTheCalendarAndForgivesSpelling() {
        let vault = small().vault
        #expect(vault.phrase(on: 1) == "WORD1" && vault.phrase(on: 3) == "WORD2")
        #expect(vault.accepts(" word 1", on: 1) && vault.accepts("Word-1", on: 2))
        #expect(!vault.accepts("WORD1", on: 3) && !vault.accepts("", on: 1))
    }

    @Test func rightPhraseIsSilentWrongPhraseIsNot() {
        var game = inside(small())
        game.apply(.move("hall"))
        #expect(game.apply(.say("nope")).contains(.phraseRejected))
        #expect(game.state.run!.trace == 2 + Balance.wrongPhraseNoise)
        #expect(game.apply(.say("word1")).contains(.unlocked("safe")))
        #expect(game.state.run!.trace == 3 + Balance.wrongPhraseNoise)
    }

    @Test func theRecordNeedsALeech() {
        var game = inside(small(), [(.leech, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        game.apply(.move("safe"))
        #expect(game.apply(.browse).refused)
        #expect(game.apply(.use(1, at: "safe")).contains(.recordTaken))
        game.apply(.move("door"))
        #expect(game.apply(.jackOut).contains(.jackedOut("door", withRecord: true)))
        #expect(game.state.phase == .verdict && game.state.library.contains("record"))
        #expect(game.apply(.deliver("x")) == [.ended("x")])
        #expect(game.state.phase == .epilogue && game.options().isEmpty)
    }
}

@Suite struct Deliveries {
    @Test func relayReachesOneFurther() {
        let game = inside(small(), [(.breaker, .bare, .relay), (.breaker, .bare, .direct)])
        // The one-way door still carries a signal, so the safe is next door. The side room is two away.
        #expect(game.objection(to: .use(2, at: "safe")) == nil)
        #expect(game.objection(to: .use(2, at: "side")) == "Out of reach.")
        #expect(game.objection(to: .use(1, at: "side")) == "Nothing to break there.")
    }

    @Test func delayedProgramsGoOffLaterWithoutYou() {
        var game = inside(small(), [(.leech, .bare, .delayed)])
        game.apply(.move("hall"))
        game.apply(.move("side"))
        #expect(game.apply(.use(1, at: "side")).contains { if case .planted = $0 { true } else { false } })
        game.apply(.move("hall"))
        #expect(!game.state.library.contains("note"))
        #expect(game.apply(.move("door")).contains(.found(["note"])))
    }

    @Test func aDelayedLullIsATrap() {
        let pacing = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall"]}"#
        var game = inside(small(ice: pacing), [(.lull, .bare, .delayed)])
        game.apply(.use(1, at: "hall"))
        #expect(game.state.run!.charges.count == 1)
        let events = game.apply(.wait)
        #expect(events.contains(.iceSlept("guard", ticks: Balance.sentrySleep)))
        #expect(game.state.run!.charges.isEmpty && !game.state.run!.ice[0].isAwake)
    }
}

@Suite struct Guards {
    @Test func patrolsFollowTheirRouteAtTheirPace() {
        let pacing = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall"]}"#
        var game = inside(small(ice: pacing))
        var seen: [NodeID] = []
        for _ in 0..<6 { game.apply(.wait); seen.append(game.state.run!.ice[0].position) }
        #expect(seen == ["side", "hall", "hall", "side", "side", "hall"])
    }

    @Test func aSentryReportsYouOnceAndIsThenBusy() {
        var game = inside(small(ice: sentry))
        game.apply(.move("hall"))
        let events = game.apply(.move("side"))
        #expect(events.filter { $0 == .caught(by: "guard") }.count == 1)
        #expect(game.state.run!.trace == 2 + Balance.sentryContactNoise)
        #expect(!game.apply(.wait).contains(.caught(by: "guard")))
    }

    @Test func noiseBringsSentriesOver() {
        var game = inside(small(ice: sentry), [(.breaker, .bare, .direct)])
        let events = game.apply(.use(1, at: "safe"))
        #expect(events.contains(.iceHeard("guard", at: "safe")))
        game.apply(.wait); game.apply(.wait); game.apply(.wait); game.apply(.wait)
        #expect(game.state.run!.ice[0].position == "safe")
        for _ in 0..<12 { game.apply(.wait) }
        #expect(game.state.run!.ice[0].position == "side")
    }

    @Test func quietWorkDoesNot() {
        var game = inside(small(ice: sentry), [(.breaker, .drift, .direct)])
        #expect(!game.apply(.use(1, at: "safe")).contains { if case .iceHeard = $0 { true } else { false } })
    }

    @Test func sleepingBlackIceIsHarmlessUntilItWakes() {
        var game = inside(small(ice: black), [(.lull, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        game.apply(.use(1, at: "safe"))
        #expect(!game.apply(.move("safe")).contains { if case .flatlined = $0 { true } else { false } })
        #expect(game.state.phase == .run)
        game.apply(.wait)
        game.apply(.wait)
        #expect(game.state.phase == .flatline)
    }

    @Test func forecastOfTheNextStepIsRight() {
        let pacing = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall","safe","hall"]}"#
        var game = inside(small(ice: pacing), [(.breaker, .bare, .direct)])
        for turn in 0..<30 {
            let ice = game.state.run!.ice[0]
            let due = game.ticksUntilStep(of: ice) == 1 ? game.nextStep(of: ice) : nil
            game.apply(turn == 7 && game.objection(to: .use(1, at: "safe")) == nil ? .use(1, at: "safe") : .wait)
            guard turn != 7, case .patrol = ice.mode else { continue }
            #expect(game.state.run!.ice[0].position == due ?? ice.position)
        }
    }

    @Test func wrongBadgesGetFlagged() {
        var game = Game(small(), seed: 1)
        game.apply(.jackIn)
        for node in ["hall", "side"] { game.apply(.move(node)) }
        game.apply(.browse)
        for node in ["hall", "door"] { game.apply(.move(node)) }
        game.apply(.jackOut)
        // A fresh text in the side room gives the Leech something to do.
        var scenario = game.scenario
        scenario.documents.append(.init(id: "more", title: "", sender: "", place: "side", fromDay: 1, untilDay: nil, body: "b"))
        for (badge, noise, flagged) in [("good", 3, false), ("bad", 12, true)] {
            var trial = Game(scenario, state: game.state)
            trial.apply(.wear(badge))
            trial.apply(.build(.leech, .mirror, .direct))
            trial.apply(.jackIn)
            trial.apply(.move("hall"))
            trial.apply(.move("side"))
            let id = trial.state.deck[0].id
            #expect(trial.forecast(trial.state.deck[0], at: "side").noise == 3)
            #expect(trial.apply(.use(id, at: "side")).contains(.noise(noise, at: "side")))
            #expect(trial.state.flagged.contains(badge) == flagged)
        }
    }
}

@Suite struct EndOfTheLine {
    /// Waits until the trace is full.
    func lockedDown() -> Game {
        var game = inside(small(ice: black))
        while game.state.phase == .run, !game.state.run!.isLockedDown { game.apply(.wait) }
        return game
    }

    @Test func lockdownClosesExitsAndReleasesTheBlackIce() {
        var game = lockedDown()
        #expect(game.state.run!.trace >= 100)
        #expect(game.state.run!.ice[0].mode == .hunt)
        #expect(game.exitIsOpen("door"))
        // It is one step away through the one-way door.
        #expect(game.apply(.wait).contains(.flatlined(by: "black", at: "door")))
    }

    @Test func exitsCloseOnTime() {
        var game = inside(small())
        while !game.state.run!.isLockedDown { game.apply(.wait) }
        #expect(game.ticksUntilClosed("door") == 5)
        for _ in 0..<4 { game.apply(.wait) }
        #expect(game.exitIsOpen("door"))
        #expect(game.apply(.wait).contains(.exitClosed("door")))
        #expect(game.apply(.jackOut).refused)
    }

    /// Dies next to the safe with a Breaker in the deck.
    func dead() -> Game {
        var game = inside(small(ice: black, memories: true), [(.breaker, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        game.apply(.move("safe"))
        return game
    }

    @Test func dyingCostsAMemoryAndADay() {
        var game = dead()
        #expect(game.state.phase == .flatline)
        #expect(game.apply(.forget(nil)).refused)
        let events = game.apply(.forget("a"))
        #expect(events.contains(.rebooted(version: 2, lost: "a")) && events.contains(.dayPassed(2)))
        #expect(game.state.memories == ["b"] && game.state.deck.isEmpty && game.state.phase == .desk)
        #expect(game.state.echo == Echo(node: "safe", version: 1, memory: "a", programs: [Program(id: 1, .breaker, .bare, .direct)]))
    }

    @Test func theIceRemembersAcrossDeaths() {
        var game = inside(small(ice: black, memories: true), [(.breaker, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.use(1, at: "safe"))
        game.apply(.use(1, at: "safe"))
        #expect(game.state.seen[.breaker] == 4)
        game.apply(.move("safe"))
        game.apply(.forget("a"))
        #expect(game.state.seen[.breaker] == 2)
    }

    @Test func reachingYourEchoBringsTheMemoryBack() {
        var game = dead()
        game.apply(.forget("a"))
        // The same place without the ICE, so that it can be reached.
        game = Game(small(memories: true), state: game.state)
        game.apply(.jackIn)
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        #expect(game.apply(.move("safe")).contains(.echoReached(version: 1, memory: "a")))
        #expect(Set(game.state.memories) == ["a", "b"] && game.state.echo == nil)
        #expect(game.state.deck.map(\.isGift) == [true])
    }

    @Test func dyingAgainLosesTheOldEcho() {
        var game = dead()
        game.apply(.forget("a"))
        game.apply(.jackIn)
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        // Reaching the safe reaches the echo, but the ICE is faster.
        game.apply(.move("safe"))
        #expect(game.apply(.forget("b")).contains(.echoLost(memory: "a")))
        #expect(game.state.memories.isEmpty && game.state.version == 3)
        #expect(game.state.echo?.memory == "b")
    }
}

@Suite struct Saving {
    @Test func aSavedGameContinuesExactly() throws {
        var game = inside(small(ice: "\(sentry),\(black)", memories: true), [(.breaker, .drift, .direct), (.lull, .bare, .delayed)])
        game.apply(.move("hall"))
        game.apply(.use(2, at: "hall"))
        game.apply(.use(1, at: "safe"))
        let copy = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(game.state))
        #expect(copy == game.state)
        var other = Game(game.scenario, state: copy)
        for action in [Action.wait, .use(1, at: "safe"), .wait, .move("door")] {
            #expect(game.apply(action) == other.apply(action))
        }
        #expect(game.state == other.state)
    }

    @Test func theSameSeedPlaysTheSame() {
        let loop = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","safe","side","hall","safe"]}"#
        func start(_ seed: UInt64) -> [Ice] {
            var game = Game(small(ice: loop), seed: seed)
            game.apply(.jackIn)
            return game.state.run!.ice
        }
        #expect(start(5) == start(5))
    }
}
