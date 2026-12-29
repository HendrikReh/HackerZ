/// Turns the state of a controller into single presses. A stick counts as four buttons, and only the way it leans most.
public struct PadReader: Sendable {
    public struct Press: Equatable, Sendable {
        public let button: PadButton
        /// Held down, and not for the first time.
        public let isRepeat: Bool
    }

    /// Far enough to count, and far enough back to be over. Between the two nothing changes, so a trembling thumb does no harm.
    static let firm = 0.55, loose = 0.4
    /// Seconds until it repeats, and from then on.
    static let patience = 0.45, rhythm = 0.14

    /// When each button that is down repeats next.
    private var due: [PadButton: Double] = [:]

    public init() {}

    public var isIdle: Bool { due.isEmpty }

    public mutating func read(_ values: [PadButton: Double], at now: Double) -> [Press] {
        var values = values
        for stick in [PadButton.leftStick, PadButton.rightStick] {
            // Who is down already stays it, unless another way is clearly meant.
            let strongest = stick.max { weight($0, values) < weight($1, values) }
            for button in stick where button != strongest { values[button] = 0 }
        }
        var presses: [Press] = []
        for button in PadButton.allCases {
            let value = values[button] ?? 0
            if let next = due[button] {
                if value < Self.loose { due[button] = nil } else if now >= next {
                    due[button] = now + Self.rhythm
                    presses.append(Press(button: button, isRepeat: true))
                }
            } else if value >= Self.firm {
                due[button] = now + Self.patience
                presses.append(Press(button: button, isRepeat: false))
            }
        }
        return presses
    }

    private func weight(_ button: PadButton, _ values: [PadButton: Double]) -> Double { (values[button] ?? 0) + (due[button] == nil ? 0 : 0.15) }

    /// How far something that goes on is pushed, from 0 to 1. A stick never quite comes back to the middle.
    public static func amount(_ value: Double) -> Double { value < 0.14 ? 0 : min(1, (value - 0.14) / 0.82) }
}
