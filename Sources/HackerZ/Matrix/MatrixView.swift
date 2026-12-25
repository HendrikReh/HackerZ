import HackerZCore
import RealityKit
import SwiftUI

/// Inside the network: the 3D scene with everything you can touch on top.
struct MatrixView: View {
    let session: Session
    @State private var updates: EventSubscription?
    @State private var lastDrag = CGSize.zero
    @State private var lastZoom = 1.0

    var body: some View {
        GeometryReader { space in
            ZStack {
                network
                    .gesture(orbit).simultaneousGesture(pinch)
                    .accessibilityHidden(true)
                Group {
                    labels(in: space.size)
                    HUD(session: session)
                }
                .accessibilityHidden(session.showsFiles)
                if session.showsFiles { files }
                if let problem = session.scene.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").padding().background(Theme.panel).foregroundStyle(Theme.red)
                }
            }
            .onChange(of: space.size, initial: true) { _, size in session.scene.fit(size) }
        }
        .background(KeyCatcher(session: session))
    }

    private var files: some View {
        ZStack {
            Theme.background.opacity(0.86).ignoresSafeArea().onTapGesture { session.showsFiles = false }
            VStack(alignment: .trailing, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    FilesPanel(session: session).frame(width: 290)
                    ReaderPanel(session: session)
                }
                HStack(spacing: 14) {
                    Text("Reading costs no time.").font(Theme.small).foregroundStyle(Theme.dim)
                    Button("Back to Work") { session.showsFiles = false }.buttonStyle(NeonButton()).help("Esc")
                }
            }
            .frame(maxWidth: 1020, maxHeight: 620)
            .padding(30)
        }
    }

    private var network: some View {
        RealityView { content in
            content.camera = .virtual
            content.renderingEffects.customPostProcessing = .effect(Glow(mood: session.scene.mood))
            await session.scene.build()
            // The view comes back after every visit to the desk, the scene stays the same.
            content.add(session.scene.root)
            updates = content.subscribe(to: SceneEvents.Update.self) { [scene = session.scene] event in
                scene.update(Float(event.deltaTime))
            }
        }
        .ignoresSafeArea()
    }

    private var orbit: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { drag in
                session.scene.turn(Float(drag.translation.width - lastDrag.width), Float(drag.translation.height - lastDrag.height))
                lastDrag = drag.translation
            }
            .onEnded { _ in lastDrag = .zero }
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
        ZStack {
            ForEach(session.scenario.nodes) { node in
                if let point = session.scene.view.project(session.scene.position(node.id) - [0, 1.25, 0], in: size) {
                    NodeLabel(session: session, node: node).position(x: point.x, y: point.y + 16)
                }
            }
            let places = icePlaces(in: size)
            ForEach(session.state.run?.ice ?? []) { ice in
                if let point = places[ice.id] { IceLabel(session: session, ice: ice).position(point) }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// Above each piece of ICE, but never under the trace bar or on top of each other.
    private func icePlaces(in size: CGSize) -> [String: CGPoint] {
        var places: [String: CGPoint] = [:]
        for ice in session.state.run?.ice ?? [] {
            guard let place = session.scene.icePositions[ice.id],
                  var point = session.scene.view.project(place + [0, ice.kind == .black ? 1.7 : 0.75, 0], in: size) else { continue }
            point.y = max(point.y - 8, 82)
            while let other = places.values.first(where: { abs($0.x - point.x) < 170 && abs($0.y - point.y) < 34 }) { point.y = other.y + 34 }
            places[ice.id] = point
        }
        return places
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
                    Text(node.name).font(Theme.heading)
                    if lock > 1 { Text("×\(lock)").font(Theme.small) }
                    if !session.game.documents(at: node.id).isEmpty { Image(systemName: "doc.text").font(.system(size: 10)) }
                }
                if let note { Text(note).font(Theme.small).foregroundStyle(Theme.text) }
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
        .onHover { inside in
            if inside { session.focus = node.id } else if session.focus == node.id { session.focus = nil }
        }
        .accessibilityLabel(spoken)
    }

    private var lock: Int { session.state.run?.locks[node.id] ?? 0 }

    private var symbol: String? {
        if session.state.run?.position == node.id { return "location.fill" }
        if lock > 0 { return "lock.fill" }
        if node.exitClosesAfter != nil { return session.game.exitIsOpen(node.id) ? "door.left.hand.open" : "door.left.hand.closed" }
        return nil
    }

    /// The price of what a click would do.
    private var note: String? {
        if let ticks = session.game.ticksUntilClosed(node.id) { return "closes in \(ticks)" }
        guard session.focus == node.id, session.targets.contains(node.id) else { return nil }
        guard let program = session.armed.flatMap(session.game.program) else { return "1 tick" }
        let plan = session.game.forecast(program, at: node.id)
        let noise = "+\(plan.noise)% noise" + (plan.dependsOnBadge ? ", if the badge holds" : "")
        if program.payload == .lull && program.delivery == .delayed { return "trap, 1 tick now, \(noise) when it springs" }
        if let fuse = plan.fuse { return "1 tick now, goes off in \(fuse), \(noise)" }
        return "\(plan.time) \(plan.time == 1 ? "tick" : "ticks"), \(noise)"
    }

    private func border(_ isTarget: Bool, _ isHere: Bool, _ color: Color) -> Color {
        if session.focus == node.id { return .white }
        return isTarget ? color : isHere ? .white.opacity(0.7) : .clear
    }

    private var spoken: String {
        var words = [node.name]
        if session.state.run?.position == node.id { words.append("you are here") }
        if lock > 0 { words.append("locked, \(lock)") }
        if node.exitClosesAfter != nil { words.append(session.game.exitIsOpen(node.id) ? "exit" : "closed exit") }
        if !session.game.documents(at: node.id).isEmpty { words.append("has files") }
        if session.targets.contains(node.id) { words.append(session.armed == nil ? "can go there" : "in reach") }
        return words.joined(separator: ", ")
    }
}

private struct IceLabel: View {
    let session: Session
    let ice: Ice

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: ice.kind == .black ? "xmark.octagon.fill" : ice.isAwake ? "eye.fill" : "moon.zzz.fill").font(.system(size: 10))
                Text(session.iceName(ice.id)).font(Theme.heading)
            }
            Text(status).font(.system(size: 10.5, design: .monospaced))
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
                guard event.window?.attachedSheet == nil else { return event }
                if event.type == .scrollWheel {
                    guard session.shownPhase == .run, abs(event.scrollingDeltaY) > 0 else { return event }
                    session.scene.zoom(Float(exp(-event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.004 : 0.06))))
                    return event
                }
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
            default: event.charactersIgnoringModifiers?.lowercased().first.map { KeyEquivalent($0) }
            }
        }
    }
}
