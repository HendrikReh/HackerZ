public struct Workshop: Codable, Equatable, Sendable {
    public internal(set) var pet: Companion?
    public internal(set) var blueprint: Circuit?
    public internal(set) var component: Circuit?
    public internal(set) var station: Station?
    public internal(set) var home = Homestead()
    public internal(set) var market = Undertow()
    public internal(set) var discovery = false
    public init() {}

    mutating func notice(_ recordings: [String: [String: MachineEvidence]]) {
        if let moth = recordings["pawnshop"]?["moth"], let returned = moth.latestReturn {
            // Both a light and a counterexample. No particular tick or tool required.
            let samples = moth.first.readings + returned.readings
            if returned.readings.contains(where: \.isLit), samples.contains(where: { $0.a != $0.b }) {
                discovery = true
            }
        }
        if discovery, pet?.learned == false { pet?.learned = true }
    }
}

extension KeyedDecodingContainer {
    func decode(_ type: Workshop.Type, forKey key: Key) throws -> Workshop {
        try decodeIfPresent(type, forKey: key) ?? Workshop()
    }
}

public enum WorkshopAction: Codable, Equatable, Sendable {
    case repair(String, Companion.Repair)
    case save(Circuit), package(Circuit), compile(Circuit)
    case plant, recall, recharge
    case wire(HomeLayout), install(Guardian), reply(Guardian.Response)
    case buyPass, buyChart, sellChart, usePass(NodeID)
}

extension Game {
    public var stationProgram: Running? {
        state.run?.running.first {
            $0.program.circuit != nil && $0.stage == .watching && $0.node == state.run?.position
        }
    }

    func objectionToWorkshop(_ action: WorkshopAction) -> String? {
        guard !scenario.isPractice else { return "The practice deck is on loan." }
        let lab = state.workshop
        switch action {
        case .plant:
            guard lab.station == nil else { return "Recall the other station first." }
            return stationProgram != nil && !localMachineIDs.isEmpty ? nil : "Start a scope on a machine here first."
        case .usePass(let node):
            return passTargets.contains(node) ? nil : "No matching lock in reach."
        case .compile(let circuit):
            guard state.phase == .run || state.phase == .desk else { return "The deck is offline." }
            guard circuit.valid else { return "Check the wiring." }
            return diskUsed + circuit.cost <= disk ? nil : "Not enough disk space."
        default: break
        }
        guard state.phase == .desk else { return "Only at the desk." }
        switch action {
        case .repair(let name, _):
            guard lab.pet == nil else { return "Already repaired." }
            guard (1...18).contains(name.count), name.contains(where: \.isLetter),
                  name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" })
            else { return "Use 1–18 letters, digits, spaces or hyphens. Include a letter." }
        case .save(let circuit), .package(let circuit):
            guard circuit.valid else { return "Check the wiring." }
        case .recall:
            if lab.station == nil { return "No station to recall." }
        case .recharge:
            guard let station = lab.station, station.charge < 3 else { return "No cell needs charging." }
        case .wire(let layout):
            guard layout.valid, layout.memory <= state.hardware.memory else { return "Use separate sockets within memory." }
        case .install:
            if lab.home.layout == nil { return "Connect your home gate first." }
        case .reply(let response):
            guard lab.home.visit == .knocking || lab.home.visit == .talking && response != .ask else { return "Nobody is waiting for that." }
        case .buyPass:
            guard lab.market.passUntil < state.day, state.career.credits >= passPrice else { return "Already held or short of credits." }
        case .buyChart:
            guard let lead = marketLead, !lead.neighbors(of: lead.start).isEmpty,
                  lab.market.chartUntil < state.day, state.career.credits >= chartPrice else { return "No affordable new report today." }
        case .sellChart:
            guard let lead = marketLead, !lab.market.sold.contains(lead.id),
                  lead.nodes.count(where: { state.chart.surveyed.contains(lead.id + "/" + $0.id) }) >= 3 else {
                return "One sale per chart. Survey three places yourself."
            }
        case .compile, .plant, .usePass: break
        }
        return nil
    }
}
