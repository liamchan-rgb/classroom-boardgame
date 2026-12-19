import MetalKit
import SpriteKit

struct PreparedMeadow {
    let definition: SceneDefinition
    let roadMask: CGImage
    let terrainField: CGImage
    let waterFlowField: MeadowRoadMask.WaterFlowField?
    let waterSystem: MeadowWaterSystem
    let props: [SceneDefinition.Prop]
    let textures: [String: SKTexture]
    let heroes: [[[SKTexture]]]
    let effects: EnvironmentShaders
    let renderer: MeadowShadowRenderer?
}

enum MeadowLoader {
    private static let queue = DispatchQueue(label: "meadow.loading", qos: .userInitiated)

    static func load(device: MTLDevice?, definition supplied: SceneDefinition? = nil, diagnosticSize: CGSize? = nil, progress: @escaping (Float, String) -> Void,
                     completion: @escaping (Result<PreparedMeadow, Error>) -> Void) {
        func report(_ value: Double, _ text: String) {
            DispatchQueue.main.async { progress(Float(value), text) }
        }
        queue.async {
            do {
                report(0.02, "读取地图")
                let definition = supplied ?? SceneDefinition.load()
                let network = TrailNetwork(roads: definition.roads, patrolStart: definition.startNodeID)
                let nodePoints = definition.props.filter { $0.nodeID != nil }.map { CGPoint(x: $0.x, y: $0.y + 26) }
                let bossPoints = definition.props.filter { $0.nodeID != nil && ($0.asset.hasPrefix("NodeBoss") || $0.asset.hasPrefix("SkyBoss")) }.map { CGPoint(x: $0.x, y: $0.y + 26) }
                let startPoint = definition.props.first(where: { $0.asset == "CampTent" || $0.asset == "SkyCampDock" }).map { CGPoint(x: $0.x, y: $0.y + 26) }
                let cobbleCenters: [(point: CGPoint, radius: CGFloat)] = definition.props.compactMap { p in
                    guard p.nodeID != nil else { return nil }
                    if p.asset.hasPrefix("NodeBoss") || p.asset.hasPrefix("SkyBoss") { return (CGPoint(x: p.x, y: p.y + 20), 175) }
                    if p.asset == "CampTent" || p.asset == "SkyCampDock" || p.asset == "NodeCombatTower" || p.asset.hasPrefix("SkyCombat") { return (CGPoint(x: p.x, y: p.y + 18), 125) }
                    return nil
                }
                let water = MeadowRoadMask.planWaterSystem(
                    network: network, nodePoints: nodePoints, bossPoints: bossPoints,
                    startPoint: startPoint, mapHeight: definition.mapHeight ?? 720, seed: definition.seed,
                    theme: definition.resolvedTheme
                )
                let terrainTextures = MeadowRoadMask.makeTerrainTextures(network: network, bounds: definition.worldBounds, water: water, cobbleCenters: cobbleCenters) {
                    report(0.05 + $0 * 0.22, definition.resolvedTheme == .skyIsland ? "准备浮空群岛与云海" : "准备地形与水系")
                }
                let mask = terrainTextures.roadMask
                let terrainField = terrainTextures.terrainField
                let waterFlowField = terrainTextures.waterFlowField
                // Filter out any static non-landmark props inside the river/lake footprint or Sky Island void,
                // and skip redundant standalone MapPonds when they sit too close to the connected river/lake.
                let isSky = definition.resolvedTheme == .skyIsland
                let safeBaseProps = definition.props.filter { prop in
                    if prop.nodeID != nil { return true }
                    let pt = CGPoint(x: prop.x, y: prop.y)
                    if isSky {
                        if prop.asset == "MapPond" || prop.asset == "MapCliffTerrace" || prop.asset == "MapCliffCorner"
                            || prop.asset == "MapHillMound" || prop.asset == "MapRiverBoulders" || prop.asset == "MapReedsCattail" {
                            return false
                        }
                        if water.isOnCliffWall(pt, margin: 18) || water.isNearWater(pt, margin: 20) { return false }
                        return !water.isNearBridge(pt, padAlong: 18, padAcross: 22)
                    }
                    if prop.asset == "MapPond", water.lake != nil, water.isNearWater(pt, margin: 165) { return false }
                    if prop.asset == "MapCliffTerrace" || prop.asset == "MapCliffCorner", pt.y < 110 { return false }
                    if water.isOnCliffWall(pt, margin: 14) { return false }
                    return !water.isNearWater(pt, margin: 18) && !water.isNearBridge(pt, padAlong: 16, padAcross: 20)
                }
                let props = safeBaseProps
                    + LivingWorld.worldDioramaProps(definition: definition, baseProps: safeBaseProps, network: network, water: water)
                    + LivingWorld.meadowDetails(definition: definition, network: network)
                    + LivingWorld.roadsideGrass(network: network, seed: definition.seed, water: water)
                var images: [String: CGImage] = [:]
                var textures: [String: SKTexture] = [:]
                let names = Set(props.map(\.asset)
                    + ["MeadowGround", "MapGroundAutumn", "MapGroundBlossom", "MapGroundSanctum",
                       "MapCliffWallTile",
                       "MapGroundStonePlaza", "MapPropVictoryBanner", "Banner", "OakA", "Flowers",
                       "MapMountainPeakA", "MapMountainPeakB", "MapWaterfallGorge", "MapTerraceCliff",
                       "MapTreeWillow", "MapTreeBirch", "MapTreeCypress", "MapTreeAncientOak",
                       "MapFernsCluster", "MapTallGrassTuft", "MapBerryBush", "MapRiverBoulders",
                       "MapCloverMossPatch", "MapWildflowerBed", "MapFloweringShrub", "MapReedsCattail",
                       "MapCritterBunny", "MapCritterSquirrel", "MapCritterDuck", "MapCritterBird",
                       "MapBridgeHoriz", "MapBridgeVert", "MapStairsFront", "MapStairsSide", "MapStoneStairs",
                       "MapLakeIslet", "MapWoodPier", "MapLakeFlora", "MapHillMound", "MapTrailFence",
                       "SkyCampDock", "SkyCombatTower", "SkyCombatBastion", "SkyBossSanctum", "SkyBossAltar",
                       "SkyRewardCache", "SkyRewardGreenhouse", "SkyEmptyGazebo", "SkyEmptyWaystone",
                       "SkyBridgeHoriz", "SkyBridgeVert", "SkyStonePlaza",
                       "SkyTreeGold", "SkyTreeBlossom", "SkyCrystalCluster", "SkyMarblePillar"]
                    + HeroFrames.atlasNames).sorted()
                for (index, name) in names.enumerated() {
                    let sourceImg = HeroFrames.isGenerated(name)
                        ? HeroFrames.image(named: name)
                        : (VoxelSpriteBaker.shared.worldAssetImage(named: name) ?? UIImage(named: name))
                    guard let image = sourceImg?.cgImage else { throw ShadowLabError.setup("素材缺失：\(name)") }
                    images[name] = image
                    report(0.28 + Double(index + 1) / Double(names.count) * 0.13, "准备场景素材")
                }
                let renderer: MeadowShadowRenderer?
                if let device {
                    report(0.50, "准备实时投影")
                    var lastStage = ""
                    renderer = try MeadowShadowRenderer(
                        device: device, props: props, roadMask: mask,
                        terrainField: terrainField, waterFlowField: waterFlowField, plungePool: water.plungePool,
                        bounds: definition.worldBounds, images: images, seed: definition.seed,
                        theme: definition.resolvedTheme
                    ) {
                        report(0.50 + $0 * 0.23, $1)
                        if diagnosticSize != nil, lastStage != $1 {
                            lastStage = $1
                            MeadowGPUDiagnostics.shared.beginStage("A00 初始化：\($1)", kind: "CPU resource/pipeline setup; not GPU completion")
                        }
                    }
                    if let diagnosticSize {
                        try renderer?.diagnoseStartup(size: diagnosticSize) { report(0.73 + $0 * 0.10, $1) }
                    }
                } else { renderer = nil }
                // Construct/preload SpriteKit resources only after the native
                // probes, so a prior SpriteKit fault cannot poison A01...A04.
                for name in names where !HeroFrames.atlasNames.contains(name) {
                    let texture = SKTexture(cgImage: images[name]!); texture.filteringMode = .linear
                    textures[name] = texture
                }
                var heroes: [[[SKTexture]]] = []
                for index in 1...3 {
                    heroes.append(HeroFrames.load(index))
                    report(0.83 + Double(index) * 0.003, "准备旅人")
                }
                let effects = EnvironmentShaders(worldHeight:definition.worldBounds.height)
                let prepared = PreparedMeadow(definition: definition, roadMask: mask, terrainField: terrainField,
                                             waterFlowField: waterFlowField, waterSystem: water, props: props,
                                             textures: textures, heroes: heroes, effects: effects, renderer: renderer)
                report(0.84, "上传场景纹理")
                if diagnosticSize != nil { MeadowGPUDiagnostics.shared.beginStage("B00 SpriteKit 纹理预加载", kind: "SpriteKit preload API; GPU completion is not exposed") }
                SKTexture.preload(Array(textures.values) + heroes.flatMap { $0.flatMap { $0 } }) {
                    DispatchQueue.main.async { completion(.success(prepared)) }
                }
            } catch { DispatchQueue.main.async { completion(.failure(error)) } }
        }
    }

}

/// Warm the actual SKView renderer one pipeline at a time, with complete view
/// frames between stages. Match textured/untextured and additive variants;
/// offscreen textured sprites do not warm every real foreground pipeline.
final class MeadowWarmupScene: SKScene {
    private let prepared: PreparedMeadow
    private let progress: (Double) -> Void
    private var completion: (([String: Double]) -> Void)?
    private var stage = 0
    private var frames = 0
    private var advancing = false
    private var stageBegan: TimeInterval = 0
    private var timings: [String: Double] = [:]

    init(size: CGSize, prepared: PreparedMeadow, progress: @escaping (Double) -> Void,
         completion: @escaping ([String: Double]) -> Void) {
        self.prepared = prepared; self.progress = progress; self.completion = completion
        super.init(size: size)
        scaleMode = .resizeFill; backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMove(to view: SKView) { advance() }

    override func didFinishUpdate() {
        guard !advancing, completion != nil else { return }
        frames += 1
        if frames >= 3 {
            advancing = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard !self.isPaused else { self.advancing = false; self.frames = 0; return }
                self.timings["warmStage\(self.stage - 1)"] = ProcessInfo.processInfo.systemUptime - self.stageBegan
                self.advance()
            }
        }
    }

    private func advance() {
        removeAllChildren()
        progress(Double(stage) / 10)
        guard stage < 10 else {
            let finished = completion; completion = nil
            finished?(timings)
            return
        }
        stageBegan = ProcessInfo.processInfo.systemUptime
        let node: SKNode
        if stage < 6 {
            let effects = prepared.effects
            let shaders = [effects.vegetation, effects.meadowPlants, effects.contact,
                           effects.backMist, effects.sunlight, effects.frontMist]
            let sprite: SKSpriteNode
            if stage < 2 {
                sprite = SKSpriteNode(texture: prepared.textures[stage == 0 ? "OakA" : "Flowers"],
                                      size: CGSize(width: 64, height: 64))
            } else { sprite = SKSpriteNode(color: .white, size: CGSize(width: 64, height: 64)) }
            if stage == 4 { sprite.blendMode = .add }
            effects.apply(shaders[stage], to: sprite, origin: .zero, extent: sprite.size)
            node = sprite
        } else if stage < 8 {
            let label = SKLabelNode(fontNamed: stage == 6 ? "Georgia-Bold" : "HelveticaNeue-Medium")
            label.text = "? ✓ P1 P2 P3"; label.fontSize = stage == 6 ? 20 : 10
            node = label
        } else if stage == 8 {
            let shape = SKShapeNode(ellipseOf: CGSize(width: 24, height: 12))
            shape.fillColor = .white; shape.strokeColor = .gray
            node = shape
        } else {
            let emitter = SKEmitterNode()
            emitter.particleTexture = prepared.textures["Flowers"]
            emitter.particleBirthRate = 4; emitter.particleLifetime = 2
            emitter.particleScale = 0.01
            emitter.particleBlendMode = .add
            emitter.advanceSimulationTime(1)
            node = emitter
        }
        node.position = CGPoint(x: size.width / 2, y: size.height / 2)
        addChild(node)
        stage += 1; frames = 0; advancing = false
    }
}
