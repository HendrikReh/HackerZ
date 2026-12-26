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
    private(set) var problem: String?

    @ObservationIgnored private var targets: Set<NodeID> = []
    @ObservationIgnored var reducesMotion = false
    @ObservationIgnored let root = Entity()
    @ObservationIgnored let mood: Glow.Mood
    /// True at the desk. The 3D view stays, but with nothing in it RealityKit draws nothing.
    @ObservationIgnored var isResting = false { didSet { root.isEnabled = !isResting } }

    /// Shows itself off on the start and end screens, without a game: ICE walks its rounds, the camera sways.
    @ObservationIgnored private var isPosing = false
    @ObservationIgnored private var poseTime: Float = 0
    @ObservationIgnored private var rounds = 0

    @ObservationIgnored private let scenario: Scenario
    @ObservationIgnored private let camera = PerspectiveCamera()
    @ObservationIgnored private var isCameraPlaced = false
    @ObservationIgnored private var followed: NodeID?
    @ObservationIgnored private var models: [String: Entity] = [:]
    @ObservationIgnored private var nodes: [NodeID: Entity] = [:]
    @ObservationIgnored private var links: [(edge: Scenario.Edge, entity: ModelEntity)] = []
    @ObservationIgnored private var ice: [String: Entity] = [:]
    @ObservationIgnored private var steps: [String: ModelEntity] = [:]
    /// A small light for every running program, at the node it works on.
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
    @ObservationIgnored private var alarm: Float = 0
    @ObservationIgnored private var alarmGoal: Float = 0
    @ObservationIgnored private var paints: [Paint: UnlitMaterial] = [:]
    @ObservationIgnored private var building: Task<Void, Never>?
    /// The latest game, for whatever arrives before the models are loaded.
    @ObservationIgnored private var latest: Game?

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

    init(_ scenario: Scenario, mood: Glow.Mood) {
        self.scenario = scenario
        self.mood = mood
    }

    func position(_ node: NodeID) -> SIMD3<Float> {
        guard let p = scenario.node(node)?.position, p.count == 3 else { return .zero }
        return [p[0], p[1], p[2]]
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
        for name in Set(scenario.nodes.map(\.model)).union(["sentry", "black", "echo", "record", "you", "skyline"]) {
            do { models[name] = try await Entity(contentsOf: folder.appending(path: name + ".usdz")) }
            catch { problem = "Cannot load the model \(name)." }
        }

        // The glow needs something solid to shine on.
        let sky = ModelEntity(mesh: .generateSphere(radius: 120), materials: [paint(Color(red: 0.012, green: 0.02, blue: 0.045))])
        sky.scale = [-1, 1, 1]
        root.addChild(sky)
        if let skyline = copy("skyline") {
            colour(skyline, edges: Color(red: 0.05, green: 0.16, blue: 0.3), cores: Color(red: 0.008, green: 0.016, blue: 0.035))
            root.addChild(skyline)
        }
        if let floor = Self.grid() {
            let entity = ModelEntity(mesh: floor, materials: [paint(Color(red: 0.03, green: 0.1, blue: 0.17))])
            entity.position.y = -6
            root.addChild(entity)
        }

        for node in scenario.nodes {
            guard let entity = copy(node.model) else { continue }
            entity.position = position(node.id)
            // Right away: without a colour of ours, a model is bright magenta.
            colour(entity, edges: Self.color(of: node), strength: 0.42)
            nodes[node.id] = entity
            root.addChild(entity)
        }
        for edge in scenario.edges {
            let entity = beam(from: position(edge.a), to: position(edge.b), margin: 1.25, width: 0.035)
            links.append((edge, entity))
            root.addChild(entity)
            if edge.oneWay { addArrows(to: entity, from: position(edge.a), to: position(edge.b)) }
        }
        if let marker = copy("you") {
            colour(marker, edges: .white)
            you = marker
            root.addChild(marker)
        }
        if let prize = copy("record") {
            colour(prize, edges: Theme.violet)
            prize.scale = .one * 1.5
            record = prize
            root.addChild(prize)
        }
        echo = addFigure()
        relic = addFigure()

        camera.camera.fieldOfViewInDegrees = Viewpoint.fieldOfView
        camera.camera.fieldOfViewOrientation = .vertical
        root.addChild(camera)
        if isPosing { pose() } else if let latest { arrange(latest, targets: targets) }
    }

    private func addFigure() -> Entity? {
        guard let figure = copy("echo") else { return nil }
        colour(figure, edges: Theme.violet)
        figure.scale = .one * 1.4
        root.addChild(figure)
        return figure
    }

    private func copy(_ model: String) -> Entity? {
        guard let entity = models[model]?.clone(recursive: true) else { return nil }
        // Blender's up is not RealityKit's up, and the export keeps the difference inside the model.
        spinners += parts(of: entity, named: "spin").map { ($0, normalize($0.parent?.convert(direction: [0, 1, 0], from: entity) ?? [0, 1, 0])) }
        return entity
    }

    private func parts(of entity: Entity, named prefix: String) -> [Entity] {
        Array(entity.children).flatMap { $0.name.hasPrefix(prefix) ? [$0] : parts(of: $0, named: prefix) }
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

    private func addArrows(to beam: Entity, from: SIMD3<Float>, to: SIMD3<Float>) {
        for share in [0.35, 0.5, 0.65] as [Float] {
            let cone = ModelEntity(mesh: .generateCone(height: 0.42, radius: 0.15), materials: [paint(Theme.dim, 0.7)])
            cone.position = from + (to - from) * share
            cone.orientation = simd_quatf(from: [0, 1, 0], to: normalize(to - from))
            root.addChild(cone)
        }
    }

    private static func grid() -> MeshResource? {
        var points: [SIMD3<Float>] = [], corners: [UInt32] = []
        func line(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ side: SIMD3<Float>) {
            let first = UInt32(points.count)
            points += [a - side, a + side, b + side, b - side]
            corners += [0, 1, 2, 0, 2, 3, 2, 1, 0, 3, 2, 0].map { first + $0 }
        }
        let reach: Float = 44, width: Float = 0.018
        for step in stride(from: -reach, through: reach, by: 2.75) {
            line([step, 0, -reach], [step, 0, reach], [width, 0, 0])
            line([-reach, 0, step], [reach, 0, step], [0, 0, width])
        }
        var plan = MeshDescriptor()
        plan.positions = MeshBuffer(points)
        plan.primitives = .triangles(corners)
        return try? .generate(from: [plan])
    }

    // MARK: Colour

    private func paint(_ color: Color, _ strength: Float = 1) -> UnlitMaterial {
        let key = Paint(color: color, strength: strength)
        if let known = paints[key] { return known }
        let base = NSColor(color).usingColorSpace(.sRGB) ?? .white
        let s = CGFloat(strength)
        let made = UnlitMaterial(color: NSColor(srgbRed: base.redComponent * s, green: base.greenComponent * s, blue: base.blueComponent * s, alpha: 1))
        paints[key] = made
        return made
    }

    private func cover(_ entity: Entity, with material: UnlitMaterial) {
        if var model = entity.components[ModelComponent.self] {
            model.materials = Array(repeating: material, count: max(1, model.materials.count))
            entity.components.set(model)
        }
        for child in Array(entity.children) { cover(child, with: material) }
    }

    private func colour(_ model: Entity, edges: Color, strength: Float = 1, cores: Color = Color(red: 0.008, green: 0.02, blue: 0.035)) {
        for prefix in ["edge", "spin"] { for part in parts(of: model, named: prefix) { cover(part, with: paint(edges, strength)) } }
        for part in parts(of: model, named: "core") { cover(part, with: paint(cores)) }
        for part in parts(of: model, named: "light") { cover(part, with: paint(.white, max(0.25, strength))) }
    }

    /// The colour that stands for what a node is right now. The labels use the same one.
    static func color(of node: NodeID, in game: Game) -> Color {
        guard let run = game.state.run, let info = game.scenario.node(node) else { return Theme.dim }
        if info.exitClosesAfter != nil { return game.exitIsOpen(node) ? Theme.green : Theme.red }
        if (run.locks[node] ?? 0) > 0 { return Theme.amber }
        if info.model == "dead" { return Theme.violet }
        return Theme.cyan
    }

    func highlight(_ targets: Set<NodeID>, _ game: Game) {
        self.targets = targets
        recolour(game)
    }

    private func recolour(_ game: Game) {
        guard !isPosing, let run = game.state.run else { return }
        for (id, entity) in nodes {
            let isNear = id == run.position || targets.contains(id)
            colour(entity, edges: Self.color(of: id, in: game), strength: isNear ? 1 : (run.visited.contains(id) ? 0.6 : 0.42))
        }
        for link in links {
            let isWay = (link.edge.a == run.position && targets.contains(link.edge.b))
                || (link.edge.b == run.position && targets.contains(link.edge.a) && !link.edge.oneWay)
            cover(link.entity, with: isWay ? paint(Theme.cyan, 0.8) : paint(Theme.line, 0.8))
        }
        for piece in run.ice {
            guard let entity = ice[piece.id] else { continue }
            colour(entity, edges: piece.isAwake ? Theme.red : Theme.dim, strength: piece.isAwake ? 1 : 0.5)
        }
    }

    // MARK: Placing

    /// Puts everything where it belongs, without animation.
    func arrange(_ game: Game, targets: Set<NodeID>) {
        if isPosing {
            isPosing = false
            recentre()
        }
        latest = game
        self.targets = targets
        guard !nodes.isEmpty, let run = game.state.run else { return }
        // Sparks finish their flight. Everything else is placed below.
        glides.removeAll { !$0.isPulse }
        you?.isEnabled = true
        you?.position = position(run.position)
        placeICE(run.ice.map { ($0.id, $0.kind, $0.position) })
        removeLamps()
        lamps = run.running.enumerated().map { index, item in
            let lamp = ModelEntity(mesh: .generateBox(size: 0.3), materials: [paint(item.program.payload.color, item.stage == .waiting ? 0.5 : 1)])
            lamp.position = position(item.node) + [1.05, 0.3 + Float(index) * 0.45, 0.4]
            root.addChild(lamp)
            if item.stage != .waiting { spinners.append((lamp, [0, 1, 0])) }
            return lamp
        }

        record?.isEnabled = run.hasRecord || !game.isDone(game.scenario)
        record?.position = run.hasRecord ? position(run.position) + [0, 1.35, 0] : position(game.scenario.recordNode) + [0, 1.8, 0]
        removeBags()
        for loot in game.knownLoot {
            guard let bag = copy("record") else { continue }
            colour(bag, edges: Theme.amber)
            bag.scale = .one * 0.75
            bag.position = position(loot.node) + [-0.95, 0.35, 0.9]
            root.addChild(bag)
            bags.append(bag)
        }
        show(echo, at: game.echo?.node, beside: [-0.95, -0.1, 0.95])
        let left = game.scenario.relics.first { !game.state.relicsTaken.contains($0.name) }
        show(relic, at: left?.node, beside: [-0.95, -0.1, 0.95])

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
                if piece.kind == .sentry { entity.scale = .one * 1.25 }
                root.addChild(entity)
            }
            entity.position = place(of: piece.id, at: piece.node)
        }
        icePositions = ice.mapValues(\.position)
    }

    private func removeLamps() {
        for lamp in lamps { lamp.removeFromParent() }
        spinners.removeAll { spinner in lamps.contains(spinner.part) }
        lamps = []
    }

    private func removeBags() {
        for bag in bags {
            bag.removeFromParent()
            let turning = parts(of: bag, named: "spin")
            spinners.removeAll { turning.contains($0.part) }
        }
        bags = []
    }

    // MARK: Posing

    /// Shows the network by itself. The next `arrange` puts a game back into it.
    func pose() {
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
        record?.position = position(scenario.recordNode) + [0, 1.8, 0]
        for node in scenario.nodes { nodes[node.id].map { colour($0, edges: Self.color(of: node), strength: 0.75) } }
        for link in links { cover(link.entity, with: paint(Theme.line)) }
        placeICE(scenario.ice.map { ($0.id, $0.kind, $0.loop[0]) })
        // One may still be grey from its sleep in the game.
        for entity in ice.values { colour(entity, edges: Theme.red) }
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
        goal.pitch = 0.62 + 0.08 * sin(poseTime * 0.09)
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
        return position(node) + (isBlack ? [0.1, 1.95, 0] : [Float(index) * 0.75 - 0.75, 1.75, 0.3])
    }

    /// Short red beams towards the next node, for those who remember the stairwell.
    private func drawNextSteps(_ game: Game) {
        for beam in steps.values { beam.removeFromParent() }
        steps = [:]
        guard game.has(.foresight), let run = game.state.run else { return }
        for piece in run.ice where piece.isAwake {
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
        goal.focus = mix(Self.middle, position(node), t: 0.12 + 0.8 * closeness)
        if reducesMotion { jumpToGoal() }
    }

    private func jumpToGoal() {
        view = goal
        isCameraPlaced = false
    }

    /// Brings the whole network into the space that the widgets leave free.
    func fit(_ size: CGSize, _ margins: (left: CGFloat, right: CGFloat)) {
        var usual = Viewpoint(focus: Self.middle)
        // Half a label sticks out on either side.
        usual.fit(scenario.nodes.map { position($0.id) }, in: size, left: margins.left + 60, right: margins.right + 40)
        goal.stretch = usual.stretch
        goal.slide = usual.slide
    }

    func turn(_ dx: Float, _ dy: Float) {
        goal.turn(dx, dy)
        view.turn(dx, dy)
        isCameraPlaced = false
    }

    func zoom(_ factor: Float) {
        goal.zoom(factor)
        if let followed { aim(at: followed) }
    }

    func recentre() {
        goal = Viewpoint(stretch: goal.stretch, slide: goal.slide)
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
            view.distance = 60
            view.pitch = 1.3
            if reducesMotion { view = goal }
            isCameraPlaced = false
            await rest(1.1)
        case .moved(_, let node):
            hideSteps()
            if let you { glide(you, to: position(node), 0.3) }
            aim(at: node)
            await rest(0.16)
        case .iceMoved(let id, _, let node):
            hideSteps()
            if let piece = ice[id] { glide(piece, to: place(of: id, at: node), 0.34) }
        case .ticked: await rest(0.2)
        case .started(let program, let node):
            shoot(at: node, program.payload)
            await rest(0.3)
        case .fired: await rest(0.25)
        case .noise(let noise, let node): ripple(at: node, size: 1 + Float(noise) / 7)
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
            let usual = goal.distance
            goal.distance = 38
            await rest(0.8)
            goal.distance = usual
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

    private func ripple(at node: NodeID, size: Float) {
        guard !reducesMotion, let ring = copy("you") else { return }
        let turning = parts(of: ring, named: "spin")
        spinners.removeAll { turning.contains($0.part) }
        colour(ring, edges: Theme.amber)
        for part in parts(of: ring, named: "spin_arrow") { part.isEnabled = false }
        ring.position = position(node)
        root.addChild(ring)
        ripples.append((ring, 0, size))
    }

    // MARK: Every frame

    func update(_ delta: Float) {
        let delta = min(delta, 0.05)
        guard !isResting else { return }
        if isPosing, !reducesMotion { sway(delta) }
        if !reducesMotion {
            for (part, up) in spinners { part.orientation = simd_quatf(angle: delta * 0.7, axis: up) * part.orientation }
        }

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

        alarm += (alarmGoal - alarm) * min(1, delta * 4)
        mood.alarm.withLock { $0 = alarm }

        var next = view
        let ease = reducesMotion ? 1 : min(1, delta * 4)
        next.focus += (goal.focus - next.focus) * ease
        next.distance += (goal.distance - next.distance) * ease
        next.pitch += (goal.pitch - next.pitch) * ease
        next.yaw += (goal.yaw - next.yaw) * ease
        next.stretch += (goal.stretch - next.stretch) * ease
        next.slide += (goal.slide - next.slide) * ease
        let isSettled = distance(next.focus, goal.focus) < 0.002 && abs(next.distance - goal.distance) < 0.002 && abs(next.pitch - goal.pitch) + abs(next.yaw - goal.yaw) < 0.0005
            && abs(next.stretch - goal.stretch) + abs(next.slide - goal.slide) < 0.0005
        if isSettled { next = goal }
        // Labels follow this, so leave it alone when nothing moves.
        guard next != view || !isCameraPlaced else { return }
        view = next
        isCameraPlaced = true
        camera.look(at: view.center, from: view.eye, relativeTo: nil)
    }

    private func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, t: Float) -> SIMD3<Float> { a + (b - a) * t }
}
