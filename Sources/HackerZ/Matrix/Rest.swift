import RealityKit
import SwiftUI

/// Lets the 3D view rest while another app is in front.
///
/// RealityKit draws up to 120 pictures a second even if nothing moves, which takes half a processor core, and it has
/// no way to pause. Hiding the view or asking for fewer pictures changes nothing. But it stops as soon as its view is in no window.
/// So the view steps out, and a photograph of its last picture hangs in its place. It is always the same view, see `NetworkView`.
final class Rest {
    /// Where the photograph hangs, exactly in front of the view.
    private final class Frame: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    struct Place: NSViewRepresentable {
        let rest: Rest
        func makeNSView(context: Context) -> NSView { rest.frame }
        func updateNSView(_ view: NSView, context: Context) {}
    }

    private let frame = Frame()
    private var isResting = false
    /// Out of the window, and where it belongs.
    private var away: (view: ARView, home: NSView)?
    var isAway: Bool { away != nil }

    init() {
        frame.wantsLayer = true
        frame.layer?.contentsGravity = .resize
    }

    func begin() {
        guard away == nil, let view = frame.window?.contentView.flatMap(Self.find) else { return }
        isResting = true
        view.snapshot(saveToHDR: false) { [weak self, weak view] photograph in
            // Without a photograph it goes on drawing. Somebody may be back already, too.
            guard let self, isResting, away == nil, let view, let home = view.superview,
                  let picture = photograph?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
            hang(picture)
            away = (view, home)
            view.removeFromSuperview()
        }
    }

    func end(_ mood: Glow.Mood) {
        isResting = false
        guard let (view, home) = away else { return }
        away = nil
        mood.pictures.withLock { $0 = 0 }
        view.frame = home.bounds
        home.addSubview(view)
    }

    /// The photograph stays until there is something new to see.
    func update(_ mood: Glow.Mood) {
        if away == nil, frame.layer?.contents != nil, mood.isDrawn { hang(nil) }
    }

    private func hang(_ picture: CGImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame.layer?.contents = picture
        CATransaction.commit()
    }

    private static func find(in view: NSView) -> ARView? {
        view as? ARView ?? view.subviews.lazy.compactMap(find).first
    }
}
