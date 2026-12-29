public enum Device: String, CaseIterable, Sendable {
    case keyboard, mouse, pad

    public var name: String {
        switch self {
        case .keyboard: "Keyboard"
        case .mouse: "Mouse"
        case .pad: "Controller"
        }
    }
}

/// One thing to press, turn or push.
public enum Input: Hashable, Sendable {
    case key(Key), mouse(MouseInput), pad(PadButton)

    public var device: Device {
        switch self {
        case .key: .keyboard
        case .mouse: .mouse
        case .pad: .pad
        }
    }

    public func label(_ kind: PadKind = .playStation) -> String {
        switch self {
        case .key(let key): key.label
        case .mouse(let mouse): mouse.label
        case .pad(let button): button.label(kind)
        }
    }

    /// How it is written down in the settings.
    var word: String {
        switch self {
        case .key(let key): key.description
        case .mouse(let mouse): mouse.rawValue
        case .pad(let button): button.rawValue
        }
    }

    init?(_ word: String, on device: Device) {
        switch device {
        case .keyboard: guard let key = Key(word) else { return nil }; self = .key(key)
        case .mouse: guard let mouse = MouseInput(rawValue: word) else { return nil }; self = .mouse(mouse)
        case .pad: guard let button = PadButton(rawValue: word) else { return nil }; self = .pad(button)
        }
    }
}

// MARK: Keyboard

/// A key by what is printed on it, so that W is W on every keyboard.
public struct Key: Hashable, Sendable, LosslessStringConvertible {
    public struct Modifiers: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1), option = Modifiers(rawValue: 2), shift = Modifiers(rawValue: 4), command = Modifiers(rawValue: 8)

        /// In the order in which a Mac shows them.
        fileprivate static let all: [(modifier: Modifiers, word: String, sign: String)] =
            [(.control, "ctrl", "⌃"), (.option, "alt", "⌥"), (.shift, "shift", "⇧"), (.command, "cmd", "⌘")]
    }

    /// A single character in lower case, or one of the names below.
    public let name: String
    public let modifiers: Modifiers

    /// The keys that write nothing.
    public static let named: [String: String] = [
        "left": "←", "right": "→", "up": "↑", "down": "↓", "return": "↩", "escape": "Esc", "space": "Space", "tab": "Tab", "delete": "⌫", "forwardDelete": "⌦",
        "home": "Home", "end": "End", "pageUp": "Page Up", "pageDown": "Page Down",
    ].merging((1...20).map { ("f\($0)", "F\($0)") }) { $1 }

    public init?(name: String, _ modifiers: Modifiers = []) {
        guard Self.named[name] != nil || name.count == 1 && !name.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        self.name = Self.named[name] == nil ? name.lowercased() : name
        self.modifiers = modifiers
    }

    /// As in "shift+cmd+m".
    public init?(_ description: String) {
        var rest = Substring(description), modifiers = Modifiers()
        while let next = Modifiers.all.first(where: { rest.hasPrefix($0.word + "+") }) {
            modifiers.insert(next.modifier)
            rest = rest.dropFirst(next.word.count + 1)
        }
        self.init(name: String(rest), modifiers)
    }

    public var description: String { Modifiers.all.filter { modifiers.contains($0.modifier) }.map { $0.word + "+" }.joined() + name }

    public var label: String {
        let upper = name.uppercased()
        return Modifiers.all.filter { modifiers.contains($0.modifier) }.map(\.sign).joined() + (Self.named[name] ?? (upper.count == 1 ? upper : name))
    }

    public func without(_ modifier: Modifiers) -> Key { Key(name: name, modifiers.subtracting(modifier))! }

    /// Whether it is of use to someone who is writing, so that a text field needs it more than the game does.
    public var writes: Bool { !modifiers.contains(.command) && !(name.count > 1 && name.hasPrefix("f") && name != "forwardDelete") }

    /// These belong to the Mac, and to whoever writes something.
    public var isTaken: Bool {
        modifiers == .command && ["q", "w", "h", "m", "c", "v", "x", "a", "z", "tab", "space", "`"].contains(name)
            || [[.command, .option], [.command, .shift]].contains(modifiers) && ["q", "h", "z", "escape", "3", "4", "5"].contains(name)
            || modifiers == [.command, .control] && ["q", "f", "space"].contains(name)
    }
}

// MARK: Mouse

/// Clicking is not in here: it always means what the pointer is on.
public enum MouseInput: String, CaseIterable, Sendable {
    case rightClick, middleClick, button4, button5, wheelUp, wheelDown, leftDrag, rightDrag, middleDrag

    public var isDrag: Bool { drag != nil }
    public var isWheel: Bool { self == .wheelUp || self == .wheelDown }

    /// The button that is held down while dragging, as macOS counts them.
    public var drag: Int? {
        switch self {
        case .leftDrag: 0
        case .rightDrag: 1
        case .middleDrag: 2
        default: nil
        }
    }

    /// The button as macOS counts them. 0 is the usual one.
    public init?(button: Int) {
        switch button {
        case 1: self = .rightClick
        case 2: self = .middleClick
        case 3: self = .button4
        case 4: self = .button5
        default: return nil
        }
    }

    public var label: String {
        switch self {
        case .rightClick: "Right click"
        case .middleClick: "Middle click"
        case .button4: "Button 4"
        case .button5: "Button 5"
        case .wheelUp: "Scroll up"
        case .wheelDown: "Scroll down"
        case .leftDrag: "Drag"
        case .rightDrag: "Right drag"
        case .middleDrag: "Middle drag"
        }
    }
}

// MARK: Controller

/// What is printed on the buttons.
public enum PadKind: Sendable { case playStation, letters }

/// Named after the DualSense. Every controller that macOS knows has the same buttons in the same places.
public enum PadButton: String, CaseIterable, Sendable {
    case cross, circle, square, triangle, l1, r1, l2, r2, l3, r3, create, options, touchpad
    case padUp, padDown, padLeft, padRight
    case leftUp, leftDown, leftLeft, leftRight
    case rightUp, rightDown, rightLeft, rightRight

    static let leftStick: [PadButton] = [.leftUp, .leftDown, .leftLeft, .leftRight], rightStick: [PadButton] = [.rightUp, .rightDown, .rightLeft, .rightRight]

    public func label(_ kind: PadKind) -> String {
        let isSony = kind == .playStation
        return switch self {
        case .cross: isSony ? "✕" : "A"
        case .circle: isSony ? "○" : "B"
        case .square: isSony ? "□" : "X"
        case .triangle: isSony ? "△" : "Y"
        case .l1: isSony ? "L1" : "LB"
        case .r1: isSony ? "R1" : "RB"
        case .l2: isSony ? "L2" : "LT"
        case .r2: isSony ? "R2" : "RT"
        case .l3: isSony ? "L3" : "LS"
        case .r3: isSony ? "R3" : "RS"
        case .create: isSony ? "Create" : "View"
        case .options: isSony ? "Options" : "Menu"
        case .touchpad: isSony ? "Touchpad" : "Share"
        case .padUp: "D-pad ↑"
        case .padDown: "D-pad ↓"
        case .padLeft: "D-pad ←"
        case .padRight: "D-pad →"
        case .leftUp: "Left stick ↑"
        case .leftDown: "Left stick ↓"
        case .leftLeft: "Left stick ←"
        case .leftRight: "Left stick →"
        case .rightUp: "Right stick ↑"
        case .rightDown: "Right stick ↓"
        case .rightLeft: "Right stick ←"
        case .rightRight: "Right stick →"
        }
    }
}
