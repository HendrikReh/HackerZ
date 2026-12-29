import Foundation
import Testing
@testable import HackerZCore

@Suite struct Programs {
    @Test func sizesAddUpAndGiftsAreFree() {
        #expect(Program(id: 1, .breaker, .drift, .relay).size == 6)
        #expect(Program(id: 1, .lull, .bare, .direct).size == 2)
        let gift = Program(id: 1, .breaker, .drift, .relay, isGift: true)
        #expect(gift.size == 0 && gift.footprint == 6)
    }

    @Test func theDiskIsLimited() {
        var game = Game(small(), seed: 1)
        for _ in 0..<4 { #expect(!game.apply(.build(.breaker, .bare, .direct)).refused) }
        #expect(game.apply(.build(.lull, .bare, .direct)).refused)
        game.apply(.scrap(1))
        #expect(!game.apply(.build(.lull, .bare, .direct)).refused)
    }

    @Test func aFinishedProgramCanBeChanged() {
        var game = Game(small(), seed: 1)
        for _ in 0..<4 { game.apply(.build(.breaker, .bare, .direct)) }
        // The disk is full, so only something of the same size or smaller fits.
        #expect(game.apply(.rebuild(2, .breaker, .drift, .direct)).refused)
        #expect(game.apply(.rebuild(2, .breaker, .bare, .direct)).refused)
        #expect(game.apply(.rebuild(9, .lull, .bare, .direct)).refused)
        #expect(!game.apply(.rebuild(2, .leech, .drift, .direct)).refused)
        #expect(game.state.deck.map(\.id) == [1, 2, 3, 4])
        #expect(game.program(2) == Program(id: 2, .leech, .drift, .direct))
        game.apply(.jackIn)
        #expect(game.apply(.rebuild(2, .lull, .bare, .direct)).refused)
    }

    @Test func aWorkshopMemoryMakesRoom() {
        #expect(Game(small(memories: true), seed: 1).disk == 14)
        #expect(Game(small(), seed: 1).disk == 12)
    }

    @Test func masksTradeTimeForNoise() {
        let game = inside(small())
        let bare = game.forecast(Program(id: 1, .breaker, .bare, .direct), at: "safe")
        let drift = game.forecast(Program(id: 1, .breaker, .drift, .direct), at: "safe")
        // Two locks at 7 units each.
        #expect(bare.time == 14 && bare.noise == 14 && bare.results == 2)
        #expect(drift.time == 21 && drift.noise == 7)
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
        game.finish()
        #expect(game.state.run!.tick - before.tick == plan.time)
        let clock = (before.tick + 1...game.state.run!.tick).count { game.leavesTrace($0) }
        #expect(game.state.run!.trace - before.trace == clock + plan.noise * plan.results)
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
        bare.wait(for: 7)
        #expect(bare.state.seen == [.breaker: 2])

        var drift = inside(small(), [(.breaker, .drift, .direct)])
        drift.apply(.move("hall"))
        drift.apply(.use(1, at: "safe"))
        drift.wait(for: 11)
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
                                  .stop(1), .sleep, .jackIn, .build(.lull, .bare, .direct), .forget(nil), .deliver("x"), .read("record")]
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
        // The clock itself adds one point every second tick.
        #expect(game.state.run!.trace == 1 + Balance.wrongPhraseNoise)
        #expect(game.apply(.say("word1")).contains(.unlocked("safe")))
        #expect(game.state.run!.trace == 1 + Balance.wrongPhraseNoise)
    }

    @Test func theRecordNeedsALeech() throws {
        var game = inside(small(), [(.leech, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        game.apply(.move("safe"))
        #expect(game.apply(.browse).refused)
        #expect(!game.apply(.use(1, at: "safe")).contains(.recordTaken))
        #expect(game.finish().contains(.recordTaken))
        game.apply(.move("door"))
        let last = try #require(game.state.run)
        #expect(game.apply(.jackOut).contains(.jackedOut("door", withRecord: true)))
        #expect(game.state.escape == Escape(exit: "door", ticks: last.tick, trace: last.trace))
        #expect(game.state.phase == .verdict && game.state.library.contains("record"))
        #expect(game.apply(.deliver("x")) == [.ended("x")])
        #expect(game.state.phase == .epilogue && game.options() == [.city(.resume)])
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

    @Test func plantedProgramsWorkWithoutYou() {
        for (delivery, isFound) in [(Delivery.delayed, true), (.direct, false)] {
            var game = inside(small(), [(.leech, .bare, delivery)])
            game.apply(.move("hall"))
            game.apply(.move("side"))
            game.apply(.use(1, at: "side"))
            #expect(game.stopped(byMovingTo: "hall").isEmpty == isFound)
            let events = game.apply(.move("hall"))
            #expect(events.contains(.found(["note"])) == isFound)
            #expect(events.contains(.stopped(game.program(1)!, at: "side")) == !isFound)
            #expect(game.state.run!.running.isEmpty)
        }
    }

    @Test func aDelayedLullIsATrap() {
        let pacing = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall"]}"#
        var game = inside(small(ice: pacing), [(.lull, .bare, .delayed)])
        game.apply(.use(1, at: "hall"))
        #expect(game.state.run!.running.map(\.stage) == [.waiting])
        #expect(game.ticksLeft.isEmpty)
        let events = game.apply(.wait)
        #expect(events.contains(.iceSlept("guard", ticks: Balance.sentrySleep)))
        #expect(game.state.run!.running.map(\.stage) == [.holding] && !game.state.run!.ice[0].isAwake)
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
        #expect(game.state.run!.trace == 1 + Balance.sentryContactNoise)
        #expect(!game.apply(.wait).contains(.caught(by: "guard")))
    }

    @Test func noiseBringsSentriesOver() {
        var game = inside(small(ice: sentry), [(.breaker, .bare, .direct)])
        #expect(!game.apply(.use(1, at: "safe")).contains(.iceHeard("guard", at: "safe")))
        #expect(game.wait(for: 6).contains(.iceHeard("guard", at: "safe")))
        game.apply(.stop(1))
        game.wait(for: 4)
        #expect(game.state.run!.ice[0].position == "safe")
        for _ in 0..<12 { game.apply(.wait) }
        #expect(game.state.run!.ice[0].position == "side")
    }

    @Test func quietWorkDoesNot() {
        var game = inside(small(ice: sentry), [(.breaker, .drift, .direct)])
        game.apply(.use(1, at: "safe"))
        let events = game.finish()
        #expect(events.contains(.unlocked("safe")))
        #expect(!events.contains { if case .iceHeard = $0 { true } else { false } })
    }

    @Test func sleepingBlackIceIsHarmlessUntilItWakes() {
        var game = inside(small(ice: black), [(.lull, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.say("word1"))
        game.apply(.use(1, at: "safe"))
        #expect(!game.apply(.move("safe")).contains { if case .flatlined = $0 { true } else { false } })
        // Two of its ticks are gone: one to start the Lull, one to walk in.
        game.wait(for: Balance.blackSleep - 3)
        #expect(game.state.phase == .run)
        game.apply(.wait)
        #expect(game.state.phase == .flatline)
    }

    @Test func forecastOfTheNextStepIsRight() {
        let pacing = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall","safe","hall"]}"#
        var game = inside(small(ice: pacing), [(.breaker, .bare, .direct)])
        for turn in 0..<30 {
            let ice = game.state.run!.ice[0]
            let due = game.ticksUntilStep(of: ice) == 1 ? game.nextStep(of: ice) : nil
            let events = game.apply(turn == 7 && game.objection(to: .use(1, at: "safe")) == nil ? .use(1, at: "safe") : .wait)
            // Noise changes its mind in the middle of a tick.
            let isDisturbed = events.contains { if case .iceHeard = $0 { true } else { false } }
            guard !isDisturbed, case .patrol = ice.mode else { continue }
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
            trial.apply(.use(id, at: "side"))
            #expect(trial.finish().contains(.noise(noise, at: "side")))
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
        #expect(game.state.echo == Echo(node: "safe", version: 1, memory: "a", programs: [Program(id: 1, .breaker, .bare, .direct)], job: nil, haul: Haul()))
    }

    @Test func theIceRemembersAcrossDeaths() {
        var game = inside(small(ice: black, memories: true), [(.breaker, .bare, .direct)])
        game.apply(.move("hall"))
        game.apply(.use(1, at: "safe"))
        game.finish()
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
        // Free programs would be free to turn into anything.
        game.apply(.move("door"))
        game.apply(.jackOut)
        #expect(game.state.phase == .desk)
        #expect(game.apply(.rebuild(game.state.deck[0].id, .leech, .bare, .direct)).refused)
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

@Suite struct Computing {
    /// Standing in the hall, next to the safe and the side room, on a better machine.
    func hall(cores: Int = 1, memory: Int = 6, ice: String = "", _ programs: [(Payload, Mask, Delivery)]) -> Game {
        var game = inside(small(ice: ice), programs)
        game.apply(.move("hall"))
        var state = game.state
        state.hardware.cores = cores
        state.hardware.memory = memory
        return Game(game.scenario, state: state)
    }

    @Test(arguments: [(1, 14), (2, 7), (4, 4), (7, 2)]) func moreCoresAreFasterButNotQuieter(cores: Int, ticks: Int) {
        var game = hall(cores: cores, [(.breaker, .bare, .direct)])
        let plan = game.forecast(game.program(1)!, at: "safe")
        #expect(plan.time == ticks && plan.noise == 14)
        let before = game.state.run!.tick
        game.apply(.use(1, at: "safe"))
        game.finish()
        #expect(game.state.run!.locks["safe"] == 0 && game.state.run!.tick - before == ticks)
    }

    @Test func runningProgramsShareTheCores() {
        var game = hall(memory: 9, [(.breaker, .bare, .direct), (.leech, .bare, .relay)])
        #expect(game.objection(to: .use(2, at: "side")) == nil)
        let alone = game.forecast(game.program(1)!, at: "safe").time
        game.apply(.use(2, at: "side"))
        // The Leech needs 3 units and has 2 left. Until it is done, each gets half a core.
        #expect(alone == 14 && game.forecast(game.program(1)!, at: "safe").time == 16)
        #expect(game.ticksLeft == [2: 2])
    }

    @Test func memoryLimitsWhatRunsAtTheSameTime() {
        var game = hall([(.breaker, .drift, .direct), (.lull, .bare, .delayed), (.lull, .bare, .direct)])
        game.apply(.use(1, at: "safe"))
        #expect(game.memoryUsed == 4)
        #expect(game.objection(to: .use(2, at: "hall")) == "Needs 3 memory, 2 is free.")
        #expect(game.objection(to: .use(1, at: "safe")) == "Already running.")
        #expect(game.objection(to: .use(3, at: "safe")) == nil)
        #expect(game.apply(.stop(1)) == [.stopped(game.program(1)!, at: "safe")])
        #expect(game.memoryUsed == 0 && game.objection(to: .use(2, at: "hall")) == nil)
    }

    @Test func aBreakerKeepsWhatItHasOpened() {
        var game = hall([(.breaker, .bare, .direct)])
        game.apply(.use(1, at: "safe"))
        #expect(game.wait(for: 6).contains(.lockWeakened("safe", left: 1)))
        game.apply(.move("side"))
        #expect(game.state.run!.running.isEmpty && game.state.run!.locks["safe"] == 1)
    }

    @Test func aLullCoversABreaker() {
        for isCovered in [false, true] {
            var game = hall(ice: sentry, [(.breaker, .bare, .direct), (.lull, .bare, .direct)])
            game.apply(.use(1, at: "safe"))
            game.wait(for: 3)
            if isCovered { game.apply(.use(2, at: "safe")) } else { game.apply(.wait) }
            #expect(game.forecast(game.program(1)!, at: "safe").isCovered == isCovered)
            let trace = game.state.run!.trace
            let events = game.wait(for: 2)
            let noise = isCovered ? 7 : 14
            #expect(events.contains(.noise(noise, at: "safe")))
            #expect(events.contains(.iceHeard("guard", at: "safe")) == !isCovered)
            // Without cover, the guard is in the hall in the same tick. With it, there is only the noise itself.
            #expect(game.state.run!.trace == trace + 1 + noise + (isCovered ? 0 : Balance.sentryContactNoise))
        }
    }

    @Test func aLeechSlipsThroughBehindABreaker() {
        var game = hall([(.breaker, .bare, .direct), (.leech, .bare, .direct)])
        #expect(game.objection(to: .use(2, at: "safe")) == "Out of reach.")
        game.apply(.use(1, at: "safe"))
        #expect(game.objection(to: .use(2, at: "safe")) == nil)
        // Waiting takes memory, but no computing time.
        game.apply(.use(2, at: "safe"))
        #expect(game.ticksLeft == [1: 12, 2: 12 + Balance.recordWork])
        #expect(game.finish().contains(.recordTaken))
        #expect(game.state.run!.position == "hall" && game.state.run!.hasRecord)
    }

    @Test func aLeechDoesNotWaitForNothing() {
        var game = hall([(.breaker, .bare, .direct), (.leech, .bare, .direct)])
        game.apply(.use(1, at: "safe"))
        game.apply(.use(2, at: "safe"))
        game.apply(.stop(1))
        #expect(game.apply(.wait).contains(.fizzled(game.program(2)!, at: "safe")))
    }

    @Test func thePhraseMakesABreakerPointless() {
        var game = hall([(.breaker, .bare, .direct)])
        game.apply(.use(1, at: "safe"))
        game.apply(.say("word1"))
        let events = game.finish()
        #expect(events.contains(.fizzled(game.program(1)!, at: "safe")))
        #expect(!events.contains { if case .noise = $0 { true } else { false } })
    }

    @Test func stoppingALullWakesTheIce() {
        var game = hall(ice: sentry, [(.lull, .bare, .direct)])
        game.apply(.use(1, at: "side"))
        #expect(!game.state.run!.ice[0].isAwake && game.memoryUsed == 2)
        #expect(game.apply(.stop(1)).contains(.iceWoke("guard")))
        #expect(game.state.run!.ice[0].isAwake)
    }

    @Test func aLullEndsWhenTheIceWakes() {
        var game = hall(ice: sentry, [(.lull, .bare, .direct)])
        game.apply(.use(1, at: "side"))
        let left = game.ticksLeft[1]!
        #expect(left == Balance.sentrySleep - 1)
        let events = game.wait(for: left)
        #expect(events.contains(.faded(game.program(1)!, at: "side")) && events.contains(.iceWoke("guard")))
    }

    /// What the widgets promise has to come true.
    @Test func theOutlookIsRight() {
        var game = hall(cores: 2, memory: 9, ice: sentry, [(.breaker, .drift, .direct), (.leech, .bare, .direct), (.lull, .bare, .direct)])
        game.apply(.use(1, at: "safe"))
        game.apply(.use(2, at: "safe"))
        game.apply(.use(3, at: "side"))
        let before = game.state, promised = game.upcoming(), left = game.ticksLeft
        #expect(game.state == before)
        #expect(!promised.contains { if case .iceMoved = $0.event { true } else { false } }, "Nobody here remembers the stairwell.")
        var seen: [Upcoming] = []
        for tick in 1...12 {
            for event in game.apply(.wait) where promised.contains(where: { $0.event == event }) { seen.append(Upcoming(ticks: tick, event: event)) }
            for (id, ticks) in left { #expect(game.state.run!.running.contains { $0.id == id } == (tick < ticks), "program \(id), tick \(tick)") }
        }
        #expect(seen == promised && promised.contains { $0.event == .recordTaken })
    }

    /// The guard walks into a trap in the hall. Only those who remember the stairwell may know beforehand.
    @Test func theOutlookKeepsSecrets() {
        let pacing = #"{"id":"guard","name":"G","kind":"sentry","loop":["side","hall"]}"#
        var game = inside(small(ice: pacing), [(.lull, .bare, .delayed)])
        game.apply(.use(1, at: "hall"))
        #expect(game.upcoming().isEmpty)
        let events = game.wait(for: 12)
        #expect(events.contains(.iceSlept("guard", ticks: Balance.sentrySleep)) && events.contains(.iceWoke("guard")))
    }
}

@Suite struct Saving {
    /// Saves from the first version know neither hardware nor running programs.
    @Test func oldSavesStillLoad() throws {
        let game = inside(small(), [(.breaker, .bare, .direct)])
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(game.state)) as? [String: Any])
        json["hardware"] = nil
        json["escape"] = nil
        var run = try #require(json["run"] as? [String: Any])
        run["running"] = nil
        run["charges"] = [] as [Any]
        json["run"] = run
        #expect(try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json)) == game.state)
    }

    @Test func aSavedGameContinuesExactly() throws {
        var game = inside(small(ice: "\(sentry),\(black)", memories: true), [(.breaker, .bare, .direct), (.lull, .bare, .delayed)])
        game.apply(.move("hall"))
        game.apply(.use(2, at: "hall"))
        game.apply(.use(1, at: "safe"))
        let copy = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(game.state))
        #expect(copy == game.state)
        var other = Game(game.scenario, state: copy)
        #expect(copy.run!.running.count == 2)
        for action in [Action.wait, .stop(2), .wait, .move("door")] {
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
