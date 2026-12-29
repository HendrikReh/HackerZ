import HackerZCore
import SwiftUI

/// Everything there is to read, newest first.
struct FilesPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "Files") {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    // In there, what you have just taken matters more than your mail.
                    if session.shownPhase == .run { stolen; inbox } else { inbox; stolen }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var inbox: some View { section("Inbox", documents { $0.place == "inbox" }) }

    /// Where you are, or are about to go, comes first.
    private var stolen: some View {
        ForEach(houses, id: \.id) { house in
            let papers = Set(house.documents.map(\.id))
            section(houses.count > 1 ? "Stolen, \(house.target)" : "Stolen", documents { $0.place != "inbox" && papers.contains($0.id) })
        }
    }

    /// Every house you have papers from, and the one that is next.
    private var houses: [Scenario] {
        let all = [session.scenario] + ([session.main] + session.jobs + session.leads).filter { $0.id != session.scenario.id }
        return all.filter { house in
            house.id == session.scenario.id || house.documents.contains { $0.place != "inbox" && session.state.library.contains($0.id) }
        }
    }

    /// Newest first.
    private func documents(_ belongs: (Scenario.Document) -> Bool) -> [Scenario.Document] {
        session.state.library.reversed().compactMap(session.game.document).filter(belongs)
    }

    @ViewBuilder private func section(_ title: String, _ documents: [Scenario.Document]) -> some View {
        Text(title).font(Theme.small).foregroundStyle(Theme.dim).padding(.top, 6)
        if documents.isEmpty { Text("Nothing yet.").font(Theme.small).foregroundStyle(Theme.dim).padding(.vertical, 4) }
        ForEach(documents) { document in
            let isNew = !session.state.read.contains(document.id)
            let isOpen = session.openDocument == document.id && (session.shownPhase == .run || session.leftTab == .files)
            Button { session.openDocument = document.id } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Circle().fill(isNew ? Theme.green : .clear).frame(width: 6, height: 6)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(document.title).fontWeight(isNew ? .bold : .regular).lineLimit(1)
                        Text(document.sender).font(Theme.small).foregroundStyle(Theme.dim).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 5).padding(.horizontal, 6)
                .background(isOpen ? Theme.cyan.opacity(0.14) : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .lit(session.isLit(.document(document.id)), margin: 0)
            .accessibilityLabel("\(document.title), from \(document.sender)\(isNew ? ", unread" : "")")
            .accessibilityIdentifier(Navigator.first, isEnabled: isOpen && session.course == nil && session.shownPhase == .run)
        }
    }
}

struct MemoriesPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "What you remember", accent: Theme.violet) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(session.scenario.memories) { memory in
                    let isKept = session.state.memories.contains(memory.id)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(memory.title).strikethrough(!isKept)
                        Text(isKept ? memory.effect : "gone").font(Theme.small).foregroundStyle(Theme.dim)
                    }
                    .opacity(isKept ? 1 : 0.55)
                    .help(isKept ? memory.text : "")
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(memory.title). \(isKept ? memory.effect : "Forgotten")")
                }
                if let echo = session.state.echo {
                    let haul = session.game.worth(echo.haul.loot)
                    Text("\(Session.label(echo.version)) is still lying at \(session.resting(echo))\(echo.memory.map { ", holding \"\(session.memoryTitle($0))\"" } ?? "")\(haul > 0 ? " and \(haul.inCredits)" : ""). Get there before you die again.")
                        .font(Theme.small).foregroundStyle(Theme.violet).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct ReaderPanel: View {
    let session: Session

    var body: some View {
        Panel(title: document?.sender ?? "Nothing open") {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let document {
                        Text(document.title).font(Theme.title)
                        Prose(text: document.body)
                        if let job {
                            let isLead = job.inquiry != nil
                            Button(isLead ? "Look Into It" : "Take This Job") { session.choose(job) }.buttonStyle(NeonButton(color: isLead ? Theme.violet : Theme.green))
                        }
                    } else {
                        Text("Pick a file on the left.").foregroundStyle(Theme.dim)
                    }
                }
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(session.openDocument)
        }
        .frame(maxHeight: .infinity)
        .onChange(of: session.openDocument, initial: true) { _, open in open.map(session.markAsRead) }
    }

    private var document: Scenario.Document? { session.openDocument.flatMap(session.game.document) }

    /// The job this mail is about, as long as there is something left to decide.
    private var job: Scenario? {
        guard session.shownPhase == .desk, let document, document.place == "inbox" else { return nil }
        return (session.jobs + session.leads).first { job in
            job.documents.contains { $0.id == document.id } && (job.inquiry != nil ? session.solved(job) == nil : !session.game.isDone(job)) && session.state.job != job.id && session.game.isOffered(job)
        }
    }
}

/// What the city has been told so far.
struct NewsPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "City Wire", accent: Theme.amber) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let yours = session.game.headlines
                    if !yours.isEmpty { day("This morning", yours, Theme.green) }
                    ForEach(days, id: \.self) { number in
                        day(number == days.first ? "Day \(number), the latest" : "Day \(number)", session.main.news.filter { $0.day == number }.map(\.text), Theme.amber)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var days: [Int] { Set(session.main.news.map(\.day)).filter { $0 <= session.state.day }.sorted(by: >) }

    private func day(_ title: String, _ news: [String], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.heading).foregroundStyle(color).accessibilityAddTraits(.isHeader)
            ForEach(news, id: \.self) { Text($0).font(Theme.prose).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
        }
    }
}
