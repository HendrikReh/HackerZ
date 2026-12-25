import CoreGraphics
import simd

/// Where the camera is, and how to get from a point in the network to a point on screen.
struct Viewpoint: Equatable {
    static let fieldOfView: Float = 42

    var yaw: Float = -0.12, pitch: Float = 0.8, distance: Float = 22.5
    var focus: SIMD3<Float> = .zero
    /// Steps back in narrow windows, so that both ends of the network stay visible.
    var stretch: Float = 1

    var eye: SIMD3<Float> {
        focus + distance * stretch * SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
    }

    private var forward: SIMD3<Float> { normalize(focus - eye) }
    private var right: SIMD3<Float> { normalize(cross(forward, [0, 1, 0])) }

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

    mutating func fit(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        stretch = max(1, 1.78 * Float(size.height / size.width))
    }

    mutating func turn(_ dx: Float, _ dy: Float) {
        yaw -= dx * 0.006
        pitch = min(1.35, max(0.12, pitch + dy * 0.006))
    }

    mutating func zoom(_ factor: Float) { distance = min(36, max(9, distance * factor)) }
}
