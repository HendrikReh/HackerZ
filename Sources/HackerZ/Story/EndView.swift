import HackerZCore
import SwiftUI

/// The end of the job: how the story closes, and how you did.
struct EndView: View {
    let session: Session
    @Environment(Stage.self) private var stage
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    /// Title, story and result come in one after the other.
    @State private var step = 0

    var body: some View {
        Enlarged { size, _ in
            VStack(alignment: .leading, spacing: 26) {
                heading.opacity(step > 0 ? 1 : 0)
                HStack(alignment: .top, spacing: 36) {
                    story.frame(maxWidth: 560, alignment: .leading).opacity(step > 1 ? 1 : 0)
                    VStack(alignment: .leading, spacing: 14) {
                        result
                        endings
                        HStack(spacing: 10) {
                            Button("Return to city") { session.perform(.city(.resume)) }.buttonStyle(NeonButton()).keyboardShortcut(.defaultAction).accessibilityIdentifier(Navigator.first)
                            Button("Start Screen") { stage.goToStart() }.buttonStyle(NeonButton(color: Theme.dim))
                            Button("New Game") { session.newGame() }.buttonStyle(NeonButton(color: Theme.dim))
                        }
                        .padding(.top, 6)
                        Text("Workshop → City for commissions or to revisit this ending.").font(Theme.small).foregroundStyle(Theme.dim)
                    }
                    .frame(width: 400)
                    .opacity(step > 2 ? 1 : 0)
                }
            }
            .padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: size, initial: true) { session.scene.fit(size, (0, 0)) }
        }
        .background(Theme.background.opacity(0.8).ignoresSafeArea())
        .task {
            guard !systemReducesMotion, !session.options.isStill else { step = 3; return }
            for wait in [0.5, 1.1, 1.6] {
                try? await Task.sleep(for: .seconds(wait))
                withAnimation(.easeIn(duration: 0.9)) { step += 1 }
            }
        }
    }

    private var ending: Scenario.Ending? { session.scenario.endings.first { $0.id == session.state.ending } }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(session.scenario.title.uppercased())   THE END").font(Theme.heading).kerning(3).foregroundStyle(Theme.dim)
            Text(ending?.title ?? "").font(.system(size: 60, weight: .black, design: .monospaced)).foregroundStyle(Theme.violet)
                .shadow(color: Theme.violet.opacity(0.5), radius: 18)
                .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder private var story: some View {
        if let ending {
            VStack(alignment: .leading, spacing: 22) {
                Prose(text: ending.text)
                Panel(title: "Kessel today", accent: Theme.amber) {
                    ForEach(ending.headlines, id: \.self) { Text($0).font(Theme.body).fixedSize(horizontal: false, vertical: true) }
                }
            }
        }
    }

    private var result: some View {
        let state = session.state
        let score = state.city.closing ?? FerryRow.Closing(state, jobs: session.jobs)
        let deaths = score.version - 1
        return Panel(title: "How you did") {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 9) {
                row("Time", "\(count(score.day, "day")), \(count(score.runs, "run"))")
                row("You are now", "\(Session.label(score.version)), \(deaths == 0 ? "never died" : "died \(deaths == 1 ? "once" : "\(deaths) times")")", deaths == 0 ? Theme.green : Theme.text)
                if let escape = state.escape {
                    row("Last run", count(escape.ticks, "tick"))
                    row("Way out", session.name(escape.exit))
                    row("Trace", escape.trace >= Balance.lockdownTrace ? "\(escape.trace)%, during the lockdown" : "\(escape.trace)%",
                        escape.trace >= Balance.lockdownTrace ? Theme.red : escape.trace >= 60 ? Theme.amber : Theme.green)
                }
                if let pay = ending?.pays { row("You were paid", pay.inCredits, Theme.amber) }
                row("You own", "\(score.credits.inCredits), and \(score.jobs) of \(session.jobs.count) small jobs done")
                row("They call you", "\(Rank(reputation: score.reputation).name), \(score.reputation) reputation")
                row("Remembered", "\(score.memories) of \(session.scenario.memories.count) memories")
            }
        }
    }

    private func row(_ name: String, _ value: String, _ color: Color = Theme.text) -> some View {
        GridRow {
            Text(name).foregroundStyle(Theme.dim)
            Text(value).fontWeight(.semibold).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func count(_ number: Int, _ word: String) -> String { "\(number) \(word)\(number == 1 ? "" : "s")" }

    private var endings: some View {
        let all = session.scenario.endings
        let seen = all.count { session.endingsSeen.contains($0.id) }
        return Panel(title: "Endings, \(seen) of \(all.count)", accent: Theme.violet) {
            VStack(alignment: .leading, spacing: 7) {
                ForEach(all) { ending in
                    let isSeen = session.endingsSeen.contains(ending.id)
                    HStack(spacing: 9) {
                        Image(systemName: isSeen ? "checkmark.square.fill" : "square").foregroundStyle(isSeen ? Theme.violet : Theme.dim)
                        Text(ending.choice).foregroundStyle(isSeen ? Theme.text : Theme.dim)
                        if isSeen { Text(ending.title).foregroundStyle(Theme.violet) }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(ending.choice), \(isSeen ? "seen: \(ending.title)" : "not seen yet")")
                }
            }
        }
    }
}
