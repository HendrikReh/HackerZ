import HackerZCore
import SwiftUI

/// You are dead. Something has to stay behind.
struct FlatlineView: View {
    let session: Session

    var body: some View { Enlarged { _, _ in page } }

    private var page: some View {
        VStack(spacing: 24) {
            Text("FLATLINE").font(.system(size: 46, weight: .black, design: .monospaced)).kerning(8).foregroundStyle(Theme.red)
            Text("Something tall bends down to \(Session.label(session.state.version)) and is very gentle about it.\nThe backup is eleven hours old, and it doesn't quite fit any more. One thing has to stay behind.")
                .font(Theme.prose).multilineTextAlignment(.center).lineSpacing(5)
            if let echo = session.state.echo {
                Text("\(Session.label(echo.version)) was still lying at \(session.resting(echo))\(echo.memory.map { " with \"\(session.memoryTitle($0))\"" } ?? ""). That is lost now, for good.")
                    .foregroundStyle(Theme.violet)
            }
            if kept.isEmpty {
                Button("There is nothing left to take") { session.perform(.forget(nil)) }.buttonStyle(NeonButton(color: Theme.red, isLarge: true))
            } else {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(kept) { memory in MemoryCard(memory: memory) { session.perform(.forget(memory.id)) } }
                }
                .fixedSize(horizontal: false, vertical: true)
                Text("Reach your body, and you get it back\(session.game.haul > 0 ? ", with the \(session.game.haul.inCredits) it was carrying" : "").").font(Theme.small).foregroundStyle(Theme.dim)
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RadialGradient(colors: [Theme.red.opacity(0.16), .clear], center: .center, startRadius: 50, endRadius: 700))
    }

    private var kept: [Scenario.Memory] { session.scenario.memories.filter { session.state.memories.contains($0.id) } }
}

private struct MemoryCard: View {
    let memory: Scenario.Memory
    let forget: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(memory.title).font(Theme.heading).foregroundStyle(Theme.violet).fixedSize(horizontal: false, vertical: true)
            Text(memory.text).font(.system(size: 13, design: .serif)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Text(memory.effect).font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            Button("Forget", action: forget).buttonStyle(NeonButton(color: Theme.red))
                .accessibilityLabel("Forget \(memory.title)")
        }
        .padding(14)
        .frame(maxWidth: 230, maxHeight: .infinity, alignment: .leading)
        .background(Theme.panel)
        .overlay { Rectangle().strokeBorder(Theme.line, lineWidth: 1) }
    }
}

/// You have it. Who gets it?
struct VerdictView: View {
    let session: Session

    var body: some View { Enlarged { _, _ in page.frame(maxWidth: .infinity, maxHeight: .infinity) } }

    private var page: some View {
        HStack(alignment: .top, spacing: 14) {
            Panel(title: "You open it. Everybody does.", accent: Theme.violet) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let record = session.scenario.document(session.scenario.recordDocument) {
                            Text(record.title).font(Theme.title)
                            Prose(text: record.body)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("Who gets it?").font(Theme.title)
                ForEach(session.scenario.endings) { ending in
                    Button { session.perform(.deliver(ending.id)) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(ending.choice)
                                Spacer()
                                if let pay = ending.pays { Text(pay.inCredits).foregroundStyle(Theme.amber) }
                            }
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            Text(ending.hint).font(Theme.small).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(NeonButton(color: Theme.violet, isLarge: true))
                }
            }
            .frame(width: 400)
        }
        .padding(40)
        .frame(maxWidth: 1240, maxHeight: 760)
    }
}
