import Foundation
import HackerZContent
import HackerZCore

// Plays the contract many times and reports whether each way of playing does what it should.
let scenario = try Contract.record026()
let jobs = try Contract.jobs(memories: scenario.memories)
let leads = try Contract.leads(memories: scenario.memories)
let seeds = UInt64(CommandLine.arguments.dropFirst().first ?? "") ?? 12
var failures = 0

@MainActor func report(_ name: String, _ ok: Bool, _ detail: String) {
    if !ok { failures += 1 }
    print((ok ? "ok    " : "FAIL  ") + name.padding(toLength: 34, withPad: " ", startingAt: 0) + detail)
}

@MainActor func finalTrace(_ player: Player) -> Int {
    // The run is gone once you are out, so add it up again from the last way in.
    var game = player.start, last = 0
    for action in player.actions { game.apply(action); last = game.state.run?.trace ?? last }
    return last
}

/// How often the network speaks during the last run.
@MainActor func remarks(_ player: Player) -> Int {
    var game = player.start, house = House(), count = 0
    for action in player.actions {
        let events = game.apply(action)
        if action == .jackIn { count = 0 }
        if house.react(to: events, in: game) != nil { count += 1 }
    }
    return count
}

func spread(_ values: [Int]) -> String {
    guard let low = values.min(), let high = values.max() else { return "-" }
    return "trace \(low)-\(high), average \(values.reduce(0, +) / values.count)"
}

// Every phrase the voices have to know, one per line. For voices/make_voices.py.
if CommandLine.arguments.contains("--phrases") {
    for phrase in Phrasebook.script(for: [scenario] + jobs + leads) { print(phrase) }
    exit(0)
}

// The same for Marrow in the tutorial.
if CommandLine.arguments.contains("--lessons") {
    for text in Course.script { print(text) }
    exit(0)
}

// And for the network itself.
if CommandLine.arguments.contains("--house") {
    for text in House.script { print(text) }
    exit(0)
}

// Prints what the deck and the network say during a whole playthrough: hackerz-sim --voice quiet
if let at = CommandLine.arguments.firstIndex(of: "--voice"), let route = CommandLine.arguments.dropFirst(at + 1).first.flatMap(Route.init) {
    let player = route.play(scenario, seed: 1).player
    var game = player.start, adviser = Adviser(), house = House()
    for action in player.actions {
        let events = game.apply(action), run = game.state.run
        if let words = house.react(to: events, in: game) { print(scenario.target.padding(toLength: 34, withPad: " ", startingAt: 0), words) }
        let line = adviser.react(to: events, in: game)
        let place = run.map { "tick \($0.tick), \($0.trace)%, \(scenario.node($0.position)?.name ?? "")" } ?? "\(game.state.phase)"
        print(place.padding(toLength: 34, withPad: " ", startingAt: 0), line.map { "\($0.weight): \($0.text)" } ?? "")
    }
    exit(0)
}

/// A game in which the jobs before this one are done.
@MainActor func prepared(for job: Scenario, seed: UInt64) -> Game {
    var player = Player(Game(scenario, jobs: jobs + leads, seed: seed))
    for before in jobs.prefix(while: { $0.id != job.id }) { _ = player.work(on: before) }
    return player.game
}

/// Everything that sells can be fetched on a night of its own. Not all of it at once: the ICE learns.
@MainActor func checkLoot(only wanted: String? = nil) {
    for job in [scenario] + jobs + leads {
        for loot in job.loot where wanted == nil || loot.id == wanted {
            let games = (1...min(seeds, 4)).map { seed in
                var player = Player(prepared(for: job.terms == nil ? jobs[0] : job, seed: seed))
                while !player.game.isOffered(job) { player.perform(.sleep) }
                return (won: player.fetch(loot, from: job), player: player)
            }
            report("loot: \(loot.id)", games.allSatisfy(\.won), "\(games.count(where: \.won)) of \(games.count) at \(job.node(loot.node)?.name ?? ""), \(loot.worth) credits, \(spread(games.filter(\.won).map { finalTrace($0.player) }))\(games.contains { !$0.won && $0.player.gaveUp } ? ", gave up searching" : "")")
        }
    }
}

// A single piece, while you move things around: hackerz-sim --loot premiums
if let at = CommandLine.arguments.firstIndex(of: "--loot") {
    checkLoot(only: CommandLine.arguments.dropFirst(at + 1).first)
    exit(failures == 0 ? 0 : 1)
}

/// What nobody pays for can be found out on the first machine, in a few nights, and then somebody does pay.
@MainActor func checkLeads() {
    for lead in leads {
        let games = (1...min(seeds, 6)).map { seed in
            var player = Player(Game(scenario, jobs: jobs + leads, seed: seed))
            return (seed: seed, nights: player.solve(lead), player: player)
        }
        let nights = games.compactMap(\.nights)
        report("lead: \(lead.id)", nights.count == games.count && nights.allSatisfy((4...10).contains),
               "\(nights.count) of \(games.count) found out, in \(nights.map(String.init).joined(separator: ", ")) nights, wanted 4-10")
        for game in games where game.nights == nil {
            print("      seed \(game.seed): \(game.player.gaveUp ? "gave up searching" : "no way") on day \(game.player.game.state.day) at \(game.player.game.state.run?.position ?? "the desk"), trace \(game.player.trace)")
        }
        let paid = games.map { $0.player.game.state.career.credits }
        report("lead: \(lead.id) pays", games.allSatisfy { $0.player.game.isDone(lead) } && paid.allSatisfy { $0 >= 400 }, "\(paid.min() ?? 0)-\(paid.max() ?? 0) credits, \(games.map { $0.player.game.state.career.reputation }.min() ?? 0) reputation or more")
        if CommandLine.arguments.contains("--show"), let first = games.first {
            var game = first.player.start
            for action in first.player.actions {
                let before = game
                let events = game.apply(action)
                let place = before.state.run.map { "day \(before.state.day), tick \($0.tick), \($0.trace)%" } ?? "day \(before.state.day)"
                print("      " + place.padding(toLength: 24, withPad: " ", startingAt: 0) + (Shell.command(for: action, in: before) ?? "\(action)"), events.contains { if case .found = $0 { true } else { false } } ? "*" : "")
            }
        }
    }
}
/// A whole career: every job, every lead and all the loot, then the clinic. It pays for some of the shop, but never for all of it.
@MainActor func checkCareer() {
    var player = Player(Game(scenario, jobs: jobs + leads, seed: 1)), bought: [String] = []
    @MainActor func shop() {
        while let next = Ware.hardware.compactMap({ ware in player.game.offer(ware).map { (ware, $0) } })
            .filter({ player.game.objection(to: .buy($0.0)) == nil }).min(by: { $0.1.price < $1.1.price }) {
            player.perform(.buy(next.0))
            bought.append("\(next.0) \(next.1.to)")
        }
    }
    var isFine = true
    @MainActor func must(_ what: String, _ ok: Bool) {
        if !ok { print("      \(what): \(player.gaveUp ? "gave up searching" : "no way") on day \(player.game.state.day)") }
        isFine = isFine && ok
    }
    for job in jobs {
        must(job.id, player.work(on: job))
        let career = player.game.state.career
        print("      after \(job.title): day \(player.game.state.day), \(career.credits) credits, \(career.reputation) reputation, \(career.rank)")
        shop()
        for loot in job.loot { must(loot.id, player.fetch(loot, from: job)) }
        shop()
        print("      after its loot: day \(player.game.state.day), bought \(bought.joined(separator: ", "))")
    }
    for lead in leads {
        must(lead.id, player.solve(lead) != nil)
        for loot in lead.loot { must(loot.id, player.fetch(loot, from: lead)) }
        shop()
        print("      after \(lead.title): day \(player.game.state.day), \(player.game.state.career.credits) credits, bought \(bought.count)")
    }
    for loot in scenario.loot { must(loot.id, player.fetch(loot, from: scenario)) }
    shop()
    let left = Ware.hardware.count { player.game.offer($0) != nil }
    player.perform(.choose(nil))
    must("the files", player.scout())
    // It takes the record without a thought for the way back, so on some nights it is cornered. Then it takes another night.
    var waited = 0, attempt = player
    while !attempt.stealQuietly(), waited < 3 {
        player.perform(.sleep)
        (waited, attempt) = (waited + 1, player)
    }
    player = attempt
    must("the record", player.game.state.phase == .verdict)
    report("career", isFine && left > 0, "bought \(bought.count) upgrades, \(player.game.state.career.credits) credits left, out with the record on day \(player.game.state.day), after \(waited) bad nights, \(spread([finalTrace(player)]))")
    print("      " + bought.joined(separator: ", "))
}
/// Easy forgives brute force, on hard it takes luck, even for somebody who never wastes a move. Whoever reads first gets through on both, everywhere.
@MainActor func checkDifficulty() {
    for level in Difficulty.allCases where level != .normal {
        let some = 1...min(seeds, 4)
        for route in [Route.quiet, .loud] {
            let games = some.map { route.play(scenario, seed: $0, level) }, wins = games.filter(\.won), traces = wins.map { finalTrace($0.player) }
            let isFine = route == .quiet ? wins.count == games.count && traces.allSatisfy { $0 < 80 } : level == .easy ? wins.count == games.count : wins.count * 2 < games.count
            report("\(level): \(route.rawValue)", isFine, "\(wins.count) of \(games.count), \(spread(traces))")
        }
        for job in jobs {
            let games = some.map { seed in
                var player = Player(prepared(for: job, seed: seed))
                player.perform(.play(level))
                return (won: player.work(on: job), player: player)
            }
            let wins = games.filter(\.won)
            report("\(level): \(job.title)", wins.count == games.count, "\(wins.count) of \(games.count), \(spread(wins.map { finalTrace($0.player) }))")
        }
        for lead in leads {
            let nights = some.prefix(2).map { seed in
                var player = Player(Game(scenario, jobs: jobs + leads, seed: seed))
                player.perform(.play(level))
                return player.solve(lead)
            }
            report("\(level): \(lead.id)", nights.allSatisfy { $0 != nil }, "in \(nights.map { $0.map(String.init) ?? "-" }.joined(separator: ", ")) nights")
        }
    }
}

// The levels alone: hackerz-sim --difficulty
if CommandLine.arguments.contains("--difficulty") {
    checkDifficulty()
    exit(failures == 0 ? 0 : 1)
}

// The career alone: hackerz-sim --career
if CommandLine.arguments.contains("--career") {
    checkCareer()
    exit(failures == 0 ? 0 : 1)
}

// The leads alone, step by step: hackerz-sim --leads --show
if CommandLine.arguments.contains("--leads") {
    checkLeads()
    exit(failures == 0 ? 0 : 1)
}


// Ten expeditions. Keep the player's answers to the playtest separate from this check.
@MainActor func checkLiving() throws {
    guard let pawn = jobs.first(where: { $0.id == "pawnshop" }) else { return report("pawnshop", false, "missing job") }
    for difficulty in Difficulty.allCases {
        var p = Player(Game(scenario, jobs: jobs + leads, seed: 1))
        p.perform(.play(difficulty))
        let ignored = p.work(on: pawn)
        report("paid without experiment \(difficulty)", ignored && !p.actions.contains(.delayPulse("moth"))
               && p.game.state.career.credits == 250, "starter deck")
        guard ignored else { continue }
        // Keep the paid exit, then revisit the same job. Edit a copy after observing the first result.
        for item in p.game.state.deck { p.perform(.scrap(item.id)) }
        let first = Circuit([.init(.either)])
        p.perform(.workshop(.repair("Pip", .spring)))
        p.perform(.workshop(.save(first)))
        p.perform(.workshop(.package(first)))
        p.perform(.workshop(.compile(first)))
        guard let id = p.game.state.deck.last?.id else { return report("scope", false, "not built") }
        p.perform(.choose(pawn.id))
        p.perform(.jackIn)
        p.perform(.use(id, at: "door"))
        for _ in 0..<5 { p.perform(.wait) }
        p.perform(.jackOut)
        p.perform(.scrap(id))
        guard var revision = p.game.state.workshop.component else { return report("component", false, "not saved") }
        revision.gates.append(.init(.except, 2, 0))
        revision.gates.append(.init(.except, 1, 3))
        p.perform(.workshop(.save(revision)))
        p.perform(.workshop(.compile(revision)))
        guard let revised = p.game.state.deck.last?.id else { return report("revision", false, "not built") }
        p.perform(.jackIn)
        p.perform(.use(revised, at: "door"))
        for _ in 0..<5 { p.perform(.wait) }
        p.perform(.delayPulse("moth"))
        let data = try JSONEncoder().encode(p.game.state)
        let saved = try JSONDecoder().decode(GameState.self, from: data)
        var resumed = Player(Game(scenario, jobs: jobs + leads, state: saved))
        for action in [Action.wait, .jackOut] { p.perform(action); resumed.perform(action) }
        let seen = p.game.state.machineEvidence[pawn.id]?["moth"]?.latestReturn?.readings.last
        report("resume and learn \(difficulty)", p.game.state == resumed.game.state &&
               seen?.output == true && seen?.intervention == .released &&
               p.game.state.workshop.pet?.learned == true, "\(data.count) bytes mid-run")
        p = resumed
        p.perform(.choose("concord"))
        p.perform(.jackIn)
        p.perform(.use(revised, at: "lift"))
        for _ in 0..<4 { p.perform(.wait) }
        p.perform(.workshop(.plant))
        p.perform(.jackOut)
        report("field station \(difficulty)", p.game.state.workshop.station?.records.count == 1, "Concord")
        p.perform(.choose("pawnshop"))
        p.perform(.build(.breaker, .bare, .direct))
        guard let breaker = p.game.state.deck.last else { return report("breaker", false, "not built") }
        p.perform(.jackIn)
        p.perform(.move("counter"))
        p.perform(.move("back"))
        p.perform(.use(breaker.id, at: "cellar"))
        for _ in 0..<6 { p.perform(.wait) }
        p.perform(.move("cellar"))
        let died = p.game.state.phase == .flatline
        report("failed expedition \(difficulty)", died, "death and reboot")
        guard died else { continue }
        p.perform(.forget(p.game.state.memories.last))
        p.perform(.workshop(.compile(revision)))
        let recovered = p.watchMoth(intervene: false)
        p.perform(.workshop(.wire(HomeLayout(feed: .direct))))
        p.perform(.workshop(.install(Guardian(eye: .seal, delegates: true))))
        for _ in 0..<4 {
            p.perform(.jackIn)
            for _ in 0..<4 { p.perform(.wait) }
            p.perform(.jackOut)
        }
        let end = p.game.state
        report("retry and defend \(difficulty)", recovered && end.runs == 10 && end.phase == .desk &&
               end.workshop.blueprint == revision && end.workshop.pet?.learned == true &&
               end.workshop.home.visit == .refused && end.workshop.station?.charge == 0 &&
               end.career.credits == 250, "\(end.runs) expeditions")
    }
}

try checkLiving()
if CommandLine.arguments.contains("--living") { exit(failures == 0 ? 0 : 1) }

// 1. Reading first wins with room to spare. 2. Brute force wins, but only just.
// The planner never wastes a move. People do, so expect them to end well above these numbers.
for (route, allowed) in [(Route.quiet, 35...62), (.loud, 75...92)] {
    let games = (1...seeds).map { (seed: $0, result: route.play(scenario, seed: $0)) }
    let wins = games.filter(\.result.won)
    let traces = wins.map { finalTrace($0.result.player) }
    report("\(route.rawValue) wins", wins.count == games.count, "\(wins.count) of \(games.count)")
    for (seed, result) in games where !result.won {
        let state = result.player.game.state
        print("      seed \(seed): \(result.player.gaveUp ? "gave up searching" : "no way") on day \(state.day) at \(state.run?.position ?? "the desk"), trace \(result.player.trace)")
    }
    if CommandLine.arguments.contains("--show"), let first = wins.first {
        print("      " + first.result.player.actions.map { "\($0)".replacingOccurrences(of: "HackerZCore.", with: "") }.joined(separator: " "))
    }
    report("\(route.rawValue) margin", !traces.isEmpty && traces.allSatisfy(allowed.contains),
           spread(traces) + ", wanted \(allowed.lowerBound)-\(allowed.upperBound)")
    // Who works quietly may never hear it. Who doesn't is not talked to all the time either.
    let words = wins.map { remarks($0.result.player) }.sorted()
    report("\(route.rawValue) and \(scenario.target)", route == .quiet ? words.first == 0 && words.allSatisfy { $0 <= 5 } : words.allSatisfy((3...8).contains),
           "speaks \(words.map(String.init).joined(separator: ", ")) times")
}

// 3. The same brute force on the following night no longer works: the ICE has seen it.
// Every possibility has to be tried for this, or it would only prove that the planner is lazy.
var second = 0, unsure = 0
for seed in 1...min(seeds, 3) {
    var player = Player(Game(scenario, seed: seed))
    guard player.practiseLoudly() else { unsure += 1; continue }
    if player.stealLoudly(limit: 2_000_000, isThorough: true) { second += 1 } else if player.gaveUp { unsure += 1 }
}
report("same trick twice fails", second == 0 && unsure == 0, "\(second) of \(min(seeds, 3)) got away with it, \(unsure) undecided")

// 4. Every small job can be done in one night, with the first machine, by reading what lies around.
for (job, allowed) in zip(jobs, [15...45, 18...50, 25...62]) {
    let games = (1...seeds).map { seed in
        var player = Player(prepared(for: job, seed: seed))
        return (seed: seed, won: player.work(on: job), player: player)
    }
    let wins = games.filter(\.won), traces = wins.map { finalTrace($0.player) }
    report(job.title, wins.count == games.count && traces.allSatisfy(allowed.contains),
           "\(wins.count) of \(games.count), \(spread(traces)), wanted \(allowed.lowerBound)-\(allowed.upperBound)")
    for game in games where !game.won {
        print("      seed \(game.seed): \(game.player.gaveUp ? "gave up searching" : "no way") on day \(game.player.game.state.day) at \(game.player.game.state.run?.position ?? "the desk"), trace \(game.player.trace)")
    }
    if CommandLine.arguments.contains("--show"), let first = wins.first {
        print("      " + first.player.actions.map { "\($0)".replacingOccurrences(of: "HackerZCore.", with: "") }.joined(separator: " "))
    }
}

// 5.
checkLeads()

// 6.
checkLoot()

// 7.
checkCareer()

// 8.
checkDifficulty()

// 9. Whatever anyone does, every run ends and there is always something left to do.
var stuck = 0, longest = 0, deaths = 0, records = 0
for seed in 1...(seeds * 25) {
    var game = Game(scenario, jobs: jobs + leads, seed: seed)
    var dice = SplitMix64(seed: seed &* 7919)
    var steps = 0
    while game.state.day < 12, game.state.phase != .epilogue {
        guard let action = game.options().randomElement(using: &dice) else { stuck += 1; break }
        for event in game.apply(action) { if case .flatlined = event { deaths += 1 } }
        if game.state.phase == .verdict { records += 1 }
        longest = max(longest, game.state.run?.tick ?? 0)
        steps += 1
        if steps > 20_000 { stuck += 1; break }
    }
}
report("random play never gets stuck", stuck == 0, "\(seeds * 25) games, \(deaths) deaths, \(records) records, longest run \(longest) ticks")

exit(failures == 0 ? 0 : 1)
