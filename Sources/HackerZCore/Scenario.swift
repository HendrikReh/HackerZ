public typealias NodeID = String

/// Everything about a contract that does not change while it is played.
public struct Scenario: Codable, Sendable {
    public struct Node: Codable, Identifiable, Sendable {
        public let id: NodeID
        public let name: String
        /// Picks the Blender model.
        public let model: String
        public internal(set) var position: [Float]
        /// How many times it must be broken before it opens. 0 is open.
        public var lock: Int = 0
        /// Staff badges mean something here.
        public var staff: Bool = true
        /// Ticks this exit stays open after a lockdown. `nil` if it is not an exit.
        public var exitClosesAfter: Int?
        public let blurb: String
    }

    public struct Edge: Codable, Sendable {
        public let a: NodeID, b: NodeID
        /// Only passable from `a` to `b`. ICE ignores this.
        public var oneWay: Bool = false
    }

    public enum IceKind: String, Codable, Sendable { case sentry, black }

    public struct IceSpec: Codable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let kind: IceKind
        public let loop: [NodeID]
        public var fromDay: Int = 1
    }

    struct MachineSpec: Codable, Sendable {
        struct Channel: Codable, Sendable {
            let period: Int
            /// Zero pulses on multiples of the period. One pulses a tick later.
            let offset: Int

            var isValid: Bool { (1...4096).contains(period) && (0..<period).contains(offset) }
            func pulses(at tick: Int) -> Bool { period > 0 && tick % period == offset }
        }

        let id: String
        let node: NodeID
        let a: Channel
        let b: Channel
    }

    /// The vault opens to a word that depends on the weekday and a number that depends on the date.
    public struct Vault: Codable, Sendable {
        public struct Word: Codable, Sendable { public let weekdays: [Int]; public let text: String }
        public struct Number: Codable, Sendable { public let fromDay: Int; public let text: String }
        public let node: NodeID
        /// The texts that lead to the phrase, for the scripted players and the tests.
        public let clues: [String]?
        public let words: [Word]
        public let numbers: [Number]

        public func phrase(on day: Int) -> String {
            let weekday = (day - 1) % 7 + 1
            let word = words.first { $0.weekdays.contains(weekday) }?.text ?? ""
            let number = numbers.last { $0.fromDay <= day }?.text ?? ""
            return word + number
        }

        public func accepts(_ guess: String, on day: Int) -> Bool {
            func plain(_ s: String) -> String { String(s.uppercased().filter { $0.isLetter || $0.isNumber }) }
            return plain(guess) == plain(phrase(on: day)) && !plain(guess).isEmpty
        }
    }

    public struct Identity: Codable, Identifiable, Sendable {
        public let id: String
        public let name: String
        public let role: String
        /// Whether the badge survives a second look.
        public let holds: Bool
        /// The document that reveals this person.
        public let knownFrom: String
    }

    public enum Perk: String, Codable, Sendable {
        /// More disk space.
        case deckSpace
        /// Shows where the ICE goes next.
        case foresight
        /// Breakers need less work.
        case nimble
        /// The trace starts later.
        case coldHands
        /// ICE sleeps longer.
        case lullaby
    }

    public struct Memory: Codable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let text: String
        public let perk: Perk
        public let effect: String
    }

    /// What another copy left behind.
    public struct Relic: Codable, Sendable {
        public let node: NodeID
        public let name: String
        public let document: String
        public let payload: Payload
        public let mask: Mask
        public let delivery: Delivery
    }

    public struct News: Codable, Sendable { public let day: Int; public let text: String }

    public struct Ending: Codable, Identifiable, Sendable {
        public let id: String
        public let choice: String
        public let hint: String
        public let title: String
        public let text: String
        public let headlines: [String]
        /// In credits. Nobody pays if it is missing.
        public let pays: Int?
    }

    /// What a small job is worth. The main contract has no terms, it ends the story.
    public struct Terms: Codable, Sendable {
        public let credits: Int
        public let reputation: Int
        /// The reputation it takes before anybody asks you.
        public let needs: Int
        /// What the city reads the next morning.
        public let aftermath: String

        /// The reputation on top if nobody has seen you.
        public var bonus: Int { Int((Double(reputation) * Balance.cleanBonus).rounded(.up)) }
    }

    /// Data that somebody would pay for. Only a Leech can take it.
    public struct Loot: Codable, Identifiable, Sendable {
        public let id: String
        public let node: NodeID
        public let name: String
        public let worth: Int
    }

    public struct Document: Codable, Identifiable, Sendable {
        public let id: String
        public let title: String
        public let sender: String
        /// A node, or `inbox`.
        public let place: String
        public let fromDay: Int
        public let untilDay: Int?
        public let body: String
        /// Places it mentions. Whoever reads it knows that they exist.
        public let mentions: [NodeID]

        public init(id: String, title: String, sender: String, place: String, fromDay: Int, untilDay: Int?, body: String, mentions: [NodeID] = []) {
            self.id = id
            self.title = title
            self.sender = sender
            self.place = place
            self.fromDay = fromDay
            self.untilDay = untilDay
            self.body = body
            self.mentions = mentions
        }

        public func exists(on day: Int) -> Bool { day >= fromDay && day <= (untilDay ?? .max) }
    }

    /// Tells jobs apart in saved games. The title if it is missing.
    private let key: String?
    public let title: String
    /// What you are there for, in the middle of a sentence. The title if it is missing.
    private let prize: String?
    /// The tutorial. It ends when you are out, so nobody waits for what you bring.
    private let practice: Bool?
    /// Nobody has shown you this network. You see what you have found out.
    private let dark: Bool?
    public let terms: Terms?
    /// What there is to find out, if nobody pays you to be here.
    public let inquiry: Inquiry?
    private let valuables: [Loot]?
    public let target: String
    public let start: NodeID
    public let recordNode: NodeID
    public let recordDocument: String
    public internal(set) var nodes: [Node]
    public internal(set) var edges: [Edge]
    public let ice: [IceSpec]
    let machines: [MachineSpec]?
    public let vault: Vault
    public let identities: [Identity]
    public var memories: [Memory]
    public let relics: [Relic]
    public let news: [News]
    public let endings: [Ending]
    /// Filled in by the loader. Texts live in their own files.
    public var documents: [Document] = []

    public var id: String { key ?? title }
    public var prizeName: String { prize ?? title }
    public var loot: [Loot] { valuables ?? [] }
    public var isPractice: Bool { practice == true }
    public var isDark: Bool { dark == true }
    /// The contract the story is about.
    public var isMain: Bool { !isPractice && terms == nil && inquiry == nil }

    public func node(_ id: NodeID) -> Node? { nodes.first { $0.id == id } }
    public func document(_ id: String) -> Document? { documents.first { $0.id == id } }

    /// Two characters for every place, which say nothing about it. Good enough to point at something you know nothing else of.
    public var addresses: [NodeID: String] {
        var taken: Set<UInt8> = [], all: [NodeID: String] = [:]
        for node in nodes {
            var value = (id + node.id).utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
            // Two digits are not many. The next free one will do, and one that starts with a letter is not mistaken for a number.
            func short() -> UInt8 { UInt8(truncatingIfNeeded: value >> 8) | 0xA0 }
            while !taken.insert(short()).inserted { value &+= 0x100 }
            all[node.id] = String(short(), radix: 16, uppercase: true)
        }
        return all
    }

    // MARK: Paths

    /// Where a player standing at `id` can go, locks aside.
    public func neighbors(of id: NodeID) -> [NodeID] {
        edges.compactMap { $0.a == id ? $0.b : ($0.b == id && !$0.oneWay ? $0.a : nil) }
    }

    /// Signals and ICE travel both ways, everywhere.
    func adjacent(to id: NodeID) -> [NodeID] {
        edges.compactMap { $0.a == id ? $0.b : ($0.b == id ? $0.a : nil) }
    }

    /// Shortest path including both ends, ignoring locks. `nil` if there is none.
    public func path(from: NodeID, to: NodeID) -> [NodeID]? {
        var previous: [NodeID: NodeID] = [from: from]
        var queue = [from][...]
        while let current = queue.popFirst() {
            if current == to { break }
            for next in adjacent(to: current) where previous[next] == nil {
                previous[next] = current
                queue.append(next)
            }
        }
        guard previous[to] != nil else { return nil }
        var path = [to]
        while let last = path.last, last != from { path.append(previous[last]!) }
        return path.reversed()
    }

    public func hops(from: NodeID, to: NodeID) -> Int { path(from: from, to: to).map { $0.count - 1 } ?? .max }
}

// JSON may leave out anything that has a default.
extension Scenario.Node {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(NodeID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        model = try c.decode(String.self, forKey: .model)
        position = try c.decode([Float].self, forKey: .position)
        lock = try c.decodeIfPresent(Int.self, forKey: .lock) ?? 0
        staff = try c.decodeIfPresent(Bool.self, forKey: .staff) ?? true
        exitClosesAfter = try c.decodeIfPresent(Int.self, forKey: .exitClosesAfter)
        blurb = try c.decode(String.self, forKey: .blurb)
    }
}

extension Scenario.Edge {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        a = try c.decode(NodeID.self, forKey: .a)
        b = try c.decode(NodeID.self, forKey: .b)
        oneWay = try c.decodeIfPresent(Bool.self, forKey: .oneWay) ?? false
    }
}

extension Scenario.IceSpec {
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(Scenario.IceKind.self, forKey: .kind)
        loop = try c.decode([NodeID].self, forKey: .loop)
        fromDay = try c.decodeIfPresent(Int.self, forKey: .fromDay) ?? 1
    }
}

extension Scenario {
    private enum CodingKeys: String, CodingKey {
        case key = "id", valuables = "loot"
        case title, prize, practice, dark, terms, inquiry, target, start, recordNode, recordDocument, nodes, edges, ice, vault
        case identities, memories, relics, news, endings, machines
    }

    /// Everything wrong with the content, in words. Empty means playable.
    public func problems() -> [String] {
        var found: [String] = []
        func check(_ ok: Bool, _ message: @autoclosure () -> String) { if !ok { found.append(message()) } }
        func unique(_ ids: [String], _ what: String) {
            check(Set(ids).count == ids.count, "Duplicate \(what) id")
        }
        let known = Set(nodes.map(\.id))
        unique(nodes.map(\.id), "node")
        unique(documents.map(\.id), "document")
        unique(memories.map(\.id), "memory")
        unique(ice.map(\.id), "ICE")
        unique(loot.map(\.id), "loot")
        if let machines {
            check(machines.count <= 32, "More than 32 machines")
            unique(machines.map(\.id), "machine")
            for machine in machines {
                check(!machine.id.allSatisfy(\.isWhitespace), "A machine needs an id")
                check(known.contains(machine.node), "Machine \(machine.id) is nowhere")
                check(machine.a.isValid, "Machine \(machine.id) has invalid timing for channel A")
                check(machine.b.isValid, "Machine \(machine.id) has invalid timing for channel B")
            }
        }
        check(known.contains(start), "Start node \(start) does not exist")
        check(known.contains(recordNode), "Record node \(recordNode) does not exist")
        check(known.contains(vault.node), "Vault node \(vault.node) does not exist")
        check(nodes.contains { $0.exitClosesAfter != nil }, "There is no exit")
        for node in nodes { check(node.position.count == 3, "\(node.id) needs three coordinates") }
        for edge in edges {
            check(known.contains(edge.a) && known.contains(edge.b), "Edge \(edge.a)-\(edge.b) leads nowhere")
        }

        var reached: Set<NodeID> = [start]
        var queue = [start]
        while let current = queue.popLast() {
            for next in neighbors(of: current) where reached.insert(next).inserted { queue.append(next) }
        }
        for id in known.subtracting(reached).sorted() { found.append("Node \(id) cannot be reached") }

        for spec in ice {
            check(!spec.loop.isEmpty, "\(spec.id) has no route")
            for (here, next) in zip(spec.loop, spec.loop.dropFirst() + spec.loop.prefix(1)) {
                check(here == next || adjacent(to: here).contains(next), "\(spec.id) cannot go from \(here) to \(next)")
            }
        }
        for document in documents {
            check(document.place == "inbox" || known.contains(document.place), "Document \(document.id) is nowhere")
            check(!document.body.isEmpty, "Document \(document.id) is empty")
            for node in document.mentions { check(known.contains(node), "\(document.id) mentions \(node), which does not exist") }
        }
        let texts = Set(documents.map(\.id))
        check(texts.contains(recordDocument), "The record has no text")
        for relic in relics {
            check(known.contains(relic.node) && texts.contains(relic.document), "Relic \(relic.name) is incomplete")
        }
        for person in identities { check(texts.contains(person.knownFrom), "Nothing reveals \(person.name)") }
        for item in loot { check(known.contains(item.node) && item.worth > 0, "Loot \(item.id) is worth nothing or nowhere") }
        for clue in vault.clues ?? [] { check(texts.contains(clue), "The clue \(clue) has no text") }
        // Without it, whoever is locked in stays there forever.
        check(ice.contains { $0.kind == .black && $0.fromDay <= 1 }, "Nobody comes after a lockdown")
        check(!isMain || identities.contains(where: \.holds), "No badge holds")
        for day in 1...14 {
            check(vault.phrase(on: day).contains(where: \.isLetter) && vault.phrase(on: day).contains(where: \.isNumber),
                  "No vault phrase on day \(day)")
        }
        check(terms != nil || inquiry != nil || news.contains { $0.day == 1 }, "No news on day 1")
        check(!isMain || endings.count >= 2, "Too few endings")
        if let inquiry { found += inquiry.problems(papers: texts) }
        if let terms {
            check(terms.credits > 0 && terms.reputation > 0 && !terms.aftermath.isEmpty, "The job pays nothing")
            check(documents.contains { $0.place == "inbox" }, "Nobody offers the job")
        }
        return found
    }
}
