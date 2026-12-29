import HackerZContent
import HackerZControls
import HackerZCore
import SwiftUI

/// Sound, difficulty and display, and the controls on a page of their own. Opens from everywhere in the game.
struct SettingsView: View {
    /// The real game, also while the tutorial is running.
    let main: Session
    let display: Display
    @Environment(\.dismiss) private var dismiss
    @State private var page = Page.general
    @AppStorage("mute") private var isMuted = false
    @AppStorage(Sound.volumeKey) private var volume = 1.0
    @AppStorage(Voice.volumeKey) private var voiceVolume = 1.0
    @AppStorage(Voice.modeKey) private var voiceMode = Voice.Mode.spoken
    @AppStorage(Voice.speakerKey) private var speaker = Voice.Speaker.heart

    private enum Page: String, CaseIterable { case general = "Sound, Difficulty, Display", controls = "Controls" }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 20) {
                Text("Settings").font(.system(size: 28, weight: .black, design: .monospaced)).accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) { ForEach(Page.allCases, id: \.self, content: tab) }
            }
            switch page {
            case .general: general
            case .controls: ControlsPage(controls: main.controls)
            }
            HStack {
                Text("Everything applies at once.").font(Theme.small).foregroundStyle(Theme.dim)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(NeonButton(isLarge: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 900)
        .background(Theme.background)
        .foregroundStyle(Theme.text).font(Theme.body).tint(Theme.cyan)
        // Esc closes it too. A button can only have one key.
        .background { Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
    }

    private func tab(_ page: Page) -> some View {
        let isChosen = page == self.page
        return Button { self.page = page } label: {
            Text(page.rawValue).font(Theme.heading).frame(maxWidth: .infinity).padding(.vertical, 8)
                .foregroundStyle(isChosen ? Theme.cyan : Theme.text)
                .background(isChosen ? Theme.cyan.opacity(0.16) : Theme.panel)
                .overlay { Rectangle().strokeBorder(isChosen ? Theme.cyan : Theme.line, lineWidth: 1) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier(Navigator.first, isEnabled: isChosen)
    }

    private var general: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 14) {
                Panel(title: "Sound") { sound }
                Panel(title: "Difficulty") { difficulty }
            }
            Panel(title: "Display") { screen }.frame(width: 350)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Sound

    private var sound: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
            row("Sound") { Toggle(isMuted ? "Off" : "On", isOn: Binding(get: { !isMuted }, set: { isMuted = !$0 })).toggleStyle(.switch) }
            row("Effects") { level($volume) { main.sound.playCoin() } }
            row("Voice") { level($voiceVolume) { main.sound.voice.introduce(sample) } }.disabled(voiceMode != .spoken)
            row("Speech") {
                Picker("Voice", selection: $voiceMode) { ForEach(Voice.Mode.allCases) { Text($0.name).tag($0) } }.labelsHidden().fixedSize()
            }
            row("Speaker") {
                Picker("Speaker", selection: Binding(get: { speaker }, set: choose)) { ForEach(Voice.Speaker.allCases) { Text($0.name).tag($0) } }
                    .labelsHidden().fixedSize().disabled(voiceMode != .spoken)
            }
        }
    }

    private var sample: [String] { Phrasebook(main.main).sample }

    private func choose(_ next: Voice.Speaker) {
        speaker = next
        main.sound.voice.speaker = next
        main.sound.voice.introduce(sample)
    }

    private func row(_ name: String, @ViewBuilder _ control: () -> some View) -> some View {
        GridRow {
            Text(name).foregroundStyle(Theme.dim)
            control().frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    /// Lets you hear it as soon as you let go.
    private func level(_ value: Binding<Double>, _ sample: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Slider(value: value, in: 0...1) { isMoving in if !isMoving { sample() } }.disabled(isMuted)
            Text("\(Int((value.wrappedValue * 100).rounded())) %").monospacedDigit().frame(width: 52, alignment: .trailing)
        }
    }

    // MARK: Difficulty

    private var difficulty: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Difficulty.allCases) { level in
                Choice(title: level.name, note: level.explanation, isChosen: main.state.difficulty == level) { main.play(level) }
            }
            Text("The ICE, the papers and the money are the same everywhere. The tutorial always plays on Normal.")
                .font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
    }

    // MARK: Display

    private var screen: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Display.sizes) { size in
                Choice(title: "\(size.inches)″  \(size.name)", note: "\(Int(size.width)) × \(Int(size.height))", isChosen: display.isChosen(size)) { display.choose(size) }
                    .disabled(!display.fits(size))
                    .help(display.fits(size) ? "" : "Larger than your screen")
            }
            Choice(title: "Full Screen", note: "All of it, without the menu bar", isChosen: display.isFull) {
                display.chooseFull()
                dismiss()
            }
            Text(verbatim: "Or pull at the edge of the window. Now it has \(Int(display.window.width)) × \(Int(display.window.height)).")
                .font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
    }
}

/// One of several, with a line about it.
private struct Choice: View {
    let title: String, note: String
    let isChosen: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.heading).foregroundStyle(isChosen ? Theme.cyan : isEnabled ? Theme.text : Theme.dim)
                Text(note).font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(isChosen ? Theme.cyan.opacity(0.14) : Theme.background.opacity(0.5))
            .overlay { Rectangle().strokeBorder(isChosen ? Theme.cyan : Theme.line.opacity(0.8), lineWidth: 1) }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.55)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// A small gear that opens the settings.
struct SettingsButton: View {
    let hints: Hints
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "gearshape") }
            .buttonStyle(NeonButton(color: Theme.dim)).help("Settings: sound, difficulty, display, controls" + (hints.first(.settings).map { " (\($0))" } ?? "")).accessibilityLabel("Settings")
    }
}

extension Difficulty {
    var name: String { rawValue.capitalized }
    var explanation: String {
        switch self {
        case .easy: "You make a third less noise, and waiting gives you away more slowly."
        case .normal: "The way the game is meant."
        case .hard: "Every noise counts a quarter more. Brute force hardly ever ends well."
        }
    }
}
