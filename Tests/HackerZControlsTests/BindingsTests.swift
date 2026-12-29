import Foundation
import Testing
@testable import HackerZControls

@Suite("Bindings") struct BindingsTests {
    private func key(_ name: String) -> Input { .key(Key(name)!) }

    @Test("The keys of the game without settings are still the defaults") func oldKeys() {
        let network: [(String, Command)] = [
            ("left", .previousPlace), ("up", .previousPlace), ("right", .nextPlace), ("down", .nextPlace), ("return", .go), ("escape", .putAway),
            ("space", .waitTick), ("w", .waitOn), ("i", .instrument), ("d", .delay), ("x", .stopLast), ("b", .readHere), ("j", .jackOut), ("f", .files),
            ("c", .recentre), ("h", .clearView), ("t", .type), ("1", .program1), ("9", .program9), ("cmd+,", .settings), ("cmd+n", .newGame), ("shift+cmd+m", .mute),
        ]
        for (name, command) in network { #expect(Bindings.standard.command(for: key(name), in: .network) == command, "\(name)") }
        for (name, command) in [("left", Command.leanLeft), ("right", .leanRight), ("escape", .back), ("cmd+i", .workshop), ("cmd+return", .jackIn)] {
            #expect(Bindings.standard.command(for: key(name), in: .room) == command, "\(name)")
        }
        for (name, command) in [("up", Command.up), ("down", .down), ("return", .press), ("space", .press)] {
            #expect(Bindings.standard.command(for: key(name), in: .start) == command, "\(name)")
        }
        #expect(Bindings.standard.command(for: .mouse(.leftDrag), in: .network) == .look)
        #expect(Bindings.standard.command(for: .mouse(.wheelUp), in: .network) == .zoomIn)
    }

    @Test("The defaults have no conflicts") func noConflicts() { #expect(Bindings.standard.conflicts.isEmpty) }

    @Test("A controller alone is enough") func padAlone() {
        // What can also be reached by choosing it on the screen.
        let onScreen: Set<Command> = Set(Command.programs + [.sleep, .previousPlace, .nextPlace, .delay, .type, .look, .settings, .newGame, .mute])
        for command in Command.allCases where !onScreen.contains(command) { #expect(!Bindings.standard.inputs(command, .pad).isEmpty, "\(command)") }
        for button in PadButton.allCases { #expect(Bindings.standard.command(for: .pad(button), in: .network) != nil, "\(button) does nothing in a network") }
    }

    @Test("Everything on the desk's screens is chosen, not leaned to") func arrowsOnAScreen() {
        #expect(Bindings.standard.command(for: key("left"), in: .screen) == .left)
        #expect(Bindings.standard.command(for: .pad(.l1), in: .screen) == .leanLeft)
        #expect(Bindings.standard.command(for: .pad(.triangle), in: .page) == nil)
    }

    @Test("A change replaces, adds and removes") func change() {
        var bindings = Bindings.standard
        check(bindings.set(key("k"), for: .waitOn, replacing: key("w")))
        #expect(bindings.inputs(.waitOn, .keyboard) == [key("k")])
        #expect(bindings.command(for: key("w"), in: .network) == nil)
        #expect(bindings.command(for: key("k"), in: .network) == .waitOn)
        check(bindings.set(.mouse(.rightClick), for: .waitOn))
        check(bindings.set(key("u"), for: .waitOn))
        check(!bindings.set(key("o"), for: .waitOn), "there is room for two")
        #expect(bindings.inputs(.waitOn, .keyboard) == [key("k"), key("u")])
        check(bindings.set(key("u"), for: .waitOn, replacing: key("k")), "it is there already, so the other one goes")
        #expect(bindings.inputs(.waitOn, .keyboard) == [key("u")])
        #expect(bindings.inputs(.waitOn, .pad) == [.pad(.triangle)], "the other devices keep theirs")
        bindings.remove(key("u"), from: .waitOn)
        #expect(bindings.inputs(.waitOn, .keyboard).isEmpty)
        #expect(!bindings.isStandard(.waitOn))
        #expect(bindings.isStandard(.waitTick))
    }

    @Test("Not everything can be put on everything") func refused() {
        var bindings = Bindings.standard
        check(!bindings.set(key("cmd+q"), for: .jackOut))
        check(!bindings.set(key("cmd+c"), for: .jackOut))
        check(!bindings.set(.mouse(.leftDrag), for: .jackOut))
        check(!bindings.set(.mouse(.rightClick), for: .look))
        check(!bindings.set(.mouse(.wheelUp), for: .press), "that scrolls")
        check(bindings.set(.mouse(.wheelUp), for: .nextProgram))
        check(bindings.set(.mouse(.rightDrag), for: .look, replacing: .mouse(.leftDrag)))
        #expect(bindings.command(for: .mouse(.leftDrag), in: .network) == nil)
    }

    @Test("Two commands that want the same thing in the same place are a conflict") func conflicts() {
        var bindings = Bindings.standard
        #expect(bindings.rivals(of: .waitOn, for: key("b")) == [.readHere])
        bindings.set(key("b"), for: .waitOn, replacing: key("w"))
        #expect(bindings.conflicts == [Bindings.Conflict(input: key("b"), commands: [.waitOn, .readHere])])
        bindings.reset(.waitOn)
        #expect(bindings.conflicts.isEmpty)
        // Everywhere means everywhere.
        bindings.set(key("j"), for: .mute)
        #expect(bindings.conflicts.map(\.commands) == [[.jackOut, .mute]])
        bindings.reset()
        // In the network and on a menu there is never a doubt which one is meant.
        bindings.set(.pad(.triangle), for: .press)
        #expect(bindings.conflicts.map(\.commands) == [[.press, .jackIn]])
        bindings.reset()
        bindings.set(.pad(.circle), for: .waitTick, replacing: .pad(.square))
        #expect(bindings.conflicts.map(\.commands) == [[.putAway, .waitTick]], "the one in menus has nothing to do with it")
    }

    @Test("Resetting brings back the defaults") func reset() {
        var bindings = Bindings.standard
        bindings.set(key("k"), for: .waitOn)
        bindings.remove(.pad(.cross), from: .go)
        bindings.reset(.waitOn)
        #expect(bindings.isStandard(.waitOn) && !bindings.isStandard(.go))
        bindings.reset()
        #expect(bindings == .standard)
    }

    // MARK: Settings

    @Test("What is written down comes back") func roundTrip() {
        var bindings = Bindings.standard
        bindings.set(key("shift+cmd+k"), for: .waitOn, replacing: key("w"))
        bindings.set(.mouse(.button4), for: .files)
        bindings.set(.pad(.touchpad), for: .readHere, replacing: .pad(.padUp))
        bindings.remove(.mouse(.leftDrag), from: .look)
        #expect(Bindings(stored: bindings.stored) == bindings)
        #expect(Bindings(stored: Bindings.standard.stored) == .standard)
    }

    @Test("Only what was changed is written down") func onlyChanges() {
        var bindings = Bindings.standard
        bindings.set(key("k"), for: .waitOn, replacing: key("w"))
        #expect(bindings.stored == #"{"changes":{"waitOn":{"keyboard":["k"]}},"version":1}"#)
    }

    @Test("Broken settings mean the defaults", arguments: [nil, "", "nonsense", "[]", "3", "{}", #"{"changes":4}"#, #"{"changes":{"waitOn":["k"]}}"#, #"{"changes":{"waitOn":{"keyboard":"k"}}}"#])
    func broken(_ stored: String?) { #expect(Bindings(stored: stored) == .standard) }

    @Test("What a version does not know is left out, the rest counts") func fromAnotherVersion() {
        let bindings = Bindings(stored: #"""
        {"version": 7, "theme": "dark", "changes": {
            "fly": {"keyboard": ["k"]},
            "waitOn": {"keyboard": ["k", 5]},
            "waitTick": {"keyboard": ["hyper+k"], "voice": ["wait"], "pad": ["paddle1", "r1"]},
            "go": {"keyboard": ["g", "g", "o", "p"], "mouse": ["leftDrag"]},
            "jackOut": {"keyboard": ["cmd+q"]},
            "files": {"keyboard": []}
        }}
        """#)
        #expect(bindings.inputs(.waitOn, .keyboard) == [key("w")], "a list that is not one")
        #expect(bindings.inputs(.waitTick, .keyboard) == [key("space")], "a key that does not exist")
        #expect(bindings.inputs(.waitTick, .pad) == [.pad(.r1)])
        #expect(bindings.inputs(.go, .keyboard) == [key("g"), key("o")])
        #expect(bindings.inputs(.go, .mouse).isEmpty)
        #expect(bindings.inputs(.jackOut, .keyboard) == [key("j")])
        #expect(bindings.inputs(.files, .keyboard).isEmpty, "nothing on it is a choice too")
    }

    // MARK: Keys

    @Test("A key is what is printed on it") func keys() {
        #expect(Key("W") == Key("w"))
        #expect(Key(name: "+", .command)?.description == "cmd++")
        #expect(Key("cmd++")?.name == "+")
        #expect(Key("shift+cmd+m")?.label == "⇧⌘M")
        #expect(Key("ß")?.label == "ß")
        #expect(Key("") == nil && Key("left right") == nil && Key(" ") == nil)
        for name in Key.named.keys { #expect(Key(name)?.description == name) }
        #expect(Key("w")!.writes && Key("alt+w")!.writes && Key("return")!.writes && Key("forwardDelete")!.writes)
        #expect(!Key("cmd+w")!.writes && !Key("f5")!.writes && Key("f")!.writes)
    }

    @Test("Every input has a name of its own") func labels() {
        for kind in [PadKind.playStation, .letters] { #expect(Set(PadButton.allCases.map { $0.label(kind) }).count == PadButton.allCases.count) }
        #expect(Set(MouseInput.allCases.map(\.label)).count == MouseInput.allCases.count)
        #expect(Set(Command.allCases.map(\.name)).count == Command.allCases.count)
    }

    @Test("Every command belongs to a place") func groups() {
        #expect(Command.Group.allCases.flatMap(\.commands).count == Command.allCases.count)
        for command in Command.allCases { #expect(Scope.allCases.contains { $0.groups.contains(command.group) }) }
        #expect(Command.program3.program == 2 && Command.program3.name == "Program 3" && Command.go.program == nil)
    }
}
