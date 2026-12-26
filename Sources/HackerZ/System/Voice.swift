import AVFAudio
import HackerZContent
import SwiftUI

/// The voice of your deck, and of the network you are in. Says what they have to say, and shows it.
/// In the tutorial both are quiet, and Marrow talks instead.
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

    /// Somebody who has recorded everything in the phrasebook. The scripts in `voices` make the recordings.
    enum Speaker: String, CaseIterable, Identifiable {
        case heart, emma, michael, george, hologram

        enum Kind: String, CaseIterable { case female = "Female", male = "Male", machine = "Machine" }

        var id: Self { self }
        var kind: Kind {
            switch self {
            case .heart, .emma: .female
            case .michael, .george: .male
            case .hologram: .machine
            }
        }
        var name: String {
            switch self {
            case .heart, .michael: rawValue.capitalized + ", American"
            case .emma, .george: rawValue.capitalized + ", British"
            case .hologram: "Hologram"
            }
        }
    }

    static let modeKey = "voice", speakerKey = "speaker", volumeKey = "voiceVolume"

    /// What is being said right now: first by the house, then by your deck.
    private(set) var houseLine: String?
    private(set) var line: Adviser.Line?
    var mode = Mode.spoken { didSet { if mode != oldValue { hush() } } }
    @ObservationIgnored var speaker = Speaker.heart { didSet { if speaker != oldValue { recording = nil } } }
    /// Muted, or another app is in front. The text stays.
    @ObservationIgnored var isSilent = false { didSet { if isSilent { silence() } } }
    /// From 0 to 1.
    @ObservationIgnored var volume = 1.0 { didSet { level.outputVolume = Float(volume * volume) } }
    /// Told when it starts and stops talking.
    @ObservationIgnored var onTalking: (Bool) -> Void = { _ in }

    /// Something to say, while something more urgent is being said.
    @ObservationIgnored private var waiting: (deck: Adviser.Line?, house: String?)?
    @ObservationIgnored private var isHouseTalking = false
    /// On the screen already, but the house has not finished yet.
    @ObservationIgnored private var unspoken: Adviser.Line?
    @ObservationIgnored private var talksUntil = ContinuousClock.now
    @ObservationIgnored private var clock: Task<Void, Never>?

    /// Opened when it is first needed.
    @ObservationIgnored private var recording: Recording?
    @ObservationIgnored private var marrow: Recording?
    @ObservationIgnored private var house: Recording?
    @ObservationIgnored private let player = AVAudioPlayerNode()
    @ObservationIgnored private let echo = AVAudioUnitDelay()
    @ObservationIgnored private let tone = AVAudioUnitEQ(numberOfBands: 3)
    @ObservationIgnored private let level = AVAudioMixerNode()
    @ObservationIgnored private var engine: AVAudioEngine?

    // MARK: Talking

    /// What follows from one move. The house has the first word, but both can be read right away.
    func say(_ next: Adviser.Line?, after house: String? = nil) {
        guard mode != .off, next != nil || house != nil else { return }
        if mayCutIn(next, house) { show(next, after: house) } else { waiting = (next, house) }
    }

    /// Danger cuts in. Anything less urgent waits for its turn, and nobody else interrupts the house.
    private func mayCutIn(_ next: Adviser.Line?, _ house: String?) -> Bool {
        if .now >= talksUntil || (line == nil && houseLine == nil) || next?.weight == .danger { return true }
        if line?.weight == .danger { return false }
        if house != nil { return true }
        return !isHouseTalking && (next?.weight ?? .advice) >= (line?.weight ?? .advice)
    }

    /// Lets you hear the chosen speaker.
    func introduce(_ sample: [String]) {
        if mode == .spoken { show(Adviser.Line(.advice, "sample", sample)) }
    }

    /// Marrow reads out what is on the screen anyway, and cuts off whatever was being said.
    func read(_ paragraphs: [String]) {
        hush()
        // VoiceOver reads it already.
        guard mode == .spoken, !isSilent, !NSWorkspace.shared.isVoiceOverEnabled else { return }
        do {
            let recording = try marrow ?? Recording("marrow")
            marrow = recording
            let length = try play(paragraphs, from: recording, pause: 0.45)
            clock = Task {
                try? await Task.sleep(for: length)
                if !Task.isCancelled { onTalking(false) }
            }
        } catch { return }
    }

    /// The next move has been made. What was still waiting is out of date, and so is what has been said.
    /// Returns what nobody got to hear.
    func moveOn() -> Adviser.Line? {
        let unheard = waiting?.deck ?? unspoken
        if .now >= talksUntil { line = nil }
        // What the deck did not get to say while the house was talking can still be read until then.
        if .now >= talksUntil || !isHouseTalking { houseLine = nil }
        waiting = nil
        unspoken = nil
        return unheard
    }

    func hush() {
        clock?.cancel()
        waiting = nil
        unspoken = nil
        isHouseTalking = false
        line = nil
        houseLine = nil
        silence()
    }

    private func show(_ next: Adviser.Line?, after words: String? = nil) {
        silence()
        waiting = nil
        line = next
        houseLine = words
        isHouseTalking = words != nil
        unspoken = words == nil ? nil : next
        var length = Duration.zero
        if let words { length = begin(words) { speakAsHouse(words) } } else if let next { length = begin(next.text) { speak(next.parts) } }
        clock?.cancel()
        clock = Task {
            try? await Task.sleep(for: length)
            if Task.isCancelled { return }
            isHouseTalking = false
            if let next = unspoken {
                unspoken = nil
                try? await Task.sleep(for: begin(next.text) { speak(next.parts) })
                if Task.isCancelled { return }
            }
            onTalking(false)
            if let waiting { return show(waiting.deck, after: waiting.house) }
            // Keep it on the screen a little longer.
            try? await Task.sleep(for: .seconds(1.2))
            if Task.isCancelled { return }
            line = nil
            houseLine = nil
        }
    }

    /// Returns when the next one may talk: after as long as it takes to read, or to say if that is longer.
    private func begin(_ text: String, _ speak: () -> Duration) -> Duration {
        let reading = Duration.seconds(1.2 + Double(text.count) * 0.045)
        let length = max(reading, mode == .spoken && !isSilent ? speak() : .zero)
        talksUntil = .now + length
        return length
    }

    private func silence() {
        if player.engine != nil { player.stop() }
        onTalking(false)
    }

    // MARK: Sound

    func attach(to engine: AVAudioEngine) throws {
        guard let format = Recording.format else { return }
        for node in [player, echo, tone, level] as [AVAudioNode] { engine.attach(node) }
        try engine.connectNode(player, to: echo, format: format)
        try engine.connectNode(echo, to: tone, format: format)
        try engine.connectNode(tone, to: level, format: format)
        try engine.connectNode(level, to: engine.mainMixerNode, format: format)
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

    /// Returns how long it takes. Zero if it cannot be heard.
    private func speak(_ phrases: [String]) -> Duration {
        do {
            let recording = try recording ?? Recording(speaker.rawValue)
            self.recording = recording
            // The hologram has been through enough already.
            return try play(phrases, from: recording, pause: 0.16, overRadio: speaker.kind != .machine)
        } catch { return .zero }
    }

    /// It is right next to your ear, not on the radio.
    private func speakAsHouse(_ words: String) -> Duration {
        do {
            let recording = try house ?? Recording("house")
            house = recording
            return try play([words], from: recording, pause: 0.35, overRadio: false)
        } catch { return .zero }
    }

    /// If nobody has recorded one of the phrases, none of them is played.
    private func play(_ phrases: [String], from recording: Recording, pause: Double, overRadio: Bool = true) throws -> Duration {
        let clips = try phrases.compactMap { try recording.clip($0, pause: pause) }
        guard let engine, clips.count == phrases.count else { return .zero }
        // It stops by itself when headphones are plugged in.
        if !engine.isRunning { try engine.start() }
        for effect in [echo, tone] as [AVAudioUnitEffect] { effect.bypass = !overRadio }
        for clip in clips { player.scheduleBuffer(clip, completionHandler: nil) }
        try player.playAudio()
        onTalking(true)
        return .seconds(clips.reduce(0) { $0 + Double($1.frameLength) } / Recording.rate)
    }
}

/// All phrases of one speaker, and where each of them is. What was recorded later is in files of its own: heart, heart-2, heart-3.
private struct Recording {
    static let rate = 24_000.0
    static let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
    private let files: [AVAudioFile]
    /// Start and length, counted in samples.
    private let index: [String: (file: Int, start: Int, length: Int)]

    init(_ name: String) throws {
        guard let folder = Resources.folder("Voices") else { throw CocoaError(.fileNoSuchFile) }
        var files: [AVAudioFile] = [], index: [String: (file: Int, start: Int, length: Int)] = [:]
        var part = name
        repeat {
            for (phrase, place) in try JSONDecoder().decode([String: [Int]].self, from: Data(contentsOf: folder.appending(path: part + ".json"))) where place.count == 2 {
                index[phrase] = (files.count, place[0], place[1])
            }
            files.append(try AVAudioFile(forReading: folder.appending(path: part + ".m4a")))
            part = "\(name)-\(files.count + 1)"
        } while FileManager.default.fileExists(atPath: folder.appending(path: part + ".json").path)
        self.files = files
        self.index = index
    }

    /// With a little silence after it, so that the next one does not follow too closely.
    func clip(_ phrase: String, pause: Double) throws -> AVAudioPCMBuffer? {
        guard let place = index[phrase] else { return nil }
        let file = files[place.file], length = AVAudioFrameCount(place.length)
        guard let clip = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: length + AVAudioFrameCount(Self.rate * pause)) else { return nil }
        file.framePosition = AVAudioFramePosition(place.start)
        try file.read(into: clip, frameCount: length)
        let read = Int(clip.frameLength)
        clip.frameLength = clip.frameCapacity
        clip.floatChannelData![0].advanced(by: read).update(repeating: 0, count: Int(clip.frameLength) - read)
        return clip
    }
}

/// What the voices say, in writing.
struct Subtitle: View {
    let voice: Voice
    /// Whose house it is.
    let host: String
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8 * scale) {
            if let words = voice.houseLine {
                box(words, color: Theme.text, label: "\(host): \(words)") {
                    Text(host.uppercased()).font(Theme.heading).kerning(1.5).foregroundStyle(Theme.dim)
                }
            }
            if let line = voice.line {
                box(line.text, color: color(line), label: line.text) {
                    Image(systemName: symbol(line)).font(.system(size: 15)).foregroundStyle(color(line))
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: voice.line)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: voice.houseLine)
        // Never in the way of a click.
        .allowsHitTesting(false)
    }

    private func box(_ text: String, color: Color, label: String, @ViewBuilder _ sign: () -> some View) -> some View {
        let sign = sign()
        return Magnified.view(scale) {
            HStack(spacing: 12) {
                sign
                Text(text).font(.system(size: 15, weight: .medium, design: .monospaced)).foregroundStyle(Theme.text)
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(Theme.background.opacity(0.88))
            .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3) }
            .overlay { Rectangle().strokeBorder(color.opacity(0.45), lineWidth: 1) }
        }
        .frame(maxWidth: 620 * scale)
        .id(text)
        .transition(.opacity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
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
            ForEach(Voice.Speaker.Kind.allCases, id: \.self) { kind in
                Section(kind.rawValue) { ForEach(Voice.Speaker.allCases.filter { $0.kind == kind }) { Text($0.name).tag($0) } }
            }
        }
        .disabled(mode != .spoken)
    }

    private func choose(_ next: Voice.Speaker) {
        speaker = next
        voice.speaker = next
        voice.introduce(sample)
    }
}
