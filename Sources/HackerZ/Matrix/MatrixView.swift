import HackerZCore
import SwiftUI

/// Inside the network: everything you can touch. The 3D picture behind it is the NetworkView.
struct MatrixView: View {
    let session: Session
    @State private var lastDrag = CGSize.zero
    @State private var turned = false
    @State private var lastZoom = 1.0

    var body: some View {
        GeometryReader { space in
            ZStack {
                Color.clear.contentShape(.rect)
                    .gesture(orbit(in: space.size)).simultaneousGesture(pinch)
                    .accessibilityHidden(true)
                Group {
                    labels(in: space.size)
                    HUD(session: session, size: space.size)
                }
                .accessibilityHidden(session.showsFiles)
                if session.showsFiles { files }
                // On top of everything, and above your programs or, while you read, above the page.
                Subtitle(voice: session.sound.voice, host: session.scenario.target, scale: Enlarged<EmptyView>.scale(in: space.size))
                    .padding(session.showsFiles ? .top : .bottom, session.showsFiles ? 10 : 88)
                    .padding(.leading, session.showsFiles ? 0 : margins.left).padding(.trailing, session.showsFiles ? 0 : margins.right)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: session.showsFiles ? .top : .bottom)
                if let problem = session.scene.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").padding().background(Theme.panel).foregroundStyle(Theme.red)
                }
            }
            // Nothing floats in front of the room on the way through the screen.
            .opacity(session.scene.isCrossing ? 0 : 1)
            .allowsHitTesting(!session.scene.isCrossing)
            .animation(.easeInOut(duration: 0.5), value: session.scene.isCrossing)
            .coordinateSpace(.named(WidgetBoard.window))
            .onChange(of: Room(size: space.size, taken: session.widgets.taken), initial: true) { session.scene.fit($1.size, margins, around: $1.taken) }
        }
        .background(KeyCatcher(session: session))
    }

    private struct Room: Equatable { let size: CGSize, taken: [CGRect]? }

    /// Room on the left and right that belongs to the widgets, if they need all of it.
    private var margins: (left: CGFloat, right: CGFloat) {
        session.widgets.isCleared ? (70, 140) : (Widget.leftWidth * session.widgets.zoom + 20, Widget.rightWidth * session.widgets.zoom + 20)
    }

    private var files: some View {
        ZStack {
            Theme.background.opacity(0.86).ignoresSafeArea().onTapGesture { session.showsFiles = false }
            VStack(alignment: .trailing, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    FilesPanel(session: session).frame(width: 290)
                    ReaderPanel(session: session)
                }
                CoachCard(session: session)
                HStack(spacing: 14) {
                    Text("Reading costs no time.").font(session.widgets.caption).foregroundStyle(Theme.dim)
                    Button("Back to Work") { session.showsFiles = false }.buttonStyle(NeonButton()).help("Esc")
                }
            }
            .frame(maxWidth: 1020, maxHeight: 620)
            .padding(30)
        }
    }

    private func orbit(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                guard lastDrag != .zero || hypot(drag.translation.width, drag.translation.height) >= 4 else { return }
                turned = true
                session.scene.turn(Float(drag.translation.width - lastDrag.width), Float(drag.translation.height - lastDrag.height))
                lastDrag = drag.translation
            }
            .onEnded { drag in
                defer { lastDrag = .zero; turned = false }
                guard !turned, !session.isPlayingOut, lastZoom == 1,
                      let node = session.scene.pick(drag.location, in: size, game: session.game) else { return }
                session.choose(node)
            }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { pinch in
                session.scene.zoom(Float(lastZoom / pinch.magnification))
                lastZoom = pinch.magnification
            }
            .onEnded { _ in lastZoom = 1 }
    }

    // MARK: Labels

    private func labels(in size: CGSize) -> some View {
        let places = labelPlaces(in: size)
        return ZStack {
            ForEach(session.scenario.nodes) { node in
                if let point = places.nodes[node.id] {
                    NodeLabel(session: session, node: node).position(point).zIndex(session.focus == node.id ? 1 : 0)
                }
            }
            if let run = session.state.run, let rival = run.rivalName, let node = run.rivalNode,
               let place = places.nodes[node], session.game.insight(node) >= .named {
                Label(rival, systemImage: "figure.walk").font(session.widgets.caption).foregroundStyle(Theme.violet)
                    .padding(4).background(Theme.background.opacity(0.88))
                    .position(x: place.x, y: place.y + 28 * session.widgets.zoom).allowsHitTesting(false)
            }
            ForEach(session.state.run?.ice ?? []) { ice in
                if let point = places.ice[ice.id] {
                    if session.game.sense(ice) == .seen { IceLabel(session: session, ice: ice).position(point) }
                    else { RumourLabel(session: session, ice: ice, count: places.heard[ice.id] ?? 1).position(point) }
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Names go below their node and above their ICE. Where they would cover each other, they make room.
    private func labelPlaces(in size: CGSize) -> (nodes: [NodeID: CGPoint], ice: [String: CGPoint], heard: [String: Int]) {
        guard let run = session.state.run else { return ([:], [:], [:]) }
        let targets = session.targets
        var taken: [CGRect] = []
        func settle(_ start: CGRect, up: Bool) -> CGRect {
            var rect = start
            for _ in 0..<4 {
                guard let other = taken.first(where: { $0.intersects(rect) }) else { return rect }
                rect.origin.y = up ? other.minY - rect.height - 1 : other.maxY + 1
                // Too far away it would look like the name of something else. Then rather overlap.
                if abs(rect.minY - start.minY) > 40 { return start }
            }
            return start
        }

        var nodes: [NodeID: CGPoint] = [:]
        // Where you are and where you can go keeps its place, the rest moves.
        func rank(_ node: NodeID) -> Int { node == run.position ? 0 : targets.contains(node) ? 1 : 2 }
        for node in session.scenario.nodes.filter({ session.game.insight($0.id) > .none }).sorted(by: { (rank($0.id), $0.id) < (rank($1.id), $1.id) }) {
            guard let point = session.scene.view.project(session.scene.doorstep(node.id), in: size) else { continue }
            let label = NodeLabel(session: session, node: node).roughSize
            let rect = settle(CGRect(x: point.x - label.width / 2, y: point.y + 2, width: label.width, height: label.height), up: false)
            taken.append(rect)
            nodes[node.id] = CGPoint(x: rect.midX, y: rect.midY)
        }

        var pieces: [String: CGPoint] = [:]
        // Several noises from one place share a label, that of the first.
        var heard: [String: Int] = [:], first: [String: String] = [:]
        for ice in run.ice {
            if session.game.sense(ice) == .heard, let bearing = session.game.bearing(of: ice) {
                let source = "\(bearing.node) \(bearing.isBeyond)", owner = first[source] ?? ice.id
                first[source] = owner
                heard[owner, default: 0] += 1
                if owner != ice.id { continue }
            }
            guard let place = session.game.sense(ice) == .seen ? session.scene.icePositions[ice.id] : session.scene.rumourPositions[ice.id],
                  let point = session.scene.view.project(place + [0, ice.kind == .black ? 2.0 : 0.95, 0], in: size) else { continue }
            let label = CGSize(width: 128, height: 35), top: CGFloat = 64
            let start = CGRect(x: point.x - label.width / 2, y: max(top, point.y - 8 - label.height / 2), width: label.width, height: label.height)
            var rect = settle(start, up: true)
            // Not under the trace bar.
            if rect.minY < top { rect = settle(start, up: false) }
            taken.append(rect)
            pieces[ice.id] = CGPoint(x: rect.midX, y: rect.midY)
        }
        return (nodes, pieces, heard)
    }
}

/// The button that stands for a node. Click it to go there, or to aim the armed program at it.
private struct NodeLabel: View {
    let session: Session
    let node: Scenario.Node

    var body: some View {
        let isTarget = session.targets.contains(node.id)
        let isHere = session.state.run?.position == node.id
        let color = MatrixScene.color(of: node.id, in: session.game)
        Button { session.choose(node.id) } label: {
            VStack(spacing: 2) {
                HStack(spacing: 5) {
                    if let symbol { Image(systemName: symbol).font(.system(size: 10)) }
                    if insight == .glimpsed { Image(systemName: "questionmark").font(.system(size: 10)) }
                    Text(name).font(session.widgets.heading)
                    if lock > 1 { Text("×\(lock)").font(session.widgets.caption) }
                    if hasPapers { Image(systemName: "doc.text").font(.system(size: 10)) }
                    if hasLoot { Image(systemName: "bag.fill").font(.system(size: 10)).foregroundStyle(Theme.amber) }
                }
                if let note { Text(note).font(session.widgets.caption).foregroundStyle(Theme.text) }
                ForEach(session.state.run?.running.filter { $0.node == node.id } ?? []) { item in
                    Text(progress(of: item)).font(.system(size: 10.5 * session.widgets.zoom, design: .monospaced)).foregroundStyle(item.program.payload.color)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(isHere ? .white : color)
            .background(Theme.background.opacity(isTarget || isHere ? 0.88 : 0.5))
            .overlay { Rectangle().strokeBorder(border(isTarget, isHere, color), lineWidth: session.focus == node.id ? 2 : 1) }
            .opacity(isTarget || isHere ? 1 : 0.62)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .lit(session.isLit(.node(node.id)))
        .onHover { inside in
            if inside { session.focus = node.id } else if session.focus == node.id { session.focus = nil }
        }
        .accessibilityLabel(spoken)
    }

    /// Close enough to keep labels apart. Leaves out the note, or pointing at a node would push the others around.
    var roughSize: CGSize {
        let signs = [symbol != nil, lock > 1, hasLoot, hasPapers, insight == .glimpsed].count { $0 }
        let running = session.state.run?.running.filter { $0.node == node.id } ?? []
        let width = max(CGFloat(name.count) * 7.3 + CGFloat(signs) * 17, running.map { CGFloat(progress(of: $0).count) * 6.5 }.max() ?? 0)
        return CGSize(width: (width + 16) * session.widgets.zoom, height: (23 + CGFloat(running.count) * 15) * session.widgets.zoom)
    }

    private func progress(of item: Running) -> String {
        let name = item.program.circuit == nil ? Part(item.program.payload).name : item.program.name
        if item.stage == .watching { return "\(name) watches" }
        guard let ticks = session.game.ticksLeft[item.id] else { return "\(name) waits" }
        return "\(name), \(ticks) \(ticks == 1 ? "tick" : "ticks")"
    }

    /// Only once you have seen it.
    private var hasLoot: Bool { session.game.knownLoot.contains { $0.node == node.id } }
    private var lock: Int { session.game.lock(of: node.id) }
    private var insight: Insight { session.game.insight(node.id) }
    /// Where nobody has been there is only an address.
    private var name: String { insight == .glimpsed ? session.scenario.addresses[node.id] ?? "" : node.name }
    private var hasPapers: Bool { insight == .surveyed && !session.game.documents(at: node.id).isEmpty }

    private var symbol: String? {
        if session.state.run?.position == node.id { return "location.fill" }
        if lock > 0 { return "lock.fill" }
        if node.exitClosesAfter != nil, insight >= .named { return session.game.exitIsOpen(node.id) ? "door.left.hand.open" : "door.left.hand.closed" }
        return nil
    }

    /// The price of what a click would do.
    private var note: String? {
        if insight >= .named, let ticks = session.game.ticksUntilClosed(node.id) { return "closes in \(ticks)" }
        guard session.focus == node.id, session.targets.contains(node.id) else { return nil }
        guard let program = session.armed.flatMap(session.game.program) else {
            let lost = session.game.stopped(byMovingTo: node.id).map(\.program.name)
            return "1 tick" + (lost.isEmpty ? "" : ", stops " + lost.joined(separator: " and "))
        }
        let plan = session.game.forecast(program, at: node.id)
        let times = plan.results > 1 ? "\(plan.results) × " : ""
        let noise = "+\(times)\(plan.noise)% noise" + (plan.dependsOnBadge ? ", if the badge holds" : "")
            + (plan.isCovered ? ", not heard" : plan.noise >= Balance.audibleNoise ? ", ICE can hear it" : "")
        let ticks = "\(plan.time) \(plan.time == 1 ? "tick" : "ticks")"
        if program.payload == .surveyor, program.delivery == .delayed { return "\(ticks), then it stays, \(noise)" }
        guard program.payload == .lull else { return "\(ticks), \(noise)" }
        return program.delivery == .delayed ? "waits for ICE, \(noise)" : "quiet for \(ticks), \(noise)"
    }

    private func border(_ isTarget: Bool, _ isHere: Bool, _ color: Color) -> Color {
        if session.focus == node.id { return .white }
        return isTarget ? color : isHere ? .white.opacity(0.7) : .clear
    }

    private var spoken: String {
        var words = [insight == .glimpsed ? "Unknown place \(name)" : name]
        if insight == .named { words.append("you have only read about it") }
        if session.state.run?.position == node.id { words.append("you are here") }
        if lock > 0 { words.append("locked, \(lock)") }
        if node.exitClosesAfter != nil, insight >= .named { words.append(session.game.exitIsOpen(node.id) ? "exit" : "closed exit") }
        if hasPapers { words.append("has files") }
        if hasLoot { words.append("has something that sells") }
        if session.targets.contains(node.id) { words.append(session.armed == nil ? "can go there" : "in reach") }
        return words.joined(separator: ", ")
    }
}

/// Something that you hear but don't see.
private struct RumourLabel: View {
    let session: Session
    let ice: Ice
    let count: Int

    var body: some View {
        if let bearing = session.game.bearing(of: ice) {
            Text((bearing.isBeyond ? "something, further on" : "something moves") + (count > 1 ? " ×\(count)" : "")).font(.system(size: 10.5 * session.widgets.zoom, design: .monospaced))
                .foregroundStyle(Theme.amber)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(Theme.background.opacity(0.75))
                .fixedSize()
                .allowsHitTesting(false)
                .accessibilityLabel("\(count > 1 ? "\(count) things move" : "Something moves") \(bearing.isBeyond ? "beyond" : "at") \(session.name(bearing.node))")
        }
    }
}

private struct IceLabel: View {
    let session: Session
    let ice: Ice

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: ice.kind == .black ? "xmark.octagon.fill" : ice.isAwake ? "eye.fill" : "moon.zzz.fill").font(.system(size: 10))
                Text(session.iceName(ice.id)).font(session.widgets.heading)
            }
            Text(status).font(.system(size: 10.5 * session.widgets.zoom, design: .monospaced))
        }
        .foregroundStyle(ice.isAwake ? Theme.red : Theme.dim)
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(Theme.background.opacity(0.75))
        .fixedSize()
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(session.iceName(ice.id)) at \(session.name(ice.position)), \(status)")
    }

    private var status: String {
        if ice.isReporting { return "reporting you, \(ice.idleTicks)" }
        if !ice.isAwake { return "asleep, \(ice.idleTicks)" }
        switch ice.mode {
        case .hunt: return "hunting you"
        case .search: return "looking around"
        case .investigate(let node): return "heard something: \(session.name(node))"
        case .patrol:
            guard session.game.has(.foresight), let next = session.game.nextStep(of: ice) else { return "on patrol" }
            return "\(session.name(next)) in \(session.game.ticksUntilStep(of: ice))"
        }
    }
}

/// Keys work wherever the focus is, except while a phrase is being typed. Scrolling zooms.
private struct KeyCatcher: NSViewRepresentable {
    let session: Session

    func makeNSView(context: Context) -> NSView {
        context.coordinator.start(session)
        return NSView()
    }

    func updateNSView(_ view: NSView, context: Context) {}
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.stop() }
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var monitor: Any?

        func start(_ session: Session) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { event in
                guard !session.showsWorkshop, event.window?.attachedSheet == nil else { return event }
                if event.type == .scrollWheel {
                    guard session.shownPhase == .run, abs(event.scrollingDeltaY) > 0 else { return event }
                    session.scene.zoom(Float(exp(-event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.004 : 0.06))))
                    return event
                }
                if session.isTyping, session.shownPhase == .run, event.window?.firstResponder is NSTextView,
                   event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                   let key = Self.key(event), session.pressWhileTyping(key) { return nil }
                guard !(event.window?.firstResponder is NSTextView),
                      event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                      let key = Self.key(event), session.press(key) else { return event }
                return nil
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private static func key(_ event: NSEvent) -> KeyEquivalent? {
            switch event.keyCode {
            case 123: .leftArrow
            case 124: .rightArrow
            case 125: .downArrow
            case 126: .upArrow
            case 36, 76: .return
            case 53: .escape
            case 49: .space
            case 48: .tab
            default: event.charactersIgnoringModifiers?.lowercased().first.map { KeyEquivalent($0) }
            }
        }
    }
}
