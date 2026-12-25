import RealityKit
import SwiftUI

/// The 3D picture behind everything else. There is one for as long as the app runs, and the desk covers it.
///
/// Never make a second one. On macOS 27.3 a new RealityView in a large window sometimes never draws a single
/// frame ("RenderGraph errors" in the log), and making yet another one does not help.
struct NetworkView: View {
    let session: Session
    @State private var updates: EventSubscription?

    private var isInside: Bool { session.shownPhase == .run }

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.renderingEffects.customPostProcessing = .effect(Glow(mood: session.scene.mood))
            await session.scene.build()
            content.add(session.scene.root)
            updates = content.subscribe(to: SceneEvents.Update.self) { [scene = session.scene] event in
                scene.update(Float(event.deltaTime))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task(id: isInside) {
            // Stay visible until the desk has faded in.
            if !isInside, (try? await Task.sleep(for: .seconds(0.8))) == nil { return }
            session.scene.isResting = !isInside
        }
    }
}
