import AppKit
import HackerZControls

/// Goes from one button to the next, for whoever has no pointer in their hand.
///
/// It uses what the window tells a screen reader: every button, its name and its place. So a page needs nothing
/// of its own to work with a controller, and dialogs and menus of the Mac work too.
final class Navigator {
    struct Item {
        enum Kind { case button, text, amount }
        let node: AnyObject
        let kind: Kind
        /// On the screen, counted from the top left.
        let frame: CGRect
        /// What it is about, to find it again after a change.
        let name: String
        /// The page wants you to begin here.
        let isFirst: Bool
        /// Takes something away.
        let isAside: Bool
        /// Whatever it can be scrolled out of.
        let area: NSScrollView?
        let clip: CGRect?

        /// What there is to see of it.
        var visible: CGRect { clip.map { frame.intersection($0) } ?? frame }
        var isVisible: Bool { !visible.isNull && visible.height > min(8, frame.height / 2) && visible.width > 4 }
    }

    /// Buttons with this name are where a page begins.
    static let first = "first"
    /// And these are left out, because there is a better way to them.
    static let skipped = "skipped"
    /// These take something away. Only a step to the side leads to them, so that nobody presses one while passing by.
    static let aside = "aside"

    private(set) var chosen: Item?
    private var place: String?
    /// Nobody has done anything here yet. The page may still be putting itself together.
    private var isFresh = false
    private var arrival = 0.0
    private let ring = Ring()
    /// Whether the window has been asked to describe itself.
    private var isListening = false

    var isOn: Bool { place != nil }

    // MARK: Where you are

    /// Looks at what is there now. A new place starts at its beginning, in an old one you stay where you are.
    func show(_ window: NSWindow, place: String) {
        listen(true)
        let items = items(in: window)
        if place != self.place {
            self.place = place
            chosen = nil
            isFresh = true
            arrival = CACurrentMediaTime()
        }
        chosen = (isFresh ? nil : find(chosen, among: items)) ?? begin(items, window)
        draw(in: window)
    }

    func hide() {
        guard isOn || isListening else { return }
        place = nil
        chosen = nil
        ring.hide()
        listen(false)
    }

    /// Something is on its way, so there is nothing to point at.
    func pause() { ring.hide() }

    /// SwiftUI only describes a window once somebody asks for it. It costs a little, so nobody does while a mouse is all it takes.
    private func listen(_ isOn: Bool) {
        guard isOn != isListening, !NSWorkspace.shared.isVoiceOverEnabled else { return }
        isListening = isOn
        // The attribute that screen readers set. The method for it is old, but there is no other from inside.
        let method = NSSelectorFromString("accessibilitySetValue:forAttribute:")
        if NSApp.responds(to: method) { NSApp.perform(method, with: isOn as NSNumber, with: "AXEnhancedUserInterface") }
    }

    private func find(_ old: Item?, among items: [Item]) -> Item? {
        guard let old else { return nil }
        if let same = items.first(where: { $0.node === old.node }) { return same }
        let namesakes = items.filter { $0.name == old.name && $0.kind == old.kind }
        let candidates = namesakes.isEmpty ? items.filter { $0.isVisible && !$0.isAside } : namesakes
        return Focus.nearest(to: CGPoint(x: old.frame.midX, y: old.frame.midY), among: candidates.map(\.frame)).map { candidates[$0] }
    }

    private func begin(_ items: [Item], _ window: NSWindow) -> Item? {
        if let first = items.first(where: { $0.isFirst && $0.isVisible }) { return first }
        // In a dialog, what Return would do.
        if let cell = window.defaultButtonCell, let item = items.first(where: { $0.node === cell || $0.node === cell.controlView }) { return item }
        // On a page with tabs, the one that is open.
        if let tab = items.first(where: { $0.isVisible && isOpenTab($0.node) }) { return tab }
        return items.filter { $0.isVisible && !$0.isAside }.min { ($0.frame.minY.rounded(), $0.frame.minX) < ($1.frame.minY.rounded(), $1.frame.minX) }
    }

    private func isOpenTab(_ node: AnyObject) -> Bool {
        // Several protocols have a method of this name, so the compiler would like to know which one.
        guard node.accessibilityRole?() == .radioButton, let node = node as? NSObject, node.responds(to: #selector(NSAccessibilityProtocol.accessibilityValue)) else { return false }
        return (node.perform(#selector(NSAccessibilityProtocol.accessibilityValue))?.takeUnretainedValue() as? NSNumber)?.boolValue == true
    }

    // MARK: Moving and pressing

    /// Returns whether there was somewhere to go.
    @discardableResult
    func move(_ direction: Direction, in window: NSWindow, place: String) -> Bool {
        let wasOn = chosen != nil && self.place == place
        show(window, place: place)
        // The first press only shows where you are.
        guard wasOn, let from = chosen else { return chosen != nil }
        isFresh = false
        if from.kind == .amount, direction == .left || direction == .right {
            _ = direction == .right ? from.node.accessibilityPerformIncrement?() : from.node.accessibilityPerformDecrement?()
            return true
        }
        let items = items(in: window)
        if from.isVisible {
            guard let next = next(from, direction, among: items) else { return false }
            chosen = next
        } else if let index = Focus.nearest(to: CGPoint(x: from.frame.midX, y: from.frame.midY), among: items.filter(\.isVisible).map(\.visible)) {
            // Somebody has scrolled away from it.
            chosen = items.filter(\.isVisible)[index]
        }
        if let chosen { reveal(chosen) }
        chosen = find(chosen, among: self.items(in: window))
        draw(in: window)
        return true
    }

    /// A list comes first, also the part of it that is out of sight. Then everything else you can see.
    private func next(_ from: Item, _ direction: Direction, among items: [Item]) -> Item? {
        let items = items.filter { direction == .left || direction == .right || !$0.isAside || from.isAside }
        let near = items.filter { $0.area != nil && $0.area === from.area }, far = items.filter { ($0.area == nil || $0.area !== from.area) && $0.isVisible }
        if let index = Focus.next(from: from.frame, direction, among: near.map(\.frame)) { return near[index] }
        return Focus.next(from: from.visible, direction, among: far.map(\.visible)).map { far[$0] }
    }

    /// Presses what is chosen. For a line of text it returns the view that wants to be written into.
    func press() -> NSView? {
        // A press in the first moment was meant for what was here before.
        guard let chosen, CACurrentMediaTime() - arrival > 0.4 else { return nil }
        isFresh = false
        if chosen.kind == .text { return (chosen.node as? NSCell)?.controlView ?? chosen.node as? NSView }
        // Not from in here: a menu or a dialog that opens now keeps its caller until it is closed.
        RunLoop.main.perform(inModes: [.common]) { MainActor.assumeIsolated { _ = chosen.node.accessibilityPerformPress?() } }
        return nil
    }

    // MARK: Scrolling

    private func reveal(_ item: Item) {
        guard let area = item.area, let clip = item.clip, let document = area.documentView else { return }
        let margin: CGFloat = 12
        var down: CGFloat = 0, right: CGFloat = 0
        if item.frame.minY < clip.minY + margin { down = item.frame.minY - clip.minY - margin } else if item.frame.maxY > clip.maxY - margin { down = min(item.frame.maxY - clip.maxY + margin, item.frame.minY - clip.minY - margin) }
        if item.frame.minX < clip.minX { right = item.frame.minX - clip.minX - margin } else if item.frame.maxX > clip.maxX { right = item.frame.maxX - clip.maxX + margin }
        if down != 0 || right != 0 { Self.scroll(area, document, right, down) }
    }

    /// Moves the largest thing in the window that can be scrolled.
    static func scroll(_ window: NSWindow, by points: CGFloat) {
        func areas(in view: NSView) -> [NSScrollView] { (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(areas) }
        let all = (window.contentView.map(areas) ?? []).filter { !$0.isHiddenOrHasHiddenAncestor && ($0.documentView?.frame.height ?? 0) > $0.contentView.bounds.height + 1 }
        guard let area = all.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }), let document = area.documentView else { return }
        scroll(area, document, 0, points)
    }

    private static func scroll(_ area: NSScrollView, _ document: NSView, _ right: CGFloat, _ down: CGFloat) {
        let clip = area.contentView
        var bounds = clip.bounds
        bounds.origin.x += right
        bounds.origin.y += document.isFlipped ? down : -down
        clip.scroll(to: clip.constrainBoundsRect(bounds).origin)
        area.reflectScrolledClipView(clip)
    }

    // MARK: What there is

    private static let kinds: [NSAccessibility.Role: Item.Kind] = [
        .button: .button, .popUpButton: .button, .menuButton: .button, .checkBox: .button, .radioButton: .button, .link: .button, .disclosureTriangle: .button,
        .textField: .text, .textArea: .text, .slider: .amount, .incrementor: .amount,
    ]

    private func items(in window: NSWindow) -> [Item] {
        var items: [Item] = []
        // Counted from the bottom of the first screen.
        let top = NSScreen.screens.first?.frame.height ?? 0
        func turned(_ frame: CGRect) -> CGRect { CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height) }
        let all = turned(window.frame)

        func walk(_ element: Any, _ area: NSScrollView?, _ clip: CGRect?) {
            let node = element as AnyObject
            guard let role = node.accessibilityRole?() as NSAccessibility.Role? else { return }
            if let kind = Self.kinds[role] {
                let id = node.accessibilityIdentifier?() as String? ?? ""
                guard id != Self.skipped, node.isAccessibilityEnabled?() ?? false, let frame = (node.accessibilityFrame?()).map(turned),
                      frame.width > 3, frame.height > 3, clip != nil || all.intersects(frame) else { return }
                // Some text cannot be written into, it can only be marked.
                if kind == .text, let view = (node as? NSCell)?.controlView ?? node as? NSView, (view as? NSTextField)?.isEditable == false || (view as? NSTextView)?.isEditable == false { return }
                items.append(Item(node: node, kind: kind, frame: frame, name: node.accessibilityLabel?() as String? ?? "", isFirst: id == Self.first, isAside: id == Self.aside, area: area, clip: clip))
                // Whatever is inside a button belongs to it.
                return
            }
            if role == .staticText || role == .image { return }
            var area = area, clip = clip
            if let scroll = node as? NSScrollView {
                area = scroll
                let own = turned(window.convertToScreen(scroll.contentView.convert(scroll.contentView.bounds, to: nil)))
                clip = clip.map { $0.intersection(own) } ?? own
            }
            for child in node.accessibilityChildren?() as [Any]? ?? [] { walk(child, area, clip) }
        }
        walk(window, nil, nil)
        // The three buttons at the top left are not part of the game.
        let chrome = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        return items.filter { item in !chrome.contains { $0 === item.node || $0.cell === item.node } }
    }

    // MARK: The ring

    private func draw(in window: NSWindow) {
        guard let chosen, chosen.isVisible else { return ring.hide() }
        let top = NSScreen.screens.first?.frame.height ?? 0, frame = chosen.visible
        ring.show(around: CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height), in: window)
    }

    /// A small window of its own, so that it lies on top of everything and nothing has to make room for it.
    private final class Ring {
        private static let margin: CGFloat = 5
        private lazy var panel: NSPanel = {
            let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            panel.isExcludedFromWindowsMenu = true
            panel.animationBehavior = .none
            panel.setAccessibilityElement(false)
            let view = NSView()
            view.wantsLayer = true
            view.layer?.borderColor = NSColor.white.cgColor
            view.layer?.borderWidth = 2
            view.layer?.cornerRadius = 3
            panel.contentView = view
            return panel
        }()

        func show(around frame: CGRect, in window: NSWindow) {
            let frame = frame.insetBy(dx: -Self.margin, dy: -Self.margin)
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            guard panel.parent !== window else { return }
            hide()
            window.addChildWindow(panel, ordered: .above)
        }

        func hide() {
            guard let parent = panel.parent else { return }
            parent.removeChildWindow(panel)
            panel.orderOut(nil)
        }
    }
}
