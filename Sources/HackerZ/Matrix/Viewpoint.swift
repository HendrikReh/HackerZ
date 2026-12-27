import CoreGraphics
import simd

/// Where the camera is, and how to get from a point in the network to a point on screen.
struct Viewpoint: Equatable {
    static let fieldOfView: Float = 42

    /// How steeply you look at it from the desk.
    static let low: Float = 0.31

    var yaw: Float = -0.12, pitch: Float = 0.49, distance: Float = 22.5
    var focus: SIMD3<Float> = .zero
    /// Steps back in narrow windows, so that both ends of the network stay visible.
    var stretch: Float = 1
    /// How far the picture is pushed sideways, as a share of the distance. The free space is rarely in the middle.
    var slide: Float = 0
    /// The same downwards, to have room for the city and the sky.
    var lift: Float = 0.08

    /// What the camera looks at.
    var center: SIMD3<Float> { focus + (right * slide + cross(right, forward) * lift) * distance * stretch }
    var eye: SIMD3<Float> {
        center + distance * stretch * SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
    }

    private var forward: SIMD3<Float> { -SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) }
    private var right: SIMD3<Float> { [cos(yaw), 0, -sin(yaw)] }

    var axes: (right: SIMD3<Float>, up: SIMD3<Float>, forward: SIMD3<Float>) { (right, cross(right, forward), forward) }

    /// How far to the right something is on screen, roughly.
    func side(_ point: SIMD3<Float>) -> Float { dot(point - focus, right) }

    func project(_ point: SIMD3<Float>, in size: CGSize) -> CGPoint? {
        let way = point - eye, depth = dot(way, forward)
        guard depth > 0.5, size.height > 0 else { return nil }
        let scale = Float(size.height) / 2 / tan(Self.fieldOfView * .pi / 360) / depth
        let up = cross(right, forward)
        return CGPoint(x: size.width / 2 + CGFloat(dot(way, right) * scale),
                       y: size.height / 2 - CGFloat(dot(way, up) * scale))
    }

    /// Finds the distance and the push in both directions that bring all points into the space between the margins.
    /// Judged by the usual view, so that turning the network does not make it jump.
    /// `isSmall` if it only has to look good on the screen on the desk.
    mutating func fit(_ points: [SIMD3<Float>], in size: CGSize, left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat, isSmall: Bool = false) {
        let wide = Float(size.width - left - right), high = Float(size.height - top - bottom)
        guard wide > 0, high > 0, !points.isEmpty else { return }
        var usual = Viewpoint(focus: focus)
        // Where everything has to be small, look down from higher up. That keeps the rows and their names apart.
        let across = points.map(\.x), units = (across.max() ?? 0) - (across.min() ?? 0)
        if isSmall { usual.pitch = Self.low } else { usual.pitch += 0.34 * min(1, max(0, (44 - wide / max(units, 12)) / 20)) }
        // Pushing and stepping back change each other a little. A few rounds settle it.
        for _ in 0..<8 {
            let places = points.compactMap { usual.project($0, in: size) }
            guard let first = places.map(\.x).min().map(Float.init), let last = places.map(\.x).max().map(Float.init), last > first,
                  let highest = places.map(\.y).min().map(Float.init), let lowest = places.map(\.y).max().map(Float.init) else { return }
            // Two or three places alone would fill the picture. They don't have to.
            usual.stretch = max(0.8, usual.stretch * max((last - first) / wide, (lowest - highest) / high))
            let perPixel = 2 * tan(Self.fieldOfView * .pi / 360) / Float(size.height)
            usual.slide += ((first + last) / 2 - Float(left) - wide / 2) * perPixel
            // With room to spare the network goes to the bottom, and the city gets the rest.
            let spare = max(0, high - (lowest - highest))
            usual.lift += (Float(size.height - bottom) - spare * 0.22 - lowest) * perPixel
        }
        stretch = usual.stretch
        slide = usual.slide
        lift = usual.lift
        pitch = usual.pitch
    }

    /// Moves the picture up by so many points.
    mutating func raise(by points: CGFloat, in size: CGSize) {
        lift -= Float(points / size.height) * 2 * tan(Self.fieldOfView * .pi / 360)
    }

    mutating func turn(_ dx: Float, _ dy: Float) {
        yaw -= dx * 0.006
        pitch = min(1.35, max(0.12, pitch + dy * 0.006))
    }

    mutating func zoom(_ factor: Float) { distance = min(36, max(9, distance * factor)) }
}
