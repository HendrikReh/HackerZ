import Testing
@testable import HackerZControls

@Suite("Hints") struct HintsTests {
    @Test("They name what is set") func names() {
        var bindings = Bindings.standard
        #expect(Hints(bindings).fill("Press {waitOn} or {go}.") == "Press W or ↩.")
        bindings.set(.key(Key("k")!), for: .waitOn, replacing: .key(Key("w")!))
        #expect(Hints(bindings).fill("Press {waitOn}.") == "Press K.")
        #expect(Hints(bindings, pad: .playStation).fill("Press {waitOn}, {go}.") == "Press △, ✕.")
        #expect(Hints(bindings, pad: .letters).fill("Press {waitOn}, {go}.") == "Press Y, A.")
    }

    @Test("A command without a key still makes a sentence") func nothing() {
        var bindings = Bindings.standard
        bindings.remove(.key(Key("w")!), from: .waitOn)
        #expect(Hints(bindings).fill("Press {waitOn}.") == "Press (not set).")
        bindings.set(.mouse(.middleClick), for: .waitOn)
        #expect(Hints(bindings).fill("Press {waitOn}.") == "Press Middle click.")
        #expect(Hints(bindings).fill("A {word} of somebody else") == "A {word} of somebody else")
    }

    @Test("Looking around") func view() {
        var bindings = Bindings.standard
        #expect(Hints(bindings).fill("{look} to look around, {zoom} to come closer.") == "Drag to look around, scroll to come closer.")
        #expect(Hints(bindings, pad: .playStation).fill("{look}, {zoom}") == "The right stick, R2")
        #expect(Hints(bindings, pad: .playStation).fill("Turn with {look}. {look} it is.") == "Turn with the right stick. The right stick it is.")
        bindings.set(.mouse(.rightDrag), for: .look, replacing: .mouse(.leftDrag))
        bindings.remove(.mouse(.wheelUp), from: .zoomIn)
        #expect(Hints(bindings).fill("Try {look}, {zoom}") == "Try right drag, pinch")
    }

    @Test("Sets of them are short") func sets() {
        #expect(Hints().together(Command.programs) == "1 to 9")
        #expect(Hints(pad: .playStation).together(Command.programs) == nil)
        #expect(Hints(pad: .playStation).together([.placeAbove, .placeBelow, .placeLeft, .placeRight]) == "the left stick")
        #expect(Hints(pad: .playStation).together([.up, .down, .left, .right]) == "the D-pad")
        #expect(Hints().fill("Pick one with {places}, or {click} it.") == "Pick one with arrows, or click it.")
        #expect(Hints(pad: .letters).fill("Pick one with {places}, or {click} it.") == "Pick one with the left stick, or choose it.")
        #expect(Hints().label(.instrument, "Workshop") == "I  Workshop" && Hints().label(.sleep, "Sleep") == "Sleep")
        #expect(Hints().all(.previousPlace) == "← or ↑")
        #expect(Hints().all(.panels) == "Tab")
        #expect(Hints().all(.sleep) == nil)
    }
}
