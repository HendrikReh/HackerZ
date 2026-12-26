import AVFAudio
import HackerZContent
import SwiftUI

/// The voice of your deck. Says what the adviser has to say, and shows it.
@Observable
final class Voice {
    enum Mode: String, CaseIterable, Identifiable {
        case spoken, text, off

        var id: Self { self }
        var name: String {
            switch self {
            case .spoken: "Spoken and Text"
            case .text: "Text Only"
            case .off: "Off"
            }
        }
    }

    /// Somebody who has recorded everything in the phrasebook. `voices/make_voices.py` makes the recordings.
    enum Speaker: String, CaseIterable, Identifiable {
        case heart, emma, michael, george

        var id: Self { self }
        var isFemale: Bool { self == .heart || self == .emma }
        var name: String { rawValue.capitalized + (self == .heart || self == .michael ? ", American" : ", British") }
    }

    static let modeKey = "voice", speakerKey = "speaker"

    /// What is being said right now.
    private(set) var line: Adviser.Line?
    var mode = Mode.spoken { didSet { if mode != oldValue { hush() } } }
    @ObservationIgnored var speaker = Speaker.heart { didSet { if speaker != oldValue { recording = nil } } }
    /// Muted, or another app is in front. The text stays.
    @ObservationIgnored var isSilent = false { didSet { if isSilent { silence() } } }
    /// Told when it starts and stops talking.
    @ObservationIgnored var onTalking: (Bool) -> Void = { _ in }

    /// Has something to say, but something more urgent is being said.
    @ObservationIgnored private var waiting: Adviser.Line?
    @ObservationIgnored private var talksUntil = ContinuousClock.now
    @ObservationIgnored private var clock: Task<Void, Never>?

    /// Opened when it is first needed.
    @ObservationIgnored private var recording: Recording?
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private let echo = AVAudioUnitDelay()
    @ObservationIgnored private let tone = AVAudioUnitEQ(numberOfBands: 3)
    @ObservationIgnored private var engine: AVAudioEngine?

    // MARK: Talking

    /// Danger cuts in. Anything less urgent waits for its turn.
    func say(_ next: Adviser.Line) {
        guard mode != .off else { return }
        if let line, .now < talksUntil, next.weight < line.weight { waiting = next } else { show(next) }
    }

    /// Lets you hear the chosen speaker.
    func introduce(_ sample: [String]) {
        if mode == .spoken { show(Adviser.Line(.advice, "sample", sample)) }
    }

    /// The next move has been made. What was still waiting is out of date, and so is what has been said.
    /// Returns what nobody got to hear.
    func moveOn() -> Adviser.Line? {
        if .now >= talksUntil { line = nil }
        defer { waiting = nil }
        return waiting
    }

    func hush() {
        clock?.cancel()
        waiting = nil
        line = nil
        silence()
    }

    private func show(_ next: Adviser.Line) {
        silence()
        waiting = nil
        line = next
        // As long as it takes to read. Saying it may take longer.
        let reading = Duration.seconds(1.2 + Double(next.text.count) * 0.045)
        let length = max(reading, mode == .spoken && !isSilent ? speak(next.parts) : .zero)
        talksUntil = .now + length
        clock?.cancel()
        clock = Task {
            try? await Task.sleep(for: length)
            if Task.isCancelled { return }
            onTalking(false)
            if let waiting { return show(waiting) }
            // Keep it on the screen a little longer.
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { line = nil }
        }
    }

    private func silence() {
        if player.engine != nil { player.stop() }
        onTalking(false)
    }

    // MARK: Sound

    func attach(to engine: AVAudioEngine) throws {
        guard let format = Recording.format else { return }
        for node in [player, echo, tone] as [AVAudioNode] { engine.attach(node) }
        try engine.connectNode(player, to: echo, format: format)
        try engine.connectNode(echo, to: tone, format: format)
        try engine.connectNode(tone, to: engine.mainMixerNode, format: format)
        // A touch of radio: less bass, less brilliance and a very short echo.
        for (band, (type, frequency)) in zip(tone.bands, [(.highPass, 170), (.lowPass, 7500), (.parametric, 2100)] as [(AVAudioUnitEQFilterType, Float)]) {
            band.filterType = type
            band.frequency = frequency
            band.bypass = false
        }
        tone.bands[2].bandwidth = 1.4
        tone.bands[2].gain = 2
        echo.delayTime = 0.017
        echo.feedback = 0
        echo.lowPassCutoff = 5000
        echo.wetDryMix = 18
        self.engine = engine
    }

    /// Returns how long it takes. Zero if it cannot be heard: a phrase that nobody has recorded is only shown.
    private func speak(_ phrases: [String]) -> Duration {
        guard let engine else { return .zero }
        do {
            let recording = try recording ?? Recording(speaker)
            self.recording = recording
            let clips = try phrases.compactMap(recording.clip)
            guard clips.count == phrases.count else { return .zero }
            // It stops by itself when headphones are plugged in.
            if !engine.isRunning { try engine.start() }
            for clip in clips { player.scheduleBuffer(clip, completionHandler: nil) }
            try player.playAudio()
            onTalking(true)
            return .seconds(clips.reduce(0) { $0 + Double($1.frameLength) } / Recording.rate)
        } catch { return .zero }
    }
}

/// All phrases of one speaker in one file, and where each of them is.
private struct Recording {
    static let rate = 24_000.0
    static let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
    /// Silence after a phrase, so that the next one does not follow too closely.
    private static let pause = AVAudioFrameCount(rate * 0.16)

    private let file: AVAudioFile
    /// Start and length, counted in samples.
    private let index: [String: [Int]]

    init(_ speaker: Voice.Speaker) throws {
        guard let folder = Resources.folder("Voices") else { throw CocoaError(.fileNoSuchFile) }
        file = try AVAudioFile(forReading: folder.appending(path: speaker.rawValue + ".m4a"))
        index = try JSONDecoder().decode([String: [Int]].self, from: Data(contentsOf: folder.appending(path: speaker.rawValue + ".json")))
    }

    func clip(_ phrase: String) throws -> AVAudioPCMBuffer? {
        guard let place = index[phrase], place.count == 2 else { return nil }
        let length = AVAudioFrameCount(place[1])
        guard let clip = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: length + Self.pause) else { return nil }
        file.framePosition = AVAudioFramePosition(place[0])
        try file.read(into: clip, frameCount: length)
        // Whatever comes after the phrase is silence.
        let read = Int(clip.frameLength)
        clip.frameLength = clip.frameCapacity
        clip.floatChannelData![0].advanced(by: read).update(repeating: 0, count: Int(clip.frameLength) - read)
        return clip
    }
}

/// What the voice says, in writing.
struct Subtitle: View {
    let voice: Voice
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let line = voice.line {
                Magnified.view(scale) {
                    HStack(spacing: 12) {
                        Image(systemName: symbol(line)).font(.system(size: 15)).foregroundStyle(color(line))
                        Text(line.text).font(.system(size: 15, weight: .medium, design: .monospaced)).foregroundStyle(Theme.text)
                            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(Theme.background.opacity(0.88))
                    .overlay(alignment: .leading) { Rectangle().fill(color(line)).frame(width: 3) }
                    .overlay { Rectangle().strokeBorder(color(line).opacity(0.45), lineWidth: 1) }
                }
                .frame(maxWidth: 620 * scale)
                .id(line.text)
                .transition(.opacity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(line.text)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: voice.line)
        // Never in the way of a click.
        .allowsHitTesting(false)
    }

    private func symbol(_ line: Adviser.Line) -> String { line.weight == .danger ? "exclamationmark.triangle.fill" : "waveform" }

    private func color(_ line: Adviser.Line) -> Color {
        switch line.weight {
        case .advice: Theme.cyan
        case .warning: Theme.amber
        case .danger: Theme.red
        }
    }
}

/// How the voice is set up, in the Sound menu.
struct VoiceMenu: View {
    let voice: Voice
    let sample: [String]
    @AppStorage(Voice.modeKey) private var mode = Voice.Mode.spoken
    @AppStorage(Voice.speakerKey) private var speaker = Voice.Speaker.heart

    var body: some View {
        Picker("Voice", selection: $mode) { ForEach(Voice.Mode.allCases) { Text($0.name).tag($0) } }.pickerStyle(.inline)
        Picker("Speaker", selection: Binding(get: { speaker }, set: choose)) {
            Section("Female") { ForEach(Voice.Speaker.allCases.filter(\.isFemale)) { Text($0.name).tag($0) } }
            Section("Male") { ForEach(Voice.Speaker.allCases.filter { !$0.isFemale }) { Text($0.name).tag($0) } }
        }
        .disabled(mode != .spoken)
    }

    private func choose(_ next: Voice.Speaker) {
        speaker = next
        voice.speaker = next
        voice.introduce(sample)
    }
}
