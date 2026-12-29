/// Day quotes. Only one sale per chart, even when the offer changes.
public struct Undertow: Codable, Equatable, Sendable {
    public internal(set) var passUntil = 0
    public internal(set) var chartUntil = 0
    public internal(set) var chartJob: String?
    public internal(set) var rumour: NodeID?
    public internal(set) var sold: Set<String> = []
}

extension Game {
    public var passPrice: Int { 65 + state.day % 3 * 10 }
    public var chartPrice: Int { 20 + state.day % 4 * 5 }
    public var buyerPrice: Int { 15 + state.day % 3 * 5 }
    public var marketLead: Scenario? { world.jobs.first { $0.isDark && isOffered($0) } }

    public var chartReport: String? {
        let market = state.workshop.market
        guard state.day <= market.chartUntil, let id = market.chartJob,
              let job = world.scenario(id), let node = market.rumour else { return nil }
        return "\(job.target) • \(job.addresses[node] ?? "?") near \(job.node(job.start)?.name ?? "entry") • " +
            (state.day == market.chartUntil ? "old report, unverified" : "reported open") +
            " through day \(market.chartUntil)"
    }

    public var passTargets: [NodeID] {
        guard let run = state.run, state.phase == .run, scenario.terms != nil,
              state.workshop.market.passUntil >= state.day else { return [] }
        return scenario.neighbors(of: run.position).filter { node in
            scenario.node(node)?.lock == 1 && run.locks[node] == 1 && !run.isBreaking(node)
        }
    }
}
