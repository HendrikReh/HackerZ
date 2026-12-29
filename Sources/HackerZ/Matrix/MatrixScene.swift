import AppKit
import HackerZCore
import RealityKit
import SwiftUI

/// The network in 3D. Shows what the session tells it to and knows no rules.
@Observable
final class MatrixScene {
    /// Moves with the camera. The labels on top are placed with it.
    private(set) var view = Viewpoint()
    /// Where each piece of ICE is right now, including halfway between two nodes.
    private(set) var icePositions: [String: SIMD3<Float>] = [:]
    /// Where something moves that you only hear.
    private(set) var rumourPositions: [String: SIMD3<Float>] = [:]
    private(set) var problem: String?

    @ObservationIgnored private var targets: Set<NodeID> = []
    @ObservationIgnored var reducesMotion = false
    @ObservationIgnored let root = Entity()
    @ObservationIgnored let mood: Glow.Mood
    /// True at the desk. The 3D view stays, but with nothing in it RealityKit draws nothing.
    @ObservationIgnored var isResting = false { didSet { root.isEnabled = !isResting } }

    /// Shows itself off on the start and end screens, without a game: ICE walks its rounds, the camera sways.
    @ObservationIgnored private var isPosing = false
    /// The flat that this network is seen from. Every network is, but only one at a time.
    @ObservationIgnored private let flat: Flat
    /// Whether you sit at the desk, and the network is on the large screen.
    @ObservationIgnored private var isAtHome = false
    /// On the way through the screen, in or out. Nothing can be clicked then.
    private(set) var isCrossing = false
    /// How the network has to be seen from the desk.
    @ObservationIgnored private var outlook = Viewpoint(pitch: Viewpoint.low, distance: 60)
    @ObservationIgnored private var poseTime: Float = 0
    @ObservationIgnored private var rounds = 0

    @ObservationIgnored private let scenario: Scenario
    @ObservationIgnored private let look: Look
    @ObservationIgnored private let camera = PerspectiveCamera()
    @ObservationIgnored private var isCameraPlaced = false
    @ObservationIgnored private var followed: NodeID?
    @ObservationIgnored private var models: [String: Entity] = [:]
    @ObservationIgnored private var nodes: [NodeID: Entity] = [:]
    /// What stands for a place in the dark as long as you know nothing else of it.
    @ObservationIgnored private var shades: [NodeID: Entity] = [:]
    @ObservationIgnored private var links: [Bridge] = []
    /// What all ways are made of, and what travels on them. Those that you can take right now are brighter.
    @ObservationIgnored private var decks: Swarm?
    @ObservationIgnored private var rails: (usual: Swarm, bright: Swarm)?
    @ObservationIgnored private var freight: (usual: Swarm, bright: Swarm)?
    /// Moves the water, the clouds and the freight. Stands still for those who want less motion.
    @ObservationIgnored private var time: Float = 0
    /// What is on show of every place. Everything, unless the network is dark.
    @ObservationIgnored private var insights: [NodeID: Insight] = [:]
    @ObservationIgnored private var rumours: [String: Entity] = [:]
    /// The light that every place throws on the water.
    @ObservationIgnored private var shines: [NodeID: (color: Color, strength: Float)] = [:]
    /// Things that have just turned up grow into place.
    @ObservationIgnored private var growths: [(entity: Entity, size: SIMD3<Float>, onlyInLength: Bool, age: Float)] = []
    /// The space for the network, to find it again when there is more of it.
    @ObservationIgnored private var room: (size: CGSize, left: CGFloat, right: CGFloat, taken: [CGRect]?)?
    var window: CGSize? { room?.size }
    /// The height of the tutor's card, which stands in front of the network.
    @ObservationIgnored private var card: CGFloat = 0
    @ObservationIgnored private var ice: [String: Entity] = [:]
    @ObservationIgnored private var steps: [String: ModelEntity] = [:]
    /// A small light for every running program, at the node it works on.
    @ObservationIgnored private var indicator: ModelEntity?
    @ObservationIgnored private var lamps: [Entity] = []
    @ObservationIgnored private var you: Entity?
    @ObservationIgnored private var record: Entity?
    @ObservationIgnored private var echo: Entity?
    @ObservationIgnored private var relic: Entity?
    /// Something that sells, at every place where you have seen it.
    @ObservationIgnored private var bags: [Entity] = []
    /// Parts that turn, each with the direction that is up for it.
    @ObservationIgnored private var spinners: [(part: Entity, up: SIMD3<Float>)] = []
    @ObservationIgnored private var glides: [Glide] = []
    @ObservationIgnored private var ripples: [(entity: Entity, age: Float, size: Float)] = []
    @ObservationIgnored private var goal = Viewpoint()
    /// How steeply the camera looks down, as long as nobody turns it.
    @ObservationIgnored private var usualPitch = Viewpoint().pitch
    @ObservationIgnored private var alarm: Float = 0
    @ObservationIgnored private var alarmGoal: Float = 0
    @ObservationIgnored private var paints: [Paint: UnlitMaterial] = [:]
    /// What all dark parts are made of.
    @ObservationIgnored private var metal: (any RealityKit.Material)?
    /// Makes the metal mirror the sky of this house.
    @ObservationIgnored private let shine = Entity()
    /// See-through light, only added to what is behind it.
    @ObservationIgnored private var veil: UnlitMaterial?
    /// The way in, as long as it lasts.
    @ObservationIgnored private var flight: Flight?
    @ObservationIgnored private var building: Task<Void, Never>?
    /// The latest game, for whatever arrives before the models are loaded.
    @ObservationIgnored private var latest: Game?

    /// Above the harbour. The platforms stand in it.
    static let water: Float = -4.6
    /// Places are built larger than the models are.
    private static let size: Float = 1.24
    /// From the middle of a place to the upper side of its platform.
    private static let deck: Float = -0.98 * size
    private struct Flight {
        let from: Viewpoint
        /// Backwards, away from the network and out of the screen.
        let isOut: Bool
        let length: Float
        var age: Float = 0
    }
    /// The way in is worth seeing. After the first time, less of it.
    @ObservationIgnored private var hasFlown = false

    /// A way that you can't take right now.
    private static let rail = Color(red: 0.2, green: 0.52, blue: 0.62)

    /// Red edges. Weak enough to read the exits through it, with a short flash when it starts.
    private static let lockdownRed: Float = 0.3

    private struct Glide {
        let entity: Entity
        let from, to: SIMD3<Float>
        let length: Float
        var age: Float = 0
        var isPulse = false
    }

    private struct Paint: Hashable { let color: Color; let strength: Float }

    /// A way between two places, with whatever is on it.
    private struct Bridge {
        let edge: Scenario.Edge
        /// Says where it is, how long, and whether it is there at all. What you see of it is a `Swarm`.
        let entity: Entity
        let arrows: [Entity]
        let from, to: SIMD3<Float>
        /// How many boxes travel on it.
        let freight: Int
        /// Whether you can take it right now.
        var isWay = false
    }

    init(_ scenario: Scenario, mood: Glow.Mood, flat: Flat) {
        self.flat = flat
        self.scenario = scenario
        self.mood = mood
        look = .of(scenario)
    }

    func matches(_ plan: Scenario) -> Bool {
        scenario.nodes.map(\.position) == plan.nodes.map(\.position) && scenario.edges.count == plan.edges.count
    }

    func position(_ node: NodeID) -> SIMD3<Float> {
        guard let p = scenario.node(node)?.position, p.count == 3 else { return .zero }
        return [p[0], p[1], p[2]]
    }

    /// Invert Viewpoint.project. Intersect the ray with two short cylinders
    /// in model space so batching the metal does not cost us picking.
    func pick(_ point: CGPoint, in size: CGSize, game: Game) -> NodeID? {
        guard size.height > 0 else { return nil }
        let screen = Float(size.height) / 2 / tan(Viewpoint.fieldOfView * .pi / 360)
        let x = Float(point.x - size.width / 2) / screen, y = Float(size.height / 2 - point.y) / screen
        let axes = view.axes, ray = axes.forward + x * axes.right + y * axes.up
        let horizontal = SIMD2(ray.x, ray.z), length = length_squared(horizontal)
        guard length > 0, ray.y < 0 else { return nil }
        var best = Float.infinity, target: NodeID?
        for node in scenario.nodes where game.insight(node.id) > .none {
            let origin = (view.eye - position(node.id)) / Self.size
            let offset = SIMD2(origin.x, origin.z)
            let middle = -dot(offset, horizontal) / length
            let miss = length_squared(offset + horizontal * middle)
            func test(_ radius: Float, bottom: Float, top: Float) {
                guard miss <= radius * radius else { return }
                let span = sqrt((radius * radius - miss) / length)
                let entry = max(middle - span, (top - origin.y) / ray.y)
                let exit = min(middle + span, (bottom - origin.y) / ray.y)
                if entry > 0, entry <= exit, entry < best { best = entry; target = node.id }
            }
            test(1.3, bottom: -1.24, top: -0.98)
            test(0.82, bottom: -0.98, top: 0.32)
        }
        return target
    }

    /// The edge of its platform that is closest to you. Names stand there.
    func doorstep(_ node: NodeID) -> SIMD3<Float> {
        let forward = view.axes.forward, ahead = normalize(SIMD3(forward.x, 0, forward.z))
        return position(node) + [0, Self.deck - 0.2, 0] - ahead * 1.36 * Self.size
    }

    // MARK: Building

    /// Starts loading right away, so that the network is there when the player jacks in.
    func build() async {
        let task = building ?? Task { await load() }
        building = task
        await task.value
    }

    /// Loads the models and builds everything that never changes.
    private func load() async {
        guard let folder = Resources.folder("Models") else { problem = "The 3D models are missing."; return }
        let ofTheDark: Set<String> = scenario.isDark ? ["glimpse", "rumour"] : []
        for name in Set(scenario.nodes.map(\.model)).union(["sentry", "black", "echo", "record", "you", "pile"]).union(ofTheDark).union(look.scenery) {
            do { models[name] = try await Entity(contentsOf: folder.appending(path: name + ".usdz")) }
            catch { problem = "Cannot load the model \(name)." }
            models[name]?.gather()
        }
        await prepareMaterials()

        // Everything needs something solid behind it, or the glow is cut off. The sky itself comes later, see `Glow`.
        let end = ModelEntity(mesh: .generateSphere(radius: 400), materials: [UnlitMaterial(color: .black)])
        end.scale = [-1, 1, 1]
        root.addChild(end)
        addLights()
        for name in look.scenery {
            guard let scenery = copy(name) else { continue }
            scenery.position.y = Self.water
            colour(scenery, edges: Self.horizonColor(look), strength: 0.9)
            root.addChild(scenery)
        }

        for node in scenario.nodes {
            guard let entity = copy(node.model) else { continue }
            entity.position = position(node.id)
            entity.scale = .one * Self.size
            if let pile = copy("pile") {
                pile.position.y = -1.24
                pile.scale.y = (position(node.id).y - Self.water + 0.5) / Self.size - 1.24
                entity.addChild(pile)
                entity.gather()
            }
            // Right away: without a colour of ours, a model is bright magenta.
            colour(entity, edges: Self.color(of: node), strength: 0.42)
            nodes[node.id] = entity
            root.addChild(entity)
            guard scenario.isDark, let shade = copy("glimpse") else { continue }
            shade.position = position(node.id)
            shade.scale = .one * Self.size
            colour(shade, edges: Theme.dim, strength: 0.5)
            shades[node.id] = shade
            root.addChild(shade)
        }
        links = scenario.edges.map(addBridge)
        addWays()
        // All of the metal stands still, unless it turns up bit by bit.
        if !scenario.isDark { root.gather(["core"]) }
        // Nobody has seen anything yet.
        if scenario.isDark { for node in scenario.nodes { reveal(node.id, .none) }; for link in links { show(link, false) } }
        if let marker = copy("you") {
            colour(marker, edges: .white)
            // Lights up the walls around you.
            let lamp = Entity()
            lamp.components.set(PointLightComponent(color: NSColor(srgbRed: 0.75, green: 0.93, blue: 1, alpha: 1), intensity: 52_000, attenuationRadius: 9))
            lamp.position = [0, 1.9, 1.7]
            marker.addChild(lamp)
            you = marker
            root.addChild(marker)
        }
        if let prize = copy("record") {
            colour(prize, edges: Theme.violet)
            prize.scale = .one * 1.7
            record = prize
            root.addChild(prize)
        }
        echo = addFigure()
        relic = addFigure()

        camera.camera.fieldOfViewInDegrees = Viewpoint.fieldOfView
        camera.camera.fieldOfViewOrientation = .vertical
        root.addChild(camera)
        if isAtHome, let latest { rest(latest) } else if isPosing { showOff() } else if let latest { arrange(latest, targets: targets) }
    }

    private func addFigure() -> Entity? {
        guard let figure = copy("echo") else { return nil }
        colour(figure, edges: Theme.violet)
        figure.scale = .one * 1.5
        root.addChild(figure)
        return figure
    }

    private func copy(_ model: String) -> Entity? {
        guard let entity = models[model]?.clone(recursive: true) else { return nil }
        // Blender's up is not RealityKit's up, and the export keeps the difference inside the model.
        spinners += entity.parts(named: "spin").map { ($0, normalize($0.parent?.convert(direction: [0, 1, 0], from: entity) ?? [0, 1, 0])) }
        if let metal { for part in entity.parts(named: "core") { cover(part, with: metal, mirrors: true) } }
        for part in entity.parts(named: "warm") { cover(part, with: paint(Theme.amber, 0.5)) }
        for part in entity.parts(named: "beacon") { cover(part, with: paint(Theme.red, 0.8)) }
        return entity
    }

    /// A thin bar between two points.
    private func beam(from: SIMD3<Float>, to: SIMD3<Float>, margin: Float, width: Float) -> ModelEntity {
        let entity = ModelEntity(mesh: .generateBox(size: [width, width, 1]), materials: [paint(Theme.line)])
        stretch(entity, from: from, to: to, margin: margin)
        return entity
    }

    private func stretch(_ beam: Entity, from: SIMD3<Float>, to: SIMD3<Float>, margin: Float) {
        let length = max(0.01, distance(from, to) - margin * 2)
        beam.look(at: to, from: (from + to) / 2, relativeTo: nil)
        beam.scale = [1, 1, length]
    }

    private func addBridge(_ edge: Scenario.Edge) -> Bridge {
        let lift = SIMD3<Float>(0, Self.deck - 0.05, 0), start = position(edge.a) + lift, end = position(edge.b) + lift
        let way = normalize(end - start), margin: Float = 1.1 * Self.size
        let from = start + way * margin, to = end - way * margin
        let entity = Entity()
        entity.look(at: to, from: (from + to) / 2, relativeTo: nil)
        entity.scale = [1, 1, distance(from, to)]
        root.addChild(entity)

        let arrows = (edge.oneWay ? [0.35, 0.5, 0.65] as [Float] : []).map { share -> Entity in
            let cone = ModelEntity(mesh: .generateCone(height: 0.46, radius: 0.17), materials: [paint(Theme.dim, 0.8)])
            cone.position = from + (to - from) * share + [0, 0.3, 0]
            cone.orientation = simd_quatf(from: [0, 1, 0], to: way)
            root.addChild(cone)
            return cone
        }
        return Bridge(edge: edge, entity: entity, arrows: arrows,
                      from: from + [0, 0.13, 0], to: to + [0, 0.13, 0], freight: max(1, Int(distance(from, to) / 2.4)))
    }

    private func addWays() {
        func swarm(_ mesh: MeshResource?, _ material: any RealityKit.Material, _ most: Int) -> Swarm? {
            let swarm = mesh.flatMap { Swarm(of: $0, material, most: most) }
            swarm.map { root.addChild($0.entity) }
            return swarm
        }
        func pair(_ mesh: MeshResource?, _ usual: UnlitMaterial, _ bright: UnlitMaterial, _ most: Int) -> (Swarm, Swarm)? {
            guard let usual = swarm(mesh, usual, most), let bright = swarm(mesh, bright, most) else { return nil }
            return (usual, bright)
        }
        decks = swarm(.generateBox(size: [0.46, 0.09, 1]), metal ?? paint(Theme.line, 0.1), links.count)
        decks?.entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: shine))
        let both = Entity()
        for side in [-1, 1] as [Float] {
            let rail = ModelEntity(mesh: .generateBox(size: [0.05, 0.05, 1]), materials: [paint(Self.rail)])
            rail.name = "edge"
            rail.position = [side * 0.225, 0.045, 0]
            both.addChild(rail)
        }
        both.gather()
        rails = pair((both.children.first as? ModelEntity)?.model?.mesh, paint(Self.rail, 0.6), paint(Theme.cyan), links.count)
        // Freight: small, and never anything that means something.
        freight = pair(.generateBox(size: [0.17, 0.1, 0.36], cornerRadius: 0.02), paint(Self.rail, 0.85), paint(.white, 0.8), links.reduce(0) { $0 + $1.freight })
    }

    private func placeWays() {
        let known = links.filter(\.entity.isEnabled), usual = known.filter { !$0.isWay }, bright = known.filter(\.isWay)
        decks?.show(known.map(\.entity.transform.matrix))
        rails?.usual.show(usual.map(\.entity.transform.matrix))
        rails?.bright.show(bright.map(\.entity.transform.matrix))
    }

    /// Where the freight is by now. It comes out of one house and goes into the other.
    private func moveFreight() {
        guard let freight else { return }
        var usual: [simd_float4x4] = [], bright: [simd_float4x4] = []
        for (index, link) in links.enumerated() where link.entity.isEnabled {
            let turn = link.entity.orientation
            for place in 0..<link.freight {
                // Both directions, unless there is only one.
                let isBack = !link.edge.oneWay && (index + place) % 2 == 1
                let pace = 0.75 / max(1, distance(link.from, link.to))
                let share = (time * pace + (Float(place) + Float(index % 5) * 0.19) / Float(link.freight)).truncatingRemainder(dividingBy: 1)
                let spot = mix(link.from, link.to, t: isBack ? 1 - share : share) + turn.act([isBack ? 0.1 : -0.1, 0, 0])
                let box = Transform(scale: .one * min(1, min(share, 1 - share) * 12), rotation: turn, translation: spot).matrix
                if link.isWay { bright.append(box) } else { usual.append(box) }
            }
        }
        freight.usual.show(usual)
        freight.bright.show(bright)
    }

    // MARK: Light

    /// Metal with plates and scratches, the sky it mirrors, and the light in a doorway.
    private func prepareMaterials() async {
        var body = PhysicallyBasedMaterial()
        body.baseColor.tint = NSColor(srgbRed: CGFloat(look.metal.x), green: CGFloat(look.metal.y), blue: CGFloat(look.metal.z), alpha: 1)
        body.metallic = 0.7
        body.roughness = 0.5
        body.textureCoordinateTransform = .init(scale: [0.6, 0.6])
        if let folder = Resources.folder("Textures") {
            func texture(_ name: String, _ meaning: TextureResource.Semantic) async -> MaterialParameters.Texture? {
                let options = TextureResource.CreateOptions(semantic: meaning, mipmapsMode: .allocateAndGenerateAll)
                guard let found = try? await TextureResource(contentsOf: folder.appending(path: name + ".png"), options: options) else { return nil }
                let sampler = MTLSamplerDescriptor()
                (sampler.sAddressMode, sampler.tAddressMode) = (.repeat, .repeat)
                (sampler.minFilter, sampler.magFilter, sampler.mipFilter, sampler.maxAnisotropy) = (.linear, .linear, .linear, 8)
                return .init(found, sampler: .init(sampler))
            }
            body.baseColor.texture = await texture("metal", .color)
            if let rough = await texture("metal_rough", .raw) { body.roughness = .init(scale: 1, texture: rough) }
            body.normal.texture = await texture("metal_normal", .normal)
        }
        metal = body

        if let picture = look.surroundings(), let sky = try? await EnvironmentResource(equirectangular: picture) {
            shine.components.set(ImageBasedLightComponent(source: .single(sky), intensityExponent: 1.4))
        }
        root.addChild(shine)

        var plan = UnlitMaterial.Program.Descriptor()
        plan.blendMode = .add
        var light = UnlitMaterial(program: await UnlitMaterial.Program(descriptor: plan))
        if let fade = Self.fade(), let texture = try? await TextureResource(image: fade, options: .init(semantic: .color)) { light.color.texture = .init(texture) }
        light.faceCulling = .none
        veil = light
    }

    /// Bright at the bottom, nothing at the top.
    private static func fade() -> CGImage? {
        let pixels = (0..<64).flatMap { row -> [UInt8] in
            let value = UInt8(255 * pow(Double(row) / 63, 1.6))
            return (0..<4).flatMap { _ in [value, value, value, 255] }
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: 4, height: 64, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 16, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// The moon behind the network draws the edges, and the city adds its warm side.
    private func addLights() {
        func add(_ color: SIMD3<Float>, _ intensity: Float, from place: SIMD3<Float>) {
            let peak = max(color.x, color.y, color.z, 0.001)
            let lamp = Entity(), tone = color / peak
            lamp.components.set(DirectionalLightComponent(color: NSColor(srgbRed: CGFloat(pow(tone.x, 1 / 2.2)), green: CGFloat(pow(tone.y, 1 / 2.2)), blue: CGFloat(pow(tone.z, 1 / 2.2)), alpha: 1), intensity: intensity))
            lamp.look(at: .zero, from: place, relativeTo: nil)
            root.addChild(lamp)
        }
        add(SIMD3(0.45, 0.7, 1), 2600, from: [-12, 16, -14])
        add(look.glow, 1700, from: [30 * sin(look.glowYaw), 7, -30 * cos(look.glowYaw)])
        add(look.horizon + SIMD3(0.1, 0.12, 0.14), 700, from: [6, 14, 22])
    }

    private static func horizonColor(_ look: Look) -> Color {
        let tone = look.horizon / max(look.horizon.x, look.horizon.y, look.horizon.z, 0.001)
        return Color(.sRGBLinear, red: Double(0.15 + tone.x * 0.5), green: Double(0.15 + tone.y * 0.5), blue: Double(0.15 + tone.z * 0.5))
    }

    // MARK: Colour

    private func paint(_ color: Color, _ strength: Float = 1) -> UnlitMaterial {
        let key = Paint(color: color, strength: strength)
        if let known = paints[key] { return known }
        let made = UnlitMaterial(color: tone(color, strength))
        paints[key] = made
        return made
    }

    private func cover(_ entity: Entity, with material: any RealityKit.Material, mirrors: Bool = false) {
        if mirrors { entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: shine)) }
        if var model = entity.components[ModelComponent.self] {
            model.materials = Array(repeating: material, count: max(1, model.materials.count))
            entity.components.set(model)
        }
        for child in Array(entity.children) { cover(child, with: material, mirrors: mirrors) }
    }

    private func colour(_ model: Entity, edges: Color, strength: Float = 1) {
        for prefix in ["edge", "spin"] { for part in model.parts(named: prefix) { cover(part, with: paint(edges, strength)) } }
        for part in model.parts(named: "pane") { cover(part, with: paint(edges, strength * 0.62)) }
        for part in model.parts(named: "light") { cover(part, with: paint(.white, max(0.25, strength))) }
        guard var veil else { return }
        veil.color.tint = tone(edges, strength * 0.34)
        for part in model.parts(named: "veil") { cover(part, with: veil) }
    }

    private func tone(_ color: Color, _ strength: Float) -> NSColor {
        let base = NSColor(color).usingColorSpace(.sRGB) ?? .white, s = CGFloat(strength)
        return NSColor(srgbRed: min(1, base.redComponent * s), green: min(1, base.greenComponent * s), blue: min(1, base.blueComponent * s), alpha: 1)
    }

    /// The colour that stands for what a node is right now. The labels use the same one.
    static func color(of node: NodeID, in game: Game) -> Color {
        guard game.state.run != nil, let info = game.scenario.node(node) else { return Theme.dim }
        let insight = game.insight(node)
        if info.exitClosesAfter != nil, insight >= .named { return game.exitIsOpen(node) ? Theme.green : Theme.red }
        if game.lock(of: node) > 0 { return Theme.amber }
        if insight < .named { return Theme.dim }
        if info.model == "dead" { return Theme.violet }
        return Theme.cyan
    }

    func highlight(_ targets: Set<NodeID>, _ game: Game) {
        self.targets = targets
        recolour(game)
    }

    private func recolour(_ game: Game) {
        guard !isPosing, let run = game.state.run else { return }
        rails?.usual.entity.model?.materials = [paint(Self.rail, 0.6)]
        for (id, entity) in nodes {
            let isNear = id == run.position || targets.contains(id)
            let color = Self.color(of: id, in: game)
            let strength: Float = isNear ? 1 : insights[id] == .named ? 0.4 : run.visited.contains(id) ? 0.9 : 0.7
            colour(entity, edges: color, strength: strength)
            shines[id] = (color, insights[id] == .named ? 0 : strength)
            if let shade = shades[id] { colour(shade, edges: color, strength: isNear ? 0.95 : 0.45) }
        }
        for (index, link) in links.enumerated() {
            let isWay = (link.edge.a == run.position && targets.contains(link.edge.b))
                || (link.edge.b == run.position && targets.contains(link.edge.a) && !link.edge.oneWay)
            links[index].isWay = isWay
        }
        for piece in run.ice {
            guard let entity = ice[piece.id] else { continue }
            colour(entity, edges: piece.isAwake ? Theme.red : Theme.dim, strength: piece.isAwake ? 1 : 0.5)
            entity.findEntity(named: "lamp")?.isEnabled = piece.isAwake
        }
    }

    // MARK: Placing

    // MARK: The dark

    /// Shows as much of the network as you know. What is new grows out of the dark.
    func chart(_ game: Game, isNew: Bool = false) {
        latest = game
        guard scenario.isDark, !nodes.isEmpty else { return }
        var hasGrown = false
        for node in scenario.nodes {
            let insight = game.insight(node.id)
            guard insight != insights[node.id] else { continue }
            hasGrown = true
            reveal(node.id, insight)
            if isNew, insight > .none { grow(insight == .glimpsed ? shades[node.id] : nodes[node.id]) }
        }
        for link in links where link.entity.isEnabled != game.isKnown(link.edge) {
            show(link, game.isKnown(link.edge))
            // From a point to its full length.
            if isNew { grow(link.entity, onlyInLength: true) }
        }
        guard hasGrown else { return }
        if let room { fit(room.size, (room.left, room.right), around: room.taken) }
        recolour(game)
    }

    private func reveal(_ node: NodeID, _ insight: Insight) {
        insights[node] = insight
        shades[node]?.isEnabled = insight == .glimpsed
        guard let entity = nodes[node] else { return }
        entity.isEnabled = insight >= .named
        // A plan of it, as long as you have only read about it.
        for kind in ["core", "light", "pane", "veil", "warm"] { for part in entity.parts(named: kind) { part.isEnabled = insight == .surveyed } }
    }

    private func show(_ link: Bridge, _ isShown: Bool) {
        link.entity.isEnabled = isShown
        for arrow in link.arrows { arrow.isEnabled = isShown }
    }

    private func grow(_ entity: Entity?, onlyInLength: Bool = false) {
        guard let entity, !reducesMotion, !growths.contains(where: { $0.entity == entity }) else { return }
        growths.append((entity, entity.scale, onlyInLength, 0))
        entity.scale = onlyInLength ? [entity.scale.x, entity.scale.y, 0.01] : entity.scale * 0.05
    }

    /// Places that are on show.
    private var known: [NodeID] { scenario.nodes.map(\.id).filter { !scenario.isDark || (insights[$0] ?? .none) > .none } }

    private func placeRumours(_ game: Game) {
        var heard: [String: SIMD3<Float>] = [:]
        for piece in game.state.run?.ice ?? [] where game.sense(piece) == .heard {
            guard let bearing = game.bearing(of: piece) else { continue }
            // Two at one place are next to each other. It is above the place, and higher if it comes from behind it.
            let others = Float(heard.values.count { distance($0, position(bearing.node)) < 4 })
            heard[piece.id] = position(bearing.node) + [others * 1.3, bearing.isBeyond ? 3.1 : 2.4, 0]
        }
        for (id, entity) in rumours where heard[id] == nil {
            entity.removeFromParent()
            let turning = entity.parts(named: "spin")
            spinners.removeAll { turning.contains($0.part) }
            rumours[id] = nil
        }
        for (id, place) in heard {
            if let known = rumours[id] { known.position = place; continue }
            guard let entity = copy("rumour") else { continue }
            colour(entity, edges: Theme.amber)
            entity.position = place
            entity.scale = .one * 1.3
            root.addChild(entity)
            rumours[id] = entity
            grow(entity)
        }
        rumourPositions = heard
    }

    /// Puts everything where it belongs, without animation.
    /// `isAboutToEnter` if you are still at the desk, and on your way through the screen in a moment.
    func arrange(_ game: Game, targets: Set<NodeID>, isAboutToEnter: Bool = false) {
        if !isAboutToEnter { leave() }
        if isPosing {
            isPosing = false
            recentre()
        }
        latest = game
        self.targets = targets
        guard !nodes.isEmpty, let run = game.state.run else { return }
        chart(game)
        // Sparks finish their flight. Everything else is placed below.
        glides.removeAll { !$0.isPulse }
        you?.isEnabled = true
        you?.position = position(run.position) + [0, Self.deck + 0.12, 0]
        placeICE(run.ice.filter { game.sense($0) == .seen }.map { ($0.id, $0.kind, $0.position) })
        placeRumours(game)
        removeLamps()
        for reading in game.observations.values.compactMap(\.last) where reading.tick == run.tick {
            indicate(reading)
        }
        lamps = run.running.enumerated().map { index, item in
            let lamp = ModelEntity(mesh: .generateBox(size: 0.3), materials: [paint(item.program.payload.color, item.stage == .waiting ? 0.5 : 1)])
            lamp.position = position(item.node) + [1.5, Self.deck + 0.5 + Float(index) * 0.5, 0.7]
            root.addChild(lamp)
            if item.stage != .waiting, item.stage != .watching { spinners.append((lamp, [0, 1, 0])) }
            return lamp
        }

        record?.isEnabled = run.hasRecord || game.holdsRecord(game.scenario.recordNode) && game.insight(game.scenario.recordNode) == .surveyed
        record?.position = run.hasRecord ? position(run.position) + [0.9, 1.5, 0.9] : position(game.scenario.recordNode) + [0, 1.75, 0]
        removeBags()
        for loot in game.knownLoot {
            guard let bag = copy("record") else { continue }
            colour(bag, edges: Theme.amber)
            bag.scale = .one * 0.75
            bag.position = position(loot.node) + [-1.15, Self.deck + 0.5, 1.0]
            root.addChild(bag)
            bags.append(bag)
        }
        show(echo, at: game.echo?.node, beside: [-1.2, Self.deck + 0.62, 1.05])
        let left = game.scenario.relics.first { !game.state.relicsTaken.contains($0.name) && game.insight($0.node) == .surveyed }
        show(relic, at: left?.node, beside: [-1.2, Self.deck + 0.62, 1.05])

        drawNextSteps(game)
        alarmGoal = run.isLockedDown ? Self.lockdownRed : 0
        recolour(game)
        aim(at: run.position)
    }

    private func placeICE(_ pieces: [(id: String, kind: Scenario.IceKind, node: NodeID)]) {
        for (id, entity) in ice where !pieces.contains(where: { $0.id == id }) {
            entity.removeFromParent()
            ice[id] = nil
        }
        for piece in pieces {
            let entity = ice[piece.id] ?? copy(piece.kind == .black ? "black" : "sentry") ?? Entity()
            if ice[piece.id] == nil {
                ice[piece.id] = entity
                colour(entity, edges: Theme.red)
                entity.scale = .one * (piece.kind == .sentry ? 1.3 : 1.1)
                // Its light runs over the walls it passes.
                let lamp = Entity()
                lamp.name = "lamp"
                lamp.components.set(PointLightComponent(color: NSColor(srgbRed: 1, green: 0.16, blue: 0.12, alpha: 1), intensity: 60_000, attenuationRadius: 7))
                lamp.position = [0, 0, 1]
                entity.addChild(lamp)
                root.addChild(entity)
                if scenario.isDark, !isPosing { grow(entity) }
            }
            entity.position = place(of: piece.id, at: piece.node)
        }
        icePositions = ice.mapValues(\.position)
    }

    private func indicate(_ reading: MachineReading) {
        guard let node = latest?.observedNode(for: reading.id) else { return }
        if indicator == nil {
            let bulb = ModelEntity(mesh: .generateSphere(radius: 0.21), materials: [paint(Theme.amber, 1)])
            root.addChild(bulb)
            indicator = bulb
        }
        indicator?.position = position(node) + [-1.25, Self.deck + 0.85, 0.45]
        indicator?.isEnabled = reading.isLit
    }

    private func removeLamps() {
        indicator?.isEnabled = false
        for lamp in lamps { lamp.removeFromParent() }
        spinners.removeAll { spinner in lamps.contains(spinner.part) }
        lamps = []
    }

    private func removeBags() {
        for bag in bags {
            bag.removeFromParent()
            let turning = bag.parts(named: "spin")
            spinners.removeAll { turning.contains($0.part) }
        }
        bags = []
    }

    // MARK: Posing

    /// Shows the network by itself. The next `arrange` puts a game back into it.
    func pose() {
        leave()
        showOff()
    }

    private func showOff() {
        if !isPosing { poseTime = 0; rounds = 0 }
        isPosing = true
        guard !nodes.isEmpty else { return }
        glides.removeAll { !$0.isPulse }
        for figure in [you, echo, relic] { figure?.isEnabled = false }
        for beam in steps.values { beam.removeFromParent() }
        steps = [:]
        removeLamps()
        removeBags()
        record?.isEnabled = true
        record?.position = position(scenario.recordNode) + [0, 1.75, 0]
        for node in scenario.nodes {
            nodes[node.id].map { colour($0, edges: Self.color(of: node), strength: 0.85) }
            shines[node.id] = (Self.color(of: node), 0.85)
        }
        for index in links.indices { links[index].isWay = false }
        rails?.usual.entity.model?.materials = [paint(Self.rail, 0.8)]
        placeICE(scenario.ice.map { ($0.id, $0.kind, $0.loop[0]) })
        // One may still be grey from its sleep in the game.
        for entity in ice.values { colour(entity, edges: Theme.red); entity.findEntity(named: "lamp")?.isEnabled = true }
        alarmGoal = 0
        followed = nil
        goal.focus = Self.middle
        goal.distance = Viewpoint().distance
        sway(0)
        if reducesMotion { jumpToGoal() }
    }

    private static func color(of node: Scenario.Node) -> Color {
        if node.exitClosesAfter != nil { return Theme.green }
        if node.lock > 0 { return Theme.amber }
        return Theme.cyan
    }

    private func sway(_ delta: Float) {
        poseTime += delta
        goal.yaw = -0.12 + 0.3 * sin(poseTime * 0.13)
        goal.pitch = 0.3 + 0.05 * sin(poseTime * 0.09)
        guard Int(poseTime / 2.2) > rounds else { return }
        rounds += 1
        for piece in scenario.ice {
            if let entity = ice[piece.id] { glide(entity, to: place(of: piece.id, at: piece.loop[rounds % piece.loop.count]), 0.9) }
        }
    }

    private func show(_ figure: Entity?, at node: NodeID?, beside offset: SIMD3<Float>) {
        figure?.isEnabled = node != nil
        if let node { figure?.position = position(node) + offset }
    }

    /// ICE floats above its node. Two pieces at one node stand side by side.
    private func place(of id: String, at node: NodeID) -> SIMD3<Float> {
        let index = scenario.ice.firstIndex { $0.id == id } ?? 0
        let isBlack = scenario.ice.first { $0.id == id }?.kind == .black
        return position(node) + (isBlack ? [0.1, 2.55, 0] : [Float(index) * 0.85 - 0.85, 2.15, 0.5])
    }

    /// Short red beams towards the next node, for those who remember the stairwell.
    private func drawNextSteps(_ game: Game) {
        for beam in steps.values { beam.removeFromParent() }
        steps = [:]
        guard game.has(.foresight), let run = game.state.run else { return }
        for piece in run.ice where piece.isAwake && game.sense(piece) == .seen {
            guard let next = game.nextStep(of: piece), let entity = ice[piece.id] else { continue }
            let from = entity.position, to = place(of: piece.id, at: next)
            let tip = from + (to - from) * 0.55
            let line = beam(from: from + normalize(to - from) * 0.6, to: tip, margin: 0, width: 0.05)
            let soon = game.ticksUntilStep(of: piece) <= 1
            line.model?.materials = [paint(Theme.red, soon ? 1 : 0.55)]
            let cone = ModelEntity(mesh: .generateCone(height: 0.4, radius: 0.16), materials: [paint(Theme.red, soon ? 1 : 0.55)])
            cone.position = tip
            cone.orientation = simd_quatf(from: [0, 1, 0], to: normalize(to - from))
            let group = ModelEntity()
            group.addChild(line)
            group.addChild(cone)
            root.addChild(group)
            steps[piece.id] = group
        }
    }

    /// Between the ends of the network. A bit high, so that the network keeps clear of the panel at the top right.
    private static let middle: SIMD3<Float> = [0.9, -0.4, 0.6]

    /// Shows the whole network from afar, and follows the player when zoomed in.
    private func aim(at node: NodeID) {
        followed = node
        let closeness = min(1, max(0, (Viewpoint().distance - goal.distance) / 12))
        goal.focus = mix(Self.middle, position(node), t: 0.03 + 0.89 * closeness)
        if reducesMotion { jumpToGoal() }
    }

    private func jumpToGoal() {
        view = goal
        isCameraPlaced = false
    }

    /// Brings the whole network into the space between the margins. In the dark that is only what you know of it.
    /// If you say what is `taken`, it may be wider than that, as long as nothing of it gets behind one of these.
    func fit(_ size: CGSize, _ margins: (left: CGFloat, right: CGFloat), around taken: [CGRect]? = nil) {
        room = (size, margins.left, margins.right, taken)
        let narrow = view(in: size, margins.left, margins.right)
        let usual = taken.flatMap { widest(than: narrow, in: size, margins, around: $0) } ?? narrow
        // Unless somebody has turned it.
        if goal.pitch == usualPitch { goal.pitch = usual.pitch }
        usualPitch = usual.pitch
        goal.stretch = usual.stretch
        goal.slide = usual.slide
        goal.lift = usual.lift
        settle(in: size)
    }

    /// A place with its platform, its name below and its ICE above.
    private func outline(_ node: NodeID, half: Float = 1.5) -> [SIMD3<Float>] {
        [[-half, 0, 0], [half, 0, 0], [0, 2.6, 0], [0, Self.deck - 0.2, 1.36 * Self.size]].map { position(node) + $0 }
    }

    /// The whole network between these margins, the trace bar and your programs. Half a label sticks out on either side.
    private func view(in size: CGSize, _ left: CGFloat, _ right: CGFloat) -> Viewpoint {
        var view = Viewpoint(focus: Self.middle)
        view.fit(known.flatMap { outline($0) }, in: size, left: left + 24, right: right + 20, top: 84, bottom: 112 + card)
        return view
    }

    /// The largest view in which nothing is behind a widget, and of those the one closest to the usual place. Nil if none is larger than the usual one.
    private func widest(than usual: Viewpoint, in size: CGSize, _ margins: (left: CGFloat, right: CGFloat), around taken: [CGRect]) -> Viewpoint? {
        let both = margins.left + margins.right, balance = both > 0 ? margins.left / both : 0.5
        let shares = (0...12).map { CGFloat($0) / 12 }.sorted { abs($0 - balance) < abs($1 - balance) }
        for width in 0..<10 {
            let free = both * CGFloat(width) / 10
            let views = shares.map { view(in: size, free * $0, free * (1 - $0)) }.map { ($0, max(0, top(of: $0, in: size) - 84)) }
            guard views.contains(where: { $0.0.stretch < usual.stretch * 0.97 }) else { return nil }
            for height in 0..<6 {
                for (view, spare) in views {
                    var view = view
                    view.raise(by: spare * CGFloat(height) / 5, in: size)
                    if isClear(view, in: size, of: taken) { return view }
                }
            }
        }
        return nil
    }

    private func top(of view: Viewpoint, in size: CGSize) -> CGFloat { known.flatMap { outline($0) }.compactMap { view.project($0, in: size)?.y }.min() ?? 0 }

    /// Whether every place, its name and the name of ICE above it can be seen and clicked.
    private func isClear(_ view: Viewpoint, in size: CGSize, of taken: [CGRect]) -> Bool {
        // Any ICE may come by. The black kind is the highest, see `place` and the labels, and gets space for that on its round.
        let round = Set(scenario.ice.filter { $0.kind == .black }.flatMap(\.loop))
        return known.allSatisfy { node in
            let points = (outline(node, half: 1.7) + [position(node) + [0, round.contains(node) ? 4.55 : 3.1, 0]]).compactMap { view.project($0, in: size) }
            guard let left = points.map(\.x).min(), let right = points.map(\.x).max(), let top = points.map(\.y).min(), let bottom = points.map(\.y).max() else { return false }
            let middle = (left + right) / 2, half = max((right - left) / 2, CGFloat(scenario.node(node)?.name.count ?? 0) * 3.7 + 25, 64)
            // The camera leans a little towards where you are, so leave some space.
            let whole = CGRect(x: middle - half, y: top - 44, width: half * 2, height: bottom - top + 44 + 30).insetBy(dx: -size.width * 0.012, dy: 0)
            // Some have cranes that stick out. They may reach behind a widget, but not out of the window.
            let crane = (right - left) * 0.15
            // The trace bar ends at 56.
            return whole.minY >= 60 && whole.minX >= crane && whole.maxX <= size.width - crane && !taken.contains { $0.intersects(whole) }
        }
    }

    /// Lifts the network above the tutor's card. It never comes down again, or it would move with every lesson.
    func makeRoom(for height: CGFloat) {
        guard height > card + 8, let room else { return }
        card = height
        fit(room.size, (room.left, room.right), around: room.taken)
    }

    /// Works out where the desk has to stand, so that the network fits its screen.
    func settle(in size: CGSize) {
        flat.place(in: size)
        let opening = flat.opening(in: size)
        var far = Viewpoint(focus: Self.middle)
        let places = known.count > 1 ? known : scenario.nodes.map(\.id)
        far.fit(places.flatMap { outline($0) }, in: size,
                left: opening.minX + opening.width * 0.07, right: size.width - opening.maxX + opening.width * 0.07,
                top: opening.minY + opening.height * 0.2, bottom: size.height - opening.maxY + opening.height * 0.25, isSmall: true)
        outlook = far
        isCameraPlaced = false
    }

    /// The same view with the other one's way of counting, so that one can turn into the other on a straight line.
    private var start: Viewpoint {
        var view = outlook
        view.distance = outlook.distance * outlook.stretch / goal.stretch
        view.stretch = goal.stretch
        return view
    }

    /// Sits down at the desk. The network is on the screen, as far as you know it.
    func rest(_ game: Game, flying: Bool = false) {
        let wasPosing = isPosing, before = view
        latest = game
        showOff()
        if scenario.isDark { hide(game) }
        guard !isAtHome else { return }
        isAtHome = true
        flat.sitDown()
        isCameraPlaced = false
        if flying, wasPosing, !reducesMotion { depart(from: before, isOut: true) } else if !flat.isInSight { flat.wake() }
    }

    /// Up and away from the desk. Whoever calls this knows where to.
    private func leave() {
        guard isAtHome else { return }
        isAtHome = false
        view = start
        isCameraPlaced = false
    }

    private func depart(from: Viewpoint, isOut: Bool) {
        flight = Flight(from: from, isOut: isOut, length: isOut ? 1.8 : hasFlown ? 2.1 : 3.2)
        if !isOut { hasFlown = true }
        isCrossing = true
    }

    /// The last bit of the way in is already yours. Nobody draws anything while the window is hidden, so time counts as well.
    private func arrive() async {
        let start = ContinuousClock.now, length = Duration.seconds(Double(flight?.length ?? 0) * 0.85)
        while flight != nil, .now - start < length { try? await Task.sleep(for: .milliseconds(20)) }
    }

    /// Enough of the view.
    func skipFlight() {
        guard var way = flight else { return }
        way.age = way.length
        flight = way
    }

    /// Only what you have seen yourself. The screen gives nothing away.
    private func hide(_ game: Game) {
        chart(game)
        placeICE([])
        record?.isEnabled = false
        for node in scenario.nodes {
            let isSeen = game.insight(node.id) == .surveyed, color = isSeen ? Self.color(of: node) : Theme.dim
            nodes[node.id].map { colour($0, edges: color, strength: isSeen ? 0.85 : 0.4) }
            shades[node.id].map { colour($0, edges: Theme.dim, strength: 0.45) }
            shines[node.id] = (color, isSeen ? 0.85 : 0)
        }
    }

    func turn(_ dx: Float, _ dy: Float) {
        flight = nil
        goal.turn(dx, dy)
        view.turn(dx, dy)
        isCameraPlaced = false
    }

    func zoom(_ factor: Float) {
        goal.zoom(factor)
        if let followed { aim(at: followed) }
    }

    func recentre() {
        goal = Viewpoint(pitch: usualPitch, stretch: goal.stretch, slide: goal.slide, lift: goal.lift)
        if let followed { aim(at: followed) }
    }

    // MARK: Events

    /// Shows one event and waits until the next one may start.
    func show(_ event: HackerZCore.Event, pace: Double) async {
        func rest(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds * pace)) }
        switch event {
        case .jackedIn:
            await build()
            alarm = 0
            // Through the screen, over the water and down to the way in.
            leave()
            if reducesMotion { view = goal; await rest(0.4) } else {
                depart(from: view, isOut: false)
                await arrive()
            }
        case .moved(_, let node):
            hideSteps()
            if let you { glide(you, to: position(node) + [0, Self.deck + 0.12, 0], 0.3) }
            aim(at: node)
            await rest(0.16)
        case .iceMoved(let id, _, let node):
            hideSteps()
            if let piece = ice[id] { glide(piece, to: place(of: id, at: node), 0.34) }
        case .ticked:
            indicator?.isEnabled = false
            await rest(0.2)
        case .machineReading(let sample):
            indicate(sample)
            await rest(0.22)
        case .started(let program, let node):
            shoot(at: node, program.payload)
            await rest(0.3)
        case .fired: await rest(0.25)
        case .noise(let noise, let node): ripple(at: node, size: 1 + Float(noise) / 7)
        case .surveyed(let node):
            if let latest { chart(latest, isNew: true) }
            ripple(at: node, size: 1.6, Theme.blue)
            await rest(0.35)
        case .recordTaken: await rest(0.7)
        case .echoReached, .relicFound, .lockdown: if case .lockdown = event { alarm = 1; alarmGoal = Self.lockdownRed }; await rest(0.9)
        case .flatlined(let id, let node):
            if let piece = ice[id] { glide(piece, to: position(node) + [0, 0.4, 0], 0.7) }
            alarm = 1.6
            alarmGoal = 1.6
            let usual = goal.distance
            goal.distance = 11
            aim(at: node)
            await rest(1.9)
            goal.distance = usual
            alarmGoal = 0
        case .jackedOut:
            guard !reducesMotion else { break }
            flat.sitDown()
            depart(from: view, isOut: true)
            await arrive()
        default: break
        }
    }

    private func hideSteps() { for beam in steps.values { beam.isEnabled = false } }

    private func glide(_ entity: Entity, to: SIMD3<Float>, _ length: Float) {
        glides.removeAll { $0.entity == entity }
        if reducesMotion {
            entity.position = to
            icePositions = ice.mapValues(\.position)
        } else {
            glides.append(Glide(entity: entity, from: entity.position, to: to, length: length))
        }
    }

    private func shoot(at node: NodeID, _ payload: Payload) {
        guard let start = you?.position, !reducesMotion else { return }
        for (index, size) in [0.16, 0.12, 0.08].enumerated() {
            let spark = ModelEntity(mesh: .generateSphere(radius: Float(size)), materials: [paint(payload.color)])
            spark.position = start
            root.addChild(spark)
            var flight = Glide(entity: spark, from: start, to: position(node), length: 0.3)
            flight.age = -Float(index) * 0.05
            flight.isPulse = true
            glides.append(flight)
        }
    }

    private func ripple(at node: NodeID, size: Float, _ color: Color = Theme.amber) {
        guard !reducesMotion, let ring = copy("you") else { return }
        let turning = ring.parts(named: "spin")
        spinners.removeAll { turning.contains($0.part) }
        colour(ring, edges: color)
        for part in ring.parts(named: "spin_arrow") { part.isEnabled = false }
        ring.position = position(node) + [0, Self.deck + 0.2, 0]
        root.addChild(ring)
        ripples.append((ring, 0, size))
    }

    // MARK: Every frame

    func update(_ delta: Float) {
        guard !isResting else { return }
        // Nobody can click anything while the camera is on its way, so that must not take longer on a busy Mac.
        let travelled = min(delta, 0.15)
        flat.update(travelled)
        let delta = min(delta, 0.05)
        if isPosing, !reducesMotion { sway(delta) }
        if !reducesMotion {
            time += delta
            for (part, up) in spinners { part.orientation = simd_quatf(angle: delta * 0.7, axis: up) * part.orientation }
        }

        placeWays()
        moveFreight()

        var iceMoved = false
        for index in glides.indices {
            glides[index].age += delta
            let glide = glides[index]
            let t = min(1, max(0, glide.age / glide.length))
            glide.entity.position = mix(glide.from, glide.to, t: t * t * (3 - 2 * t))
            if !glide.isPulse { iceMoved = true }
        }
        for glide in glides where glide.age >= glide.length && glide.isPulse { glide.entity.removeFromParent() }
        glides.removeAll { $0.age >= $0.length }
        if iceMoved { icePositions = ice.mapValues(\.position) }

        for index in ripples.indices {
            ripples[index].age += delta
            let t = ripples[index].age / 0.8
            ripples[index].entity.scale = .one * (0.6 + t * ripples[index].size)
            ripples[index].entity.components.set(OpacityComponent(opacity: max(0, 1 - t)))
        }
        for ripple in ripples where ripple.age >= 0.8 { ripple.entity.removeFromParent() }
        ripples.removeAll { $0.age >= 0.8 }

        for index in growths.indices {
            growths[index].age += delta
            let growth = growths[index], t = min(1, growth.age / 0.55)
            // A little too far, and back.
            let share = max(0.05, 1 + 2.2 * pow(t - 1, 3) + 1.2 * pow(t - 1, 2))
            growth.entity.scale = growth.age >= 0.55 ? growth.size : growth.size * (growth.onlyInLength ? [1, 1, share] : .one * share)
        }
        growths.removeAll { $0.age >= 0.55 }

        alarm += (alarmGoal - alarm) * min(1, delta * 4)

        var next = view
        let ease = reducesMotion ? 1 : min(1, delta * 4)
        next.focus += (goal.focus - next.focus) * ease
        next.distance += (goal.distance - next.distance) * ease
        next.pitch += (goal.pitch - next.pitch) * ease
        next.yaw += (goal.yaw - next.yaw) * ease
        next.stretch += (goal.stretch - next.stretch) * ease
        next.slide += (goal.slide - next.slide) * ease
        next.lift += (goal.lift - next.lift) * ease
        let isSettled = distance(next.focus, goal.focus) < 0.002 && abs(next.distance - goal.distance) < 0.002 && abs(next.pitch - goal.pitch) + abs(next.yaw - goal.yaw) < 0.0005
            && abs(next.stretch - goal.stretch) + abs(next.slide - goal.slide) + abs(next.lift - goal.lift) < 0.0005
        if isSettled { next = goal }
        if var way = flight {
            way.age += travelled
            let t = min(1, way.age / way.length)
            flight = t < 1 ? way : nil
            if t < 1 {
                if way.isOut { cross(to: way.from, 1 - t) } else { cross(to: goal, t) }
                return
            }
            isCrossing = false
            if !way.isOut { next = goal }
        }
        if isAtHome {
            sit()
            return
        }
        light(next)
        showRoom(nil)
        // Labels follow this, so leave it alone when nothing moves.
        guard next != view || !isCameraPlaced else { return }
        view = next
        isCameraPlaced = true
        camera.look(at: view.center, from: view.eye, relativeTo: nil)
    }

    // MARK: The desk

    /// From your chair at 0 to the view inside at 1: first slowly up to the screen and straight through its middle,
    /// then fast over the water, and up at the end.
    private func cross(to view: Viewpoint, _ t: Float) {
        let (turn, origin) = stand, home = origin + turn * flat.pose.eye * Flat.size, gate = origin + turn * SIMD3(0, 0, -0.12) * Flat.size
        let axes = view.axes, inside = simd_quatf(simd_float3x3(axes.right, axes.up, -axes.forward)), before = simd_quatf(turn), share: Float = 0.4
        let eye: SIMD3<Float>, look: simd_quatf
        if t < share {
            eye = home + (gate - home) * pow(t / share, 2.4)
            look = before
        } else {
            // Goes on as fast as it came, and arrives gently.
            let u = (t - share) / (1 - share), rest = 3 * u * u - 2 * u * u * u
            eye = gate + (view.eye - gate) * rest + (gate - home) * (2.4 / share * (1 - share)) * (u * u * u - 2 * u * u + u)
            look = simd_slerp(before, inside, rest)
        }
        let now = simd_float3x3(look)
        light(outlook, eye: eye, axes: (now.columns.0, now.columns.1, -now.columns.2))
        showRoom(flat.picture(eye: turn.transpose * (eye - origin) / Flat.size, axes: turn.transpose * now, tint: tint))
        camera.transform = Transform(rotation: look, translation: eye)
        isCameraPlaced = false
    }

    /// Which way the desk stands, out there.
    private var stand: (turn: simd_float3x3, origin: SIMD3<Float>) {
        let axes = outlook.axes, turn = simd_float3x3(axes.right, axes.up, -axes.forward)
        return (turn, outlook.eye - turn * flat.home.eye * Flat.size)
    }

    /// The screens light the room in the colour of the house that is on them.
    private var tint: SIMD3<Float> {
        let tone = look.horizon / max(look.horizon.x, look.horizon.y, look.horizon.z, 0.001)
        return SIMD3(0.55, 0.6, 0.62) + tone * 0.4
    }

    /// The camera, as long as you sit at the desk.
    private func sit() {
        let (turn, origin) = stand, pose = flat.pose, axes = turn * simd_float3x3(pose.turn)
        let eye = origin + turn * pose.eye * Flat.size
        light(outlook, eye: eye, axes: (axes.columns.0, axes.columns.1, -axes.columns.2))
        showRoom(flat.picture(eye: pose.eye, axes: simd_float3x3(pose.turn), tint: tint))
        camera.transform = Transform(rotation: simd_quatf(axes), translation: eye)
        isCameraPlaced = false
    }

    /// The flat is only there as long as you are in it.
    private func showRoom(_ picture: Glow.Room?) {
        mood.room.withLock { $0 = picture }
        flat.show(picture != nil && flight == nil)
        // It moves along with whichever network is on the screen. Only that one gets here.
        if picture != nil, flat.shape.parent != root { root.addChild(flat.shape) }
        guard flat.shape.parent == root else { return }
        // With the screen all around you, what stands behind it would only be in the way.
        flat.shape.isEnabled = picture.map { !flat.isFilled(from: SIMD3($0.eye.x, $0.eye.y, $0.eye.z)) } ?? false
        guard picture != nil else { return }
        let (turn, origin) = stand
        flat.shape.transform = Transform(scale: .one * Flat.size, rotation: simd_quatf(turn), translation: origin)
    }

    /// Tells the picture where the camera is and which lights there are.
    private func light(_ view: Viewpoint, eye: SIMD3<Float>? = nil, axes: (right: SIMD3<Float>, up: SIMD3<Float>, forward: SIMD3<Float>)? = nil) {
        var frame = Glow.Frame()
        let axes = axes ?? view.axes
        frame.eye = SIMD4(eye ?? view.eye, time)
        frame.right = SIMD4(axes.right, 0)
        frame.up = SIMD4(axes.up, 0)
        frame.forward = SIMD4(axes.forward, alarm)
        frame.zenith = SIMD4(look.zenith, Self.water)
        frame.middle = SIMD4(look.middle, view.distance * view.stretch + 7)
        frame.horizon = SIMD4(look.horizon, look.ripple)
        frame.glow = SIMD4(look.glow, look.glowYaw)
        frame.depth.z = look.grid
        mood.frame.withLock { $0 = frame }

        var lamps = ice.values.filter { $0.findEntity(named: "lamp")?.isEnabled == true }.map { Self.lamp(at: $0.position, Theme.red, 1.3, 7) }
        if let you, you.isEnabled { lamps.append(Self.lamp(at: you.position, .white, 0.8, 8)) }
        for (id, entity) in nodes where entity.isEnabled {
            guard let shine = shines[id] else { continue }
            lamps.append(Self.lamp(at: entity.position, shine.color, shine.strength, 5))
        }
        mood.lamps.withLock { $0 = lamps }
    }

    private static func lamp(at place: SIMD3<Float>, _ color: Color, _ strength: Float, _ width: Float) -> Glow.Lamp {
        let tone = color.resolve(in: EnvironmentValues())
        return Glow.Lamp(place: [place.x, place.z, width, strength], color: [tone.linearRed, tone.linearGreen, tone.linearBlue, 0])
    }

    private func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> { a + (b - a) * t }
}
