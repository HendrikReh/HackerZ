/// A two-eye sensor, a straight-line circuit and a recorder. Wires 0 and 1
/// come from A and B. Each gate can read only wires already on the board.
public struct Circuit: Codable, Hashable, Sendable {
    public enum Op: String, Codable, CaseIterable, Sendable {
        case both, either, differ, except
        func apply(_ a: Bool, _ b: Bool) -> Bool {
            switch self {
            case .both: a && b
            case .either: a || b
            case .differ: a != b
            case .except: a && !b
            }
        }
    }

    public struct Gate: Codable, Hashable, Sendable {
        public var op: Op
        public var left: Int
        public var right: Int

        public init(_ op: Op, _ left: Int = 0, _ right: Int = 1) {
            self.op = op
            self.left = left
            self.right = right
        }
    }

    public var gates: [Gate]
    /// A saved component is inlined, never a reference back to the library.
    public var packed: Int
    public var reach: Int

    public init(_ gates: [Gate] = [Gate(.both)], packed: Int = 0, reach: Int = 1) {
        self.gates = gates
        self.packed = packed
        self.reach = reach
    }

    public var valid: Bool {
        (1...4).contains(gates.count) && (0...gates.count).contains(packed) &&
        (1...2).contains(reach) && gates.enumerated().allSatisfy { i, gate in
            (0..<(i + 2)).contains(gate.left) && (0..<(i + 2)).contains(gate.right)
        }
    }

    public var cost: Int { valid ? 2 + gates.count + reach - 1 : 7 }
    public var work: Int { cost - 1 }

    public func trace(_ sample: MachineReading) -> [Bool] {
        guard valid else { return [] }
        var wires = [sample.a, sample.b]
        for gate in gates { wires.append(gate.op.apply(wires[gate.left], wires[gate.right])) }
        return wires
    }

    /// The recorder always takes the last wire. No branching, host calls or loops.
    public var source: String {
        (["eyes \(reach) \(packed)"] + gates.map { "\($0.op.rawValue) \($0.left) \($0.right)" } + ["record"]).joined(separator: "\n")
    }

    public init?(source: String) {
        guard source.utf8.count <= 256 else { return nil }
        let lines = source.split(separator: "\n").map { $0.split(whereSeparator: \.isWhitespace) }
        guard (3...6).contains(lines.count), lines.last == ["record"], let first = lines.first,
              first.count == 3, first[0] == "eyes", let reach = Int(first[1]), let packed = Int(first[2]) else { return nil }
        var gates: [Gate] = []
        for line in lines.dropFirst().dropLast() {
            guard line.count == 3, let op = Op(rawValue: String(line[0])),
                  let l = Int(line[1]), let r = Int(line[2]) else { return nil }
            gates.append(Gate(op, l, r))
        }
        self.init(gates, packed: packed, reach: reach)
        if !valid { return nil }
    }
}

public struct Companion: Codable, Equatable, Sendable {
    public enum Repair: String, Codable, CaseIterable, Sendable {
        case balance, spring
        public var gesture: String { self == .balance ? "left · right · bow" : "hop · hop · rest" }
    }
    public let name: String
    public let repair: Repair
    public internal(set) var learned = false

    public init(name: String, repair: Repair, learned: Bool = false) {
        self.name = name
        self.repair = repair
        self.learned = learned
    }
    public var gesture: String { repair.gesture + (learned ? "   /   pause · wing · wing · glow" : "") }
}

public struct Station: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public let day: Int
        public let sample: MachineReading
    }
    public let job: String
    public let node: NodeID
    public let machine: String
    public let circuit: Circuit
    public internal(set) var charge = 3
    public internal(set) var records: [Entry] = []

    /// One local measurement at the end of a game day. No remote map or ICE access.
    mutating func advance(day: Int, world: World, returning: Bool) {
        guard charge > 0, let spec = world.scenario(job)?.machines?.first(where: {
            $0.id == machine && $0.node == node
        }) else { return }
        var log = MachineLog()
        if let sample = log.advance(spec, at: day, returning: returning, observing: true, circuit: circuit) {
            records.append(Entry(day: day, sample: sample))
            records = Array(records.suffix(12))
            charge -= 1
        }
    }
}
