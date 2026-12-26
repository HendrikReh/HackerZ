import AppKit
import HackerZCore
import RealityKit
import SwiftUI

/// Every house has a character of its own: its light, its water, and what stands around it.
/// The colours of places, ICE and programs mean something and are the same everywhere.
nonisolated struct Look: Sendable {
    /// The sky from the top to the horizon, and the warm light of the city on one side of it.
    var zenith: SIMD3<Float>, middle: SIMD3<Float>, horizon: SIMD3<Float>, glow: SIMD3<Float>
    /// Where the warm light is. 0 is straight behind the network.
    var glowYaw: Float
    /// 0 is black glass, 1 is a harbour with some wind.
    var ripple: Float
    /// How strong the lines on the water are.
    var grid: Float
    /// The tone of the metal.
    var metal: SIMD3<Float>
    /// Models that stand around the network.
    var scenery: [String]

    /// The colours as they are on screen.
    private init(_ zenith: Int, _ middle: Int, _ horizon: Int, glow: Int, at glowYaw: Float, ripple: Float, grid: Float, metal: Int, scenery: [String] = ["skyline"]) {
        (self.zenith, self.middle, self.horizon, self.glow) = (Self.light(zenith), Self.light(middle), Self.light(horizon), Self.light(glow))
        (self.glowYaw, self.ripple, self.grid, self.scenery) = (glowYaw, ripple, grid, scenery)
        self.metal = SIMD3(Float(metal >> 16 & 255), Float(metal >> 8 & 255), Float(metal & 255)) / 255
    }

    private static func light(_ hex: Int) -> SIMD3<Float> {
        func part(_ shift: Int) -> Float { pow(Float(hex >> shift & 255) / 255, 2.2) }
        return SIMD3(part(16), part(8), part(0))
    }

    static func of(_ scenario: Scenario) -> Look {
        switch scenario.id {
        // The harbour, wide awake at night.
        case "vesper-nine": Look(0x03081b, 0x101836, 0x3f8790, glow: 0xb56a3c, at: 0.75, ripple: 1, grid: 0.6, metal: 0x3c5a78, scenery: ["skyline", "harbour"])
        // A pawnbroker's evening, warm and a little dirty.
        case "pawnshop": Look(0x0a0716, 0x24142e, 0x8a4f4a, glow: 0xd08040, at: -0.5, ripple: 0.7, grid: 0.35, metal: 0x5d4c58)
        // Everything here is polished.
        case "concord": Look(0x05060f, 0x151a33, 0x5f74a8, glow: 0x8a7fc0, at: 0.4, ripple: 0.12, grid: 0.9, metal: 0x55617d)
        // Sodium light and smoke.
        case "grid": Look(0x0a0906, 0x231c18, 0x8f6a35, glow: 0xe08a2c, at: 0.1, ripple: 0.45, grid: 0.5, metal: 0x5a5348)
        // The deck you learn on: a clear morning.
        case _ where scenario.isPractice: Look(0x061018, 0x12303c, 0x5fa9a4, glow: 0xd9a27a, at: -0.7, ripple: 0.4, grid: 0.7, metal: 0x4a6672)
        // Meridian: a clinic keeps its floors clean.
        default: Look(0x020714, 0x0c1a33, 0x3a7d9c, glow: 0x7a5a78, at: -0.65, ripple: 0.22, grid: 0.75, metal: 0x46607c)
        }
    }

    /// The sky as metal sees it, all around. Without this there is nothing to shine.
    func surroundings() -> CGImage? {
        let width = 512, height = 256
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let up = cos(Float(y) / Float(height - 1) * .pi)
            for x in 0..<width {
                let yaw = (Float(x) / Float(width) - 0.5) * 2 * .pi
                var color = up > 0 ? middle + (zenith - middle) * min(1, up * 1.4) : middle * 0.25
                color += horizon * exp(-abs(up) * 7) * 1.5
                color += glow * exp(-abs(up) * 5) * pow(max(0, cos(yaw - glowYaw)), 3) * 1.6
                // A few long lamps high above. They become the bright lines on edges and domes.
                let lamp = exp(-pow((up - 0.72) * 9, 2)) * pow(max(0, sin(yaw * 3 + 0.6)), 8)
                color += (horizon + SIMD3(0.25, 0.3, 0.35)) * lamp * 1.6
                for part in 0..<3 { pixels[(y * width + x) * 4 + part] = UInt8(255 * pow(min(1, max(0, color[part])), 1 / 2.2)) }
            }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)
    }
}
