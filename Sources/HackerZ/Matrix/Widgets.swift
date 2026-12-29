import HackerZCore
import SwiftUI

/// What you came for, and what a dead copy left behind.
struct GoalWidget: View {
    let session: Session

    var body: some View {
        let hasRecord = session.state.run?.hasRecord == true
        WidgetFrame(widget: .goal, board: session.widgets, title: session.scenario.inquiry.map { "Case \($0.title)" }, accent: Theme.violet) {
            VStack(alignment: .leading, spacing: 4) {
                if let inquiry = session.scenario.inquiry {
                    Text(inquiry.question).font(session.widgets.caption).fixedSize(horizontal: false, vertical: true)
                    let facts = session.game.facts(of: session.scenario).count, papers = session.game.documents(at: session.state.run?.position ?? "").count
                    Text("\(facts) \(facts == 1 ? "fact" : "facts") so far" + (papers > 0 ? ", more right here" : "")).font(session.widgets.caption).foregroundStyle(papers > 0 ? Theme.green : Theme.dim)
                        .help("Type \"case\" in the terminal, or open the case book at your desk.")
                } else {
                    step("Copy \(session.scenario.prizeName)", isDone: hasRecord || session.game.isDone(session.scenario))
                }
                ForEach(session.game.knownLoot) { loot in
                    Label("\(session.name(loot.node)): \(loot.worth.inCredits)", systemImage: "bag").font(session.widgets.caption).foregroundStyle(Theme.amber)
                        .help("\(loot.name.prefix(1).uppercased() + loot.name.dropFirst()). Not needed, but somebody would pay for it.")
                }
                if session.scenario.inquiry == nil { step("Leave through an exit", isDone: false) }
                else if hasRecord { step("Get \(session.scenario.prizeName) out", isDone: false) }
                if let echo = session.game.echo {
                    let haul = session.game.worth(echo.haul.loot)
                    Label("\(Session.label(echo.version)) lies at \(session.name(echo.node))", systemImage: "figure.fall")
                        .font(session.widgets.caption).foregroundStyle(Theme.violet)
                        .help("Go there to get back its programs\(echo.memory.map { " and \"\(session.memoryTitle($0))\"" } ?? "")\(haul > 0 ? " and \(haul.inCredits)" : "").")
                }
            }
        }
    }

    private func step(_ text: String, isDone: Bool) -> some View {
        Label(text, systemImage: isDone ? "checkmark.square.fill" : "square")
            .font(session.widgets.caption).foregroundStyle(isDone ? Theme.green : Theme.text)
            .accessibilityLabel("\(text), \(isDone ? "done" : "still to do")")
    }
}

/// The whole network from above, however the big view is turned.
struct MapWidget: View {
    let session: Session

    var body: some View {
        WidgetFrame(widget: .map, board: session.widgets, title: session.game.isDark ? "Your map" : nil) {
            // Moves with the ICE in the big view.
            let ice = session.scene.icePositions
            Canvas { context, size in draw(in: &context, size, ice) }
                .frame(height: 118 * session.widgets.zoom)
                .accessibilityHidden(true)
            if session.game.isDark {
                let drawn = session.scenario.nodes.count { session.game.insight($0.id) == .surveyed }, open = session.game.looseEnds(in: session.scenario).count
                // How much there is altogether is nothing one could know.
                Text("\(drawn) \(drawn == 1 ? "place" : "places"), \(open) loose \(open == 1 ? "end" : "ends")").font(session.widgets.caption).foregroundStyle(Theme.dim)
            }
        }
    }

    private func draw(in context: inout GraphicsContext, _ size: CGSize, _ icePositions: [String: SIMD3<Float>]) {
        guard let run = session.state.run else { return }
        let nodes = session.scenario.nodes.filter { session.game.insight($0.id) > .none }.map { (id: $0.id, place: session.scene.position($0.id)) }
        guard let left = nodes.map(\.place.x).min(), let right = nodes.map(\.place.x).max(),
              let back = nodes.map(\.place.z).min(), let front = nodes.map(\.place.z).max() else { return }
        let margin: CGFloat = 9
        // Never larger than this, or two rooms would fill the map.
        let scale = min(13, (size.width - margin * 2) / max(0.1, CGFloat(right - left)), (size.height - margin * 2) / max(0.1, CGFloat(front - back)))
        func spot(_ p: SIMD3<Float>) -> CGPoint {
            CGPoint(x: size.width / 2 + CGFloat(p.x - (left + right) / 2) * scale, y: size.height / 2 + CGFloat(p.z - (back + front) / 2) * scale)
        }
        func square(_ center: CGPoint, _ radius: CGFloat) -> CGRect {
            CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        }

        for edge in session.scenario.edges where session.game.isKnown(edge) {
            var line = Path()
            line.move(to: spot(session.scene.position(edge.a)))
            line.addLine(to: spot(session.scene.position(edge.b)))
            context.stroke(line, with: .color(Theme.line), style: StrokeStyle(lineWidth: 1, dash: edge.oneWay ? [3, 3] : []))
        }
        for node in nodes {
            let center = spot(node.place), color = MatrixScene.color(of: node.id, in: session.game)
            if session.game.insight(node.id) == .surveyed {
                context.fill(Path(square(center, 3.5)), with: .color(color.opacity(run.visited.contains(node.id) ? 1 : 0.6)))
            } else {
                context.stroke(Path(square(center, 3)), with: .color(color.opacity(0.8)), lineWidth: 1)
            }
            if session.focus == node.id { context.stroke(Path(square(center, 6.5)), with: .color(.white), lineWidth: 1.5) }
        }
        for loot in session.game.knownLoot {
            let center = spot(session.scene.position(loot.node))
            context.fill(Path(square(CGPoint(x: center.x - 7, y: center.y + 5), 2.2)), with: .color(Theme.amber))
        }
        if let echo = session.game.echo {
            context.stroke(Path(ellipseIn: square(spot(session.scene.position(echo.node)), 6.5)), with: .color(Theme.violet), lineWidth: 1.5)
        }
        for (index, item) in run.running.enumerated() {
            let center = spot(session.scene.position(item.node))
            context.fill(Path(ellipseIn: square(CGPoint(x: center.x + 7, y: center.y - 4 + CGFloat(index) * 5), 2)), with: .color(item.program.payload.color))
        }
        for ice in run.ice where session.game.sense(ice) == .heard {
            guard let bearing = session.game.bearing(of: ice) else { continue }
            context.stroke(Path(ellipseIn: square(spot(session.scene.position(bearing.node)), bearing.isBeyond ? 10 : 6.5)), with: .color(Theme.amber), style: StrokeStyle(lineWidth: 1.5, dash: [2, 2.5]))
        }
        for ice in run.ice where session.game.sense(ice) == .seen {
            let center = spot(icePositions[ice.id] ?? session.scene.position(ice.position))
            let r: CGFloat = ice.kind == .black ? 6.5 : 5
            var diamond = Path()
            diamond.addLines([CGPoint(x: center.x, y: center.y - r), CGPoint(x: center.x + r, y: center.y),
                              CGPoint(x: center.x, y: center.y + r), CGPoint(x: center.x - r, y: center.y)])
            diamond.closeSubpath()
            context.fill(diamond, with: .color(ice.isAwake ? Theme.red : Theme.dim.opacity(0.6)))
        }
        let here = spot(session.scene.position(run.position))
        context.stroke(Path(ellipseIn: square(here, 7.5)), with: .color(.white), lineWidth: 1.5)
        context.fill(Path(ellipseIn: square(here, 3)), with: .color(.white))
    }
}

/// What happens if you just wait. The same simulation that decides it for real, played ahead.
struct NextWidget: View {
    let session: Session
    private static let rows = 5

    private struct Row: Identifiable {
        let id: Int
        let ticks: Int
        let text: String
        let color: Color
        var isIce = false
    }

    var body: some View {
        WidgetFrame(widget: .next, board: session.widgets, isLit: session.isLit(.next)) {
            let rows = rows
            VStack(alignment: .leading, spacing: 3) {
                if rows.isEmpty { Text("Nothing you know of.").font(session.widgets.caption).foregroundStyle(Theme.dim) }
                ForEach(rows) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(row.ticks)").foregroundStyle(Theme.dim).frame(width: 16 * session.widgets.zoom, alignment: .trailing)
                        Text(row.text).foregroundStyle(row.color).lineLimit(1).truncationMode(.tail).help(row.text)
                    }
                    .font(session.widgets.caption)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("In \(row.ticks) \(row.ticks == 1 ? "tick" : "ticks"): \(row.text)")
                }
            }
            // Always the same height, so that nothing jumps about.
            .frame(minHeight: 88, alignment: .topLeading)
        }
    }

    private var rows: [Row] {
        var rows: [Row] = []
        for (index, next) in session.game.upcoming().enumerated() {
            guard let (text, color) = tell(next.event) else { continue }
            let isIce = if case .iceMoved(_, _, let to) = next.event { to != session.state.run?.position } else { false }
            rows.append(Row(id: index, ticks: next.ticks, text: text, color: color, isIce: isIce))
        }
        // What your programs do matters more than who walks where.
        while rows.count > Self.rows, let last = rows.lastIndex(where: \.isIce) { rows.remove(at: last) }
        return Array(rows.prefix(Self.rows))
    }

    private func tell(_ event: HackerZCore.Event) -> (String, Color)? {
        switch event {
        case .lockWeakened(let node, let left): ("\(session.name(node)): \(left) \(left == 1 ? "lock" : "locks") left", Theme.amber)
        case .unlocked(let node): ("\(session.name(node)) opens", Theme.green)
        case .surveyed(let node): ("You know \(session.name(node))", Theme.blue)
        case .recordTaken: ("\(session.prizeAtStart) is copied", Theme.violet)
        case .fired(_, let node): session.game.holdsRecord(node) ? nil : ("Files copied at \(session.name(node))", Theme.green)
        case .fizzled(let program, _): ("\(program.name) has nothing to do", Theme.amber)
        case .faded(let program, let node): ("\(program.name) at \(session.name(node)) ends", Theme.amber)
        case .iceWoke(let id): ("\(session.iceName(id)) is back", Theme.amber)
        case .exitClosed(let node): ("\(session.name(node)) closes", Theme.red)
        case .lockdown: ("LOCKDOWN", Theme.red)
        case .iceMoved(let id, _, let to):
            to == session.state.run?.position ? ("\(session.iceName(id)) comes here", Theme.red)
                : ("\(session.iceName(id)) → \(session.name(to))", Theme.dim)
        case .caught(let id): ("\(session.iceName(id)) sees you", Theme.red)
        case .flatlined(let id, _): ("\(session.iceName(id)) gets you", Theme.red)
        default: nil
        }
    }
}

/// Your machine and what it is busy with.
struct SystemWidget: View {
    let session: Session

    var body: some View {
        let hardware = session.state.hardware
        WidgetFrame(widget: .system, board: session.widgets, isLit: session.isLit(.system)) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 12) {
                    part("CPU", hardware.cores == 1 ? "1 core" : "\(hardware.cores) cores", hardware.cores, Theme.cyan)
                        .help("Running programs share the cores. A Breaker needs \(Balance.breakerWork) units of work per lock, a core does one per tick.")
                    part("GPU", hardware.gpu == 0 ? "none" : hardware.gpu == 1 ? "1 core" : "\(hardware.gpu) cores", hardware.gpu, Theme.violet)
                        .help("AI programs do not run without one.")
                }
                memory(hardware.memory)
                if session.state.nursery.busy {
                    let lab = session.state.nursery
                    Text(lab.watching ? "Nib • watching here" : "Nib • \(lab.remaining) GPU work left")
                        .font(session.widgets.caption).foregroundStyle(Theme.violet)
                }
                running
            }
            .disabled(session.isPlayingOut)
        }
    }

    private func part(_ name: String, _ amount: String, _ count: Int, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Text(name).foregroundStyle(Theme.dim)
            HStack(spacing: 2) {
                ForEach(0..<max(1, count), id: \.self) { _ in
                    Rectangle().fill(count == 0 ? .clear : color).frame(width: 7, height: 9)
                        .overlay { Rectangle().strokeBorder(count == 0 ? Theme.dim.opacity(0.7) : color, style: StrokeStyle(lineWidth: 1, dash: count == 0 ? [2, 2] : [])) }
                }
            }
            Text(amount).foregroundStyle(count == 0 ? Theme.dim : Theme.text)
        }
        .font(session.widgets.caption)
        .accessibilityElement(children: .combine)
    }

    private func memory(_ total: Int) -> some View {
        let used = (session.state.run?.running ?? []).flatMap { Array(repeating: $0.program.payload.color, count: $0.program.footprint) }
            + Array(repeating: Theme.violet, count: session.state.nursery.memory)
        return HStack(spacing: 5) {
            Text("MEM").foregroundStyle(Theme.dim)
            HStack(spacing: 2) {
                ForEach(0..<total, id: \.self) { slot in
                    Rectangle().fill(slot < used.count ? used[slot] : Theme.line.opacity(0.45)).frame(height: 9)
                }
            }
            Text("\(used.count) of \(total)")
        }
        .font(session.widgets.caption)
        .help("Every running program takes up memory. What does not fit has to wait.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Memory: \(used.count) of \(total) in use")
    }

    @ViewBuilder private var running: some View {
        let left = session.game.ticksLeft
        if session.state.run?.running.isEmpty != false {
            if !session.state.nursery.busy { Text("Nothing is running.").font(session.widgets.caption).foregroundStyle(Theme.dim) }
        }
        ForEach(session.state.run?.running ?? []) { item in
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: Part(item.program.payload).symbol).font(.system(size: 10)).frame(width: 12).foregroundStyle(item.program.payload.color)
                    Text("\(item.program.name), \(session.name(item.node))").lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    if let ticks = left[item.id] { Text("\(ticks)").foregroundStyle(item.program.payload.color) }
                    Button { session.perform(.stop(item.id)) } label: {
                        Image(systemName: "stop.fill").font(.system(size: 8)).frame(width: 16, height: 16).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.dim)
                    .help("Stop it and free its memory. Takes no time.")
                    .accessibilityLabel("Stop \(item.program.name)")
                }
                HStack(spacing: 8) {
                    if item.stage == .working {
                        GeometryReader { space in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Theme.line.opacity(0.45))
                                Rectangle().fill(item.program.payload.color).frame(width: space.size.width * item.progress)
                            }
                        }
                        .frame(height: 3)
                    }
                    if let note = note(item) { Text(note).font(.system(size: 10.5 * session.widgets.zoom, design: .monospaced)).foregroundStyle(Theme.dim).lineLimit(1) }
                }
                .padding(.leading, 18)
            }
            .font(session.widgets.caption)
        }
    }

    private func note(_ item: Running) -> String? {
        switch item.stage {
        case .waiting: item.program.payload == .leech ? "waits for the lock" : "waits for ICE"
        case .holding: "keeps it quiet"
        case .watching: "watches"
        case .working: session.state.run?.isQuiet(item.node) == true ? "not heard" : nil
        }
    }
}

/// What the ICE has learned about your tricks so far.
struct KnowledgeWidget: View {
    let session: Session

    var body: some View {
        WidgetFrame(widget: .knowledge, board: session.widgets, accent: Theme.amber, isLit: session.isLit(.knowledge)) {
            let known = Part.allCases.filter { session.state.familiarity($0) > .unknown }
            VStack(alignment: .leading, spacing: 4) {
                if known.isEmpty { Text("Nothing about you. Yet.").foregroundStyle(Theme.dim) }
                ForEach(known, id: \.self) { part in
                    HStack {
                        Image(systemName: part.symbol).font(.system(size: 10)).frame(width: 14)
                        Text(part.name)
                        Spacer()
                        Text(session.state.familiarity(part).label).foregroundStyle(session.state.familiarity(part).color)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(session.widgets.caption)
        }
        .help("Known parts make more noise, and in the end they are blocked. The ICE forgets a little every night.")
    }
}
