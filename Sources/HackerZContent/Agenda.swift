import HackerZCore

/// Something that makes sense to do at the desk now.
public enum Errand: Equatable, Hashable, Sendable {
    /// Mail that nobody has opened yet.
    case read(Int)
    /// The next run goes to a job that is done, and there are others.
    case choose
    /// Nothing on the disk.
    case build
    /// Without this one, the night is wasted.
    case pack(Payload)
    /// Programs that every piece of ICE in the city stops by now.
    case replace(Int)
    /// Your last body lies in another house, by the name of the job.
    case fetch(String)
    /// Enough money for something better.
    case buy(Ware)
    case goIn
}

extension Game {
    /// The next steps, the most useful one first. It only knows what the desk shows,
    /// and it says what there is to do, never how a job is solved.
    public var errands: [Errand] {
        guard state.phase == .desk else { return [] }
        var errands: [Errand] = []
        let unread = state.library.count { !state.read.contains($0) }
        if unread > 0 { errands.append(.read(unread)) }
        if isFinished(scenario), world.all.contains(where: { isOffered($0) && !isFinished($0) }) { errands.append(.choose) }
        if let echo = state.echo, echo.job != state.job, let house = echo.job == nil ? world.main : world.jobs.first(where: { $0.id == echo.job }) { errands.append(.fetch(house.title)) }

        let blocked = state.deck.count { state.familiarity($0) == .blocked }, isUseful = { (payload: Payload) in
            state.deck.contains { $0.circuit == nil && $0.payload == payload && state.familiarity($0) < .blocked }
        }
        if state.deck.isEmpty { errands.append(.build) } else if blocked > 0 { errands.append(.replace(blocked)) } else if !isUseful(.leech) {
            errands.append(.pack(.leech))
        } else if scenario.isDark, !isUseful(.surveyor), !looseEnds(in: scenario).isEmpty || !scenario.nodes.contains(where: { insight($0.id) == .surveyed }) {
            errands.append(.pack(.surveyor))
        }

        // Hardware only: it is yours for good.
        if let ware = Ware.hardware.first(where: { ware in offer(ware).map { $0.price <= state.career.credits && $0.rank <= state.career.rank } ?? false }) {
            errands.append(.buy(ware))
        }
        errands.append(.goIn)
        return errands
    }

    /// Whether there is nothing left to be paid for, or to find out. Whether you were right, you only hear the next morning.
    private func isFinished(_ job: Scenario) -> Bool { job.isMain ? state.ending != nil : state.career.done[job.id].map { job.inquiry == nil || $0 < state.day } ?? false }
}
