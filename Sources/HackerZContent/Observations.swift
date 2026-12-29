import HackerZCore

extension Game {
    public func machineHint(_ id: String) -> String {
        if state.machineEvidence[scenario.id]?[id] != nil {
            return id == "moth" ? "One wing rests at a new angle. Compare your first recording." : "The starting position has changed."
        }
        return "Watch for a light, or walk on. Jack out to keep readings."
    }
}

extension MachineReading {
    public var summary: String {
        "t\(tick)  A \(a ? "1" : "0")  B \(b ? "1" : "0")  \(isLit ? "LIGHT" : "dark")" +
            (output.map { $0 ? "  MATCH" : "  miss" } ?? "") + (intervention.map { "  " + $0.rawValue } ?? "")
    }
}

extension Event {
    public var interruptsWaiting: Bool {
        switch self {
        case .ticked, .iceMoved, .noise: false
        case .machineReading(let reading): (reading.output ?? reading.isLit) || reading.intervention != nil
        default: true
        }
    }
}
