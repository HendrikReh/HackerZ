import HackerZContent
import HackerZControls
import HackerZCore
import SwiftUI

/// Trace on top, your programs below, and in between the widgets. The network has whatever they leave free.
struct HUD: View {
    let session: Session
    let size: CGSize
    private var board: WidgetBoard { session.widgets }
    private var scale: CGFloat { Enlarged<EmptyView>.scale(in: size) }

    var body: some View {
        VStack(spacing: 10) {
            TraceBar(trace: session.shownTrace, isLockedDown: session.state.run?.isLockedDown == true && session.shownTrace >= 100,
                     label: status, haul: session.course == nil ? session.game.haul : nil, board: board, isLit: session.isLit(.trace), hints: session.controls.hints) { session.showsSettings = true }
            GeometryReader { space in
                FreeLayout {
                    if !board.isCleared {
                        ForEach(Widget.allCases) { widget in
                            if board.isShown(widget) { view(of: widget) }
                        }
                    }
                }
                .coordinateSpace(.named(WidgetBoard.space))
                .onChange(of: space.frame(in: .named(WidgetBoard.window)), initial: true) { board.ground = $1 }
            }
            .overlay(alignment: .top) {
                if !board.isCleared, let id = session.game.localMachineIDs.first {
                    SignalStrip(session: session, id: id)
                }
            }
            .overlay(alignment: .bottom) {
                if session.course != nil, !session.showsFiles {
                    CoachCard(session: session, scale: scale).frame(maxWidth: 600 * scale)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { session.scene.makeRoom(for: $0) }
                        .padding(.leading, board.isCleared ? 0 : Widget.leftWidth + 10)
                        .padding(.trailing, board.isCleared ? 0 : Widget.rightWidth + 10)
                }
            }
            if let problem = session.saveProblem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.red)
            }
            DeckBar(session: session)
        }
        .padding(14)
        .environment(\.panelZoom, board.zoom)
    }

    @ViewBuilder private func view(of widget: Widget) -> some View {
        switch widget {
        case .goal: GoalWidget(session: session)
        case .map: MapWidget(session: session)
        case .next: NextWidget(session: session)
        case .system: SystemWidget(session: session)
        case .here: HereWidget(session: session)
        case .knowledge: KnowledgeWidget(session: session)
        case .log: TerminalWidget(session: session, isRoomy: size.height >= 900)
        }
    }

    private var status: String {
        Session.label(session.state.version) + (session.state.run.map { _ in "  Tick \(session.shownTick)" } ?? "")
    }
}

private struct SignalStrip: View {
    let session: Session
    let id: String

    var body: some View {
        let samples = session.readings[id] ?? []
        let baseline = session.state.machineEvidence[session.scenario.id]?[id]?.first
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(id.uppercased()).font(session.widgets.heading).foregroundStyle(Theme.cyan)
                Text(session.game.machineHint(id)).font(session.widgets.caption)
            }
            HStack(spacing: 12) {
                ForEach(max(1, session.shownTick - 6)..<max(2, session.shownTick + 1), id: \.self) { tick in
                    let r = samples.last { $0.tick == tick }
                    VStack(spacing: 2) {
                        Text("t\(tick)").foregroundStyle(Theme.dim)
                        Text(r.map { ($0.a ? "A" : "·") + ($0.b ? "B" : "·") } ?? "??")
                        Text(r.map { $0.isLit ? "LIT" : "–" } ?? "?").foregroundStyle(r?.isLit == true ? Theme.amber : Theme.dim)
                    }
                }
                if let inspection = session.game.inspectMachine(id) {
                    Button(inspection.delayPending ? "Pending" : session.controls.hints.label(.delay, "Delay B")) { session.perform(.delayPulse(id)) }
                        .buttonStyle(NeonButton()).help(inspection.delayWarning)
                        .disabled(session.isPlayingOut || inspection.delayPending)
                }
            }
            if id == "moth", session.scenario.id == "pawnshop", !samples.isEmpty,
               let past = session.state.archive.inherited, session.state.archive.sightings < 2 {
                let find = session.state.archive.sightings == 0 ? "visitor" : "wax cylinder"
                Text("\(Sanctuary.crest(past.mark))   \(past.tradition.gesture)   /   \(find)   •   Ancestry")
                    .foregroundStyle(Theme.violet)
            }
            if let value = samples.last?.output { Text(value ? "Scope match" : "Scope miss").foregroundStyle(Theme.green) }
            if let last = samples.last?.intervention { Text("B " + last.rawValue).foregroundStyle(Theme.amber) }
            if let baseline {
                Text("First visit   " + (baseline.readings.first { $0.tick == session.shownTick }?.summary ?? "No sample at this tick"))
            }
            let trace = session.game.leavesTrace(session.shownTick + 1) ? 1 : 0
            Text("Delay   1 tick   +\(trace) trace   ICE can move.  · quiet   ? unknown").foregroundStyle(Theme.dim)
        }
        .font(session.widgets.caption).padding(10).background(Theme.panel.opacity(0.97))
        .overlay { Rectangle().strokeBorder(Theme.line) }
    }
}

private struct TraceBar: View {
    let trace: Int
    let isLockedDown: Bool
    let label: String
    /// What you carry. `nil` where nobody pays for anything.
    let haul: Int?
    let board: WidgetBoard
    let isLit: Bool
    let hints: Hints
    let openSettings: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            bar.lit(isLit)
            if let haul { bag(haul) }
            Menu("Widgets") {
                WidgetToggles(board: board)
                Divider()
                Toggle("Clear the View", isOn: Binding(get: { board.isCleared }, set: { board.isCleared = $0 }))
            }
            .menuStyle(.button).buttonStyle(NeonButton(color: Theme.dim)).fixedSize()
            .help(hints.fill("Show, hide or put back. {clearView} clears the view."))
            SettingsButton(hints: hints, action: openSettings)
        }
        // The bag is as high as the bar, and the bar as high as it needs to be.
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Has its own frame and says what it is, because it is not yours yet.
    private func bag(_ haul: Int) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bag").font(.system(size: 11))
            Text("HAUL").font(board.heading).kerning(2)
            Text(haul.inCredits).font(board.heading).monospacedDigit()
        }
        .foregroundStyle(haul > 0 ? Theme.amber : Theme.dim)
        .padding(.horizontal, 12).frame(maxHeight: .infinity)
        .background(Theme.panel.opacity(0.85))
        .overlay { Rectangle().strokeBorder(haul > 0 ? Theme.amber.opacity(0.7) : Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
        .fixedSize(horizontal: true, vertical: false)
        .help("Yours once you are out. If you die, it stays with your body.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Haul: \(haul) credits, not yours yet")
    }

    private var bar: some View {
        HStack(spacing: 14) {
            Text(isLockedDown ? "LOCKDOWN" : "TRACE").font(board.heading).kerning(2)
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.line.opacity(0.35))
                    Rectangle().fill(color).frame(width: space.size.width * min(1, CGFloat(trace) / 100))
                }
            }
            .frame(height: 8)
            Text("\(min(100, trace))%").font(Theme.title).frame(width: 66, alignment: .trailing)
            Text(label).font(board.caption).foregroundStyle(Theme.dim)
        }
        .foregroundStyle(color)
        .animation(.easeOut(duration: 0.25), value: trace)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Theme.panel.opacity(0.85))
        .overlay { Rectangle().strokeBorder(isLockedDown ? Theme.red : Theme.line, lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isLockedDown ? "Lockdown" : "Trace \(trace) percent")
    }

    private var color: Color { trace >= 75 ? Theme.red : trace >= 45 ? Theme.amber : Theme.cyan }
}

private struct HereWidget: View {
    let session: Session
    @State private var phrase = ""
    @FocusState private var isTyping: Bool
    private var hints: Hints { session.controls.hints }

    var body: some View {
        if let run = session.state.run, let node = session.scenario.node(run.position) {
            WidgetFrame(widget: .here, board: session.widgets, title: node.name, accent: MatrixScene.color(of: node.id, in: session.game)) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(node.blurb).font(.system(size: 13 * session.widgets.zoom, design: .serif)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    if session.game.objection(to: .say("")) == nil { vaultDoor }
                    if session.game.holdsRecord(node.id) {
                        Text("\(session.prizeAtStart) is right here. It takes a Leech to copy it.").font(session.widgets.caption).foregroundStyle(Theme.violet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(session.game.loot(at: node.id)) { loot in
                        Label("\(loot.name.prefix(1).uppercased() + loot.name.dropFirst()). \(loot.worth.inCredits), and only a Leech can take it.", systemImage: "bag")
                            .font(session.widgets.caption).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(session.game.passTargets, id: \.self) { target in
                        Button("Pass · \(session.name(target)) · 1 tick") { session.perform(.workshop(.usePass(target))) }
                            .buttonStyle(NeonButton(color: Theme.amber))
                    }
                    if canLeave || canRead {
                        HStack(spacing: 8) {
                            if canLeave {
                                Button("Jack Out") { session.perform(.jackOut) }.buttonStyle(NeonButton(color: Theme.green)).help(hints.fill("{jackOut}"))
                                    .lit(session.isLit(.leave))
                            }
                            if canRead {
                                Button("Read Files") { session.perform(.browse) }.buttonStyle(NeonButton())
                                    .help(hints.fill("{readHere}: \(Balance.browseTime) ticks, +\(session.game.browseNoise)% noise"))
                                    .lit(session.isLit(.browse))
                            }
                        }
                    }
                    if session.isWaitingOn {
                        Button("Stop Waiting") { session.waitForNews() }.buttonStyle(NeonButton(color: Theme.amber)).help(hints.pad == nil ? "Any key" : "Any button")
                            .accessibilityIdentifier(Navigator.first)
                    } else {
                        HStack(spacing: 8) {
                            Button("Wait") { session.perform(.wait) }.help(hints.fill("{waitTick}: 1 tick")).accessibilityIdentifier(Navigator.first, isEnabled: session.course == nil).lit(session.isLit(.wait))
                            Button("Wait On") { session.waitForNews() }.help(hints.fill("{waitOn}: until something happens or ICE comes close")).lit(session.isLit(.wait))
                            Button("Files") { session.showsFiles = true }.help(hints.fill("{files}: read what you have, takes no time")).lit(session.isLit(.files))
                        }
                        .buttonStyle(NeonButton(color: Theme.dim))
                    }
                }
                .disabled(session.isPlayingOut && !session.isWaitingOn)
            }
        }
    }

    private var canLeave: Bool { session.game.objection(to: .jackOut) == nil }
    private var canRead: Bool { session.game.objection(to: .browse) == nil }

    private var vaultDoor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(session.name(session.scenario.vault.node)) asks for today's phrase.").font(session.widgets.caption).foregroundStyle(Theme.amber)
            HStack(spacing: 6) {
                TextField("Phrase", text: $phrase)
                    .textFieldStyle(.plain).focused($isTyping).autocorrectionDisabled()
                    .padding(6).background(Theme.background)
                    .overlay { Rectangle().strokeBorder(isTyping ? Theme.amber : Theme.line, lineWidth: 1) }
                    .onSubmit(speak)
                    .onExitCommand { isTyping = false }
                    .accessibilityIdentifier(Navigator.first, isEnabled: session.course == nil)
                    .lit(session.isLit(.phrase))
                Button("Say It", action: speak).buttonStyle(NeonButton(color: Theme.amber)).disabled(phrase.isEmpty)
            }
        }
    }

    private func speak() {
        guard !phrase.isEmpty else { return }
        isTyping = false
        session.perform(.say(phrase))
        phrase = ""
    }
}

/// What has happened, and another way to say what happens next. Whatever you click appears here as a command.
private struct TerminalWidget: View {
    @Bindable var session: Session
    let isRoomy: Bool
    @FocusState private var isTyping: Bool

    var body: some View {
        WidgetFrame(widget: .log, board: session.widgets) {
            VStack(alignment: .leading, spacing: 6) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) { ForEach(session.lines) { row($0) } }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                }
                .defaultScrollAnchor(.bottom)
                .defaultScrollAnchor(.top, for: .alignment)
                .scrollIndicators(.never)
                .frame(height: (isRoomy ? 232 : 128) * session.widgets.zoom)
                HStack(spacing: 6) {
                    Text("›").font(session.widgets.heading).foregroundStyle(isTyping ? Theme.cyan : Theme.dim)
                    TextField("Command", text: $session.prompt, prompt: Text(isTyping ? "help" : session.controls.hints.first(.type).map { "\($0) to type" } ?? "type here").foregroundStyle(Theme.dim.opacity(0.7)))
                        .textFieldStyle(.plain).font(session.widgets.caption).autocorrectionDisabled().focused($isTyping)
                        .onSubmit {
                            session.enter()
                            // One command is rarely all.
                            isTyping = session.isTyping
                        }
                        .accessibilityLabel("Command")
                }
                .padding(.horizontal, 7).padding(.vertical, 5)
                .background(Theme.background.opacity(0.8))
                .overlay { Rectangle().strokeBorder(isTyping ? Theme.cyan : Theme.line, lineWidth: 1) }
            }
        }
        .onChange(of: session.isTyping, initial: true) { isTyping = session.isTyping }
        .onChange(of: isTyping) { session.isTyping = isTyping }
        .onDisappear { session.isTyping = false }
    }

    private func row(_ line: Session.Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if line.isCommand { Text("›").foregroundStyle(line.color) }
            Text(line.text).foregroundStyle(line.color).fixedSize(horizontal: false, vertical: true)
        }
        .font(session.widgets.caption)
        .opacity(line.id == session.lines.last?.id ? 1 : 0.85)
    }
}

private struct DeckBar: View {
    let session: Session

    var body: some View {
        HStack(spacing: 8) {
            if session.state.deck.isEmpty {
                Text("No programs. You can still walk, read, listen and leave.").foregroundStyle(Theme.dim).padding(10)
            }
            // A large disk holds more than fits side by side. Then they get smaller, and in the end they scroll.
            ViewThatFits(in: .horizontal) {
                cards(.full)
                cards(.tight)
                cards(.symbols)
                ScrollView(.horizontal) { cards(.symbols) }
            }
            Spacer(minLength: 0)
            if session.course == nil {
                Button(session.controls.hints.label(.instrument, "Workshop")) { session.openWorkshop(.scope) }.buttonStyle(NeonButton())
            }
            Text(session.objection ?? hint).font(session.widgets.caption).foregroundStyle(session.objection == nil ? Theme.dim : Theme.amber)
                .multilineTextAlignment(.trailing)
                .accessibilityAddTraits(.updatesFrequently)
                .padding(6).background(Theme.background.opacity(0.7))
                .fixedSize()
        }
        .disabled(session.isPlayingOut)
        .frame(height: 58 * session.widgets.zoom)
    }

    private func cards(_ look: ProgramCard.Look) -> some View {
        HStack(spacing: look == .full ? 8 : 5) {
            ForEach(Array(session.state.deck.enumerated()), id: \.element.id) { index, program in
                ProgramCard(board: session.widgets, program: program, key: key(index), level: session.state.familiarity(program),
                            isArmed: session.armed == program.id, isRunning: isRunning(program),
                            lacksMemory: program.footprint > session.state.hardware.memory - session.game.memoryUsed, look: look) { session.arm(program.id) }
                    .lit(session.isLit(.program(program.payload)))
            }
        }
    }

    private func isRunning(_ program: Program) -> Bool { session.state.run?.running.contains { $0.id == program.id } == true }

    /// There are only nine of them. With a controller the number is still good for the terminal.
    private func key(_ index: Int) -> String {
        guard index < Command.programs.count else { return " " }
        return hints.pad == nil ? hints.first(Command.programs[index]) ?? " " : "\(index + 1)"
    }

    private var hints: Hints { session.controls.hints }

    private var hint: String {
        guard session.armed == nil else { return hints.fill(session.targets.isEmpty ? "Nothing in reach for this.\n{putAway} to put it away" : "Pick a target.\n{putAway} to put it away") }
        if hints.pad != nil { return hints.fill("{places} picks a place, {go} goes there.\n{nextProgram} for programs, {panels} for widgets.") }
        return hints.fill("Click a node to go there, or {places} and {go}.\n" + (hints.first(.type) == nil ? "{look} to look around." : "{type} to type, {look} to look around."))
    }
}

private struct ProgramCard: View {
    /// Names as long as there is room for them. Pointing at a card always tells its name.
    enum Look { case full, tight, symbols }

    let board: WidgetBoard
    let program: Program
    /// What starts it.
    let key: String
    let level: Familiarity
    let isArmed: Bool
    let isRunning: Bool
    let lacksMemory: Bool
    let look: Look
    let arm: () -> Void

    var body: some View {
        Button(action: arm) {
            Group { if look == .symbols { symbols } else { words } }
            .fixedSize()
            .padding(.horizontal, look == .full ? 12 : look == .tight ? 7 : 0).padding(.vertical, 9)
            .foregroundStyle(isArmed ? Theme.background : program.isGift ? Theme.violet : Theme.text)
            .background(isArmed ? Theme.cyan : Theme.panel.opacity(0.9))
            .overlay { Rectangle().strokeBorder(isArmed ? Theme.cyan : Theme.line, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(program.name), \(status.text)")
        .accessibilityAddTraits(isArmed ? .isSelected : [])
        .help(([program.name + ", " + status.text] + program.parts.map { "\($0.name): \($0.explanation)" } + ["Takes up \(program.footprint) memory while it runs."]).joined(separator: "\n"))
    }

    private var number: some View {
        Text(key).font(board.caption).foregroundStyle(isArmed ? Theme.background : Theme.dim)
    }

    private var words: some View {
        HStack(spacing: look == .full ? 9 : 5) {
            number
            Image(systemName: Part(program.payload).symbol).font(.system(size: look == .full ? 16 : 13))
            VStack(alignment: .leading, spacing: 2) {
                Text(program.name).font(look == .full ? board.heading : .system(size: 10.5 * board.zoom, weight: .semibold, design: .monospaced))
                Text(status.text).font(.system(size: 10.5 * board.zoom, design: .monospaced)).foregroundStyle(isArmed ? Theme.background : status.color)
            }
        }
    }

    /// What it does above, how it hides and gets there below. The same symbols as at the workbench.
    private var symbols: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                number
                Image(systemName: Part(program.payload).symbol).font(.system(size: 14)).frame(height: 17).foregroundStyle(isArmed ? Theme.background : status.color)
            }
            HStack(spacing: 5) {
                ForEach([Part(program.mask), Part(program.delivery)].filter(\.canBeLearned), id: \.self) { Image(systemName: $0.symbol) }
            }
            .font(.system(size: 9)).frame(height: 11)
        }
        .frame(width: 44)
    }

    private var status: (text: String, color: Color) {
        if isRunning { return ("running", program.payload.color) }
        if level == .blocked { return (level.label, level.color) }
        if lacksMemory { return ("needs \(program.footprint) memory", Theme.dim) }
        return (level == .unknown ? "not known" : level.label, level.color)
    }
}
