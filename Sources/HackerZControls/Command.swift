/// Everything a player can tell the game, whatever it comes from. Keyboard, mouse and controller all end up here.
/// The raw values are in the settings of everybody who has changed something, so they stay as they are.
public enum Command: String, CaseIterable, Sendable {
    // On menus, pages and dialogs.
    case up, down, left, right, press, back, scrollUp, scrollDown
    // At the desk.
    case leanLeft, leanRight, jackIn, workshop, sleep
    // In a network.
    case go, putAway, previousPlace, nextPlace, placeLeft, placeRight, placeAbove, placeBelow
    case previousProgram, nextProgram, program1, program2, program3, program4, program5, program6, program7, program8, program9
    case stopLast, waitTick, waitOn, readHere, files, instrument, delay, jackOut, type, panels
    // The view of it.
    case look, turnLeft, turnRight, turnUp, turnDown, zoomIn, zoomOut, recentre, clearView
    // Everywhere.
    case startScreen, settings, newGame, mute

    public enum Group: CaseIterable, Sendable {
        case menus, desk, network, view, everywhere

        public var name: String {
            switch self {
            case .menus: "Menus, pages and dialogs"
            case .desk: "At the desk"
            case .network: "In a network"
            case .view: "The view of the network"
            case .everywhere: "Everywhere"
            }
        }

        public var commands: [Command] { Command.allCases.filter { $0.group == self } }
    }

    public static let programs: [Command] = [.program1, .program2, .program3, .program4, .program5, .program6, .program7, .program8, .program9]

    public var group: Group {
        switch self {
        case .up, .down, .left, .right, .press, .back, .scrollUp, .scrollDown: .menus
        case .leanLeft, .leanRight, .jackIn, .workshop, .sleep: .desk
        case .look, .turnLeft, .turnRight, .turnUp, .turnDown, .zoomIn, .zoomOut, .recentre, .clearView: .view
        case .startScreen, .settings, .newGame, .mute: .everywhere
        default: .network
        }
    }

    public var name: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .press: "Press what is chosen"
        case .back: "Back, close"
        case .scrollUp: "Scroll up"
        case .scrollDown: "Scroll down"
        case .leanLeft: "To the left screen"
        case .leanRight: "To the right screen"
        case .jackIn: "Jack in"
        case .workshop: "Workshop"
        case .sleep: "Sleep a day"
        case .go: "Go there, or start the program"
        case .putAway: "Put the program away"
        case .previousPlace: "Previous place"
        case .nextPlace: "Next place"
        case .placeLeft: "Place to the left"
        case .placeRight: "Place to the right"
        case .placeAbove: "Place above"
        case .placeBelow: "Place below"
        case .previousProgram: "Previous program"
        case .nextProgram: "Next program"
        case .program1, .program2, .program3, .program4, .program5, .program6, .program7, .program8, .program9: "Program \(program! + 1)"
        case .stopLast: "Stop the last program"
        case .waitTick: "Wait one tick"
        case .waitOn: "Wait until something happens"
        case .readHere: "Read the files here"
        case .files: "Read what you have"
        case .instrument: "Workshop, to inspect or assemble"
        case .delay: "Delay the machine here"
        case .jackOut: "Leave, at an exit"
        case .type: "Type commands"
        case .panels: "Into the widgets, and back"
        case .look: "Look around"
        case .turnLeft: "Turn left"
        case .turnRight: "Turn right"
        case .turnUp: "Look from lower down"
        case .turnDown: "Look from higher up"
        case .zoomIn: "Closer"
        case .zoomOut: "Further away"
        case .recentre: "Back to the usual view"
        case .clearView: "Hide or show the widgets"
        case .startScreen: "Start screen, and back"
        case .settings: "Settings"
        case .newGame: "New game"
        case .mute: "Mute"
        }
    }

    /// Which place on the disk it means, from 0.
    public var program: Int? { Self.programs.firstIndex(of: self) }

    /// Goes on for as long as it is held, and may be half pressed.
    public var isHeld: Bool {
        switch self {
        case .turnLeft, .turnRight, .turnUp, .turnDown, .zoomIn, .zoomOut, .scrollUp, .scrollDown: true
        default: false
        }
    }

    /// Whether holding it down means it again and again. Everything else happens once.
    public var repeats: Bool {
        switch self {
        case .up, .down, .left, .right, .previousPlace, .nextPlace, .placeLeft, .placeRight, .placeAbove, .placeBelow,
             .previousProgram, .nextProgram, .waitTick: true
        default: false
        }
    }

    /// Whether this can be put on it at all. Dragging gives a direction, and only looking around has a use for that.
    /// The wheel scrolls everywhere but in the network.
    public func accepts(_ input: Input) -> Bool {
        guard case .mouse(let mouse) = input else { return self != .look }
        if mouse.isWheel { return [.network, .view].contains(group) && self != .look }
        return mouse.isDrag == (self == .look)
    }
}

/// Where the player is, and whose commands count there. The first one that knows the input gets it.
public enum Scope: CaseIterable, Sendable {
    case start, room, screen, page, network

    var groups: [Command.Group] {
        switch self {
        case .start: [.menus, .everywhere]
        // In front of the desk its own keys come first. Leaning over a screen there is something to choose from.
        case .room: [.desk, .menus, .everywhere]
        case .screen: [.menus, .desk, .everywhere]
        case .page: [.menus, .everywhere]
        case .network: [.network, .view, .everywhere]
        }
    }
}
