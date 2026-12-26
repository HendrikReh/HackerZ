import HackerZCore
import SwiftUI

/// Where the next run can go.
struct JobsPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "Jobs", accent: Theme.green) {
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Every night in there costs a day. Whatever else you carry out is paid for as well.")
                        .font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    ForEach([session.main] + session.jobs, id: \.id) { JobCard(session: session, job: $0) }
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct JobCard: View {
    let session: Session
    let job: Scenario

    var body: some View {
        let isOffered = session.game.isOffered(job), isDone = session.game.isDone(job), isChosen = session.scenario.id == job.id
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isOffered ? job.title : "Somebody is asking around").font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(isChosen ? Theme.green : isOffered ? Theme.text : Theme.dim)
                Text(isOffered ? terms(isDone) : "They will write once you have \(job.terms?.needs ?? 0) reputation. You have \(session.state.career.reputation).")
                    .font(Theme.small).foregroundStyle(isDone ? Theme.green : Theme.dim).fixedSize(horizontal: false, vertical: true)
                ForEach(session.game.knownLoot(in: job)) { loot in
                    Text("Still there: \(loot.name), \(loot.worth.inCredits)").font(Theme.small).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                }
                if let echo = session.state.echo, echo.job == (job.terms == nil ? nil : job.id) {
                    Text("\(Session.label(echo.version)) is still lying there.").font(Theme.small).foregroundStyle(Theme.violet)
                }
            }
            Spacer(minLength: 8)
            if isChosen {
                Label("Next", systemImage: "location.fill").font(Theme.heading).foregroundStyle(Theme.green).padding(.vertical, 7)
            } else if isOffered {
                Button(isDone ? "Go Back In" : "Go There") { session.choose(job) }.buttonStyle(NeonButton(color: isDone ? Theme.dim : Theme.green))
                    .accessibilityLabel("\(isDone ? "Go back to" : "Go to") \(job.target)")
            }
        }
        .padding(12)
        .background(isChosen ? Theme.green.opacity(0.07) : Theme.background.opacity(0.55))
        .overlay { Rectangle().strokeBorder(isChosen ? Theme.green.opacity(0.7) : Theme.line.opacity(0.7), lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }

    private func terms(_ isDone: Bool) -> String {
        guard let terms = job.terms else { return "\(job.target). What Marrow really wants. The story ends with it." }
        if isDone { return "\(job.target). Done on day \(session.state.career.done[job.id] ?? 0)." }
        return "\(job.target). \(terms.credits.inCredits) and \(terms.reputation) reputation, \(terms.bonus) more if nobody sees you."
    }
}

/// What last night was worth.
struct ReceiptCard: View {
    let session: Session
    let payday: Payday

    var body: some View {
        Panel(title: payday.job == nil ? "You got out" : "Job done", accent: Theme.green) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 5) {
                if payday.pay > 0 { row(job?.title ?? "The job", credits: payday.pay) }
                if payday.haul > 0 { row("What you carried", credits: payday.haul) }
                if payday.fame > 0 { row("For the job", reputation: payday.fame) }
                if payday.clean > 0 { row("Nobody saw you", reputation: payday.clean) }
                if payday.places > 0 { row(payday.places == 1 ? "A new place" : "\(payday.places) new places", reputation: payday.places) }
            }
            HStack {
                if let rank = newRank { Text("They call you a \(rank.name) now.").foregroundStyle(Theme.violet) }
                Spacer()
                Button("Good") { session.dismissReceipt() }.buttonStyle(NeonButton(color: Theme.green)).keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var job: Scenario? { session.jobs.first { $0.id == payday.job } }

    private var newRank: Rank? {
        let now = session.state.career
        return Rank(reputation: now.reputation - payday.reputation) < now.rank ? now.rank : nil
    }

    private func row(_ name: String, credits: Int) -> some View { row(name, "+\(credits.inCredits)", Theme.amber) }
    private func row(_ name: String, reputation: Int) -> some View { row(name, "+\(reputation) reputation", Theme.violet) }

    private func row(_ name: String, _ value: String, _ color: Color) -> some View {
        GridRow {
            Text(name).foregroundStyle(Theme.dim)
            Text(value).fontWeight(.semibold).foregroundStyle(color)
        }
        .accessibilityElement(children: .combine)
    }
}
