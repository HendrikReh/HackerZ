/// A free look at the local recording. Missing ticks were not observed.
public struct MachineInspection: Equatable, Sendable {
    public let readings: [MachineReading]
    public let delayPending: Bool
    /// Passive trace only. Giving a turn to ICE can cost more.
    public let traceFromTime: Int

    public var delayWarning: String {
        if delayPending { return "Already waiting for the delayed pulse." }
        return "Hold the next B pulse for one tick. Costs one tick. Passive trace +\(traceFromTime). ICE can move."
    }
}

extension Game {
    /// Only actual measurements, including gaps when neither Z nor a tool was there.
    public var observations: [String: [MachineReading]] {
        guard state.phase == .run, let run = state.run else { return [:] }
        return run.machineLogs.mapValues(\.readings)
    }

    public func observedNode(for id: String) -> NodeID? {
        guard observations[id]?.isEmpty == false || localMachineIDs.contains(id) else { return nil }
        return scenario.machines?.first { $0.id == id }?.node
    }

    public var localMachineIDs: [String] {
        guard state.phase == .run, let run = state.run, let machines = scenario.machines else { return [] }
        return machines.filter { $0.node == run.position }.map(\.id).sorted()
    }

    public func inspectMachine(_ id: String) -> MachineInspection? {
        guard state.phase == .run, let run = state.run,
              scenario.machines?.contains(where: { $0.id == id && $0.node == run.position }) == true else { return nil }
        let log = run.machineLogs[id]
        return MachineInspection(readings: log?.readings ?? [], delayPending: log?.delay != nil,
                                 traceFromTime: leavesTrace(run.tick + 1) ? 1 : 0)
    }
}

/// Keep the original for comparison and replace only the most recent return.
public struct MachineEvidence: Codable, Equatable, Sendable {
    public struct Recording: Codable, Equatable, Sendable {
        public let day: Int
        public let readings: [MachineReading]
    }

    public let first: Recording
    public internal(set) var latestReturn: Recording?
}

extension GameState {
    mutating func keepRecordings(from run: Run, in scenario: Scenario) {
        guard !scenario.isPractice, let machines = scenario.machines else { return }
        for machine in machines {
            guard let log = run.machineLogs[machine.id], !log.readings.isEmpty else { continue }
            let recording = MachineEvidence.Recording(day: day, readings: log.readings)
            if machineEvidence[scenario.id]?[machine.id] == nil {
                machineEvidence[scenario.id, default: [:]][machine.id] = MachineEvidence(first: recording)
            } else {
                machineEvidence[scenario.id]?[machine.id]?.latestReturn = recording
            }
        }
    }
}

/// One experiment may be in flight per machine. The original waveform never changes.
struct MachineLog: Codable, Equatable, Sendable {
    enum Delay: String, Codable, Sendable { case armed, holding }

    static let capacity = 24
    var delay: Delay?
    private(set) var readings: [MachineReading] = []

    mutating func advance(_ machine: Scenario.MachineSpec, at tick: Int, returning: Bool, observing: Bool, circuit: Circuit? = nil) -> MachineReading? {
        // After the first recording B runs one tick behind, however many days have passed.
        // A continuous signal has no phase, so it starts on the second tick instead.
        let bTick = returning ? tick - 1 : tick
        var b = machine.b.pulses(at: bTick) && (machine.b.period > 1 || bTick > 0)
        let intervention: MachineReading.Intervention?
        switch delay {
        case .armed where b:
            b = false
            delay = .holding
            intervention = .held
        case .holding:
            b = true
            delay = nil
            intervention = .released
        default:
            intervention = nil
        }

        guard observing else { return nil }
        var reading = MachineReading(id: machine.id, tick: tick, a: machine.a.pulses(at: tick), b: b, intervention: intervention)
        reading.output = circuit?.trace(reading).last
        readings.append(reading)
        if readings.count > Self.capacity { readings.removeFirst(readings.count - Self.capacity) }
        return reading
    }
}

extension Run {
    mutating func readMachines(_ machines: [Scenario.MachineSpec], evidence: [String: MachineEvidence], _ events: inout [Event]) {
        for machine in machines.sorted(by: { $0.id < $1.id }) {
            let scope = running.first { $0.stage == .watching && $0.node == machine.node && $0.program.circuit != nil }
            let here = machine.node == position || scope != nil
            // A delayed pulse still arrives if Z leaves, but it leaves no sample there.
            guard here || machineLogs[machine.id]?.delay != nil else { continue }
            let returning = evidence[machine.id] != nil
            if let reading = machineLogs[machine.id, default: MachineLog()].advance(machine, at: tick, returning: returning, observing: here, circuit: scope?.program.circuit) {
                events.append(.machineReading(reading))
            }
        }
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: [String: [String: MachineEvidence]].Type, forKey key: Key) throws -> [String: [String: MachineEvidence]] {
        try decodeIfPresent(type, forKey: key) ?? [:]
    }

    func decode(_ type: [String: MachineLog].Type, forKey key: Key) throws -> [String: MachineLog] {
        try decodeIfPresent(type, forKey: key) ?? [:]
    }
}
