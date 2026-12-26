import AVFAudio
import HackerZCore
import Synchronization

/// Everything you hear is calculated here, except for the voice.
final class Sound {
    private let engine = AVAudioEngine()
    private let synth = Synth()
    private var isRunning = false
    let voice = Voice()
    /// Everything else steps back while somebody talks.
    private var isTalking = false { didSet { if isTalking != oldValue { adjustVolume() } } }

    static let volumeKey = "volume"
    var isMuted = false { didSet { adjust() } }
    /// Everything but the voices, from 0 to 1.
    var volume = 1.0 { didSet { adjustVolume() } }
    /// Silent while another app is in front.
    var isInFront = true { didSet { adjust() } }

    /// 0 is calm, 1 is a full trace.
    var tension = 0.0 { didSet { synth.set { $0.tension = tension } } }
    /// The hum of the network. Off at the desk.
    var isInside = false { didSet { synth.set { $0.droneTarget = isInside ? 1 : 0.25 } } }

    private var isSilent: Bool { isMuted || !isInFront }

    private func adjustVolume() {
        // Squared, because that is how ears count.
        let gain = isSilent ? 0 : volume * volume * (isTalking ? 0.45 : 1)
        synth.set { $0.volume = gain }
    }

    private func adjust() {
        voice.isSilent = isSilent
        adjustVolume()
        guard isRunning else { return }
        if isSilent {
            // Fade first. A paused engine also lets the Mac go to sleep.
            Task {
                try? await Task.sleep(for: .seconds(0.4))
                if isSilent { engine.pause() }
            }
        } else if !engine.isRunning {
            try? engine.start()
        }
    }

    func start() {
        guard !isRunning else { return }
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        // No audio device: play on in silence.
        guard rate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else { return }
        let source = Self.makeSource(synth, rate: rate, format: format)
        engine.attach(source)
        do {
            try engine.connectNode(source, to: engine.mainMixerNode, format: format)
            engine.mainMixerNode.outputVolume = 0.5
            try voice.attach(to: engine)
            voice.onTalking = { [weak self] in self?.isTalking = $0 }
            try engine.start()
            isRunning = true
            adjust()
        } catch { engine.detach(source) }
    }

    /// Runs on the audio thread, so it must not belong to the main actor.
    private nonisolated static func makeSource(_ synth: Synth, rate: Double, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frames, buffers in
            let list = UnsafeMutableAudioBufferListPointer(buffers)
            guard let out = list.first?.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            synth.render(into: out, count: Int(frames), rate: rate)
            return noErr
        }
    }

    func play(_ event: Event) {
        switch event {
        case .moved: note(.sine, 330, to: 440, 0.09, 0.14)
        case .ticked: note(.click, 1800, to: 1800, 0.015, 0.05)
        case .found: for (i, f) in [660.0, 880, 1320].enumerated() { note(.sine, f, to: f, 0.14, 0.1, after: Double(i) * 0.07) }
        case .started: note(.square, 220, to: 330, 0.08, 0.06)
        case .stopped, .faded: note(.square, 260, to: 170, 0.1, 0.05)
        case .fired(let program, _):
            switch program.payload {
            case .breaker: note(.noise, 900, to: 120, 0.3, 0.22); note(.square, 110, to: 45, 0.3, 0.14)
            case .leech: note(.sine, 500, to: 1400, 0.3, 0.1)
            case .lull: note(.sine, 440, to: 300, 0.6, 0.13)
            // A ping, and what comes back.
            case .surveyor: for (i, gain) in [0.1, 0.045, 0.02].enumerated() { note(.sine, 1480, to: 1460, 0.4, gain, after: Double(i) * 0.24) }
            }
        case .fizzled, .refused: note(.square, 140, to: 110, 0.12, 0.06)
        case .unlocked: for (i, f) in [392.0, 523, 784].enumerated() { note(.sine, f, to: f, 0.22, 0.12, after: Double(i) * 0.09) }
        case .surveyed: for (i, f) in [587.0, 740].enumerated() { note(.sine, f, to: f * 1.01, 0.3, 0.06, after: Double(i) * 0.11) }
        case .phraseRejected: note(.square, 170, to: 90, 0.35, 0.12)
        case .learned: note(.square, 880, to: 870, 0.06, 0.06); note(.square, 880, to: 870, 0.06, 0.06, after: 0.12)
        case .iceHeard: note(.sine, 1200, to: 700, 0.16, 0.08)
        case .caught, .badgeFlagged: for i in 0..<3 { note(.square, 740, to: 520, 0.11, 0.1, after: Double(i) * 0.14) }
        case .lockdown: for i in 0..<4 { note(.square, 230, to: 460, 0.45, 0.13, after: Double(i) * 0.5) }
        case .exitClosed: note(.noise, 300, to: 60, 0.5, 0.25)
        case .flatlined: note(.sine, 1000, to: 1000, 2.6, 0.16); note(.noise, 400, to: 40, 0.8, 0.3)
        case .looted: for (i, f) in [988.0, 1319].enumerated() { note(.sine, f, to: f, 0.18, 0.1, after: Double(i) * 0.09) }
        case .bought: note(.click, 1200, to: 1200, 0.03, 0.12); for (i, f) in [523.0, 659, 988].enumerated() { note(.sine, f, to: f, 0.2, 0.1, after: 0.06 + Double(i) * 0.08) }
        case .recordTaken, .echoReached, .relicFound, .rebooted, .ended: song()
        case .jackedIn: note(.noise, 100, to: 2400, 0.7, 0.14); note(.sine, 80, to: 640, 0.7, 0.12)
        case .jackedOut: note(.noise, 2400, to: 100, 0.6, 0.12); note(.sine, 640, to: 80, 0.6, 0.12)
        default: break
        }
    }

    func playTheme() { song() }

    /// Something that you hear and don't see. The closer, the louder.
    func playFootsteps(isClose: Bool) {
        for (i, f) in [105.0, 90].enumerated() { note(.noise, f, to: 40, 0.16, isClose ? 0.5 : 0.24, after: Double(i) * 0.17) }
    }

    /// The balance goes up a little.
    func playCoin() { note(.click, 2400, to: 2400, 0.02, 0.07) }

    /// The next page of the tutorial.
    func playStep() { for (i, f) in [587.0, 880].enumerated() { note(.sine, f, to: f, 0.12, 0.07, after: Double(i) * 0.08) } }

    /// Four falling notes, then one that climbs.
    private func song() {
        for (i, f) in [784.0, 698.5, 587.3, 523.3, 880].enumerated() { note(.sine, f, to: f, 0.6, 0.12, after: Double(i) * 0.32) }
    }

    private func note(_ wave: Synth.Wave, _ from: Double, to: Double, _ length: Double, _ gain: Double, after delay: Double = 0) {
        synth.set { state in
            guard state.voices.count < 40 else { return }
            state.voices.append(.init(wave: wave, from: from, to: to, length: length, gain: gain, age: -delay))
        }
    }
}

nonisolated final class Synth: Sendable {
    enum Wave { case sine, square, noise, click }

    struct Voice {
        let wave: Wave
        let from, to, length, gain: Double
        var age: Double
        var phase = 0.0
        var filtered = 0.0
    }

    struct State {
        var voices: [Voice] = []
        var volume = 1.0, tension = 0.0, droneTarget = 0.25
        var loudness = 0.0, drone = 0.0, dronePhases = [0.0, 0, 0], droneFilter = 0.0, beat = 0.0
        var noise: UInt32 = 0x9E3779B9
    }

    private let state = Mutex(State())

    func set(_ change: (inout sending State) -> Void) { state.withLock { change(&$0) } }

    func render(into out: UnsafeMutablePointer<Float>, count: Int, rate: Double) {
        state.withLock { s in
            for frame in 0..<count {
                let step = 1 / rate
                s.loudness += (s.volume - s.loudness) * step * 12
                s.drone += (s.droneTarget - s.drone) * step * 1.2

                // Three detuned low saws behind a filter that opens as the trace rises.
                var hum = 0.0
                for (i, f) in [41.2, 41.5, 61.9].enumerated() {
                    s.dronePhases[i] = (s.dronePhases[i] + f * step).truncatingRemainder(dividingBy: 1)
                    hum += s.dronePhases[i] * 2 - 1
                }
                s.droneFilter += (hum / 3 - s.droneFilter) * min(1, (0.006 + 0.05 * s.tension) * 48_000 / rate)
                var sample = s.droneFilter * 0.3 * s.drone

                // A heartbeat, from half a trace on.
                if s.tension > 0.5 {
                    s.beat = (s.beat + step * (0.8 + s.tension)).truncatingRemainder(dividingBy: 1)
                    for start in [0.0, 0.18] where s.beat >= start && s.beat < start + 0.12 {
                        let t = (s.beat - start) / 0.12
                        sample += sin(t * 9) * (1 - t) * 0.25 * (s.tension - 0.4)
                    }
                }

                for i in s.voices.indices {
                    s.voices[i].age += step
                    let voice = s.voices[i]
                    guard voice.age >= 0, voice.age < voice.length else { continue }
                    let t = voice.age / voice.length
                    let pitch = voice.from * pow(voice.to / voice.from, t)
                    let phase = (voice.phase + pitch * step).truncatingRemainder(dividingBy: 1)
                    s.voices[i].phase = phase
                    let envelope = min(1, voice.age / 0.006) * pow(1 - t, 1.6) * voice.gain
                    switch voice.wave {
                    case .sine: sample += sin(phase * 2 * .pi) * envelope
                    case .square: sample += (phase < 0.5 ? 1 : -1) * envelope
                    case .click: sample += (phase < 0.5 ? 1 : -1) * envelope
                    case .noise:
                        s.noise ^= s.noise << 13; s.noise ^= s.noise >> 17; s.noise ^= s.noise << 5
                        let white = Double(s.noise) / Double(UInt32.max) * 2 - 1
                        let filtered = voice.filtered + (white - voice.filtered) * min(1, pitch * step * 6)
                        s.voices[i].filtered = filtered
                        sample += filtered * envelope * 1.6
                    }
                }
                out[frame] = Float(tanh(sample) * s.loudness)
            }
            s.voices.removeAll { $0.age >= $0.length }
        }
    }
}
