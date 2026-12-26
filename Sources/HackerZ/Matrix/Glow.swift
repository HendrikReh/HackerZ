import Metal
import MetalPerformanceShaders
import RealityKit
import Synchronization

/// Neon glow, scanlines and the red edges of a lockdown.
///
/// RealityKit has a BloomComponent, but on macOS 27.3 its glow trails behind a moving camera.
nonisolated struct Glow: PostProcessEffect, @unchecked Sendable {
    /// Changed by the scene while the effect runs.
    final class Mood: Sendable {
        /// 0 is calm, 1 is a flash of red around the edges.
        let alarm = Mutex<Float>(0)
        /// Pictures that the graphics chip has finished. Stops counting after the first few.
        let pictures = Mutex(0)
        var isDrawn: Bool { pictures.withLock { $0 >= 3 } }
    }

    let mood: Mood
    // Only touched by RealityKit's render thread.
    private var bright: (any MTLComputePipelineState)?, combine: (any MTLComputePipelineState)?
    private var light: (any MTLTexture)?, tight: (any MTLTexture)?, wide: (any MTLTexture)?
    private var tightBlur: MPSImageGaussianBlur?, wideBlur: MPSImageGaussianBlur?

    init(mood: Mood) { self.mood = mood }

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);

    kernel void bright(texture2d<float> scene [[texture(0)]], texture2d<float, access::write> light [[texture(1)]],
                       uint2 p [[thread_position_in_grid]]) {
        float2 uv = (float2(p) + 0.5) / float2(light.get_width(), light.get_height());
        float3 c = scene.sample(smooth, uv).rgb;
        light.write(float4(c * smoothstep(0.18, 0.6, max(c.r, max(c.g, c.b))), 1), p);
    }

    kernel void combine(texture2d<float> scene [[texture(0)]], texture2d<float> tight [[texture(1)]],
                        texture2d<float> wide [[texture(2)]], texture2d<float, access::write> out [[texture(3)]],
                        constant float &alarm [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
        float2 size = float2(out.get_width(), out.get_height());
        float2 uv = (float2(p) + 0.5) / size;
        float3 c = scene.read(p).rgb + tight.sample(smooth, uv).rgb * 0.8 + wide.sample(smooth, uv).rgb * 1.1;
        float2 q = uv - 0.5;
        float edge = dot(q, q);
        c *= 1.0 - edge * 0.9;
        c += float3(0.5, 0.03, 0.02) * alarm * smoothstep(0.12, 0.5, edge);
        float period = size.y > 1300 ? 6.0 : 3.0;
        c *= 0.94 + 0.06 * sin(float(p.y) * 6.28318 / period);
        out.write(float4(c, 1), p);
    }
    """

    mutating func prepare(for device: any MTLDevice) {
        // Without the shaders the scene is drawn plain, see below.
        guard let library = try? device.makeLibrary(source: Self.source, options: nil),
              let first = library.makeFunction(name: "bright"), let second = library.makeFunction(name: "combine") else { return }
        bright = try? device.makeComputePipelineState(function: first)
        combine = try? device.makeComputePipelineState(function: second)
    }

    mutating func postProcess(context: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
        let commands = context.commandBuffer, scene = context.sourceColorTexture, out = context.targetColorTexture
        if !mood.isDrawn {
            commands.addCompletedHandler { [mood] _ in mood.pictures.withLock { $0 += 1 } }
        }
        resize(for: scene, context.device)
        guard let bright, let combine, let light, let tight, let wide, let tightBlur, let wideBlur else {
            let copy = commands.makeBlitCommandEncoder()
            copy?.copy(from: scene, to: out)
            copy?.endEncoding()
            return
        }
        run(bright, on: [scene, light], commands)
        tightBlur.encode(commandBuffer: commands, sourceTexture: light, destinationTexture: tight)
        wideBlur.encode(commandBuffer: commands, sourceTexture: light, destinationTexture: wide)
        run(combine, on: [scene, tight, wide, out], commands, alarm: mood.alarm.withLock { $0 })
    }

    private mutating func resize(for scene: any MTLTexture, _ device: any MTLDevice) {
        let width = max(1, scene.width / 2), height = max(1, scene.height / 2)
        guard light?.width != width || light?.height != height else { return }
        func texture() -> (any MTLTexture)? {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false)
            plan.usage = [.shaderRead, .shaderWrite]
            plan.storageMode = .private
            return device.makeTexture(descriptor: plan)
        }
        light = texture()
        tight = texture()
        wide = texture()
        tightBlur = MPSImageGaussianBlur(device: device, sigma: Float(height) * 0.005)
        wideBlur = MPSImageGaussianBlur(device: device, sigma: Float(height) * 0.026)
    }

    /// The last texture is the one that is written.
    private func run(_ step: any MTLComputePipelineState, on textures: [any MTLTexture], _ commands: any MTLCommandBuffer, alarm: Float = 0) {
        guard let encoder = commands.makeComputeCommandEncoder(), let target = textures.last else { return }
        encoder.setComputePipelineState(step)
        for (index, texture) in textures.enumerated() { encoder.setTexture(texture, index: index) }
        var alarm = alarm
        encoder.setBytes(&alarm, length: MemoryLayout<Float>.size, index: 0)
        encoder.dispatchThreads(MTLSize(width: target.width, height: target.height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: step.threadExecutionWidth, height: 8, depth: 1))
        encoder.endEncoding()
    }
}
