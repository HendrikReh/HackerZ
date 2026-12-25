import HackerZCore
import SwiftUI

/// Trace on top, the current node and what happened on the right, your programs below.
/// The left stays free: both exits are there.
struct HUD: View {
    let session: Session

    var body: some View {
        VStack(spacing: 0) {
            TraceBar(trace: session.shownTrace, isLockedDown: session.state.run?.isLockedDown == true && session.shownTrace >= 100, label: status)
            Spacer()
            HStack {
                Spacer()
                VStack(spacing: 10) {
                    NodePanel(session: session)
                    LogPanel(lines: session.lines)
                }
                .frame(width: 330)
            }
            if let problem = session.saveProblem {
                Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.red).padding(.top, 8)
            }
            if let objection = session.objection {
                Text(objection).foregroundStyle(Theme.amber).padding(.top, 8)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            DeckBar(session: session).padding(.top, 10)
        }
        .padding(14)
    }

    private var status: String {
        Session.label(session.state.version) + (session.state.run.map { "  Tick \($0.tick)" } ?? "")
    }
}

private struct TraceBar: View {
    let trace: Int
    let isLockedDown: Bool
    let label: String

    var body: some View {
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

private struct NodePanel: View {
    let session: Session
    @State private var phrase = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        if let run = session.state.run, let node = session.scenario.node(run.position) {
            Panel(title: node.name, accent: MatrixScene.color(of: node.id, in: session.game)) {
                Text(node.blurb).font(.system(size: 13, design: .serif)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                if session.game.objection(to: .say("")) == nil { vaultDoor }
                HStack(spacing: 8) {
                    if session.game.objection(to: .jackOut) == nil {
                        Button("Jack Out") { session.perform(.jackOut) }.buttonStyle(NeonButton(color: Theme.green)).help("J")
                    }
                    if session.game.objection(to: .browse) == nil {
                        Button("Read Files") { session.perform(.browse) }.buttonStyle(NeonButton())
                            .help("B: \(Balance.browseTime) ticks, +\(Balance.browseNoise)% noise")
                    }
                    Button("Wait") { session.perform(.wait) }.buttonStyle(NeonButton(color: Theme.dim)).help("Space: 1 tick")
                    Button("Files") { session.showsFiles = true }.buttonStyle(NeonButton(color: Theme.dim)).help("F: read what you have, takes no time")
                }
                if session.game.holdsRecord(node.id) {
                    Text("Record 026 is right here. It takes a Leech to copy it.").font(Theme.small).foregroundStyle(Theme.violet)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(session.isPlayingOut)
        }
    }

    private var vaultDoor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("The vault asks for today's phrase.").font(Theme.small).foregroundStyle(Theme.amber)
            HStack(spacing: 6) {
                TextField("Phrase", text: $phrase)
                    .textFieldStyle(.plain).focused($isTyping).autocorrectionDisabled()
                    .padding(6).background(Theme.background)
                    .overlay { Rectangle().strokeBorder(isTyping ? Theme.amber : Theme.line, lineWidth: 1) }
                    .onSubmit(speak)
                    .onExitCommand { isTyping = false }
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

private struct LogPanel: View {
    let lines: [Session.Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines.suffix(7)) { line in
                Text(line.text).font(Theme.small).foregroundStyle(line.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(line.id == lines.last?.id ? 1 : 0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.panel.opacity(0.8))
        .overlay { Rectangle().strokeBorder(Theme.line, lineWidth: 1) }
        .accessibilityElement(children: .combine)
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
                            isArmed: session.armed == program.id) { session.arm(program.id) }
            }
            Spacer(minLength: 0)
            Text(hint).font(Theme.small).foregroundStyle(Theme.dim).multilineTextAlignment(.trailing)
                .padding(6).background(Theme.background.opacity(0.7))
        }
        .disabled(session.isPlayingOut)
        .frame(minHeight: 58)
    }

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
    let arm: () -> Void

    var body: some View {
        Button(action: arm) {
            HStack(spacing: 9) {
                Text("\(number)").font(Theme.small).foregroundStyle(isArmed ? Theme.background : Theme.dim)
                Image(systemName: Part(program.payload).symbol).font(.system(size: 16))
                VStack(alignment: .leading, spacing: 2) {
                    Text(program.name).font(Theme.heading)
                    Text(level.label).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(isArmed ? Theme.background : level.color)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .foregroundStyle(isArmed ? Theme.background : program.isGift ? Theme.violet : Theme.text)
            .background(isArmed ? Theme.cyan : Theme.panel.opacity(0.9))
            .overlay { Rectangle().strokeBorder(isArmed ? Theme.cyan : Theme.line, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(program.name), ICE: \(level.label)")
        .accessibilityAddTraits(isArmed ? .isSelected : [])
        .help(program.parts.map { "\($0.name): \($0.explanation)" }.joined(separator: "\n"))
    }
}
