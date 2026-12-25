import HackerZContent
import HackerZCore
import SwiftUI

@main
struct HackerZApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var launch = Launch()
    @AppStorage("mute") private var isMuted = false

    var body: some Scene {
        Window("HackerZ", id: "main") {
            Group {
                switch launch.result {
                case .success(let session): RootView(session: session)
                case .failure(let error): ProblemView(message: "\(error)")
                }
            }
            .frame(minWidth: 1240, minHeight: 740)
            .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1360, height: 850)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Game…") { launch.session?.asksForNewGame = true }
                    .keyboardShortcut("n")
                    .disabled(launch.session == nil)
            }
            CommandGroup(before: .toolbar) {
                if let board = launch.session?.widgets { WidgetToggles(board: board) }
                Divider()
            }
            CommandMenu("Sound") {
                Toggle("Mute", isOn: $isMuted).keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }
        .onChange(of: isMuted, initial: true) { launch.session?.sound.isMuted = isMuted }
    }
}

/// Needed when the game is started from Terminal instead of as an app.
private final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Reads the command line and loads the contract, once.
private final class Launch {
    let result: Result<Session, any Error>
    var session: Session? { try? result.get() }

    init() {
        result = Result {
            let options = Options(CommandLine.arguments)
            let scenario = try Contract.record026(folder: options.content)
            return Session(scenario, options: options)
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
    }
}

struct RootView: View {
    @Bindable var session: Session
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    private var reduceMotion: Bool { systemReducesMotion || session.options.isStill }

    var body: some View {
        ZStack {
            NetworkView(session: session)
            // Covers the network.
            if session.shownPhase != .run { Theme.background.ignoresSafeArea() }
            switch session.shownPhase {
            case .desk: DeskView(session: session)
            case .run: MatrixView(session: session)
            case .flatline: FlatlineView(session: session)
            case .verdict: VerdictView(session: session)
            case .epilogue: EpilogueView(session: session)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: session.shownPhase)
        .foregroundStyle(Theme.text)
        .font(Theme.body)
        .tint(Theme.cyan)
        .confirmationDialog("Start again from Z.01?", isPresented: $session.asksForNewGame) {
            Button("Start Again", role: .destructive) { session.startAgain() }
        } message: {
            Text("The game in progress is erased. This cannot be undone.")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in session.sound.isInFront = true }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in session.sound.isInFront = false }
        .onAppear { session.sound.isInFront = NSApp.isActive }
        .onChange(of: reduceMotion, initial: true) { session.scene.reducesMotion = reduceMotion }
        .task {
            await session.scene.build()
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
