import CoreGraphics
import Testing
@testable import HackerZControls

@Suite("Controller") struct PadTests {
    @Test("A button counts once, then again while it is held") func holding() {
        var reader = PadReader()
        check(reader.read([.cross: 1], at: 0) == [.init(button: .cross, isRepeat: false)])
        check(reader.read([.cross: 1], at: 0.3).isEmpty)
        check(reader.read([.cross: 1], at: 0.46) == [.init(button: .cross, isRepeat: true)])
        check(reader.read([.cross: 1], at: 0.5).isEmpty)
        check(reader.read([.cross: 1], at: 0.61) == [.init(button: .cross, isRepeat: true)])
        #expect(!reader.isIdle)
        check(reader.read([:], at: 0.7).isEmpty)
        #expect(reader.isIdle)
        check(reader.read([.cross: 1], at: 0.8) == [.init(button: .cross, isRepeat: false)])
    }

    @Test("A trembling trigger is one press") func trembling() {
        var reader = PadReader()
        let presses = [0.2, 0.5, 0.56, 0.5, 0.57, 0.45, 0.6].enumerated().flatMap { reader.read([.r2: $1], at: Double($0) * 0.01) }
        #expect(presses.count == 1)
    }

    @Test("A stick means one direction at a time") func stick() {
        var reader = PadReader()
        check(reader.read([.leftRight: 0.8, .leftUp: 0.6], at: 0).map(\.button) == [.leftRight])
        check(reader.read([.leftRight: 0.68, .leftUp: 0.72], at: 0.1).isEmpty, "almost the same is no new direction")
        check(reader.read([.leftRight: 0.3, .leftUp: 0.95], at: 0.2).map(\.button) == [.leftUp])
        check(reader.read([.leftUp: 1, .rightLeft: 1, .cross: 1], at: 0.25).map(\.button) == [.cross, .rightLeft], "the other thumb has its own")
    }

    @Test("A stick that rests a little off does nothing") func deadZone() {
        #expect(PadReader.amount(0.1) == 0)
        #expect(PadReader.amount(0.2) > 0 && PadReader.amount(0.2) < 0.1)
        #expect(PadReader.amount(1) == 1)
    }
}

@Suite("Focus") struct FocusTests {
    /// Three rows: two wide buttons, three small ones, one very wide.
    private let frames = [
        CGRect(x: 0, y: 0, width: 200, height: 40), CGRect(x: 220, y: 0, width: 200, height: 40),
        CGRect(x: 0, y: 60, width: 60, height: 30), CGRect(x: 80, y: 60, width: 60, height: 30), CGRect(x: 300, y: 60, width: 60, height: 30),
        CGRect(x: 0, y: 120, width: 420, height: 40),
    ]

    private func go(_ from: Int, _ direction: Direction) -> Int? { Focus.next(from: frames[from], direction, among: frames) }

    @Test("It goes where one would expect") func around() {
        #expect(go(0, .right) == 1)
        #expect(go(1, .left) == 0)
        #expect(go(1, .down) == 4)
        #expect(go(2, .right) == 3)
        #expect(go(3, .right) == 4, "a gap is no wall")
        #expect(go(4, .down) == 5)
        #expect(go(5, .up) == 3)
    }

    @Test("It stops at the edge") func edges() {
        #expect(go(0, .up) == nil && go(0, .left) == nil && go(1, .right) == nil && go(5, .down) == nil)
    }

    @Test("It does not go down when one wants to go right") func rightAngle() {
        let far = [frames[1], CGRect(x: 425, y: 400, width: 80, height: 40)]
        #expect(Focus.next(from: far[0], .right, among: far) == nil)
        #expect(Focus.next(from: far[0], .down, among: far) == 1)
        // Nor to the top of the page, however far away that is.
        let top = [frames[1], CGRect(x: frames[1].maxX + 500, y: frames[1].minY - 200, width: 80, height: 40)]
        #expect(Focus.next(from: top[0], .right, among: top) == nil)
    }

    @Test("Everything can be reached") func reachable() {
        var reached: Set<Int> = [0], open = [0]
        while let one = open.popLast() { for next in Direction.allCases.compactMap({ go(one, $0) }) where reached.insert(next).inserted { open.append(next) } }
        #expect(reached.count == frames.count)
    }

    @Test("The nearest one is the one you are on, or next to") func nearest() {
        #expect(Focus.nearest(to: CGPoint(x: 90, y: 70), among: frames) == 3)
        #expect(Focus.nearest(to: CGPoint(x: 390, y: 75), among: frames) == 4)
        #expect(Focus.nearest(to: .zero, among: []) == nil)
    }
}
