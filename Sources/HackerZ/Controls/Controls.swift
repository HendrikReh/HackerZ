import HackerZControls
import SwiftUI

/// Everything the player presses, turns or clicks arrives here and becomes a `Command`.
///
/// Only two things go past it: clicking on something with the mouse, and writing. There is one of these for the whole app.
@Observable
final class Controls {
    /// Where the bindings are in the settings.
    static let key = "controls"

    /// Settings waits for something to be pressed.
    struct Capture: Equatable {
        let command: Command
        let device: Device
        /// What it takes the place of.
        var old: Input?
    }

    private(set) var bindings: Bindings { didSet { if bindings != oldValue { UserDefaults.standard.set(bindings.stored, forKey: Self.key) } } }
    /// The controller that is connected.
    private(set) var pad: Gamepad.Model?
    /// The controller was used last, so it is what the hints are about.
    private(set) var isPadInUse = false
    private(set) var capture: Capture?
    /// Why the last thing that was pressed cannot be used.
    private(set) var refusal: String?
    /// In the network: choosing among the widgets instead of the places.
    private(set) var isInPanels = false

    /// The window of the game. Its sheets and dialogs belong to it.
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored private weak var stage: Stage?
    /// The start screen has a list of its own.
    @ObservationIgnored var startScreen: ((Command) -> Bool)?
    @ObservationIgnored private let gamepad = Gamepad()
    @ObservationIgnored private let navigator = Navigator()
    @ObservationIgnored private let typing = TypingPad()
    @ObservationIgnored private var reader = PadReader()
    /// Keys and mouse buttons that mean something for as long as they are down.
    @ObservationIgnored private var held: Set<Input> = []
    @ObservationIgnored private var pulse: Timer?
    @ObservationIgnored private var lastPulse = 0.0
    @ObservationIgnored private var watch: Timer?
    @ObservationIgnored private var patience: Task<Void, Never>?
    @ObservationIgnored private var monitor: Any?
    /// A menu is open. The Mac handles that itself, and knows nothing but keys.
    @ObservationIgnored private var isMenuOpen = false
    /// Sends something itself, which is not the player.
    @ObservationIgnored private var isSending = false
    @ObservationIgnored private var pointer = CGPoint.zero
    @ObservationIgnored private var drag: (button: Int, from: CGPoint, last: CGPoint, isTurning: Bool)?
    @ObservationIgnored private var rolled: CGFloat = 0

    init() { bindings = Bindings(stored: UserDefaults.standard.string(forKey: Self.key)) }

    func start(_ stage: Stage) {
        self.stage = stage
        gamepad.modelChanged = { [weak self] in self?.meet() }
        gamepad.stirred = { [weak self] in self?.beat() }
        gamepad.start()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .scrollWheel, .mouseMoved, .leftMouseDown, .leftMouseDragged, .rightMouseDown, .rightMouseDragged, .rightMouseUp,
                                                              .otherMouseDown, .otherMouseDragged, .otherMouseUp]) { [weak self] event in
            guard let self, !isSending else { return event }
            return take(event) ? nil : event
        }
        for (name, isOpen) in [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in MainActor.assumeIsolated { self?.isMenuOpen = isOpen } }
        }
        // Whatever is held down now is let go of somewhere else.
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.held = []
                self?.drag = nil
            }
        }
    }

    // MARK: What to press

    var hints: Hints { Hints(bindings, pad: isPadInUse ? pad?.kind ?? .playStation : nil) }

    /// What the menu bar shows. Without ⌘ it would take a letter away from everybody who writes.
    func shortcut(_ command: Command) -> KeyboardShortcut? {
        for case .key(let key) in bindings.inputs(command, .keyboard) where key.modifiers.contains(.command) {
            if let shortcut = KeyboardShortcut(key) { return shortcut }
        }
        return nil
    }

    // MARK: Changing it

    func replace(_ old: Input?, with new: Input, for command: Command) {
        refusal = bindings.set(new, for: command, replacing: old) ? nil : "\(new.label(pad?.kind ?? .playStation)) can't be used for this."
    }

    func remove(_ input: Input, from command: Command) { bindings.remove(input, from: command) }
    func reset(_ command: Command) { bindings.reset(command) }
    func reset() { bindings.reset() }

    func listen(_ next: Capture?) {
        patience?.cancel()
        capture = next
        refusal = nil
        guard next != nil else { return }
        patience = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.capture = nil }
        }
    }

    /// Returns whether Settings has been waiting for this.
    private func caught(_ input: Input, isRepeat: Bool = false) -> Bool {
        guard let capture else { return false }
        // Still the press that has opened it.
        if isRepeat { return true }
        if input == .key(Key("escape")!) || input.device == .pad && capture.device != .pad && bindings.has(input, .back) { listen(nil) }
        else if input == .key(Key("delete")!) {
            if let old = capture.old { remove(old, from: capture.command) }
            listen(nil)
        } else if input.device == capture.device {
            listen(nil)
            replace(capture.old, with: input, for: capture.command)
        }
        return true
    }

    // MARK: Where the player is

    /// The dialog or the sheet in front, or the game behind it.
    private var front: NSWindow? {
        if let dialog = NSApp.modalWindow { return dialog }
        var front = window
        while let sheet = front?.attachedSheet { front = sheet }
        return front
    }

    private var isCovered: Bool { front !== window }

    private var scope: Scope {
        guard let session = stage?.session, !isCovered else { return .page }
        if session.isAtStart { return .start }
        return switch session.shownPhase {
        case .desk: session.flat.seat == .middle ? .room : .screen
        case .run: .network
        default: .page
        }
    }

    /// The network is in front, and nothing to read or to choose from is in the way.
    private var isInNetwork: Bool { scope == .network && !isInPanels && stage?.session.showsFiles == false }

    private func command(for input: Input) -> Command? {
        guard scope == .network, let session = stage?.session, session.showsFiles || isInPanels else { return bindings.command(for: input, in: scope) }
        if let command = bindings.command(for: input, in: .page) { return command }
        // Whoever is writing does nothing else.
        if typing.isOpen { return nil }
        let command = bindings.command(for: input, in: .network)
        return session.showsFiles && command != .files ? nil : command
    }

    // MARK: Pressing

    /// Returns whether it meant something.
    @discardableResult
    private func press(_ input: Input, isRepeat: Bool = false, at place: CGPoint? = nil) -> Bool {
        if caught(input, isRepeat: isRepeat) { return true }
        guard let session = stage?.session else { return false }
        let command = command(for: input)
        if command?.isHeld == true, input.device != .pad {
            held.insert(input)
            beat()
            return true
        }
        // Enough of the flight, or of waiting. Shortcuts with ⌘ are about something else.
        if command?.isHeld != true, !isCovered, !session.isAtStart, !input.hasCommandKey {
            if session.scene.isCrossing {
                if !isRepeat { session.scene.skipFlight() }
                return true
            }
            if session.isWaitingOn, session.shownPhase == .run {
                if !isRepeat { session.waitForNews() }
                return true
            }
        }
        guard let command else { return false }
        // Swallowed, or the Mac would beep.
        if isRepeat, !command.repeats { return true }
        return obey(command, input, at: place)
    }

    private func obey(_ command: Command, _ input: Input, at place: CGPoint?) -> Bool {
        guard let stage else { return false }
        let session = stage.session
        switch command.group {
        case .menus: return choose(command, input)
        case .desk:
            guard !session.flat.isAsleep, !session.isPlayingOut else { return true }
            let isPractice = session.course != nil
            switch command {
            case .leanLeft: if session.flat.seat == .right { session.flat.lean(to: .middle) } else { session.open(session.leftTab) }
            case .leanRight: if session.flat.seat == .left { session.flat.lean(to: .middle) } else { session.open(isPractice ? .bench : session.rightTab) }
            case .jackIn: if !isPractice || session.isReadyToPractise { session.jackIn() }
            case .workshop: session.openWorkshop(.deck)
            default: if !isPractice { session.sleep() }
            }
        case .network, .view:
            if command == .panels {
                isInPanels.toggle()
                if isInPanels { session.widgets.isCleared = false }
                look()
                return true
            }
            if command == .go, input.device == .mouse, session.focus == nil, let place { session.point(at: place) }
            let isKnown = session.obey(command)
            // Writing needs letters.
            if command == .type, input.device == .pad { write() }
            return isKnown
        case .everywhere:
            if command == .mute {
                UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "mute"), forKey: "mute")
                return true
            }
            // One thing after the other.
            guard !isCovered else { return true }
            switch command {
            case .settings: session.showsSettings = true
            case .newGame: if stage.practice == nil { stage.main.newGame() }
            default: stage.toggleStart()
            }
        }
        return true
    }

    // MARK: Choosing from what is on the screen

    private func choose(_ command: Command, _ input: Input) -> Bool {
        guard let session = stage?.session else { return false }
        let isPad = input.device == .pad
        if isMenuOpen {
            // Only a controller gets here, the keys go straight to the menu.
            Self.keys[command].map { send($0, post: true) }
            return true
        }
        if typing.isOpen {
            switch command {
            case .press: typing.press()
            case .back: typing.close(andStop: true)
            default: if let direction = command.direction { typing.move(direction) }
            }
            return true
        }
        if scope == .start { return startScreen?(command) ?? false }
        guard let front else { return false }
        if let direction = command.direction {
            // Whoever steers the whole Mac with the keyboard has their own way of doing this.
            if !isPad, NSApp.isFullKeyboardAccessEnabled { return false }
            if !isCovered, session.shownPhase == .desk, !session.flat.isSettled || session.flat.isAsleep { return true }
            navigator.move(direction, in: front, place: place)
            look()
            return true
        }
        if command == .press {
            guard navigator.chosen != nil else {
                if isPad { look() } else {
                    // The Mac knows what these two mean, whatever else is set.
                    guard input != .key(Key("return")!), input != .key(Key("space")!) else { return false }
                    send(Self.keys[.press]!)
                }
                return true
            }
            if let line = navigator.press() {
                front.makeFirstResponder(line)
                if isPad { write() }
            }
            return true
        }
        // Back.
        if isInPanels, !isCovered {
            isInPanels = false
            look()
        } else if session.showsFiles, !isCovered, session.shownPhase == .run {
            session.showsFiles = false
        } else if !isCovered, session.shownPhase == .desk, !session.isAtStart {
            guard session.flat.seat != .middle else { return false }
            // Something half done at the workbench comes first.
            if event(.keyDown, Self.keys[.back]!).map(front.performKeyEquivalent) != true { session.flat.lean(to: .middle) }
        } else {
            guard input != .key(Key("escape")!) else { return false }
            if let panel = front as? NSSavePanel { panel.cancel(nil) } else { send(Self.keys[.back]!) }
        }
        return true
    }

    /// Menus, dialogs and sheets know these, whatever is set in here.
    private static let keys: [Command: (code: UInt16, text: String)] = [
        .up: (126, "\u{F700}"), .down: (125, "\u{F701}"), .left: (123, "\u{F702}"), .right: (124, "\u{F703}"), .press: (36, "\r"), .back: (53, "\u{1B}"),
    ]

    private func event(_ type: NSEvent.EventType, _ key: (code: UInt16, text: String)) -> NSEvent? {
        NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: front?.windowNumber ?? 0, context: nil,
                         characters: key.text, charactersIgnoringModifiers: key.text, isARepeat: false, keyCode: key.code)
    }

    private func send(_ key: (code: UInt16, text: String), post: Bool = false) {
        for event in [event(.keyDown, key), event(.keyUp, key)].compactMap(\.self) {
            if post { NSApp.postEvent(event, atStart: false) } else {
                isSending = true
                NSApp.sendEvent(event)
                isSending = false
            }
        }
    }

    /// Opens the letters for the line that has the cursor, as soon as it has it.
    private func write() {
        Task {
            for _ in 0..<20 {
                try? await Task.sleep(for: .milliseconds(25))
                guard isPadInUse, let front, let writer = front.firstResponder as? NSTextView else { continue }
                let session = stage?.session
                typing.open(for: writer, in: front, complete: session?.isTyping == true ? { [weak session] in session?.complete() } : nil)
                navigator.pause()
                return
            }
        }
    }

    /// Tells one page from the next, so that each begins at its beginning.
    private var place: String {
        guard let session = stage?.session, let front else { return "" }
        return "\(front.windowNumber) \(session.isAtStart) \(session.shownPhase) \(session.flat.seat) \(session.showsFiles) \(isInPanels) \(session.lessonStep)"
    }

    /// Shows what is chosen, wherever there is something to choose.
    private func look() {
        typing.tidy()
        guard let session = stage?.session, let front, isPadInUse || navigator.isOn else { return navigator.hide() }
        if session.shownPhase != .run || session.isAtStart { isInPanels = false }
        let isElsewhere = !isCovered && (session.isAtStart || isInNetwork)
        if isElsewhere { navigator.hide() } else if isMenuOpen || typing.isOpen || !isCovered && (session.scene.isCrossing || !session.flat.isSettled || session.flat.isAsleep) { navigator.pause() } else {
            let wasWriting = navigator.chosen?.kind == .text
            navigator.show(front, place: place)
            // The phrase was right, so there is nothing more to say. Back to the places.
            if isInPanels, !isCovered, wasWriting, navigator.chosen?.kind != .text {
                isInPanels = false
                navigator.hide()
            }
        }
        watchOver()
    }

    /// Things move and appear while nobody presses anything.
    private func watchOver() {
        guard watch == nil else { return }
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.isPadInUse || self.navigator.isOn { return self.look() }
                self.watch?.invalidate()
                self.watch = nil
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        watch = timer
    }

    // MARK: The controller

    private func meet() {
        pad = gamepad.model
        if pad == nil { leavePad() }
    }

    private func usePad() {
        pointer = NSEvent.mouseLocation
        guard !isPadInUse else { return }
        isPadInUse = true
        NSCursor.setHiddenUntilMouseMoves(true)
        look()
    }

    /// Somebody has taken the mouse or the keyboard.
    private func leavePad() {
        guard isPadInUse else { return }
        isPadInUse = false
        typing.close()
        navigator.hide()
        isInPanels = false
    }

    /// Looks at the controller and at everything that is held, until all of it is at rest.
    private func beat() {
        guard pulse == nil else { return }
        lastPulse = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.goOn() else { return }
                self.pulse?.invalidate()
                self.pulse = nil
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pulse = timer
    }

    /// Returns whether anything is still held down.
    private func goOn() -> Bool {
        let now = CACurrentMediaTime(), passed = min(0.05, now - lastPulse)
        lastPulse = now
        let values = NSApp.isActive ? gamepad.read() : [:]
        for press in reader.read(values, at: now) {
            usePad()
            self.press(.pad(press.button), isRepeat: press.isRepeat)
        }
        var isMoving = !held.isEmpty
        if capture == nil {
            for input in held { if let command = command(for: input), command.isHeld { move(command, passed) } }
            for (button, value) in values {
                let amount = PadReader.amount(value)
                guard amount > 0 else { continue }
                isMoving = true
                guard let command = command(for: .pad(button)), command.isHeld else { continue }
                usePad()
                // A little is for aiming, all of it for getting there.
                move(command, amount * (0.35 + 0.65 * amount) * passed)
            }
        }
        return isMoving || !reader.isIdle
    }

    private func move(_ command: Command, _ time: Double) {
        guard let session = stage?.session else { return }
        switch command {
        case .scrollUp, .scrollDown: if let front, !typing.isOpen { Navigator.scroll(front, by: (command == .scrollUp ? -1100 : 1100) * time) }
        default: session.look(command, by: Float(time) * 340)
        }
    }

    // MARK: Keyboard and mouse

    /// Returns whether the event has done its work.
    private func take(_ event: NSEvent) -> Bool {
        guard stage != nil else { return false }
        switch event.type {
        case .keyDown, .keyUp: return take(key: event)
        case .mouseMoved:
            // Not if the table has been bumped.
            if isPadInUse || navigator.isOn, hypot(Self.spot(event).x - pointer.x, Self.spot(event).y - pointer.y) > 6 { putDown() }
            return false
        case .leftMouseDown, .leftMouseDragged:
            if event.type == .leftMouseDown, capture != nil { listen(nil) }
            putDown()
            return false
        case .scrollWheel: return roll(event)
        default: return take(button: event)
        }
    }

    /// The mouse is back, so nothing has to be pointed out any more.
    private func putDown() {
        leavePad()
        navigator.hide()
        isInPanels = false
    }

    private func take(key event: NSEvent) -> Bool {
        guard let key = Key(event), !(front is NSSavePanel) else { return false }
        if event.type == .keyUp {
            // Whatever has happened to ⇧ and the others in the meantime.
            held = held.filter { if case .key(let other) = $0 { other.name != key.name } else { true } }
            return false
        }
        if capture != nil { return caught(.key(key), isRepeat: event.isARepeat) }
        leavePad()
        pointer = NSEvent.mouseLocation
        if event.window?.firstResponder is NSTextView {
            if key.modifiers.isEmpty, !isCovered, let session = stage?.session, session.isTyping, session.shownPhase == .run, session.pressWhileTyping(key) { return true }
            if key.writes { return false }
        }
        // Not everybody lets go of ⇧ in time.
        let plain = key.without(.shift)
        let input = Input.key(command(for: .key(key)) == nil && command(for: .key(plain)) != nil ? plain : key)
        // With ⌘ and the like it belongs to somebody else, unless it is set here.
        if !key.modifiers.subtracting(.shift).isEmpty, command(for: input) == nil { return false }
        return press(input, isRepeat: event.isARepeat)
    }

    private func take(button event: NSEvent) -> Bool {
        let number = event.buttonNumber, place = position(of: event)
        switch event.type {
        case .rightMouseDown, .otherMouseDown:
            if capture != nil { return true }
            putDown()
            if isInNetwork, place != nil, bindings.inputs(.look, .mouse).contains(where: { if case .mouse(let mouse) = $0 { mouse.drag == number } else { false } }) {
                drag = (number, Self.spot(event), Self.spot(event), false)
                return true
            }
            return MouseInput(button: number).map { press(.mouse($0), at: place) } ?? false
        case .rightMouseDragged, .otherMouseDragged:
            guard let now = drag, now.button == number else { return false }
            let spot = Self.spot(event)
            if !now.isTurning, hypot(spot.x - now.from.x, spot.y - now.from.y) >= 4 { drag?.isTurning = true }
            guard drag?.isTurning == true else { return true }
            stage?.session.scene.turn(Float(spot.x - now.last.x), Float(now.last.y - spot.y))
            drag?.last = spot
            return true
        default:
            if let button = MouseInput(button: number) { held.remove(.mouse(button)) }
            guard let now = drag, now.button == number else { return false }
            drag = nil
            // It has not gone anywhere, so it was a click.
            if !now.isTurning, let button = MouseInput(button: number) { press(.mouse(button), at: place) }
            return true
        }
    }

    /// Where that is on the screen.
    private static func spot(_ event: NSEvent) -> CGPoint { event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow }

    /// Where that is in the game, below the title bar and from the top left. `nil` if it is somewhere else.
    private func position(of event: NSEvent) -> CGPoint? {
        guard let window, event.window === window, !isCovered else { return nil }
        let room = window.contentLayoutRect, point = event.locationInWindow
        return room.contains(point) ? CGPoint(x: point.x - room.minX, y: room.maxY - point.y) : nil
    }

    /// The wheel does as much as it is turned. For everything that happens in steps, it takes a few lines.
    private func roll(_ event: NSEvent) -> Bool {
        let way = event.scrollingDeltaY, isFine = event.hasPreciseScrollingDeltas
        guard isInNetwork, way != 0, position(of: event) != nil, let command = command(for: .mouse(way > 0 ? .wheelUp : .wheelDown)) else { return false }
        if command.isHeld {
            stage?.session.look(command, by: Float(abs(way)) * (isFine ? 1 : 15))
            // The list below the pointer may scroll as well.
            return false
        }
        if (rolled > 0) != (way > 0) { rolled = 0 }
        rolled += way
        guard abs(rolled) >= (isFine ? 45 : 1) else { return true }
        rolled = 0
        // What follows is the hand coming to rest.
        if event.momentumPhase.isEmpty { press(.mouse(way > 0 ? .wheelUp : .wheelDown), at: position(of: event)) }
        return true
    }
}

// MARK: From and to the Mac

extension Command {
    fileprivate var direction: Direction? {
        switch self {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        default: nil
        }
    }
}

extension Input {
    fileprivate var hasCommandKey: Bool { if case .key(let key) = self { !key.modifiers.subtracting(.shift).isEmpty } else { false } }
}

extension Key {
    private static let codes: [UInt16: String] = [
        123: "left", 124: "right", 125: "down", 126: "up", 36: "return", 76: "return", 53: "escape", 49: "space", 48: "tab", 51: "delete", 117: "forwardDelete",
        115: "home", 119: "end", 116: "pageUp", 121: "pageDown",
        122: "f1", 120: "f2", 99: "f3", 118: "f4", 96: "f5", 97: "f6", 98: "f7", 100: "f8", 101: "f9", 109: "f10", 103: "f11", 111: "f12",
        105: "f13", 107: "f14", 113: "f15", 106: "f16", 64: "f17", 79: "f18", 80: "f19", 90: "f20",
    ]

    init?(_ event: NSEvent) {
        var modifiers = Modifiers()
        for (flag, modifier) in [(NSEvent.ModifierFlags.command, Modifiers.command), (.option, .option), (.control, .control), (.shift, .shift)] where event.modifierFlags.contains(flag) { modifiers.insert(modifier) }
        if let name = Self.codes[event.keyCode] {
            self.init(name: name, modifiers)
            return
        }
        guard let text = event.charactersIgnoringModifiers, text.count == 1 else { return nil }
        // With ⇧ a digit becomes a sign. Then the sign is what was meant, and ⇧ is part of it.
        if modifiers.contains(.shift), event.characters(byApplyingModifiers: [])?.lowercased() != text.lowercased() { modifiers.remove(.shift) }
        self.init(name: text, modifiers)
    }
}

extension KeyboardShortcut {
    fileprivate init?(_ key: Key) {
        let named: [String: KeyEquivalent] = [
            "left": .leftArrow, "right": .rightArrow, "up": .upArrow, "down": .downArrow, "return": .return, "escape": .escape, "space": .space, "tab": .tab,
            "delete": .delete, "forwardDelete": .deleteForward, "home": .home, "end": .end, "pageUp": .pageUp, "pageDown": .pageDown,
        ]
        guard let equivalent = named[key.name] ?? (key.name.count == 1 ? key.name.first.map { KeyEquivalent($0) } : nil) else { return nil }
        var modifiers = EventModifiers()
        for (one, other) in [(Key.Modifiers.command, EventModifiers.command), (.option, .option), (.control, .control), (.shift, .shift)] where key.modifiers.contains(one) { modifiers.insert(other) }
        self.init(equivalent, modifiers: modifiers)
    }
}
