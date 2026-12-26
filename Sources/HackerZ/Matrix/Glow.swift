import Metal
import MetalKit
import MetalPerformanceShaders
import RealityKit
import Synchronization

/// Turns the bare 3D picture into a place: sky, haze, water that mirrors what stands in it, neon glow,
/// scanlines and the red edges of a lockdown. The shaders are in `GlowShader`.
///
/// RealityKit has a BloomComponent, but on macOS 27.3 its glow trails behind a moving camera.
nonisolated struct Glow: PostProcessEffect, @unchecked Sendable {
    /// Light that falls on the water.
    struct Lamp {
        /// Where, how wide squared, and how strong.
        var place: SIMD4<Float>
        var color: SIMD4<Float>
        static let most = 32
    }

    /// Everything the shaders have to know. The same as `Frame` over there.
    struct Frame {
        /// Each has something else in its last place, see the shader.
        var eye = SIMD4<Float>.zero, right = SIMD4<Float>.zero, up = SIMD4<Float>.zero, forward = SIMD4<Float>(0, 0, -1, 0)
        var zenith = SIMD4<Float>.zero, middle = SIMD4<Float>.zero, horizon = SIMD4<Float>.zero, glow = SIMD4<Float>.zero
        var depth = SIMD4<Float>.zero
    }

    /// The flat in front of the network, as long as you are in it. The same as `Room` over there.
    struct Room {
        var eye = SIMD4<Float>.zero, right = SIMD4<Float>.zero, up = SIMD4<Float>.zero, forward = SIMD4<Float>.zero
        var bounds = SIMD4<Float>.zero, home = SIMD4<Float>.zero, screen = SIMD4<Float>.zero, wall = SIMD4<Float>.zero, wallUp = SIMD4<Float>.zero
        /// The lamp, the screens, the city and the neon, as in `create_flat.py`.
        var lights = (SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero, SIMD4<Float>.zero)
    }

    /// What the flat looks like, loaded once.
    struct Photographs: @unchecked Sendable { let textures: [any MTLTexture] }

    /// Changed by the scene while the effect runs.
    final class Mood: Sendable {
        let frame = Mutex(Frame())
        let lamps = Mutex<[Lamp]>([])
        let room = Mutex<Room?>(nil)
        let photographs = Mutex<Photographs?>(nil)
        /// Pictures that the graphics chip has finished. Stops counting after the first few.
        let pictures = Mutex(0)
        var isDrawn: Bool { pictures.withLock { $0 >= 3 } }
    }

    let mood: Mood
    // Only touched by RealityKit's render thread.
    private var room: (any MTLComputePipelineState)?, stage: (any MTLTexture)?
    private var water: (any MTLComputePipelineState)?, bright: (any MTLComputePipelineState)?, combine: (any MTLComputePipelineState)?
    private var mirror: (any MTLTexture)?, calm: (any MTLTexture)?, light: (any MTLTexture)?, tight: (any MTLTexture)?, wide: (any MTLTexture)?
    private var calmBlur: MPSImageGaussianBlur?, tightBlur: MPSImageGaussianBlur?, wideBlur: MPSImageGaussianBlur?

    init(mood: Mood) { self.mood = mood }

    mutating func prepare(for device: any MTLDevice) {
        // Without the shaders the scene is drawn plain, see below.
        do {
            let library = try device.makeLibrary(source: GlowShader.source, options: nil)
            func step(_ name: String) throws -> (any MTLComputePipelineState)? { try library.makeFunction(name: name).map(device.makeComputePipelineState) }
            room = try step("room")
            (water, bright, combine) = (try step("water"), try step("bright"), try step("combine"))
        } catch { print("HackerZ: the picture stays plain. \(error)") }
        develop(on: device)
    }

    /// Loads the photographs of the flat. They are large, so nobody waits for them here.
    private func develop(on device: any MTLDevice) {
        guard mood.photographs.withLock({ $0 == nil }), let folder = Resources.folder("Flat") else { return }
        let names = ["front", "back"].flatMap { layer in ["lamp", "screens", "city", "neon"].map { "\(layer)_\($0).jpg" } } + ["window.png", "city.jpg"]
        Task.detached(priority: .userInitiated) { [mood] in
            let loader = MTKTextureLoader(device: device)
            let options: [MTKTextureLoader.Option: Any] = [.SRGB: true, .generateMipmaps: true, .allocateMipmaps: true, .textureStorageMode: MTLStorageMode.private.rawValue]
            do {
                let textures = try names.map { try loader.newTexture(URL: folder.appending(path: $0), options: options) }
                mood.photographs.withLock { $0 = Photographs(textures: textures) }
            } catch { print("HackerZ: no pictures of the flat. \(error)") }
        }
    }

    mutating func postProcess(context: borrowing PostProcessEffectContext<any MTLCommandBuffer>) {
        let commands = context.commandBuffer, scene = context.sourceColorTexture, depth = context.sourceDepthTexture, out = context.targetColorTexture
        if !mood.isDrawn {
            commands.addCompletedHandler { [mood] _ in mood.pictures.withLock { $0 += 1 } }
        }
        resize(for: scene, context.device)
        guard let water, let bright, let combine, let mirror, let calm, let light, let tight, let wide, let calmBlur, let tightBlur, let wideBlur else {
            let copy = commands.makeBlitCommandEncoder()
            copy?.copy(from: scene, to: out)
            copy?.endEncoding()
            return
        }
        var frame = mood.frame.withLock { $0 }, lamps = mood.lamps.withLock { Array($0.prefix(Lamp.most)) }
        let lens = context.projection
        frame.right.w = 1 / lens.columns.0.x
        frame.up.w = 1 / lens.columns.1.y
        frame.depth.x = lens.columns.2.z
        frame.depth.y = lens.columns.3.z
        frame.depth.w = Float(lamps.count)
        if lamps.isEmpty { lamps = [Lamp(place: .zero, color: .zero)] }

        // At the desk the network is only what the large screen shows.
        var flat = mood.room.withLock { $0 }
        var picture = scene
        if let there = flat, let room, let photographs = mood.photographs.withLock({ $0 }), let stage = stage(like: scene, context.device) {
            run(room, on: [scene, depth] + photographs.textures + [stage], commands, frame, room: there)
            picture = stage
        } else { flat = nil }
        run(water, on: [scene, depth, mirror], commands, frame, lamps)
        calmBlur.encode(commandBuffer: commands, sourceTexture: mirror, destinationTexture: calm)
        run(bright, on: [picture, depth, light], commands, frame, room: flat)
        tightBlur.encode(commandBuffer: commands, sourceTexture: light, destinationTexture: tight)
        wideBlur.encode(commandBuffer: commands, sourceTexture: light, destinationTexture: wide)
        run(combine, on: [picture, depth, calm, tight, wide, out], commands, frame, room: flat)
    }

    private mutating func stage(like scene: any MTLTexture, _ device: any MTLDevice) -> (any MTLTexture)? {
        if let stage, stage.width == scene.width, stage.height == scene.height { return stage }
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: scene.width, height: scene.height, mipmapped: false)
        plan.usage = [.shaderRead, .shaderWrite]
        plan.storageMode = .private
        stage = device.makeTexture(descriptor: plan)
        return stage
    }

    private mutating func resize(for scene: any MTLTexture, _ device: any MTLDevice) {
        let width = max(1, scene.width / 2), height = max(1, scene.height / 2)
        guard light?.width != width || light?.height != height else { return }
        func texture(_ share: Float = 1) -> (any MTLTexture)? {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: max(1, Int(Float(width) * share)), height: max(1, Int(Float(height) * share)), mipmapped: false)
            plan.usage = [.shaderRead, .shaderWrite]
            plan.storageMode = .private
            return device.makeTexture(descriptor: plan)
        }
        light = texture()
        tight = texture()
        wide = texture()
        // Following mirrored rays is the most work, and moving water needs no sharp picture.
        let share = min(1, 900 / Float(height))
        mirror = texture(share)
        calm = texture(share)
        calmBlur = MPSImageGaussianBlur(device: device, sigma: max(0.7, Float(height) * share * 0.0013))
        tightBlur = MPSImageGaussianBlur(device: device, sigma: Float(height) * 0.005)
        wideBlur = MPSImageGaussianBlur(device: device, sigma: Float(height) * 0.026)
    }

    /// The last texture is the one that is written.
    private func run(_ step: any MTLComputePipelineState, on textures: [any MTLTexture], _ commands: any MTLCommandBuffer, _ frame: Frame, _ lamps: [Lamp] = [], room: Room? = nil) {
        guard let encoder = commands.makeComputeCommandEncoder(), let target = textures.last else { return }
        encoder.setComputePipelineState(step)
        for (index, texture) in textures.enumerated() { encoder.setTexture(texture, index: index) }
        var frame = frame
        encoder.setBytes(&frame, length: MemoryLayout<Frame>.stride, index: 0)
        if !lamps.isEmpty { encoder.setBytes(lamps, length: MemoryLayout<Lamp>.stride * lamps.count, index: 1) }
        var room = room ?? Room()
        encoder.setBytes(&room, length: MemoryLayout<Room>.stride, index: 2)
        encoder.dispatchThreads(MTLSize(width: target.width, height: target.height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: step.threadExecutionWidth, height: 8, depth: 1))
        encoder.endEncoding()
    }
}
