import HackerZCore
import RealityKit
import SwiftUI

/// The 3D picture behind everything else. There is one for as long as the app runs.
///
/// Never make a second one. On macOS 27.3 a new RealityView in a large window sometimes never draws a single
/// frame ("RenderGraph errors" in the log), and making yet another one does not help.
/// The tutorial has a network of its own, so the scenes take turns in here.
struct NetworkView: View {
    let session: Session
    /// The scene in the picture. A little behind the session, for as long as the old one is still fading out.
    @State private var scene: MatrixScene?
    @State private var updates: EventSubscription?
    /// While other apps keep the graphics chip busy, the first picture can take seconds. Until then the view is plain grey.
    @State private var isDrawn = false
    @State private var isInFront = true
    @State private var rest = Rest()

    /// As long as one of these changes, something moves.
    private struct Moment: Equatable {
        let isInFront, isDrawn, isPlayingOut, isAtStart, isShown, isSettled, isAsleep: Bool
        let phase: GameState.Phase, scene: ObjectIdentifier, size: CGSize
    }

    private struct Turn: Equatable { let scene: ObjectIdentifier, isShown: Bool }

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.renderingEffects.customPostProcessing = .effect(Glow(mood: session.scene.mood))
            await session.scene.build()
            content.add(session.scene.root)
            updates = content.subscribe(to: SceneEvents.Update.self) { event in
                guard let scene else { return }
                scene.update(Float(event.deltaTime))
                if !isDrawn, scene.mood.isDrawn { isDrawn = true }
                rest.update(scene.mood)
            }
        } update: { content in
            guard let scene, !content.entities.contains(scene.root) else { return }
            content.entities.removeAll()
            content.add(scene.root)
        }
        .overlay { Rest.Place(rest: rest) }
        .overlay { GeometryReader { space in Color.clear.task(id: moment(space.size)) { await watch() } } }
        .overlay { Theme.background.opacity(isDrawn ? 0 : 1).animation(.easeOut(duration: 1.2), value: isDrawn) }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in isInFront = true }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in isInFront = false }
        .onAppear { isInFront = NSApp.isActive }
        .task(id: Turn(scene: ObjectIdentifier(session.scene), isShown: session.showsNetwork)) {
            // Stay visible until what comes next has faded in.
            if !session.showsNetwork, (try? await Task.sleep(for: .seconds(0.8))) == nil { return }
            // A saved game can go on in a network that nobody has loaded yet.
            let next = session.scene
            await next.build()
            if Task.isCancelled { return }
            scene = next
            session.scene.isResting = !session.showsNetwork
            session.flat.tune(false)
        }
    }

    private func moment(_ size: CGSize) -> Moment {
        Moment(isInFront: isInFront, isDrawn: isDrawn, isPlayingOut: session.isPlayingOut, isAtStart: session.isAtStart, isShown: session.showsNetwork,
               isSettled: session.flat.isSettled, isAsleep: session.flat.isAsleep, phase: session.shownPhase, scene: ObjectIdentifier(session.scene), size: size)
    }

    /// While another app is in front, the picture stands still as soon as everything has arrived where it was going.
    private func watch() async {
        rest.end(session.scene.mood)
        guard !isInFront, isDrawn, !session.isPlayingOut else { return }
        repeat {
            guard (try? await Task.sleep(for: .seconds(3))) != nil else { return }
            rest.begin()
        } while !rest.isAway
    }
}
