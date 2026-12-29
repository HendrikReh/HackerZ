/// Something that nobody pays you to find out. There may be people who pay you to tell them.
public struct Inquiry: Codable, Sendable {
    /// Something a paper says about the night in question. It turns up in the case book once you have read the paper.
    public struct Fact: Codable, Sendable {
        /// When it happened, like "02:13". Left out if it is not about a moment.
        public let time: String?
        public let text: String
        /// The paper it is from.
        public let from: String
    }

    /// Something you can say, once you have read about it.
    public struct Word: Codable, Identifiable, Sendable {
        public let id: String
        public let text: String
        public let from: String
    }

    /// A gap in the statement.
    public struct Blank: Codable, Identifiable, Sendable {
        public let id: String
        /// Stands in the gap until it is filled.
        public let hint: String
        public let words: [Word]
        let answer: String
    }

    /// Somebody who would like to hear it.
    public struct Listener: Codable, Identifiable, Sendable {
        public let id: String
        public let name: String
        /// The mail in which they ask.
        public let from: String
        public let credits: Int
        public let reputation: Int
        /// What they want to hear, true or not, by blank. They want the truth if it is missing.
        let wants: [String: String]?
        /// What the city reads the next morning: if it was true, if it was only what they wanted to hear, and otherwise.
        let truth: String
        let pleased: String?
        let error: String
    }

    /// What it is about, like the number of a crate.
    public let title: String
    public let question: String
    /// With the ids of the blanks in braces.
    public let statement: String
    /// Nobody has heard of it before that day.
    public let fromDay: Int
    public let facts: [Fact]
    public let blanks: [Blank]
    public let listeners: [Listener]

    func isTrue(_ words: [String: String]) -> Bool { blanks.allSatisfy { words[$0.id] == $0.answer } }

    /// For the scripted players and the tests. The game never shows it.
    public var truth: [String: String] { Dictionary(uniqueKeysWithValues: blanks.map { ($0.id, $0.answer) }) }

    /// Everything wrong with it, in words.
    func problems(papers: Set<String>) -> [String] {
        var found: [String] = []
        func check(_ ok: Bool, _ message: @autoclosure () -> String) { if !ok { found.append(message()) } }
        check(!blanks.isEmpty && !listeners.isEmpty, "Nothing to find out, or nobody to tell")
        for blank in blanks {
            check(statement.contains("{\(blank.id)}"), "The statement has no gap for \(blank.id)")
            check(blank.words.contains { $0.id == blank.answer }, "The answer to \(blank.id) is not among its words")
            check(Set(blank.words.map(\.id)).count == blank.words.count, "Duplicate word for \(blank.id)")
        }
        for paper in facts.map(\.from) + blanks.flatMap(\.words).map(\.from) + listeners.map(\.from) {
            check(papers.contains(paper), "The case quotes \(paper), which has no text")
        }
        check(Set(listeners.map(\.id)).count == listeners.count, "Duplicate listener")
        for listener in listeners {
            for (blank, word) in listener.wants ?? [:] {
                check(blanks.first { $0.id == blank }?.words.contains { $0.id == word } == true, "\(listener.name) wants to hear something nobody can say")
            }
        }
        return found
    }
}

/// What you have told somebody.
public struct Report: Codable, Equatable, Sendable {
    public let job: String
    public let listener: String
    public let words: [String: String]
    public let day: Int
}

extension Game {
    /// What you have read about it, in the order it happened. What has no time comes last.
    public func facts(of job: Scenario) -> [Inquiry.Fact] {
        let known = job.inquiry?.facts.filter { state.read.contains($0.from) } ?? []
        return known.filter { $0.time != nil }.sorted { $0.time! < $1.time! } + known.filter { $0.time == nil }
    }

    /// What you could put into a gap by now.
    public func words(for blank: Inquiry.Blank) -> [Inquiry.Word] { blank.words.filter { state.read.contains($0.from) } }

    /// Who has asked you so far.
    public func listeners(of job: Scenario) -> [Inquiry.Listener] {
        job.inquiry?.listeners.filter { state.library.contains($0.from) } ?? []
    }

    public func report(to listener: String, about job: Scenario) -> Report? {
        state.reports.first { $0.job == job.id && $0.listener == listener }
    }

    /// What the city says about what you did yesterday.
    public var headlines: [String] {
        let jobs = world.jobs.filter { $0.inquiry == nil && state.career.done[$0.id] == state.day - 1 }.compactMap(\.terms?.aftermath)
        let row = state.city.changes.last.flatMap { $0.day == state.day ? [$0.headline] : nil } ?? []
        return row + jobs + state.reports.filter { $0.day == state.day - 1 }.compactMap(headline)
    }

    /// What came of it. `nil` until the next morning.
    public func headline(of report: Report) -> String? {
        guard report.day < state.day, let inquiry = world.scenario(report.job)?.inquiry,
              let listener = inquiry.listeners.first(where: { $0.id == report.listener }) else { return nil }
        if inquiry.isTrue(report.words) { return listener.truth }
        return pays(listener, for: report.words, inquiry) ? listener.pleased ?? listener.error : listener.error
    }

    /// Whether they paid. `nil` until the next morning.
    public func wasPaid(_ report: Report) -> Bool? {
        guard report.day < state.day, let inquiry = world.scenario(report.job)?.inquiry,
              let listener = inquiry.listeners.first(where: { $0.id == report.listener }) else { return nil }
        return pays(listener, for: report.words, inquiry)
    }

    func pays(_ listener: Inquiry.Listener, for words: [String: String], _ inquiry: Inquiry) -> Bool {
        listener.wants.map { $0.allSatisfy { words[$0.key] == $0.value } } ?? inquiry.isTrue(words)
    }

    func objectionToTell(_ listener: String, _ words: [String: String]) -> String? {
        guard state.phase == .desk else { return "Not from here." }
        guard let inquiry = scenario.inquiry, listeners(of: scenario).contains(where: { $0.id == listener }) else { return "Nobody by that name is asking." }
        guard report(to: listener, about: scenario) == nil else { return "You have told them already." }
        let isWhole = inquiry.blanks.allSatisfy { blank in self.words(for: blank).contains { $0.id == words[blank.id] } }
        return isWhole ? nil : "There is still a gap in it."
    }

    /// What yesterday's stories bring in, now that somebody has looked.
    func settle(_ day: Int) -> Payday {
        var payday = Payday()
        for report in state.reports where report.day == day {
            guard let inquiry = world.scenario(report.job)?.inquiry, let listener = inquiry.listeners.first(where: { $0.id == report.listener }) else { continue }
            // Money for what they want to hear, a name for being right.
            if pays(listener, for: report.words, inquiry) { payday.tips += listener.credits }
            if inquiry.isTrue(report.words) { payday.fame += listener.reputation }
        }
        return payday
    }
}

// Saves from before anybody asked you anything.
extension KeyedDecodingContainer {
    func decode(_ type: [Report].Type, forKey key: Key) throws -> [Report] {
        try decodeIfPresent(type, forKey: key) ?? []
    }
}
