import HackerZControls
import HackerZCore
import SwiftUI

/// The first thing you see. The network turns behind it.
struct StartView: View {
    let session: Session
    @Binding var showsAbout: Bool
    @Environment(Stage.self) private var stage
    @AppStorage("practised") private var hasPractised = false
    @State private var chosen = Entry.continueGame

    private enum Entry: Hashable { case continueGame, newGame, tutorial, help, settings, about, quit }

    private var isNewHere: Bool { !session.hasGame && !hasPractised }
    /// The first one is chosen when the screen appears.
    private var entries: [Entry] {
        (session.hasGame ? [.continueGame] : []) + (isNewHere ? [.tutorial, .newGame] : [.newGame, .tutorial]) + [.help, .settings, .about, .quit]
    }

    var body: some View {
        Enlarged { size, scale in
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                title
                Text("Break in. Copy one record. Get out.\nDie in there, and you wake up tomorrow.\nYou always do.")
                    .font(.system(size: 17, design: .serif)).lineSpacing(5).foregroundStyle(Theme.text)
                    .fixedSize()
                    .padding(.top, 14)
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(entries, id: \.self) { entry in
                        MenuRow(title: name(of: entry), note: note(on: entry), isChosen: entry == chosen) { open(entry) }
                            .onHover { if $0 { chosen = entry } }
                    }
                }
                .padding(.top, 22)
                Spacer()
                footer
            }
            .frame(width: Self.column, alignment: .leading)
            .padding(.leading, 56).padding(.vertical, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(alignment: .leading) {
                // Keeps the words readable when the network drifts behind them.
                LinearGradient(colors: [Theme.background.opacity(0.92), Theme.background.opacity(0.75), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: Self.column + 260).ignoresSafeArea()
            }
            // The camera sways, so the network needs some room to spare.
            .onChange(of: size, initial: true) { session.scene.fit(size, ((Self.column + 40) * scale, size.width * 0.1)) }
        }
        .onAppear {
            chosen = entries[0]
            session.controls.startScreen = obey
            session.sound.playTheme()
        }
        .onDisappear { session.controls.startScreen = nil }
    }

    private static let column: CGFloat = 440

    private var title: some View {
        Text("HACKER\(Text("Z").foregroundStyle(Theme.cyan))")
            .font(.system(size: 92, weight: .black, design: .monospaced)).kerning(-2)
            .shadow(color: Theme.cyan.opacity(0.55), radius: 22)
            .fixedSize()
            .accessibilityLabel("HackerZ")
            .accessibilityAddTraits(.isHeader)
    }

    private var footer: some View {
        let endings = session.main.endings
        let seen = endings.count { session.endingsSeen.contains($0.id) }
        return VStack(alignment: .leading, spacing: 5) {
            Text("\(session.main.title). \(seen == 0 ? "\(endings.count) ways it can end." : "You have seen \(seen) of \(endings.count) endings.")")
            Text(start)
        }
        .font(Theme.small).foregroundStyle(Theme.dim)
    }

    private var start: String {
        let hints = session.controls.hints
        if hints.pad != nil { return hints.fill((hints.together([.up, .down, .left, .right]) ?? Hints.nothing) + " and {press}.").capitalizedAtStart }
        return hints.fill("{up} {down} and {press}, or the mouse." + (session.controls.pad == nil ? "" : " Or your controller."))
    }

    private func name(of entry: Entry) -> String {
        switch entry {
        case .continueGame: "Continue"
        case .newGame: "New Game"
        case .tutorial: "Tutorial"
        case .help: "How to Play"
        case .settings: "Settings"
        case .about: "About"
        case .quit: "Quit"
        }
    }

    private func note(on entry: Entry) -> String? {
        if entry == .tutorial, !hasPractised { return "New here? A practice job, step by step." }
        if entry == .settings, chosen == .settings { return "Sound, difficulty, display, controls" }
        guard entry == .continueGame else { return nil }
        let state = session.state
        let place = switch state.phase {
        case .desk: "at the desk"
        case .run: "inside, at \(state.run.map { session.name($0.position) } ?? "")"
        case .flatline: "flatlined"
        case .verdict: "home, with the record"
        case .epilogue: "the end"
        }
        return "\(Session.label(state.version)), day \(state.day), \(place), \(state.career.credits.inCredits)" + (state.difficulty == .normal ? "" : ", " + state.difficulty.rawValue)
    }

    private func obey(_ command: Command) -> Bool {
        let index = entries.firstIndex(of: chosen) ?? 0
        switch command {
        case .up: chosen = entries[(index + entries.count - 1) % entries.count]
        case .down: chosen = entries[(index + 1) % entries.count]
        // Quitting asks first, and whoever calls has to be back by then.
        case .press: RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { open(chosen) } }
        default: return false
        }
        return true
    }

    private func open(_ entry: Entry) {
        switch entry {
        case .continueGame: session.continueGame()
        case .newGame: session.newGame()
        case .tutorial: stage.startPractice()
        case .help: session.showsHelp = true
        case .settings: session.showsSettings = true
        case .about: showsAbout = true
        case .quit: NSApp.terminate(nil)
        }
    }
}

private struct MenuRow: View {
    let title: String
    let note: String?
    let isChosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Rectangle().fill(isChosen ? Theme.cyan : .clear).frame(width: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 21, weight: isChosen ? .bold : .medium, design: .monospaced))
                        .foregroundStyle(isChosen ? Theme.cyan : Theme.text)
                    if let note { Text(note).font(Theme.body).foregroundStyle(Theme.dim) }
                }
                .padding(.vertical, 7)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 360, alignment: .leading)
            .background(isChosen ? Theme.cyan.opacity(0.1) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// The rules in one look. Opens from the start screen and from the Help menu.
struct HowToPlay: View {
    /// The keys as they are set, or the buttons if a controller is in use.
    let hints: Hints
    @Environment(\.dismiss) private var dismiss

    private static let ideas = [
        ("Your desk", "{click} what you want to use. The left screen has your mail, the jobs and the news, the right one your programs. The large one is the way in, and the lamp ends the day."),
        ("The job", "Break into the clinic, take Record 026 from the vault, and leave through an exit. Or start with something smaller."),
        ("Money", "Smaller jobs and whatever else a Leech can copy pay for a better machine in the shop. It is yours once you are out. Reputation opens doors."),
        ("Time", "Nothing moves until you do. Think as long as you like."),
        ("In the dark", "Some networks nobody pays you for, and nobody has a map of them. A Surveyor looks into a place before you do. What you find out goes into your case book."),
    ]
    private static let programs = [
        ("What they do", "A Leech copies, a Breaker opens locks, a Lull puts ICE to sleep. Without a Leech you come home with nothing."),
        ("Building", "At the workbench, on the right screen: pick what it does, how it hides and how it gets there, then Build. {click} a finished program to change it."),
        ("Size", "The parts add up. A quiet Drift Breaker is 3 + 1 = 4, on disk and in memory while it runs."),
    ]
    private static let dangers = [
        ("Trace", "Time and noise feed it. At 100 they lock the house and the worst of the ICE comes for you."),
        ("ICE learns", "What you use often gets louder, then stops working. Change your tricks."),
        ("Dying", "The next copy of you wakes up a day later, with one memory less and without your programs. Your machine and your money stay."),
    ]
    private var keys: [(String, String)] {
        func row(_ template: String, _ meaning: String) -> (String, String) { (hints.fill(template).capitalizedAtStart, meaning) }
        func rows(_ commands: [(Command, String)]) -> [(String, String)] { commands.compactMap { command, meaning in hints.first(command).map { ($0, meaning) } } }
        let isPad = hints.pad != nil
        return [row(isPad ? "{places}, {go}" : "Click, or {places} and {go}", "Go to a node")]
            + (isPad ? [row("{previousProgram} {nextProgram}", "Pick a program, then a target")] : hints.together(Command.programs).map { [($0, "Start a program, pick a target")] } ?? [])
            + rows([(.stopLast, "Stop the last program"), (.waitTick, "Wait one tick"), (.waitOn, "Wait until something happens"), (.readHere, "Read the files at this node"),
                    (.files, "Read what you have"), (.jackOut, "Leave, at an exit")])
            + [row(isPad ? "{look}" : "{look}, {zoom}", "Look around")]
            + (isPad ? [row("{zoomIn} {zoomOut}", "Closer, further away")] : [])
            + rows([(.recentre, "Back to the usual view"), (.clearView, "Hide or show the widgets"), (.panels, "Into the widgets, and back"), (.type, "Type commands instead")])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("How to Play").font(.system(size: 28, weight: .black, design: .monospaced)).accessibilityAddTraits(.isHeader)
            HStack(alignment: .top, spacing: 14) {
                Panel(title: "What matters") { texts(Self.ideas) }
                VStack(spacing: 14) {
                    Panel(title: "Programs") { texts(Self.programs) }
                    Panel(title: "What gets you") { texts(Self.dangers) }
                }
                VStack(spacing: 14) {
                    Panel(title: hints.pad == nil ? "Keys in the network" : "Controller in the network") {
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 5) {
                            ForEach(keys, id: \.1) { key in
                                GridRow {
                                    Text(key.0).font(Theme.heading).foregroundStyle(Theme.amber).fixedSize()
                                    Text(key.1).font(Theme.small).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                    Panel(title: "Voices") { text("Your deck tells you what comes close and where the way out is. The clinic speaks only once it has noticed you. Settings has more voices.") }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("The Tutorial on the start screen shows most of this, step by step. Settings has all the controls, and changes them.").font(Theme.small).foregroundStyle(Theme.dim)
                Spacer()
                Button("Got It") { dismiss() }.buttonStyle(NeonButton(isLarge: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 1160)
        .background(Theme.background)
        .foregroundStyle(Theme.text).font(Theme.body)
        // Esc closes it too. A button can only have one key.
        .background { Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
    }

    private func text(_ text: String) -> some View {
        Text(hints.fill(text)).font(.system(size: 13.5, design: .serif)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }

    private func texts(_ texts: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(texts, id: \.0) { text in
                VStack(alignment: .leading, spacing: 2) {
                    Text(text.0).font(Theme.heading).foregroundStyle(Theme.cyan)
                    self.text(text.1)
                }
            }
        }
    }
}
