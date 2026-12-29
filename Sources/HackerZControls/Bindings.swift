import Foundation

/// What means what. The one table that every key, mouse button and controller button is looked up in.
public struct Bindings: Equatable, Sendable {
    /// More would not fit on the screen, and nobody remembers three.
    public static let most = 2

    private var table: [Command: [Device: [Input]]]

    // MARK: Looking things up

    public func inputs(_ command: Command, _ device: Device) -> [Input] { table[command]?[device] ?? [] }

    public func has(_ input: Input, _ command: Command) -> Bool { inputs(command, input.device).contains(input) }

    /// What this means there. The commands of the place itself come first, see `Scope`.
    public func command(for input: Input, in scope: Scope) -> Command? {
        scope.groups.lazy.flatMap(\.commands).first { has(input, $0) }
    }

    // MARK: Changing them

    /// Puts an input on a command, in place of another one or next to what is there. Nothing is taken from any other command.
    /// Returns whether that was possible.
    @discardableResult
    public mutating func set(_ input: Input, for command: Command, replacing old: Input? = nil) -> Bool {
        guard command.accepts(input) else { return false }
        if case .key(let key) = input, key.isTaken { return false }
        var now = inputs(command, input.device)
        if now.contains(input) {
            // It is there already, so the other one only goes.
            if old != input { now.removeAll { $0 == old } }
        } else if let index = old.flatMap(now.firstIndex) {
            now[index] = input
        } else if now.count < Self.most {
            now.append(input)
        } else {
            return false
        }
        table[command, default: [:]][input.device] = now
        return true
    }

    public mutating func remove(_ input: Input, from command: Command) {
        table[command]?[input.device]?.removeAll { $0 == input }
    }

    public func isStandard(_ command: Command) -> Bool { Device.allCases.allSatisfy { inputs(command, $0) == Self.standard.inputs(command, $0) } }

    public mutating func reset(_ command: Command) { table[command] = Self.standard.table[command] }
    public mutating func reset() { self = .standard }

    // MARK: Conflicts

    /// One input that means two things in the same place, and all commands that want it.
    public struct Conflict: Equatable, Sendable {
        public let input: Input
        public let commands: [Command]
    }

    public var conflicts: [Conflict] {
        var found: [Conflict] = [], known: Set<Input> = []
        for command in Command.allCases {
            for input in Device.allCases.flatMap({ inputs(command, $0) }) where known.insert(input).inserted {
                let owners = Command.allCases.filter { has(input, $0) }
                let rivals = owners.filter { one in owners.contains { $0 != one && Self.collide(one, $0) } }
                if !rivals.isEmpty { found.append(Conflict(input: input, commands: rivals)) }
            }
        }
        return found
    }

    /// Who else wants this input where the command counts.
    public func rivals(of command: Command, for input: Input) -> [Command] {
        Command.allCases.filter { $0 != command && has(input, $0) && Self.collide(command, $0) }
    }

    private static func collide(_ one: Command, _ other: Command) -> Bool {
        // The arrow keys lean over in front of the desk and choose everywhere else. That is on purpose.
        let sides: Set<Command> = [.left, .right], seats: Set<Command> = [.leanLeft, .leanRight]
        if sides.contains(one) && seats.contains(other) || seats.contains(one) && sides.contains(other) { return false }
        return Scope.allCases.contains { $0.groups.contains(one.group) && $0.groups.contains(other.group) }
    }

    // MARK: Keeping them

    /// Only what differs from the defaults is written down, so commands that come with a later version have theirs.
    private struct Stored: Codable {
        var version = 1
        var changes: [String: [String: [String]]] = [:]
    }

    public var stored: String {
        var file = Stored()
        for command in Command.allCases {
            for device in Device.allCases where inputs(command, device) != Self.standard.inputs(command, device) {
                file.changes[command.rawValue, default: [:]][device.rawValue] = inputs(command, device).map(\.word)
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(file)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// Takes what makes sense and leaves the defaults for everything else. Settings can be older, newer or broken.
    public init(stored: String?) {
        self = .standard
        guard let stored, let file = try? JSONDecoder().decode(Loose.self, from: Data(stored.utf8)) else { return }
        for (name, devices) in file.changes {
            guard let command = Command(rawValue: name) else { continue }
            for (name, words) in devices {
                guard let device = Device(rawValue: name) else { continue }
                let known = words.compactMap { Input($0, on: device) }.filter { input in
                    if case .key(let key) = input, key.isTaken { return false }
                    return command.accepts(input)
                }
                // An empty list is a choice. One in which nothing can be read is not.
                guard words.isEmpty || !known.isEmpty else { continue }
                table[command, default: [:]][device] = Array(known.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }.prefix(Self.most))
            }
        }
    }

    /// Reads as much as it can. One wrong entry must not cost all the others.
    private struct Loose: Decodable {
        var changes: [String: [String: [String]]] = [:]

        private struct Name: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }

        init(from decoder: any Decoder) throws {
            let file = try decoder.container(keyedBy: Name.self)
            guard let commands = try? file.nestedContainer(keyedBy: Name.self, forKey: Name(stringValue: "changes")) else { return }
            for command in commands.allKeys {
                guard let devices = try? commands.nestedContainer(keyedBy: Name.self, forKey: command) else { continue }
                for device in devices.allKeys {
                    guard let words = try? devices.decode([String].self, forKey: device) else { continue }
                    changes[command.stringValue, default: [:]][device.stringValue] = words
                }
            }
        }
    }

    // MARK: The defaults

    private init(_ rows: [(Command, keys: [String], mouse: [MouseInput], pad: [PadButton])]) {
        table = Dictionary(uniqueKeysWithValues: rows.map { row in
            (row.0, [.keyboard: row.keys.map { .key(Key($0)!) }, .mouse: row.mouse.map(Input.mouse), .pad: row.pad.map(Input.pad)])
        })
    }

    public static let standard = Bindings([
        (.up, ["up"], [], [.padUp, .leftUp]),
        (.down, ["down"], [], [.padDown, .leftDown]),
        (.left, ["left"], [], [.padLeft, .leftLeft]),
        (.right, ["right"], [], [.padRight, .leftRight]),
        (.press, ["return", "space"], [], [.cross]),
        (.back, ["escape"], [], [.circle]),
        (.scrollUp, ["pageUp"], [], [.rightUp]),
        (.scrollDown, ["pageDown"], [], [.rightDown]),

        (.leanLeft, ["left"], [], [.l1]),
        (.leanRight, ["right"], [], [.r1]),
        (.jackIn, ["cmd+return"], [], [.triangle]),
        (.workshop, ["cmd+i"], [], [.square]),
        (.sleep, [], [], []),

        (.go, ["return"], [], [.cross]),
        (.putAway, ["escape"], [], [.circle]),
        (.previousPlace, ["left", "up"], [], []),
        (.nextPlace, ["right", "down"], [], []),
        (.placeLeft, [], [], [.leftLeft]),
        (.placeRight, [], [], [.leftRight]),
        (.placeAbove, [], [], [.leftUp]),
        (.placeBelow, [], [], [.leftDown]),
        (.previousProgram, [], [], [.l1]),
        (.nextProgram, [], [], [.r1]),
        (.program1, ["1"], [], []), (.program2, ["2"], [], []), (.program3, ["3"], [], []),
        (.program4, ["4"], [], []), (.program5, ["5"], [], []), (.program6, ["6"], [], []),
        (.program7, ["7"], [], []), (.program8, ["8"], [], []), (.program9, ["9"], [], []),
        (.stopLast, ["x"], [], [.padLeft]),
        (.waitTick, ["space"], [], [.square]),
        (.waitOn, ["w"], [], [.triangle]),
        (.readHere, ["b"], [], [.padUp]),
        (.files, ["f"], [], [.padDown]),
        (.instrument, ["i"], [], [.padRight]),
        (.delay, ["d"], [], []),
        (.jackOut, ["j"], [], [.create]),
        (.type, ["t"], [], []),
        (.panels, ["tab"], [], [.touchpad]),

        (.look, [], [.leftDrag], []),
        (.turnLeft, [], [], [.rightLeft]),
        (.turnRight, [], [], [.rightRight]),
        (.turnUp, [], [], [.rightUp]),
        (.turnDown, [], [], [.rightDown]),
        (.zoomIn, [], [.wheelUp], [.r2]),
        (.zoomOut, [], [.wheelDown], [.l2]),
        (.recentre, ["c"], [], [.r3]),
        (.clearView, ["h"], [], [.l3]),

        (.startScreen, [], [], [.options]),
        (.settings, ["cmd+,"], [], []),
        (.newGame, ["cmd+n"], [], []),
        (.mute, ["shift+cmd+m"], [], []),
    ])
}
