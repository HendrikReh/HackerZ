import Foundation
import HackerZContent
import HackerZCore

// Plays the contract many times and reports whether each way of playing does what it should.
let scenario = try Contract.record026()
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

func spread(_ values: [Int]) -> String {
    guard let low = values.min(), let high = values.max() else { return "-" }
    return "trace \(low)-\(high), average \(values.reduce(0, +) / values.count)"
}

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

// 4. Whatever anyone does, every run ends and there is always something left to do.
var stuck = 0, longest = 0, deaths = 0, records = 0
for seed in 1...(seeds * 25) {
    var game = Game(scenario, seed: seed)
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
