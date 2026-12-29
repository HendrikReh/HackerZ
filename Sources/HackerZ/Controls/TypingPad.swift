import HackerZControls
import SwiftUI

/// Letters to choose from, for whoever has to write something with a controller.
@Observable
final class TypingPad {
    enum Letter: Hashable {
        case text(String), space, delete, shift, complete, enter

        var label: String {
            switch self {
            case .text(let text): text
            case .space: "space"
            case .delete: "⌫"
            case .shift: "⇧"
            case .complete: "complete"
            case .enter: "↩"
            }
        }
    }

    fileprivate private(set) var rows: [[Letter]] = []
    fileprivate private(set) var row = 0
    fileprivate private(set) var column = 0
    fileprivate private(set) var isShifted = false
    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private weak var writer: NSTextView?
    /// Completes the word in the terminal. Nothing else does that.
    @ObservationIgnored private var complete: (() -> Void)?

    /// Only as long as somebody can still write there.
    var isOpen: Bool { panel?.parent != nil && writer?.window?.firstResponder === writer && writer != nil }

    func open(for writer: NSTextView, in window: NSWindow, complete: (() -> Void)?) {
        self.writer = writer
        self.complete = complete
        isShifted = false
        rows = ["1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm,./"].map { $0.map { .text(String($0)) } } + [[.shift, .space, .delete] + (complete == nil ? [] : [.complete]) + [.enter]]
        (row, column) = (1, 0)
        let panel = panel ?? Self.makePanel(for: self)
        self.panel = panel
        let size = panel.contentView?.fittingSize ?? CGSize(width: 520, height: 260)
        // Below the line it is about, or above if there is no room.
        let line = window.convertToScreen(writer.convert(writer.visibleRect, to: nil)), screen = window.screen?.visibleFrame ?? window.frame
        var corner = CGPoint(x: line.midX - size.width / 2, y: line.minY - size.height - 14)
        if corner.y < max(screen.minY, window.frame.minY) { corner.y = line.maxY + 14 }
        corner.x = min(max(corner.x, window.frame.minX + 8), window.frame.maxX - size.width - 8)
        panel.setFrame(CGRect(origin: corner, size: size), display: true)
        if panel.parent !== window {
            panel.parent?.removeChildWindow(panel)
            window.addChildWindow(panel, ordered: .above)
        }
    }

    /// Puts the letters away once their line has gone, or somebody has left it.
    func tidy() { if panel?.parent != nil, !isOpen { close() } }

    /// `andStop` also leaves the line. Otherwise one can go on with a real keyboard.
    func close(andStop: Bool = false) {
        guard let panel, let parent = panel.parent else { return }
        parent.removeChildWindow(panel)
        panel.orderOut(nil)
        if andStop, let writer, writer.window?.firstResponder === writer { writer.window?.makeFirstResponder(nil) }
        writer = nil
        complete = nil
    }

    func move(_ direction: Direction) {
        switch direction {
        case .left: column = (column + rows[row].count - 1) % rows[row].count
        case .right: column = (column + 1) % rows[row].count
        case .up, .down:
            // The last row has fewer and wider keys.
            let share = (Double(column) + 0.5) / Double(rows[row].count)
            row = (row + (direction == .down ? 1 : rows.count - 1)) % rows.count
            column = min(rows[row].count - 1, Int(share * Double(rows[row].count)))
        }
    }

    func press() { use(rows[row][column]) }

    fileprivate func use(_ letter: Letter) {
        guard let writer else { return }
        switch letter {
        case .text(let text):
            write(isShifted ? text.uppercased() : text)
            isShifted = false
        case .space: write(" ")
        case .delete: writer.deleteBackward(nil)
        case .shift: isShifted.toggle()
        case .complete: complete?()
        case .enter: writer.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        }
    }

    private func write(_ text: String) { writer?.insertText(text, replacementRange: writer?.selectedRange() ?? NSRange(location: NSNotFound, length: 0)) }

    private static func makePanel(for pad: TypingPad) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.isExcludedFromWindowsMenu = true
        panel.animationBehavior = .none
        panel.contentView = NSHostingView(rootView: Letters(pad: pad))
        return panel
    }

    private struct Letters: View {
        let pad: TypingPad

        var body: some View {
            VStack(spacing: 5) {
                ForEach(Array(pad.rows.enumerated()), id: \.offset) { row, letters in
                    HStack(spacing: 5) {
                        ForEach(Array(letters.enumerated()), id: \.offset) { column, letter in key(letter, isChosen: pad.row == row && pad.column == column) }
                    }
                }
            }
            .padding(12)
            .frame(width: 520)
            .background(Theme.panel)
            .overlay { Rectangle().strokeBorder(Theme.cyan.opacity(0.7), lineWidth: 1) }
            .preferredColorScheme(.dark)
            .accessibilityHidden(true)
        }

        private func key(_ letter: Letter, isChosen: Bool) -> some View {
            Text(pad.isShifted ? letter.label.uppercased() : letter.label).font(.system(size: 17, weight: .semibold, design: .monospaced))
                .foregroundStyle(isChosen ? Theme.background : letter == .shift && pad.isShifted ? Theme.cyan : Theme.text)
                .frame(maxWidth: .infinity).frame(height: 38)
                .background(isChosen ? Theme.cyan : Theme.background.opacity(0.8))
                .overlay { Rectangle().strokeBorder(Theme.line, lineWidth: 1) }
                .contentShape(Rectangle())
                .onTapGesture { pad.use(letter) }
        }
    }
}
