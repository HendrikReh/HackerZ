import HackerZCore
import SwiftUI

/// Everything you have found out about what nobody pays you for, and the people who would like to hear it.
struct CasePanel: View {
    let session: Session

    var body: some View {
        Panel(title: "Case book", accent: Theme.violet) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("The lost ferry").font(Theme.title)
                            Text(session.state.archive.lantern ? "Reconstruction recovered" : "Two accounts. One missing light.")
                                .foregroundStyle(Theme.dim)
                        }
                        Spacer()
                        Button("Museum") { session.openWorkshop(.archive) }.buttonStyle(NeonButton(color: Theme.violet))
                    }
                    ForEach(session.leads.filter(session.game.isOffered), id: \.id) { lead in
                        if let inquiry = lead.inquiry { CaseView(session: session, lead: lead, inquiry: inquiry) }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct CaseView: View {
    let session: Session
    let lead: Scenario
    let inquiry: Inquiry

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading
            Columns {
                section("What you know") { facts }
            } second: {
                section("What you would say") { statement }
                section("Who would like to hear it") {
                    Text("Everybody hears it once. What it was worth turns out the next morning.").font(Theme.small).foregroundStyle(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(session.game.listeners(of: lead)) { listener in ListenerRow(session: session, lead: lead, inquiry: inquiry, listener: listener) }
                }
                .padding(.top, 8)
            }
        }
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(inquiry.question).font(Theme.title)
                Text(session.progress(of: lead)).font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if session.scenario.id != lead.id {
                Button("Go There") { session.choose(lead) }.buttonStyle(NeonButton(color: Theme.violet)).accessibilityLabel("Go to \(lead.target)")
            }
        }
    }

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.heading).foregroundStyle(Theme.violet).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    // MARK: What you know

    @ViewBuilder private var facts: some View {
        let facts = session.game.facts(of: lead)
        if facts.isEmpty { Text("Nothing yet. Read what comes in, then go and look for yourself.").font(Theme.small).foregroundStyle(Theme.dim) }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(fact.time ?? "·").foregroundStyle(fact.time == nil ? Theme.dim : Theme.amber).frame(width: 44, alignment: .trailing).monospacedDigit()
                    Text(fact.text).font(.system(size: 13.5, design: .serif)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    Button { session.read(fact.from) } label: {
                        Text(session.game.document(fact.from)?.title ?? "").font(Theme.small).lineLimit(1).underline()
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.dim).frame(maxWidth: 190, alignment: .trailing)
                    .help("Read it again")
                }
                .padding(.vertical, 5)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.line.opacity(0.35)).frame(height: 1) }
            }
        }
    }

    // MARK: What you would say

    private var statement: some View {
        Flow(spacing: 6, lineSpacing: 8) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                switch piece {
                case .word(let text): Text(text).font(.system(size: 16, design: .serif)).padding(.vertical, 4)
                case .gap(let blank, let end): HStack(alignment: .firstTextBaseline, spacing: 1) { gap(blank); Text(end).font(.system(size: 16, design: .serif)) }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background.opacity(0.55))
        .overlay { Rectangle().strokeBorder(Theme.line.opacity(0.7), lineWidth: 1) }
    }

    private enum Piece { case word(String), gap(Inquiry.Blank, String) }

    /// Gaps stand alone, except for the comma or full stop behind them.
    private var pieces: [Piece] {
        inquiry.statement.split(separator: " ").map { part in
            guard part.hasPrefix("{"), let end = part.firstIndex(of: "}"), let blank = inquiry.blanks.first(where: { $0.id == part[part.index(after: part.startIndex)..<end] })
            else { return .word(String(part)) }
            return .gap(blank, String(part[part.index(after: end)...]))
        }
    }

    private func gap(_ blank: Inquiry.Blank) -> some View {
        let words = session.game.words(for: blank), chosen = words.first { $0.id == session.theory(lead)[blank.id] }
        return Menu {
            if words.isEmpty { Text("You have read of nobody and nothing that fits.") }
            ForEach(words) { word in Button(word.text) { session.think(blank.id, word.id, about: lead) } }
        } label: {
            Text(chosen?.text ?? blank.hint + "…").font(.system(size: 16, weight: .semibold, design: .serif))
        }
        .menuStyle(.button).buttonStyle(.plain).fixedSize()
        .foregroundStyle(chosen == nil ? Theme.dim : Theme.violet)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Theme.violet.opacity(chosen == nil ? 0.05 : 0.14))
        .overlay { Rectangle().strokeBorder(Theme.violet.opacity(chosen == nil ? 0.35 : 0.8), style: StrokeStyle(lineWidth: 1, dash: chosen == nil ? [4, 3] : [])) }
        .accessibilityLabel(chosen?.text ?? "Gap: \(blank.hint)")
    }
}

private struct ListenerRow: View {
    let session: Session
    let lead: Scenario
    let inquiry: Inquiry
    let listener: Inquiry.Listener

    var body: some View {
        let report = session.game.report(to: listener.id, about: lead)
        let action = Action.tell(listener.id, session.theory(lead))
        // Only the open case can be told, and changing that is not worth a click of its own.
        let objection = session.scenario.id == lead.id ? session.game.objection(to: action) : nil
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(listener.name).font(.system(size: 15, weight: .bold, design: .monospaced))
                if let report {
                    Text("Day \(report.day): \"\(inquiry.said(report.words))\"").font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    result(report)
                } else if let objection {
                    Text(objection).font(Theme.small).foregroundStyle(Theme.dim)
                }
            }
            Spacer(minLength: 8)
            if report == nil {
                Button("Their Mail") { session.openDocument = listener.from }.buttonStyle(NeonButton(color: Theme.dim))
                Button("Tell Them") { session.tell(listener, about: lead) }.buttonStyle(NeonButton(color: Theme.violet))
                    .disabled(objection != nil || session.isPlayingOut)
                    .accessibilityLabel("Tell \(listener.name)")
            }
        }
        .padding(12)
        .background(Theme.background.opacity(0.55))
        .overlay { Rectangle().strokeBorder(Theme.line.opacity(0.7), lineWidth: 1) }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func result(_ report: Report) -> some View {
        if let wasPaid = session.game.wasPaid(report), let headline = session.game.headline(of: report) {
            Text(headline).font(.system(size: 13.5, design: .serif)).fixedSize(horizontal: false, vertical: true)
            Text(wasPaid ? "They have paid \(listener.credits.inCredits)." : "They have not paid.").font(Theme.small).foregroundStyle(wasPaid ? Theme.amber : Theme.red)
        } else {
            Text("Tomorrow you will know what it was worth.").font(Theme.small).foregroundStyle(Theme.violet)
        }
    }
}

extension Inquiry {
    /// The statement with these words in its gaps.
    fileprivate func said(_ words: [String: String]) -> String {
        blanks.reduce(statement) { text, blank in
            text.replacingOccurrences(of: "{\(blank.id)}", with: blank.words.first { $0.id == words[blank.id] }?.text ?? "…")
        }
    }
}

/// Puts views next to each other like words, and starts a new line when there is no more room.
private struct Flow: Layout {
    let spacing: CGFloat, lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(subviews, proposal.width ?? .infinity)
        return CGSize(width: lines.map(\.width).max() ?? 0, height: lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, lines.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(subviews, bounds.width) {
            var x = bounds.minX
            for index in line.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (line.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    private func lines(_ subviews: Subviews, _ width: CGFloat) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var lines: [(items: [Int], width: CGFloat, height: CGFloat)] = []
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if let last = lines.last, last.width + spacing + size.width <= width {
                lines[lines.count - 1] = (last.items + [index], last.width + spacing + size.width, max(last.height, size.height))
            } else {
                lines.append(([index], size.width, size.height))
            }
        }
        return lines
    }
}
