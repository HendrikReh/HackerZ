import HackerZContent
import HackerZCore
import SwiftUI

extension Session {
    /// What went wrong in the tutorial, once you have seen it happen.
    var trouble: String? { isPlayingOut ? nil : course?.trouble(in: game) }

    /// Changes with everything the tutorial wants next.
    var lessonStep: Int { course.map { $0.index * 2 + ($0.canContinue(game) ? 1 : 0) } ?? 0 }

    /// Whether the tutorial points at this right now. Of several things to do, only the next one lights up.
    func isLit(_ spot: Lesson.Spot) -> Bool {
        guard let course, course.lesson.spots.contains(spot), course.trouble(in: game) == nil, !course.isDone(game) else { return false }
        guard course.lesson.task != nil else { return true }
        var tool: Payload?, places: Set<NodeID> = []
        for spot in course.lesson.spots {
            switch spot {
            case .program(let payload): tool = payload
            case .node(let node): places.insert(node)
            default: break
            }
        }
        let armedTool = armed.flatMap(game.program)?.payload
        let isRunning = state.run?.running.contains { $0.program.payload == tool && places.contains($0.node) } == true
        // A Leech has to be on the spot, everything else works from next door.
        let hasToWalk = tool == nil || tool == .leech && state.run.map { !places.contains($0.position) } == true
        return switch spot {
        case .document(let id): !state.read.contains(id)
        case .program: !hasToWalk && !isRunning && armedTool != tool
        case .node(let node): targets.contains(node) && (hasToWalk ? armed == nil : armedTool == tool && !isRunning)
        case .wait: tool == nil || isRunning
        case .leave: game.objection(to: .jackOut) == nil
        default: true
        }
    }
}

extension View {
    /// The frame around whatever the tutorial is talking about. Inside a list it needs a margin of 0, or it is cut off.
    func lit(_ isOn: Bool, margin: CGFloat = 3) -> some View { modifier(Lit(isOn: isOn, margin: margin)) }
}

private struct Lit: ViewModifier {
    let isOn: Bool
    let margin: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.overlay {
            if isOn {
                Rectangle().strokeBorder(Theme.pink, lineWidth: 2).padding(-margin)
                    .phaseAnimator(reduceMotion ? [1] : [1, 0.3]) { $0.opacity($1) } animation: { _ in .easeInOut(duration: 0.7) }
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier(Navigator.first, isEnabled: isOn)
    }
}

/// Marrow, standing behind you.
struct CoachCard: View {
    let session: Session
    /// Follows the size of the window, or it would be easy to overlook in a large one.
    var scale: CGFloat = 1
    @Environment(Stage.self) private var stage

    var body: some View {
        if let course = session.course {
            Magnified.view(scale) { card(course) }
                .onChange(of: course.index, initial: true) {
                    let lesson = course.lesson, hints = session.controls.hints
                    AccessibilityNotification.Announcement([lesson.title, lesson.text(hints), lesson.task(hints)].compactMap { $0 }.joined(separator: ". ")).post()
                }
        }
    }

    private func card(_ course: Course) -> some View {
        let lesson = course.lesson, trouble = session.trouble, isDone = course.isDone(session.game), hints = session.controls.hints
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text((trouble == nil ? lesson.title : "One step back").uppercased()).font(Theme.heading).kerning(1.5).foregroundStyle(Theme.pink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("Marrow, \(course.index + 1) of \(course.lessons.count)").font(Theme.small).foregroundStyle(Theme.dim)
            }
            Prose(text: trouble ?? lesson.text(hints))
            if trouble == nil {
                if let task = lesson.task(hints) {
                    Label(task, systemImage: isDone ? "checkmark.square.fill" : "arrow.right").font(Theme.body.weight(.semibold))
                        .foregroundStyle(isDone ? Theme.green : Theme.pink).fixedSize(horizontal: false, vertical: true)
                }
                if !isDone, let note = lesson.note(session.game, hints) {
                    Text(note).font(Theme.small).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                }
            }
            buttons(course, hasTrouble: trouble != nil)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel.opacity(0.95))
        .overlay(alignment: .topLeading) {
            GeometryReader { space in
                Rectangle().fill(Theme.pink).frame(width: space.size.width * CGFloat(course.index + 1) / CGFloat(course.lessons.count), height: 2)
            }
        }
        .overlay { Rectangle().strokeBorder(Theme.pink.opacity(0.5), lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tutorial")
    }

    private func buttons(_ course: Course, hasTrouble: Bool) -> some View {
        HStack(spacing: 8) {
            Button("Leave Tutorial") { stage.goToStart() }.buttonStyle(NeonButton(color: Theme.dim)).help("Back to the start screen")
            Button("Step Back") { session.stepBack() }.buttonStyle(NeonButton(color: hasTrouble ? Theme.pink : Theme.dim))
                .help("Undoes this lesson. Again for the one before.")
                .disabled(course.index == 0)
            Spacer()
            if let answer = course.lesson.answer, !hasTrouble {
                if session.showsAnswer {
                    Text(answer).font(Theme.heading).foregroundStyle(Theme.amber).textSelection(.enabled)
                } else {
                    Button("Tell Me") { session.showsAnswer = true }.buttonStyle(NeonButton(color: Theme.amber))
                }
            }
            if course.canContinue(session.game) {
                Button("Next") { session.proceed() }.buttonStyle(NeonButton(color: Theme.pink)).keyboardShortcut(.defaultAction).help(session.controls.hints.fill("{press}"))
                    .accessibilityIdentifier(Navigator.first)
            }
        }
        .disabled(session.isPlayingOut)
    }
}

/// Dying is free in here.
struct PracticeFlatlineView: View {
    let session: Session

    var body: some View {
        VStack(spacing: 26) {
            Text("FLATLINE").font(.system(size: 46, weight: .black, design: .monospaced)).kerning(8).foregroundStyle(Theme.red)
            CoachCard(session: session).frame(maxWidth: 560)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RadialGradient(colors: [Theme.red.opacity(0.16), .clear], center: .center, startRadius: 50, endRadius: 700))
    }
}

/// The end of the tutorial: what you know now, and what is still ahead.
struct PracticeEndView: View {
    let session: Session
    @Environment(Stage.self) private var stage
    @AppStorage("practised") private var hasPractised = false

    private static let known = ["Read first, then go in.", "A Leech copies, a Breaker opens, a Lull keeps things quiet.", "Next Ticks tells you what is coming.",
                                "Time and noise feed the trace.", "They learn your tricks."]
    private static let ahead = [
        ("Dying", "The next copy of you wakes up a day later and has lost one memory. Your programs stay where you died. Go there, and you get them and the memory back."),
        ("Days", "Sleep a Day at the desk makes the ICE forget a little, and there may be new mail. But the war goes on, and more guards come."),
        ("Mirror", "Poses as somebody who works there. Find a name in the files, pick the badge at the workbench, and hope that it holds."),
        ("Planted and Relay", "Planted programs keep running when you walk away. A Relay reaches one node further."),
        ("Lockdown", "At 100% trace the exits close one by one. Know your way out before you need it."),
    ]

    var body: some View {
        Enlarged { _, _ in
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("PRACTICE   DONE").font(Theme.heading).kerning(3).foregroundStyle(Theme.dim)
                    Text("You are out.").font(.system(size: 52, weight: .black, design: .monospaced)).foregroundStyle(Theme.pink)
                        .accessibilityAddTraits(.isHeader)
                }
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 14) {
                        Panel(title: "Marrow", accent: Theme.pink) {
                            Prose(text: Course.farewell.joined(separator: "\n\n"))
                        }
                        if let escape = session.state.escape {
                            Panel(title: "How you did") {
                                Text("\(escape.ticks) ticks, \(escape.trace)% trace, out through the \(session.name(escape.exit)).").fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Panel(title: "What you know now", accent: Theme.green) {
                            VStack(alignment: .leading, spacing: 7) {
                                ForEach(Self.known, id: \.self) { Label($0, systemImage: "checkmark").fixedSize(horizontal: false, vertical: true) }
                            }
                        }
                    }
                    .frame(width: 400)
                    Panel(title: "What is still ahead of you", accent: Theme.amber) {
                        VStack(alignment: .leading, spacing: 13) {
                            ForEach(Self.ahead, id: \.0) { idea in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(idea.0).font(Theme.heading).foregroundStyle(Theme.amber)
                                    Text(idea.1).font(Theme.prose).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .frame(width: 520)
                }
                HStack(spacing: 10) {
                    Button(stage.hasOpenGame ? "Back to Your Game" : "Start the Real Job") { stage.playForReal() }
                        .buttonStyle(NeonButton(color: Theme.pink, isLarge: true)).keyboardShortcut(.defaultAction).accessibilityIdentifier(Navigator.first)
                    Button("Start Screen") { stage.goToStart() }.buttonStyle(NeonButton(color: Theme.dim, isLarge: true))
                }
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { hasPractised = true }
    }
}
