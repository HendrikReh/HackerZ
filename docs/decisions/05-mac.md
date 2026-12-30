# ADR 05 · Separate presentation, scene ownership and real-time work

Accepted on 30 December 2026 for HackerZ 0.4.0. [Decision index](README.md) · Q6, Q7, Q11, Q16, Q17, Q25, Q26, Q28

## Context

[Session](../../Sources/HackerZ/System/Session.swift) applies a complete action before presenting its first event. [MatrixScene](../../Sources/HackerZ/Matrix/MatrixScene.swift) retains rotating parts of removed ICE. The audio callback locks shared state for a whole buffer. The review found no live measurement of the rendering cost or audio dropouts. The release save sample measured 0.93 ms median and 1.16 ms p95 over 200 writes of a 1,452-byte state. Mature careers require separate measurements.

## Decision

Keep SwiftUI, RealityKit, AVFAudio and GameController in the Swift package. Decompose internally, with the [persistence target](02-careers.md) as the planned exception. Session coordinates the game. Event playback owns ordering. Presentation owns displayed phase, trace, credits and observations. A displayed tick cannot read ahead or expose information the player has lost. Keep the practice session separate.

Keep one RealityView and separate asset sharing, entity registration, network geometry, actors, effects and camera motion. Every registration must have a cleanup path. Preserve the desk projection, Metal effects, material batching and instancing. Suspend inactive controller polling and restore focus cleanly.

The audio callback owns a preallocated, bounded set of voices. Hand off commands without blocking and specify overflow behaviour. Use Apple or Swift facilities, keep real-time work off the main actor and preserve sound design. Check active listening, interruptions and inactive muting.

## Measurement contract

Use local, opt-in `--diagnostics` for frame times, memory, CPU, registered entities and animations, tick and save latency, file sizes, audio callback health and event counts. Bound retention and measure instrumentation overhead. Omit player text, paths, hidden facts and puzzle answers.

| M4 Pro measurement | Provisional objective |
|---|---|
| Foreground | 60 FPS, p95 ≤ 16.7 ms and p99 ≤ 25 ms |
| Ordinary simulation tick | p95 ≤ 2 ms |
| Autosave | p95 ≤ 5 ms |
| Inactive | Rendering suspended after 3 seconds, CPU below 1% of one core on average |
| Scene lifetime | No continuing retained-object growth after warm-up |

Capture release builds at 1240 × 740 and 2490 × 1801 in the foreground for at least six seconds per inspection. Report scale, OS, sample counts, warm-up, foreground load and idle conditions. Run 100 transitions, 30 minutes of foreground activity, 10,000 simulated days and 1,000 checked save/load cycles for qualification. Keep shorter smoke cases for routine work.

## Consequences

These figures guide profiling until representative baselines justify enforcement. A frozen background window cannot demonstrate live rendering. Synthetic inputs supplement physical tests. Restore settings after testing and use disposable saves throughout.
