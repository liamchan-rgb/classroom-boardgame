import SwiftUI
import MetalKit
import UIKit
import simd
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Live 3D Voxel Combat Actors

struct VoxelCombatHeroActor: Equatable {
    let id: String
    let style: VoxelHeroStyle
    let screenPos: CGPoint
    let facing: Float          // +1 right, -1 left
    let hopOffset: Float
    let scale: Float
    let flashWhite: Float
    let tint: SIMD4<Float>
    let tiltAngle: Float
    let alive: Bool
    var moveIntensity: Float = 0
    var actionProgress: Float = 0   // 0..1 attack/cast, <0 hurt, >1.5 KO
    var animPhase: Float = 0
    var yawAngle: Float? = nil
}

struct VoxelCombatMonsterActor: Equatable {
    let id: String
    let species: String
    let screenPos: CGPoint
    let facing: Float
    let hopOffset: Float
    let scale: Float
    let flashWhite: Float
    let tint: SIMD4<Float>
    let dead: Bool
    let isBoss: Bool
    let shieldActive: Bool
    let shieldTint: SIMD4<Float>
    let shieldFlash: Float
    let shieldScale: Float
    var moveIntensity: Float = 0
    var actionProgress: Float = 0   // 0..1 attack/cast, <0 hurt
    var animPhase: Float = 0
    var yawAngle: Float? = nil
    var dropOffsetZ: Float = 0
}

struct VoxelCombatCrateActor: Equatable {
    let screenPos: CGPoint
    let bobOffset: Float
    let wiggleAngle: Float
    let scale: Float
}

// MARK: - 7 World-Matched Combat Environments (Zero Repetitive Arenas!)

enum VoxelCombatEnvironment: String, Equatable {
    case meadowRiverside       // Winding crystal brook + arched wood bridge + hero camp
    case meadowAutumnOutpost   // Golden autumn grove + watchtower + dusk amber glow
    case meadowBlossomShrine   // Sakura blossom garden + blue-domed shrine + waystone + extra butterflies
    case meadowHighlandTower   // Elevated highland cliffs + twin watchtowers + pines & cool air
    case meadowObsidianSanctum // Final Boss / Sanctum obsidian colosseum + magma cracks + dark temple
    case skyCelestialDais      // Floating white-marble arena + satellite islets + sky bridges
    case skyBastionSanctum     // Sky elite/final bastion + soaring sky citadel + waterfalls

    var isSky: Bool {
        self == .skyCelestialDais || self == .skyBastionSanctum
    }

    var isFinalStyle: Bool {
        self == .meadowObsidianSanctum
    }

    var hasBrook: Bool {
        self == .meadowRiverside
    }
}

// MARK: - Pure-Metal 3D Combat FX, Gadgets, Craters, Flung Mobs & Prep Actors

struct VoxelCombatFlyingMobActor: Equatable {
    let id: String
    let species: String
    let from: CGPoint
    let to: CGPoint
    let progress: Float
    let arcWorldZ: Float
    let spinAngle: Float
    let scale: Float
}

struct VoxelCombatFlyingGadgetActor: Equatable {
    let id: String
    let kind: String // "bomb" | "frost" | "potion" | "drum" | "candy"
    let from: CGPoint
    let to: CGPoint
    let progress: Float
    let arcWorldZ: Float
    let spinAngle: Float
    let scale: Float
}

struct VoxelCombatCraterActor: Equatable {
    let id: String
    let screenPos: CGPoint
    let scale: Float
    let alpha: Float
    let tint: SIMD3<Float>
}

struct VoxelCombatCrateBurstActor: Equatable {
    let screenPos: CGPoint
    let age: Float
    let scale: Float
}

struct VoxelCombatPrepActor: Equatable {
    let id: String
    let species: String
    let screenPos: CGPoint
    let worldZ: Float
    let scale: Float
    let isMergeFlash: Bool
    let mergeProgress: Float
}

struct VoxelCombatProjectileActor: Equatable {
    let id: String
    let from: CGPoint
    let to: CGPoint
    let progress: Float
    let arcWorldZ: Float
    let tint: SIMD3<Float>
    let isOrb: Bool
    let scale: Float
}

struct VoxelCombatFXActor: Equatable {
    enum Style: Equatable {
        case shockRing, pillar, burstSparks, barrierRing
        case slashArc, castCircle, shieldRipple, breathCone, dustPuff
    }
    let id: String
    let style: Style
    let screenPos: CGPoint
    let worldZ: Float
    let progress: Float
    let tint: SIMD3<Float>
    let scale: Float
    var yaw: Float = 0
    var secondaryPos: CGPoint? = nil
}

struct VoxelCombatSceneSnapshot: Equatable {
    let theme: MeadowMapTheme
    let environment: VoxelCombatEnvironment
    let variantSeed: Int
    let stage: Int
    let kind: AutoChessBattleKind
    let laneCount: Int
    let teamIndices: [Int]
    let heroes: [VoxelCombatHeroActor]
    let monsters: [VoxelCombatMonsterActor]
    let crate: VoxelCombatCrateActor?
    let showdownChestPos: CGPoint?
    var flyingMobs: [VoxelCombatFlyingMobActor] = []
    var flyingGadgets: [VoxelCombatFlyingGadgetActor] = []
    var craters: [VoxelCombatCraterActor] = []
    var crateBurst: VoxelCombatCrateBurstActor? = nil
    var prepActors: [VoxelCombatPrepActor] = []
    var projectiles: [VoxelCombatProjectileActor] = []
    var effects: [VoxelCombatFXActor] = []
    var camera: VoxelCombatCamera = .defaultCamera

    var arenaSignature: String {
        "\(environment.rawValue):v\(variantSeed % 3):\(stage % 4):\(kind.rawValue):L\(laneCount):T\(teamIndices.map(String.init).joined(separator: ","))"
    }
}

// MARK: - Uniform & Vertex Structs (Exact Match with VoxelShaders.metal)

private struct VoxelCombatFrameUniforms {
    var viewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var sunDirTime: SIMD4<Float>
    var cameraPos: SIMD4<Float>
    var skyTop: SIMD4<Float>      // rgb = zenith sky, w = fogStart
    var skyHorizon: SIMD4<Float>
    var options: SIMD4<Float>
}

private struct VoxelCombatDrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>     // x=emissiveBoost, y=windScale, z=flashWhite, w=animPhase
    var animParams: SIMD4<Float> = .zero // x=mode, y=speed, z=actionProgress, w=moveIntensity/wingRoot
}

private struct VoxelCombatTerrainVertex {
    var position: SIMD4<Float>
    var normalExtra: SIMD4<Float>
    var uvExtra: SIMD4<Float>
}

private struct VoxelCombatTerrainUniforms {
    var biomeParams: SIMD4<Float>
    var bossPoints: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
}

private struct VoxelCombatGPUMesh {
    let opaqueBuffer: MTLBuffer?
    let opaqueCount: Int
    let translucentBuffer: MTLBuffer?
    let translucentCount: Int
}

private struct VoxelCombatProp {
    let meshKey: String
    let model: simd_float4x4
    let isCloud: Bool
    let cloudPhase: Float
    let emissiveBoost: Float
    let castsShadow: Bool
    var animMode: Float = 0
    var animPhase: Float = 0
}

private struct VoxelCombatCreature {
    enum Motion { case soar, flutter, hop, swim, glowDrift }
    let motion: Motion
    let meshKey: String
    let anchor: SIMD3<Float>
    let radiusX: Float
    let radiusY: Float
    let bobAmp: Float
    let speed: Float
    let phase: Float
    let scale: Float
    let emissive: Float
}

// MARK: - Dynamic Cinematic 3D Combat Camera (Synced 0.00px with SwiftUI HUD)

struct VoxelCombatCamera: Equatable {
    var target: SIMD3<Float>
    var distance: Float
    var pitch: Float
    var yaw: Float
    var roll: Float
    var fovY: Float = 25.0 * .pi / 180.0

    static let defaultCamera = VoxelCombatCamera(
        target: AutoChessCombatProjection.target,
        distance: AutoChessCombatProjection.distance,
        pitch: AutoChessCombatProjection.pitch,
        yaw: 0,
        roll: 0,
        fovY: AutoChessCombatProjection.fovY
    )

    var eye: SIMD3<Float> {
        let horiz = distance * cos(pitch)
        return SIMD3(
            target.x + sin(yaw) * horiz,
            target.y - cos(yaw) * horiz,
            target.z + distance * sin(pitch)
        )
    }

    var viewMatrix: simd_float4x4 {
        let forward = simd_normalize(target - eye)
        let worldUp = SIMD3<Float>(0, 0, 1)
        let right = simd_normalize(simd_cross(forward, worldUp))
        let orthoUp = simd_cross(right, forward)
        let tiltedUp = simd_normalize(orthoUp * cos(roll) + right * sin(roll))
        return ShadowLabMath.lookAt(eye: eye, target: target, up: tiltedUp)
    }

    var projMatrix: simd_float4x4 {
        let aspect: Float = 1280.0 / 720.0
        let near: Float = 4.0
        let far: Float = 260.0
        let f = 1.0 / tan(fovY * 0.5)
        return simd_float4x4(columns: (
            SIMD4(f / max(aspect, 0.01), 0, 0, 0),
            SIMD4(0, f, 0, 0),
            SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, (near * far) / (near - far), 0)
        ))
    }

    var viewProj: simd_float4x4 {
        projMatrix * viewMatrix
    }

    func worldToScreen(_ world: SIMD3<Float>) -> CGPoint {
        let clip = viewProj * SIMD4<Float>(world.x, world.y, world.z, 1.0)
        guard clip.w > 1e-4 else { return CGPoint(x: -9999, y: -9999) }
        let invW = 1.0 / clip.w
        return CGPoint(x: CGFloat((clip.x * invW + 1.0) * 640.0), y: CGFloat((1.0 - clip.y * invW) * 360.0))
    }

    func projectLogical(_ logicalPt: CGPoint, worldZ: Float = 0.0) -> CGPoint {
        let wp = AutoChessCombatProjection.screenToWorld(logicalPt, z: 0)
        return worldToScreen(SIMD3(wp.x, wp.y, worldZ))
    }

    func screenScaleFactor(at logicalPt: CGPoint = CGPoint(x: 640, y: 460)) -> CGFloat {
        CGFloat(min(1.18, max(0.90, AutoChessCombatProjection.distance / max(30.0, distance))))
    }
}

// MARK: - Heroic Telephoto 3D Battle Camera (Canonical Ground Plane Baseline)

enum AutoChessCombatProjection {
    static let fovY: Float = 25.0 * .pi / 180.0
    static let aspect: Float = 1280.0 / 720.0
    static let pitch: Float = 0.56 // ~32° dramatic heroic diorama angle
    static let distance: Float = 70.0
    static let target = SIMD3<Float>(0, 2.0, 0)
    static let eye = SIMD3<Float>(target.x, target.y - distance * cos(pitch), target.z + distance * sin(pitch))

    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let f = 1.0 / tan(fovY * 0.5)
        return simd_float4x4(columns: (
            SIMD4(f / max(aspect, 0.01), 0, 0, 0),
            SIMD4(0, f, 0, 0),
            SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, (near * far) / (near - far), 0)
        ))
    }

    static let viewMatrix: simd_float4x4 = ShadowLabMath.lookAt(eye: eye, target: target, up: SIMD3(0, 0, 1))
    static let projMatrix: simd_float4x4 = perspective(fovY: fovY, aspect: aspect, near: 4.0, far: 260.0)
    static let viewProj: simd_float4x4 = projMatrix * viewMatrix
    static let invViewProj: simd_float4x4 = simd_inverse(viewProj)

    static func screenToWorld(_ pt: CGPoint, z: Float = 0.0) -> SIMD2<Float> {
        let ndcX = Float(pt.x / 1280.0) * 2.0 - 1.0
        let ndcY = 1.0 - Float(pt.y / 720.0) * 2.0
        let near4 = invViewProj * SIMD4<Float>(ndcX, ndcY, 0.0, 1.0)
        let far4 = invViewProj * SIMD4<Float>(ndcX, ndcY, 1.0, 1.0)
        let nearP = SIMD3<Float>(near4.x, near4.y, near4.z) / max(near4.w, 1e-6)
        let farP = SIMD3<Float>(far4.x, far4.y, far4.z) / max(far4.w, 1e-6)
        let dir = farP - nearP
        let t = abs(dir.z) > 1e-5 ? ((z - nearP.z) / dir.z) : 0.0
        let hit = nearP + dir * t
        return SIMD2(hit.x, hit.y)
    }

    static func worldToScreen(_ world: SIMD3<Float>) -> CGPoint {
        let clip = viewProj * SIMD4<Float>(world.x, world.y, world.z, 1.0)
        guard clip.w > 1e-4 else { return CGPoint(x: -9999, y: -9999) }
        let invW = 1.0 / clip.w
        return CGPoint(x: CGFloat((clip.x * invW + 1.0) * 640.0), y: CGFloat((1.0 - clip.y * invW) * 360.0))
    }
}

// MARK: - Pure-Metal 3D Voxel Combat Stage Renderer

final class AutoChessVoxelCombatRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let shadowSize = 2048

    private let queue: MTLCommandQueue
    private let postProcess: MeadowPostProcess
    private let skyPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let terrainPipeline: MTLRenderPipelineState
    private let waterPipeline: MTLRenderPipelineState
    private let opaquePipeline: MTLRenderPipelineState
    private let translucentPipeline: MTLRenderPipelineState
    private let depthStateWrite: MTLDepthStencilState
    private let depthStateReadOnly: MTLDepthStencilState
    private let depthStateNone: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private var mainDepthTexture: MTLTexture?

    private var meshLibrary: [String: VoxelCombatGPUMesh] = [:]
    private var heroMeshCache: [VoxelHeroStyle: VoxelCombatGPUMesh] = [:]
    private var monsterMeshCache: [String: VoxelCombatGPUMesh] = [:]
    private var bossMeshCache: [String: VoxelCombatGPUMesh] = [:]
    private var cachedCustomRev: Int = -1

    private var terrainBuffer: MTLBuffer?
    private var terrainVertexCount = 0
    private var waterBuffer: MTLBuffer?
    private var waterVertexCount = 0
    private var terrainMaskTexture: MTLTexture?
    private var terrainUniforms = VoxelCombatTerrainUniforms(biomeParams: .zero, bossPoints: (.zero, .zero, .zero, .zero))
    private var arenaProps: [VoxelCombatProp] = []
    private var ambientCreatures: [VoxelCombatCreature] = []
    private var builtArenaSig = ""
    private var snapshot = VoxelCombatSceneSnapshot(
        theme: .meadow, environment: .meadowRiverside, variantSeed: 0,
        stage: 1, kind: .standardWave, laneCount: 1, teamIndices: [0],
        heroes: [], monsters: [], crate: nil, showdownChestPos: nil
    )

    private struct SmoothedCombatActor {
        var pos: SIMD2<Float>
        var yaw: Float
        var velSpeed: Float
    }

    private var paused = false
    private var elapsed: Float = 0
    private var lastFrameTime = CACurrentMediaTime()
    private var smoothedActors: [String: SmoothedCombatActor] = [:]
    private let inFlight = DispatchSemaphore(value: 2)
    private let stateLock = NSLock()

    init(device: MTLDevice) throws {
        self.device = device
        guard let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary() else {
            throw ShadowLabError.setup("无法创建 3D 战斗舞台 Metal 管线")
        }
        self.queue = queue
        self.postProcess = try MeadowPostProcess(device: device, library: library, enabled: true)

        var s = MeadowPostProcess.Settings.hd2d
        s.focus = 0.56
        s.clearHalfBand = 0.25
        s.smallReached = 0.42
        s.largeReached = 0.62
        s.tiltSmallSigma = 0.0020
        s.tiltLargeSigma = 0.0056
        s.bloomThreshold = 0.78
        s.bloomKnee = 0.20
        s.bloomSmall = 0.30
        s.bloomLarge = 0.16
        s.sCurve = 0.32
        s.saturation = 1.16
        s.warmHighlights = 0.032
        s.coolShadows = 0.028
        s.vignette = 0.26
        s.shaftIntensity = 0.08
        self.postProcess.settings = s

        let sDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: shadowSize, height: shadowSize, mipmapped: false
        )
        sDesc.storageMode = .private
        sDesc.usage = [.renderTarget, .shaderRead]
        guard let sMap = device.makeTexture(descriptor: sDesc) else {
            throw ShadowLabError.setup("无法分配 3D 战斗舞台阴影贴图")
        }
        self.shadowMap = sMap

        func makePipe(_ vert: String, _ frag: String?, blend: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vert)
            d.fragmentFunction = frag.flatMap { library.makeFunction(name: $0) }
            if frag != nil { d.colorAttachments[0].pixelFormat = .bgra8Unorm }
            d.depthAttachmentPixelFormat = .depth32Float
            if blend, let ca = d.colorAttachments[0] {
                ca.isBlendingEnabled = true
                ca.sourceRGBBlendFactor = .sourceAlpha
                ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
                ca.sourceAlphaBlendFactor = .one
                ca.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }

        self.skyPipeline = try makePipe("voxelSkyVertex", "voxelSkyFragment")
        self.shadowPipeline = try makePipe("voxelShadowVertex", nil)
        self.terrainPipeline = try makePipe("voxelTerrainVertex", "voxelTerrainFragment")
        self.waterPipeline = try makePipe("voxelTerrainVertex", "voxelWaterFragment", blend: true)
        self.opaquePipeline = try makePipe("voxelMainVertex", "voxelMainFragment")
        self.translucentPipeline = try makePipe("voxelMainVertex", "voxelMainFragment", blend: true)

        let dsWrite = MTLDepthStencilDescriptor()
        dsWrite.depthCompareFunction = .lessEqual
        dsWrite.isDepthWriteEnabled = true
        self.depthStateWrite = device.makeDepthStencilState(descriptor: dsWrite)!

        let dsRead = MTLDepthStencilDescriptor()
        dsRead.depthCompareFunction = .lessEqual
        dsRead.isDepthWriteEnabled = false
        self.depthStateReadOnly = device.makeDepthStencilState(descriptor: dsRead)!

        let dsNone = MTLDepthStencilDescriptor()
        dsNone.depthCompareFunction = .always
        dsNone.isDepthWriteEnabled = false
        self.depthStateNone = device.makeDepthStencilState(descriptor: dsNone)!

        super.init()
        preloadMeshes()
    }

    private func makeGPU(_ data: VoxelMeshData) -> VoxelCombatGPUMesh {
        let opBuf: MTLBuffer? = data.opaqueVertices.isEmpty ? nil : data.opaqueVertices.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = data.translucentVertices.isEmpty ? nil : data.translucentVertices.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        return VoxelCombatGPUMesh(
            opaqueBuffer: opBuf, opaqueCount: data.opaqueVertices.count,
            translucentBuffer: trBuf, translucentCount: data.translucentVertices.count
        )
    }

    private func preloadMeshes() {
        for kind in [VoxelTreeKind.ancientOak, .oak, .birch, .autumnMaple, .blossom, .alpinePine, .cypress, .skyGold, .skySakura] {
            meshLibrary["tree:\(kind)"] = makeGPU(VoxelSculptedLibrary.buildTree(kind: kind))
        }
        for flora in [VoxelFloraKind.floweringShrub, .autumnShrub, .berryBush, .fernCluster, .wildflowerBed, .cattailReeds, .lilyPadLotus, .mossyLogMushroom, .riverBoulders] {
            meshLibrary["flora:\(flora)"] = makeGPU(VoxelSculptedLibrary.buildFlora(kind: flora))
        }
        meshLibrary["cliffMeadow"] = makeGPU(VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: false))
        meshLibrary["woodBridge"] = makeGPU(VoxelSculptedLibrary.buildWoodArchBridge())
        meshLibrary["skyBridge"] = makeGPU(VoxelSculptedLibrary.buildSkyMarbleBridge())
        meshLibrary["campTent"] = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: "CampTent", role: .camp, theme: .meadow))
        meshLibrary["campPalisade"] = makeGPU(VoxelSculptedLibrary.buildCampTimberPalisade())
        meshLibrary["campPlinth"] = makeGPU(VoxelSculptedLibrary.buildCampSteppingPlinth())
        meshLibrary["watchtower"] = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: "NodeCombatTower", role: .elite, theme: .meadow))
        meshLibrary["shrine"] = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: "Shrine", role: .wonder, theme: .meadow))
        meshLibrary["waystone"] = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: "Waystone", role: .wonder, theme: .meadow))
        meshLibrary["bossSanctum"] = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: "NodeBossSanctum", role: .finalBoss, theme: .meadow))
        meshLibrary["skyBastion"] = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: "SkyCombatBastion", role: .elite, theme: .skyIsland))
        meshLibrary["skyBossSanctum"] = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: "SkyBossSanctum", role: .finalBoss, theme: .skyIsland))
        // Pure-Metal 3D combat gadgets, craters, open chest & FX primitives
        meshLibrary["gadgetBomb"] = makeGPU(VoxelSculptedLibrary.buildCombatGadgetBomb())
        meshLibrary["gadgetFrost"] = makeGPU(VoxelSculptedLibrary.buildCombatGadgetFrostCrystal())
        meshLibrary["gadgetPotion"] = makeGPU(VoxelSculptedLibrary.buildCombatGadgetGiantPotion())
        meshLibrary["gadgetDrum"] = makeGPU(VoxelSculptedLibrary.buildCombatGadgetTailwindDrum())
        meshLibrary["gadgetCandy"] = makeGPU(VoxelSculptedLibrary.buildCombatGadgetCandy())
        meshLibrary["impactCrater"] = makeGPU(VoxelSculptedLibrary.buildCombatImpactCrater())
        meshLibrary["crateOpen"] = makeGPU(VoxelSculptedLibrary.buildCombatCrateOpen())
        meshLibrary["fxBolt"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXBolt())
        meshLibrary["fxOrb"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXOrb())
        meshLibrary["fxSpark"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXSparkCube())
        meshLibrary["fxShockRing"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXShockRing())
        meshLibrary["fxPillar"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXPillar())
        meshLibrary["fxBarrierRing"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXBarrierRing())
        meshLibrary["fxSlashArc"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXSlashArc())
        meshLibrary["fxShieldWall"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXShieldWall())
        meshLibrary["fxVineErupt"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXVineErupt())
        meshLibrary["islandBase"] = makeGPU(VoxelSculptedLibrary.buildFloatingIslandBase())
        meshLibrary["skyWaterfall"] = makeGPU(VoxelSculptedLibrary.buildSkyWaterfallRibbon())
        meshLibrary["skyCrystal"] = makeGPU(VoxelSculptedLibrary.buildSkyCrystalCluster())
        meshLibrary["cloud"] = makeGPU(VoxelSculptedLibrary.buildCloudCluster())
        meshLibrary["pillarMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerPillar(isSky: false))
        meshLibrary["pillarSky"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerPillar(isSky: true))
        meshLibrary["dividerWallMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerWallSegment(isSky: false))
        meshLibrary["dividerWallSky"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerWallSegment(isSky: true))
        meshLibrary["parapetMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatParapetWall(isSky: false, finalBoss: false))
        meshLibrary["parapetSky"] = makeGPU(VoxelSculptedLibrary.buildCombatParapetWall(isSky: true, finalBoss: false))
        meshLibrary["parapetFinal"] = makeGPU(VoxelSculptedLibrary.buildCombatParapetWall(isSky: false, finalBoss: true))
        meshLibrary["archMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatRuinedArch(isSky: false, finalBoss: false))
        meshLibrary["archSky"] = makeGPU(VoxelSculptedLibrary.buildCombatRuinedArch(isSky: true, finalBoss: false))
        meshLibrary["archFinal"] = makeGPU(VoxelSculptedLibrary.buildCombatRuinedArch(isSky: false, finalBoss: true))
        meshLibrary["bannerRed"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0xD44237, isSky: false))
        meshLibrary["bannerBlue"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0x3271C9, isSky: false))
        meshLibrary["bannerYellow"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0xE6A922, isSky: false))
        meshLibrary["bannerGoldSky"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0x3A8AD6, isSky: true))
        meshLibrary["bannerCrimson"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0xB82E42, isSky: false))
        meshLibrary["weaponRack"] = makeGPU(VoxelSculptedLibrary.buildCombatWeaponRack())
        meshLibrary["campfire"] = makeGPU(VoxelSculptedLibrary.buildCombatCampfire())
        meshLibrary["brazier"] = makeGPU(VoxelSculptedLibrary.buildCombatBrazier())
        meshLibrary["crate"] = makeGPU(VoxelSculptedLibrary.buildCombatCrate())
        meshLibrary["shieldShell"] = makeGPU(VoxelSculptedLibrary.buildCombatShieldShell())
        meshLibrary["shieldRing"] = makeGPU(VoxelSculptedLibrary.buildCombatShieldRing())
        // Ambient wildlife
        meshLibrary["birdMeadow"] = makeGPU(VoxelSculptedLibrary.buildAmbientBird(isSky: false))
        meshLibrary["birdSky"] = makeGPU(VoxelSculptedLibrary.buildAmbientBird(isSky: true))
        meshLibrary["butterflyGold"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0xFFD94A))
        meshLibrary["butterflyPink"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0xFF9AC2))
        meshLibrary["butterflyBlue"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0x6FD6FF))
        meshLibrary["bunny"] = makeGPU(VoxelSculptedLibrary.buildAmbientBunny())
        meshLibrary["duck"] = makeGPU(VoxelSculptedLibrary.buildAmbientDuck())
        meshLibrary["fireflyWarm"] = makeGPU(VoxelSculptedLibrary.buildAmbientFirefly(hex: 0xFFE680))
        meshLibrary["fireflyCyan"] = makeGPU(VoxelSculptedLibrary.buildAmbientFirefly(hex: 0x80F4FF))
    }

    private func syncCustomAppearanceRevision() {
        let rev = VoxelCustomAppearanceStore.shared.revision
        stateLock.lock()
        if cachedCustomRev != rev {
            cachedCustomRev = rev
            heroMeshCache.removeAll()
            bossMeshCache.removeAll()
        }
        stateLock.unlock()
    }

    private func heroGPU(_ style: VoxelHeroStyle) -> VoxelCombatGPUMesh {
        syncCustomAppearanceRevision()
        stateLock.lock()
        if let hit = heroMeshCache[style] { stateLock.unlock(); return hit }
        stateLock.unlock()
        let data = VoxelCustomAppearanceStore.shared.heroOverride?.mesh ?? VoxelSculptedLibrary.buildSculptedHero(style: style)
        let gpu = makeGPU(data)
        stateLock.lock()
        heroMeshCache[style] = gpu
        stateLock.unlock()
        return gpu
    }

    private func monsterGPU(_ species: String, isBoss: Bool) -> VoxelCombatGPUMesh {
        syncCustomAppearanceRevision()
        stateLock.lock()
        if isBoss, let hit = bossMeshCache[species] { stateLock.unlock(); return hit }
        if !isBoss, let hit = monsterMeshCache[species] { stateLock.unlock(); return hit }
        stateLock.unlock()
        let data: VoxelMeshData
        if isBoss, let custom = VoxelCustomAppearanceStore.shared.bossOverride?.mesh {
            data = custom
        } else {
            data = isBoss ? VoxelSculptedLibrary.buildSculptedBoss(species: species) : VoxelSculptedLibrary.buildSculptedMonster(species: species)
        }
        let gpu = makeGPU(data)
        stateLock.lock()
        if isBoss { bossMeshCache[species] = gpu } else { monsterMeshCache[species] = gpu }
        stateLock.unlock()
        return gpu
    }

    func setPaused(_ paused: Bool) { self.paused = paused }

    func updateScene(_ next: VoxelCombatSceneSnapshot) {
        let sig = next.arenaSignature
        stateLock.lock()
        let needBuild = builtArenaSig != sig
        self.snapshot = next
        stateLock.unlock()
        if needBuild {
            rebuildArena(for: next)
        }
    }

    private static func translation(_ p: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(p.x, p.y, p.z, 1)))
    }
    private static func scale(_ s: Float) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(s, 0, 0, 0), SIMD4(0, s, 0, 0), SIMD4(0, 0, s, 0), SIMD4(0, 0, 0, 1)))
    }
    private static func scale3(_ sx: Float, _ sy: Float, _ sz: Float) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(sx, 0, 0, 0), SIMD4(0, sy, 0, 0), SIMD4(0, 0, sz, 0), SIMD4(0, 0, 0, 1)))
    }
    private static func rotationX(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, c, s, 0), SIMD4(0, -s, c, 0), SIMD4(0, 0, 0, 1)))
    }
    private static func rotationY(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (SIMD4(c, 0, -s, 0), SIMD4(0, 1, 0, 0), SIMD4(s, 0, c, 0), SIMD4(0, 0, 0, 1)))
    }
    private static func rotationZ(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (SIMD4(c, s, 0, 0), SIMD4(-s, c, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1)))
    }
    private static func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
        let denom = e1 - e0
        if abs(denom) < 1e-5 { return x >= e1 ? 1.0 : 0.0 }
        let t = max(0, min(1, (x - e0) / denom))
        return t * t * (3 - 2 * t)
    }

    private func rebuildArena(for snap: VoxelCombatSceneSnapshot) {
        let env = snap.environment
        let isSky = env.isSky
        let isFinal = env.isFinalStyle
        let hasBrook = env.hasBrook
        let phase = Float(snap.stage * 3 + snap.variantSeed * 5 + (isSky ? 7 : 1)) * 0.71
        let minX: Float = -52, maxX: Float = 52
        let minY: Float = -24, maxY: Float = 42
        let spanX = maxX - minX, spanY = maxY - minY

        // Biome ground biases passed via tu.bossPoints[0] (combat arena mode only!)
        let biomeBias: SIMD4<Float> = {
            switch env {
            case .meadowAutumnOutpost: return SIMD4(0.88, 0.04, 0.0, 1.0)
            case .meadowBlossomShrine: return SIMD4(0.02, 0.85, 0.0, 0.0)
            case .meadowHighlandTower: return SIMD4(0.06, 0.0, 0.86, 2.0)
            case .meadowObsidianSanctum: return SIMD4(0.18, 0.0, 0.35, 2.0)
            default: return SIMD4(0.12, 0.14, 0.0, 0.0)
            }
        }()

        func brookCenterY(_ wx: Float) -> Float {
            14.8 + sin(wx * 0.085 + phase * 0.35) * 1.95
        }
        func brookHalfWidth(_ wx: Float) -> Float {
            3.35 + 0.72 * sin(wx * 0.14 + 0.8)
        }
        func roadCenterY(_ wx: Float) -> Float {
            -2.4 + sin(wx * 0.08 + 0.4) * 2.5
        }
        func skyIslandAlpha(_ wx: Float, _ wy: Float) -> Float {
            if env == .skyBastionSanctum {
                // Stepped rectilinear white-marble citadel courtyard + satellite wings
                let court = Self.smoothstep(1.06, 0.86, max(abs(wx) / 28.8, abs(wy + 0.6) / 13.8))
                let westWing = Self.smoothstep(1.06, 0.84, max(abs(wx + 31.0) / 8.8, abs(wy - 11.5) / 6.8))
                let eastWing = Self.smoothstep(1.06, 0.84, max(abs(wx - 31.0) / 8.8, abs(wy - 11.5) / 6.8))
                let northKeep = Self.smoothstep(1.06, 0.84, max(abs(wx) / 12.2, abs(wy - 22.0) / 7.2))
                return max(court, max(westWing, max(eastWing, northKeep)))
            }
            // Asymmetric interconnected floating archipelago (NOT an oval pancake!)
            let mainCenter = Self.smoothstep(1.06, 0.84, max(abs(wx) / 26.5, abs(wy + 0.8) / 12.2))
            let westProm = Self.smoothstep(1.06, 0.82, max(abs(wx + 24.5) / 10.5, abs(wy + 4.2) / 9.2))
            let eastProm = Self.smoothstep(1.06, 0.82, max(abs(wx - 24.5) / 10.8, abs(wy - 1.2) / 9.8))
            let leftIso = Self.smoothstep(1.08, 0.82, hypot((wx + 32.0) / 9.0, (wy - 12.2) / 6.8))
            let rightIso = Self.smoothstep(1.08, 0.82, hypot((wx - 31.8) / 9.2, (wy - 12.5) / 7.0))
            let northIso = Self.smoothstep(1.08, 0.82, max(abs(wx) / 11.8, abs(wy - 22.2) / 6.8))
            return max(mainCenter, max(westProm, max(eastProm, max(leftIso, max(rightIso, northIso)))))
        }

        // Per-environment ground style passed to VoxelShaders.metal via tu.bossPoints[2].x:
        //   0 = open wilderness / road / sky archipelago (NO oval ring!)
        //   1 = rectilinear stone courtyard / shrine terrace / fortress court / sky citadel
        //   2 = volcanic obsidian causeway + branching magma fissures
        let groundStyle: Float = {
            switch env {
            case .meadowRiverside, .meadowAutumnOutpost, .skyCelestialDais:
                return 0.0
            case .meadowBlossomShrine, .meadowHighlandTower, .skyBastionSanctum:
                return 1.0
            case .meadowObsidianSanctum:
                return 2.0
            }
        }()

        // 1. 512×384 terrainMask (R=organic road/causeway, G=rectilinear terrace/court, B=brook/pond depth, A=island alpha)
        let maskW = 512, maskH = 384
        var maskBytes = [UInt8](repeating: 0, count: maskW * maskH * 4)
        for my in 0..<maskH {
            let v = Float(my) / Float(maskH - 1)
            let wy = minY + v * spanY
            for mx in 0..<maskW {
                let u = Float(mx) / Float(maskW - 1)
                let wx = minX + u * spanX
                var roadCov: Float = 0
                var plazaCov: Float = 0
                var wDepth: Float = 0

                switch env {
                case .meadowRiverside:
                    // Open grassy forest glade + curving country road + bridge approach (NO oval stone floor!)
                    let mainRoad = Self.smoothstep(5.4, 2.8, abs(wy - roadCenterY(wx)))
                    let bridgeApproach = Self.smoothstep(4.2, 2.1, abs(wx)) * Self.smoothstep(-5.0, 0.5, wy) * Self.smoothstep(28.0, 21.0, wy)
                    let campApron = Self.smoothstep(7.8, 4.4, hypot(wx + 24.5, wy - 8.8))
                    roadCov = max(mainRoad * 0.88, max(bridgeApproach * 0.90, campApron * 0.78))
                    let bDist = abs(wy - brookCenterY(wx))
                    let hw = brookHalfWidth(wx)
                    wDepth = Self.smoothstep(hw + 1.25, hw * 0.25, bDist)

                case .meadowAutumnOutpost:
                    // Wide curving amber frontier highway + compact rectangular outpost yard before north watchtower
                    let hwy = Self.smoothstep(7.6, 4.4, abs(wy - (-1.8 + sin(wx * 0.055) * 2.4)))
                    let northSpur = Self.smoothstep(4.8, 2.4, abs(wx)) * Self.smoothstep(-2.0, 2.5, wy) * Self.smoothstep(18.0, 12.0, wy)
                    roadCov = max(hwy * 0.90, northSpur * 0.86)
                    let yardDist = max(abs(wx) / 12.0, abs(wy - 11.8) / 5.2)
                    plazaCov = Self.smoothstep(1.06, 0.78, yardDist) * 0.88

                case .meadowBlossomShrine:
                    // Crisp rectangular sakura shrine courtyard + straight garden path + serene curved NE lotus pond
                    let rectCourt = max(abs(wx) / 23.8, abs(wy + 1.5) / 9.6)
                    plazaCov = Self.smoothstep(1.06, 0.82, rectCourt)
                    let northWalk = Self.smoothstep(4.0, 1.9, abs(wx + 2.5)) * Self.smoothstep(5.0, 8.5, wy) * Self.smoothstep(22.0, 17.0, wy)
                    let westLanternWalk = Self.smoothstep(3.4, 1.6, abs(wy + 1.5)) * Self.smoothstep(34.0, 24.0, abs(wx))
                    roadCov = max(northWalk * 0.92, westLanternWalk * 0.80)
                    let dPond = hypot((wx - 17.5) / 12.2, (wy - 16.5) / 5.2)
                    wDepth = Self.smoothstep(1.08, 0.40, dPond)

                case .meadowHighlandTower:
                    // Wide rectangular weathered flagstone fortress court framed by straight rampart wall
                    let rectCourt = max(abs(wx) / 26.0, abs(wy + 1.5) / 10.2)
                    plazaCov = Self.smoothstep(1.05, 0.84, rectCourt)
                    let gatePath = Self.smoothstep(4.6, 2.2, abs(wx)) * Self.smoothstep(6.0, 10.0, wy) * Self.smoothstep(24.0, 18.0, wy)
                    roadCov = gatePath * 0.88

                case .meadowObsidianSanctum:
                    // Rectangular obsidian temple causeway leading straight north to the dark sanctum
                    let causeway = max(abs(wx) / 25.5, abs(wy + 1.2) / 10.4)
                    plazaCov = Self.smoothstep(1.05, 0.84, causeway)
                    let altarStep = Self.smoothstep(5.6, 2.8, abs(wx)) * Self.smoothstep(5.0, 9.0, wy) * Self.smoothstep(25.0, 19.0, wy)
                    roadCov = altarStep * 0.94

                case .skyCelestialDais:
                    // Straight white-marble cross-promenade linking asymmetric sky archipelago (NO oval pancake floor!)
                    let horizWalk = Self.smoothstep(7.8, 5.0, abs(wy + 1.2)) * Self.smoothstep(31.5, 25.0, abs(wx))
                    let northWalk = Self.smoothstep(4.6, 2.4, abs(wx)) * Self.smoothstep(-9.0, -4.0, wy) * Self.smoothstep(25.0, 19.0, wy)
                    let wingWalkL = Self.smoothstep(3.8, 1.8, abs((wy - 3.8) + (wx + 20.0) * 0.55)) * Self.smoothstep(14.0, 8.0, abs(wx + 20.0))
                    let wingWalkR = Self.smoothstep(3.8, 1.8, abs((wy - 3.8) - (wx - 20.0) * 0.55)) * Self.smoothstep(14.0, 8.0, abs(wx - 20.0))
                    roadCov = max(horizWalk * 0.90, max(northWalk * 0.92, max(wingWalkL * 0.72, wingWalkR * 0.72)))

                case .skyBastionSanctum:
                    // Rectilinear white-marble citadel courtyard with straight ceremonial north approach
                    let rectCourt = max(abs(wx) / 25.0, abs(wy + 1.2) / 10.2)
                    plazaCov = Self.smoothstep(1.05, 0.84, rectCourt)
                    let northApproach = Self.smoothstep(5.0, 2.4, abs(wx)) * Self.smoothstep(6.0, 9.5, wy) * Self.smoothstep(24.0, 19.0, wy)
                    roadCov = northApproach * 0.92
                }

                let iAlpha: Float = isSky ? skyIslandAlpha(wx, wy) : 1.0
                let idx = (my * maskW + mx) * 4
                maskBytes[idx]     = UInt8(max(0, min(255, Int((roadCov * 255).rounded()))))
                maskBytes[idx + 1] = UInt8(max(0, min(255, Int((plazaCov * 255).rounded()))))
                maskBytes[idx + 2] = UInt8(max(0, min(255, Int((wDepth * 255).rounded()))))
                maskBytes[idx + 3] = UInt8(max(0, min(255, Int((iAlpha * 255).rounded()))))
            }
        }
        let mDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: maskW, height: maskH, mipmapped: false)
        mDesc.storageMode = .shared
        mDesc.usage = .shaderRead
        let maskTex = device.makeTexture(descriptor: mDesc)
        maskBytes.withUnsafeBytes { raw in
            maskTex?.replace(region: MTLRegionMake2D(0, 0, maskW, maskH), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: maskW * 4)
        }

        // 2. Smooth arena ground mesh (tailored elevation profile per real world environment!)
        let gx = 72, gy = 54
        var verts: [VoxelCombatTerrainVertex] = []
        verts.reserveCapacity(gx * gy * 6)
        func tz(_ wx: Float, _ wy: Float) -> Float {
            if isSky {
                let isNorth = Self.smoothstep(16.0, 19.0, wy)
                let isSide = Self.smoothstep(22.5, 25.5, abs(wx)) * Self.smoothstep(5.5, 8.5, wy)
                return isNorth * 1.45 + isSide * 0.95
            }
            let backRise: Float = env == .meadowHighlandTower ? 6.8 : (isFinal ? 5.0 : 3.8)
            let back = Self.smoothstep(env == .meadowHighlandTower ? 13.5 : 18.5, 38.0, wy) * backRise
            let side = Self.smoothstep(30.0, 46.0, abs(wx)) * (env == .meadowHighlandTower ? 3.2 : 1.8)
            var h = back + side
            if hasBrook {
                let bDist = abs(wy - brookCenterY(wx))
                let hw = brookHalfWidth(wx)
                h -= Self.smoothstep(hw + 1.0, hw * 0.35, bDist) * 0.78
            } else if env == .meadowBlossomShrine {
                let dPond = hypot((wx - 17.5) / 12.2, (wy - 16.5) / 5.2)
                h -= Self.smoothstep(1.06, 0.45, dPond) * 0.72
            }
            return h
        }
        for iy in 0..<gy {
            let v0 = Float(iy) / Float(gy), v1 = Float(iy + 1) / Float(gy)
            let y0 = minY + v0 * spanY, y1 = minY + v1 * spanY
            for ix in 0..<gx {
                let u0 = Float(ix) / Float(gx), u1 = Float(ix + 1) / Float(gx)
                let x0 = minX + u0 * spanX, x1 = minX + u1 * spanX
                let z00 = tz(x0, y0), z10 = tz(x1, y0), z11 = tz(x1, y1), z01 = tz(x0, y1)
                let nx = -(z10 - z00) / max(0.01, x1 - x0)
                let ny = -(z01 - z00) / max(0.01, y1 - y0)
                let n = simd_normalize(SIMD3<Float>(nx, ny, 1.0))
                let n4 = SIMD4(n.x, n.y, n.z, 0)
                let p00 = VoxelCombatTerrainVertex(position: SIMD4(x0, y0, z00, 0), normalExtra: n4, uvExtra: SIMD4(u0, v0, x0, y0))
                let p10 = VoxelCombatTerrainVertex(position: SIMD4(x1, y0, z10, 0), normalExtra: n4, uvExtra: SIMD4(u1, v0, x1, y0))
                let p11 = VoxelCombatTerrainVertex(position: SIMD4(x1, y1, z11, 0), normalExtra: n4, uvExtra: SIMD4(u1, v1, x1, y1))
                let p01 = VoxelCombatTerrainVertex(position: SIMD4(x0, y1, z01, 0), normalExtra: n4, uvExtra: SIMD4(u0, v1, x0, y1))
                verts.append(p00); verts.append(p10); verts.append(p11)
                verts.append(p00); verts.append(p11); verts.append(p01)
            }
        }
        let tBuf = verts.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        let waterN = SIMD4<Float>(0, 0, 1, 0)
        let waterVerts: [VoxelCombatTerrainVertex] = [
            VoxelCombatTerrainVertex(position: SIMD4(minX, minY, -0.06, 0), normalExtra: waterN, uvExtra: SIMD4(0, 0, minX, minY)),
            VoxelCombatTerrainVertex(position: SIMD4(maxX, minY, -0.06, 0), normalExtra: waterN, uvExtra: SIMD4(1, 0, maxX, minY)),
            VoxelCombatTerrainVertex(position: SIMD4(maxX, maxY, -0.06, 0), normalExtra: waterN, uvExtra: SIMD4(1, 1, maxX, maxY)),
            VoxelCombatTerrainVertex(position: SIMD4(minX, minY, -0.06, 0), normalExtra: waterN, uvExtra: SIMD4(0, 0, minX, minY)),
            VoxelCombatTerrainVertex(position: SIMD4(maxX, maxY, -0.06, 0), normalExtra: waterN, uvExtra: SIMD4(1, 1, maxX, maxY)),
            VoxelCombatTerrainVertex(position: SIMD4(minX, maxY, -0.06, 0), normalExtra: waterN, uvExtra: SIMD4(0, 1, minX, maxY)),
        ]
        let wBuf = waterVerts.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }

        // 3. Handcrafted Colosseum Architecture, Camp Props, Water Bridge & Organic Framing
        var props: [VoxelCombatProp] = []
        var creatures: [VoxelCombatCreature] = []

        func bannerKeyForTeam(_ tIdx: Int) -> String {
            if isFinal { return "bannerCrimson" }
            if isSky && snap.laneCount < 2 { return "bannerGoldSky" }
            switch abs(tIdx) % 3 {
            case 0: return "bannerRed"
            case 1: return "bannerBlue"
            default: return "bannerYellow"
            }
        }

        let archKey = isFinal ? "archFinal" : (isSky ? "archSky" : "archMeadow")
        let parapetKey = isFinal ? "parapetFinal" : (isSky ? "parapetSky" : "parapetMeadow")

        if isSky {
            // Main sculpted floating island dais (rectangular citadel vs asymmetric archipelago) + 3 satellite islets!
            if env == .skyBastionSanctum {
                props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(0, -0.6, -0.35)) * Self.scale3(2.80, 1.46, 0.85), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
            } else {
                props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(0, -0.8, -0.35)) * Self.scale3(2.45, 1.28, 0.82), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
                props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(-24.5, -4.2, -0.30)) * Self.scale3(1.02, 0.86, 0.76), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
                props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(24.5, 1.2, -0.30)) * Self.scale3(1.06, 0.90, 0.78), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
            }
            // Satellite islets (left, right, north)
            props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(-32.0, 12.2, 0.55)) * Self.scale3(0.86, 0.65, 0.58), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
            props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(31.8, 12.5, 0.55)) * Self.scale3(0.88, 0.66, 0.58), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
            props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(0.0, 22.2, 1.05)) * Self.scale3(1.06, 0.68, 0.62), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))

            // Pitched 3D marble sky bridges linking satellite islets to the celestial terrace!
            props.append(VoxelCombatProp(meshKey: "skyBridge", model: Self.translation(SIMD3(-21.5, 9.2, 0.42)) * Self.rotationZ(-0.22) * Self.rotationY(0.10) * Self.scale3(0.58, 0.54, 0.42), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            props.append(VoxelCombatProp(meshKey: "skyBridge", model: Self.translation(SIMD3(21.5, 9.2, 0.42)) * Self.rotationZ(0.22) * Self.rotationY(-0.10) * Self.scale3(0.58, 0.54, 0.42), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            props.append(VoxelCombatProp(meshKey: "skyBridge", model: Self.translation(SIMD3(0, 15.2, 0.62)) * Self.rotationZ(Float.pi * 0.5) * Self.rotationY(-0.12) * Self.scale3(0.60, 0.54, 0.44), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))

            // Cascading translucent waterfalls on edges & side islets
            for (wx, wy, wz, sc) in [(-24.0, -14.8, 0.0, 0.46), (24.0, -14.8, 0.0, 0.46), (-32.0, 6.2, 0.7, 0.36), (32.0, 6.2, 0.7, 0.36)] as [(Float, Float, Float, Float)] {
                props.append(VoxelCombatProp(meshKey: "skyWaterfall", model: Self.translation(SIMD3(wx, wy, wz)) * Self.scale(sc), isCloud: false, cloudPhase: 0, emissiveBoost: 0.28, castsShadow: false))
            }

            // Multi-layer drifting voxel clouds around horizon & beneath islands
            let cloudCoords: [(Float, Float, Float, Float)] = [
                (-38, 22, -4.5, 1.25), (-18, 28, -3.2, 1.15), (8, 30, -4.0, 1.35), (36, 20, -4.2, 1.20),
                (-30, -18, -6.2, 1.10), (-2, -20, -6.8, 1.28), (28, -17, -6.0, 1.12),
                (-42, 4, -5.0, 1.18), (42, 5, -5.0, 1.18)
            ]
            for (idx, cc) in cloudCoords.enumerated() {
                props.append(VoxelCombatProp(meshKey: "cloud", model: Self.translation(SIMD3(cc.0, cc.1, cc.2)) * Self.scale(cc.3), isCloud: true, cloudPhase: Float(idx) * 1.17, emissiveBoost: 0, castsShadow: false))
            }

            // Straight marble colonnade / sky balustrades (NO curved oval parapet ring!)
            for (ax, ay, sc) in [(-16.0, 10.6, 0.40), (16.0, 10.6, 0.40)] as [(Float, Float, Float)] {
                props.append(VoxelCombatProp(meshKey: archKey, model: Self.translation(SIMD3(ax, ay, 0)) * Self.scale(sc), isCloud: false, cloudPhase: 0, emissiveBoost: 0.42, castsShadow: true))
            }
            if env == .skyBastionSanctum {
                for px: Float in [-23.8, -8.2, 8.2, 23.8] {
                    props.append(VoxelCombatProp(meshKey: parapetKey, model: Self.translation(SIMD3(px, 10.8, 0)) * Self.scale3(0.48, 0.36, 0.34), isCloud: false, cloudPhase: 0, emissiveBoost: 0.25, castsShadow: true))
                }
            } else {
                // Airy open-terrace sky crystal pillars framing the promenade bridges!
                for (px, py) in [(-24.0, 10.2), (-9.0, 10.4), (9.0, 10.4), (24.0, 10.2)] as [(Float, Float)] {
                    props.append(VoxelCombatProp(meshKey: "pillarSky", model: Self.translation(SIMD3(px, py, 0)) * Self.scale(0.32), isCloud: false, cloudPhase: 0, emissiveBoost: 0.45, castsShadow: true))
                }
            }

            // Satellite islet trees, crystal spires & optional Sky Bastion/Sanctum citadel landmark!
            if env == .skyBastionSanctum {
                let citadelKey = isFinal || snap.kind == .finalBoss ? "skyBossSanctum" : "skyBastion"
                props.append(VoxelCombatProp(meshKey: citadelKey, model: Self.translation(SIMD3(0.0, 21.2, 1.45)) * Self.scale(0.36), isCloud: false, cloudPhase: 0, emissiveBoost: 0.45, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "skyBastion", model: Self.translation(SIMD3(-30.5, 12.2, 0.95)) * Self.rotationZ(0.28) * Self.scale(0.28), isCloud: false, cloudPhase: 0, emissiveBoost: 0.35, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "skyBastion", model: Self.translation(SIMD3(30.5, 12.2, 0.95)) * Self.rotationZ(-0.28) * Self.scale(0.28), isCloud: false, cloudPhase: 0, emissiveBoost: 0.35, castsShadow: true))
            }
            let isletTrees: [(Float, Float, Float, String, Float)] = env == .skyBastionSanctum
                ? [(-34.5, 13.0, 0.95, "tree:skyGold", 0.36), (34.5, 13.0, 0.95, "tree:skySakura", 0.36),
                   (-8.5, 24.5, 1.45, "tree:skySakura", 0.36), (8.5, 24.5, 1.45, "tree:skyGold", 0.38)]
                : [(-33.5, 13.0, 0.95, "tree:skyGold", 0.38), (-28.5, 13.2, 0.95, "tree:skySakura", 0.34),
                   (28.5, 13.2, 0.95, "tree:skySakura", 0.35), (33.5, 12.8, 0.95, "tree:skyGold", 0.38),
                   (-5.5, 24.0, 1.45, "tree:skySakura", 0.38), (5.5, 24.0, 1.45, "tree:skyGold", 0.40),
                   (-30.0, -3.5, 0.0, "tree:skyGold", 0.34), (30.5, 2.5, 0.0, "tree:skySakura", 0.34)]
            for (i, t) in isletTrees.enumerated() {
                props.append(VoxelCombatProp(meshKey: t.3, model: Self.translation(SIMD3(t.0, t.1, t.2)) * Self.rotationZ(Float(i) * 1.3) * Self.scale(t.4), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            for (cx, cy, cz, sc) in [(-20.5, 10.6, 0.0, 0.34), (20.5, 10.6, 0.0, 0.34), (-30.0, 10.5, 0.95, 0.32), (30.0, 10.5, 0.95, 0.32), (0.0, 23.0, 1.45, 0.40)] as [(Float, Float, Float, Float)] {
                props.append(VoxelCombatProp(meshKey: "skyCrystal", model: Self.translation(SIMD3(cx, cy, cz)) * Self.scale(sc), isCloud: false, cloudPhase: 0, emissiveBoost: 0.52, castsShadow: true))
            }
            // Waving celestial banners flanking the north promenade
            for (i, bx) in ([-12.2, 12.2, -22.2, 22.2] as [Float]).enumerated() {
                let teamIdx = i % max(1, snap.teamIndices.count)
                props.append(VoxelCombatProp(meshKey: bannerKeyForTeam(teamIdx), model: Self.translation(SIMD3(bx, 10.6, 0)) * Self.scale(0.32), isCloud: false, cloudPhase: 0, emissiveBoost: 0.22, castsShadow: true, animMode: 9, animPhase: Float(i) * 1.4))
            }
        } else {
            // Distinct Non-Circular Meadow Battlefields & Volcanic Causeway!
            // Waving Battle Banners flanking hero & monster sides
            let bSpots: [(Float, Float, Int)] = [(-19.8, 10.0, 0), (-10.8, 11.4, 0), (10.8, 11.4, max(0, snap.teamIndices.count - 1)), (19.8, 10.0, max(0, snap.teamIndices.count - 1))]
            for (i, bs) in bSpots.enumerated() {
                props.append(VoxelCombatProp(meshKey: bannerKeyForTeam(bs.2), model: Self.translation(SIMD3(bs.0, bs.1, 0)) * Self.scale(0.32), isCloud: false, cloudPhase: 0, emissiveBoost: isFinal ? 0.32 : 0.16, castsShadow: true, animMode: 9, animPhase: Float(i) * 1.35))
            }

            // Left-wing Hero Camp (unobstructed royal tent, glowing campfire, weapon rack!)
            if !isFinal && env != .meadowBlossomShrine {
                props.append(VoxelCombatProp(meshKey: "campTent", model: Self.translation(SIMD3(-25.0, 10.2, 0)) * Self.rotationZ(0.38) * Self.scale(0.32), isCloud: false, cloudPhase: 0, emissiveBoost: 0.35, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "campfire", model: Self.translation(SIMD3(-20.6, 7.6, 0)) * Self.scale(0.26), isCloud: false, cloudPhase: 0, emissiveBoost: 0.72, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "weaponRack", model: Self.translation(SIMD3(-25.8, 5.6, 0)) * Self.rotationZ(0.62) * Self.scale(0.25), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }

            // Environment-specific bespoke architecture (zero repetitive colosseum oval!)
            switch env {
            case .meadowRiverside:
                // Open forest glade & winding brook — timber palisade on camp flank, NO stone castle walls!
                props.append(VoxelCombatProp(meshKey: "campPalisade", model: Self.translation(SIMD3(-28.0, 11.4, 0)) * Self.rotationZ(0.32) * Self.scale(0.46), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                let bridgeY = brookCenterY(0)
                props.append(VoxelCombatProp(meshKey: "woodBridge", model: Self.translation(SIMD3(0, bridgeY, -0.05)) * Self.rotationZ(Float.pi * 0.5) * Self.scale3(0.48, 0.56, 0.44), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                for rx: Float in [-24, -18, -11, -5.5, 5.5, 11, 18, 24] {
                    let by = brookCenterY(rx)
                    let hw = brookHalfWidth(rx)
                    props.append(VoxelCombatProp(meshKey: "flora:cattailReeds", model: Self.translation(SIMD3(rx, by - hw * 0.85, -0.04)) * Self.scale(0.30), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
                    props.append(VoxelCombatProp(meshKey: "flora:lilyPadLotus", model: Self.translation(SIMD3(rx + 1.6, by + 0.35, -0.02)) * Self.scale(0.34), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
                    if abs(rx) > 10 {
                        props.append(VoxelCombatProp(meshKey: "flora:riverBoulders", model: Self.translation(SIMD3(rx - 1.5, by + hw * 0.8, -0.04)) * Self.scale(0.28), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                    }
                }
                for di in 0..<2 {
                    let dx: Float = di == 0 ? -13.5 : 13.5
                    creatures.append(VoxelCombatCreature(
                        motion: .swim, meshKey: "duck",
                        anchor: SIMD3(dx, brookCenterY(dx), -0.04),
                        radiusX: 3.6, radiusY: 1.1, bobAmp: 0.04,
                        speed: 0.48 + Float(di) * 0.14, phase: Float(di) * 2.2,
                        scale: 0.25, emissive: 0
                    ))
                }

            case .meadowAutumnOutpost:
                // Frontier autumn highway & timber-palisade outpost (NO curved stone parapets!)
                props.append(VoxelCombatProp(meshKey: "watchtower", model: Self.translation(SIMD3(0, 16.4, tz(0, 16.4))) * Self.scale(0.38), isCloud: false, cloudPhase: 0, emissiveBoost: 0.30, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "campPalisade", model: Self.translation(SIMD3(-13.5, 13.8, tz(-13.5, 13.8))) * Self.rotationZ(0.18) * Self.scale(0.48), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "campPalisade", model: Self.translation(SIMD3(13.5, 13.8, tz(13.5, 13.8))) * Self.rotationZ(-0.18) * Self.scale(0.48), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "campPalisade", model: Self.translation(SIMD3(-25.8, 10.6, tz(-25.8, 10.6))) * Self.rotationZ(0.42) * Self.scale(0.44), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "campPalisade", model: Self.translation(SIMD3(25.8, 10.6, tz(25.8, 10.6))) * Self.rotationZ(-0.42) * Self.scale(0.44), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "weaponRack", model: Self.translation(SIMD3(23.5, 6.2, 0)) * Self.rotationZ(-0.55) * Self.scale(0.26), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))

            case .meadowBlossomShrine:
                // Open rectangular sakura garden courtyard with stone lanterns, shrine & serene lotus pond!
                props.append(VoxelCombatProp(meshKey: "shrine", model: Self.translation(SIMD3(-2.5, 17.2, tz(-2.5, 17.2))) * Self.scale(0.42), isCloud: false, cloudPhase: 0, emissiveBoost: 0.48, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "waystone", model: Self.translation(SIMD3(5.6, 15.8, tz(5.6, 15.8))) * Self.scale(0.34), isCloud: false, cloudPhase: 0, emissiveBoost: 0.68, castsShadow: true))
                for (lx, ly) in [(-22.5, 9.8), (-11.2, 10.6), (11.2, 10.6), (-23.5, -8.5), (23.5, -8.5)] as [(Float, Float)] {
                    props.append(VoxelCombatProp(meshKey: "pillarMeadow", model: Self.translation(SIMD3(lx, ly, tz(lx, ly))) * Self.scale(0.26), isCloud: false, cloudPhase: 0, emissiveBoost: 0.42, castsShadow: true))
                }
                for (px, py) in [(12.2, 15.8), (17.2, 17.8), (22.4, 16.0), (19.6, 14.4)] as [(Float, Float)] {
                    props.append(VoxelCombatProp(meshKey: "flora:lilyPadLotus", model: Self.translation(SIMD3(px, py, -0.02)) * Self.scale(0.36), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
                }
                props.append(VoxelCombatProp(meshKey: "flora:cattailReeds", model: Self.translation(SIMD3(9.8, 15.4, -0.04)) * Self.scale(0.30), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
                creatures.append(VoxelCombatCreature(motion: .swim, meshKey: "duck", anchor: SIMD3(17.5, 16.8, -0.04), radiusX: 3.0, radiusY: 1.1, bobAmp: 0.04, speed: 0.50, phase: 0.6, scale: 0.25, emissive: 0))

            case .meadowHighlandTower:
                // Straight fortified highland rampart wall anchored by twin watchtowers on steep cliffs!
                for px: Float in [-22.5, -13.5, -5.0, 5.0, 13.5, 22.5] {
                    props.append(VoxelCombatProp(meshKey: parapetKey, model: Self.translation(SIMD3(px, 11.8, tz(px, 11.8))) * Self.scale3(0.46, 0.36, 0.36), isCloud: false, cloudPhase: 0, emissiveBoost: 0.22, castsShadow: true))
                }
                props.append(VoxelCombatProp(meshKey: "watchtower", model: Self.translation(SIMD3(-13.8, 16.6, tz(-13.8, 16.6))) * Self.scale(0.42), isCloud: false, cloudPhase: 0, emissiveBoost: 0.32, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "watchtower", model: Self.translation(SIMD3(13.8, 16.6, tz(13.8, 16.6))) * Self.scale(0.42), isCloud: false, cloudPhase: 0, emissiveBoost: 0.32, castsShadow: true))
                props.append(VoxelCombatProp(meshKey: "cliffMeadow", model: Self.translation(SIMD3(0.0, 23.5, tz(0, 23.5) - 0.6)) * Self.scale3(0.95, 0.60, 0.72), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))

            case .meadowObsidianSanctum:
                // Straight symmetrical obsidian colonnade causeway before the towering Final Boss temple!
                for (ax, ay, sc) in [(-16.2, 11.8, 0.42), (0.0, 12.2, 0.48), (16.2, 11.8, 0.42)] as [(Float, Float, Float)] {
                    props.append(VoxelCombatProp(meshKey: archKey, model: Self.translation(SIMD3(ax, ay, 0)) * Self.scale(sc), isCloud: false, cloudPhase: 0, emissiveBoost: 0.60, castsShadow: true))
                }
                for px: Float in [-24.5, -8.4, 8.4, 24.5] {
                    props.append(VoxelCombatProp(meshKey: parapetKey, model: Self.translation(SIMD3(px, 11.8, 0)) * Self.scale3(0.46, 0.36, 0.36), isCloud: false, cloudPhase: 0, emissiveBoost: 0.44, castsShadow: true))
                }
                props.append(VoxelCombatProp(meshKey: "bossSanctum", model: Self.translation(SIMD3(0.0, 20.8, tz(0, 20.8) - 0.3)) * Self.scale(0.46), isCloud: false, cloudPhase: 0, emissiveBoost: 0.65, castsShadow: true))
            default:
                break
            }

            // 5. Layered cliff bluffs & biome-matched multi-depth forest groves!
            let bluffScaleZ: Float = env == .meadowHighlandTower ? 0.78 : 0.58
            let bluffs: [(Float, Float, Float, Float)] = [
                (-33.0, 22.5, 0.72, 0.58), (-18.0, 26.5, 0.68, 0.56), (17.5, 27.0, 0.74, 0.60), (34.0, 22.0, 0.76, 0.62)
            ]
            for (i, bf) in bluffs.enumerated() {
                props.append(VoxelCombatProp(meshKey: "cliffMeadow", model: Self.translation(SIMD3(bf.0, bf.1, tz(bf.0, bf.1) - 0.8)) * Self.rotationZ(Float(i) * 1.15) * Self.scale3(bf.2, bf.3, bluffScaleZ), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            let biomePalette: [String] = {
                switch env {
                case .meadowAutumnOutpost:
                    return ["tree:autumnMaple", "tree:autumnOak", "tree:birch", "tree:autumnMaple", "tree:ancientOak"]
                case .meadowBlossomShrine:
                    return ["tree:blossom", "tree:willow", "tree:blossom", "tree:birch", "tree:skySakura"]
                case .meadowHighlandTower:
                    return ["tree:alpinePine", "tree:cypress", "tree:alpinePine", "tree:ancientOak"]
                case .meadowObsidianSanctum:
                    return ["tree:cypress", "tree:autumnOak", "tree:cypress", "tree:alpinePine"]
                default:
                    return ["tree:ancientOak", "tree:alpinePine", "tree:autumnMaple", "tree:birch", "tree:blossom", "tree:oak", "tree:cypress"]
                }
            }()
            let groves: [(Float, Float, Float)] = [
                (-36.5, 16.5, 0.45), (-32.5, 19.5, 0.44), (-28.5, 22.0, 0.36),
                (-22.5, 21.5, 0.37), (-13.5, 22.5, 0.43), (-7.5, 24.5, 0.36),
                (7.8, 24.0, 0.44), (13.8, 22.2, 0.38), (22.0, 22.0, 0.45),
                (28.5, 20.5, 0.36), (33.5, 18.0, 0.43), (37.0, 14.5, 0.38),
                (-34.0, 4.5, 0.40), (-33.0, -3.5, 0.36),
                (33.5, 4.8, 0.38), (32.5, -3.2, 0.38)
            ]
            for (i, tr) in groves.enumerated() {
                let k = biomePalette[(i + snap.variantSeed) % biomePalette.count]
                props.append(VoxelCombatProp(meshKey: k, model: Self.translation(SIMD3(tr.0, tr.1, tz(tr.0, tr.1))) * Self.rotationZ(Float(i) * 1.37) * Self.scale(tr.2), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            // Foreground & side framing flora (kept completely outside battle plane!)
            let floraSpots: [(Float, Float, String, Float)] = [
                (-29.5, -8.5, "flora:floweringShrub", 0.28), (-26.5, -10.5, "flora:wildflowerBed", 0.24),
                (29.5, -8.5, "flora:floweringShrub", 0.28), (26.5, -10.5, "flora:wildflowerBed", 0.24),
                (-29.8, 5.2, "flora:mossyLogMushroom", 0.26), (29.8, 5.2, "flora:berryBush", 0.26),
                (-19.5, 12.6, "flora:fernCluster", 0.24), (-11.8, 13.0, "flora:wildflowerBed", 0.23),
                (11.8, 13.0, "flora:fernCluster", 0.24), (19.5, 12.6, "flora:autumnShrub", 0.25)
            ]
            for fl in floraSpots {
                props.append(VoxelCombatProp(meshKey: fl.2, model: Self.translation(SIMD3(fl.0, fl.1, tz(fl.0, fl.1))) * Self.scale(fl.3), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
            }
        }

        // Flanking warm arena braziers (extra ring for Final Boss volcanic sanctum!)
        let brazierSpots: [(Float, Float, Float)] = isFinal
            ? [(-24.5, 7.5, 0.30), (-12.5, 10.6, 0.28), (12.5, 10.6, 0.28), (24.5, 7.5, 0.30), (-26.0, -4.5, 0.28), (26.0, -4.5, 0.28)]
            : [(-25.8, 7.2, 0.28), (25.8, 7.2, 0.28)]
        for bs in brazierSpots {
            props.append(VoxelCombatProp(meshKey: "brazier", model: Self.translation(SIMD3(bs.0, bs.1, 0)) * Self.scale(bs.2), isCloud: false, cloudPhase: 0, emissiveBoost: isFinal ? 0.85 : 0.60, castsShadow: true))
        }

        // Connected carved rune-stone / gold-marble Team Divider Walls + waving team banners for 2/3-team mode!
        if snap.kind == .standardWave && snap.laneCount >= 2 {
            let pKey = isSky ? "pillarSky" : "pillarMeadow"
            let wKey = isSky ? "dividerWallSky" : "dividerWallMeadow"
            for divIdx in 0..<(snap.laneCount - 1) {
                let syTop: CGFloat = 342.0
                let syBot: CGFloat = 602.0
                let pTop = AutoChessCombatProjection.screenToWorld(CGPoint(x: AutoChessBattleChoreographer.dividerX(index: divIdx, laneCount: snap.laneCount, atY: syTop), y: syTop), z: 0)
                let pBot = AutoChessCombatProjection.screenToWorld(CGPoint(x: AutoChessBattleChoreographer.dividerX(index: divIdx, laneCount: snap.laneCount, atY: syBot), y: syBot), z: 0)

                // Continuous wall segments spanning end-to-end
                let segCount = 5
                for si in 0..<segCount {
                    let t0 = (Float(si) + 0.5) / Float(segCount)
                    let pos = pTop + (pBot - pTop) * t0
                    let dir = pBot - pTop
                    let yaw = atan2(dir.y, dir.x) - Float.pi * 0.5
                    let segLen = simd_length(dir) / Float(segCount)
                    props.append(VoxelCombatProp(
                        meshKey: wKey,
                        model: Self.translation(SIMD3(pos.x, pos.y, 0)) * Self.rotationZ(yaw) * Self.scale3(0.24, segLen / 11.2, 0.25),
                        isCloud: false, cloudPhase: 0, emissiveBoost: 0.42, castsShadow: true
                    ))
                }
                // Carved end pillars + mid brazier + team battle banners at north end!
                for (step, tPos, sc) in [(0, Float(0.0), Float(0.29)), (1, Float(0.5), Float(0.22)), (2, Float(1.0), Float(0.29))] {
                    let wp = pTop + (pBot - pTop) * tPos
                    props.append(VoxelCombatProp(meshKey: pKey, model: Self.translation(SIMD3(wp.x, wp.y, 0)) * Self.scale3(sc, sc, step == 1 ? 0.26 : 0.34), isCloud: false, cloudPhase: 0, emissiveBoost: 0.42, castsShadow: true))
                    if step == 1 {
                        props.append(VoxelCombatProp(meshKey: "brazier", model: Self.translation(SIMD3(wp.x, wp.y + 0.35, 0.4)) * Self.scale(0.22), isCloud: false, cloudPhase: 0, emissiveBoost: 0.65, castsShadow: true))
                    }
                }
                let leftTeam = divIdx < snap.teamIndices.count ? snap.teamIndices[divIdx] : divIdx
                let rightTeam = (divIdx + 1) < snap.teamIndices.count ? snap.teamIndices[divIdx + 1] : (divIdx + 1)
                props.append(VoxelCombatProp(meshKey: bannerKeyForTeam(leftTeam), model: Self.translation(SIMD3(pTop.x - 1.2, pTop.y + 0.6, 0)) * Self.rotationZ(Float.pi) * Self.scale(0.28), isCloud: false, cloudPhase: 0, emissiveBoost: 0.18, castsShadow: true, animMode: 9, animPhase: Float(divIdx) * 1.9))
                props.append(VoxelCombatProp(meshKey: bannerKeyForTeam(rightTeam), model: Self.translation(SIMD3(pTop.x + 1.2, pTop.y + 0.6, 0)) * Self.scale(0.28), isCloud: false, cloudPhase: 0, emissiveBoost: 0.18, castsShadow: true, animMode: 9, animPhase: Float(divIdx) * 1.9 + 0.8))
            }
        }

        // 4. Lively Animated Ambient Wildlife (elevated flight paths clear of stone parapet ledges!)
        let birdKey = isSky ? "birdSky" : "birdMeadow"
        for i in 0..<5 {
            let side: Float = i % 2 == 0 ? -1.0 : 1.0
            creatures.append(VoxelCombatCreature(
                motion: .soar, meshKey: birdKey,
                anchor: SIMD3(side * 13.0, 17.5 + Float(i) * 2.0, 14.2 + Float(i % 2) * 2.5),
                radiusX: 11.5, radiusY: 3.8, bobAmp: 0.45,
                speed: 0.42 + Float(i) * 0.08, phase: Float(i) * 1.35,
                scale: 0.20, emissive: 0
            ))
        }
        let bKeys = ["butterflyGold", "butterflyPink", "butterflyBlue"]
        for i in 0..<5 {
            let fx = -21.0 + Float(i) * 10.5
            creatures.append(VoxelCombatCreature(
                motion: .flutter, meshKey: bKeys[i % bKeys.count],
                anchor: SIMD3(fx, 13.2 + Float(i % 2) * 1.8, 3.8),
                radiusX: 2.2, radiusY: 1.4, bobAmp: 0.62,
                speed: 1.45 + Float(i) * 0.2, phase: Float(i) * 1.9,
                scale: 0.22, emissive: 0
            ))
        }
        if !isSky && !isFinal {
            // 2 playful hopping bunnies outside the left & right meadow walls!
            for (bi, bx) in ([-27.5, 27.5] as [Float]).enumerated() {
                creatures.append(VoxelCombatCreature(
                    motion: .hop, meshKey: "bunny",
                    anchor: SIMD3(bx, -5.0 + Float(bi) * 1.5, 0),
                    radiusX: 1.9, radiusY: 1.3, bobAmp: 0.35,
                    speed: 0.95, phase: Float(bi) * 2.4,
                    scale: 0.25, emissive: 0
                ))
            }
        }
        let ffKey = isSky ? "fireflyCyan" : "fireflyWarm"
        for i in 0..<6 {
            let fx = -25.0 + Float(i) * 10.0
            creatures.append(VoxelCombatCreature(
                motion: .glowDrift, meshKey: ffKey,
                anchor: SIMD3(fx, 9.5 + Float(i % 2) * 3.0, 1.9 + Float(i % 3) * 0.9),
                radiusX: 1.8, radiusY: 1.4, bobAmp: 0.45,
                speed: 0.9 + Float(i) * 0.15, phase: Float(i) * 1.25,
                scale: 0.18, emissive: 0.85
            ))
        }

        let arenaMode: Float = isFinal ? 2.0 : 1.0
        let u = VoxelCombatTerrainUniforms(biomeParams: SIMD4(phase, isSky ? 1.0 : 0.0, 0.0, arenaMode), bossPoints: (biomeBias, .zero, SIMD4(groundStyle, 0, 0, 0), .zero))

        stateLock.lock()
        self.terrainBuffer = tBuf
        self.terrainVertexCount = verts.count
        self.waterBuffer = wBuf
        self.waterVertexCount = waterVerts.count
        self.terrainMaskTexture = maskTex
        self.terrainUniforms = u
        self.arenaProps = props
        self.ambientCreatures = creatures
        self.builtArenaSig = snap.arenaSignature
        self.postProcess.settings.haze = isSky ? SIMD4(0.76, 0.89, 0.99, 0.12) : (isFinal ? SIMD4(0.46, 0.24, 0.32, 0.12) : SIMD4(0.86, 0.81, 0.69, 0.10))
        stateLock.unlock()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let frameDt = Float(min(0.1, max(0.0, now - lastFrameTime)))
        if !paused { elapsed += frameDt }
        lastFrameTime = now

        guard inFlight.wait(timeout: .now()) == .success else { return }
        guard let drawable = view.currentDrawable,
              let passDescriptor = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer() else {
            inFlight.signal(); return
        }
        let w = Int(view.drawableSize.width), h = Int(view.drawableSize.height)
        guard w > 0, h > 0 else { inFlight.signal(); return }

        do {
            try encodeFrame(command: command, finalPass: passDescriptor, width: w, height: h, time: elapsed, dt: frameDt)
            let sem = inFlight
            command.addCompletedHandler { _ in sem.signal() }
            command.present(drawable)
            command.commit()
        } catch { inFlight.signal() }
    }

    private func ensureMainDepth(width: Int, height: Int) throws -> MTLTexture {
        if let existing = mainDepthTexture, existing.width == width, existing.height == height { return existing }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        desc.storageMode = .private
        desc.usage = .renderTarget
        guard let tex = device.makeTexture(descriptor: desc) else { throw ShadowLabError.setup("无法分配 3D 战斗深度缓冲") }
        mainDepthTexture = tex
        return tex
    }

    private func encodeFrame(command: MTLCommandBuffer, finalPass: MTLRenderPassDescriptor, width: Int, height: Int, time: Float, dt: Float = 1.0 / 60.0, useSmoothing: Bool = true) throws {
        stateLock.lock()
        let snap = snapshot
        let tBuf = terrainBuffer
        let tCount = terrainVertexCount
        let wBuf = waterBuffer
        let wCount = waterVertexCount
        let maskTex = terrainMaskTexture
        var tUniforms = terrainUniforms
        let props = arenaProps
        let creatures = ambientCreatures
        stateLock.unlock()

        tUniforms.biomeParams.z = time
        let cam = snap.camera
        let safeDt = max(0.004, min(0.05, dt))

        func smoothActor(id: String, targetPos: SIMD2<Float>, targetYaw: Float) -> (SIMD2<Float>, Float, Float) {
            guard useSmoothing else { return (targetPos, targetYaw, 0) }
            if var prev = smoothedActors[id] {
                let dPos = targetPos - prev.pos
                let dist = simd_length(dPos)
                if dist > 14.0 {
                    prev.pos = targetPos
                    prev.yaw = targetYaw
                    prev.velSpeed = 0
                } else {
                    let posAlpha = 1.0 - exp(-safeDt * 24.0)
                    let nextPos = prev.pos + dPos * posAlpha
                    let stepDist = simd_length(nextPos - prev.pos)
                    prev.velSpeed = stepDist / safeDt
                    prev.pos = nextPos
                    let yawDelta = atan2(sin(targetYaw - prev.yaw), cos(targetYaw - prev.yaw))
                    let yawAlpha = 1.0 - exp(-safeDt * 13.5)
                    prev.yaw += yawDelta * yawAlpha
                }
                smoothedActors[id] = prev
                return (prev.pos, prev.yaw, prev.velSpeed)
            }
            smoothedActors[id] = SmoothedCombatActor(pos: targetPos, yaw: targetYaw, velSpeed: 0)
            return (targetPos, targetYaw, 0)
        }
        var seenActorIDs = Set<String>()

        // Stage mood lighting tailored per real world environment!
        let env = snap.environment
        let isSky = env.isSky
        let skyTop: SIMD3<Float>
        let skyHorizon: SIMD3<Float>
        switch env {
        case .meadowObsidianSanctum:
            skyTop = SIMD3(0.24, 0.14, 0.34); skyHorizon = SIMD3(0.58, 0.32, 0.42)
        case .meadowAutumnOutpost:
            skyTop = SIMD3(0.40, 0.40, 0.58); skyHorizon = SIMD3(0.96, 0.68, 0.40) // Warm golden dusk
        case .meadowBlossomShrine:
            skyTop = SIMD3(0.32, 0.60, 0.90); skyHorizon = SIMD3(0.95, 0.85, 0.88) // Soft sakura spring sky
        case .meadowHighlandTower:
            skyTop = SIMD3(0.18, 0.34, 0.56); skyHorizon = SIMD3(0.68, 0.78, 0.88) // Crisp alpine highlands
        case .skyBastionSanctum:
            skyTop = SIMD3(0.14, 0.42, 0.84); skyHorizon = SIMD3(0.84, 0.92, 1.0)  // Radiant celestial citadel
        case .skyCelestialDais:
            skyTop = SIMD3(0.20, 0.52, 0.88); skyHorizon = SIMD3(0.76, 0.91, 0.99)
        case .meadowRiverside:
            switch snap.stage % 4 {
            case 2: skyTop = SIMD3(0.42, 0.42, 0.62); skyHorizon = SIMD3(0.95, 0.68, 0.42)
            case 3: skyTop = SIMD3(0.10, 0.16, 0.34); skyHorizon = SIMD3(0.28, 0.38, 0.58)
            default: skyTop = SIMD3(0.30, 0.60, 0.88); skyHorizon = SIMD3(0.84, 0.90, 0.80)
            }
        }

        let sunDir = simd_normalize(SIMD3<Float>(-0.52, -0.45, 1.15))
        let lightView = ShadowLabMath.lookAt(eye: cam.target + sunDir * 72.0, target: cam.target, up: SIMD3(0, 0, 1))
        let lightProj = ShadowLabMath.orthographic(halfWidth: 46.0, halfHeight: 36.0, near: 1.0, far: 165.0)
        var frameU = VoxelCombatFrameUniforms(
            viewProj: cam.viewProj,
            lightViewProj: lightProj * lightView,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(cam.eye, 0.0040),
            skyTop: SIMD4(skyTop, 68.0),
            skyHorizon: SIMD4(skyHorizon, 1.0),
            options: SIMD4(1.0, 1.0 / Float(shadowSize), 0.92, 0.72)
        )

        // Build actor draw lists
        var opaqueDraws: [(VoxelCombatGPUMesh, VoxelCombatDrawUniforms, Bool)] = [] // (mesh, uniforms, castShadow)
        var transDraws: [(VoxelCombatGPUMesh, VoxelCombatDrawUniforms)] = []

        for p in props {
            guard let gpu = meshLibrary[p.meshKey] else { continue }
            var m = p.model
            if p.isCloud { m = Self.translation(SIMD3(sin(time * 0.35 + p.cloudPhase) * 1.8, 0, cos(time * 0.28 + p.cloudPhase) * 0.3)) * m }
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(
                model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1),
                params: SIMD4(p.emissiveBoost, 1, 0, p.animPhase),
                animParams: SIMD4(p.animMode, 0, 0, 0)
            ), p.castsShadow))
        }

        // Animated ambient wildlife (flapping wings, bunny hops, paddling ducks + live shadows!)
        for c in creatures {
            guard let gpu = meshLibrary[c.meshKey] else { continue }
            let ang = time * c.speed + c.phase
            let x = c.anchor.x + cos(ang) * c.radiusX
            let y = c.anchor.y + sin(ang) * c.radiusY
            let z: Float
            let animP: SIMD4<Float>
            let castShadow: Bool
            switch c.motion {
            case .soar:
                z = c.anchor.z + sin(ang * 2.2) * c.bobAmp
                animP = SIMD4(1, 7.2, 0, 1.40) // Bird hinged wing flap
                castShadow = false
            case .flutter:
                z = c.anchor.z + sin(ang * 3.4) * c.bobAmp
                animP = SIMD4(1, 15.5, 0, 0.55) // Butterfly rapid flutter
                castShadow = false
            case .hop:
                z = c.anchor.z + abs(sin(time * 5.2 + c.phase)) * c.bobAmp
                animP = SIMD4(5, 5.2, 0, 1.0) // Bunny hop & ear twitch
                castShadow = true
            case .swim:
                z = c.anchor.z + sin(time * 2.4 + c.phase) * c.bobAmp
                animP = SIMD4(8, 2.8, 0, 1.0) // Duck swim bob + tail wag
                castShadow = true
            case .glowDrift:
                z = c.anchor.z + sin(ang * 2.3) * c.bobAmp
                animP = .zero
                castShadow = false
            }
            let vx = -sin(ang) * c.radiusX
            let vy = cos(ang) * c.radiusY
            let yaw = atan2(vy, vx) - Float.pi * 0.5
            let m = Self.translation(SIMD3(x, y, z)) * Self.rotationZ(yaw) * Self.scale(c.scale)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(
                model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1),
                params: SIMD4(c.emissive, 1, 0, c.phase),
                animParams: animP
            ), castShadow))
        }

        // Live 3D sculpted Heroes (Mode 2: breathe, stride, cape flutter, class-distinct attack, hurt recoil, victory cheer, KO fall!)
        for h in snap.heroes {
            let gpu = heroGPU(h.style)
            let rawWP = AutoChessCombatProjection.screenToWorld(h.screenPos, z: 0)
            let rawYaw: Float = h.yawAngle ?? (h.facing >= 0 ? 1.05 : -1.05)
            let (wp, yaw, velSpeed) = smoothActor(id: "h:\(h.id)", targetPos: rawWP, targetYaw: rawYaw)
            seenActorIDs.insert("h:\(h.id)")
            let dynMove = max(h.moveIntensity, min(1.0, velSpeed / 4.5))
            let m = Self.translation(SIMD3(wp.x, wp.y, h.hopOffset)) * Self.rotationZ(yaw) * Self.rotationX(h.tiltAngle) * Self.scale(h.scale)
            let atkSpeed: Float
            switch h.style.archetype {
            case .mage: atkSpeed = 8.5
            case .paladin: atkSpeed = 9.8
            case .knight: atkSpeed = 11.0
            case .ranger: atkSpeed = 12.5
            }
            let heroAnim = SIMD4<Float>(2, atkSpeed, h.actionProgress, h.alive ? dynMove : 0)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(
                model: m, normalMatrix: m, tint: h.tint,
                params: SIMD4(0.16, 1.0, h.flashWhite, h.animPhase),
                animParams: heroAnim
            ), h.alive))
        }

        // Live 3D sculpted Monsters, Minions & Bosses (full per-species GPU animation + smooth yaw tracking + dual-ring shields!)
        for mon in snap.monsters where !mon.dead {
            let gpu = monsterGPU(mon.species, isBoss: mon.isBoss)
            let rawWP = AutoChessCombatProjection.screenToWorld(mon.screenPos, z: 0)
            let profile = VoxelSculptedLibrary.creatureProfile(for: mon.species, isBoss: mon.isBoss)
            let frontIsPosY = profile.frontIsPosY
            let defaultYaw: Float
            if mon.isBoss {
                defaultYaw = frontIsPosY ? (mon.facing >= 0 ? -2.20 : 2.20) : (mon.facing >= 0 ? 1.15 : -1.15)
            } else if frontIsPosY {
                defaultYaw = mon.facing >= 0 ? -2.20 : 2.20
            } else {
                defaultYaw = mon.facing >= 0 ? 1.05 : -1.05
            }
            let rawYaw = mon.yawAngle ?? defaultYaw
            let keyID = "m:\(mon.id)"
            let (wp, yaw, velSpeed) = smoothActor(id: keyID, targetPos: rawWP, targetYaw: rawYaw)
            seenActorIDs.insert(keyID)
            let dynMove = max(mon.moveIntensity, min(1.0, velSpeed / 4.5))
            let animW: Float = (profile.animMode == 1) ? profile.animMoveOrWing :
                ((profile.animMode == 4) ? max(0.35, dynMove) :
                ((profile.animMode == 11) ? max(0.25, dynMove) :
                ((profile.animMode == 3 || profile.animMode == 10 || profile.animMode == 12 || profile.animMode == 13) ? dynMove : profile.animMoveOrWing)))
            let animP = SIMD4<Float>(profile.animMode, profile.animSpeed, mon.actionProgress, animW)
            let effectiveScale = mon.scale * profile.scaleMultiplier(forIsBoss: mon.isBoss)
            let totalZ = mon.hopOffset + mon.dropOffsetZ
            let m = Self.translation(SIMD3(wp.x, wp.y, totalZ)) * Self.rotationZ(yaw) * Self.scale(effectiveScale)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(
                model: m, normalMatrix: m, tint: mon.tint,
                params: SIMD4(mon.isBoss ? 0.22 : 0.14, 1.0, mon.flashWhite, mon.animPhase),
                animParams: animP
            ), true))

            if mon.isBoss && mon.shieldActive {
                let shieldCenter = SIMD3<Float>(wp.x, wp.y, totalZ + effectiveScale * (profile.heightVoxels * 0.48))
                let pulse = 1.0 + mon.shieldFlash * 0.09
                let sScale = mon.shieldScale * pulse
                let ringSpinBoost = mon.shieldFlash * 1.4
                if let shell = meshLibrary["shieldShell"] {
                    let sm = Self.translation(shieldCenter) * Self.scale(sScale)
                    transDraws.append((shell, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: mon.shieldTint, params: SIMD4(0.32 + mon.shieldFlash * 0.45, 0, mon.shieldFlash, 0))))
                }
                if let ring = meshLibrary["shieldRing"] {
                    let r1 = Self.translation(shieldCenter) * Self.rotationX(0.46) * Self.rotationZ(time * 0.85 + ringSpinBoost) * Self.scale(sScale * 0.94)
                    let r2 = Self.translation(shieldCenter) * Self.rotationY(0.58) * Self.rotationZ(-(time * 0.65 + ringSpinBoost) + 1.2) * Self.scale(sScale * 1.00)
                    opaqueDraws.append((ring, VoxelCombatDrawUniforms(model: r1, normalMatrix: r1, tint: mon.shieldTint, params: SIMD4(0.80 + mon.shieldFlash * 0.5, 0, mon.shieldFlash, 0)), false))
                    opaqueDraws.append((ring, VoxelCombatDrawUniforms(model: r2, normalMatrix: r2, tint: SIMD4(1.0, 0.95, 0.72, 1.0), params: SIMD4(0.70 + mon.shieldFlash * 0.4, 0, mon.shieldFlash, 0)), false))
                }
            }
        }
        if useSmoothing && smoothedActors.count > seenActorIDs.count + 8 {
            smoothedActors = smoothedActors.filter { seenActorIDs.contains($0.key) }
        }

        // Border mystery crate / Open crate burst / Showdown chest
        if let crate = snap.crate, let gpu = meshLibrary["crate"] {
            let wp = AutoChessCombatProjection.screenToWorld(crate.screenPos, z: 0)
            let m = Self.translation(SIMD3(wp.x, wp.y, crate.bobOffset)) * Self.rotationZ(crate.wiggleAngle) * Self.scale(crate.scale)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.35, 1, 0, 0)), true))
        } else if let burst = snap.crateBurst, let gpu = meshLibrary["crateOpen"] {
            let wp = AutoChessCombatProjection.screenToWorld(burst.screenPos, z: 0)
            let k = max(0, min(1, burst.age / 0.85))
            let m = Self.translation(SIMD3(wp.x, wp.y, k * 1.4)) * Self.scale(burst.scale * (1.0 + k * 0.28))
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1.0 - k), params: SIMD4(0.85, 0, k * 0.35, 0)), false))
            if let spGPU = meshLibrary["fxSpark"] {
                for si in 0..<6 {
                    let ang = Float(si) * (Float.pi * 2.0 / 6.0) + k * 3.0
                    let r = 0.8 + k * 3.4
                    let sm = Self.translation(SIMD3(wp.x + cos(ang) * r, wp.y + sin(ang) * r * 0.7, 1.2 + k * 4.5)) * Self.rotationZ(ang) * Self.scale(0.28 * (1.0 - k * 0.5))
                    opaqueDraws.append((spGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(1.0, 0.86, 0.32, 1.0), params: SIMD4(1.2, 0, 0, 0)), false))
                }
            }
        }
        if let chestPos = snap.showdownChestPos, let gpu = meshLibrary["crate"] {
            let wp = AutoChessCombatProjection.screenToWorld(chestPos, z: 0)
            let m = Self.translation(SIMD3(wp.x, wp.y, 0)) * Self.scale(0.32)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.35, 1, 0, 0)), true))
        }

        // 3D Impact Craters (replaces 2D MiniGameBrawlCrater!)
        if let craterGPU = meshLibrary["impactCrater"] {
            for cr in snap.craters {
                let wp = AutoChessCombatProjection.screenToWorld(cr.screenPos, z: 0)
                let m = Self.translation(SIMD3(wp.x, wp.y, 0.04)) * Self.scale3(cr.scale * 0.30, cr.scale * 0.24, 0.18)
                opaqueDraws.append((craterGPU, VoxelCombatDrawUniforms(
                    model: m, normalMatrix: m,
                    tint: SIMD4(0.45 + cr.tint.x * 0.55, 0.45 + cr.tint.y * 0.55, 0.45 + cr.tint.z * 0.55, cr.alpha),
                    params: SIMD4(0.55 * cr.alpha, 0, 0, 0)
                ), false))
            }
        }

        // 3D Tumbling Flying Monsters vaulting over team walls + 3D comet sparks + live shadow!
        let sparkGPU = meshLibrary["fxSpark"]
        for fm in snap.flyingMobs {
            let gpu = monsterGPU(fm.species, isBoss: false)
            let wpFrom = AutoChessCombatProjection.screenToWorld(fm.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(fm.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * fm.progress
            let curZ = sin(fm.progress * Float.pi) * fm.arcWorldZ + 0.6
            let m = Self.translation(SIMD3(curXY.x, curXY.y, curZ))
                * Self.rotationZ(fm.spinAngle * 0.7)
                * Self.rotationY(fm.spinAngle)
                * Self.rotationX(fm.spinAngle * 0.55)
                * Self.scale(fm.scale * (1.0 + sin(fm.progress * Float.pi) * 0.22))
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(
                model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1),
                params: SIMD4(0.24, 0, 0.18 * sin(fm.progress * Float.pi), 0)
            ), true))
            if let sparkGPU {
                for step in 1...5 {
                    let st = max(0, fm.progress - Float(step) * 0.055)
                    let tXY = wpFrom + (wpTo - wpFrom) * st
                    let tZ = sin(st * Float.pi) * fm.arcWorldZ + 0.6
                    let sc = (0.34 - Float(step) * 0.045)
                    let sm = Self.translation(SIMD3(tXY.x, tXY.y, tZ)) * Self.rotationZ(fm.spinAngle + Float(step)) * Self.scale(sc)
                    let col: SIMD4<Float> = step % 2 == 0 ? SIMD4(1.0, 0.88, 0.28, 1) : SIMD4(1.0, 0.48, 0.18, 1)
                    opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: col, params: SIMD4(1.25, 0, 0, 0)), false))
                }
            }
        }

        // 3D Flying Prank Gadgets arching from mystery crate + glowing trail + live shadow!
        for fg in snap.flyingGadgets {
            let key: String
            let trailCol: SIMD4<Float>
            switch fg.kind {
            case "bomb": key = "gadgetBomb"; trailCol = SIMD4(1.0, 0.52, 0.18, 1)
            case "frost": key = "gadgetFrost"; trailCol = SIMD4(0.45, 0.90, 1.0, 1)
            case "potion": key = "gadgetPotion"; trailCol = SIMD4(1.0, 0.46, 0.28, 1)
            case "drum": key = "gadgetDrum"; trailCol = SIMD4(0.42, 0.95, 1.0, 1)
            default: key = "gadgetCandy"; trailCol = SIMD4(1.0, 0.62, 0.84, 1)
            }
            guard let gpu = meshLibrary[key] else { continue }
            let wpFrom = AutoChessCombatProjection.screenToWorld(fg.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(fg.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * fg.progress
            let curZ = sin(fg.progress * Float.pi) * fg.arcWorldZ + 0.8
            let m = Self.translation(SIMD3(curXY.x, curXY.y, curZ))
                * Self.rotationZ(fg.spinAngle)
                * Self.rotationX(fg.spinAngle * 0.65)
                * Self.scale(fg.scale * (1.0 + sin(fg.progress * Float.pi) * 0.24))
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.42, 0, 0, 0)), true))
            if let sparkGPU {
                for step in 1...4 {
                    let st = max(0, fg.progress - Float(step) * 0.06)
                    let tXY = wpFrom + (wpTo - wpFrom) * st
                    let tZ = sin(st * Float.pi) * fg.arcWorldZ + 0.8
                    let sm = Self.translation(SIMD3(tXY.x, tXY.y, tZ)) * Self.scale(0.28 - Float(step) * 0.04)
                    opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: trailCol, params: SIMD4(1.2, 0, 0, 0)), false))
                }
            }
        }

        // 3D Ground Prep Show: dropping & merging minions directly in Metal!
        for pr in snap.prepActors {
            let wp = AutoChessCombatProjection.screenToWorld(pr.screenPos, z: 0)
            if pr.isMergeFlash {
                if let orbGPU = meshLibrary["fxOrb"] {
                    let k = pr.mergeProgress
                    for i in 0..<3 {
                        let ang = Float(i) * (Float.pi * 2.0 / 3.0) + k * 4.5
                        let r = (1.0 - k) * 3.8
                        let om = Self.translation(SIMD3(wp.x + cos(ang) * r, wp.y + sin(ang) * r * 0.65, 1.4)) * Self.scale(0.32)
                        opaqueDraws.append((orbGPU, VoxelCombatDrawUniforms(model: om, normalMatrix: om, tint: SIMD4(1.0, 0.88, 0.26, 1), params: SIMD4(1.3, 0, 0, 0)), false))
                    }
                }
            } else {
                let gpu = monsterGPU(pr.species, isBoss: false)
                let m = Self.translation(SIMD3(wp.x, wp.y, pr.worldZ)) * Self.rotationZ(0.82) * Self.scale(pr.scale)
                opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.32, 0, 0, 0), animParams: SIMD4(7, 6.0, 0, 1.0)), true))
            }
        }

        // 3D Parabolic Projectiles with rich 5-spark comet wake + glow halo!
        let orbGPU = meshLibrary["fxOrb"]
        for pj in snap.projectiles {
            let wpFrom = AutoChessCombatProjection.screenToWorld(pj.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(pj.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * pj.progress
            let curZ = 1.6 + sin(pj.progress * Float.pi) * pj.arcWorldZ
            let dx = wpTo.x - wpFrom.x
            let dy = wpTo.y - wpFrom.y
            let yaw = atan2(dy, dx) - Float.pi * 0.5
            let pitch = cos(pj.progress * Float.pi) * 0.42
            let key = pj.isOrb ? "fxOrb" : "fxBolt"
            if let gpu = meshLibrary[key] {
                let m = Self.translation(SIMD3(curXY.x, curXY.y, curZ)) * Self.rotationZ(yaw) * Self.rotationX(pitch) * Self.scale(pj.scale * 1.15)
                opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(pj.tint, 1), params: SIMD4(1.55, 0, 0, 0)), false))
            }
            if let orbGPU {
                let halo = Self.translation(SIMD3(curXY.x, curXY.y, curZ)) * Self.scale(pj.scale * 1.25)
                transDraws.append((orbGPU, VoxelCombatDrawUniforms(model: halo, normalMatrix: halo, tint: SIMD4(pj.tint, 0.36), params: SIMD4(1.35, 0, 0, 0))))
            }
            if let sparkGPU {
                for step in 1...5 {
                    let st = max(0, pj.progress - Float(step) * 0.055)
                    let tXY = wpFrom + (wpTo - wpFrom) * st
                    let tZ = 1.6 + sin(st * Float.pi) * pj.arcWorldZ
                    let fadeS = max(0.18, 1.0 - Float(step) * 0.16)
                    let sc = pj.scale * (0.68 - Float(step) * 0.09)
                    let sm = Self.translation(SIMD3(tXY.x, tXY.y, tZ)) * Self.rotationZ(yaw + Float(step) * 0.7) * Self.scale(max(0.08, sc))
                    opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(pj.tint, fadeS), params: SIMD4(1.35 * fadeS, 0, 0, 0)), false))
                }
            }
        }

        // 3D Voxel Combat Effects (dual shock rings, slash arcs, cast circles, shield ripples, breath cones, dust puffs & sparks!)
        for fx in snap.effects {
            let wp = AutoChessCombatProjection.screenToWorld(fx.screenPos, z: 0)
            let k = max(0, min(1, fx.progress))
            let fade = max(0, 1.0 - k)
            switch fx.style {
            case .shockRing:
                if let gpu = meshLibrary["fxShockRing"] {
                    let scOuter = fx.scale * (0.34 + k * 1.10)
                    let m1 = Self.translation(SIMD3(wp.x, wp.y, 0.14 + k * 0.25)) * Self.scale3(scOuter, scOuter * 0.85, 0.28)
                    transDraws.append((gpu, VoxelCombatDrawUniforms(model: m1, normalMatrix: m1, tint: SIMD4(fx.tint, fade * 0.94), params: SIMD4(1.38, 0, 0, 0))))
                    let scInner = fx.scale * (0.20 + k * 0.66)
                    let m2 = Self.translation(SIMD3(wp.x, wp.y, 0.22 + k * 0.35)) * Self.scale3(scInner, scInner * 0.85, 0.24)
                    transDraws.append((gpu, VoxelCombatDrawUniforms(model: m2, normalMatrix: m2, tint: SIMD4(1.0, 0.96, 0.84, fade * 0.80), params: SIMD4(1.5, 0, 0, 0))))
                }
            case .pillar:
                if let gpu = meshLibrary["fxPillar"] {
                    let sc = fx.scale * (0.42 - k * 0.12)
                    let h = fx.scale * (0.48 + sin(k * Float.pi) * 0.34)
                    let m = Self.translation(SIMD3(wp.x, wp.y, 0.05)) * Self.rotationZ(time * 2.5) * Self.scale3(sc, sc, h)
                    transDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.84), params: SIMD4(1.4, 0, 0, 0))))
                }
            case .burstSparks:
                if let sparkGPU {
                    for si in 0..<10 {
                        let ang = Float(si) * (Float.pi * 2.0 / 10.0) + fx.scale
                        let dist = 1.0 + k * 4.6 * fx.scale
                        let zOff = fx.worldZ + 0.9 + sin(k * Float.pi) * 2.4 + Float(si % 2) * 0.55
                        let sm = Self.translation(SIMD3(wp.x + cos(ang) * dist, wp.y + sin(ang) * dist * 0.7, zOff)) * Self.rotationZ(ang + k * 5.0) * Self.scale(max(0.08, 0.24 * fade * fx.scale))
                        opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(fx.tint, 1), params: SIMD4(1.45, 0, 0, 0)), false))
                    }
                }
            case .barrierRing:
                if let gpu = meshLibrary["fxBarrierRing"] {
                    let m = Self.translation(SIMD3(wp.x, wp.y, fx.worldZ)) * Self.rotationZ(time * 1.45 + fx.scale) * Self.scale(fx.scale * 0.26)
                    transDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, 0.82), params: SIMD4(1.2, 0, 0, 0))))
                }
            case .slashArc:
                if let gpu = meshLibrary["fxSlashArc"] {
                    let sweep = fx.yaw + (k - 0.35) * 1.35
                    let sc = fx.scale * (0.48 + k * 0.50)
                    let m = Self.translation(SIMD3(wp.x, wp.y, fx.worldZ + 1.4))
                        * Self.rotationZ(sweep)
                        * Self.rotationX(0.32)
                        * Self.rotationY(-0.22)
                        * Self.scale(sc)
                    transDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.96), params: SIMD4(1.55, 0, 0, 0))))
                }
                if let sparkGPU {
                    for si in 0..<5 {
                        let ang = fx.yaw + Float(si - 2) * 0.32 + (k - 0.3) * 0.8
                        let r = 1.6 + k * 3.8 * fx.scale
                        let sm = Self.translation(SIMD3(wp.x + cos(ang) * r, wp.y + sin(ang) * r * 0.72, fx.worldZ + 1.5 + Float(si % 2) * 0.55))
                            * Self.rotationZ(ang) * Self.scale(max(0.08, 0.24 * fade * fx.scale))
                        opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(fx.tint, 1), params: SIMD4(1.55, 0, 0, 0)), false))
                    }
                }
            case .castCircle:
                if let gpu = meshLibrary["fxShockRing"] {
                    let sc = fx.scale * (0.38 + sin(k * Float.pi) * 0.14)
                    let m = Self.translation(SIMD3(wp.x, wp.y, 0.12)) * Self.rotationZ(time * 3.8) * Self.scale3(sc, sc * 0.92, 0.22)
                    transDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.92), params: SIMD4(1.45, 0, 0, 0))))
                }
                if let sparkGPU {
                    for si in 0..<4 {
                        let ang = time * 5.0 + Float(si) * (Float.pi * 0.5)
                        let r = 1.8 * fx.scale
                        let zOff = 0.5 + k * 4.0 + Float(si % 2) * 0.5
                        let sm = Self.translation(SIMD3(wp.x + cos(ang) * r, wp.y + sin(ang) * r * 0.8, zOff)) * Self.rotationZ(ang) * Self.scale(max(0.08, 0.20 * fade * fx.scale))
                        opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(fx.tint, 1), params: SIMD4(1.55, 0, 0, 0)), false))
                    }
                }
            case .shieldRipple:
                if let gpu = meshLibrary["fxShockRing"] {
                    let sc = fx.scale * (0.28 + k * 0.55)
                    let m = Self.translation(SIMD3(wp.x, wp.y, fx.worldZ + 1.8))
                        * Self.rotationZ(fx.yaw)
                        * Self.rotationX(1.18)
                        * Self.scale3(sc, sc, 0.25)
                    transDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.96), params: SIMD4(1.6, 0, 0, 0))))
                }
                if let sparkGPU {
                    for si in 0..<6 {
                        let spread = Float(si - 2) * 0.34
                        let ang = fx.yaw + spread
                        let dist = 0.6 + k * 4.0 * fx.scale
                        let zOff = fx.worldZ + 1.8 + sin(k * Float.pi + Float(si)) * 1.4
                        let sm = Self.translation(SIMD3(wp.x + cos(ang) * dist, wp.y + sin(ang) * dist * 0.72, zOff))
                            * Self.rotationZ(ang) * Self.scale(max(0.08, 0.22 * fade * fx.scale))
                        opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(0.68, 0.96, 1.0, 1), params: SIMD4(1.6, 0, 0, 0)), false))
                    }
                }
            case .breathCone:
                let wpTo = fx.secondaryPos.map { AutoChessCombatProjection.screenToWorld($0, z: 0) }
                    ?? SIMD2(wp.x + cos(fx.yaw) * 16.0, wp.y + sin(fx.yaw) * 10.0)
                let dirVec = wpTo - wp
                let dirLen = max(0.001, simd_length(dirVec))
                let fwd = dirVec / dirLen
                let side = SIMD2(-fwd.y, fwd.x)
                for si in 0..<12 {
                    let frac = Float(si) / 11.0
                    let travel = min(1.0, k * 1.15 - frac * 0.28)
                    guard travel > 0 else { continue }
                    let fan = (Float((si % 3) - 1) * 1.6 + sin(Float(si) * 2.1 + time * 6.0) * 0.6) * travel
                    let pos = wp + fwd * (travel * min(18.0, dirLen * 0.95)) + side * fan
                    let zOff = fx.worldZ + 1.8 + travel * 0.8 + sin(frac * 3.14) * 1.0
                    let sc = (0.20 + travel * 0.28) * fx.scale * (1.0 - travel * 0.30)
                    let m = Self.translation(SIMD3(pos.x, pos.y, zOff)) * Self.rotationZ(time * 3.0 + Float(si)) * Self.scale(max(0.09, sc))
                    if si % 2 == 0, let orbGPU {
                        transDraws.append((orbGPU, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, (1.0 - travel * 0.60) * 0.88), params: SIMD4(1.5, 0, 0, 0))))
                    } else if let sparkGPU {
                        opaqueDraws.append((sparkGPU, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, 1), params: SIMD4(1.45, 0, 0, 0)), false))
                    }
                }
            case .dustPuff:
                if let orbGPU {
                    for si in 0..<4 {
                        let ang = Float(si) * 1.55 + fx.yaw
                        let dist = 0.3 + k * 1.6 * fx.scale
                        let zOff = 0.35 + k * 1.3 + Float(si % 2) * 0.25
                        let sm = Self.translation(SIMD3(wp.x + cos(ang) * dist, wp.y + sin(ang) * dist * 0.7, zOff)) * Self.scale(max(0.07, (0.18 + k * 0.12) * fade * fx.scale))
                        transDraws.append((orbGPU, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(0.86, 0.80, 0.68, fade * 0.55), params: SIMD4(0.25, 0, 0, 0))))
                    }
                }
            }
        }

        // 1. Directional Shadow Pass
        let shPass = MTLRenderPassDescriptor()
        shPass.depthAttachment.texture = shadowMap
        shPass.depthAttachment.loadAction = .clear
        shPass.depthAttachment.storeAction = .store
        shPass.depthAttachment.clearDepth = 1.0
        if let shEnc = command.makeRenderCommandEncoder(descriptor: shPass) {
            shEnc.setRenderPipelineState(shadowPipeline)
            shEnc.setDepthStencilState(depthStateWrite)
            shEnc.setCullMode(.back)
            shEnc.setFrontFacing(.counterClockwise)
            shEnc.setVertexBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
            for (gpu, var u, castShadow) in opaqueDraws where castShadow {
                guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&u, length: MemoryLayout<VoxelCombatDrawUniforms>.stride, index: 2)
                shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
            }
            shEnc.endEncoding()
        }

        // 2. Main 3D Pass -> MeadowPostProcess
        let depthTex = try ensureMainDepth(width: width, height: height)
        let worldTarget = try postProcess.worldTarget(width: width, height: height)
        let mainPass = MTLRenderPassDescriptor()
        mainPass.colorAttachments[0].texture = worldTarget
        mainPass.colorAttachments[0].loadAction = .dontCare
        mainPass.colorAttachments[0].storeAction = .store
        mainPass.depthAttachment.texture = depthTex
        mainPass.depthAttachment.loadAction = .clear
        mainPass.depthAttachment.storeAction = .dontCare
        mainPass.depthAttachment.clearDepth = 1.0

        guard let enc = command.makeRenderCommandEncoder(descriptor: mainPass) else {
            throw ShadowLabError.setup("无法创建 3D 战斗主通道")
        }

        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthStateNone)
        enc.setCullMode(.none)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        if let tBuf, tCount > 0, let maskTex {
            enc.setRenderPipelineState(terrainPipeline)
            enc.setDepthStencilState(depthStateWrite)
            enc.setCullMode(.none)
            enc.setVertexBuffer(tBuf, offset: 0, index: 0)
            enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&tUniforms, length: MemoryLayout<VoxelCombatTerrainUniforms>.stride, index: 2)
            enc.setFragmentTexture(shadowMap, index: 0)
            enc.setFragmentTexture(maskTex, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: tCount)
        }

        if env.hasBrook || env == .meadowBlossomShrine, let wBuf, wCount > 0, let maskTex {
            enc.setRenderPipelineState(waterPipeline)
            enc.setDepthStencilState(depthStateReadOnly)
            enc.setCullMode(.none)
            enc.setVertexBuffer(wBuf, offset: 0, index: 0)
            enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&tUniforms, length: MemoryLayout<VoxelCombatTerrainUniforms>.stride, index: 2)
            enc.setFragmentTexture(shadowMap, index: 0)
            enc.setFragmentTexture(maskTex, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: wCount)
        }

        enc.setRenderPipelineState(opaquePipeline)
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelCombatFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)

        for (gpu, var u, _) in opaqueDraws {
            guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelCombatDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelCombatDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
        }

        // Translucent pass: Sky waterfalls + spherical Boss energy shields (.back cull prevents inner-wall doubling!)
        enc.setRenderPipelineState(translucentPipeline)
        enc.setDepthStencilState(depthStateReadOnly)
        enc.setCullMode(.back)
        for p in props {
            guard let gpu = meshLibrary[p.meshKey], let buf = gpu.translucentBuffer, gpu.translucentCount > 0 else { continue }
            var u = VoxelCombatDrawUniforms(model: p.model, normalMatrix: p.model, tint: SIMD4(1, 1, 1, 1), params: SIMD4(p.emissiveBoost, 1, 0, 0))
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelCombatDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelCombatDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.translucentCount)
        }
        for (gpu, var u) in transDraws {
            guard let buf = gpu.translucentBuffer, gpu.translucentCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelCombatDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelCombatDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.translucentCount)
        }
        enc.endEncoding()

        let vp = MeadowViewport(size: CGSize(width: width, height: height), center: CGPoint(x: 640, y: 360), scale: 1.0)
        try postProcess.encode(command: command, target: finalPass, camera: vp, time: TimeInterval(time))
    }

    func renderOffscreenSnapshot(width: Int = 1280, height: Int = 720, time: Float = 1.6) throws -> UIImage {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc), let command = queue.makeCommandBuffer() else {
            throw ShadowLabError.setup("无法分配 3D 战斗离屏审图纹理")
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        try encodeFrame(command: command, finalPass: pass, width: width, height: height, time: time, useSmoothing: false)
        command.commit()
        command.waitUntilCompleted()
        if let err = command.error { throw err }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else {
            throw ShadowLabError.setup("3D 战斗离屏 PNG 生成失败")
        }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Dual-Window Safe Combat Controller, Host & Mirror

@MainActor final class AutoChessCombatStageController: UIViewController {
    private var renderer: AutoChessVoxelCombatRenderer?
    private var mtkView: MTKView?
    private var isStagePaused = false

    override func loadView() {
        view = UIView(frame: CGRect(origin: .zero, size: CGSize(width: 1280, height: 720)))
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false

        guard let device = MTLCreateSystemDefaultDevice(),
              let r = try? AutoChessVoxelCombatRenderer(device: device) else { return }
        let mtk = MTKView(frame: view.bounds, device: device)
        mtk.colorPixelFormat = .bgra8Unorm
        mtk.depthStencilPixelFormat = .invalid
        mtk.preferredFramesPerSecond = 60
        mtk.framebufferOnly = false
        mtk.delegate = r
        mtk.isPaused = isStagePaused
        mtk.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(mtk)
        self.renderer = r
        self.mtkView = mtk
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let canvas = CGSize(width: 1280, height: 720)
        if let mtk = mtkView {
            mtk.frame = view.bounds
            mtk.contentScaleFactor = 1
            if mtk.drawableSize != canvas { mtk.drawableSize = canvas }
        }
    }

    func updateScene(_ snapshot: VoxelCombatSceneSnapshot) {
        loadViewIfNeeded()
        renderer?.updateScene(snapshot)
    }

    func setPaused(_ paused: Bool) {
        isStagePaused = paused
        renderer?.setPaused(paused)
        mtkView?.isPaused = paused
    }

    func reset() {
        setPaused(true)
    }

    static func renderOffscreenSnapshot(snapshot: VoxelCombatSceneSnapshot, time: Float = 1.6) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice(),
              let r = try? AutoChessVoxelCombatRenderer(device: device) else { return nil }
        r.updateScene(snapshot)
        return try? r.renderOffscreenSnapshot(width: 1280, height: 720, time: time)
    }
}

struct AutoChessMetalCombatHost: UIViewControllerRepresentable {
    let controller: AutoChessCombatStageController
    let snapshot: VoxelCombatSceneSnapshot

    func makeUIViewController(context: Context) -> AutoChessMetalCombatContainer {
        AutoChessMetalCombatContainer()
    }

    func updateUIViewController(_ container: AutoChessMetalCombatContainer, context: Context) {
        controller.updateScene(snapshot)
        controller.setPaused(false)
        container.install(controller)
    }
}

final class AutoChessMetalCombatContainer: UIViewController {
    private weak var installed: AutoChessCombatStageController?

    override func loadView() {
        view = UIView(frame: CGRect(origin: .zero, size: CGSize(width: 1280, height: 720)))
        view.backgroundColor = .clear
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
    }

    func install(_ child: AutoChessCombatStageController) {
        guard installed !== child || child.parent !== self else { return }
        if let old = installed, old.parent === self {
            old.willMove(toParent: nil)
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
        installed = child
        if child.parent != nil {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(child.view)
        child.didMove(toParent: self)
    }
}

struct AutoChessMetalCombatMirror: UIViewRepresentable {
    let controller: AutoChessCombatStageController

    func makeUIView(context: Context) -> AutoChessMetalCombatMirrorView {
        let v = AutoChessMetalCombatMirrorView()
        v.sourceController = controller
        return v
    }

    func updateUIView(_ view: AutoChessMetalCombatMirrorView, context: Context) {
        view.sourceController = controller
    }

    static func dismantleUIView(_ view: AutoChessMetalCombatMirrorView, coordinator: ()) {
        view.stop()
    }
}

final class AutoChessMetalCombatMirrorView: UIView {
    weak var sourceController: AutoChessCombatStageController?
    private var link: CADisplayLink?
    private var current: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop(); return }
        guard link == nil else { return }
        let dl = CADisplayLink(target: AutoChessCombatMirrorTarget(self), selector: #selector(AutoChessCombatMirrorTarget.tick))
        #if targetEnvironment(macCatalyst)
        dl.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 20, preferred: 20)
        #else
        dl.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        #endif
        dl.add(to: .main, forMode: .common)
        link = dl
    }

    func stop() {
        link?.invalidate()
        link = nil
        current?.removeFromSuperview()
        current = nil
    }

    fileprivate func tick() {
        guard let source = sourceController?.view, source.window != nil else { return }
        guard let snap = source.snapshotView(afterScreenUpdates: false) else { return }
        snap.frame = bounds
        snap.isUserInteractionEnabled = false
        addSubview(snap)
        current?.removeFromSuperview()
        current = snap
    }
}

private final class AutoChessCombatMirrorTarget: NSObject {
    weak var view: AutoChessMetalCombatMirrorView?
    init(_ view: AutoChessMetalCombatMirrorView) { self.view = view }
    @objc func tick() { view?.tick() }
}
