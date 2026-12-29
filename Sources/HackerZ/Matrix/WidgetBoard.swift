import SwiftUI

/// The small panels around the network.
enum Widget: String, Codable, CaseIterable, CodingKeyRepresentable, Identifiable {
    case goal, map, next, system, here, knowledge, log

    var id: Self { self }

    var title: String {
        switch self {
        case .goal: "Goal"
        case .map: "Map"
        case .next: "Next Ticks"
        case .system: "System"
        case .here: "Where You Are"
        case .knowledge: "What They Know"
        case .log: "Terminal"
        }
    }

    var width: CGFloat { isOnTheLeft ? Self.leftWidth : Self.rightWidth }
    static let leftWidth: CGFloat = 244, rightWidth: CGFloat = 304

    private var isOnTheLeft: Bool { [.goal, .map, .next, .system].contains(self) }

    /// Which corner it lines up from until someone moves it.
    var home: Home {
        switch self {
        case .system: .bottomLeft
        case .log: .bottomRight
        default: isOnTheLeft ? .topLeft : .topRight
        }
    }

    nonisolated enum Home { case topLeft, bottomLeft, topRight, bottomRight }

    /// The panel with the way out stays.
    var canHide: Bool { self != .here }
}

/// Which widgets are shown, and where. Belongs to the player, not to a game, so it survives a new one.
@Observable
final class WidgetBoard {
    /// The coordinates the widgets are placed in, and those of the whole window.
    nonisolated static let space = "widgets", window = "window"

    private struct Stored: Codable {
        var places: [Widget: [Double]] = [:]
        var shown: [Widget: Bool] = [:]
    }

    private var stored = Stored()
    /// The space the widgets share, in the window.
    var ground = CGRect.zero { didSet { if ground.size != oldValue.size { tallest = [:] } } }
    var area: CGSize { ground.size }
    // Render glyphs at the final point size. Use the same dimensions for
    // the camera's exclusion rectangles and the movable panels.
    var zoom: CGFloat { min(1.5, max(1, min(area.width / 1440, area.height / 880))) }
    var caption: Font { .system(size: 11.5 * zoom, design: .monospaced) }
    var heading: Font { .system(size: 12 * zoom, weight: .semibold, design: .monospaced) }
    /// How high each of them has been in a window of this size. It only grows, or the network would move with every word in them.
    private var tallest: [Widget: CGFloat] = [:]
    /// Clears the view for a moment without forgetting anything.
    var isCleared = false
    private(set) var front: Widget?
    @ObservationIgnored private let url: URL?

    /// Without a file, nothing is remembered.
    init(_ url: URL?) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url), let known = try? JSONDecoder().decode(Stored.self, from: data) { stored = known }
    }

    /// Where the player has put it. 0 touches the left or top, 1 the right or bottom. `nil` if it was never moved.
    func place(of widget: Widget) -> UnitPoint? {
        guard let place = stored.places[widget], place.count == 2 else { return nil }
        return UnitPoint(x: place[0], y: place[1])
    }

    func isShown(_ widget: Widget) -> Bool {
        // In a small window there is no room for this one unless someone asks for it.
        stored.shown[widget] ?? (widget != .knowledge || area.height >= 720)
    }

    func measure(_ widget: Widget, _ height: CGFloat) {
        if height > tallest[widget] ?? 0 { tallest[widget] = height }
    }

    /// The parts of the window that belong to widgets. The network has the rest. Nil as long as nobody knows.
    var taken: [CGRect]? {
        let shown = isCleared ? [] : Widget.allCases.filter(isShown)
        guard shown.isEmpty || !tallest.isEmpty else { return nil }
        // Where you are changes with every step. In a large window it gets the space for a long text right away.
        let sizes = shown.map { CGSize(width: $0.width * zoom, height: max(tallest[$0] ?? 0, $0 == .here ? area.height * 0.15 : 0)) }
        let corners = FreeLayout.corners(of: sizes, shown.map { FreeLayout.Spot(home: $0.home, place: place(of: $0)) }, in: area)
        return zip(corners, sizes).map { CGRect(origin: $0, size: $1).offsetBy(dx: ground.minX, dy: ground.minY) }
    }

    func show(_ widget: Widget, _ isShown: Bool) {
        stored.shown[widget] = isShown
        if isShown { front = widget; isCleared = false }
        store()
    }

    func move(_ widget: Widget, to place: UnitPoint) {
        stored.places[widget] = [place.x, place.y]
        front = widget
        store()
    }

    func reset() {
        stored = Stored()
        front = nil
        isCleared = false
        store()
    }

    /// Losing this file costs nobody a game, so a failure is not worth a message.
    private func store() {
        guard let url else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(stored).write(to: url, options: .atomic)
    }
}

/// Widgets that were moved stay where they were put, whatever the size of the window.
/// All others line up on the left and right without gaps.
struct FreeLayout: Layout {
    struct Spot: Equatable {
        var home = Widget.Home.topLeft
        var place: UnitPoint?
    }
    struct Key: LayoutValueKey { static let defaultValue = Spot() }

    static let gap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        for (index, corner) in Self.corners(of: sizes, subviews.map { $0[Key.self] }, in: bounds.size).enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + corner.x, y: bounds.minY + corner.y), proposal: ProposedViewSize(sizes[index]))
        }
    }

    /// The top left corner of each.
    static func corners(of sizes: [CGSize], _ spots: [Spot], in area: CGSize) -> [CGPoint] {
        var used: [Widget.Home: CGFloat] = [:]
        return zip(sizes, spots).map { size, spot in
            let origin: CGPoint
            if let place = spot.place {
                origin = CGPoint(x: (area.width - size.width) * place.x, y: (area.height - size.height) * place.y)
            } else {
                let before = used[spot.home] ?? 0
                used[spot.home] = before + size.height + gap
                origin = switch spot.home {
                case .topLeft: CGPoint(x: 0, y: before)
                case .bottomLeft: CGPoint(x: 0, y: area.height - size.height - before)
                case .topRight: CGPoint(x: area.width - size.width, y: before)
                case .bottomRight: CGPoint(x: area.width - size.width, y: area.height - size.height - before)
                }
            }
            return CGPoint(x: max(0, origin.x), y: max(0, origin.y))
        }
    }
}

/// The frame around a widget. Drag it by its heading, or hide it.
struct WidgetFrame<Content: View>: View {
    let widget: Widget
    let board: WidgetBoard
    var title: String?
    var accent = Theme.cyan
    var isLit = false
    @ViewBuilder let content: Content

    @State private var frame = CGRect.zero
    @GestureState private var drag: CGSize?

    private struct Extent: Equatable { let height: CGFloat, area: CGSize }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading
            content
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 11)
        .frame(width: widget.width * board.zoom, alignment: .leading)
        .background(Theme.panel.opacity(0.88))
        .overlay(alignment: .topLeading) { Rectangle().fill(accent).frame(width: 26, height: 2) }
        .overlay { Rectangle().strokeBorder(drag == nil ? Theme.line : accent, lineWidth: 1) }
        .lit(isLit)
        .offset(drag.map(shift) ?? .zero)
        // Outside the offset, so this is where the drag began.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WidgetBoard.space)) } action: { frame = $0 }
        .onChange(of: Extent(height: frame.height, area: board.area), initial: true) { board.measure(widget, $1.height) }
        .layoutValue(key: FreeLayout.Key.self, value: FreeLayout.Spot(home: widget.home, place: board.place(of: widget)))
        .zIndex(drag != nil ? 2 : board.front == widget ? 1 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title ?? widget.title)
    }

    private var heading: some View {
        HStack(spacing: 6) {
            Text((title ?? widget.title).uppercased()).font(board.heading).kerning(1.2).foregroundStyle(accent).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if widget.canHide {
                Button { board.show(widget, false) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.dim)
                .help("Hide. The Widgets menu at the top brings it back.")
                .accessibilityLabel("Hide \(widget.title)").accessibilityIdentifier(Navigator.aside)
            }
        }
        .frame(height: 18 * board.zoom)
        .contentShape(Rectangle())
        .pointerStyle(drag == nil ? .grabIdle : .grabActive)
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in
                    let way = shift(by: value.translation), free = free
                    board.move(widget, to: UnitPoint(x: free.width > 0 ? (frame.minX + way.width) / free.width : 0,
                                                     y: free.height > 0 ? (frame.minY + way.height) / free.height : 0))
                }
        )
    }

    private var free: CGSize { CGSize(width: max(0, board.area.width - frame.width), height: max(0, board.area.height - frame.height)) }

    /// As far as the pointer went, but never out of the window.
    private func shift(by drag: CGSize) -> CGSize {
        CGSize(width: min(free.width, max(0, frame.minX + drag.width)) - frame.minX,
               height: min(free.height, max(0, frame.minY + drag.height)) - frame.minY)
    }
}

/// Turns widgets on and off. Used in the window and in the menu bar.
struct WidgetToggles: View {
    let board: WidgetBoard

    var body: some View {
        ForEach(Widget.allCases.filter(\.canHide)) { widget in
            Toggle(widget.title, isOn: Binding(get: { board.isShown(widget) }, set: { board.show(widget, $0) }))
        }
        Divider()
        Button("Put Widgets Back") { board.reset() }
    }
}
