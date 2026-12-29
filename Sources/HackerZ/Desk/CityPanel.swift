import HackerZContent
import HackerZCore
import SwiftUI

struct CityPanel: View {
    let session: Session
    let page: WorkshopView.Page
    @Environment(\.panelZoom) private var zoom
    @Environment(\.dismiss) private var dismiss
    @State private var topic = Wick.work
    @State private var seed = "26"
    @State private var habitat = Strain.Habitat.dusk
    @State private var selected = 0
    @State private var example = 0
    private var game: Game { session.game }
    private var state: GameState { game.state }
    private var lab: Nursery { state.nursery }
    private var row: FerryRow { state.city }

    var body: some View {
        switch page {
        case .city: city
        case .agent: agent
        case .family: designs
        default:
            title("WICK   /   Ask about this visit")
            Picker("Ask", selection: $topic) {
                ForEach(Wick.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            Text(topic.answer(in: game)).fixedSize(horizontal: false, vertical: true)
            Text("I only know what you’ve seen. My guesses can be wrong.   •   " + session.controls.hints.label(.type, " ask danger")).foregroundStyle(Theme.dim)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 12 * zoom, weight: .semibold, design: .monospaced)).kerning(1).foregroundStyle(Theme.cyan)
    }

    private func button(_ name: String, _ action: Action) -> some View {
        let reason = game.objection(to: action)
        return Button(name) {
            if action == .city(.review) { dismiss() }
            session.perform(action)
        }.disabled(reason != nil).help(reason ?? name)
    }

    @ViewBuilder private var city: some View {
        HStack {
            title("FERRY ROW   /   Day \(state.day)")
            Spacer()
            if state.ending != nil && state.phase == .desk { button("Revisit ending", .city(.review)) }
        }
        if row.stale { Text("Ghost map   /   Enter Ottoline’s to check the new directory.").foregroundStyle(Theme.amber) }
        if let plan = row.observed {
            Text("Survey D\(plan.day)   •   " + (plan.witnessed ? "Back Room → Shop Window" : "Shop Door ↔ Shop Window"))
        }
        if let run = state.run {
            if let name = run.rivalName, let node = run.rivalNode {
                Text("\(name)   /   \(session.name(node))").foregroundStyle(Theme.violet)
                Text(row.lastReading ?? "Cross paths for an entry in the community log.")
            }
            if let project = row.project { Text(project.brief) }
        } else {
            ForEach(FerryRow.Project.allCases, id: \.self) { project in
                HStack {
                    button(row.completed.contains(project) ? "Paid" : row.project == project ? "Cancel" : "Take • \(project.fee.inCredits)",
                           .city(.commission(row.project == project ? nil : project)))
                    Text(project.rawValue).foregroundStyle(row.project == project ? Theme.green : Theme.text)
                    Text(project.brief).foregroundStyle(Theme.dim)
                }
            }
            title("UNDERTOW   /   Rill   •   \(row.meetings) meetings")
            if let trade = row.trade {
                Text("D\(trade.day)   " + (trade.price == 0 ? "Gift • private readings" : "Broker sale • public readings"))
                Text(trade.pattern.source).foregroundStyle(Theme.dim)
            } else {
                Text("Save a circuit and give Rill a copy. A broker sale makes readings public. A gift keeps them between you.")
                HStack {
                    button("Gift design", .city(.licence(gift: true)))
                    button(game.buyerHere ? "Sell today • \(game.licencePrice.inCredits)" : "Broker back tomorrow", .city(.licence(gift: false)))
                }
            }
        }
        Divider()
        title("COMMUNITY LOG")
        if row.history.isEmpty { Text("The porters have nothing to report yet.") }
        ForEach(Array(row.history.reversed().enumerated()), id: \.offset) { Text($0.element) }
    }

    @ViewBuilder private var designs: some View {
        HStack {
            title("TRIAL BED   /   Seed")
            TextField("Seed", text: $seed).frame(width: 105)
            button("Grow family", .agent(.family(UInt64(seed) ?? 0))).disabled(UInt64(seed) == nil)
            Spacer()
            Picker("Habitat", selection: $habitat) {
                ForEach(Strain.Habitat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.frame(width: 240)
        }
        Text(habitat.brief + "   Hit +2   Miss −2   False call −1").foregroundStyle(Theme.dim)
        Text("Columns show the calls for ––, –B, A– and AB. Each branch inherits its mark and flips one response.")
        if lab.designs.isEmpty {
            Text("Try a seed. Simulations cost nothing. Waking Nib takes a GPU from the Chandlery.")
        } else {
            HStack {
                title("FAMILY \(lab.seed)")
                button("Branch #\(selected)", .agent(.branch(selected)))
                button("Wake #\(selected) as Nib", .agent(.hatch(selected)))
                Text(lab.individual == nil ? "Waking commits this family." : "Nib keeps the original design.").foregroundStyle(Theme.dim)
            }
            ForEach(lab.designs) { design in
                let trial = design.evaluate(habitat)
                HStack(spacing: 18) {
                    Button("\(design.mark)  #\(design.id)") { selected = design.id }
                        .buttonStyle(NeonButton(color: selected == design.id ? Theme.green : Theme.dim))
                    Text(design.parent.map { "from #\($0)" } ?? "founder").frame(width: 95)
                    Text(design.calls.map { $0 ? "●" : "·" }.joined(separator: "   ")).foregroundStyle(Theme.violet)
                    Text("\(trial.hits) hit   \(trial.misses) miss   \(trial.falseCalls) false")
                    Text("Score \(trial.score)").foregroundStyle(trial.score > 0 ? Theme.green : Theme.amber)
                }
            }
        }
    }

    @ViewBuilder private var agent: some View {
        if let nib = lab.individual {
            title("\(nib.name)   /   \(nib.home.rawValue)   •   \(nib.trust) shared readings   •   \(nib.damaged ? "needs repair" : "intact")")
            if state.phase == .desk {
                if nib.asksToLeave { Text("“I’d like to travel with the porters.”").foregroundStyle(Theme.amber) }
                HStack {
                    button("Backup lessons", .agent(.backup))
                    button("Repair", .agent(.repair))
                    button(nib.home == .archive ? "Move to deck" : "Move to archive", .agent(.transfer))
                    if nib.home == .visiting { button("Say goodbye", .agent(.farewell)) }
                    else { button("Let go", .agent(.release)) }
                }
                Text("Lesson backup \(nib.backup == nil ? "absent" : "ready"). A flatline during work damages training. Repair restores the backup or the original design.")
                Text("Enter a network and open \(session.controls.hints.first(.instrument) ?? "Workshop") → Nib to teach or grant a watch. Travellers visit again after two city days.").foregroundStyle(Theme.dim)
            } else {
                lessons
            }
            title("REPLAY   /   Latest calls")
            ForEach(Array(nib.replay.reversed().enumerated()), id: \.offset) { _, step in
                Text("D\(step.day) t\(step.tick)   \(step.machine)   \(["––","–B","A–","AB"][step.pattern])   \(step.signal ? "CALL" : "quiet")   /   \(step.reason)")
            }
            title("MEMORIES")
            ForEach(Array(nib.memories.reversed().enumerated()), id: \.offset) { Text($0.element) }
        } else {
            Text("Grow a family in Designs at home. Fit a GPU from the Chandlery and wake one design to meet Nib.")
        }
    }

    @ViewBuilder private var lessons: some View {
        Text("GPU \(state.hardware.gpu)   •   Memory \(game.memoryUsed)/\(state.hardware.memory)   •   " +
             (lab.watching ? "Watching here" : lab.busy ? "\(lab.remaining) work left" : "Idle"))
        Text("One task uses two memory. Training takes four GPU units. Close and spend ticks. Leaving cancels work. A watch can only read the local machine.").foregroundStyle(Theme.dim)
        HStack {
            button("Watch here", .agent(.watch))
            button("Stop", .agent(.stop))
            button("Learn from \(state.workshop.pet?.name ?? "Pip")", .agent(.follow))
        }
        let tapes = state.machineEvidence.keys.sorted().flatMap { job in
            (state.machineEvidence[job] ?? [:]).keys.sorted().flatMap { id in
                (state.machineEvidence[job]?[id]?.first.readings ?? []).map { (job, id, $0) }
            }
        }
        if tapes.isEmpty { Text("Bring home a recording to teach by example.") }
        else {
            let i = min(example, tapes.count - 1), item = tapes[i]
            HStack {
                Button("‹") { example = i - 1 }.disabled(i == 0)
                Text("\(item.0) / \(item.1)   t\(item.2.tick)   \(item.2.wings)")
                Button("›") { example = i + 1 }.disabled(i + 1 == tapes.count)
                button("Teach call", .agent(.teach(item.0, item.1, item.2.tick, true)))
                button("Teach quiet", .agent(.teach(item.0, item.1, item.2.tick, false)))
            }
        }
    }
}
