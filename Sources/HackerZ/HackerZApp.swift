import HackerZContent
import HackerZControls
import HackerZCore
import SwiftUI

@main
struct HackerZApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var launch = Launch()
    @State private var showsAbout = false
    @State private var display = Display()
    @AppStorage("mute") private var isMuted = false
    @AppStorage(Sound.volumeKey) private var volume = 1.0
    @AppStorage(Voice.volumeKey) private var voiceVolume = 1.0
    @AppStorage(Voice.modeKey) private var voiceMode = Voice.Mode.spoken
    @AppStorage(Voice.speakerKey) private var speaker = Voice.Speaker.heart

    var body: some Scene {
        Window("HackerZ", id: "main") {
            Group {
                switch launch.result {
                case .success(let stage):
                    RootView(stage: stage, session: stage.session, display: display, showsAbout: $showsAbout).environment(stage)
                        .onAppear { delegate.stage = stage }
                        // The red button and Close. Quitting goes through the delegate.
                        .dismissalConfirmationDialog(AppDelegate.question, shouldPresent: stage.asksBeforeClosing) {
                            Button("Quit") { delegate.mayQuit = true }
                            Button("Keep Playing", role: .cancel) {}
                        } message: { Text(stage.farewell) }
                case .failure(let error): ProblemView(message: "\(error)")
                }
            }
            .frame(minWidth: 1240, minHeight: 740)
            .preferredColorScheme(.dark)
            .background(WindowReader { display.attach($0, size: launch.stage?.main.options.window); launch.stage?.main.controls.window = $0 })
            .overlay { Theme.background.opacity(showsAbout ? 0.4 : 0).ignoresSafeArea().allowsHitTesting(false).animation(.easeOut(duration: 0.2), value: showsAbout) }
            // Out here, because it also has to work when the game could not be loaded.
            .sheet(isPresented: $showsAbout) { AboutView() }
        }
        .defaultSize(width: 1360, height: 850)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About HackerZ") { showsAbout = true }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { launch.stage?.session.showsSettings = true }.keyboardShortcut(shortcut(.settings)).disabled(launch.stage == nil)
            }
            CommandGroup(replacing: .newItem) {
                Button("New Game…") { launch.stage?.main.newGame() }
                    .keyboardShortcut(shortcut(.newGame))
                    .disabled(launch.stage?.practice != nil || launch.stage == nil)
                Button("Start Screen") { launch.stage?.goToStart() }
                    .keyboardShortcut(shortcut(.startScreen))
                    .disabled(launch.stage?.session.isAtStart != false)
            }
            CommandGroup(before: .toolbar) {
                if let board = launch.stage?.session.widgets { WidgetToggles(board: board) }
                Divider()
            }
            CommandGroup(replacing: .help) {
                Button("How to Play") { launch.stage?.session.showsHelp = true }
                    .disabled(launch.stage == nil)
                Button("Tutorial") { launch.stage?.startPractice() }
                    .disabled(launch.stage?.practice != nil || launch.stage == nil)
            }
            CommandMenu("Sound") {
                Toggle("Mute", isOn: $isMuted).keyboardShortcut(shortcut(.mute))
                Divider()
                if let main = launch.stage?.main { VoiceMenu(voice: main.sound.voice, sample: Phrasebook(main.main).sample) }
            }
        }
        .onChange(of: isMuted, initial: true) { launch.stage?.main.sound.isMuted = isMuted }
        .onChange(of: volume, initial: true) { launch.stage?.main.sound.volume = volume }
        .onChange(of: voiceVolume, initial: true) { launch.stage?.main.sound.voice.volume = voiceVolume }
        .onChange(of: voiceMode, initial: true) {
            launch.stage?.main.sound.voice.mode = voiceMode
            launch.stage?.practice?.tell(again: true)
        }
        .onChange(of: speaker, initial: true) { launch.stage?.main.sound.voice.speaker = speaker }
    }

    /// Only shows it. `Controls` hears every key before the menu does.
    private func shortcut(_ command: Command) -> KeyboardShortcut? { launch.stage?.main.controls.shortcut(command) }
}

private final class AppDelegate: NSObject, NSApplicationDelegate {
    static let question = "Quit HackerZ?"

    weak var stage: Stage?
    /// Asked and answered. The window closes then, and the game ends with it.
    var mayQuit = false

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Logging out and shutting down come with a reason. Never hold those up, the game is saved anyway.
        let reason = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))
        guard !mayQuit, reason == nil, let stage, stage.asksBeforeClosing else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = Self.question
        alert.informativeText = stage.farewell
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: "Keep Playing").keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    /// Needed when the game is started from Terminal instead of as an app.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Reads the command line and loads the contract and the practice job, once.
private final class Launch {
    let result: Result<Stage, any Error>
    var stage: Stage? { try? result.get() }

    init() {
        result = Result {
            let options = Options(CommandLine.arguments)
            let scenario = try Contract.record026(folder: options.content)
            return Stage(Session(scenario, jobs: try Contract.jobs(memories: scenario.memories), leads: try Contract.leads(memories: scenario.memories), options: options), practiceJob: try Contract.practice(memories: scenario.memories))
        }
    }
}

struct Options {
    /// Plays by itself: quiet, loud or doomed.
    var demo: Route?
    var seed: UInt64?
    var save: URL?
    /// Uses another copy of the Record026 folder.
    var content: URL?
    /// Multiplies every pause.
    var pace = 1.0
    /// Acts as if Reduce Motion were on.
    var isStill = false
    /// The window to start with, as in 1240x740.
    var window: CGSize?

    init(_ arguments: [String]) {
        func value(_ name: String) -> String? {
            arguments.firstIndex(of: "--" + name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
        }
        demo = value("demo").flatMap(Route.init)
        seed = value("seed").flatMap(UInt64.init)
        save = value("save").map { URL(filePath: $0) }
        content = value("content").map { URL(filePath: $0) }
        pace = value("pace").flatMap(Double.init) ?? 1
        isStill = arguments.contains("--still")
        let sides = value("window")?.split(separator: "x").compactMap { Double($0) } ?? []
        if sides.count == 2 { window = CGSize(width: sides[0], height: sides[1]) }
    }
}

struct RootView: View {
    @Bindable var stage: Stage
    /// The one on the screen.
    @Bindable var session: Session
    let display: Display
    @Binding var showsAbout: Bool
    @State private var panelZoom: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    private var reduceMotion: Bool { systemReducesMotion || session.options.isStill }

    var body: some View {
        ZStack {
            NetworkView(session: session)
            // Covers the network.
            if !session.showsNetwork { Theme.background.ignoresSafeArea() }
            if session.isAtStart {
                StartView(session: session, showsAbout: $showsAbout)
            } else {
                switch session.shownPhase {
                case .desk: HomeView(session: session)
                case .run: MatrixView(session: session)
                case .flatline: if session.course == nil { FlatlineView(session: session) } else { PracticeFlatlineView(session: session) }
                case .verdict: if session.course == nil { VerdictView(session: session) } else { PracticeEndView(session: session) }
                case .epilogue: EndView(session: session)
                }
                if session.scene.isCrossing {
                    Color.clear.contentShape(.rect).onTapGesture { session.scene.skipFlight() }.accessibilityHidden(true)
                }
                // The network has the last word, and by then you are somewhere else.
                if session.shownPhase != .run {
                    GeometryReader { space in
                        let scale = Enlarged<EmptyView>.scale(in: space.size)
                        // Above the news on the desk.
                        Subtitle(voice: session.sound.voice, host: session.main.target, scale: scale)
                            .padding(.bottom, 62 * scale)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: session.shownPhase)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: session.isAtStart)
        .foregroundStyle(Theme.text)
        .font(Theme.body)
        .tint(Theme.cyan)
        .onGeometryChange(for: CGFloat.self) { min(1.45, Enlarged<EmptyView>.scale(in: $0.size)) } action: { panelZoom = $0 }
        .sheet(isPresented: $session.showsWorkshop) {
            WorkshopView(session: session).environment(\.panelZoom, panelZoom)
        }
        .sheet(isPresented: $session.showsHelp) { HowToPlay(hints: session.controls.hints) }
        .sheet(isPresented: $session.showsSettings, onDismiss: display.goOn) { SettingsView(main: stage.main, display: display) }
        .confirmationDialog("Start again from Z.01?", isPresented: $session.asksForNewGame) {
            Button("Start Again") { session.startAgain() }
        } message: {
            Text("The current save stays in Workshop → Living Archive → Careers. A fresh career starts with no inheritance.")
        }
        .confirmationDialog("Leave the tutorial?", isPresented: $stage.asksToLeave) {
            Button("Leave Tutorial") { stage.goToStart() }
            Button("Stay", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("It will start from the beginning next time.")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in session.sound.isInFront = true }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in session.sound.isInFront = false }
        .onAppear { session.sound.isInFront = NSApp.isActive }
        .onChange(of: reduceMotion, initial: true) { stage.reduceMotion(reduceMotion) }
        .task {
            await session.scene.build()
            await session.prepare()
            await session.runDemo()
        }
    }
}

struct ProblemView: View {
    let message: String
    var body: some View {
        ContentUnavailableView("The contract could not be loaded", systemImage: "exclamationmark.triangle", description: Text(message))
    }
}
