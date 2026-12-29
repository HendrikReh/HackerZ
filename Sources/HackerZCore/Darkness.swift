/// What you know about a place in a network that nobody has shown you.
public enum Insight: Int, Codable, Comparable, Sendable {
    /// Not even that it exists.
    case none
    /// A line goes there. Nothing else.
    case glimpsed
    /// A paper mentions it, so you know what it is, but not what is in it or where its lines go.
    case named
    /// You have been there, or a Surveyor has.
    case surveyed

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// The maps you have drawn yourself. They are on the deck, so they outlive you.
/// Places are written as job and node, like in `Career.places`.
public struct Chart: Codable, Equatable, Sendable {
    public internal(set) var named: Set<String> = []
    public internal(set) var surveyed: Set<String> = []

    public init() {}
}

/// How much you notice of a piece of ICE in the dark.
public enum Sense: Int, Comparable, Sendable {
    case none
    /// Something moves. Not what.
    case heard
    case seen

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

extension Game {
    /// Whether you have to find out yourself what this network looks like.
    public var isDark: Bool { scenario.isDark }

    public func insight(_ node: NodeID) -> Insight { insight(node, in: scenario) }

    /// Also for networks you are not in right now.
    public func insight(_ node: NodeID, in job: Scenario) -> Insight {
        guard job.isDark else { return .surveyed }
        func isSurveyed(_ node: NodeID) -> Bool { state.chart.surveyed.contains(job.id + "/" + node) }
        if isSurveyed(node) { return .surveyed }
        let report = state.workshop.market
        if report.chartJob == job.id, report.rumour == node, state.day <= report.chartUntil { return .named }
        if state.chart.named.contains(job.id + "/" + node) { return .named }
        return job.adjacent(to: node).contains(where: isSurveyed) ? .glimpsed : .none
    }

    /// Lines are known from either end.
    public func isKnown(_ edge: Scenario.Edge) -> Bool { insight(edge.a) == .surveyed || insight(edge.b) == .surveyed }

    /// Places you know of that you have not looked at yet.
    public func looseEnds(in job: Scenario) -> [NodeID] {
        job.nodes.map(\.id).filter { (.glimpsed ... .named).contains(insight($0, in: job)) }
    }

    /// How much you notice of it. Nothing can reach you within one move without being heard first.
    public func sense(_ ice: Ice) -> Sense {
        guard isDark, let run = state.run else { return .seen }
        let distance = scenario.hops(from: run.position, to: ice.position)
        // Every program that runs somewhere is an eye there.
        if distance == 0 || run.running.contains(where: { $0.node == ice.position }) { return .seen }
        // Whoever knows footsteps knows whose they are, and hears them from further away.
        if has(.foresight) { return distance <= Balance.hearing ? .seen : distance == Balance.hearing + 1 ? .heard : .none }
        if distance == 1, insight(ice.position) == .surveyed { return .seen }
        return distance <= Balance.hearing ? .heard : .none
    }

    /// What you call a place: by its name, or by its address as long as that is all you have.
    public func name(of node: NodeID) -> String {
        insight(node) >= .named ? scenario.node(node)?.name ?? node : "Unknown " + (scenario.addresses[node] ?? "")
    }

    /// Footsteps have no name.
    public func name(ofICE id: String) -> String {
        let isSeen = state.run?.ice.first { $0.id == id }.map { sense($0) == .seen } ?? !isDark
        return isSeen ? scenario.ice.first { $0.id == id }?.name ?? id : "Something"
    }

    /// Whether you can tell from here that there is a lock. It takes a look, or a hand on the door.
    public func lock(of node: NodeID) -> Int {
        guard let run = state.run, insight(node) == .surveyed || scenario.neighbors(of: run.position).contains(node) else { return 0 }
        return run.locks[node] ?? 0
    }

    /// Where a noise seems to come from: the last place on the way there that you know of.
    public func bearing(of ice: Ice) -> (node: NodeID, isBeyond: Bool)? {
        guard let run = state.run, let path = scenario.path(from: run.position, to: ice.position) else { return nil }
        let known = path.prefix { insight($0) > .none }
        return known.last.map { ($0, known.count < path.count) }
    }
}

// Saves from before there was anything to chart start with empty maps.
extension KeyedDecodingContainer {
    func decode(_ type: Chart.Type, forKey key: Key) throws -> Chart {
        try decodeIfPresent(type, forKey: key) ?? Chart()
    }
}
