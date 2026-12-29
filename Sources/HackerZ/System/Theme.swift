import HackerZCore
import SwiftUI

enum Theme {
    static let background = Color(red: 0.012, green: 0.02, blue: 0.04)
    static let panel = Color(red: 0.03, green: 0.055, blue: 0.085)
    static let line = Color(red: 0.13, green: 0.3, blue: 0.38)
    static let text = Color(red: 0.82, green: 0.91, blue: 0.95)
    static let dim = Color(red: 0.52, green: 0.66, blue: 0.73)
    static let cyan = Color(red: 0.25, green: 0.88, blue: 1)
    static let amber = Color(red: 1, green: 0.72, blue: 0.25)
    static let red = Color(red: 1, green: 0.36, blue: 0.34)
    static let green = Color(red: 0.42, green: 0.95, blue: 0.62)
    /// What you have found out yourself.
    static let blue = Color(red: 0.45, green: 0.66, blue: 1)
    static let violet = Color(red: 0.77, green: 0.6, blue: 1)
    /// Belongs to the tutorial alone.
    static let pink = Color(red: 1, green: 0.45, blue: 0.75)

    static let body = Font.system(size: 13, design: .monospaced)
    static let small = Font.system(size: 11.5, design: .monospaced)
    static let heading = Font.system(size: 12, weight: .semibold, design: .monospaced)
    static let title = Font.system(size: 20, weight: .bold, design: .monospaced)
    static let prose = Font.system(size: 14.5, design: .serif)
}

extension Int {
    /// Money, everywhere in the game.
    var inCredits: String { formatted(.number.locale(Locale(identifier: "en_US"))) + " cr" }
}

extension String {
    var capitalizedAtStart: String { prefix(1).uppercased() + dropFirst() }
}

extension Rank {
    /// What they call you.
    var name: String {
        switch self {
        case .nobody: "Nobody"
        case .rumour: "Rumour"
        case .name: "Name"
        case .legend: "Legend"
        }
    }
}

extension Ware {
    var name: String {
        switch self {
        case .disk: "Disk"
        case .cores: "Processor"
        case .gpu: "Graphics"
        case .memory: "Memory"
        case .nightcap, .longArm, .sleepwalker: program?.name ?? ""
        }
    }

    var symbol: String {
        switch self {
        case .disk: "internaldrive"
        case .cores: "cpu"
        case .gpu: "square.grid.3x3"
        case .memory: "memorychip"
        case .nightcap, .longArm, .sleepwalker: program.map { Part($0.payload).symbol } ?? "questionmark"
        }
    }

    /// What it is good for.
    var pitch: String {
        switch self {
        case .disk: "Room for more programs."
        case .cores: "Everything that computes is done sooner. Breakers most of all."
        case .gpu: "Runs apprentices. More cores finish lessons sooner."
        case .memory: "More programs run at the same time."
        case .nightcap: "Waits for ICE and puts it to sleep, wherever you are by then."
        case .longArm: "Copies from the next node, without going there."
        case .sleepwalker: "Goes on breaking while you are somewhere else."
        }
    }
}

extension Familiarity {
    var color: Color {
        switch self {
        case .unknown: Theme.green
        case .noted: Theme.amber
        case .profiled: Theme.red
        case .blocked: Theme.dim
        }
    }

    var label: String {
        switch self {
        case .unknown: "unknown"
        case .noted: "noted ×1.5"
        case .profiled: "profiled ×2.25"
        case .blocked: "blocked"
        }
    }
}

extension Part {
    var name: String { word.capitalized }

    var symbol: String {
        switch self {
        case .breaker: "hammer"
        case .leech: "drop"
        case .lull: "moon.zzz"
        case .surveyor: "scope"
        case .bare: "eye"
        case .mirror: "person.crop.rectangle"
        case .drift: "wind"
        case .direct: "arrow.right"
        case .delayed: "pin"
        case .relay: "arrow.triangle.swap"
        }
    }

    var explanation: String {
        switch self {
        case .breaker: "Opens locks, one after the other. Hard work for the CPU."
        case .leech: "Copies data. The only way to take anything with you. Can wait behind a Breaker."
        case .lull: "Keeps a node quiet for a while: ICE there sleeps, and nobody hears your programs."
        case .surveyor: "Looks into a place before you do, where nobody has shown you around. A planted one stays and watches it."
        case .bare: "No mask. Loud, and they learn the payload twice as quickly."
        case .mirror: "Poses as staff. Needs a badge that holds. Useless where staff never go."
        case .drift: "Less than half the noise, half as much work again. Lulls end sooner."
        case .direct: "From next door, and stops if you walk away. A Leech has to be on the spot."
        case .delayed: "Keeps running when you walk away. A planted Lull waits for ICE."
        case .relay: "Reaches one node further, for a little more work."
        }
    }
}

extension Payload {
    var color: Color {
        switch self {
        case .breaker: Theme.amber
        case .leech: Theme.green
        case .lull: Theme.violet
        case .surveyor: Theme.blue
        }
    }
}

extension Program {
    var name: String {
        if circuit != nil { return "Scope #\(id)" }
        return [mask == .bare ? nil : Part(mask).name, delivery == .direct ? nil : Part(delivery).name, Part(payload).name]
            .compactMap { $0 }.joined(separator: " ")
    }
}

/// Enlarges a whole screen in a large window, so that it fills it as well as in a normal one.
struct Enlarged<Content: View>: View {
    /// Gets the size of the window and how much everything is enlarged.
    @ViewBuilder let content: (CGSize, CGFloat) -> Content

    /// How much larger things may be in a window of this size.
    nonisolated static func scale(in size: CGSize) -> CGFloat { min(1.8, max(1, min(size.width / 1360, size.height / 850))) }

    var body: some View {
        GeometryReader { space in
            let scale = Self.scale(in: space.size)
            content(space.size, scale)
                .frame(width: space.size.width / scale, height: space.size.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: space.size.width, height: space.size.height, alignment: .topLeading)
        }
    }
}

/// Enlarges one part of a screen and makes room for it.
struct Magnified: Layout {
    let scale: CGFloat

    static func view(_ scale: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
        Magnified(scale: scale) { content().scaleEffect(scale, anchor: .topLeading) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width.map { $0 / scale }, height: proposal.height.map { $0 / scale })) ?? .zero
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width / scale, height: bounds.height / scale))
    }
}

/// A framed area with a heading.
struct Panel<Content: View>: View {
    let title: String
    var accent = Theme.cyan
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).font(Theme.heading).kerning(1.5).foregroundStyle(accent)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel.opacity(0.92))
        .overlay(alignment: .topLeading) { Rectangle().fill(accent).frame(width: 26, height: 2) }
        .overlay { Rectangle().strokeBorder(Theme.line, lineWidth: 1) }
    }
}

extension EnvironmentValues {
    @Entry var panelZoom: CGFloat = 1
}

struct NeonButton: ButtonStyle {
    @Environment(\.panelZoom) private var zoom
    var color = Theme.cyan
    var isLarge = false
    /// The one that nearly everybody wants.
    var isFilled = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let isSolid = isFilled && isEnabled ? !configuration.isPressed : configuration.isPressed
        configuration.label
            .font(.system(size: (isLarge ? 16 : 12) * zoom, weight: isLarge ? .bold : .semibold, design: .monospaced))
            .padding(.horizontal, isLarge ? 22 : 12)
            .padding(.vertical, isLarge ? 11 : 7)
            .foregroundStyle(isEnabled ? (isSolid ? Theme.background : color) : Theme.dim.opacity(0.7))
            .background(isSolid ? color : color.opacity(isEnabled ? 0.12 : 0.03))
            .overlay { Rectangle().strokeBorder(isEnabled ? color.opacity(0.8) : Theme.line.opacity(0.6), lineWidth: 1) }
            .contentShape(Rectangle())
    }
}

/// The small part of Markdown the documents use: paragraphs, lists and tables, with bold and italics.
struct Prose: View {
    let text: String

    private enum Block { case paragraph(String), item(String, String), table([[String]]) }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let text): Text(inline(text)).fixedSize(horizontal: false, vertical: true)
                case .item(let mark, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(mark).foregroundStyle(Theme.cyan)
                        Text(inline(text)).fixedSize(horizontal: false, vertical: true)
                    }
                case .table(let rows):
                    Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 6) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            GridRow { ForEach(Array(row.enumerated()), id: \.offset) { _, cell in Text(inline(cell)) } }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .font(Theme.prose)
        .lineSpacing(4)
        .textSelection(.enabled)
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }

    private var blocks: [Block] {
        text.components(separatedBy: "\n\n").flatMap { chunk -> [Block] in
            let lines = chunk.split(separator: "\n").map(String.init)
            if lines.first?.hasPrefix("|") == true {
                let rows = lines.filter { !$0.contains("---") }.map { line in
                    line.split(separator: "|", omittingEmptySubsequences: false).dropFirst().dropLast()
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                }
                return [.table(rows)]
            }
            return lines.reduce(into: []) { result, line in
                if line.hasPrefix("- ") {
                    result.append(.item("–", String(line.dropFirst(2))))
                } else if let match = line.prefixMatch(of: #/(\d+)\.\s/#) {
                    result.append(.item("\(match.1).", String(line[match.range.upperBound...])))
                } else if case .paragraph(let before) = result.last {
                    result[result.count - 1] = .paragraph(before + " " + line)
                } else {
                    result.append(.paragraph(line))
                }
            }
        }
    }
}
