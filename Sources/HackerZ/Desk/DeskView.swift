import HackerZCore
import SwiftUI

/// Home. Nothing here costs time, except sleeping.
struct DeskView: View {
    @Bindable var session: Session
    @Environment(Stage.self) private var stage

    var body: some View {
        GeometryReader { space in desk(Enlarged<EmptyView>.scale(in: space.size)) }
    }

    private func desk(_ scale: CGFloat) -> some View {
        VStack(spacing: 12) {
            header
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 12) {
                    FilesPanel(session: session)
                    MemoriesPanel(session: session).lit(session.isLit(.memories))
                }
                .frame(width: 290)
                VStack(spacing: 12) {
                    // In a tall window the tutor stays close to what you are reading.
                    ReaderPanel(session: session).frame(maxHeight: isPractice ? 440 : .infinity)
                    CoachCard(session: session, scale: scale)
                }
                .frame(maxHeight: .infinity, alignment: .top)
                WorkbenchPanel(session: session)
                    .frame(width: 400)
            }
            NewsTicker(news: session.scenario.news.filter { $0.day == newsDay }.map(\.text))
        }
        .padding(14)
        .confirmationDialog("Jack in without a single program?", isPresented: $session.asksToGoUnarmed) {
            Button("Jack In Anyway") { session.perform(.jackIn) }
            Button("Stay at the Desk", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("You can walk, read and leave. You can't open locks, stop ICE or take the record. Build programs at the workbench on the right.")
        }
    }

    /// The last day that has news, for games that go on longer than the war.
    private var newsDay: Int {
        session.scenario.news.map(\.day).filter { $0 <= session.state.day }.max() ?? 1
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text("HACKER\(Text("Z").foregroundStyle(Theme.cyan))").font(.system(size: 24, weight: .black, design: .monospaced))
            Text(Session.label(session.state.version)).font(Theme.title).foregroundStyle(Theme.cyan)
                .help("Your version. It goes up when you die.")
            Text("Day \(session.state.day), \(weekday)").foregroundStyle(Theme.dim)
            if let problem = session.saveProblem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.red) }
            Spacer()
            if !isPractice {
                Button("Start Screen") { stage.goToStart() }
                    .buttonStyle(NeonButton(color: Theme.dim))
                    .help("Your game is saved.")
            }
            Button("Sleep a Day") { session.perform(.sleep) }
                .buttonStyle(NeonButton())
                .help("The ICE forgets \(Balance.forgottenPerDay) uses of every part, flagged badges work again, and there may be mail. But the clinic gets more guards as the days go by.")
                .disabled(isPractice)
            Button { session.jackIn() } label: { Label("Jack In to \(session.scenario.target)", systemImage: "bolt.horizontal") }
                .buttonStyle(NeonButton(color: Theme.green))
                .keyboardShortcut(.return, modifiers: .command)
                .help("⌘↩")
                .lit(session.isLit(.jackIn))
                .disabled(isPractice && !isReadyToPractise)
        }
    }

    private var isPractice: Bool { session.course != nil }

    /// Nobody goes in without what the lessons in there are about.
    private var isReadyToPractise: Bool { session.game.isPackedForPractice && session.trouble == nil }

    private var weekday: String {
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][(session.state.day - 1) % 7]
    }
}

struct FilesPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "Files") {
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    section("Inbox", documents { $0.place == "inbox" })
                    section("Stolen", documents { $0.place != "inbox" })
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxHeight: .infinity)
    }

    /// Newest first.
    private func documents(_ belongs: (Scenario.Document) -> Bool) -> [Scenario.Document] {
        session.state.library.reversed().compactMap(session.scenario.document).filter(belongs)
    }

    @ViewBuilder private func section(_ title: String, _ documents: [Scenario.Document]) -> some View {
        Text(title).font(Theme.small).foregroundStyle(Theme.dim).padding(.top, 6)
        if documents.isEmpty { Text("Nothing yet.").font(Theme.small).foregroundStyle(Theme.dim).padding(.vertical, 4) }
        ForEach(documents) { document in
            let isNew = !session.state.read.contains(document.id)
            let isOpen = session.openDocument == document.id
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
        }
    }
}

private struct MemoriesPanel: View {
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
                    Text("\(Session.label(echo.version)) is still lying at \(session.name(echo.node))\(echo.memory.map { ", holding \"\(session.memoryTitle($0))\"" } ?? ""). Get there before you die again.")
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

    private var document: Scenario.Document? { session.openDocument.flatMap(session.scenario.document) }
}

private struct NewsTicker: View {
    let news: [String]
    @State private var index = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Text("KESSEL TODAY").font(Theme.heading).kerning(1.5).foregroundStyle(Theme.amber)
            Text(news.isEmpty ? "" : news[index % news.count]).font(Theme.small).lineLimit(1)
                .id(index)
                .transition(reduceMotion ? .opacity : .push(from: .bottom))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Theme.panel)
        .overlay { Rectangle().strokeBorder(Theme.line, lineWidth: 1) }
        .clipped()
        .help(news.joined(separator: "\n"))
        .task(id: news) {
            index = 0
            guard news.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(8))
                withAnimation(.easeInOut(duration: 0.4)) { index += 1 }
            }
        }
    }
}
