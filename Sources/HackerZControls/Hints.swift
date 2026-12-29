import Foundation

/// Puts the inputs that are really set into words, for whatever the player has in their hands.
public struct Hints: Equatable, Sendable {
    public let bindings: Bindings
    /// The controller, as long as it is what the player uses. `nil` for keyboard and mouse.
    public let pad: PadKind?

    public init(_ bindings: Bindings = .standard, pad: PadKind? = nil) {
        self.bindings = bindings
        self.pad = pad
    }

    /// What a command has nothing on, so that a sentence with it still makes sense.
    public static let nothing = "(not set)"

    /// The first input of a command on the device in use. Without one on the keyboard, the mouse will do.
    public func first(_ command: Command) -> String? {
        if let pad { return bindings.inputs(command, .pad).first?.label(pad) }
        return (bindings.inputs(command, .keyboard).first ?? bindings.inputs(command, .mouse).first)?.label()
    }

    /// Everything a command has on the device in use, as in "← or ↑".
    public func all(_ command: Command) -> String? {
        let inputs = pad == nil ? bindings.inputs(command, .keyboard) + bindings.inputs(command, .mouse) : bindings.inputs(command, .pad)
        return inputs.isEmpty ? nil : inputs.map { $0.label(pad ?? .playStation) }.joined(separator: " or ")
    }

    /// Several commands that belong together. Knows short names for the usual sets.
    public func together(_ commands: [Command]) -> String? {
        let labels = commands.compactMap(first)
        guard !labels.isEmpty else { return nil }
        for (names, short) in Self.families where names == labels { return short }
        return labels.count > 2 && labels.count == commands.count ? "\(labels[0]) to \(labels[labels.count - 1])" : labels.joined(separator: " ")
    }

    private static let families: [([String], String)] = [
        (["Left stick ↑", "Left stick ↓", "Left stick ←", "Left stick →"], "the left stick"),
        (["Right stick ↑", "Right stick ↓", "Right stick ←", "Right stick →"], "the right stick"),
        (["D-pad ↑", "D-pad ↓", "D-pad ←", "D-pad →"], "the D-pad"),
        (["↑", "↓", "←", "→"], "arrows"),
        (["←", "→"], "arrows"),
    ]

    /// How to look around: a drag, or whatever turns the view.
    public var look: String { (pad == nil ? bindings.inputs(.look, .mouse).first?.label().lowercased() : nil) ?? together([.turnUp, .turnDown, .turnLeft, .turnRight]) ?? Self.nothing }

    /// How to come closer. In the usual way that is scrolling, whichever direction it is.
    public var zoom: String {
        guard pad == nil else { return first(.zoomIn) ?? Self.nothing }
        let mouse = bindings.inputs(.zoomIn, .mouse).first
        return mouse == .mouse(.wheelUp) || mouse == .mouse(.wheelDown) ? "scroll" : mouse?.label() ?? first(.zoomIn) ?? "pinch"
    }

    /// How to go from place to place.
    public var places: String {
        together([.placeAbove, .placeBelow, .placeLeft, .placeRight]) ?? together([.previousPlace, .nextPlace]) ?? Self.nothing
    }

    /// The key in front of the name of what it does, as in "I  Workshop".
    public func label(_ command: Command, _ name: String) -> String { first(command).map { "\($0)  \(name)" } ?? name }

    /// Fills in `{waitTick}` and the like, with the name of any command, `{look}`, `{zoom}`, `{places}` or `{click}`.
    /// At the start of a sentence they begin with a capital letter.
    public func fill(_ template: String) -> String {
        template.replacing(#/(^|[.\n] ?)?\{([a-zA-Z0-9]+)\}/#) { match in
            let words = switch match.2 {
            case "look": look
            case "zoom": zoom
            case "places": places
            case "click": pad == nil ? "click" : "choose"
            case let name: Command(rawValue: String(name)).map { first($0) ?? Self.nothing } ?? "{\(name)}"
            }
            guard let start = match.1 else { return words }
            return start + words.prefix(1).uppercased() + words.dropFirst()
        }
    }
}
