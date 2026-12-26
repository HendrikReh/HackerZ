import HackerZCore
import SwiftUI

/// Trace on top, your programs below, and in between the widgets. The network keeps the middle.
struct HUD: View {
    let session: Session
    let size: CGSize
    private var board: WidgetBoard { session.widgets }
    private var scale: CGFloat { Enlarged<EmptyView>.scale(in: size) }

    var body: some View {
        VStack(spacing: 10) {
            TraceBar(trace: session.shownTrace, isLockedDown: session.state.run?.isLockedDown == true && session.shownTrace >= 100,
                     label: status, board: board, isLit: session.isLit(.trace))
            GeometryReader { space in
                FreeLayout {
                    if !board.isCleared {
                        ForEach(Widget.allCases) { widget in
                            if board.isShown(widget) { view(of: widget) }
                        }
                    }
                }
                .coordinateSpace(.named(WidgetBoard.space))
                .onChange(of: space.size, initial: true) { _, size in board.area = size }
            }
            .overlay(alignment: .bottom) {
                if session.course != nil, !session.showsFiles {
                    CoachCard(session: session, scale: scale).frame(maxWidth: 600 * scale)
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
    }

    @ViewBuilder private func view(of widget: Widget) -> some View {
        switch widget {
        case .goal: GoalWidget(session: session)
        case .map: MapWidget(session: session)
        case .next: NextWidget(session: session)
        case .system: SystemWidget(session: session)
        case .here: HereWidget(session: session)
        case .knowledge: KnowledgeWidget(session: session)
        case .log: LogWidget(session: session)
        }
    }

    private var status: String {
        Session.label(session.state.version) + (session.state.run.map { "  Tick \($0.tick)" } ?? "")
    }
}

private struct TraceBar: View {
    let trace: Int
    let isLockedDown: Bool
    let label: String
    let board: WidgetBoard
    let isLit: Bool

    var body: some View {
        HStack(spacing: 10) {
            bar.lit(isLit)
            Menu("Widgets") {
                WidgetToggles(board: board)
                Divider()
                Toggle("Clear the View", isOn: Binding(get: { board.isCleared }, set: { board.isCleared = $0 }))
            }
            .menuStyle(.button).buttonStyle(NeonButton(color: Theme.dim)).fixedSize()
            .help("Show, hide or put back. H clears the view.")
        }
    }

    private var bar: some View {
        HStack(spacing: 14) {
            Text(isLockedDown ? "LOCKDOWN" : "TRACE").font(Theme.heading).kerning(2)
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.line.opacity(0.35))
                    Rectangle().fill(color).frame(width: space.size.width * min(1, CGFloat(trace) / 100))
                }
            }
            .frame(height: 8)
            Text("\(min(100, trace))%").font(Theme.title).frame(width: 66, alignment: .trailing)
            Text(label).font(Theme.small).foregroundStyle(Theme.dim)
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

    var body: some View {
        if let run = session.state.run, let node = session.scenario.node(run.position) {
            WidgetFrame(widget: .here, board: session.widgets, title: node.name, accent: MatrixScene.color(of: node.id, in: session.game)) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(node.blurb).font(.system(size: 13, design: .serif)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    if session.game.objection(to: .say("")) == nil { vaultDoor }
                    if session.game.holdsRecord(node.id) {
                        Text("\(session.prizeAtStart) is right here. It takes a Leech to copy it.").font(Theme.small).foregroundStyle(Theme.violet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if canLeave || canRead {
                        HStack(spacing: 8) {
                            if canLeave {
                                Button("Jack Out") { session.perform(.jackOut) }.buttonStyle(NeonButton(color: Theme.green)).help("J")
                                    .lit(session.isLit(.leave))
                            }
                            if canRead {
                                Button("Read Files") { session.perform(.browse) }.buttonStyle(NeonButton())
                                    .help("B: \(Balance.browseTime) ticks, +\(Balance.browseNoise)% noise")
                                    .lit(session.isLit(.browse))
                            }
                        }
                    }
                    if session.isWaitingOn {
                        Button("Stop Waiting") { session.waitForNews() }.buttonStyle(NeonButton(color: Theme.amber)).help("Any key")
                    } else {
                        HStack(spacing: 8) {
                            Button("Wait") { session.perform(.wait) }.help("Space: 1 tick").lit(session.isLit(.wait))
                            Button("Wait On") { session.waitForNews() }.help("W: until something happens or ICE comes close").lit(session.isLit(.wait))
                            Button("Files") { session.showsFiles = true }.help("F: read what you have, takes no time").lit(session.isLit(.files))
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
            Text("\(session.name(session.scenario.vault.node)) asks for today's phrase.").font(Theme.small).foregroundStyle(Theme.amber)
            HStack(spacing: 6) {
                TextField("Phrase", text: $phrase)
                    .textFieldStyle(.plain).focused($isTyping).autocorrectionDisabled()
                    .padding(6).background(Theme.background)
                    .overlay { Rectangle().strokeBorder(isTyping ? Theme.amber : Theme.line, lineWidth: 1) }
                    .onSubmit(speak)
                    .onExitCommand { isTyping = false }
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

private struct LogWidget: View {
    let session: Session

    var body: some View {
        let lines = session.lines
        WidgetFrame(widget: .log, board: session.widgets) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines.suffix(7)) { line in
                    Text(line.text).font(Theme.small).foregroundStyle(line.color)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(line.id == lines.last?.id ? 1 : 0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct DeckBar: View {
    let session: Session

    var body: some View {
        HStack(spacing: 8) {
            if session.state.deck.isEmpty {
                Text("No programs. You can still walk, read, listen and leave.").foregroundStyle(Theme.dim).padding(10)
            }
            ForEach(Array(session.state.deck.enumerated()), id: \.element.id) { index, program in
                ProgramCard(program: program, number: index + 1, level: session.state.familiarity(program),
                            isArmed: session.armed == program.id, isRunning: isRunning(program),
                            lacksMemory: program.footprint > session.state.hardware.memory - session.game.memoryUsed) { session.arm(program.id) }
                    .lit(session.isLit(.program(program.payload)))
            }
            Spacer(minLength: 0)
            Text(session.objection ?? hint).font(Theme.small).foregroundStyle(session.objection == nil ? Theme.dim : Theme.amber)
                .multilineTextAlignment(.trailing)
                .accessibilityAddTraits(.updatesFrequently)
                .padding(6).background(Theme.background.opacity(0.7))
        }
        .disabled(session.isPlayingOut)
        .frame(minHeight: 58)
    }

    private func isRunning(_ program: Program) -> Bool { session.state.run?.running.contains { $0.id == program.id } == true }

    private var hint: String {
        if session.armed == nil { return "Click a node to go there, or arrows and ↩.\nDrag to look around, C goes back." }
        return session.targets.isEmpty ? "Nothing in reach for this.\nEsc to put it away" : "Pick a target.\nEsc to put it away"
    }
}

private struct ProgramCard: View {
    let program: Program
    let number: Int
    let level: Familiarity
    let isArmed: Bool
    let isRunning: Bool
    let lacksMemory: Bool
    let arm: () -> Void

    var body: some View {
        Button(action: arm) {
            HStack(spacing: 9) {
                Text("\(number)").font(Theme.small).foregroundStyle(isArmed ? Theme.background : Theme.dim)
                Image(systemName: Part(program.payload).symbol).font(.system(size: 16))
                VStack(alignment: .leading, spacing: 2) {
                    Text(program.name).font(Theme.heading)
                    Text(status.text).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(isArmed ? Theme.background : status.color)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .foregroundStyle(isArmed ? Theme.background : program.isGift ? Theme.violet : Theme.text)
            .background(isArmed ? Theme.cyan : Theme.panel.opacity(0.9))
            .overlay { Rectangle().strokeBorder(isArmed ? Theme.cyan : Theme.line, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(program.name), \(status.text)")
        .accessibilityAddTraits(isArmed ? .isSelected : [])
        .help((program.parts.map { "\($0.name): \($0.explanation)" } + ["Takes up \(program.footprint) memory while it runs."]).joined(separator: "\n"))
    }

    private var status: (text: String, color: Color) {
        if isRunning { return ("running", program.payload.color) }
        if level == .blocked { return (level.label, level.color) }
        if lacksMemory { return ("needs \(program.footprint) memory", Theme.dim) }
        return (level == .unknown ? "not known" : level.label, level.color)
    }
}
