import Foundation
import HackerZContent
@testable import HackerZCore
import Testing

@Suite struct HistoryTests {
    let main: Scenario
    let jobs: [Scenario]

    init() throws {
        main = try Contract.record026()
        jobs = try Contract.jobs(memories: main.memories)
    }

    private func start(_ seed: UInt64 = 24) -> Game { Game(main, jobs: jobs, seed: seed) }

    /// Use the actual contracts, public tools and job reward. No injected reputation.
    private func investigate() throws -> Game {
        var p = Player(start())
        p.perform(.workshop(.repair("PrivateMoth", .spring)))
        let first = p.watchMoth(intervene: false)
        let second = p.watchMoth(intervene: false)
        try #require(first && second)
        #expect(p.game.shoreEvidence.single != nil && p.game.shoreEvidence.paired != nil)
        #expect(!p.game.shoreEvidence.ready)
        #expect(p.game.objection(to: .archive(.restore(.reeds))) != nil)
        let paid = p.work(on: jobs[0])
        try #require(paid)
        p.perform(.choose("concord"))
        p.perform(.jackIn)
        p.perform(.wait)
        p.perform(.jackOut)
        try #require(p.game.shoreEvidence.ready && p.game.state.workshop.pet?.learned == true)
        return p.game
    }

    private func establish(_ site: Shore = .reeds, feed: HomeLayout.Feed = .viaGate) throws -> Game {
        var game = try investigate()
        game.apply(.workshop(.wire(HomeLayout(feed: feed))))
        game.apply(.workshop(.save(Circuit([.init(.differ)]))))
        let draft = game.state
        game.apply(.archive(.restore(site)))
        #expect(game.state == draft)
        game.apply(.workshop(.save(Circuit([.init(site == .pools ? .both : .either)]))))
        game.apply(.archive(.restore(site)))
        try #require(game.state.archive.sanctuary?.shore == site)
        return game
    }

    private func settlement() throws -> Game {
        var game = try establish()
        for _ in 0..<18 { game.apply(.sleep) }
        return game
    }

    @Test(arguments: Shore.allCases) func observedAndInferredAreSeparate(_ site: Shore) throws {
        var game = try establish(site)
        let original = game.state
        #expect(game.history() == nil)
        #expect(game.objection(to: .archive(.reconstruct(.pools))) != nil)
        let projection = try #require(game.forecastShore(days: 12))
        #expect(game.state == original)
        #expect(projection.outpost > 0)
        game.apply(.sleep)
        #expect(game.state.archive.sanctuary?.tradition == .spring)
        #expect(game.state.archive.sanctuary?.pupils.first?.learned == nil)
        for _ in 1..<12 { game.apply(.sleep) }
        let colony = try #require(game.state.archive.sanctuary)
        #expect(colony == projection)
        #expect(colony.pupils.map(\.teacher) == ["PrivateMoth", "Ash"])
        #expect(colony.memories.contains { $0.event == .crossing })
        #expect(colony.mark == original.archive.sanctuary?.mark)
        #expect(colony.guild)
        game.apply(.archive(.reconstruct(.reeds)))
        #expect(!game.state.archive.lantern && game.state.archive.hypothesis == .reeds)
        #expect(game.state.archive.evidence == original.archive.evidence)
        game.apply(.archive(.reconstruct(.pools)))
        #expect(game.state.archive.lantern)
        #expect(!game.state.archive.published)
        game.apply(.archive(.report))
        let filed = game.state
        game.apply(.archive(.report))
        #expect(filed.archive.published && game.state == filed)
        game.apply(.sleep)
        #expect(game.state.archive.sanctuary?.season == colony.season + 2)
    }

    @Test func growthIsBoundedAndDeterministic() throws {
        var a = try settlement()
        let data = try JSONEncoder().encode(a.state)
        let again = try JSONDecoder().decode(GameState.self, from: data)
        var b = Game(main, jobs: jobs, state: again)
        for _ in 0..<2_000 { a.apply(.sleep); b.apply(.sleep) }
        #expect(a.state == b.state)
        let colony = try #require(a.state.archive.sanctuary)
        #expect((3...12).contains(colony.residents))
        #expect((2...72).contains(colony.outpost))
        #expect(colony.discovery && colony.memories.count == 7)
        let growth = try JSONEncoder().encode(a.state).count - data.count
        print("Shore • 2,000 days • save growth \(growth) bytes")
        #expect(growth < 512)
        var direct = try establish(.reeds, feed: .direct)
        direct.apply(.sleep)
        #expect(direct.state.archive.sanctuary?.season == 2)
    }

    @Test func oldCareersRecoverTheirEvidence() throws {
        let game = try investigate()
        let bytes = try JSONEncoder().encode(game.state)
        var old = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        old["archive"] = nil
        let saved = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: old))
        let restored = Game(main, jobs: jobs, state: saved)
        #expect(restored.state.archive == Archive())
        #expect(restored.shoreEvidence.ready)
        #expect(restored.state.workshop.pet == game.state.workshop.pet)
    }

    private func inherit(_ source: Game, _ seed: UInt64) throws -> Game {
        let record = try #require(source.history())
        let transfer = try HistoryFile.decode(HistoryFile.encode(record))
        let fresh = try #require(Game(main, jobs: jobs, seed: seed, inheriting: transfer))
        let plain = start(seed)
        #expect(fresh.state.hardware == Hardware())
        #expect(fresh.state.career == plain.state.career)
        #expect(fresh.state.chart == plain.state.chart)
        #expect(fresh.state.workshop == plain.state.workshop)
        #expect(fresh.state.library == plain.state.library && fresh.state.machineEvidence.isEmpty)
        #expect(fresh.state.nursery.individual == nil && fresh.state.archive.sanctuary == nil)
        #expect(fresh.branchID != source.branchID && plain.state.archive == Archive())
        #expect(fresh.history() == nil)
        var p = Player(fresh)
        let first = p.watchMoth(intervene: false)
        try #require(first)
        #expect(p.game.state.archive.sightings == 1)
        #expect(p.game.objection(to: .archive(.verify(record.tradition))) != nil)
        let second = p.watchMoth(intervene: false)
        try #require(second)
        p.perform(.archive(.verify(.balance)))
        #expect(!p.game.state.archive.verified)
        p.perform(.archive(.verify(.spring)))
        #expect(p.game.state.archive.verified)
        return p.game
    }

    @Test func threeLocalPlayersAndAReturningBranch() throws {
        var a = try settlement()
        a.apply(.archive(.reconstruct(.pools)))
        let before = a.state
        let parent = try #require(a.history())
        let data = try HistoryFile.encode(parent)
        let json = String(decoding: data, as: UTF8.self)
        for privateText in ["PrivateMoth", "blueprint", "machineEvidence", "credits", "library", "design", "badge"] {
            #expect(!json.contains(privateText))
        }
        let b = try inherit(a, 91)
        let c = try inherit(b, 92)
        let returned = try #require(c.history())
        #expect(returned.path == [a.branchID, b.branchID, c.branchID])
        #expect(returned.mark == parent.mark && returned.lantern)
        #expect(returned.predecessors.count == 2)
        #expect(returned.predecessors.first?.lantern == true)
        #expect(b.descendant?.name != c.descendant?.name)
        #expect(b.descendant?.repair == c.descendant?.repair)
        let encoded = try HistoryFile.encode(returned)
        #expect(try HistoryFile.decode(encoded) == returned)
        #expect(a.state == before)
        var child = b
        child.apply(.workshop(.repair("Local", .balance)))
        child.apply(.archive(.echoTradition(true)))
        #expect(child.ancestralPose?.repair == .spring)
        #expect(child.state.workshop.pet?.repair == .balance)
        #expect(child.state.workshop.pet?.learned == true)
        child.apply(.archive(.echoTradition(false)))
        #expect(child.ancestralPose == nil)
        #expect(Game(main, jobs: jobs, seed: 24, inheriting: returned) == nil)
        a.apply(.archive(.contact(returned, .dance)))
        #expect(a.state.archive.contacts.first?.motion == .spring)
        #expect(a.state.archive.contacts.first?.path == returned.path)
        #expect(a.state.archive.contacts.first?.design == nil)
        #expect(a.state.workshop == before.workshop && a.state.archive.sanctuary == before.archive.sanctuary)
        let once = a.state
        a.apply(.archive(.contact(returned, .relic)))
        #expect(a.state == once)
        let reopened = Game(main, jobs: jobs, state: before)
        #expect(reopened.state == before)
    }

    @Test func previewConflictAndOptInDesign() throws {
        var a = try settlement(), receiver = start(87)
        let publicOnly = try #require(a.history())
        let shared = try #require(a.history(includeDesign: true))
        let decoded = try HistoryFile.decode(HistoryFile.encode(shared))
        #expect(decoded.design == a.state.archive.sanctuary?.regulator)
        let before = receiver.state
        let future = decoded.visit(after: 20)
        let projected = try #require(a.forecastShore(days: 20))
        #expect(future.population == projected.outpost && future.seasons == projected.localTime)
        receiver.apply(.archive(.contact(publicOnly, .design)))
        #expect(receiver.state == before)
        receiver.apply(.archive(.contact(decoded, .design)))
        let saved = receiver.state
        #expect(saved.archive.contacts.first?.design == decoded.design)
        #expect(saved.archive.contacts.first?.motion == nil)
        #expect(saved.workshop == before.workshop)
        a.apply(.sleep)
        let collision = try #require(a.history())
        #expect(collision.path == shared.path && collision != shared)
        receiver.apply(.archive(.contact(collision, .dance)))
        #expect(receiver.state == saved)
    }

    @Test func independentSettlementAndBoundedExchange() throws {
        var a = try settlement()
        let root = try #require(a.history())
        let before = try #require(a.state.archive.sanctuary)
        var stalled = a.state
        stalled.workshop.home.paused = true
        a = Game(main, jobs: jobs, state: stalled)
        a.apply(.sleep)
        #expect(a.state.archive.sanctuary?.season == before.season)
        #expect((a.state.archive.sanctuary?.localTime ?? 0) > before.localTime)
        var receiver = start(76)
        var capsule = root
        for n in 1..<History.maxDepth {
            var child = try #require(Game(main, jobs: jobs, seed: UInt64(100 + n), inheriting: capsule))
            child.apply(.choose("pawnshop"))
            for _ in 1...2 {
                child.apply(.jackIn)
                child.apply(.wait)
                child.apply(.jackOut)
            }
            child.apply(.archive(.verify(capsule.tradition)))
            capsule = try #require(child.history())
            let data = try HistoryFile.encode(capsule)
            #expect(try HistoryFile.decode(data) == capsule)
            receiver.apply(.archive(.contact(capsule, .dance)))
        }
        #expect(receiver.state.archive.contacts.count == 8)
        #expect(capsule.path.count == History.maxDepth)
        #expect(Game(main, jobs: jobs, seed: 201, inheriting: capsule) == nil)
    }

    @Test func malformedFilesAndBranchLoopsAreRejected() throws {
        let a = try settlement()
        let before = a.state
        let record = try #require(a.history(includeDesign: true))
        let bytes = try HistoryFile.encode(record)
        let original = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        let bad: [[String: Any]] = [
            ["path": [3, 3]], ["path": []], ["path": Array(0...16)], ["version": 2],
            ["privateNotes": "hidden"], ["population": -1], ["mark": 9], ["seasons": Int.max],
            ["memories": []], ["design": ["gates": [], "packed": 0, "reach": 1]]
        ]
        for change in bad {
            let replaced = original.merging(change) { _, new in new }
            let data = try JSONSerialization.data(withJSONObject: replaced)
            #expect(throws: (any Error).self) { try HistoryFile.decode(data) }
        }
        for junk in [Data(), Data(bytes.prefix(18)), Data(repeating: 32, count: HistoryFile.limit + 1)] {
            #expect(throws: (any Error).self) { try HistoryFile.decode(junk) }
        }
        #expect(a.state == before)
    }
}
