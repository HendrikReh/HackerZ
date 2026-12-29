import HackerZContent
import HackerZCore
import SwiftUI

// What is written on the things in the flat. All of it is drawn at a fixed size and then put onto the thing in perspective,
// so it is large, and there is little of it.

/// Over the network on the large screen: where the next run goes.
struct WayIn: View {
    let session: Session

    var body: some View {
        let job = session.scenario, isLead = job.inquiry != nil, accent = isLead ? Theme.violet : Theme.cyan
        VStack(spacing: 0) {
            HStack {
                Text("\(Session.label(session.state.version))  /  \(isLead ? "NOBODY PAYS FOR THIS" : job.title.uppercased())").foregroundStyle(accent)
                Spacer()
                Text("DAY \(session.state.day)").foregroundStyle(Theme.dim)
            }
            .font(.system(size: 17, weight: .medium, design: .monospaced)).kerning(1)
            .padding(.horizontal, 26).padding(.top, 20)
            if session.course == nil {
                let lab = session.state.workshop
                HStack {
                    Text(lab.pet.map { $0.name + "   " + $0.gesture } ?? "Faint signal under CPU cover   /   Workshop")
                    Spacer()
                    if lab.home.visit == .knocking || lab.home.visit == .talking { Text("Courier at gate").foregroundStyle(Theme.amber) }
                }.font(.system(size: 16, design: .monospaced)).padding(.horizontal, 26).padding(.top, 10)
            }
            Spacer()
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(job.target.uppercased()).font(.system(size: 38, weight: .black, design: .monospaced)).foregroundStyle(Theme.text)
                        .shadow(color: accent.opacity(0.7), radius: 12).lineLimit(1).minimumScaleFactor(0.6)
                    Text(note).font(.system(size: 17, design: .monospaced)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 20)
                Button { session.jackIn() } label: {
                    HStack(spacing: 14) { Text("ENTER"); Image(systemName: "chevron.right") }
                        .font(.system(size: 22, weight: .heavy, design: .monospaced)).foregroundStyle(Theme.background)
                        .padding(.horizontal, 26).padding(.vertical, 13)
                        .background(isOpen ? Theme.green : Theme.dim.opacity(0.5))
                        .shadow(color: Theme.green.opacity(isOpen ? 0.6 : 0), radius: 14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!isOpen)
                .accessibilityLabel("Enter \(job.target)")
            }
            .padding(.horizontal, 26).padding(.bottom, 20).padding(.top, 60)
            .background(LinearGradient(colors: [.clear, Theme.background.opacity(0.85)], startPoint: .top, endPoint: .bottom))
        }
    }

    private var isOpen: Bool { session.course == nil || session.isReadyToPractise }

    private var note: String {
        let job = session.scenario
        if let echo = session.game.echo { return "\(Session.label(echo.version)) is still lying at \(session.resting(echo))" }
        if job.inquiry != nil { return session.progress(of: job).replacing(job.target + ". ", with: "") }
        if job.isPractice { return "Practice. Nothing in there is real." }
        if let day = session.state.career.done[job.id] { return "Done on day \(day). They still have locks." }
        return job.terms.map { "\($0.credits.inCredits) and \($0.reputation) reputation" } ?? "What Marrow really wants"
    }
}

/// The frame of everything on the small screens.
private struct SmallScreen<Content: View>: View {
    let title: String, note: String, accent: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).foregroundStyle(accent)
                Spacer()
                Text(note).foregroundStyle(accent.opacity(0.75))
            }
            .font(.system(size: 15, weight: .semibold, design: .monospaced)).kerning(1)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(accent.opacity(0.13))
            content.padding(.horizontal, 16)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(LinearGradient(colors: [accent.opacity(0.07), accent.opacity(0.02)], startPoint: .top, endPoint: .bottom))
    }
}

/// On the left: what the world wants from you.
struct WorldScreen: View {
    let session: Session
    @State private var index = 0

    var body: some View {
        SmallScreen(title: "CITY WIRE", note: "DAY \(session.state.day)", accent: Theme.amber) {
            VStack(alignment: .leading, spacing: 12) {
                Text(news.isEmpty ? "Nothing new in Kessel." : news[index % news.count])
                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.text).lineSpacing(1)
                    .lineLimit(4).minimumScaleFactor(0.75)
                    .frame(height: 104, alignment: .topLeading)
                    .id(index).transition(.opacity)
                Rectangle().fill(Theme.amber.opacity(0.3)).frame(height: 1)
                if let mail {
                    HStack(spacing: 10) {
                        Image(systemName: isNew ? "envelope.badge" : "envelope").foregroundStyle(isNew ? Theme.green : Theme.dim)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(mail.title).fontWeight(.semibold).foregroundStyle(isNew ? Theme.green : Theme.text)
                            Text(mail.sender).font(.system(size: 14, design: .monospaced)).foregroundStyle(Theme.dim)
                        }
                        .lineLimit(1)
                    }
                    .font(.system(size: 17, design: .monospaced))
                }
            }
        }
        .task(id: news) {
            index = 0
            guard news.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                withAnimation(.easeInOut(duration: 0.5)) { index += 1 }
            }
        }
    }

    /// The last day that has news, for games that go on longer than the war.
    private var news: [String] {
        let day = session.main.news.map(\.day).filter { $0 <= session.state.day }.max() ?? 1
        return session.game.headlines + session.main.news.filter { $0.day == day }.map(\.text)
    }

    private var unread: Scenario.Document? { session.state.library.last { !session.state.read.contains($0) }.flatMap(session.game.document) }
    private var isNew: Bool { unread != nil }
    private var mail: Scenario.Document? {
        unread ?? session.state.library.reversed().compactMap(session.game.document).first { $0.place == "inbox" }
    }
}

/// On the right: what you would take with you.
struct DeckScreen: View {
    let session: Session

    var body: some View {
        let deck = session.state.deck
        SmallScreen(title: "PROGRAMS", note: "DISK \(session.game.diskUsed)/\(session.game.disk)", accent: Theme.cyan) {
            VStack(alignment: .leading, spacing: 7) {
                if deck.isEmpty {
                    Text("The disk is empty.").font(.system(size: 21, weight: .semibold)).foregroundStyle(Theme.text)
                    Text("Nobody goes in with bare hands.").font(.system(size: 16, design: .monospaced)).foregroundStyle(Theme.dim)
                }
                ForEach(deck.prefix(deck.count > 6 ? 5 : 6)) { program in
                    let known = session.state.familiarity(program)
                    HStack(spacing: 9) {
                        Image(systemName: Part(program.payload).symbol).foregroundStyle(program.payload.color).frame(width: 22)
                        Text(program.name).foregroundStyle(Theme.text)
                        Spacer(minLength: 6)
                        if known > .unknown { Circle().fill(known.color).frame(width: 9, height: 9) }
                    }
                    .font(.system(size: 17, weight: .medium, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.7)
                }
                if deck.count > 6 { Text("and \(deck.count - 5) more").font(.system(size: 15, design: .monospaced)).foregroundStyle(Theme.dim) }
            }
        }
    }
}

/// On the glass of the deck: the machine you have put together.
struct DeckPlate: View {
    let game: Game

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            row("CPU", lit: game.state.hardware.cores, of: 4, Theme.green)
            row("MEM", lit: game.state.hardware.memory, of: 12, Theme.cyan)
            row("DISK", lit: game.diskUsed, of: game.disk, Theme.amber)
            if let layout = game.state.workshop.home.layout {
                Text("ARCHIVE \(layout.archive)   GATE \(layout.gate)   \(layout.feed.label)").font(.system(size: 18, design: .monospaced)).foregroundStyle(Theme.cyan)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func row(_ name: String, lit: Int, of all: Int, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Text(name).font(.system(size: 25, weight: .bold, design: .monospaced)).foregroundStyle(color.opacity(0.85)).frame(width: 84, alignment: .leading)
            ForEach(0..<max(all, lit), id: \.self) { index in
                Rectangle().fill(color.opacity(index < lit ? 0.95 : 0.13)).frame(maxWidth: 62).frame(height: 24)
                    .shadow(color: color.opacity(index < lit ? 0.9 : 0), radius: 7)
            }
        }
    }
}

/// Z's own handwriting: what to do on the left, what must not be forgotten on the right.
struct Notebook: View {
    let session: Session
    private static let ink = Color(red: 0.09, green: 0.075, blue: 0.16)

    var body: some View {
        HStack(alignment: .top, spacing: 30) {
            page("Tonight") {
                if session.course != nil { Text("Listen to Marrow.") }
                ForEach(session.errands.prefix(4), id: \.self) { errand in
                    HStack(alignment: .firstTextBaseline, spacing: 8) { Text("–"); Text(session.words(for: errand)) }
                }
            }
            if let lead = session.leads.last(where: { session.game.isOffered($0) && session.solved($0) == nil }), let inquiry = lead.inquiry {
                page(inquiry.title) {
                    Text(inquiry.question)
                    let facts = session.game.facts(of: lead).count
                    Text(facts == 0 ? "I know nothing." : facts == 1 ? "One fact." : "\(facts) facts so far.")
                }
            } else {
                page("Still mine") {
                    ForEach(session.scenario.memories) { memory in
                        Text(memory.title).strikethrough(!session.state.memories.contains(memory.id), color: Self.ink).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .padding(.horizontal, 26).padding(.vertical, 22)
        .foregroundStyle(Self.ink.opacity(0.88))
    }

    private func page(_ title: String, @ViewBuilder _ lines: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.custom("Noteworthy-Bold", size: 42)).underline()
            lines().font(.custom("Noteworthy-Bold", size: 34))
        }
        .lineSpacing(-4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
