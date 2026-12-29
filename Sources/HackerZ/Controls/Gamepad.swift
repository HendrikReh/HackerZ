import GameController
import HackerZControls

/// The controller, whichever is connected. Says what is pressed, not what it means.
final class Gamepad {
    struct Model: Equatable {
        let name: String
        let kind: PadKind
    }

    private(set) var model: Model?
    /// The controller in use, and one that is new or gone.
    var modelChanged: () -> Void = {}
    /// Somebody has touched it. From then on it has to be read, until everything is at rest again.
    var stirred: () -> Void = {}
    private var current: GCController?
    private var observers: [any NSObjectProtocol] = []

    func start() {
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect, .GCControllerDidBecomeCurrent] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                // Only a name for comparing it, nothing is done with it here.
                let id = (note.object as? GCController).map(ObjectIdentifier.init)
                MainActor.assumeIsolated { self?.look(gone: name == .GCControllerDidDisconnect ? id : nil) }
            })
        }
        look()
    }

    private func look(gone: ObjectIdentifier? = nil) {
        let all = GCController.controllers().filter { $0.extendedGamepad != nil && ObjectIdentifier($0) != gone }
        let next = all.first { $0 === GCController.current } ?? all.first
        for controller in all { listen(to: controller) }
        use(next)
    }

    private func listen(to controller: GCController) {
        controller.handlerQueue = .main
        controller.physicalInputProfile.valueDidChangeHandler = { [weak self, weak controller] _, _ in
            MainActor.assumeIsolated {
                guard let self, let controller else { return }
                // With two of them, it is the one you have in your hands.
                self.use(controller)
                self.stirred()
            }
        }
    }

    private func use(_ controller: GCController?) {
        guard controller !== current else { return }
        current = controller
        let isSony = [GCProductCategoryDualSense, GCProductCategoryDualShock4].contains(controller?.productCategory)
        model = controller.map { Model(name: $0.vendorName ?? $0.productCategory, kind: isSony ? .playStation : .letters) }
        modelChanged()
    }

    /// How far everything is pressed, from 0 to 1. Leaves out what is at rest.
    func read() -> [PadButton: Double] {
        guard let current, let pad = current.extendedGamepad else { return [:] }
        var values: [PadButton: Double] = [
            .cross: pad.buttonA.amount, .circle: pad.buttonB.amount, .square: pad.buttonX.amount, .triangle: pad.buttonY.amount,
            .l1: pad.leftShoulder.amount, .r1: pad.rightShoulder.amount, .l2: pad.leftTrigger.amount, .r2: pad.rightTrigger.amount,
            .l3: pad.leftThumbstickButton?.amount ?? 0, .r3: pad.rightThumbstickButton?.amount ?? 0,
            .create: pad.buttonOptions?.amount ?? 0, .options: pad.buttonMenu.amount, .touchpad: touchpad(of: pad)?.amount ?? 0,
        ]
        for (part, (up, down, left, right)) in [(pad.dpad, (PadButton.padUp, PadButton.padDown, PadButton.padLeft, PadButton.padRight)),
                                                (pad.leftThumbstick, (.leftUp, .leftDown, .leftLeft, .leftRight)),
                                                (pad.rightThumbstick, (.rightUp, .rightDown, .rightLeft, .rightRight))] {
            (values[up], values[down], values[left], values[right]) = (part.up.amount, part.down.amount, part.left.amount, part.right.amount)
        }
        return values.filter { $0.value > 0 }
    }

    private func touchpad(of pad: GCExtendedGamepad) -> GCControllerButtonInput? {
        (pad as? GCDualSenseGamepad)?.touchpadButton ?? (pad as? GCDualShockGamepad)?.touchpadButton ?? (pad as? GCXboxGamepad)?.buttonShare
    }
}

extension GCControllerButtonInput {
    /// Buttons that only know on and off say so.
    fileprivate var amount: Double { max(Double(value), isPressed && !isAnalog ? 1 : 0) }
}
