import HackerZCore
import SwiftUI

/// Where the next run can go.
struct JobsPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "Jobs", accent: Theme.green) {
            ScrollView {
                let leads = session.leads.filter(session.game.isOffered)
                VStack(alignment: .leading, spacing: 9) {
                    Text("Every night in there costs a day. Whatever else you carry out is paid for as well.")
                        .font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    Columns {
                        if !leads.isEmpty { heading("Somebody pays you to go there", Theme.green) }
                        ForEach([session.main] + session.jobs, id: \.id) { JobCard(session: session, job: $0) }
                    } second: {
                        if !leads.isEmpty {
                            heading("Nobody pays you to go there", Theme.violet)
                            ForEach(leads, id: \.id) { LeadCard(session: session, lead: $0) }
                        }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func heading(_ text: String, _ color: Color) -> some View {
        Text(text).font(Theme.heading).foregroundStyle(color).padding(.top, 4).accessibilityAddTraits(.isHeader)
    }
}

/// Side by side if there is room for it, otherwise one below the other.
struct Columns<First: View, Second: View>: View {
    @ViewBuilder let first: First
    @ViewBuilder let second: Second
    @State private var width: CGFloat = 0

    var body: some View {
        let isWide = width >= 860
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 9))
        layout {
            VStack(alignment: .leading, spacing: 9) { first }.frame(maxWidth: isWide ? .infinity : 760, alignment: .leading)
            VStack(alignment: .leading, spacing: 9) { second }.frame(maxWidth: isWide ? .infinity : 760, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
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
        if job.isMain && isDone { return "\(job.target). Delivered. Revisit your ending under Workshop → City." }
        if job.id == "pawnshop" && session.state.city.stale { return "\(job.target). Old map. Recheck the directory on entry." }
        guard let terms = job.terms else { return "\(job.target). What Marrow really wants. The story ends with it." }
        if isDone { return "\(job.target). Done on day \(session.state.career.done[job.id] ?? 0)." }
        return "\(job.target). \(terms.credits.inCredits) and \(terms.reputation) reputation, \(terms.bonus) more if nobody sees you."
    }
}

private struct LeadCard: View {
    let session: Session
    let lead: Scenario

    var body: some View {
        let isChosen = session.scenario.id == lead.id
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(lead.inquiry?.question ?? lead.title).font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(isChosen ? Theme.violet : Theme.text)
                Text(session.progress(of: lead)).font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                ForEach(session.game.knownLoot(in: lead)) { loot in
                    Text("Still there: \(loot.name), \(loot.worth.inCredits)").font(Theme.small).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
                }
                if let echo = session.state.echo, echo.job == lead.id {
                    Text("\(Session.label(echo.version)) is still lying there.").font(Theme.small).foregroundStyle(Theme.violet)
                }
            }
            Spacer(minLength: 8)
            Button("Case Book") { session.open(.cases) }.buttonStyle(NeonButton(color: Theme.dim))
            if isChosen {
                Label("Next", systemImage: "location.fill").font(Theme.heading).foregroundStyle(Theme.violet).padding(.vertical, 7)
            } else {
                Button("Go There") { session.choose(lead) }.buttonStyle(NeonButton(color: Theme.violet)).accessibilityLabel("Go to \(lead.target)")
            }
        }
        .padding(12)
        .background(isChosen ? Theme.violet.opacity(0.07) : Theme.background.opacity(0.55))
        .overlay { Rectangle().strokeBorder(isChosen ? Theme.violet.opacity(0.7) : Theme.line.opacity(0.7), lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }
}

/// What last night was worth.
struct ReceiptCard: View {
    let session: Session
    let payday: Payday

    var body: some View {
        Panel(title: payday.job != nil ? "Job done" : payday.haul + payday.places > 0 ? "You got out" : "This morning", accent: Theme.green) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 5) {
                if payday.pay > 0 { row(job?.title ?? "The job", credits: payday.pay) }
                if payday.haul > 0 { row("What you carried", credits: payday.haul) }
                if payday.tips > 0 { row("What you told", credits: payday.tips) }
                if payday.fame > 0 { row(payday.tips == 0 && payday.job != nil ? "For the job" : payday.job == nil ? "You were right" : "For the job, and for being right", reputation: payday.fame) }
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
