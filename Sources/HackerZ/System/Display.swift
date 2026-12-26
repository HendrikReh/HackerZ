import AppKit
import SwiftUI

/// How large the game is on the screen: as on one of the usual displays, or all of it.
/// macOS remembers the window itself, so nothing is stored here.
@Observable
final class Display {
    struct Size: Identifiable, Equatable {
        let inches: Int
        let name: String
        let width, height: CGFloat
        var id: Int { inches }
    }

    /// In points, the way each of them comes out of the box.
    static let sizes = [
        Size(inches: 14, name: "MacBook Pro", width: 1512, height: 982),
        Size(inches: 15, name: "MacBook Air", width: 1710, height: 1107),
        Size(inches: 16, name: "MacBook Pro", width: 1728, height: 1117),
        Size(inches: 24, name: "iMac", width: 2240, height: 1260),
        Size(inches: 27, name: "Studio Display", width: 2560, height: 1440),
        Size(inches: 32, name: "Pro Display XDR", width: 3008, height: 1692),
        Size(inches: 38, name: "Ultrawide", width: 3840, height: 1600),
    ]

    private(set) var window = CGSize.zero
    private(set) var isFull = false
    private var screen = CGSize.zero
    /// Without the menu bar and the Dock.
    private var room = CGRect.zero
    @ObservationIgnored private weak var frame: NSWindow?
    /// What still has to happen: nothing goes to full screen while a sheet is attached, or leaves it in an instant.
    @ObservationIgnored private var next: (() -> Void)?

    func attach(_ window: NSWindow, size: CGSize?) {
        guard frame !== window else { return }
        frame = window
        // A moment later, or macOS brings back the size from last time.
        if let size {
            Task {
                try? await Task.sleep(for: .seconds(0.3))
                window.setFrame(CGRect(origin: window.frame.origin, size: size), display: true)
            }
        }
        for name in [NSWindow.didResizeNotification, NSWindow.didChangeScreenNotification, NSWindow.didEnterFullScreenNotification, NSWindow.didExitFullScreenNotification] {
            NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.look()
                    if name == NSWindow.didExitFullScreenNotification { self?.goOn() }
                }
            }
        }
        look()
    }

    private func look() {
        guard let frame else { return }
        window = frame.frame.size
        isFull = frame.styleMask.contains(.fullScreen)
        screen = frame.screen?.frame.size ?? .zero
        room = frame.screen?.visibleFrame ?? .zero
    }

    func fits(_ size: Size) -> Bool { size.width <= screen.width && size.height <= screen.height }

    /// On the display it is named after, the menu bar needs some of it.
    private func target(_ size: Size) -> CGSize { CGSize(width: min(size.width, room.width), height: min(size.height, room.height)) }

    func isChosen(_ size: Size) -> Bool {
        let target = target(size)
        return !isFull && fits(size) && abs(window.width - target.width) < 1 && abs(window.height - target.height) < 1
    }

    func choose(_ size: Size) {
        guard let frame, fits(size) else { return }
        guard !isFull else {
            next = { [weak self] in self?.choose(size) }
            frame.toggleFullScreen(nil)
            return
        }
        let target = target(size)
        frame.setFrame(CGRect(x: room.midX - target.width / 2, y: room.midY - target.height / 2, width: target.width, height: target.height), display: true)
        look()
    }

    /// Happens in `goOn`, when nothing is in the way any more.
    func chooseFull() {
        guard !isFull else { return }
        next = { [weak self] in self?.frame?.toggleFullScreen(nil) }
    }

    func goOn() {
        let step = next
        next = nil
        step?()
    }
}

/// Finds the window a view is in.
struct WindowReader: NSViewRepresentable {
    let found: (NSWindow) -> Void

    final class Probe: NSView {
        var found: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() { if let window { found?(window) } }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.found = found
        return probe
    }

    func updateNSView(_ view: Probe, context: Context) {}
}
