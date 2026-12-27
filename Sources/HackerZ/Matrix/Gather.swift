import RealityKit

/// Makes one shape out of many that look the same and never move apart.
///
/// For every picture RealityKit walks through all shapes, and that is most of what the processor has to do.
/// How large a shape is makes no difference to it. Only the graphics chip sees every triangle, and that has time.
extension Entity {
    /// Everything in here whose name begins like this, without what is inside of it.
    func parts(named prefix: String) -> [Entity] {
        Array(children).flatMap { $0.name.hasPrefix(prefix) ? [$0] : $0.parts(named: prefix) }
    }

    /// Joins the parts of each kind. What turns by itself is left alone, and so is what is transparent.
    func gather(_ kinds: [String] = ["core", "edge", "pane", "light", "warm", "beacon"]) {
        for kind in kinds {
            let found = parts(named: kind), shapes = found.flatMap(\.shapes)
            guard shapes.count > 1, let whole = join(shapes) else { continue }
            whole.name = kind
            for part in found { part.removeFromParent() }
            addChild(whole)
        }
    }

    private var shapes: [ModelEntity] { [self as? ModelEntity].compactMap(\.self) + children.flatMap(\.shapes) }

    /// Looks like the first of them. Nil if one is built in a way that nobody expected.
    private func join(_ shapes: [ModelEntity]) -> ModelEntity? {
        var places: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], tangents: [SIMD3<Float>] = [], bitangents: [SIMD3<Float>] = []
        var spots: [SIMD2<Float>] = [], corners: [UInt32] = []
        for shape in shapes {
            guard let contents = shape.model?.mesh.contents else { return nil }
            for instance in contents.instances {
                let place = shape.transformMatrix(relativeTo: self) * instance.transform
                let turn = simd_float3x3(place.columns.0.xyz, place.columns.1.xyz, place.columns.2.xyz), upright = turn.inverse.transpose
                for part in contents.models[instance.model]?.parts.map(\.self) ?? [] {
                    let count = part.positions.count, start = UInt32(places.count)
                    guard let triangles = part.triangleIndices, let up = part.normals, up.count == count else { return nil }
                    /// Shapes without a texture may lack the rest.
                    func all<T>(_ buffer: MeshBuffer<T>?, or none: T) -> [T] {
                        buffer.map(\.elements).flatMap { $0.count == count ? $0 : nil } ?? Array(repeating: none, count: count)
                    }
                    places += part.positions.elements.map { (place * SIMD4($0, 1)).xyz }
                    normals += up.elements.map { normalize(upright * $0) }
                    tangents += all(part.tangents, or: [1, 0, 0]).map { normalize(turn * $0) }
                    bitangents += all(part.bitangents, or: [0, 0, 1]).map { normalize(turn * $0) }
                    spots += all(part.textureCoordinates, or: .zero)
                    corners += triangles.elements.map { $0 + start }
                }
            }
        }
        var part = MeshResource.Part(id: "all", materialIndex: 0)
        part.positions = MeshBuffer(places)
        part.normals = MeshBuffer(normals)
        part.tangents = MeshBuffer(tangents)
        part.bitangents = MeshBuffer(bitangents)
        part.textureCoordinates = MeshBuffer(spots)
        part.triangleIndices = MeshBuffer(corners)
        var contents = MeshResource.Contents()
        contents.models = [MeshResource.Model(id: "all", parts: [part])]
        contents.instances = [MeshResource.Instance(id: "all", model: "all")]
        guard let mesh = try? MeshResource.generate(from: contents) else { return nil }
        let whole = ModelEntity(mesh: mesh, materials: Array((shapes[0].model?.materials ?? []).prefix(1)))
        if let light = shapes[0].components[ImageBasedLightReceiverComponent.self] { whole.components.set(light) }
        return whole
    }
}

private extension SIMD4<Float> { var xyz: SIMD3<Float> { [x, y, z] } }

/// One shape that is drawn at many places. All of them look the same.
final class Swarm {
    let entity: ModelEntity
    private let places: LowLevelInstanceData
    private var latest: [simd_float4x4] = []

    init?(of mesh: MeshResource, _ material: any Material, most: Int) {
        // Large enough for any network, so that it never counts as out of sight.
        let everywhere = BoundingBox(min: .one * -60, max: .one * 60)
        guard most > 0, let places = try? LowLevelInstanceData(instanceCount: most),
              let component = try? MeshInstancesComponent(mesh: mesh, instances: places, bounds: everywhere) else { return nil }
        self.places = places
        entity = ModelEntity(mesh: mesh, materials: [material])
        entity.components.set(component)
        entity.isEnabled = false
    }

    func show(_ matrices: [simd_float4x4]) {
        guard matrices != latest else { return }
        latest = matrices
        entity.isEnabled = !matrices.isEmpty
        guard !matrices.isEmpty else { return }
        places.instanceCount = min(matrices.count, places.instanceCapacity)
        places.replaceMutableTransforms { for (index, matrix) in matrices.prefix($0.count).enumerated() { $0[index] = matrix } }
    }
}
