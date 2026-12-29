import AppKit
import HackerZContent
import HackerZCore
import SwiftUI

/// The case book and the workshop lead to the same historical record.
struct LivingArchiveView: View {
    enum Page: String, CaseIterable {
        case shore = "Sanctuary", museum = "Museum", ancestry = "Ancestry", exchange = "Exchange", careers = "Careers"
    }

    let session: Session
    @Environment(\.panelZoom) private var zoom
    @State private var page: Page
    @State private var pose = 0
    @State private var future = false
    @State private var claim = Shore.reeds
    @State private var includeDesign = false
    @State private var visitor: History?
    @State private var selection = History.Selection.dance
    @State private var snapshots: [SaveFile.Snapshot] = []
    @State private var pending: Session.CareerChoice?
    @State private var message = ""
    private var game: Game { session.game }
    private var state: GameState { game.state }
    private var book: Archive { state.archive }
    private var proof: ShoreEvidence { game.shoreEvidence }
    private var record: History? { game.history(includeDesign: includeDesign) }

    init(session: Session, fromCaseBook: Bool) {
        self.session = session
        _page = State(initialValue: fromCaseBook ? .museum : session.state.archive.inherited == nil ? .shore : .ancestry)
    }

    var body: some View {
        Picker("Archive", selection: $page) {
            ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).labelsHidden()
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                switch page {
                case .shore: sanctuary
                case .museum: museum
                case .ancestry: ancestry
                case .exchange: exchange
                case .careers: careers
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
        }
        .id(page)
        .onChange(of: page, initial: true) {
            message = ""
            if page == .careers { attempt { snapshots = try session.shelf() } }
        }
        .confirmationDialog("Switch careers?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            presenting: pending) { choice in
            Button("Preserve current save and switch") { attempt { try session.switchCareer(choice) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("A private copy stays on this Mac. A new career starts with its own deck, knowledge and relationships.")
        }
        if !message.isEmpty { Text(message).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true) }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.system(size: 16 * zoom, weight: .bold, design: .monospaced)).foregroundStyle(Theme.cyan)
    }

    private func action(_ label: String, _ operation: ArchiveAction) -> some View {
        let reason = game.objection(to: .archive(operation))
        return Button(label) {
            message = ""
            if case .verify(let motion) = operation, motion != book.inherited?.tradition {
                message = "The imprint falls between the steps. Replay the visitor’s movement."
            }
            session.perform(.archive(operation))
        }.disabled(reason != nil).help(reason ?? label)
    }

    private func attempt(_ operation: () throws -> Void) {
        message = ""
        do { try operation() }
        catch { message = error.localizedDescription }
    }

    @ViewBuilder private var sanctuary: some View {
        if let colony = book.sanctuary {
            let shown = future ? game.forecastShore(days: 12) ?? colony : colony
            HStack {
                title("\(shown.crest)   \(shown.shore.rawValue)   /   season \(shown.season)")
                Spacer()
                Button(future ? "Return to today" : "Project 12 days") { future.toggle() }
            }
            if future { Text("Possible future with a steady archive feed. No time passes here.").foregroundStyle(Theme.amber) }
            Text("\(shown.residents) at home   •   \(shown.food) food   •   \(state.workshop.home.layout?.capacity ?? 0) feed   •   \(shown.shore.clock)")
            HStack(spacing: 16) {
                if let pet = state.workshop.pet {
                    figure(pet, name: pet.name, detail: pet.learned ? "mentor" : "listening")
                }
                ForEach(shown.pupils) { pupil in
                    let learned = pupil.learned != nil
                    let repair = shown.tradition ?? .balance
                    let detail = pupil.learned.map { "D\($0) from \(pupil.teacher ?? "?")" } ??
                        (pupil.attempt == nil ? "watching" : "trying")
                    figure(Companion(name: pupil.name, repair: repair, learned: learned), name: shown.crest + " " + pupil.name,
                           detail: detail, step: learned ? pose : pupil.attempt == nil ? 0 : min(1, pose))
                }
            }
            HStack {
                Button("Next movement") { pose = (pose + 1) % 4 }
                Text(shown.tradition.map { "Taught   /   " + $0.gesture } ?? "Bring a trained companion to demonstrate.")
                Spacer()
                Text("Inherited   /   \(shown.crest)").foregroundStyle(Theme.violet)
            }
            Text("Pass a city day to see the next lesson. The colony feeds itself. Direct wiring buys more seasons.").foregroundStyle(Theme.dim)
            settlement(shown)
        } else {
            title("Restore the lantern moths")
            Text("Under the torn cover is a curl of salt. The same trace appears on two old machines. Bring recordings home to compare.")
            fragments
            if let design = state.workshop.blueprint {
                let samples = proof.moth + proof.relay
                Text("Saved circuit   /   " + samples.map {
                    let r = $0.reading
                    return "\(r.id) \(r.wings) " + (design.trace(r).last == true ? "●" : "○")
                }.joined(separator: "   ")).foregroundStyle(Theme.violet)
            }
            Text("Design a regulator in Circuit, save it and connect your archive in Network. Both habitats can support the brood.")
            ForEach(Shore.allCases, id: \.self) { site in
                let reason = game.objection(to: .archive(.restore(site)))
                HStack {
                    action("Restore " + site.rawValue, .restore(site))
                    Text(reason ?? "Ready • " + site.clock).foregroundStyle(reason == nil ? Theme.green : Theme.dim)
                }
                Text(site == .pools ? "Paired wings feed quiet pools. Slow growth, steady tides." : "Either wing stirs the reeds. Faster growth, shifting winds.")
            }
        }
    }

    private func figure(_ creature: Companion, name: String, detail: String, step: Int? = nil) -> some View {
        VStack(spacing: 3) {
            Beetle(pet: creature, step: step ?? pose)
            Text(name).foregroundStyle(Theme.cyan)
            Text(detail).foregroundStyle(Theme.dim)
        }.padding(9).frame(maxWidth: .infinity).background(Theme.panel)
    }

    @ViewBuilder private func settlement(_ colony: Sanctuary) -> some View {
        Divider()
        if colony.outpost > 0 {
            title("\(colony.shore.settlement)   /   \(colony.outpost) settlers   /   local season \(colony.localTime)")
            Text(colony.guild ? colony.shore.institution : "The first settlers share a single shelter.")
            if colony.discovery { Text(colony.shore.invention).foregroundStyle(Theme.green) }
            Text("Their greeting still begins with \(colony.tradition?.gesture ?? "a pause"). A crossing stone has reached the museum.")
        } else { Text("Once six can live here and both pupils know the steps, two leave to found a settlement.") }
        ForEach(colony.memories.reversed(), id: \.event) { item in
            Text("D\(item.day)   /   season \(item.season)   /   \(account(item.event))")
        }
    }

    private func account(_ event: Sanctuary.Milestone) -> String {
        switch event {
        case .hatch: "The first three shells opened."
        case .demonstration: "The companion showed the brood a greeting."
        case .imitation: "Ash repeated the full movement."
        case .teaching: "Rue learned from Ash."
        case .crossing: "Two lights crossed the gate."
        case .guild: "The settlers formed their first council."
        case .discovery: "A new way to gather energy."
        }
    }

    @ViewBuilder private var fragments: some View {
        Group {
            Text("OTTOLINE’S   /   " + (proof.moth.isEmpty ? "Record the moth at the Shop Door." : "A ferryman’s badge. Engraved with a doubled wing."))
            Text("CONCORD   /   " + (proof.relay.isEmpty ? "Record the relay at the Goods Lift." : "A toll strip. Its broken edge fits the badge."))
            ForEach(Array([proof.single, proof.paired, proof.relay.first].compactMap { $0 }.enumerated()), id: \.offset) { _, witness in
                let r = witness.reading
                Text("Observed   D\(witness.day)   \(r.id)   t\(r.tick)   \(r.wings)   \(r.isLit ? "lit" : "dark")").foregroundStyle(Theme.green)
            }
            if !proof.ready { Text("Look for a single wing and a pair at Ottoline’s. Return visits keep old observations.").foregroundStyle(Theme.amber) }
        }
    }

    @ViewBuilder private var museum: some View {
        title("The lost ferry   /   Which light guided it?")
        fragments
        if !proof.moth.isEmpty { Text("Claim   /   The keeper’s inscription says the lamp waited for both wings.") }
        if !proof.relay.isEmpty { Text("Claim   /   A toll clerk wrote that either wing lit the ferry lamp.") }
        if let place = book.sanctuary, place.outpost > 0 {
            Text("Recovered   /   The crossing stone bears the badge, not the toll mark. Its lamp socket is empty.").foregroundStyle(Theme.violet)
        }
        if book.lantern {
            title("Tide lantern   /   restored")
            Text("The lamp fits the crossing stone. A tiny shell under its wick has your companion’s joint pattern. One more season of light reaches the sanctuary each day.")
            action(book.published ? "Report filed" : "Send optional report to the porters", .report)
        } else {
            HStack {
                Picker("Reconstruction", selection: $claim) {
                    ForEach(Shore.allCases, id: \.self) { Text($0.clock).tag($0) }
                }.frame(maxWidth: 430)
                action("Test the model", .reconstruct(claim))
            }
            if let reason = game.objection(to: .archive(.reconstruct(claim))) { Text(reason).foregroundStyle(Theme.dim) }
            if let guess = book.hypothesis { Text("Inference   /   \(guess.clock) disagrees with a recorded light. No artefact was consumed.").foregroundStyle(Theme.amber) }
        }
    }

    @ViewBuilder private var ancestry: some View {
        title("Family register   /   \(History.label(game.branchID))")
        if let parent = book.inherited {
            if book.sightings == 0 {
                Text("A familiar rhythm is buried in this career. Bring home a moth recording from Ottoline’s.")
            } else if let visitor = game.descendant {
                HStack {
                    figure(visitor, name: Sanctuary.crest(parent.mark) + " " + visitor.name, detail: "visitor").frame(width: 235)
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Observed   /   \(visitor.gesture)")
                        Button("Watch the next step") { pose = (pose + 1) % 4 }
                        if book.sightings == 1 { Text("A shell lies beyond the footsteps. Bring a second recording home to uncover it.") }
                        else if !book.verified {
                            Text("A wax cylinder holds a movement. Match it to the visitor to open the capsule.")
                            ForEach(Companion.Repair.allCases, id: \.self) { style in action(style.gesture, .verify(style)) }
                        } else {
                            Text("Descent confirmed   /   \(parent.shore.settlement)").foregroundStyle(Theme.green)
                            Text(parent.lantern ? "Inside the capsule is an old tide lantern." : "Inside the capsule is a crossing stone.")
                            Text("Restore a brood to carry the crest. A repaired companion can perform the old greeting on the Deck.")
                            action(book.echoes ? "Use local movement" : "Echo the ancestral movement", .echoTradition(!book.echoes))
                        }
                    }
                }
                if book.verified { preview(parent) }
            }
        } else { Text("This is an independent career. A settlement can leave a capsule for the next one.") }
        if let colony = book.sanctuary { settlement(colony) }
    }

    private func preview(_ history: History) -> some View {
        let later = history.visit(after: 12)
        return VStack(alignment: .leading, spacing: 8) {
            Text("SEALED VISIT   /   \(history.shore.settlement)   •   \(history.population) settlers   •   \(history.seasons) seasons").foregroundStyle(Theme.cyan)
            Text(history.path.map(History.label).joined(separator: " → ")).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if !history.predecessors.isEmpty {
                DisclosureGroup("Earlier settlements") {
                    ForEach(Array(history.predecessors.enumerated()), id: \.offset) { index, prior in
                        Text("\(History.label(history.path[index]))   \(Sanctuary.crest(prior.mark)) \(prior.shore.settlement)   /   \(prior.tradition.gesture)   /   \(prior.lantern ? "lantern" : "stone")")
                    }
                }
            }
            Text("Crest \(Sanctuary.crest(history.mark))   •   \(history.tradition.gesture)   •   \(history.lantern ? "lantern" : "stone")")
            Text("After 12 projected days   /   \(later.population) settlers   •   \(later.seasons) seasons").foregroundStyle(Theme.dim)
            if let design = history.design { Text(design.source).font(.body.monospaced()).textSelection(.enabled) }
            DisclosureGroup("Read \(history.memories.count) preserved events") {
                ForEach(history.memories, id: \.event) { event in Text("D\(event.day)   " + account(event.event)) }
            }
        }.padding(12).background(Theme.panel)
    }

    @ViewBuilder private var exchange: some View {
        title("Local exchange   /   capsule v1")
        Text("A capsule carries branch IDs, the public census, milestones, a movement and an artefact. Private saves, names and case notes stay here.")
        HStack {
            Button("Open for preview") { readFile() }
            Button("Export capsule") { if let record { writeFile(record) } }.disabled(record == nil)
            Toggle("Include regulator", isOn: $includeDesign).disabled(book.sanctuary?.outpost ?? 0 == 0)
        }
        if record == nil { Text("Found a settlement or verify descent before exporting. A lineage can contain 16 branches.").foregroundStyle(Theme.dim) }
        if let visitor {
            preview(visitor)
            HStack {
                Button("Close visit") { self.visitor = nil }
                Button("Inherit in new career") { pending = .inherit(visitor) }.disabled(visitor.path.count >= History.maxDepth)
                Picker("Keep", selection: $selection) {
                    ForEach(History.Selection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.frame(width: 175)
                action("Accept only this", .contact(visitor, selection))
            }
            if let reason = game.objection(to: .archive(.contact(visitor, selection))) { Text(reason).foregroundStyle(Theme.amber) }
        }
        ForEach(book.contacts, id: \.path) { encounter in
            Text(encounter.selection.rawValue + "   /   " + encounter.path.map(History.label).joined(separator: " → "))
            if let dance = encounter.motion { Text(dance.gesture) }
            if let design = encounter.design { Text(design.source).textSelection(.enabled) }
            if encounter.selection == .relic { Label("Visitor’s tide lantern", systemImage: "lightbulb") }
        }
    }

    @ViewBuilder private var careers: some View {
        title("Private shelf   /   on this Mac")
        Text("Each switch shelves the current save first. Reopening a career makes a playable copy. Your original stays on the shelf.")
        HStack {
            Button("Fresh career") { pending = .fresh }
            Button("Inherit this history") { if let record { pending = .inherit(record) } }
                .disabled(record == nil || (record?.path.count ?? 0) >= History.maxDepth)
        }
        if let record { preview(record) }
        else { Text("A settlement or a verified ancestral capsule makes inheritance possible.").foregroundStyle(Theme.dim) }
        ForEach(snapshots) { snapshot in
            HStack {
                Button("Reopen") { pending = .reopen(snapshot.id) }
                Text(snapshot.date.formatted(date: .abbreviated, time: .standard))
                Text(String(snapshot.id.uuidString.prefix(8))).foregroundStyle(Theme.dim)
            }
        }
    }

    private func readFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Preview"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        visitor = nil
        attempt {
            visitor = try CapsuleDisk.read(url)
            selection = .dance
        }
    }

    private func writeFile(_ history: History) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Ferry-" + history.label + ".hzshore"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        attempt {
            try CapsuleDisk.write(history, to: url)
            message = "Saved " + url.lastPathComponent
        }
    }
}

enum CapsuleDisk {
    static func read(_ url: URL) throws -> History {
        guard url.isFileURL else { throw HistoryFile.Problem.malformed }
        let properties = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard properties.isRegularFile == true else { throw HistoryFile.Problem.malformed }
        guard let size = properties.fileSize, size <= HistoryFile.limit else { throw HistoryFile.Problem.oversized }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        return try HistoryFile.decode(file.read(upToCount: HistoryFile.limit + 1) ?? Data())
    }

    static func write(_ history: History, to url: URL) throws {
        guard url.isFileURL, url.pathExtension.lowercased() == "hzshore" else { throw CocoaError(.fileWriteInvalidFileName) }
        try HistoryFile.encode(history).write(to: url, options: .withoutOverwriting)
    }
}
