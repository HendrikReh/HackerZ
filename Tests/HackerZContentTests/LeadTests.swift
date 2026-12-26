import Testing
@testable import HackerZContent
@testable import HackerZCore

/// What nobody pays you to find out.
@Suite struct Leads {
    let main: Scenario
    let jobs: [Scenario]
    let leads: [Scenario]
    var lead: Scenario { leads[0] }

    init() throws {
        main = try Contract.record026()
        jobs = try Contract.jobs(memories: main.memories)
        leads = try Contract.leads(memories: main.memories)
    }

    /// Inside, on the first day anybody has heard of it.
    private func inside(_ seed: UInt64 = 1, _ programs: [(Payload, Mask, Delivery)] = []) -> Game {
        var game = Game(main, jobs: jobs + leads, seed: seed)
        while !game.isOffered(lead) { game.apply(.sleep) }
        game.apply(.choose(lead.id))
        for (payload, mask, delivery) in programs { game.apply(.build(payload, mask, delivery)) }
        game.apply(.jackIn)
        return game
    }

    @Test func theyAreSound() {
        #expect(leads.map(\.id) == ["vesper-nine"])
        for lead in leads {
            #expect(lead.problems() == [])
            #expect(lead.isDark && lead.terms == nil && !lead.isMain && lead.inquiry != nil)
            // Nobody hears about it before there is mail about it.
            #expect(lead.documents.contains { $0.place == "inbox" && $0.fromDay == lead.inquiry?.fromDay })
        }
    }

    /// On every day there has to be a way to say what is true, and to know why.
    @Test(arguments: 2...14) func theTruthCanBeFoundOnAnyDay(day: Int) throws {
        for lead in leads {
            let inquiry = try #require(lead.inquiry), papers = Set(lead.documents.filter { $0.exists(on: day) || $0.place == "inbox" }.map(\.id))
            for blank in inquiry.blanks {
                let word = try #require(blank.words.first { $0.id == inquiry.truth[blank.id] })
                #expect(papers.contains(word.from), "\(word.text) cannot be found on day \(day)")
                // There is something else one could believe.
                #expect(blank.words.count { papers.contains($0.from) } >= 3)
            }
            // Never behind the vault, or there would be nothing to work out.
            #expect(inquiry.blanks.flatMap(\.words).allSatisfy { $0.from != lead.recordDocument })
        }
    }

    @Test func thePhraseCanBeWorkedOutButIsNeverWritten() throws {
        for lead in leads {
            let clues = try #require(lead.vault.clues).compactMap(lead.document)
            for day in 1...14 {
                let phrase = lead.vault.phrase(on: day)
                #expect(!(lead.documents + main.documents).contains { $0.body.uppercased().filter { !$0.isWhitespace }.contains(phrase) })
                #expect(clues.contains { $0.body.uppercased().contains(phrase.filter(\.isLetter)) })
                #expect(clues.contains { $0.body.contains(phrase.filter(\.isNumber)) && !$0.body.uppercased().contains(phrase.filter(\.isLetter)) })
            }
        }
    }

    /// On the first machine, by reading what lies around.
    @Test func itCanBeSolved() throws {
        var player = Player(Game(main, jobs: jobs + leads, seed: 3))
        let answer = player.solve(lead), nights = try #require(answer)
        #expect((4...10).contains(nights))
        #expect(player.game.isDone(lead) && player.game.state.version == 1)
        #expect(player.game.headlines.count == player.game.state.reports.count)
        // Two of the three pay for the truth, and one of them has other wishes.
        #expect(player.game.state.career.credits == lead.inquiry!.listeners.filter { $0.wants == nil || $0.wants!.isEmpty }.map(\.credits).reduce(0, +))
    }

    /// Every paper can be brought home, and every place can be reached.
    @Test func nothingIsOutOfReach() {
        let places = Set(lead.documents.map(\.place)).subtracting(["inbox"])
        #expect(places.isSubset(of: Set(lead.nodes.map(\.id))))
        #expect(lead.nodes.filter { !places.contains($0.id) }.map(\.id).sorted() == ["crossing", "quay", "siding"])
        #expect(Set(lead.addresses.values).count == lead.nodes.count)
        // One would type them, so none may look like a program or a word.
        #expect(lead.addresses.values.allSatisfy { $0.count == 2 && $0.first!.isLetter && Shell.Command.named($0.lowercased()) == nil })
    }

    // MARK: The deck in the dark

    /// Finds everything in a line that you have no way of knowing.
    private func leaks(_ text: String, _ game: Game) -> [String] {
        let places = game.scenario.nodes.filter { game.insight($0.id) < .named }.map(\.name)
        let ice = game.state.run!.ice.filter { game.sense($0) < .seen }.map { ice in game.scenario.ice.first { $0.id == ice.id }!.name }
        return (places + ice).filter { text.lowercased().contains($0.lowercased()) }
    }

    /// Everything it says is in the phrasebook, and nothing gives away what you have not found.
    @Test func theDeckKnowsNoMoreThanYou() {
        let known = Set(Phrasebook(lead).all)
        #expect(known.count == Phrasebook(lead).all.count)
        var heard: Set<String> = []
        for seed in 1...12 as ClosedRange<UInt64> {
            var game = Game(main, jobs: jobs + leads, seed: seed), adviser = Adviser(), dice = SplitMix64(seed: seed &* 31)
            for _ in 0..<200 {
                if game.state.phase == .desk {
                    if game.isOffered(lead) { game.apply(.choose(lead.id)) }
                    while game.state.deck.count < 4 { game.apply(.build(Payload.allCases.randomElement(using: &dice)!, .bare, .direct)) }
                }
                var options = game.options()
                if game.state.phase == .run, Int.random(in: 0..<12, using: &dice) > 0 { options.removeAll { $0 == .jackOut } }
                if game.state.phase == .desk { options = game.isOffered(lead) ? [.jackIn] : [.sleep] }
                guard let action = options.randomElement(using: &dice) ?? game.options().first else { break }
                let line = adviser.react(to: game.apply(action), in: game)
                guard let line else { continue }
                heard.formUnion(line.parts)
                #expect(leaks(line.text, game) == [], "\(line.text)")
            }
        }
        #expect(heard.subtracting(known).isEmpty, "not in the book: \(heard.subtracting(known).sorted())")
        #expect(heard.contains(Phrasebook.startDark) && heard.contains(Phrasebook.nextDoor) && heard.contains(Phrasebook.survey))
    }

    // MARK: The terminal

    @Test func itDoesWhatYouType() {
        var game = inside(1, [(.breaker, .drift, .delayed), (.leech, .drift, .direct), (.leech, .bare, .relay), (.surveyor, .bare, .direct)])
        let tracking = game.scenario.addresses["tracking"]!.lowercased(), ids = game.state.deck.map(\.id)
        func does(_ words: String, _ actions: Action...) { #expect(Shell.read(words, in: game) == .act(actions), "\(words)") }
        does("go \(tracking)", .move("tracking"))
        does("cd unknown \(tracking)", .move("tracking"))
        does("scan \(tracking)", .use(ids[3], at: "tracking"))
        does("4 \(tracking)", .use(ids[3], at: "tracking"))
        does("wait 3", .wait, .wait, .wait)
        does("out", .jackOut)
        does("SAY  Hello   World", .say("hello world"))
        does("breaker \(tracking)", .use(ids[0], at: "tracking"))
        does("run planted \(tracking)", .use(ids[0], at: "tracking"))
        #expect(Shell.read("wait on", in: game) == .waitOn)
        #expect(Shell.read("", in: game) == .show([]))
        game.apply(.move("tracking"))
        does("go public", .move("quay"))
        does("read", .browse)
        does("run relay leech", .use(ids[2], at: "tracking"))
        does("take", .use(ids[1], at: "tracking"))
        // Further than next door, by the way you know.
        game.apply(.move("crossing"))
        does("go quay", .move("tracking"), .move("quay"))
        #expect(Shell.read("read our st", in: game) == .show([.init("You have no paper called that.", .warning)]))
        game.apply(.move("tracking"))
        game.apply(.browse)
        #expect(Shell.read("read our st", in: game) == .files("v9-story"))
    }

    /// Whatever you click can be typed.
    @Test func everyClickHasACommand() {
        for seed in 1...6 as ClosedRange<UInt64> {
            var game = inside(seed, [(.breaker, .drift, .delayed), (.leech, .drift, .direct), (.lull, .bare, .direct), (.surveyor, .bare, .relay)]), dice = SplitMix64(seed: seed)
            for _ in 0..<60 where game.state.phase == .run {
                for action in game.options() {
                    guard let words = Shell.command(for: action, in: game) else { Issue.record("no words for \(action)"); continue }
                    #expect(Shell.read(words, in: game) == .act([action]), "\(words)")
                }
                game.apply(game.options().filter { $0 != .jackOut }.randomElement(using: &dice)!)
            }
        }
    }

    /// Nothing it prints or completes may tell more than you know.
    @Test func itNeverGivesAnythingAway() {
        for seed in 1...4 as ClosedRange<UInt64> {
            var game = inside(seed, [(.breaker, .drift, .delayed), (.leech, .drift, .direct), (.lull, .bare, .direct), (.surveyor, .bare, .relay)]), dice = SplitMix64(seed: seed)
            for _ in 0..<40 where game.state.phase == .run {
                var said = Shell.Command.allCases.flatMap { Shell.completions(of: $0.rawValue + " ", in: game) }
                for command in ["look", "map", "who", "ps", "deck", "case", "help", "go", "scan", "go zzz", "look zzz"] + game.scenario.nodes.flatMap({ ["go " + $0.name, "look " + $0.name, "scan " + $0.name] }) {
                    switch Shell.read(command, in: game) {
                    case .show(let lines): said += lines.map(\.text)
                    // Whoever guesses a name gets nowhere.
                    case .act(let actions):
                        for case .move(let node) in actions { #expect(game.insight(node) > .none) }
                    default: break
                    }
                }
                for text in said { #expect(leaks(text, game) == [], "\(text)") }
                game.apply(game.options().filter { $0 != .jackOut }.randomElement(using: &dice)!)
            }
        }
    }

    @Test func itIsAlsoOfUseWhereYouKnowYourWay() {
        var game = Game(main, jobs: jobs + leads, seed: 1)
        game.apply(.jackIn)
        #expect(Shell.read("go reception", in: game) == .act([.move("lobby")]))
        guard case .show(let lines) = Shell.read("map", in: game) else { Issue.record("no map"); return }
        #expect(lines.count == 1 && lines[0].text.contains("12 places"))
        #expect(Shell.completions(of: "go ", in: game).first == "go reception")
        #expect(Shell.completions(of: "he", in: game) == ["help"])
    }
}
