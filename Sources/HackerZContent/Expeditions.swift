import HackerZCore

extension Player {
    /// Deliberately miss the old light, then try changing just one input.
    /// Search would discard a wait that changes nothing but the instrument.
    public mutating func watchMoth(intervene: Bool) -> Bool {
        if game.state.job != "pawnshop" { perform(.choose("pawnshop")) }
        perform(.jackIn)
        guard game.localMachineIDs.contains("moth") else { return false }
        let previous = game.state.machineEvidence["pawnshop"]?["moth"]?.first
        if let previous, let old = previous.readings.first(where: \.isLit) {
            guard (1...24).contains(old.tick) else { return false }
            for _ in 0..<old.tick { perform(.wait) }
            guard game.inspectMachine("moth")?.readings.last?.isLit == false else { return false }
            if intervene { perform(.delayPulse("moth")) }
        }
        for _ in 0..<12 {
            if game.inspectMachine("moth")?.readings.last?.isLit == true { break }
            perform(.wait)
        }
        guard let last = game.inspectMachine("moth")?.readings.last, last.isLit else { return false }
        perform(.jackOut)
        let saved = game.state.machineEvidence["pawnshop"]?["moth"]
        return game.state.phase == .desk && (previous == nil ? saved?.first : saved?.latestReturn)?.readings.last == last
    }
}
