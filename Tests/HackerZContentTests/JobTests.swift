import Testing
@testable import HackerZContent
@testable import HackerZCore

/// The small jobs between you and the big one.
@Suite struct SmallJobs {
    let main: Scenario
    let jobs: [Scenario]

    init() throws {
        main = try Contract.record026()
        jobs = try Contract.jobs(memories: main.memories)
    }

    @Test func thereIsAlwaysOneToStartWith() {
        #expect(jobs.map(\.id) == ["pawnshop", "concord", "grid"])
        #expect(jobs.allSatisfy { $0.problems().isEmpty && $0.memories.map(\.id) == main.memories.map(\.id) })
        #expect(main.terms == nil && jobs.allSatisfy { $0.terms != nil })
        // Whoever does them in order is known well enough for the next one, even if everybody saw them.
        var reputation = 0
        for terms in jobs.compactMap(\.terms) {
            #expect(terms.needs <= reputation)
            reputation += terms.reputation
        }
        // Better known, better paid.
        let pay = jobs.compactMap(\.terms?.credits)
        #expect(pay == pay.sorted())
    }

    /// Documents, loot and jobs share one list each, so a name may exist only once in the whole game.
    @Test func everythingHasItsOwnName() throws {
        let all = try [main] + jobs + Contract.leads(memories: main.memories)
        for ids in [all.map(\.id), all.flatMap(\.documents).map(\.id), all.flatMap(\.loot).map(\.id)] {
            #expect(Set(ids).count == ids.count)
        }
        // The deck calls ICE and places by their names.
        let ice = all.flatMap(\.ice).map(\.name)
        #expect(Set(ice).count == ice.count)
    }

    /// Every day has to be solvable from what lies around, and no text may give the answer away.
    @Test(arguments: 0..<3) func thePhraseCanBeWorkedOutButIsNeverWritten(index: Int) throws {
        let job = jobs[index], clues = try #require(job.vault.clues).compactMap(job.document)
        for day in 1...14 {
            let phrase = job.vault.phrase(on: day)
            #expect(!(job.documents + main.documents).contains { $0.body.uppercased().filter { !$0.isWhitespace }.contains(phrase) })
            let texts = clues.filter { $0.exists(on: day) }.map { $0.body.uppercased() }
            #expect(texts.contains { $0.contains(phrase.filter(\.isLetter)) })
            #expect(texts.contains { $0.contains(phrase.filter(\.isNumber)) })
        }
        // Neither half is worth anything without the other text.
        let phrase = job.vault.phrase(on: 1)
        #expect(!clues.contains { $0.body.uppercased().contains(phrase.filter(\.isLetter)) && $0.body.contains(phrase.filter(\.isNumber)) })
    }

    /// On the first machine, by reading what lies around.
    @Test(arguments: 0..<3) func everyJobCanBeDone(index: Int) {
        var player = Player(Game(main, jobs: jobs, seed: 1))
        for job in jobs.prefix(index) { _ = player.work(on: job) }
        let before = player.game.state.career
        let isDone = player.work(on: jobs[index])
        #expect(isDone)
        let career = player.game.state.career, terms = jobs[index].terms!
        #expect(player.game.isDone(jobs[index]) && player.game.state.job == nil)
        #expect(career.credits == before.credits + terms.credits && career.reputation >= before.reputation + terms.reputation)
    }

    /// One good evening buys something, and the first small job is one.
    @Test func theFirstJobPaysForAnUpgrade() {
        var game = Game(main, jobs: jobs, seed: 1)
        #expect(Ware.allCases.allSatisfy { game.objection(to: .buy($0)) != nil })
        var state = game.state
        state.career.credits = jobs[0].terms!.credits
        game = Game(main, jobs: jobs, state: state)
        #expect(!Ware.hardware.filter { game.objection(to: .buy($0)) == nil }.isEmpty)
    }

    /// The end is always within reach. Nobody has to run errands first.
    @Test func theMainContractIsOpenFromTheStart() {
        let game = Game(main, jobs: jobs, seed: 1)
        #expect(game.state.job == nil && game.scenario.id == main.id && game.isOffered(main) && !game.isDone(main))
        #expect(main.endings.count { $0.pays != nil } == 2)
    }
}
