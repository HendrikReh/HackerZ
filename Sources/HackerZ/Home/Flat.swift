import CoreGraphics
import RealityKit
import SwiftUI

/// Where Z lives: a desk with three screens, a window and the rain. It stands in the same space as the network,
/// and the large screen is a real hole. What you see in it is the network, and jacking in is flying through.
///
/// RealityKit only draws the shape of what stands on the desk. The colours are photographs, one for every light,
/// and `Glow` puts them on. All of it is made by `blender/create_flat.py`.
@Observable
final class Flat {
    /// Where you lean.
    enum Seat { case middle, left, right }

    /// A place to look from. Counted in metres from the middle of the large screen: x to the right, y up, z towards you.
    struct Pose: Equatable {
        var eye: SIMD3<Float>
        var turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)

        func mixed(with other: Pose, _ t: Float) -> Pose { Pose(eye: eye + (other.eye - eye) * t, turn: simd_slerp(turn, other.turn, t)) }
    }

    /// Something flat with four corners: far left, far right, near right, near left.
    typealias Board = [SIMD3<Float>]

    private struct Facts: Decodable {
        let away: Float, sink: Float
        let screen: [Float], picture: [Float]
        let wall: [[Float]]
        let spots: [String: [[Float]]]
    }

    /// Things you can touch or that something is written on.
    enum Spot: String { case left, right, center, deck, deckBody, lamp, notebook }

    private(set) var pose = Pose(eye: [0, 0, 1.7])
    private(set) var seat = Seat.middle
    /// Whether you have finished leaning over.
    private(set) var isSettled = true
    /// Whether you are looking at the room, and not on the way through the screen.
    private(set) var isInSight = false
    /// Lights out, for the few seconds that you sleep.
    private(set) var isAsleep = false

    @ObservationIgnored var reducesMotion = false
    /// Its shape. Stands in whichever network is on the screen.
    @ObservationIgnored let shape = Entity()
    /// World units for a metre. Large enough for the way through the screen to take a moment.
    static let size: Float = 3

    @ObservationIgnored private var facts: Facts?
    @ObservationIgnored private var boards: [Spot: Board] = [:]
    @ObservationIgnored private var window = CGSize(width: 1360, height: 850)
    @ObservationIgnored private var from = Pose(eye: [0, 0, 1.7])
    @ObservationIgnored private var goal = Pose(eye: [0, 0, 1.7])
    @ObservationIgnored private var share: Float = 1
    /// Follows the pointer a little, so that the room has depth.
    @ObservationIgnored private var glance = SIMD2<Float>.zero
    @ObservationIgnored private var glanceGoal = SIMD2<Float>.zero
    @ObservationIgnored private var time: Float = 0
    /// How bright the lamp and the screens are.
    @ObservationIgnored private var lamp: Float = 0
    @ObservationIgnored private var lampGoal: Float = 1
    /// How long the lamp still stays off, in seconds.
    @ObservationIgnored private var darkness: Float = 0
    @ObservationIgnored private var screens: Float = 0
    @ObservationIgnored private var screensGoal: Float = 1
    /// 1 while the large screen shows nothing but noise.
    @ObservationIgnored private var snow: Float = 0
    @ObservationIgnored private var snowGoal: Float = 0
    @ObservationIgnored private var building: Task<Void, Never>?

    init() {
        guard let folder = Resources.folder("Flat"), let data = try? Data(contentsOf: folder.appending(path: "flat.json")),
              let facts = try? JSONDecoder().decode(Facts.self, from: data) else { return }
        self.facts = facts
        for (name, corners) in facts.spots { if let spot = Spot(rawValue: name) { boards[spot] = corners.map { SIMD3($0[0], $0[1], $0[2]) } } }
        place(in: window)
    }

    func build() async {
        let task = building ?? Task {
            guard let folder = Resources.folder("Models"), let model = try? await Entity(contentsOf: folder.appending(path: "flat.usdz")) else { return }
            Self.blacken(model)
            shape.addChild(model)
        }
        building = task
        await task.value
    }

    private static func blacken(_ entity: Entity) {
        if var model = entity.components[ModelComponent.self] {
            model.materials = Array(repeating: UnlitMaterial(color: .black), count: max(1, model.materials.count))
            entity.components.set(model)
        }
        for child in Array(entity.children) { blacken(child) }
    }

    // MARK: Where you are

    private static let slope = tan(Viewpoint.fieldOfView * .pi / 360)
    /// What the bar at the top takes from a screen you lean towards.
    var header: CGFloat = 84
    private static let margin: CGFloat = 16

    /// How you sit in the middle: back far enough to have everything in sight.
    private(set) var home = Pose(eye: [0, 0, 1.7])

    func place(in window: CGSize) {
        guard let facts, window.width > 0, window.height > 0 else { return }
        self.window = window
        let across = Self.slope * Float(window.width / window.height)
        var back: Float = 1.42
        for corner in (boards[.left] ?? []) + (boards[.right] ?? []) { back = max(back, abs(corner.x) / (across * 0.965) + corner.z) }
        for corner in (boards[.notebook] ?? []) + (boards[.deckBody] ?? []) {
            back = max(back, (-facts.sink - corner.y) / (Self.slope * 0.86) + corner.z, abs(corner.x) / (across * 0.97) + corner.z)
        }
        home = Pose(eye: [0, -facts.sink, back])
        goal = pose(at: seat)
        if share >= 1 { from = goal }
        pose = current
    }

    /// The part of the window that a screen fills once you have leaned over.
    func frame(in window: CGSize) -> CGRect {
        let room = CGRect(x: Self.margin, y: header, width: window.width - Self.margin * 2, height: window.height - header - Self.margin)
        let wide = max(1, min(room.width, room.height * 1.6)), high = wide / 1.6
        return CGRect(x: room.midX - wide / 2, y: room.midY - high / 2, width: wide, height: high)
    }

    private func pose(at seat: Seat) -> Pose {
        guard seat != .middle, let board = boards[seat == .left ? .left : .right] else { return home }
        let right = normalize(board[1] - board[0]), up = normalize(board[0] - board[3]), out = cross(right, up)
        let middle = (board[0] + board[2]) / 2, place = frame(in: window)
        // Points of the window for one metre of the screen, and from there how far away that is.
        let perMetre = Float(place.width) / distance(board[0], board[1])
        let away = Float(window.height) / 2 / Self.slope / perMetre
        let low = Float(place.midY - window.height / 2) / perMetre
        return Pose(eye: middle + out * away + up * low, turn: simd_quatf(simd_float3x3(right, up, out)))
    }

    func lean(to seat: Seat) {
        guard seat != self.seat else { return }
        self.seat = seat
        from = pose
        goal = pose(at: seat)
        share = reducesMotion ? 1 : 0
        isSettled = reducesMotion
        if reducesMotion { pose = goal }
    }

    /// Back in your chair, without getting there.
    func sitDown() {
        seat = .middle
        goal = home
        from = home
        share = 1
        isSettled = true
        pose = home
    }

    func show(_ isInSight: Bool) { if isInSight != self.isInSight { self.isInSight = isInSight } }

    /// Where the pointer is, from -1 to 1.
    func look(at place: SIMD2<Float>) { glanceGoal = reducesMotion ? .zero : place }

    private var current: Pose {
        var now = from.mixed(with: goal, share * share * (3 - 2 * share))
        let calm = seat == .middle ? share : 1 - share
        now.eye += SIMD3(glance.x * 0.035, glance.y * 0.02, 0) * calm
        return now
    }

    // MARK: Light

    func turnLamp(_ isOn: Bool) { isAsleep = !isOn; lampGoal = isOn ? 1 : 0; screensGoal = isOn ? 1 : 0.12 }
    /// You wake up in the dark, the screens come on, and then somebody finds the switch.
    func wake() { lamp = 0; screens = 0; turnLamp(true); if !reducesMotion { darkness = 1.4 } }
    /// Noise on the large screen until the next network is there.
    func tune(_ isSearching: Bool) { snowGoal = isSearching ? 1 : 0; if isSearching { snow = 1 } }

    // MARK: Every frame

    func update(_ delta: Float) {
        if !reducesMotion { time += delta }
        darkness = max(0, darkness - delta)
        if darkness == 0 { lamp += (lampGoal - lamp) * min(1, delta * (lampGoal > lamp ? 2.6 : 7)) }
        screens += (screensGoal - screens) * min(1, delta * 5)
        snow += (snowGoal - snow) * min(1, delta * 7)
        glance += (glanceGoal - glance) * min(1, delta * 3)
        if share < 1 {
            share = min(1, share + delta / 0.62)
            if share == 1 { isSettled = true }
        }
        let next = current
        // What is written on the screens follows this, so leave it alone when nothing moves.
        if distance(next.eye, pose.eye) > 0.0002 || abs(dot(next.turn, pose.turn)) < 0.9999999 { pose = next }
    }

    /// What the picture has to know about the room. `eye` and `axes` are in metres of the flat.
    func picture(eye: SIMD3<Float>, axes: simd_float3x3, tint: SIMD3<Float>) -> Glow.Room? {
        // Behind the screen there is no room any more.
        guard let facts, eye.z > 0.004 else { return nil }
        // A sign across the street with a bad contact.
        let flicker: Float = reducesMotion ? 0.8 : 0.72 + 0.28 * (sin(time * 0.9) > 0.93 ? (sin(time * 47) > 0 ? 0.1 : 1) : 1) * (0.8 + 0.2 * sin(time * 0.37))
        return Glow.Room(eye: SIMD4(eye, Self.size), right: SIMD4(axes.columns.0, 1), up: SIMD4(axes.columns.1, time), forward: SIMD4(-axes.columns.2, snow),
                         bounds: SIMD4(facts.picture[0], facts.picture[1], facts.picture[2], facts.picture[3]),
                         home: [0, -facts.sink, facts.away, screens], screen: [facts.screen[0] / 2, facts.screen[1] / 2, 0, 0],
                         wall: SIMD4(facts.wall[0][0], facts.wall[0][1], facts.wall[0][2], 0), wallUp: SIMD4(facts.wall[1][0], facts.wall[1][1], facts.wall[1][2], 0),
                         lights: (SIMD4(SIMD3(1, 0.98, 0.95) * lamp * 0.95, 0), SIMD4(tint * screens * 0.85, 0), SIMD4(0.85, 0.88, 1, 0), SIMD4(SIMD3(1, 1, 1) * flicker * 0.8, 0)))
    }

    // MARK: Writing on things

    /// Where the corners of something are in the window.
    func corners(of spot: Spot, in window: CGSize) -> [CGPoint]? {
        guard let board = boards[spot] else { return nil }
        let back = pose.turn.inverse, scale = Float(window.height) / 2 / Self.slope
        let points = board.compactMap { corner -> CGPoint? in
            let place = back.act(corner - pose.eye)
            guard place.z < -0.02 else { return nil }
            return CGPoint(x: window.width / 2 + CGFloat(place.x / -place.z * scale), y: window.height / 2 - CGFloat(place.y / -place.z * scale))
        }
        return points.count == board.count ? points : nil
    }

    /// Whether there is nothing but the large screen in the window.
    func isFilled(from eye: SIMD3<Float>) -> Bool {
        guard let facts else { return false }
        let high = eye.z * Self.slope, wide = high * Float(window.width / max(1, window.height))
        return high + abs(eye.y) < facts.screen[1] / 2 && wide + abs(eye.x) < facts.screen[0] / 2
    }

    /// The large screen as you see it from your chair.
    func opening(in window: CGSize) -> CGRect {
        guard let board = boards[.center] else { return CGRect(origin: .zero, size: window) }
        let scale = Float(window.height) / 2 / Self.slope / home.eye.z
        let corner = board[0] - home.eye, other = board[2] - home.eye
        return CGRect(x: window.width / 2 + CGFloat(corner.x * scale), y: window.height / 2 - CGFloat(corner.y * scale),
                      width: CGFloat((other.x - corner.x) * scale), height: CGFloat((corner.y - other.y) * scale))
    }
}

extension ProjectionTransform {
    /// Puts something of this size onto four corners, which start at the top left.
    init?(_ size: CGSize, onto corners: [CGPoint]) {
        guard corners.count == 4, size.width > 0, size.height > 0 else { return nil }
        let (a, b, c, d) = (corners[0], corners[1], corners[2], corners[3])
        let dx1 = b.x - c.x, dx2 = d.x - c.x, sx = a.x - b.x + c.x - d.x
        let dy1 = b.y - c.y, dy2 = d.y - c.y, sy = a.y - b.y + c.y - d.y
        let share = dx1 * dy2 - dx2 * dy1
        guard abs(share) > 1e-6 else { return nil }
        let g = (sx * dy2 - dx2 * sy) / share, h = (dx1 * sy - sx * dy1) / share
        self.init()
        m11 = (b.x - a.x + g * b.x) / size.width; m12 = (b.y - a.y + g * b.y) / size.width; m13 = g / size.width
        m21 = (d.x - a.x + h * d.x) / size.height; m22 = (d.y - a.y + h * d.y) / size.height; m23 = h / size.height
        m31 = a.x; m32 = a.y; m33 = 1
    }
}
