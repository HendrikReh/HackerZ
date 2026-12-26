import RealityKit
import SwiftUI

/// The 3D picture behind everything else. There is one for as long as the app runs, and the desk covers it.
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
            }
        } update: { content in
            guard let scene, !content.entities.contains(scene.root) else { return }
            content.entities.removeAll()
            content.add(scene.root)
        }
        .overlay { Theme.background.opacity(isDrawn ? 0 : 1).animation(.easeOut(duration: 1.2), value: isDrawn) }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task(id: Turn(scene: ObjectIdentifier(session.scene), isShown: session.showsNetwork)) {
            // Stay visible until the desk has faded in.
            if !session.showsNetwork, (try? await Task.sleep(for: .seconds(0.8))) == nil { return }
            scene = session.scene
            session.scene.isResting = !session.showsNetwork
        }
    }
}
