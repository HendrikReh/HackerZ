import HackerZContent
import HackerZCore
import SwiftUI

/// A draft lives only while the panel is open. Only actions touch the save.
struct WorkshopView: View {
    enum Page: String, CaseIterable {
        case deck = "Deck", scope = "Circuit", replay = "Recordings", home = "Network", guardICE = "Guardian", market = "Undertow"
        case archive = "Living Archive"
        case city = "City", family = "Designs", agent = "Nib", wick = "Ask Wick"
    }
    let session: Session
    @Environment(\.panelZoom) private var zoom
    private var caption: Font { .system(size: 11.5 * zoom, design: .monospaced) }
    private var bodyFont: Font { .system(size: 13 * zoom, design: .monospaced) }
    @Environment(\.dismiss) private var dismiss
    @State private var page: Page
    @State private var name = "Pip"
    @State private var help = false
    @State private var draft: Circuit
    @State private var source = ""
    @State private var textMode = false
    @State private var plan: HomeLayout
    @State private var ice: Guardian
    @State private var sampleIndex = 0
    @State private var selection = ""
    @State private var sealed = false
    @State private var replay: String?
    @State private var pose = 0
    private var game: Game { session.game }
    private var state: GameState { game.state }
    private var lab: Workshop { state.workshop }
    private var field: Bool { state.phase == .run }

    init(session: Session) {
        self.session = session
        let lab = session.state.workshop
        _page = State(initialValue: session.state.phase == .run ? .scope : session.workshopPage)
        _draft = State(initialValue: session.scopeDraft ?? lab.blueprint ?? Circuit())
        _plan = State(initialValue: lab.home.layout ?? HomeLayout())
        _ice = State(initialValue: lab.home.guardICE ?? Guardian())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(field ? session.name(state.run?.position ?? "") : "WORKSHOP", systemImage: "cpu")
                    .font(Theme.title).foregroundStyle(Theme.cyan)
                Spacer()
                Text("DAY \(state.day)   /   \(state.career.credits.inCredits)   /   DISK \(game.diskUsed)/\(game.disk)")
                if !field {
                    Button(page == .archive ? "Back to tools" : "Living Archive") { page = page == .archive ? .deck : .archive }
                }
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if page == .archive {
                LivingArchiveView(session: session, fromCaseBook: session.workshopPage == .archive)
            } else {
                Picker("Station", selection: $page) {
                    ForEach(field ? [.scope, .replay, .city, .agent, .wick] : Page.allCases.filter { $0 != .archive }, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch page {
                        case .archive: EmptyView()
                        case .deck: companion
                        case .scope: circuit
                        case .replay: recordings
                        case .home: network
                        case .guardICE: guardian
                        case .market: market
                        case .city, .family, .agent, .wick: CityPanel(session: session, page: page)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
            }
            Divider()
            Text(session.objection ?? (page == .archive ? "Visits and projections leave the city clock untouched." :
                "Close to discard unbuilt changes. Only actions with a time cost advance the clock."))
                .foregroundStyle(session.objection == nil ? Theme.dim : Theme.amber).font(caption)
        }
        .buttonStyle(NeonButton()).font(bodyFont).foregroundStyle(Theme.text)
        .padding(22).frame(width: 940 * zoom, height: 565 * zoom).background(Theme.background)
        .disabled(session.isPlayingOut)
    }

    private func action(_ label: String, _ operation: WorkshopAction, close: Bool = false) -> some View {
        let reason = game.objection(to: .workshop(operation))
        return Button(label) {
            if close { dismiss() }
            session.perform(.workshop(operation))
        }.disabled(reason != nil).help(reason ?? label)
    }

    private var companion: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(spacing: 18) {
                let pet = game.ancestralPose ?? lab.pet
                if game.ancestralPose != nil { Text("Ancestral echo").foregroundStyle(Theme.violet) }
                Beetle(pet: pet, step: pose)
                Text(pet?.name ?? "Faint signal").font(Theme.title)
                Text(pet?.gesture ?? "One bent leg. One torn spring.").multilineTextAlignment(.center)
                if pet != nil {
                    Button("Watch the next step") { pose = (pose + 1) % 4 }
                    Text("Step \(pose + 1) of 4").font(caption)
                }
            }.frame(width: 300, height: 320).background(Theme.panel)
            VStack(alignment: .leading, spacing: 14) {
                if let pet = lab.pet {
                    Text("Repair · \(pet.repair.rawValue)").font(Theme.title)
                    Text(pet.learned ? "On the recording, a light. In reply, two wing beats and a glow." :
                        lab.discovery ? "A recording is waiting." : "Sometimes \(pet.name) stops to listen to the disk. What could you bring back?")
                    Button("Compare recordings") { page = .replay }
                } else {
                    Text("Under the CPU cover").font(Theme.title)
                    Text("Something the size of a screw is trying to stand up. It has been here long enough to wear a little circle in the dust.")
                    TextField("Name", text: $name).textFieldStyle(.roundedBorder)
                    ForEach(Companion.Repair.allCases, id: \.self) { fix in
                        HStack {
                            action(fix == .balance ? "Straighten the leg" : "Mend the spring", .repair(name, fix))
                            Text(fix.gesture).foregroundStyle(Theme.green)
                        }
                    }
                    Text("Choose one repair or leave it for later. Both use the CPU and cost nothing.").foregroundStyle(Theme.dim)
                }
                Toggle("A note from Marrow", isOn: $help).toggleStyle(.checkbox)
                if help { Text("“A brief light can fool you. Bring back some of the dark as well. If you go back, watch what moves before the light.”").font(Theme.prose) }
                if lab.home.visit == .knocking || lab.home.visit == .talking {
                    Button("A courier is at the gate") { page = .guardICE }
                }
            }
        }
    }

    private func distance(_ n: Int) -> String { "\(n) " + (n == 1 ? "link" : "links") }

    private var circuit: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Eyes   0 = A    1 = B    →    gates    →    recorder").foregroundStyle(Theme.cyan)
                if textMode {
                    TextEditor(text: $source).font(bodyFont).frame(height: 126)
                    Text("eyes <reach> <packed count>  /  both, either, differ or except <left> <right>  /  record").font(caption)
                    HStack {
                        Button("Apply text") {
                            if let parsed = Circuit(source: source) { draft = parsed; textMode = false }
                        }.disabled(Circuit(source: source) == nil)
                        Button("Discard text") { textMode = false }
                    }
                    if Circuit(source: source) == nil { Text("Check each line. Inputs must be earlier wires.").foregroundStyle(Theme.amber) }
                } else {
                    ForEach(draft.gates.indices, id: \.self) { i in
                        HStack {
                            Text("\(i + 2) ←").foregroundStyle(i < draft.packed ? Theme.violet : Theme.text)
                            Picker("Gate", selection: $draft.gates[i].op) {
                                ForEach(Circuit.Op.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.labelsHidden().frame(width: 112)
                            pin("Left", $draft.gates[i].left, i)
                            pin("Right", $draft.gates[i].right, i)
                            if i < draft.packed { Image(systemName: "shippingbox") }
                        }.disabled(i < draft.packed)
                    }
                    HStack {
                        Button("+ Gate") { draft.gates.append(.init(.either, draft.gates.count + 1, 0)) }.disabled(draft.gates.count >= 4)
                        Button("Remove") { draft.gates.removeLast() }.disabled(draft.gates.count <= max(1, draft.packed))
                        Button("Unpack") { draft.packed = 0 }.disabled(draft.packed == 0)
                        Button("Text") { source = draft.source; textMode = true }
                    }
                    Stepper("Reach   \(distance(draft.reach))", value: $draft.reach, in: 1...2)
                    Text("The last wire triggers Wait On. Except means left without right. A box marks a saved component.").font(caption).foregroundStyle(Theme.dim)
                }
                HStack {
                    if let saved = lab.component { Button("Use component") { draft = saved } }
                    if let saved = lab.blueprint { Button("Restore design") { draft = saved } }
                    Button("New") { draft = Circuit() }
                }.disabled(textMode)
                if !field {
                    HStack {
                        action("Save design", .save(draft))
                        action("Package as component", .package(draft))
                    }.disabled(textMode)
                    if lab.blueprint == draft { Text("Design saved at home.").foregroundStyle(Theme.green) }
                }
            }.frame(width: 445)
            VStack(alignment: .leading, spacing: 10) {
                Text("Field kit").font(Theme.title)
                Text("\(draft.cost) disk · \(draft.cost) memory · \(draft.work) CPU ticks on one free core")
                Text("Building takes no time. Start beside a machine. The scope stops beyond \(distance(draft.reach)).").foregroundStyle(Theme.dim)
                action("Build a copy", .compile(draft)).disabled(textMode)
                if let reason = game.objection(to: .workshop(.compile(draft))) { Text(reason).foregroundStyle(Theme.amber) }
                ForEach(state.deck.filter { $0.circuit != nil }) { item in
                    HStack {
                        Button("Inspect #\(item.id)") { draft = item.circuit ?? draft; textMode = false }
                        if field, let run = state.run {
                            if run.running.contains(where: { $0.id == item.id }) {
                                Button("Stop") { dismiss(); session.perform(.stop(item.id)) }
                            } else {
                                let use = Action.use(item.id, at: run.position)
                                let f = game.forecast(item, at: run.position)
                                Button("Start · \(f.time)t · +\(f.noise) trace") { dismiss(); session.perform(use) }
                                    .disabled(game.objection(to: use) != nil).help(game.objection(to: use) ?? "Starts here")
                            }
                        } else { Button("Scrap") { session.perform(.scrap(item.id)) } }
                    }
                    Text("\(item.footprint) memory · \(distance(item.reach)) · \(item.isGift ? "recovered" : "built here")").font(caption)
                }
                if field {
                    action("Leave station here · 1 tick", .plant, close: true)
                    Text("Needs a watching scope here. Three days of charge. Recharging takes a day.").font(caption)
                }
                Button("Test on recordings") { page = .replay }
                if !lab.home.index.isEmpty {
                    let misses = lab.home.mismatches(draft)
                    Text("Clerk found \(misses.count) mismatches in \(lab.home.archived) indexed samples.").foregroundStyle(Theme.cyan)
                    if let first = misses.first {
                        Text("\(first.job) · day \(first.day) · \(first.reading.summary)")
                    }
                }
            }
        }
    }

    private func pin(_ name: String, _ binding: Binding<Int>, _ index: Int) -> some View {
        Picker(name, selection: binding) {
            ForEach(0..<(index + 2), id: \.self) { Text("\($0)").tag($0) }
        }.frame(width: 100)
    }

    private var tapes: [(String, [MachineReading])] {
        var result: [(String, [MachineReading])] = []
        if field {
            for id in session.readings.keys.sorted() { result.append(("Here • " + id, session.readings[id] ?? [])) }
        }
        for job in game.world.jobs {
            let evidence = state.machineEvidence[job.id] ?? [:]
            for id in evidence.keys.sorted() {
                guard let e = evidence[id] else { continue }
                result.append(("\(job.title) • \(id) • first • day \(e.first.day)", e.first.readings))
                if let r = e.latestReturn { result.append(("\(job.title) • \(id) • return • day \(r.day)", r.readings)) }
            }
        }
        return result
    }

    private var recordings: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let tape = tapes.first(where: { $0.0 == selection }) ?? tapes.first {
                Picker("Recording", selection: Binding(get: { tape.0 }, set: { selection = $0; sampleIndex = 0 })) {
                    ForEach(tapes.map(\.0), id: \.self) { Text($0).tag($0) }
                }
                if !tape.1.isEmpty {
                    let i = min(sampleIndex, tape.1.count - 1), sample = tape.1[i]
                    HStack {
                        Button("Previous") { sampleIndex = i - 1 }.disabled(i == 0)
                        Button("Next") { sampleIndex = i + 1 }.disabled(i == tape.1.count - 1)
                        Text(sample.summary).foregroundStyle(sample.isLit ? Theme.amber : Theme.text)
                        Button("Revise") { page = .scope }
                    }
                    Text("Draft replay    " + draft.trace(sample).enumerated().map { "\($0.offset) = \($0.element ? 1 : 0)" }.joined(separator: "  →  "))
                        .foregroundStyle(Theme.cyan)
                    if let pet = lab.pet, pet.learned && sample.isLit && sample.id == "moth" {
                        Text("\(pet.name)   " + pet.gesture).foregroundStyle(Theme.amber)
                    }
                    ForEach(tape.1.indices, id: \.self) { j in
                        if j > 0 && tape.1[j].tick > tape.1[j-1].tick + 1 { Text("… unobserved …").foregroundStyle(Theme.dim) }
                        Button(tape.1[j].summary) { sampleIndex = j }.buttonStyle(.plain)
                            .foregroundStyle(j == i ? Theme.cyan : Theme.dim)
                    }
                }
            } else { Text("No readings yet. Spend a tick beside a machine and jack out to keep the recording.") }
            if let station = lab.station {
                Divider()
                Text("STATION    \(station.job) / \(station.node)    \(station.charge) days left").foregroundStyle(Theme.amber)
                Text("Local only. One reading per game day. The last twelve stay until recall.")
                if !field {
                    HStack {
                        action("Recharge · spend a day", .recharge)
                        action("Recall and clear log", .recall)
                    }
                }
                ForEach(station.records, id: \.day) { Text("Day \($0.day)    " + $0.sample.summary) }
            }
        }
    }

    private var network: some View {
        HStack(spacing: 28) {
            Backplane(plan: plan, mark: lab.home.guardICE?.mark ?? "")
            VStack(alignment: .leading, spacing: 14) {
                Text("Home rack").font(Theme.title)
                Stepper("Archive socket \(plan.archive)", value: $plan.archive, in: 1...3)
                Stepper("Gate socket \(plan.gate)", value: $plan.gate, in: 1...3)
                Picker("Cable", selection: $plan.feed) {
                    ForEach(HomeLayout.Feed.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Text("\(plan.memory) / \(state.hardware.memory) memory at home · \(plan.capacity == 1 ? "1 sample" : "2 samples") per day")
                Text("The clerk files up to 96 samples for testing your circuits. Field programs have the full machine when you leave.")
                if !plan.valid { Text("Those devices need separate sockets.").foregroundStyle(Theme.amber) }
                HStack {
                    action("Connect", .wire(plan))
                    Button("Reset draft") { plan = lab.home.layout ?? HomeLayout() }
                }
                if lab.home.layout == plan { Text("Connected · \(lab.home.archived) samples indexed").foregroundStyle(Theme.green) }
                Button("Inspect gate") { page = .guardICE }
            }
        }
    }

    private var guardian: some View {
        let home = lab.home
        return VStack(alignment: .leading, spacing: 14) {
            Text("Gate ICE   " + ice.mark).font(Theme.title)
            if let day = home.firstInstalled {
                Text("On duty since day \(day)   /   revision \(home.deployments)").foregroundStyle(Theme.dim)
            }
            HStack {
                Picker("Eye", selection: $ice.eye) {
                    ForEach(Guardian.Eye.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Picker("Response", selection: $ice.response) {
                    ForEach(Guardian.Response.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("Delegate", isOn: $ice.delegates).toggleStyle(.checkbox)
            }
            Text("A knock can come from anyone. A seal reader refuses unsigned callers. Shelter lends the archive for one shift.")
            HStack {
                Toggle("Test a sealed letter", isOn: $sealed).toggleStyle(.checkbox)
                Button("Rehearse") {
                    let old = home.guardICE?.decision(sealed: sealed).rawValue ?? "manual"
                    replay = "Installed → \(old)    Draft reads \(ice.eye.rawValue) → \(ice.decision(sealed: sealed).rawValue)"
                }
                action("Install", .install(ice))
            }
            if let replay { Text(replay).foregroundStyle(Theme.cyan) }
            if home.layout == nil { Button("Connect a network first") { page = .home } }
            Text("Clerk · \(home.paused ? "hosting" : home.layout == nil ? "offline" : "indexing")   \(home.archived) / 96    Gate · \(home.visit.rawValue)").foregroundStyle(Theme.green)
            if home.visit == .knocking || home.visit == .talking {
                HStack {
                    action("Ask why", .reply(.ask))
                    action("Offer shelter", .reply(.shelter))
                    action("Close gate", .reply(.refuse))
                }
            }
            ForEach(home.history.indices.reversed(), id: \.self) { Text(home.history[$0]) }
        }
    }

    private var market: some View {
        let m = lab.market
        return VStack(alignment: .leading, spacing: 14) {
            Text("Undertow   /   Today's quotes").font(Theme.title)
            Text("Prices move each morning. Death costs a day. Bought reports and passes expire after tomorrow.")
            action("Buy a brass pass · \(game.passPrice.inCredits)", .buyPass)
            Text("One use beside a single-lock side door on a paid small job. One tick. As loud as a bare Breaker.")
            if m.passUntil > 0 {
                Text(state.day > m.passUntil ? "Patched." : "Pass good through day \(m.passUntil)").foregroundStyle(Theme.amber)
            }
            Divider()
            if let lead = game.marketLead {
                Text(lead.target).font(Theme.heading)
                HStack {
                    action("Buy an entry sketch · \(game.chartPrice.inCredits)", .buyChart)
                    action("Sell your chart · \(game.buyerPrice.inCredits)", .sellChart)
                }
                Text(game.chartReport ?? "A broker can name one place. Only your own survey confirms what is there.")
                Text(m.sold.contains(lead.id) ? "Chart sold. Your copy stays." : "One buyer. Bring three surveyed places.")
            } else { Text("No chart broker has called yet.") }
        }
    }
}

/// Each pose is player-stepped so the gesture can be read with motion off.
struct Beetle: View {
    let pet: Companion?
    let step: Int

    var body: some View {
        let signal = pet?.learned == true && step == 3
        let lift = pet?.repair == .spring && (step == 1 || step == 3)
        let tilt = pet?.repair == .balance ? [0.0, -18, 18, 0][step] : 0
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            let ink = signal ? Theme.amber : Theme.cyan
            func line(_ points: [CGPoint], _ color: Color, _ width: CGFloat) {
                var path = Path()
                path.addLines(points)
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
                context.fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)), with: .color(color))
            }
            for side: CGFloat in [-1, 1] {
                line([.init(x: 8*side, y: -24), .init(x: 23*side, y: -47)], ink, 2)
                dot(23*side, -47, 4, side > 0 && pet == nil ? Theme.dim : ink)
                for i in -1...1 {
                    let y = CGFloat(i) * 17 + 10
                    let bent = pet == nil && i == 1 && side == -1
                    line([.init(x: 16*side, y: y), .init(x: 38*side, y: y-4),
                          .init(x: (bent ? 32 : 46)*side, y: y+10)], bent ? Theme.amber : Theme.dim, 3)
                }
                let span: CGFloat = pet?.learned == true && step == (side < 0 ? 1 : 2) ? 58 : 25
                var wing = Path()
                wing.move(to: .init(x: 2*side, y: -13))
                wing.addQuadCurve(to: .init(x: 6*side, y: 38), control: .init(x: 2*span*side, y: 0))
                wing.closeSubpath()
                context.fill(wing, with: .color(Theme.panel))
                context.stroke(wing, with: .color(ink), lineWidth: 2)
                dot(11*side, 7, 3, ink)
            }
            dot(0, -19, 16, ink)
            for x: CGFloat in [-6, 6] { dot(x, -21, 3, Theme.background) }
            dot(0, 29, signal ? 8 : 3, signal ? Theme.amber : Theme.violet)
        }
        .frame(width: 145, height: 130)
        .rotationEffect(.degrees(tilt)).offset(y: lift ? -14 : 0)
        .shadow(color: (signal ? Theme.amber : Theme.cyan).opacity(0.55), radius: 8)
        .accessibilityLabel(pet?.gesture ?? "Damaged creature")
    }
}

/// Project the socket coordinates and the top of each device onto the same plane.
private struct Backplane: View {
    let plan: HomeLayout
    let mark: String
    @State private var yaw = 0.6

    private func point(_ i: Int, _ height: CGFloat = 0) -> CGPoint {
        let x = i % 2 == 0 ? -85.0 : 85.0, z = i < 2 ? -85.0 : 85.0
        return project(x, z, height)
    }

    private func project(_ x: Double, _ z: Double, _ height: Double) -> CGPoint {
        CGPoint(x: 200 + x * cos(yaw) - z * sin(yaw), y: 170 + (z * cos(yaw) + x * sin(yaw)) * 0.55 - height)
    }

    private func box(_ context: inout GraphicsContext, _ socket: Int) {
        let x = socket % 2 == 0 ? -85.0 : 85.0, z = socket < 2 ? -85.0 : 85.0
        let height = socket == 0 ? 15.0 : socket == plan.archive ? 38.0 : socket == plan.gate ? 28.0 : 2.0
        let color = socket == plan.archive ? Theme.amber : socket == plan.gate ? Theme.violet : Theme.cyan
        let corners = [(-35.0,-35.0), (35.0,-35.0), (35.0,35.0), (-35.0,35.0)]
        func face(_ vertices: [CGPoint], _ fill: Color) {
            var p = Path()
            p.addLines(vertices)
            p.closeSubpath()
            context.fill(p, with: .color(fill))
            context.stroke(p, with: .color(color.opacity(0.85)), lineWidth: 1.4)
        }
        let base = corners.map { project(x+$0.0, z+$0.1, 0) }
        let lid = corners.map { project(x+$0.0, z+$0.1, height) }
        for i in 0..<4 {
            let j = (i + 1) % 4
            if base[i].x > base[j].x { face([base[i],base[j],lid[j],lid[i]], Theme.background) }
        }
        face(lid, Theme.panel)
        if height > 2 {
            for y in [-12.0,0,12] {
                var vent = Path()
                vent.move(to: project(x-17, z+y, height))
                vent.addLine(to: project(x+17, z+y, height))
                context.stroke(vent, with: .color(color), lineWidth: 2)
            }
        }
    }

    var body: some View {
        VStack {
            ZStack {
                Canvas { context, _ in
                    for link in plan.links {
                        var path = Path()
                        path.move(to: point(link[0]))
                        path.addLine(to: point(link[1]))
                        context.stroke(path, with: .color(plan.valid ? Theme.cyan : Theme.red), lineWidth: 3)
                    }
                    for socket in (0..<4).sorted(by: { point($0).y < point($1).y }) {
                        box(&context, socket)
                    }
                }
                ForEach(0..<4) { i in
                    let active = i == 0 || i == plan.archive || i == plan.gate
                    let label = i == 0 ? "CPU" : i == plan.archive ? "Archive" : i == plan.gate ? mark + " Gate" : "Free"
                    Text("\(i)  \(label)").font(Theme.heading)
                        .foregroundStyle(active ? Theme.text : Theme.dim).padding(4).background(Theme.background)
                        .position(point(i, -30))
                }
            }.frame(width: 400, height: 300).background(Theme.panel.opacity(0.55))
            Slider(value: $yaw, in: 0...6.28) { Text("Rotate") }
        }.frame(width: 400)
    }
}
