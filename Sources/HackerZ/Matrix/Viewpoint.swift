import CoreGraphics
import simd

/// Where the camera is, and how to get from a point in the network to a point on screen.
struct Viewpoint: Equatable {
    static let fieldOfView: Float = 42

    var yaw: Float = -0.12, pitch: Float = 0.8, distance: Float = 22.5
    var focus: SIMD3<Float> = .zero
    /// Steps back in narrow windows, so that both ends of the network stay visible.
    var stretch: Float = 1
    /// How far the picture is pushed sideways, as a share of the distance. The free space is rarely in the middle.
    var slide: Float = 0

    /// What the camera looks at.
    var center: SIMD3<Float> { focus + right * slide * distance * stretch }
    var eye: SIMD3<Float> {
        center + distance * stretch * SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
    }

    private var forward: SIMD3<Float> { -SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) }
    private var right: SIMD3<Float> { [cos(yaw), 0, -sin(yaw)] }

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

    /// Finds the distance and the sideways push that bring all points into the space between the margins.
    /// Judged by the usual view, so that turning the network does not make it jump.
    mutating func fit(_ points: [SIMD3<Float>], in size: CGSize, left: CGFloat, right: CGFloat) {
        let room = Float(size.width - left - right)
        guard room > 0, size.height > 0, !points.isEmpty else { return }
        var usual = Viewpoint(focus: focus)
        // Pushing and stepping back change each other a little. A few rounds settle it.
        for _ in 0..<6 {
            let places = points.compactMap { usual.project($0, in: size).map { Float($0.x) } }
            guard let first = places.min(), let last = places.max(), last > first else { return }
            // Never closer than this, or the lowest node is cut off at the bottom.
            usual.stretch = max(1.14, usual.stretch * (last - first) / room)
            let wanted = Float(left) + room / 2
            let perPixel = 2 * tan(Self.fieldOfView * .pi / 360) / Float(size.height)
            usual.slide += ((first + last) / 2 - wanted) * perPixel
        }
        stretch = usual.stretch
        slide = usual.slide
    }

    mutating func turn(_ dx: Float, _ dy: Float) {
        yaw -= dx * 0.006
        pitch = min(1.35, max(0.12, pitch + dy * 0.006))
    }

    mutating func zoom(_ factor: Float) { distance = min(36, max(9, distance * factor)) }
}
