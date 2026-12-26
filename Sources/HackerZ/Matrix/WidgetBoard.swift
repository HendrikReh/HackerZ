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
    /// The coordinates the widgets are placed in.
    nonisolated static let space = "widgets"

    private struct Stored: Codable {
        var places: [Widget: [Double]] = [:]
        var shown: [Widget: Bool] = [:]
    }

    private var stored = Stored()
    /// The space the widgets share.
    var area = CGSize.zero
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
        var used: [Widget.Home: CGFloat] = [:]
        for view in subviews {
            let size = view.sizeThatFits(.unspecified), spot = view[Key.self]
            var origin: CGPoint
            if let place = spot.place {
                origin = CGPoint(x: (bounds.width - size.width) * place.x, y: (bounds.height - size.height) * place.y)
            } else {
                let before = used[spot.home] ?? 0
                used[spot.home] = before + size.height + Self.gap
                origin = switch spot.home {
                case .topLeft: CGPoint(x: 0, y: before)
                case .bottomLeft: CGPoint(x: 0, y: bounds.height - size.height - before)
                case .topRight: CGPoint(x: bounds.width - size.width, y: before)
                case .bottomRight: CGPoint(x: bounds.width - size.width, y: bounds.height - size.height - before)
                }
            }
            origin = CGPoint(x: bounds.minX + max(0, origin.x), y: bounds.minY + max(0, origin.y))
            view.place(at: origin, proposal: ProposedViewSize(size))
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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading
            content
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 11)
        .frame(width: widget.width, alignment: .leading)
        .background(Theme.panel.opacity(0.88))
        .overlay(alignment: .topLeading) { Rectangle().fill(accent).frame(width: 26, height: 2) }
        .overlay { Rectangle().strokeBorder(drag == nil ? Theme.line : accent, lineWidth: 1) }
        .lit(isLit)
        .offset(drag.map(shift) ?? .zero)
        // Outside the offset, so this is where the drag began.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WidgetBoard.space)) } action: { frame = $0 }
        .layoutValue(key: FreeLayout.Key.self, value: FreeLayout.Spot(home: widget.home, place: board.place(of: widget)))
        .zIndex(drag != nil ? 2 : board.front == widget ? 1 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title ?? widget.title)
    }

    private var heading: some View {
        HStack(spacing: 6) {
            Text((title ?? widget.title).uppercased()).font(Theme.heading).kerning(1.2).foregroundStyle(accent).lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if widget.canHide {
                Button { board.show(widget, false) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Theme.dim)
                .help("Hide. The Widgets menu at the top brings it back.")
                .accessibilityLabel("Hide \(widget.title)")
            }
        }
        .frame(height: 18)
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
