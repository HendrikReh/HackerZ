import HackerZCore

/// The written companion reads the same public observations as the HUD.
/// In particular, an ICE forecast must never survive loss of foresight.
public enum Wick: String, CaseIterable, Sendable {
    case map, danger, signal, work

    public func answer(in game: Game) -> String {
        switch self {
        case .map:
            if game.outdatedPlan { return "The porters moved the display. This is the old plan. Enter to check the directory." }
            if !game.isDark { return "We have the plans for \(game.scenario.target). Check the arrows before you count on a return route." }
            let ends = game.looseEnds(in: game.scenario)
            if let end = ends.first { return "I’d try \(game.name(of: end)) with a Surveyor. I could be wrong about what’s beyond it." }
            return "No loose ends on our chart. That doesn't prove we've seen everything."
        case .danger:
            guard let run = game.state.run else { return "I can’t hear patrols from home." }
            let audible = run.ice.filter { game.sense($0) != .none }
            guard let ice = audible.first(where: { $0.isAwake }) else { return "I hear nothing awake. I might be missing something." }
            guard game.sense(ice) == .seen else { return "I hear movement. I can’t tell who it is." }
            let here = "\(game.name(ofICE: ice.id)) at \(game.name(of: ice.position))."
            guard game.has(.foresight), let next = game.nextStep(of: ice), game.insight(next) > .none else {
                return here + " I can’t call the next step."
            }
            return here + " Looks headed for \(game.name(of: next)). A noise could change that."
        case .signal:
            guard let id = game.localMachineIDs.first, let sample = game.inspectMachine(id)?.readings.last else {
                return "Stand beside a machine for a tick. I need a reading."
            }
            let baseline = game.state.machineEvidence[game.scenario.id]?[id]?.first.readings.first { $0.tick == sample.tick }
            if let baseline, baseline.wings != sample.wings {
                return "At tick \(sample.tick) we saw \(baseline.wings) before and \(sample.wings) now. A slipped pulse, maybe? Compare the next one."
            }
            return "\(id) at tick \(sample.tick) showed \(sample.wings). One sample can fool us. Try holding B and compare."
        case .work:
            if let job = game.state.city.project { return job.brief }
            if game.state.ending != nil { return "You still own your deck. Look for a commission in City or grow a family in Designs." }
            return "Ferry Row hires observers. Open City for work, or save a circuit and offer it to Rill."
        }
    }
}
