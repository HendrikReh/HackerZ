/// The computer you bring along. Better parts make you faster or let you do more at once, never quieter.
/// `Ware` knows what they cost.
public struct Hardware: Codable, Hashable, Sendable {
    /// How many programs you can carry, by size.
    public var disk = 12
    /// CPU cores. Running programs share them.
    public var cores = 1
    /// GPU cores. Without any, AI programs do not run at all.
    public var gpu = 0
    /// Shared by everything that runs, whether it needs the CPU or the GPU.
    public var memory = 6

    public init() {}
}

/// A program that has been started and is still in memory.
public struct Running: Codable, Hashable, Identifiable, Sendable {
    public enum Stage: String, Codable, Sendable {
        /// Uses the CPU.
        case working
        /// A Leech in front of a door that is being broken, or a planted Lull. Uses memory only.
        case waiting
        /// A Lull that keeps its node quiet. Uses memory only.
        case holding
        /// A planted Surveyor that has seen everything and stays to see who comes by. Uses memory only.
        case watching
    }

    /// Work is counted in sixtieths, so that up to six programs can share a core without rounding.
    static let unit = 60

    public let program: Program
    public let node: NodeID
    public internal(set) var stage: Stage
    /// Work for one result. A vault takes one result per lock.
    let work: Int
    /// Work left until the next result. While holding, one unit is one tick.
    var left: Int
    /// How far you may be from the node before it stops. `nil` if it runs without you.
    public let range: Int?

    public var id: Int { program.id }

    /// How much of the current lock or copy is done, from 0 to 1.
    public var progress: Double { stage == .working && work > 0 ? 1 - Double(max(0, left)) / Double(work) : 0 }
}

extension Run {
    /// What each working program gets done in one tick.
    func share(of cores: Int) -> Int {
        let busy = running.count { $0.stage == .working }
        return busy == 0 ? 0 : cores * Running.unit / busy
    }

    func isBreaking(_ node: NodeID) -> Bool {
        running.contains { $0.node == node && $0.program.payload == .breaker }
    }

    /// Nothing that happens here is heard while a Lull holds the node.
    public func isQuiet(_ node: NodeID) -> Bool {
        running.contains { $0.node == node && $0.stage == .holding }
    }

    /// Ticks until each running program is done, if nothing gets in the way.
    /// Missing for a planted Lull, which waits as long as it takes.
    func schedule(on cores: Int) -> [Int: Int] {
        var run = self
        var done: [Int: Int] = [:]
        for tick in 1...400 {
            let share = run.share(of: cores)
            for item in run.running {
                guard let index = run.running.firstIndex(where: { $0.id == item.id }) else { continue }
                switch item.stage {
                case .waiting:
                    if item.program.payload == .leech, !run.isBreaking(item.node) { run.running[index].stage = .working }
                    continue
                case .watching: continue
                case .holding: run.running[index].left -= Running.unit
                case .working: run.running[index].left -= share
                }
                while run.running[index].left <= 0 {
                    if item.program.payload == .breaker, let locks = run.locks[item.node], locks > 1 {
                        run.locks[item.node] = locks - 1
                        run.running[index].left += item.work
                    } else {
                        done[item.id] = tick
                        run.running.remove(at: index)
                        break
                    }
                }
            }
            if run.running.allSatisfy({ $0.stage == .watching || $0.stage == .waiting && $0.program.payload == .lull }) { break }
        }
        return done
    }
}

/// Something that is going to happen if you just wait.
public struct Upcoming: Equatable, Sendable {
    public let ticks: Int
    public let event: Event
}

// Saves from before there was hardware simply get the first machine, with nothing running on it.
extension KeyedDecodingContainer {
    func decode(_ type: Hardware.Type, forKey key: Key) throws -> Hardware {
        try decodeIfPresent(type, forKey: key) ?? Hardware()
    }

    func decode(_ type: [Running].Type, forKey key: Key) throws -> [Running] {
        try decodeIfPresent(type, forKey: key) ?? []
    }
}
