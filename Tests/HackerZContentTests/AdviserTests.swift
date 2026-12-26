import AVFAudio
import Synchronization
import Testing
@testable import HackerZContent
import HackerZCore

/// Whole playthroughs, by route and seed. Finding the way takes seconds, so the tests share them.
private enum Played {
    static let quiet = play(.quiet, 3), loud = play(.loud, 4), doomed = play(.doomed, 6)

    private static func play(_ route: Route, _ count: Int) -> [Player] {
        guard let scenario = try? Contract.record026() else { return [] }
        let games = Mutex([Int: Player]())
        DispatchQueue.concurrentPerform(iterations: count) { index in
            let player = route.play(scenario, seed: UInt64(index + 1)).player
            games.withLock { $0[index] = player }
        }
        return games.withLock { games in (0..<count).compactMap { games[$0] } }
    }
}

func play(_ route: Route, _ seed: UInt64) -> Player {
    let all = switch route { case .quiet: Played.quiet; case .loud: Played.loud; case .doomed: Played.doomed }
    return all[Int(seed) - 1]
}

/// Does whatever comes to mind, for many days. Gets into most kinds of trouble.
func playClumsily(_ scenario: Scenario, _ seed: UInt64, _ follow: ([Event], Game) -> Void) {
    var game = Game(scenario, seed: seed), random = SplitMix64(seed: seed &* 7919)
    for _ in 0..<400 where game.state.phase != .epilogue {
        var options = game.options()
        // Mostly go and use things. Leaving right away teaches nothing.
        if game.state.phase == .run, Int.random(in: 0..<12, using: &random) > 0 { options.removeAll { $0 == .jackOut } }
        if game.state.phase == .desk, Int.random(in: 0..<3, using: &random) > 0 { options = game.state.deck.count < 4 ? options.filter { $0 != .jackIn && $0 != .sleep } : [.jackIn] }
        if game.objection(to: .say("")) == nil, Int.random(in: 0..<4, using: &random) == 0 { options = [.say("wrong")] }
        guard let action = options.randomElement(using: &random) ?? game.options().randomElement(using: &random) else { break }
        let events = game.apply(action)
        follow(events, game)
    }
}

@Suite struct Advice {
    let scenario: Scenario
    init() throws { scenario = try Contract.record026() }

    private struct Remark { let line: Adviser.Line, game: Game, action: Int }

    /// Everything that is said during a playthrough.
    private func listen(to player: Player) -> [Remark] {
        var game = player.start, adviser = Adviser(), all: [Remark] = []
        for (index, action) in player.actions.enumerated() {
            if let line = adviser.react(to: game.apply(action), in: game) { all.append(Remark(line: line, game: game, action: index)) }
        }
        return all
    }

    @Test(arguments: [1, 2, 3, 4, 5, 6] as [UInt64]) func nobodyDiesUnwarned(seed: UInt64) throws {
        let player = play(.doomed, seed)
        let last = try #require(listen(to: player).last { $0.line.topic == "death" })
        #expect(player.actions.count - last.action <= 3)
    }

    /// Text on screen has to fit into two short lines, and nobody listens to a speech.
    @Test(arguments: Route.allCases) func itIsBrief(route: Route) {
        let player = play(route, 1), remarks = listen(to: player)
        #expect(!remarks.isEmpty && remarks.count * 3 < player.actions.count * 2, "\(remarks.count) lines for \(player.actions.count) actions")
        for remark in remarks { #expect(remark.line.text.count <= 100, "\(remark.line.text)") }
        for (a, b) in zip(remarks, remarks.dropFirst()) { #expect(a.line != b.line) }
    }

    /// Finding out is the game.
    @Test(arguments: Route.allCases) func itNeverSolvesAnything(route: Route) {
        for remark in listen(to: play(route, 2)) {
            let text = remark.line.text.uppercased()
            for day in 1...14 {
                #expect(!text.contains(scenario.vault.phrase(on: day)) && !text.contains(scenario.vault.phrase(on: day).filter(\.isLetter)))
            }
            for identity in scenario.identities { #expect(!text.contains(identity.name.uppercased())) }
        }
    }

    /// It sees the ICE's next steps with your memory of the stairwell, and loses them with it.
    @Test func itKnowsNoMoreThanYou() {
        func warnings(losing memory: String) -> [Adviser.Line] {
            var player = play(.doomed, 1), adviser = Adviser(), lines: [Adviser.Line] = []
            player.perform(.forget(memory))
            var game = player.game
            for action in [Action.jackIn, .move("lobby"), .move("hub")] + Array(repeating: .wait, count: 24) where game.state.phase != .flatline {
                if let line = adviser.react(to: game.apply(action), in: game) { lines.append(line) }
            }
            return lines
        }
        func foretells(_ line: Adviser.Line) -> Bool { line.topic.hasPrefix("contact") && !line.text.contains("is back") }
        #expect(warnings(losing: "song").contains(where: foretells))
        let blind = warnings(losing: "stairwell")
        #expect(!blind.contains(where: foretells) && !blind.contains { $0.topic == "death" })
        #expect(blind.contains { $0.text.contains("I can't tell where it is going") })
    }

    @Test func theMostUrgentThingComesFirst() {
        var game = Game(scenario, seed: 1), adviser = Adviser()
        #expect(adviser.react(to: game.apply(.jackIn), in: game)?.topic == "start")
        // A hundred points of trace later nobody cares about files.
        var topics: [String] = []
        while game.state.run?.isLockedDown == false { if let line = adviser.react(to: game.apply(.wait), in: game) { topics.append(line.topic) } }
        #expect(topics.starts(with: ["trace 50", "trace 75", "trace 90"]) && topics.last == "lockdown")
    }

    @Test func theWayOutIsOneYouCanWalk() throws {
        var game = Game(scenario, seed: 1)
        game.apply(.jackIn)
        for steps in 0...1 {
            let run = try #require(game.state.run), way = try #require(Adviser.nearestExit(game, run))
            #expect(way.exit == "gate" && way.steps == steps)
            game.apply(.move("lobby"))
        }
    }

    /// Continuing a saved run is not a reason to say everything again.
    @Test func itDoesNotRepeatItselfAfterABreak() {
        var game = Game(scenario, seed: 1)
        game.apply(.jackIn)
        while game.state.run!.trace < 60 { game.apply(.wait) }
        var adviser = Adviser(joining: game)
        #expect(adviser.react(to: game.apply(.wait), in: game) == nil)
    }

    /// A tip that had to wait for something more urgent is not lost.
    @Test func whatNobodyHeardComesAgain() throws {
        var game = Game(scenario, seed: 1), adviser = Adviser()
        _ = adviser.react(to: game.apply(.jackIn), in: game)
        let events = game.apply(.move("lobby")), line = adviser.react(to: events, in: game), tip = try #require(line)
        #expect(tip.topic == "files")
        var other = adviser
        let nothing = other.react(to: [], in: game)
        #expect(nothing == nil)
        adviser.takeBack(tip)
        let again = adviser.react(to: [], in: game)
        #expect(again == tip)
    }

    @Test func itPraisesYouOnce() {
        for seed in 1...4 as ClosedRange<UInt64> {
            let remarks = listen(to: play(.loud, seed))
            #expect(remarks.count { $0.line.topic == "record" } == 1)
        }
    }

    /// The voices only know what is in the phrasebook. Clumsy players on all sorts of days get to hear most of it.
    @Test func everythingSaidIsInThePhrasebook() {
        let known = Set(Phrasebook(scenario).all)
        #expect(known.count == Phrasebook(scenario).all.count)
        var heard: Set<String> = []
        for seed in 1...16 as ClosedRange<UInt64> {
            var adviser = Adviser()
            playClumsily(scenario, seed) { events, game in
                if let line = adviser.react(to: events, in: game) { heard.formUnion(line.parts) }
            }
        }
        for route in Route.allCases { for remark in listen(to: play(route, 3)) { heard.formUnion(remark.line.parts) } }
        #expect(heard.subtracting(known).isEmpty, "not recorded: \(heard.subtracting(known).sorted())")
        #expect(heard.count > known.count / 3, "only \(heard.count) of \(known.count) were ever said")
    }

    /// If this fails, run voices/make_voices.py again. For the hologram alone, voices/make_hologram.py is enough.
    @Test(arguments: ["heart", "emma", "michael", "george", "hologram", "marrow", "house"]) func everythingIsRecorded(speaker: String) throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Sources/HackerZ/Resources/Voices")
        // What was written later is in files of its own: heart, heart-2, heart-3.
        var parts = [speaker]
        while FileManager.default.fileExists(atPath: folder.appending(path: "\(speaker)-\(parts.count + 1).json").path) { parts.append("\(speaker)-\(parts.count + 1)") }
        let indexes = try parts.map { try JSONDecoder().decode([String: [Int]].self, from: Data(contentsOf: folder.appending(path: $0 + ".json"))) }
        // Marrow has the tutorial and the house its own lines, the others share the deck.
        let isMarrow = speaker == "marrow", jobs = try Contract.jobs(memories: scenario.memories) + Contract.leads(memories: scenario.memories)
        let wanted = Set(isMarrow ? Course.script : speaker == "house" ? House.script : Phrasebook.script(for: [scenario] + jobs)), recorded = Set(indexes.flatMap(\.keys))
        #expect(wanted.subtracting(recorded).isEmpty, "missing: \(wanted.subtracting(recorded).sorted())")
        #expect(recorded.subtracting(wanted).isEmpty, "no longer said: \(recorded.subtracting(wanted).sorted())")
        #expect(recorded.count == indexes.reduce(0) { $0 + $1.count }, "recorded twice")

        // Nobody says anything in less than half a second. The deck keeps it short, a lesson takes longer.
        let lengths = 12_000...(isMarrow ? 600_000 : 192_000)
        for (part, index) in zip(parts, indexes) {
            let file = try AVAudioFile(forReading: folder.appending(path: part + ".m4a"))
            #expect(file.processingFormat.sampleRate == 24_000 && file.processingFormat.channelCount == 1)
            for (phrase, place) in index {
                #expect(lengths.contains(place[1]) && place[0] + place[1] <= Int(file.length), "\(phrase)")
            }
        }
    }

    @Test func itIsQuietAtTheDesk() {
        var adviser = Adviser()
        #expect(adviser.react(to: [], in: Game(scenario, seed: 1)) == nil)
    }
}
