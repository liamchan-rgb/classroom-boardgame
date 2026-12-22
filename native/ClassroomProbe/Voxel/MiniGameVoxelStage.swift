import SwiftUI
import MetalKit
import UIKit
import simd
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Mini-Game 3D Voxel Presets & Actors

enum MiniGameVoxelPreset: Equatable {
    case bossSanctum
    case campDefense
    case festivalRace(finishX: Int)
    case memoryGarden
    case arenaTournament
    case trialTower(TrialTowerBiome)
    case brawlColosseum

    var signature: String {
        switch self {
        case .bossSanctum: return "boss"
        case .campDefense: return "camp"
        case .festivalRace(let fx): return "race:\(fx)"
        case .memoryGarden: return "memory"
        case .arenaTournament: return "arena"
        case .trialTower(let b): return "tower:\(b.rawValue)"
        case .brawlColosseum: return "brawl"
        }
    }
}

struct MiniGameVoxelHero: Equatable {
    let id: String
    let style: VoxelHeroStyle
    let screenPos: CGPoint
    var facing: Float = 1.0
    var hopOffset: Float = 0.0
    var scale: Float = 0.28
    var flashWhite: Float = 0.0
    var tint: SIMD4<Float> = SIMD4(1, 1, 1, 1)
    var tiltAngle: Float = 0.0
    var alive: Bool = true
    var moveIntensity: Float = 0.0
    var actionProgress: Float = 0.0   // 0..1 atk/cast, <0 hurt, (1.22..1.48] victory, >1.5 KO
    var animPhase: Float = 0.0
    var hasCrown: Bool = false
    var ringColor: SIMD4<Float>? = nil
    var targetScreenPos: CGPoint? = nil
    var yawAngle: Float? = nil
}

struct MiniGameVoxelMonster: Equatable {
    let id: String
    let species: String
    let screenPos: CGPoint
    var facing: Float = -1.0
    var hopOffset: Float = 0.0
    var scale: Float = 0.30
    var squashX: Float = 1.0
    var squashY: Float = 1.0
    var flashWhite: Float = 0.0
    var tint: SIMD4<Float> = SIMD4(1, 1, 1, 1)
    var dead: Bool = false
    var isBoss: Bool = false
    var shieldActive: Bool = false
    var shieldTint: SIMD4<Float> = SIMD4(0.32, 0.88, 1.0, 0.86)
    var shieldFlash: Float = 0.0
    var shieldScale: Float = 0.42
    var moveIntensity: Float = 0.0
    var actionProgress: Float = 0.0   // 0..1 atk/cast, <0 hurt, >1.5 collapse
    var animPhase: Float = 0.0
    var auraKind: Int = 0             // 1=giant, 2=power, 3=haste
    var targetScreenPos: CGPoint? = nil
    var yawAngle: Float? = nil
}

struct MiniGameVoxelFX: Equatable {
    enum Style: Equatable {
        case slashArc(dir: Float)
        case shockRing
        case pillar
        case burstSparks
        case barrierWall
        case breathCone(dir: Float)
        case vineErupt
        case ringOutBeam(angle: Float)
        case dangerZone(fillProgress: Float)
    }
    let id: String
    let style: Style
    let screenPos: CGPoint
    var worldZ: Float = 0.8
    var progress: Float = 0.0
    var tint: SIMD3<Float> = SIMD3(1, 0.88, 0.36)
    var scale: Float = 1.0
}

struct MiniGameVoxelBrawlItem: Equatable {
    let id: String
    let kind: String // power | shield | heal | giant | haste | bomb
    let screenPos: CGPoint
    var popScale: Float = 1.0
    var bobOffset: Float = 0.0
    var tint: SIMD3<Float> = SIMD3(1, 0.84, 0.32)
}

struct MiniGameVoxelMeteor: Equatable {
    let id: String
    let targetScreenPos: CGPoint
    var fallProgress: Float = 0.0
}

struct MiniGameVoxelLootOrb: Equatable {
    let id: String
    let screenPos: CGPoint
    var worldZ: Float = 0.8
    var scale: Float = 1.0
    var tint: SIMD3<Float> = SIMD3(1, 0.82, 0.28)
    var settled: Bool = false
}

struct MiniGameVoxelSnapshot: Equatable {
    let preset: MiniGameVoxelPreset
    var heroes: [MiniGameVoxelHero] = []
    var monsters: [MiniGameVoxelMonster] = []
    var projectiles: [VoxelCombatProjectileActor] = []
    var effects: [MiniGameVoxelFX] = []
    var craters: [VoxelCombatCraterActor] = []
    var flyingMobs: [VoxelCombatFlyingMobActor] = []
    var brawlItems: [MiniGameVoxelBrawlItem] = []
    var brawlMeteors: [MiniGameVoxelMeteor] = []
    var lootOrbs: [MiniGameVoxelLootOrb] = []
    var campActiveStep: Int = 0
    var campWarnFlash: Float = 0.0
    var brawlRing: Float = 1.0
    var brawlFloatZ: Float = 0.0
    var cameraShake: CGPoint = .zero
}

// MARK: - Uniform & Geometry Structs (Exact Match with VoxelShaders.metal)

private struct MiniVoxelFrameUniforms {
    var viewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var sunDirTime: SIMD4<Float>
    var cameraPos: SIMD4<Float>
    var skyTop: SIMD4<Float>      // rgb = zenith sky, w = fogStart
    var skyHorizon: SIMD4<Float>  // rgb = horizon/fog color, w = lightingMoodCode
    var options: SIMD4<Float>
}

private struct MiniVoxelDrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>
    var animParams: SIMD4<Float> = .zero
}

private struct MiniVoxelTerrainVertex {
    var position: SIMD4<Float>
    var normalExtra: SIMD4<Float>
    var uvExtra: SIMD4<Float>
}

private struct MiniVoxelTerrainUniforms {
    var biomeParams: SIMD4<Float>
    var bossPoints: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
}

private struct MiniVoxelGPUMesh {
    let opaqueBuffer: MTLBuffer?
    let opaqueCount: Int
    let translucentBuffer: MTLBuffer?
    let translucentCount: Int
}

private struct MiniVoxelProp {
    let meshKey: String
    let model: simd_float4x4
    let isCloud: Bool
    let cloudPhase: Float
    let emissiveBoost: Float
    let castsShadow: Bool
    var animMode: Float = 0
    var animPhase: Float = 0
    var tint: SIMD4<Float> = SIMD4(1, 1, 1, 1)
}

private struct MiniVoxelBrazier {
    let worldPos: SIMD3<Float>
    let flameColor: SIMD3<Float>
    let scale: Float
}

private struct MiniVoxelParticle {
    enum Kind { case petal, snow, ember, star }
    let kind: Kind
    let basePos: SIMD3<Float>
    let speed: Float
    let phase: Float
    let tint: SIMD4<Float>
    let size: Float
}

private struct MiniVoxelCreature {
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

// MARK: - Pure-Metal Mini-Game 3D Voxel Renderer

final class MiniGameVoxelRenderer: NSObject, MTKViewDelegate {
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

    private var meshLibrary: [String: MiniVoxelGPUMesh] = [:]
    private var heroMeshCache: [VoxelHeroStyle: MiniVoxelGPUMesh] = [:]
    private var monsterMeshCache: [String: MiniVoxelGPUMesh] = [:]
    private var bossMeshCache: [String: MiniVoxelGPUMesh] = [:]
    private var cachedCustomRev: Int = -1

    private let stateLock = NSLock()
    private var builtSig: String = ""
    private var snapshot: MiniGameVoxelSnapshot?
    private var paused = false
    private var startTime = CACurrentMediaTime()

    private var terrainBuffer: MTLBuffer?
    private var terrainVertexCount = 0
    private var waterBuffer: MTLBuffer?
    private var waterVertexCount = 0
    private var maskTexture: MTLTexture?
    private var hasTerrain = false
    private var hasWater = false
    private var isSkyScene = false
    private var isFinalRingStyle = false
    private var groundStyle: Float = 0.0
    private var activePreset: MiniGameVoxelPreset = .campDefense
    private var smoothedYaws: [String: Float] = [:]
    private var lastDrawTime = CACurrentMediaTime()
    private var biomeBias = SIMD4<Float>(0, 0, 0, 0)
    private var terrainTint = SIMD4<Float>(0, 0, 0, 0)
    private var skyTop = SIMD3<Float>(0.30, 0.60, 0.88)
    private var skyHorizon = SIMD3<Float>(0.84, 0.90, 0.80)
    private var lightingMood: Float = 1.0
    private var fogDensity: Float = 0.0038

    private var props: [MiniVoxelProp] = []
    private var braziers: [MiniVoxelBrazier] = []
    private var particles: [MiniVoxelParticle] = []
    private var creatures: [MiniVoxelCreature] = []
    private var steppingStoneWorlds: [SIMD2<Float>] = []

    init(device: MTLDevice) throws {
        self.device = device
        guard let q = device.makeCommandQueue(),
              let lib = device.makeDefaultLibrary() else {
            throw ShadowLabError.setup("无法创建 Mini-Game 3D Metal 管线")
        }
        self.queue = q
        self.postProcess = try MeadowPostProcess(device: device, library: lib)

        func makePipe(_ v: String, _ f: String?, blend: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v)
            d.fragmentFunction = f.flatMap { lib.makeFunction(name: $0) }
            if f != nil { d.colorAttachments[0].pixelFormat = .bgra8Unorm }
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

        skyPipeline = try makePipe("voxelSkyVertex", "voxelSkyFragment")
        shadowPipeline = try makePipe("voxelShadowVertex", nil)
        terrainPipeline = try makePipe("voxelTerrainVertex", "voxelTerrainFragment")
        waterPipeline = try makePipe("voxelTerrainVertex", "voxelWaterFragment", blend: true)
        opaquePipeline = try makePipe("voxelMainVertex", "voxelMainFragment")
        translucentPipeline = try makePipe("voxelMainVertex", "voxelMainFragment", blend: true)

        let dW = MTLDepthStencilDescriptor()
        dW.depthCompareFunction = .lessEqual
        dW.isDepthWriteEnabled = true
        let dR = MTLDepthStencilDescriptor()
        dR.depthCompareFunction = .lessEqual
        dR.isDepthWriteEnabled = false
        let dN = MTLDepthStencilDescriptor()
        dN.depthCompareFunction = .always
        dN.isDepthWriteEnabled = false
        guard let sw = device.makeDepthStencilState(descriptor: dW),
              let sr = device.makeDepthStencilState(descriptor: dR),
              let sn = device.makeDepthStencilState(descriptor: dN) else {
            throw ShadowLabError.setup("无法创建 Mini-Game 深度状态")
        }
        depthStateWrite = sw
        depthStateReadOnly = sr
        depthStateNone = sn

        let shDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: shadowSize, height: shadowSize, mipmapped: false)
        shDesc.storageMode = .private
        shDesc.usage = [.renderTarget, .shaderRead]
        guard let sMap = device.makeTexture(descriptor: shDesc) else {
            throw ShadowLabError.setup("无法创建 Mini-Game 阴影贴图")
        }
        shadowMap = sMap

        super.init()
        preloadMeshes()
    }

    private func makeGPU(_ data: VoxelMeshData) -> MiniVoxelGPUMesh {
        let opBuf: MTLBuffer? = data.opaqueVertices.isEmpty ? nil : data.opaqueVertices.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = data.translucentVertices.isEmpty ? nil : data.translucentVertices.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
        }
        return MiniVoxelGPUMesh(opaqueBuffer: opBuf, opaqueCount: data.opaqueVertices.count,
                                translucentBuffer: trBuf, translucentCount: data.translucentVertices.count)
    }

    private func preloadMeshes() {
        for kind in [VoxelTreeKind.ancientOak, .oak, .birch, .autumnMaple, .blossom, .alpinePine, .cypress, .skyGold, .skySakura] {
            meshLibrary["tree:\(kind)"] = makeGPU(VoxelSculptedLibrary.buildTree(kind: kind))
        }
        for flora in [VoxelFloraKind.floweringShrub, .autumnShrub, .berryBush, .fernCluster, .wildflowerBed, .cattailReeds, .riverBoulders] {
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
        meshLibrary["raceFinishArch"] = makeGPU(VoxelSculptedLibrary.buildRaceFinishArch())
        meshLibrary["arenaDais"] = makeGPU(VoxelSculptedLibrary.buildTournamentArenaDais())
        meshLibrary["brawlIsland"] = makeGPU(VoxelSculptedLibrary.buildBrawlColosseumIsland())
        meshLibrary["brawlMeteor"] = makeGPU(VoxelSculptedLibrary.buildBrawlFlamingMeteor())
        for itemK in ["power", "shield", "heal", "giant", "haste", "bomb"] {
            meshLibrary["item:\(itemK)"] = makeGPU(VoxelSculptedLibrary.buildBrawlPowerItem(kind: itemK))
        }
        meshLibrary["islandBase"] = makeGPU(VoxelSculptedLibrary.buildFloatingIslandBase())
        meshLibrary["skyWaterfall"] = makeGPU(VoxelSculptedLibrary.buildSkyWaterfallRibbon())
        meshLibrary["skyCrystal"] = makeGPU(VoxelSculptedLibrary.buildSkyCrystalCluster())
        meshLibrary["cloud"] = makeGPU(VoxelSculptedLibrary.buildCloudCluster())
        meshLibrary["lantern"] = makeGPU(VoxelSculptedLibrary.buildLanternPost(cyan: false))
        meshLibrary["lanternCyan"] = makeGPU(VoxelSculptedLibrary.buildLanternPost(cyan: true))
        meshLibrary["pillarMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerPillar(isSky: false))
        meshLibrary["pillarSky"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerPillar(isSky: true))
        meshLibrary["parapetMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatParapetWall(isSky: false, finalBoss: false))
        meshLibrary["parapetSky"] = makeGPU(VoxelSculptedLibrary.buildCombatParapetWall(isSky: true, finalBoss: false))
        meshLibrary["parapetFinal"] = makeGPU(VoxelSculptedLibrary.buildCombatParapetWall(isSky: false, finalBoss: true))
        meshLibrary["archMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatRuinedArch(isSky: false, finalBoss: false))
        meshLibrary["archSky"] = makeGPU(VoxelSculptedLibrary.buildCombatRuinedArch(isSky: true, finalBoss: false))
        meshLibrary["archFinal"] = makeGPU(VoxelSculptedLibrary.buildCombatRuinedArch(isSky: false, finalBoss: true))
        meshLibrary["bannerRed"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0xD44237, isSky: false))
        meshLibrary["bannerBlue"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0x3271C9, isSky: false))
        meshLibrary["bannerGold"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0xE6A922, isSky: false))
        meshLibrary["bannerViolet"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0x7A42D9, isSky: true))
        meshLibrary["bannerCrimson"] = makeGPU(VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0xB82E42, isSky: false))
        meshLibrary["weaponRack"] = makeGPU(VoxelSculptedLibrary.buildCombatWeaponRack())
        meshLibrary["campfire"] = makeGPU(VoxelSculptedLibrary.buildCombatCampfire())
        meshLibrary["brazier"] = makeGPU(VoxelSculptedLibrary.buildCombatBrazier())
        meshLibrary["crate"] = makeGPU(VoxelSculptedLibrary.buildCombatCrate())
        meshLibrary["crateOpen"] = makeGPU(VoxelSculptedLibrary.buildCombatCrateOpen())
        meshLibrary["impactCrater"] = makeGPU(VoxelSculptedLibrary.buildCombatImpactCrater())
        meshLibrary["crown"] = makeGPU(VoxelSculptedLibrary.buildIconCrown())
        meshLibrary["shieldShell"] = makeGPU(VoxelSculptedLibrary.buildCombatShieldShell())
        meshLibrary["shieldRing"] = makeGPU(VoxelSculptedLibrary.buildCombatShieldRing())
        // 3D VFX
        meshLibrary["fxBolt"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXBolt())
        meshLibrary["fxOrb"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXOrb())
        meshLibrary["fxSpark"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXSparkCube())
        meshLibrary["fxShockRing"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXShockRing())
        meshLibrary["fxPillar"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXPillar())
        meshLibrary["fxSlashArc"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXSlashArc())
        meshLibrary["fxShieldWall"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXShieldWall())
        meshLibrary["fxVineErupt"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXVineErupt())
        // Ambient wildlife
        meshLibrary["birdMeadow"] = makeGPU(VoxelSculptedLibrary.buildAmbientBird(isSky: false))
        meshLibrary["birdSky"] = makeGPU(VoxelSculptedLibrary.buildAmbientBird(isSky: true))
        meshLibrary["butterflyGold"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0xFFD94A))
        meshLibrary["butterflyPink"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0xFF9AC2))
        meshLibrary["butterflyBlue"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0x6FD6FF))
        meshLibrary["bunny"] = makeGPU(VoxelSculptedLibrary.buildAmbientBunny())
    }

    // MARK: - Math Helpers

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

    private func heroGPU(_ style: VoxelHeroStyle) -> MiniVoxelGPUMesh {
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

    private func monsterGPU(_ species: String, isBoss: Bool) -> MiniVoxelGPUMesh {
        syncCustomAppearanceRevision()
        stateLock.lock()
        if isBoss, let hit = bossMeshCache[species] { stateLock.unlock(); return hit }
        if !isBoss, let hit = monsterMeshCache[species] { stateLock.unlock(); return hit }
        stateLock.unlock()
        let data: VoxelMeshData = (isBoss ? VoxelCustomAppearanceStore.shared.bossOverride?.mesh : nil)
            ?? (isBoss ? VoxelSculptedLibrary.buildSculptedBoss(species: species) : VoxelSculptedLibrary.buildSculptedMonster(species: species))
        let gpu = makeGPU(data)
        stateLock.lock()
        if isBoss { bossMeshCache[species] = gpu } else { monsterMeshCache[species] = gpu }
        stateLock.unlock()
        return gpu
    }

    func setPaused(_ paused: Bool) { self.paused = paused }

    func updateScene(_ next: MiniGameVoxelSnapshot) {
        let sig = next.preset.signature
        stateLock.lock()
        let needBuild = builtSig != sig
        snapshot = next
        if needBuild { builtSig = sig }
        stateLock.unlock()
        if needBuild {
            rebuildPreset(next.preset)
        }
    }

    // MARK: - Bespoke Preset World Builder (All 7 Mini-Games + 10 Trial Tower Biomes)

    private func rebuildPreset(_ preset: MiniGameVoxelPreset) {
        props.removeAll()
        braziers.removeAll()
        particles.removeAll()
        creatures.removeAll()
        steppingStoneWorlds.removeAll()
        hasTerrain = true
        hasWater = false
        isSkyScene = false
        isFinalRingStyle = false
        groundStyle = 0.0
        activePreset = preset
        smoothedYaws.removeAll()
        biomeBias = SIMD4(0, 0, 0, 0)
        terrainTint = SIMD4(0, 0, 0, 0)
        lightingMood = 1.0
        fogDensity = 0.0038
        skyTop = SIMD3(0.30, 0.60, 0.88)
        skyHorizon = SIMD3(0.84, 0.90, 0.80)

        func addProp(_ key: String, _ pos: SIMD3<Float>, yaw: Float = 0, s: Float = 1.0, emissive: Float = 0.25, shadow: Bool = true, cloud: Bool = false, animMode: Float = 0, animPhase: Float = 0, tint: SIMD4<Float> = SIMD4(1, 1, 1, 1)) {
            let m = Self.translation(pos) * Self.rotationZ(yaw) * Self.scale(s)
            props.append(MiniVoxelProp(meshKey: key, model: m, isCloud: cloud, cloudPhase: animPhase, emissiveBoost: emissive, castsShadow: shadow, animMode: animMode, animPhase: animPhase, tint: tint))
        }
        func addBrazier(screenX: CGFloat, screenY: CGFloat, flame: SIMD3<Float>, scale: Float = 0.34) {
            let wp = AutoChessCombatProjection.screenToWorld(CGPoint(x: screenX, y: screenY), z: 0)
            let p = SIMD3<Float>(wp.x, wp.y, 0)
            addProp("brazier", p, s: scale, emissive: 0.72, shadow: true)
            braziers.append(MiniVoxelBrazier(worldPos: p, flameColor: flame, scale: scale))
        }
        func seedParticles(_ kind: MiniVoxelParticle.Kind, count: Int, tint: SIMD4<Float>, size: Float = 0.16) {
            for i in 0..<count {
                let s = Float(i) * 1.618 + 0.37
                let x = sin(s * 5.3) * 34.0
                let y = -12.0 + (cos(s * 3.7) * 0.5 + 0.5) * 34.0
                let z = 1.5 + Float(i % 9) * 1.65
                particles.append(MiniVoxelParticle(kind: kind, basePos: SIMD3(x, y, z), speed: 0.7 + Float(i % 5) * 0.25, phase: s * 3.0, tint: tint, size: size))
            }
        }

        switch preset {
        case .bossSanctum:
            lightingMood = 2.0 // Moonlit twilight sanctum
            skyTop = SIMD3(0.08, 0.11, 0.26)
            skyHorizon = SIMD3(0.24, 0.28, 0.46)
            fogDensity = 0.0046
            isFinalRingStyle = true
            biomeBias = SIMD4(0.05, 0.0, 0.85, 2.0)
            terrainTint = SIMD4(0.24, 0.25, 0.33, 0.48)
            addProp("bossSanctum", SIMD3(12, 22, 0), yaw: -0.22, s: 0.72, emissive: 0.65)
            addProp("archFinal", SIMD3(-4, 15.5, 0), yaw: 0.12, s: 0.52, emissive: 0.35)
            addProp("parapetFinal", SIMD3(-17, 13.5, 0), yaw: 0.24, s: 0.42, emissive: 0.25)
            addProp("parapetFinal", SIMD3(22, 13.5, 0), yaw: -0.26, s: 0.42, emissive: 0.25)
            addProp("bannerViolet", SIMD3(-14, 12.2, 0), s: 0.44, emissive: 0.28, animMode: 9, animPhase: 0.4)
            addProp("bannerCrimson", SIMD3(19, 12.2, 0), s: 0.44, emissive: 0.28, animMode: 9, animPhase: 1.7)
            for (tx, ty) in [(-28, 18), (-22, 22), (28, 20), (32, 14)] as [(Float, Float)] {
                addProp("tree:cypress", SIMD3(tx, ty, 0), yaw: tx * 0.1, s: 0.46)
            }
            addBrazier(screenX: 708, screenY: 484, flame: SIMD3(1.0, 0.56, 0.18), scale: 0.36)
            addBrazier(screenX: 1172, screenY: 500, flame: SIMD3(0.84, 0.46, 1.0), scale: 0.36)
            seedParticles(.ember, count: 22, tint: SIMD4(0.86, 0.56, 1.0, 1.0), size: 0.16)
            creatures.append(MiniVoxelCreature(motion: .glowDrift, meshKey: "fireflyCyan", anchor: SIMD3(0, 6, 4.0), radiusX: 18, radiusY: 6, bobAmp: 1.1, speed: 0.42, phase: 0.2, scale: 0.22, emissive: 1.3))

        case .campDefense:
            lightingMood = 1.0
            skyTop = SIMD3(0.28, 0.62, 0.90)
            skyHorizon = SIMD3(0.86, 0.92, 0.82)
            biomeBias = SIMD4(0.08, 0.08, 0.0, 0.0)
            hasWater = false
            // Fortified timber palisade wall + camp tent + watchtower + campfire on left
            addProp("campPalisade", SIMD3(-22.5, 11.5, 0), yaw: 0.35, s: 0.58)
            addProp("watchtower", SIMD3(-27.0, 16.5, 0), yaw: 0.48, s: 0.56, emissive: 0.42)
            addProp("campTent", SIMD3(-17.5, 13.5, 0), yaw: 0.52, s: 0.42)
            addProp("campfire", SIMD3(-16.5, 4.5, 0), s: 0.38, emissive: 0.95)
            addProp("weaponRack", SIMD3(-20.2, 6.2, 0), yaw: 0.6, s: 0.36)
            addProp("bannerRed", SIMD3(-12.2, 10.6, 0), s: 0.42, animMode: 9, animPhase: 0.6)
            // 6 carved 3D stepping stones along the packed-earth road (exact HUD alignment!)
            for step in 1...6 {
                let cx = CGFloat(420 + (step - 1) * 132 + 66)
                let wp = AutoChessCombatProjection.screenToWorld(CGPoint(x: cx, y: 532), z: 0)
                steppingStoneWorlds.append(wp)
            }
            for (tx, ty, k) in [(-4, 17.5, "ancientOak"), (8, 19.5, "oak"), (19, 17.0, "birch"), (27, 14.5, "alpinePine"), (31, 9.0, "oak")] as [(Float, Float, String)] {
                addProp("tree:\(k)", SIMD3(tx, ty, 0), yaw: tx * 0.2, s: 0.46)
            }
            for (fx, fy, k) in [(-9, 14, "floweringShrub"), (2, 14.5, "wildflowerBed"), (14, 13.5, "berryBush"), (23, 12.5, "fernCluster")] as [(Float, Float, String)] {
                addProp("flora:\(k)", SIMD3(fx, fy, 0), s: 0.36)
            }
            seedParticles(.petal, count: 16, tint: SIMD4(1.0, 0.94, 0.80, 1.0), size: 0.14)
            creatures.append(MiniVoxelCreature(motion: .soar, meshKey: "birdMeadow", anchor: SIMD3(4, 14, 11.5), radiusX: 16, radiusY: 5, bobAmp: 0.8, speed: 0.52, phase: 0.1, scale: 0.20, emissive: 0.15))
            creatures.append(MiniVoxelCreature(motion: .hop, meshKey: "bunny", anchor: SIMD3(6, 12, 0), radiusX: 3.5, radiusY: 1.5, bobAmp: 0.45, speed: 0.65, phase: 1.2, scale: 0.22, emissive: 0.12))

        case .festivalRace(let finishX):
            lightingMood = 1.0
            skyTop = SIMD3(0.24, 0.60, 0.92)
            skyHorizon = SIMD3(0.86, 0.94, 0.84)
            biomeBias = SIMD4(0.06, 0.32, 0.0, 0.0)
            // Sculpted wooden festival finish arch aligned above the finish column (fully inside frame!)
            let archWP = AutoChessCombatProjection.screenToWorld(CGPoint(x: CGFloat(min(1100, finishX)), y: 295), z: 0)
            addProp("raceFinishArch", SIMD3(archWP.x, archWP.y + 1.5, 0), s: 0.48, emissive: 0.34)
            addProp("bannerRed", SIMD3(-22, 13.5, 0), s: 0.44, animMode: 9, animPhase: 0.2)
            addProp("bannerBlue", SIMD3(-8, 15.0, 0), s: 0.44, animMode: 9, animPhase: 1.4)
            addProp("bannerGold", SIMD3(6, 15.0, 0), s: 0.44, animMode: 9, animPhase: 2.3)
            addProp("bannerRed", SIMD3(28, 13.5, 0), s: 0.44, animMode: 9, animPhase: 0.9)
            for (tx, ty, k) in [(-29, 17, "blossom"), (-18, 21, "ancientOak"), (-2, 22, "oak"), (14, 21, "blossom"), (28, 18, "birch")] as [(Float, Float, String)] {
                addProp("tree:\(k)", SIMD3(tx, ty, 0), yaw: tx * 0.15, s: 0.48)
            }
            seedParticles(.petal, count: 22, tint: SIMD4(1.0, 0.84, 0.90, 1.0), size: 0.15)
            creatures.append(MiniVoxelCreature(motion: .flutter, meshKey: "butterflyGold", anchor: SIMD3(-10, 12, 4.2), radiusX: 8, radiusY: 3, bobAmp: 0.9, speed: 0.95, phase: 0.4, scale: 0.20, emissive: 0.45))
            creatures.append(MiniVoxelCreature(motion: .flutter, meshKey: "butterflyPink", anchor: SIMD3(10, 12, 4.5), radiusX: 9, radiusY: 3, bobAmp: 0.8, speed: 0.85, phase: 2.1, scale: 0.20, emissive: 0.45))

        case .memoryGarden:
            lightingMood = 5.0 // Warm golden afternoon library garden
            skyTop = SIMD3(0.28, 0.48, 0.78)
            skyHorizon = SIMD3(0.96, 0.84, 0.66)
            biomeBias = SIMD4(0.18, 0.62, 0.0, 0.0)
            terrainTint = SIMD4(0.36, 0.30, 0.24, 0.22)
            addProp("shrine", SIMD3(-25, 16, 0), yaw: 0.42, s: 0.50, emissive: 0.45)
            addProp("crateOpen", SIMD3(23, 14, 0), yaw: -0.45, s: 0.46, emissive: 0.85)
            addProp("lantern", SIMD3(-22, 6, 0), s: 0.38, emissive: 1.05)
            addProp("lantern", SIMD3(24, 6, 0), s: 0.38, emissive: 1.05)
            addProp("tree:blossom", SIMD3(-28, 12, 0), s: 0.50)
            addProp("tree:blossom", SIMD3(29, 12, 0), s: 0.50)
            addProp("tree:autumnMaple", SIMD3(14, 21, 0), s: 0.46)
            addProp("tree:ancientOak", SIMD3(-12, 21, 0), s: 0.48)
            seedParticles(.petal, count: 18, tint: SIMD4(1.0, 0.88, 0.74, 1.0), size: 0.14)
            creatures.append(MiniVoxelCreature(motion: .glowDrift, meshKey: "fireflyWarm", anchor: SIMD3(0, 8, 5.2), radiusX: 20, radiusY: 5, bobAmp: 0.8, speed: 0.36, phase: 0.5, scale: 0.20, emissive: 1.25))

        case .arenaTournament:
            isSkyScene = true
            lightingMood = 1.0
            skyTop = SIMD3(0.18, 0.48, 0.86)
            skyHorizon = SIMD3(0.84, 0.92, 0.99)
            fogDensity = 0.0028
            // Grand circular white-marble & gold PvP tournament dais replacing 2D MiniGameArenaRing!
            let daisWP = AutoChessCombatProjection.screenToWorld(CGPoint(x: 640, y: 492), z: 0)
            addProp("arenaDais", SIMD3(daisWP.x, daisWP.y, -0.25), s: 0.68, emissive: 0.42, shadow: true)
            addProp("archSky", SIMD3(0, 14.8, 0), s: 0.56, emissive: 0.40)
            addProp("pillarSky", SIMD3(-16.5, 11.5, 0), s: 0.58)
            addProp("pillarSky", SIMD3(16.5, 11.5, 0), s: 0.58)
            addProp("skyCrystal", SIMD3(-22, 13.5, 0), s: 0.42, emissive: 0.85)
            addProp("skyCrystal", SIMD3(22, 13.5, 0), s: 0.42, emissive: 0.85)
            addProp("bannerRed", SIMD3(-13.5, 11.5, 0), s: 0.44, animMode: 9, animPhase: 0.3)
            addProp("bannerBlue", SIMD3(13.5, 11.5, 0), s: 0.44, animMode: 9, animPhase: 1.6)
            addProp("bannerGold", SIMD3(-21, 9.0, 0), s: 0.42, animMode: 9, animPhase: 2.2)
            addProp("bannerGold", SIMD3(21, 9.0, 0), s: 0.42, animMode: 9, animPhase: 0.9)
            addProp("islandBase", SIMD3(0, -1, -5.8), s: 1.15, shadow: false)
            addProp("cloud", SIMD3(-32, 16, -2.5), s: 1.1, shadow: false, cloud: true, animPhase: 0.2)
            addProp("cloud", SIMD3(34, 18, -3.2), s: 1.2, shadow: false, cloud: true, animPhase: 2.4)
            creatures.append(MiniVoxelCreature(motion: .soar, meshKey: "birdSky", anchor: SIMD3(0, 12, 11.8), radiusX: 18, radiusY: 5, bobAmp: 0.9, speed: 0.46, phase: 0.7, scale: 0.20, emissive: 0.18))
            seedParticles(.petal, count: 16, tint: SIMD4(1.0, 0.94, 0.68, 1.0), size: 0.14)

        case .trialTower(let biome):
            rebuildTrialTowerBiome(biome, addProp: addProp, addBrazier: addBrazier, seedParticles: seedParticles)

        case .brawlColosseum:
            hasTerrain = false
            lightingMood = 3.0 // Dramatic volcanic chasm uplight
            skyTop = SIMD3(0.14, 0.08, 0.14)
            skyHorizon = SIMD3(0.62, 0.24, 0.12)
            fogDensity = 0.0052
            // Flanking obsidian cliffs holding real lit 3D braziers seated cleanly on top!
            addProp("cliffMeadow", SIMD3(-28, 12, -5.8), yaw: 0.4, s: 0.72, shadow: false)
            addProp("cliffMeadow", SIMD3(28, 12, -5.8), yaw: -0.4, s: 0.72, shadow: false)
            addProp("brazier", SIMD3(-25.5, 11.2, 0.2), s: 0.40, emissive: 0.85, shadow: false)
            braziers.append(MiniVoxelBrazier(worldPos: SIMD3(-25.5, 11.2, 0.2), flameColor: SIMD3(1.0, 0.56, 0.16), scale: 0.40))
            addProp("brazier", SIMD3(25.5, 11.2, 0.2), s: 0.40, emissive: 0.85, shadow: false)
            braziers.append(MiniVoxelBrazier(worldPos: SIMD3(25.5, 11.2, 0.2), flameColor: SIMD3(1.0, 0.56, 0.16), scale: 0.40))
            addProp("cloud", SIMD3(-28, 20, -10.5), s: 1.4, shadow: false, cloud: true, animPhase: 0.1, tint: SIMD4(0.68, 0.34, 0.24, 1))
            addProp("cloud", SIMD3(26, 22, -12.0), s: 1.6, shadow: false, cloud: true, animPhase: 1.9, tint: SIMD4(0.62, 0.28, 0.22, 1))
            seedParticles(.ember, count: 28, tint: SIMD4(1.0, 0.58, 0.20, 1.0), size: 0.18)
        }

        if hasTerrain {
            buildArenaTerrainAndMask()
        }
    }

    private func rebuildTrialTowerBiome(
        _ biome: TrialTowerBiome,
        addProp: (String, SIMD3<Float>, Float, Float, Float, Bool, Bool, Float, Float, SIMD4<Float>) -> Void,
        addBrazier: (CGFloat, CGFloat, SIMD3<Float>, Float) -> Void,
        seedParticles: (MiniVoxelParticle.Kind, Int, SIMD4<Float>, Float) -> Void
    ) {
        let p = addProp
        func place(_ key: String, _ pos: SIMD3<Float>, yaw: Float = 0, s: Float = 0.46, em: Float = 0.28, sh: Bool = true, cloud: Bool = false, anim: Float = 0, phase: Float = 0) {
            p(key, pos, yaw, s, em, sh, cloud, anim, phase, SIMD4(1, 1, 1, 1))
        }
        switch biome {
        case .sunlitMeadow:
            lightingMood = 1.0; skyTop = SIMD3(0.28, 0.62, 0.90); skyHorizon = SIMD3(0.86, 0.92, 0.80)
            biomeBias = SIMD4(0.05, 0.10, 0, 0)
            place("woodBridge", SIMD3(0, 15.5, 0), s: 0.56); place("tree:ancientOak", SIMD3(-22, 17, 0), s: 0.48); place("tree:oak", SIMD3(22, 17, 0), s: 0.46)
            seedParticles(.petal, 16, SIMD4(1, 0.95, 0.82, 1), 0.14)
        case .woodlandTrail:
            lightingMood = 1.0; skyTop = SIMD3(0.26, 0.56, 0.86); skyHorizon = SIMD3(0.88, 0.88, 0.82)
            biomeBias = SIMD4(0.08, 0.72, 0, 0)
            place("waystone", SIMD3(0, 16.5, 0), s: 0.52, em: 0.65); place("tree:blossom", SIMD3(-20, 16, 0), s: 0.48); place("tree:birch", SIMD3(21, 16, 0), s: 0.46)
            seedParticles(.petal, 20, SIMD4(1, 0.80, 0.88, 1), 0.15)
        case .deepWoods:
            lightingMood = 7.0; skyTop = SIMD3(0.05, 0.18, 0.16); skyHorizon = SIMD3(0.14, 0.36, 0.32)
            terrainTint = SIMD4(0.16, 0.34, 0.28, 0.45)
            place("archMeadow", SIMD3(4, 15.5, 0), s: 0.52); place("tree:cypress", SIMD3(-22, 16, 0), s: 0.52); place("tree:alpinePine", SIMD3(24, 16, 0), s: 0.52)
            seedParticles(.ember, 18, SIMD4(0.56, 1.0, 0.76, 1), 0.15)
        case .sunlitArena:
            isSkyScene = true; lightingMood = 1.0; skyTop = SIMD3(0.20, 0.52, 0.88); skyHorizon = SIMD3(0.82, 0.92, 0.99)
            place("arenaDais", SIMD3(0, 0, -0.35), s: 0.66); place("archSky", SIMD3(0, 15, 0), s: 0.54); place("islandBase", SIMD3(0, -1, -5.6), s: 1.15, sh: false)
            place("cloud", SIMD3(-30, 16, -2.5), s: 1.1, sh: false, cloud: true, phase: 0.3)
            seedParticles(.petal, 14, SIMD4(1, 0.94, 0.72, 1), 0.14)
        case .duskArena:
            lightingMood = 5.0; skyTop = SIMD3(0.36, 0.22, 0.38); skyHorizon = SIMD3(0.95, 0.56, 0.28)
            biomeBias = SIMD4(0.86, 0.02, 0, 1.0)
            place("watchtower", SIMD3(-18, 16, 0), yaw: 0.35, s: 0.54); place("watchtower", SIMD3(20, 16, 0), yaw: -0.35, s: 0.54)
            place("tree:autumnMaple", SIMD3(-26, 14, 0), s: 0.48); place("bannerRed", SIMD3(-8, 13.5, 0), s: 0.44, anim: 9, phase: 0.5)
            seedParticles(.petal, 18, SIMD4(1, 0.68, 0.28, 1), 0.15)
        case .moonlitRuins:
            lightingMood = 2.0; skyTop = SIMD3(0.08, 0.11, 0.26); skyHorizon = SIMD3(0.24, 0.28, 0.46)
            isFinalRingStyle = true; terrainTint = SIMD4(0.24, 0.25, 0.34, 0.42)
            place("archFinal", SIMD3(0, 15.5, 0), s: 0.54); place("bossSanctum", SIMD3(14, 21, 0), yaw: -0.2, s: 0.62, em: 0.55)
            addBrazier(688, 484, SIMD3(0.76, 0.56, 1.0), 0.34); addBrazier(1180, 500, SIMD3(0.76, 0.56, 1.0), 0.34)
            seedParticles(.star, 20, SIMD4(0.82, 0.78, 1.0, 1), 0.15)
        case .emeraldAbyss:
            lightingMood = 7.0; skyTop = SIMD3(0.04, 0.20, 0.16); skyHorizon = SIMD3(0.16, 0.44, 0.36)
            isFinalRingStyle = true; terrainTint = SIMD4(0.14, 0.36, 0.28, 0.52)
            place("shrine", SIMD3(12, 18, 0), s: 0.60, em: 0.55); place("archMeadow", SIMD3(-6, 15, 0), s: 0.52)
            addBrazier(688, 484, SIMD3(0.32, 1.0, 0.72), 0.34); addBrazier(1180, 500, SIMD3(0.32, 1.0, 0.72), 0.34)
            seedParticles(.ember, 22, SIMD4(0.42, 1.0, 0.76, 1), 0.16)
        case .emberSanctum:
            lightingMood = 3.0; skyTop = SIMD3(0.24, 0.08, 0.08); skyHorizon = SIMD3(0.76, 0.28, 0.12)
            isFinalRingStyle = true; biomeBias = SIMD4(0.2, 0, 0.35, 2.0); terrainTint = SIMD4(0.28, 0.14, 0.12, 0.58)
            place("bossSanctum", SIMD3(12, 21, 0), yaw: -0.2, s: 0.70, em: 0.85); place("parapetFinal", SIMD3(-16, 13.5, 0), s: 0.42)
            addBrazier(688, 484, SIMD3(1.0, 0.48, 0.12), 0.38); addBrazier(1180, 500, SIMD3(1.0, 0.48, 0.12), 0.38)
            seedParticles(.ember, 30, SIMD4(1.0, 0.56, 0.18, 1), 0.18)
        case .frostSanctum:
            isSkyScene = true; lightingMood = 4.0; skyTop = SIMD3(0.16, 0.34, 0.62); skyHorizon = SIMD3(0.76, 0.88, 0.98)
            terrainTint = SIMD4(0.56, 0.70, 0.86, 0.56)
            place("skyBastion", SIMD3(12, 21, 0), yaw: -0.2, s: 0.64, em: 0.65); place("skyCrystal", SIMD3(-18, 14, 0), s: 0.52, em: 0.95)
            place("skyCrystal", SIMD3(22, 14, 0), s: 0.48, em: 0.95); place("islandBase", SIMD3(0, -1, -5.6), s: 1.15, sh: false)
            addBrazier(688, 484, SIMD3(0.45, 0.92, 1.0), 0.34); addBrazier(1180, 500, SIMD3(0.45, 0.92, 1.0), 0.34)
            seedParticles(.snow, 38, SIMD4(0.92, 0.98, 1.0, 1), 0.16)
        case .astralSanctum:
            lightingMood = 6.0; skyTop = SIMD3(0.08, 0.04, 0.24); skyHorizon = SIMD3(0.32, 0.16, 0.56)
            isFinalRingStyle = true; terrainTint = SIMD4(0.22, 0.16, 0.38, 0.60)
            place("skyBossSanctum", SIMD3(12, 21, 0), yaw: -0.2, s: 0.68, em: 0.90); place("bannerViolet", SIMD3(-12, 12.5, 0), s: 0.44, anim: 9, phase: 0.8)
            addBrazier(688, 484, SIMD3(0.88, 0.48, 1.0), 0.36); addBrazier(1180, 500, SIMD3(1.0, 0.84, 0.42), 0.36)
            seedParticles(.star, 32, SIMD4(0.92, 0.82, 1.0, 1), 0.18)
        }
    }

    private func buildArenaTerrainAndMask() {
        let minX: Float = -52, maxX: Float = 52
        let minY: Float = -24, maxY: Float = 42
        let spanX = maxX - minX, spanY = maxY - minY
        let maskW = 256, maskH = 192
        var maskBytes = [UInt8](repeating: 0, count: maskW * maskH * 4)

        for my in 0..<maskH {
            let v = Float(my) / Float(maskH - 1)
            let wy = minY + v * spanY
            for mx in 0..<maskW {
                let u = Float(mx) / Float(maskW - 1)
                let wx = minX + u * spanX
                var roadCov: Float = 0
                var plazaCov: Float = 0
                var islandA: Float = 1.0

                switch activePreset {
                case .campDefense:
                    // Open woodland clearing + wide horizontal dirt road across stepping stones (NO oval!)
                    groundStyle = 0.0
                    let hRoad = Self.smoothstep(7.2, 4.4, abs(wy + 2.0))
                    roadCov = hRoad * 0.90

                case .festivalRace:
                    // Sunlit meadow + straight horizontal festival racetrack lanes (NO oval!)
                    groundStyle = 0.0
                    let track = Self.smoothstep(9.2, 6.2, abs(wy + 1.5))
                    roadCov = track * 0.90

                case .memoryGarden:
                    // Rectilinear sunlit stone garden courtyard
                    groundStyle = 1.0
                    let rect = max(abs(wx) / 24.0, abs(wy + 1.5) / 9.5)
                    plazaCov = Self.smoothstep(1.06, 0.84, rect)
                    roadCov = Self.smoothstep(4.2, 2.0, abs(wx)) * Self.smoothstep(5.0, 9.0, wy) * Self.smoothstep(24.0, 18.0, wy) * 0.85

                case .bossSanctum:
                    // Rectilinear dark obsidian sanctum causeway + magma fissures
                    groundStyle = 2.0
                    let rect = max(abs(wx) / 25.5, abs(wy + 1.2) / 10.2)
                    plazaCov = Self.smoothstep(1.05, 0.84, rect)
                    roadCov = Self.smoothstep(4.8, 2.4, abs(wx)) * Self.smoothstep(5.0, 9.0, wy) * Self.smoothstep(25.0, 19.0, wy) * 0.90

                case .arenaTournament:
                    // Classic circular PvP tournament dais (intentionally circular!)
                    groundStyle = 3.0
                    let dArena = hypot(wx / 28.0, (wy + 2.0) / 12.2)
                    plazaCov = Self.smoothstep(1.05, 0.78, dArena)
                    roadCov = Self.smoothstep(4.2, 2.0, abs(wx)) * Self.smoothstep(-2.0, 2.0, wy) * Self.smoothstep(28.0, 22.0, wy) * 0.82
                    islandA = Self.smoothstep(1.05, 0.84, hypot(wx / 32.5, (wy + 0.5) / 16.5))

                case .trialTower(let biome):
                    switch biome {
                    case .sunlitArena:
                        groundStyle = 3.0
                        let dArena = hypot(wx / 28.0, (wy + 2.0) / 12.2)
                        plazaCov = Self.smoothstep(1.05, 0.78, dArena)
                        islandA = Self.smoothstep(1.05, 0.84, hypot(wx / 32.5, (wy + 0.5) / 16.5))
                    case .frostSanctum:
                        groundStyle = 1.0
                        let rect = max(abs(wx) / 25.0, abs(wy + 1.2) / 10.2)
                        plazaCov = Self.smoothstep(1.05, 0.84, rect)
                        roadCov = Self.smoothstep(4.6, 2.2, abs(wx)) * Self.smoothstep(5.0, 9.0, wy) * Self.smoothstep(24.0, 18.0, wy) * 0.88
                        islandA = Self.smoothstep(1.06, 0.86, max(abs(wx) / 31.0, abs(wy + 0.5) / 15.2))
                    case .moonlitRuins, .emeraldAbyss, .emberSanctum, .astralSanctum:
                        groundStyle = 2.0
                        let rect = max(abs(wx) / 25.5, abs(wy + 1.2) / 10.2)
                        plazaCov = Self.smoothstep(1.05, 0.84, rect)
                        roadCov = Self.smoothstep(4.8, 2.4, abs(wx)) * Self.smoothstep(5.0, 9.0, wy) * Self.smoothstep(25.0, 19.0, wy) * 0.90
                    case .sunlitMeadow, .woodlandTrail, .deepWoods, .duskArena:
                        groundStyle = 0.0
                        let curveY = -2.0 + sin(wx * 0.075 + 0.4) * 2.3
                        roadCov = Self.smoothstep(6.2, 3.4, abs(wy - curveY)) * 0.88
                    }

                case .brawlColosseum:
                    groundStyle = 3.0
                }

                let i = (my * maskW + mx) * 4
                maskBytes[i + 0] = UInt8(min(255, max(0, roadCov * 255)))
                maskBytes[i + 1] = UInt8(min(255, max(0, plazaCov * 255)))
                maskBytes[i + 2] = 0
                maskBytes[i + 3] = UInt8(min(255, max(0, islandA * 255)))
            }
        }
        let mDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: maskW, height: maskH, mipmapped: false)
        mDesc.usage = [.shaderRead]
        if let tex = device.makeTexture(descriptor: mDesc) {
            maskBytes.withUnsafeBytes { raw in
                tex.replace(region: MTLRegionMake2D(0, 0, maskW, maskH), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: maskW * 4)
            }
            maskTexture = tex
        }

        let gx = 44, gy = 30
        var verts: [MiniVoxelTerrainVertex] = []
        verts.reserveCapacity(gx * gy * 6)
        func pt(_ ix: Int, _ iy: Int) -> MiniVoxelTerrainVertex {
            let u = Float(ix) / Float(gx)
            let v = Float(iy) / Float(gy)
            let wx = minX + u * spanX
            let wy = minY + v * spanY
            let z: Float = isSkyScene ? 0.0 : (max(0, wy - 20.0) * 0.14)
            return MiniVoxelTerrainVertex(position: SIMD4(wx, wy, z, 0), normalExtra: SIMD4(0, 0, 1, 0), uvExtra: SIMD4(u, v, wx, wy))
        }
        for iy in 0..<gy {
            for ix in 0..<gx {
                let a = pt(ix, iy), b = pt(ix + 1, iy), c = pt(ix + 1, iy + 1), d = pt(ix, iy + 1)
                verts.append(contentsOf: [a, b, c, a, c, d])
            }
        }
        terrainVertexCount = verts.count
        terrainBuffer = verts.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared) }
    }

    private func ensureMainDepth(width: Int, height: Int) throws -> MTLTexture {
        if let tex = mainDepthTexture, tex.width == width && tex.height == height { return tex }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget]
        d.storageMode = .private
        guard let tex = device.makeTexture(descriptor: d) else {
            throw ShadowLabError.setup("无法创建 Mini-Game 主深度缓冲")
        }
        mainDepthTexture = tex
        return tex
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        if paused { return }
        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let cmd = queue.makeCommandBuffer() else { return }
        let w = Int(view.drawableSize.width)
        let h = Int(view.drawableSize.height)
        guard w > 0, h > 0 else { return }
        let now = CACurrentMediaTime()
        let frameDt = Float(max(0.004, min(0.05, now - lastDrawTime)))
        lastDrawTime = now
        let elapsed = Float(now - startTime)
        do {
            try encodeFrame(command: cmd, finalPass: pass, width: w, height: h, time: elapsed, dt: frameDt, useSmoothing: true)
            cmd.present(drawable)
            cmd.commit()
        } catch {
            // Keep UI alive if a transient frame fails
        }
    }

    // MARK: - Main Frame Encoding

    func encodeFrame(command: MTLCommandBuffer, finalPass: MTLRenderPassDescriptor, width: Int, height: Int, time: Float, dt: Float = 1.0 / 30.0, useSmoothing: Bool = true) throws {
        stateLock.lock()
        guard let snap = snapshot else { stateLock.unlock(); return }
        stateLock.unlock()

        // Apply real 3D camera trauma shake directly to viewProj!
        let shakeOffsetX = Float(snap.cameraShake.x / 60.0)
        let shakeOffsetZ = Float(-snap.cameraShake.y / 60.0)
        let shakeMat = Self.translation(SIMD3(shakeOffsetX, 0, shakeOffsetZ))
        let viewProj = AutoChessCombatProjection.viewProj * shakeMat

        let sunDir = simd_normalize(SIMD3<Float>(-0.52, -0.45, 1.15))
        let lightView = ShadowLabMath.lookAt(eye: sunDir * 72.0, target: AutoChessCombatProjection.target, up: SIMD3(0, 0, 1))
        let lightProj = ShadowLabMath.orthographic(halfWidth: 46.0, halfHeight: 36.0, near: 1.0, far: 165.0)

        var frameU = MiniVoxelFrameUniforms(
            viewProj: viewProj,
            lightViewProj: lightProj * lightView,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(AutoChessCombatProjection.eye, fogDensity),
            skyTop: SIMD4(skyTop, 68.0),
            skyHorizon: SIMD4(skyHorizon, lightingMood),
            options: SIMD4(1.0, 1.0 / Float(shadowSize), 0.92, 0.72)
        )

        var opaqueDraws: [(MiniVoxelGPUMesh, MiniVoxelDrawUniforms, Bool)] = []
        var transDraws: [(MiniVoxelGPUMesh, MiniVoxelDrawUniforms)] = []

        // Static preset props
        for p in props {
            guard let gpu = meshLibrary[p.meshKey] else { continue }
            var m = p.model
            if p.isCloud { m = Self.translation(SIMD3(sin(time * 0.35 + p.cloudPhase) * 1.8, 0, cos(time * 0.28 + p.cloudPhase) * 0.3)) * m }
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(
                model: m, normalMatrix: m, tint: p.tint,
                params: SIMD4(p.emissiveBoost, 1, 0, p.animPhase),
                animParams: SIMD4(p.animMode, 0, 0, 0)
            ), p.castsShadow))
        }

        // Monster Brawl 3D Floating Colosseum Island (scales smoothly with live `brawlRing`!)
        if case .brawlColosseum = snap.preset, let islandGPU = meshLibrary["brawlIsland"] {
            let r = max(0.32, snap.brawlRing)
            let im = Self.translation(SIMD3(0, -1.6, snap.brawlFloatZ - 0.15)) * Self.scale3(r * 1.38, r * 0.94, 0.72)
            opaqueDraws.append((islandGPU, MiniVoxelDrawUniforms(model: im, normalMatrix: im, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.32, 0, 0, 0)), true))
            if r < 0.995, let spGPU = meshLibrary["fxSpark"] {
                // Crumbling glowing rubble chunks around shrinking edge
                for i in 0..<12 {
                    let seed = Float(i) * 2.13
                    let cycle = (time * (0.85 + Float(i % 3) * 0.2) + seed).truncatingRemainder(dividingBy: 1.0)
                    let ang = seed * 3.1 + floor(time * 0.85 + seed) * 1.4
                    let x = cos(ang) * r * 28.0
                    let y = -1.6 + sin(ang) * r * 19.0
                    let z = snap.brawlFloatZ - cycle * cycle * 12.0
                    let cm = Self.translation(SIMD3(x, y, z)) * Self.rotationZ(time * 4.0 + seed) * Self.rotationX(cycle * 5.0) * Self.scale(0.38 * (1.0 - cycle * 0.4))
                    let col: SIMD4<Float> = cycle < 0.35 ? SIMD4(1.0, 0.56, 0.16, 1) : SIMD4(0.55, 0.42, 0.34, 1)
                    opaqueDraws.append((spGPU, MiniVoxelDrawUniforms(model: cm, normalMatrix: cm, tint: col, params: SIMD4(0.95, 0, 0, 0)), false))
                }
            }
        }

        // Camp Defense 6 Carved 3D Stepping Stones (glow golden when active, pulse red when breached!)
        if let plinthGPU = meshLibrary["campPlinth"] {
            for (idx, wp) in steppingStoneWorlds.enumerated() {
                let step = idx + 1
                let active = step == snap.campActiveStep
                let danger = step <= 2
                let pm = Self.translation(SIMD3(wp.x, wp.y, 0.0)) * Self.scale(0.34)
                let tint: SIMD4<Float> = snap.campWarnFlash > 0.05 && danger
                    ? SIMD4(1.0, 0.45, 0.42, 1.0)
                    : (active ? SIMD4(1.15, 1.06, 0.72, 1.0) : (danger ? SIMD4(1.0, 0.82, 0.78, 1.0) : SIMD4(1, 1, 1, 1)))
                opaqueDraws.append((plinthGPU, MiniVoxelDrawUniforms(model: pm, normalMatrix: pm, tint: tint, params: SIMD4(active ? 0.92 : 0.25, 0, 0, 0)), true))
            }
        }

        // Live 3D Brazier Flames (aligned directly above each 3D brazier!)
        if let sparkGPU = meshLibrary["fxSpark"] {
            for (bi, br) in braziers.enumerated() {
                for f in 0..<5 {
                    let seed = Float(bi * 7 + f) * 1.9
                    let age = (time * (1.8 + Float(f % 3) * 0.4) + seed).truncatingRemainder(dividingBy: 1.0)
                    let fx = br.worldPos.x + sin(age * 9.0 + seed) * 0.45
                    let fy = br.worldPos.y + cos(age * 7.0 + seed) * 0.35
                    let fz = br.worldPos.z + br.scale * 11.0 + age * 2.9
                    let sc = (1.0 - age * 0.75) * br.scale * 1.25
                    let fm = Self.translation(SIMD3(fx, fy, fz)) * Self.rotationZ(time * 4.5 + seed) * Self.scale(sc)
                    let col: SIMD3<Float> = age < 0.35 ? SIMD3(1.0, 0.96, 0.76) : br.flameColor
                    opaqueDraws.append((sparkGPU, MiniVoxelDrawUniforms(model: fm, normalMatrix: fm, tint: SIMD4(col, 1.0 - age * 0.6), params: SIMD4(1.55, 0, 0, 0)), false))
                }
            }
            // Ambient 3D floating petals / snowflakes / embers / stardust
            for pt in particles {
                let x: Float, y: Float, z: Float
                switch pt.kind {
                case .snow:
                    let cycle = (time * pt.speed * 2.6 + pt.phase).truncatingRemainder(dividingBy: 18.0)
                    x = pt.basePos.x + sin(time * 0.9 + pt.phase) * 2.4
                    y = pt.basePos.y
                    z = 17.5 - cycle
                case .ember:
                    let cycle = (time * pt.speed * 2.8 + pt.phase).truncatingRemainder(dividingBy: 16.0)
                    x = pt.basePos.x + sin(time * 1.2 + pt.phase) * 1.8
                    y = pt.basePos.y
                    z = 0.5 + cycle
                case .petal:
                    let cycle = (time * pt.speed * 3.4 + pt.phase).truncatingRemainder(dividingBy: 56.0)
                    x = -28.0 + cycle
                    y = pt.basePos.y + sin(time * 1.5 + pt.phase) * 2.0
                    z = pt.basePos.z + sin(time * 2.2 + pt.phase) * 0.8
                case .star:
                    x = pt.basePos.x + sin(time * 0.6 + pt.phase) * 1.4
                    y = pt.basePos.y
                    z = pt.basePos.z + cos(time * 1.1 + pt.phase) * 0.9
                }
                let pm = Self.translation(SIMD3(x, y, z)) * Self.rotationZ(time * 2.0 + pt.phase) * Self.scale(pt.size)
                opaqueDraws.append((sparkGPU, MiniVoxelDrawUniforms(model: pm, normalMatrix: pm, tint: pt.tint, params: SIMD4(1.35, 0, 0, 0)), false))
            }
        }

        // Ambient 3D Wildlife
        for c in creatures {
            guard let gpu = meshLibrary[c.meshKey] else { continue }
            let ang = time * c.speed + c.phase
            let x = c.anchor.x + cos(ang) * c.radiusX
            let y = c.anchor.y + sin(ang) * c.radiusY
            let z: Float = c.motion == .hop ? c.anchor.z + abs(sin(time * 5.2 + c.phase)) * c.bobAmp : c.anchor.z + sin(ang * 2.5) * c.bobAmp
            let animP: SIMD4<Float> = c.motion == .soar ? SIMD4(1, 7.2, 0, 1.4) : (c.motion == .flutter ? SIMD4(1, 15.5, 0, 0.55) : (c.motion == .hop ? SIMD4(5, 5.2, 0, 1.0) : .zero))
            let yaw = atan2(cos(ang) * c.radiusY, -sin(ang) * c.radiusX) - Float.pi * 0.5
            let m = Self.translation(SIMD3(x, y, z)) * Self.rotationZ(yaw) * Self.scale(c.scale)
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(c.emissive, 1, 0, c.phase), animParams: animP), c.motion == .hop))
        }

        // Helper for exact 360° world-space yaw toward a target with optional shortest-angle live smoothing
        func resolveYaw(id: String, from: SIMD2<Float>, targetPt: CGPoint?, explicitYaw: Float?, facing: Float, isPosYFront: Bool) -> Float {
            let fallback: Float = isPosYFront ? (facing >= 0 ? -1.57 : 1.57) : (facing >= 0 ? 1.35 : -1.35)
            let desired: Float
            if let explicitYaw {
                desired = explicitYaw
            } else if let targetPt {
                let to = AutoChessCombatProjection.screenToWorld(targetPt, z: 0)
                let dx = to.x - from.x
                let dy = to.y - from.y
                if hypot(dx, dy) > 0.25 {
                    desired = isPosYFront ? atan2(-dx, dy) : atan2(dx, -dy)
                } else {
                    desired = fallback
                }
            } else {
                desired = fallback
            }
            guard useSmoothing else { return desired }
            if let prev = smoothedYaws[id] {
                let delta = atan2(sin(desired - prev), cos(desired - prev))
                let next = prev + delta * (1.0 - exp(-dt * 13.5))
                smoothedYaws[id] = next
                return next
            }
            smoothedYaws[id] = desired
            return desired
        }
        var seenYawIDs = Set<String>()
        let isRaceOrGarden: Bool = {
            if case .festivalRace = snap.preset { return true }
            if case .memoryGarden = snap.preset { return true }
            return false
        }()

        // Live 3D Heroes (full Mode 2 class animations, 360° target tracking, optional floating 3D golden crown & ground ring!)
        for h in snap.heroes {
            let gpu = heroGPU(h.style)
            let wp = AutoChessCombatProjection.screenToWorld(h.screenPos, z: 0)
            let autoTarget: CGPoint? = {
                if let t = h.targetScreenPos { return t }
                if isRaceOrGarden { return nil }
                if case .arenaTournament = snap.preset {
                    return snap.heroes
                        .filter { $0.id != h.id && $0.alive }
                        .min { hypot($0.screenPos.x - h.screenPos.x, $0.screenPos.y - h.screenPos.y) < hypot($1.screenPos.x - h.screenPos.x, $1.screenPos.y - h.screenPos.y) }?
                        .screenPos
                }
                return snap.monsters
                    .filter { !$0.dead }
                    .min { hypot($0.screenPos.x - h.screenPos.x, $0.screenPos.y - h.screenPos.y) < hypot($1.screenPos.x - h.screenPos.x, $1.screenPos.y - h.screenPos.y) }?
                    .screenPos
            }()
            let keyID = "h:\(h.id)"
            seenYawIDs.insert(keyID)
            let yaw = resolveYaw(id: keyID, from: wp, targetPt: autoTarget, explicitYaw: h.yawAngle, facing: h.facing, isPosYFront: false)
            let m = Self.translation(SIMD3(wp.x, wp.y, h.hopOffset)) * Self.rotationZ(yaw) * Self.rotationX(h.tiltAngle) * Self.scale(h.scale)
            let atkSpeed: Float
            switch h.style.archetype {
            case .mage: atkSpeed = 8.5
            case .paladin: atkSpeed = 9.8
            case .knight: atkSpeed = 11.0
            case .ranger: atkSpeed = 12.5
            }
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(
                model: m, normalMatrix: m, tint: h.tint,
                params: SIMD4(0.18, 1.0, h.flashWhite, h.animPhase),
                animParams: SIMD4(2, atkSpeed, h.actionProgress, h.moveIntensity)
            ), h.alive))
            if h.hasCrown, let crownGPU = meshLibrary["crown"] {
                let cz = h.hopOffset + h.scale * 24.5 + sin(time * 3.4) * 0.25
                let cm = Self.translation(SIMD3(wp.x, wp.y, cz)) * Self.rotationZ(time * 1.4) * Self.scale(h.scale * 0.72)
                opaqueDraws.append((crownGPU, MiniVoxelDrawUniforms(model: cm, normalMatrix: cm, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.75, 0, 0, 0)), false))
            }
            if let rc = h.ringColor, let ringGPU = meshLibrary["fxShockRing"] {
                let rm = Self.translation(SIMD3(wp.x, wp.y, 0.08)) * Self.scale3(h.scale * 0.85, h.scale * 0.85, 0.22)
                transDraws.append((ringGPU, MiniVoxelDrawUniforms(model: rm, normalMatrix: rm, tint: rc, params: SIMD4(0.95, 0, 0, 0))))
            }
        }

        // Live 3D Monsters, Minions & Bosses (with 360° target tracking, squash/stretch, auras & dual-ring spherical shield!)
        for mon in snap.monsters where !mon.dead {
            let gpu = monsterGPU(mon.species, isBoss: mon.isBoss)
            let wp = AutoChessCombatProjection.screenToWorld(mon.screenPos, z: 0)
            let profile = VoxelSculptedLibrary.creatureProfile(for: mon.species, isBoss: mon.isBoss)
            let frontIsPosY = profile.frontIsPosY
            let autoTarget: CGPoint? = {
                if let t = mon.targetScreenPos { return t }
                if case .brawlColosseum = snap.preset {
                    return snap.monsters
                        .filter { $0.id != mon.id && !$0.dead }
                        .min { hypot($0.screenPos.x - mon.screenPos.x, $0.screenPos.y - mon.screenPos.y) < hypot($1.screenPos.x - mon.screenPos.x, $1.screenPos.y - mon.screenPos.y) }?
                        .screenPos
                }
                return snap.heroes
                    .filter { $0.alive }
                    .min { hypot($0.screenPos.x - mon.screenPos.x, $0.screenPos.y - mon.screenPos.y) < hypot($1.screenPos.x - mon.screenPos.x, $1.screenPos.y - mon.screenPos.y) }?
                    .screenPos
            }()
            let keyID = "m:\(mon.id)"
            seenYawIDs.insert(keyID)
            let yaw = resolveYaw(id: keyID, from: wp, targetPt: autoTarget, explicitYaw: mon.yawAngle, facing: mon.facing, isPosYFront: frontIsPosY)
            let animW: Float = (profile.animMode == 1) ? profile.animMoveOrWing :
                ((profile.animMode == 4) ? max(0.35, mon.moveIntensity) :
                ((profile.animMode == 11) ? max(0.25, mon.moveIntensity) :
                ((profile.animMode == 3 || profile.animMode == 10 || profile.animMode == 12 || profile.animMode == 13) ? mon.moveIntensity : profile.animMoveOrWing)))
            let animP = SIMD4<Float>(profile.animMode, profile.animSpeed, mon.actionProgress, animW)
            let effectiveScale = mon.scale * profile.scaleMultiplier(forIsBoss: mon.isBoss)
            let m = Self.translation(SIMD3(wp.x, wp.y, mon.hopOffset)) * Self.rotationZ(yaw) * Self.scale3(effectiveScale * mon.squashX, effectiveScale * mon.squashX, effectiveScale * mon.squashY)
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(
                model: m, normalMatrix: m, tint: mon.tint,
                params: SIMD4(mon.isBoss ? 0.24 : 0.16, 1.0, mon.flashWhite, mon.animPhase),
                animParams: animP
            ), true))

            if mon.auraKind > 0, let ringGPU = meshLibrary["fxShockRing"] {
                let col: SIMD4<Float> = mon.auraKind == 1 ? SIMD4(0.76, 0.42, 1.0, 0.85) : (mon.auraKind == 2 ? SIMD4(1.0, 0.36, 0.16, 0.90) : SIMD4(0.32, 0.95, 1.0, 0.88))
                let rm = Self.translation(SIMD3(wp.x, wp.y, 0.12)) * Self.rotationZ(time * 2.4 + mon.animPhase) * Self.scale3(effectiveScale * 1.15, effectiveScale * 1.15, 0.30)
                transDraws.append((ringGPU, MiniVoxelDrawUniforms(model: rm, normalMatrix: rm, tint: col, params: SIMD4(1.25, 0, 0, 0))))
            }

            if mon.shieldActive {
                let shieldCenter = SIMD3<Float>(wp.x, wp.y, mon.hopOffset + effectiveScale * (profile.heightVoxels * 0.48))
                let sScale = mon.shieldScale
                if let shell = meshLibrary["shieldShell"] {
                    let sm = Self.translation(shieldCenter) * Self.scale(sScale)
                    transDraws.append((shell, MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: mon.shieldTint, params: SIMD4(0.32, 0, mon.shieldFlash, 0))))
                }
                if let ring = meshLibrary["shieldRing"] {
                    let r1 = Self.translation(shieldCenter) * Self.rotationX(0.46) * Self.rotationZ(time * 0.85) * Self.scale(sScale * 0.94)
                    let r2 = Self.translation(shieldCenter) * Self.rotationY(0.58) * Self.rotationZ(-time * 0.65 + 1.2) * Self.scale(sScale * 1.00)
                    opaqueDraws.append((ring, MiniVoxelDrawUniforms(model: r1, normalMatrix: r1, tint: mon.shieldTint, params: SIMD4(0.80, 0, mon.shieldFlash, 0)), false))
                    opaqueDraws.append((ring, MiniVoxelDrawUniforms(model: r2, normalMatrix: r2, tint: SIMD4(1.0, 0.95, 0.72, 1.0), params: SIMD4(0.70, 0, mon.shieldFlash, 0)), false))
                }
            }
        }

        // Monster Brawl 3D Spinning Power-Up Items
        for it in snap.brawlItems {
            guard let gpu = meshLibrary["item:\(it.kind)"] else { continue }
            let wp = AutoChessCombatProjection.screenToWorld(it.screenPos, z: 0)
            let im = Self.translation(SIMD3(wp.x, wp.y, 1.8 + it.bobOffset)) * Self.rotationZ(time * 2.2) * Self.scale(0.24 * it.popScale)
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: im, normalMatrix: im, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.55, 0, 0, 0)), true))
            if let ringGPU = meshLibrary["fxShockRing"] {
                let rm = Self.translation(SIMD3(wp.x, wp.y, 0.14)) * Self.scale3(0.22 * it.popScale, 0.22 * it.popScale, 0.2)
                transDraws.append((ringGPU, MiniVoxelDrawUniforms(model: rm, normalMatrix: rm, tint: SIMD4(it.tint, 0.78), params: SIMD4(1.2, 0, 0, 0))))
            }
        }

        // Monster Brawl Plunging 3D Flaming Meteors + Danger Reticles
        if let meteorGPU = meshLibrary["brawlMeteor"] {
            for met in snap.brawlMeteors {
                let wp = AutoChessCombatProjection.screenToWorld(met.targetScreenPos, z: 0)
                if met.fallProgress > 0.01 {
                    let f = met.fallProgress
                    let pos = SIMD3<Float>(wp.x + (1.0 - f) * 16.0, wp.y + (1.0 - f) * 5.0, (1.0 - f) * 24.0 + 1.0)
                    let mm = Self.translation(pos) * Self.rotationZ(time * 2.0) * Self.rotationY(-0.55) * Self.scale(0.45)
                    opaqueDraws.append((meteorGPU, MiniVoxelDrawUniforms(model: mm, normalMatrix: mm, tint: SIMD4(1, 1, 1, 1), params: SIMD4(1.35, 0, 0, 0)), true))
                }
            }
        }

        // 3D Impact Craters
        if let craterGPU = meshLibrary["impactCrater"] {
            for cr in snap.craters {
                let wp = AutoChessCombatProjection.screenToWorld(cr.screenPos, z: 0)
                let m = Self.translation(SIMD3(wp.x, wp.y, 0.08)) * Self.scale3(cr.scale * 0.36, cr.scale * 0.30, 0.20)
                opaqueDraws.append((craterGPU, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(0.45 + cr.tint.x * 0.55, 0.45 + cr.tint.y * 0.55, 0.45 + cr.tint.z * 0.55, cr.alpha), params: SIMD4(0.65 * cr.alpha, 0, 0, 0)), false))
            }
        }

        // 3D Flying Ring-Out Monsters
        let sparkGPU = meshLibrary["fxSpark"]
        for fm in snap.flyingMobs {
            let gpu = monsterGPU(fm.species, isBoss: false)
            let wpFrom = AutoChessCombatProjection.screenToWorld(fm.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(fm.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * fm.progress
            let curZ = sin(fm.progress * Float.pi) * fm.arcWorldZ + 0.6
            let m = Self.translation(SIMD3(curXY.x, curXY.y, curZ)) * Self.rotationZ(fm.spinAngle * 0.7) * Self.rotationY(fm.spinAngle) * Self.scale(fm.scale)
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.28, 0, 0.22 * sin(fm.progress * Float.pi), 0)), false))
            if let sparkGPU {
                for step in 1...4 {
                    let st = max(0, fm.progress - Float(step) * 0.055)
                    let tXY = wpFrom + (wpTo - wpFrom) * st
                    let tZ = sin(st * Float.pi) * fm.arcWorldZ + 0.6
                    let sm = Self.translation(SIMD3(tXY.x, tXY.y, tZ)) * Self.scale(0.32 - Float(step) * 0.05)
                    opaqueDraws.append((sparkGPU, MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(1.0, 0.80, 0.26, 1), params: SIMD4(1.25, 0, 0, 0)), false))
                }
            }
        }

        // 3D Parabolic Projectiles
        for pj in snap.projectiles {
            let wpFrom = AutoChessCombatProjection.screenToWorld(pj.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(pj.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * pj.progress
            let curZ = 1.9 + sin(pj.progress * Float.pi) * pj.arcWorldZ
            let yaw = atan2(wpTo.y - wpFrom.y, wpTo.x - wpFrom.x) - Float.pi * 0.5
            let pitch = cos(pj.progress * Float.pi) * 0.35
            if let gpu = meshLibrary[pj.isOrb ? "fxOrb" : "fxBolt"] {
                let m = Self.translation(SIMD3(curXY.x, curXY.y, curZ)) * Self.rotationZ(yaw) * Self.rotationX(pitch) * Self.scale(pj.scale)
                opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(pj.tint, 1), params: SIMD4(1.45, 0, 0, 0)), false))
            }
        }

        // 3D Boss Loot Orbs
        if let orbGPU = meshLibrary["fxOrb"] {
            for lo in snap.lootOrbs {
                let wp = AutoChessCombatProjection.screenToWorld(lo.screenPos, z: 0)
                let om = Self.translation(SIMD3(wp.x, wp.y, lo.worldZ)) * Self.scale(0.30 * lo.scale)
                opaqueDraws.append((orbGPU, MiniVoxelDrawUniforms(model: om, normalMatrix: om, tint: SIMD4(lo.tint, 1), params: SIMD4(1.35, 0, 0, 0)), false))
                if lo.settled, let pGPU = meshLibrary["fxPillar"] {
                    let pm = Self.translation(SIMD3(wp.x, wp.y, 0.05)) * Self.rotationZ(time * 1.8) * Self.scale3(0.22, 0.22, 0.65)
                    transDraws.append((pGPU, MiniVoxelDrawUniforms(model: pm, normalMatrix: pm, tint: SIMD4(lo.tint, 0.42), params: SIMD4(1.2, 0, 0, 0))))
                }
            }
        }

        // Unified 3D Combat Effects
        for fx in snap.effects {
            let wp = AutoChessCombatProjection.screenToWorld(fx.screenPos, z: 0)
            let k = max(0, min(1, fx.progress))
            let fade = max(0, 1.0 - k)
            switch fx.style {
            case .slashArc(let dir):
                if let gpu = meshLibrary["fxSlashArc"] {
                    let yaw: Float = dir >= 0 ? 0.0 : Float.pi
                    let m = Self.translation(SIMD3(wp.x, wp.y, fx.worldZ)) * Self.rotationZ(yaw + (k - 0.5) * 0.6 * dir) * Self.scale(fx.scale * (0.45 + k * 0.25))
                    transDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.92), params: SIMD4(1.35, 0, 0, 0))))
                }
            case .shockRing:
                if let gpu = meshLibrary["fxShockRing"] {
                    let sc = fx.scale * (0.28 + k * 0.85)
                    let m = Self.translation(SIMD3(wp.x, wp.y, 0.14 + k * 0.25)) * Self.scale3(sc, sc * 0.85, 0.25)
                    transDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.92), params: SIMD4(1.25, 0, 0, 0))))
                }
            case .pillar:
                if let gpu = meshLibrary["fxPillar"] {
                    let sc = fx.scale * (0.38 - k * 0.10)
                    let h = fx.scale * (0.45 + sin(k * Float.pi) * 0.35)
                    let m = Self.translation(SIMD3(wp.x, wp.y, 0.05)) * Self.rotationZ(time * 2.5) * Self.scale3(sc, sc, h)
                    transDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.82), params: SIMD4(1.35, 0, 0, 0))))
                }
            case .burstSparks:
                if let sparkGPU {
                    for si in 0..<8 {
                        let ang = Float(si) * (Float.pi * 2.0 / 8.0) + fx.scale
                        let dist = 0.5 + k * 4.2 * fx.scale
                        let zOff = fx.worldZ + sin(k * Float.pi) * 2.2
                        let sm = Self.translation(SIMD3(wp.x + cos(ang) * dist, wp.y + sin(ang) * dist * 0.7, zOff)) * Self.rotationZ(ang + k * 4.0) * Self.scale(max(0.08, 0.36 * fade * fx.scale))
                        opaqueDraws.append((sparkGPU, MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(fx.tint, 1), params: SIMD4(1.4, 0, 0, 0)), false))
                    }
                }
            case .barrierWall:
                if let gpu = meshLibrary["fxShieldWall"] {
                    let m = Self.translation(SIMD3(wp.x, wp.y, 0.1)) * Self.scale(fx.scale * (0.42 + sin(k * Float.pi) * 0.08))
                    transDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.82), params: SIMD4(1.25, 0, 0, 0))))
                }
            case .breathCone(let dir):
                if let sparkGPU {
                    for si in 0..<12 {
                        let spread = (Float(si % 4) - 1.5) * 0.65
                        let reach = (k * 12.0 + Float(si) * 0.6) * fx.scale
                        let bx = wp.x + dir * reach
                        let by = wp.y + spread * (0.5 + k * 2.0)
                        let bz = fx.worldZ + sin(Float(si) + time * 10.0) * 0.75
                        let sm = Self.translation(SIMD3(bx, by, bz)) * Self.rotationZ(time * 6.0 + Float(si)) * Self.scale((0.42 + k * 0.25) * fade)
                        opaqueDraws.append((sparkGPU, MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(fx.tint, fade), params: SIMD4(1.5, 0, 0, 0)), false))
                    }
                }
            case .vineErupt:
                if let gpu = meshLibrary["fxVineErupt"] {
                    let m = Self.translation(SIMD3(wp.x, wp.y, 0.0)) * Self.scale3(fx.scale * 0.42, fx.scale * 0.42, fx.scale * 0.50 * sin(k * Float.pi))
                    opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, 1), params: SIMD4(0.45, 0, 0, 0)), true))
                }
            case .ringOutBeam(let angle):
                if let gpu = meshLibrary["fxPillar"] {
                    let m = Self.translation(SIMD3(wp.x, wp.y, 1.5)) * Self.rotationZ(angle) * Self.rotationX(Float.pi * 0.5) * Self.scale3(0.48 * fade, 0.48 * fade, 1.65 * (0.4 + k * 0.9))
                    transDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.92), params: SIMD4(1.6, 0, 0, 0))))
                }
            case .dangerZone(let fill):
                if let gpu = meshLibrary["fxShockRing"] {
                    let m1 = Self.translation(SIMD3(wp.x, wp.y, 0.14)) * Self.scale3(fx.scale * 0.82, fx.scale * 0.72, 0.22)
                    let m2 = Self.translation(SIMD3(wp.x, wp.y, 0.18)) * Self.scale3(fx.scale * 0.82 * fill, fx.scale * 0.72 * fill, 0.22)
                    transDraws.append((gpu, MiniVoxelDrawUniforms(model: m1, normalMatrix: m1, tint: SIMD4(1.0, 0.24, 0.12, 0.82), params: SIMD4(1.3, 0, 0, 0))))
                    transDraws.append((gpu, MiniVoxelDrawUniforms(model: m2, normalMatrix: m2, tint: SIMD4(1.0, 0.68, 0.20, 0.56), params: SIMD4(1.3, 0, 0, 0))))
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
            shEnc.setVertexBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
            for (gpu, var u, castShadow) in opaqueDraws where castShadow {
                guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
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
            throw ShadowLabError.setup("无法创建 Mini-Game 3D 主通道")
        }

        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthStateNone)
        enc.setCullMode(.none)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        if hasTerrain, let tBuf = terrainBuffer, terrainVertexCount > 0, let maskTex = maskTexture {
            var tUniforms = MiniVoxelTerrainUniforms(
                biomeParams: SIMD4(0.75, isSkyScene ? 1.0 : 0.0, time, isFinalRingStyle ? 2.0 : 1.0),
                bossPoints: (biomeBias, terrainTint, SIMD4(groundStyle, 0, 0, 0), .zero)
            )
            enc.setRenderPipelineState(terrainPipeline)
            enc.setDepthStencilState(depthStateWrite)
            enc.setCullMode(.none)
            enc.setVertexBuffer(tBuf, offset: 0, index: 0)
            enc.setVertexBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&tUniforms, length: MemoryLayout<MiniVoxelTerrainUniforms>.stride, index: 2)
            enc.setFragmentTexture(shadowMap, index: 0)
            enc.setFragmentTexture(maskTex, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: terrainVertexCount)
        }

        enc.setRenderPipelineState(opaquePipeline)
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)

        for (gpu, var u, _) in opaqueDraws {
            guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
        }

        enc.setRenderPipelineState(translucentPipeline)
        enc.setDepthStencilState(depthStateReadOnly)
        enc.setCullMode(.back)
        for (gpu, var u) in transDraws {
            guard let buf = gpu.translucentBuffer, gpu.translucentCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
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
        guard let target = device.makeTexture(descriptor: desc), let cmd = queue.makeCommandBuffer() else {
            throw ShadowLabError.setup("无法分配 Mini-Game 离屏审图纹理")
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        try encodeFrame(command: cmd, finalPass: pass, width: width, height: height, time: time, useSmoothing: false)
        cmd.commit()
        cmd.waitUntilCompleted()
        if let err = cmd.error { throw err }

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
            throw ShadowLabError.setup("Mini-Game 离屏 PNG 生成失败")
        }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Dual-Window Safe Controller, Host, Mirror & SwiftUI Backdrop Wrapper

@MainActor final class MiniGameVoxelStageController: UIViewController {
    private var renderer: MiniGameVoxelRenderer?
    private var mtkView: MTKView?
    private var isStagePaused = false

    override func loadView() {
        view = UIView(frame: CGRect(origin: .zero, size: CGSize(width: 1280, height: 720)))
        view.backgroundColor = .black
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false

        guard let device = MTLCreateSystemDefaultDevice(),
              let r = try? MiniGameVoxelRenderer(device: device) else { return }
        let mtk = MTKView(frame: view.bounds, device: device)
        mtk.colorPixelFormat = .bgra8Unorm
        mtk.depthStencilPixelFormat = .invalid
        mtk.preferredFramesPerSecond = 30
        mtk.framebufferOnly = false
        mtk.delegate = r
        mtk.isPaused = isStagePaused
        mtk.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(mtk)
        renderer = r
        mtkView = mtk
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

    func updateScene(_ snapshot: MiniGameVoxelSnapshot) {
        loadViewIfNeeded()
        renderer?.updateScene(snapshot)
    }

    func setPaused(_ paused: Bool) {
        isStagePaused = paused
        renderer?.setPaused(paused)
        mtkView?.isPaused = paused
    }

    static func renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot, time: Float = 1.6) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice(),
              let r = try? MiniGameVoxelRenderer(device: device) else { return nil }
        r.updateScene(snapshot)
        return try? r.renderOffscreenSnapshot(width: 1280, height: 720, time: time)
    }
}

struct MiniGameMetalStageHost: UIViewControllerRepresentable {
    let controller: MiniGameVoxelStageController
    let snapshot: MiniGameVoxelSnapshot

    func makeUIViewController(context: Context) -> MiniGameMetalContainer {
        MiniGameMetalContainer()
    }

    func updateUIViewController(_ container: MiniGameMetalContainer, context: Context) {
        controller.updateScene(snapshot)
        controller.setPaused(false)
        container.install(controller)
    }
}

final class MiniGameMetalContainer: UIViewController {
    private weak var installed: MiniGameVoxelStageController?

    override func loadView() {
        view = UIView(frame: CGRect(origin: .zero, size: CGSize(width: 1280, height: 720)))
        view.backgroundColor = .clear
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
    }

    func install(_ child: MiniGameVoxelStageController) {
        guard installed !== child || child.parent !== self else { return }
        if let old = installed, old.parent === self {
            old.willMove(toParent: nil); old.view.removeFromSuperview(); old.removeFromParent()
        }
        installed = child
        if child.parent != nil {
            child.willMove(toParent: nil); child.view.removeFromSuperview(); child.removeFromParent()
        }
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(child.view)
        child.didMove(toParent: self)
    }
}

struct MiniGameMetalStageMirror: UIViewRepresentable {
    let controller: MiniGameVoxelStageController
    func makeUIView(context: Context) -> MiniGameMetalMirrorView {
        let v = MiniGameMetalMirrorView(); v.sourceController = controller; return v
    }
    func updateUIView(_ view: MiniGameMetalMirrorView, context: Context) { view.sourceController = controller }
    static func dismantleUIView(_ view: MiniGameMetalMirrorView, coordinator: ()) { view.stop() }
}

final class MiniGameMetalMirrorView: UIView {
    weak var sourceController: MiniGameVoxelStageController?
    private var link: CADisplayLink?
    private var current: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear; clipsToBounds = true; isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop(); return }
        guard link == nil else { return }
        let dl = CADisplayLink(target: MiniGameMirrorTarget(self), selector: #selector(MiniGameMirrorTarget.tick))
        dl.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 20)
        dl.add(to: .main, forMode: .common)
        link = dl
    }
    func stop() { link?.invalidate(); link = nil; current?.removeFromSuperview(); current = nil }
    fileprivate func tick() {
        guard let source = sourceController?.view, source.window != nil,
              let snap = source.snapshotView(afterScreenUpdates: false) else { return }
        snap.frame = bounds; snap.isUserInteractionEnabled = false
        addSubview(snap); current?.removeFromSuperview(); current = snap
    }
}

private final class MiniGameMirrorTarget: NSObject {
    weak var view: MiniGameMetalMirrorView?
    init(_ view: MiniGameMetalMirrorView) { self.view = view }
    @objc func tick() { view?.tick() }
}

struct MiniGameVoxelBackdrop: View {
    let controller: MiniGameVoxelStageController
    let snapshot: MiniGameVoxelSnapshot
    var isMirror: Bool = false
    var staticOverride: UIImage? = nil
    let unit: CGFloat

    var body: some View {
        Group {
            if let img = staticOverride {
                Image(uiImage: img).resizable().frame(width: 1280 * unit, height: 720 * unit)
            } else if isMirror {
                MiniGameMetalStageMirror(controller: controller)
                    .frame(width: 1280, height: 720)
                    .scaleEffect(unit)
                    .frame(width: 1280 * unit, height: 720 * unit)
            } else {
                MiniGameMetalStageHost(controller: controller, snapshot: snapshot)
                    .frame(width: 1280, height: 720)
                    .scaleEffect(unit)
                    .frame(width: 1280 * unit, height: 720 * unit)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Offscreen Visual Audit Harness (`-miniGameVisualReview <dir>`)

@MainActor enum MiniGameVisualAudit {
    static func runAndExit(outputDirectory: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)
        func save(_ img: UIImage?, _ name: String) {
            guard let img, let data = img.pngData() else { return }
            try? data.write(to: URL(fileURLWithPath: outputDirectory).appendingPathComponent(name))
        }

        let h1 = VoxelHeroStyle.fromGeneric(archetype: .knight, sideIndex: 0, hairColor: nil, star: 2)
        let h2 = VoxelHeroStyle.fromGeneric(archetype: .ranger, sideIndex: 1, hairColor: nil, star: 2)
        let h3 = VoxelHeroStyle.fromGeneric(archetype: .mage, sideIndex: 2, hairColor: nil, star: 3)
        let h4 = VoxelHeroStyle.fromGeneric(archetype: .paladin, sideIndex: 3, hairColor: nil, star: 2)

        // 01 Boss Raid (mid-action knight cleave + archer arrow + moonlit braziers!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .bossSanctum,
            heroes: [
                MiniGameVoxelHero(id: "a", style: h1, screenPos: CGPoint(x: 240, y: 455), actionProgress: 0.42),
                MiniGameVoxelHero(id: "b", style: h2, screenPos: CGPoint(x: 410, y: 472), actionProgress: 0.48),
                MiniGameVoxelHero(id: "c", style: h3, screenPos: CGPoint(x: 290, y: 545), actionProgress: 0.35),
                MiniGameVoxelHero(id: "d", style: h4, screenPos: CGPoint(x: 495, y: 545), actionProgress: 0.0)
            ],
            monsters: [MiniGameVoxelMonster(id: "boss", species: "ruinDragon", screenPos: CGPoint(x: 940, y: 565), scale: 0.56, isBoss: true, shieldActive: true, shieldScale: 0.54, actionProgress: 0.3)],
            projectiles: [VoxelCombatProjectileActor(id: "p1", from: CGPoint(x: 440, y: 460), to: CGPoint(x: 890, y: 430), progress: 0.52, arcWorldZ: 2.6, tint: SIMD3(1, 0.85, 0.3), isOrb: false, scale: 0.45)],
            effects: [MiniGameVoxelFX(id: "s1", style: .slashArc(dir: 1), screenPos: CGPoint(x: 860, y: 465), worldZ: 2.8, progress: 0.32, tint: SIMD3(1, 0.86, 0.38), scale: 1.4)]
        ), time: 1.6), "01_minigame_boss_raid.png")

        // 02 Camp Defense (timber palisade, 6 carved 3D stepping stones, shield wall + wave wolf!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .campDefense,
            heroes: [
                MiniGameVoxelHero(id: "a", style: h1, screenPos: CGPoint(x: 290, y: 492), scale: 0.25, actionProgress: 0.4),
                MiniGameVoxelHero(id: "b", style: h3, screenPos: CGPoint(x: 345, y: 522), scale: 0.25, actionProgress: 0.3)
            ],
            monsters: [MiniGameVoxelMonster(id: "w1", species: "caveTroll", screenPos: CGPoint(x: 750, y: 530), scale: 0.42, isBoss: false, actionProgress: 0.35)],
            effects: [MiniGameVoxelFX(id: "w", style: .barrierWall, screenPos: CGPoint(x: 410, y: 526), worldZ: 0.2, progress: 0.35, tint: SIMD3(0.45, 0.92, 1.0), scale: 1.25)],
            campActiveStep: 3
        ), time: 1.6), "02_minigame_camp_defense.png")

        // 03 Quiz Race (sunlit meadow + 3D finish arch + sprinting heroes!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .festivalRace(finishX: 1180),
            heroes: [
                MiniGameVoxelHero(id: "r1", style: h1, screenPos: CGPoint(x: 420, y: 390), scale: 0.22, moveIntensity: 1.0),
                MiniGameVoxelHero(id: "r2", style: h2, screenPos: CGPoint(x: 680, y: 490), scale: 0.22, moveIntensity: 1.0),
                MiniGameVoxelHero(id: "r3", style: h3, screenPos: CGPoint(x: 920, y: 585), scale: 0.22, actionProgress: 1.35)
            ],
            effects: [MiniGameVoxelFX(id: "v1", style: .vineErupt, screenPos: CGPoint(x: 680, y: 500), worldZ: 0.2, progress: 0.45, tint: SIMD3(0.45, 0.92, 0.38), scale: 1.1)]
        ), time: 1.6), "03_minigame_festival_race.png")

        // 04 Memory Garden (warm golden afternoon + sakura + lanterns + treasure chest!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .memoryGarden,
            effects: [MiniGameVoxelFX(id: "m1", style: .pillar, screenPos: CGPoint(x: 520, y: 380), worldZ: 0.4, progress: 0.35, tint: SIMD3(1, 0.86, 0.32), scale: 1.15)]
        ), time: 1.6), "04_minigame_memory_garden.png")

        // 05 Arena Tournament (3D white-marble dais + floating 3D crown + duel clash!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .arenaTournament,
            heroes: [
                MiniGameVoxelHero(id: "ch", style: h1, screenPos: CGPoint(x: 505, y: 498), facing: 1, scale: 0.32, actionProgress: 0.45, hasCrown: true, ringColor: SIMD4(1, 0.82, 0.24, 0.9)),
                MiniGameVoxelHero(id: "cl", style: h2, screenPos: CGPoint(x: 775, y: 498), facing: -1, scale: 0.32, actionProgress: -0.5, ringColor: SIMD4(0.32, 0.72, 1.0, 0.9))
            ],
            effects: [
                MiniGameVoxelFX(id: "sl", style: .slashArc(dir: 1), screenPos: CGPoint(x: 640, y: 448), worldZ: 2.4, progress: 0.28, tint: SIMD3(1, 0.9, 0.45), scale: 1.35),
                MiniGameVoxelFX(id: "sr", style: .shockRing, screenPos: CGPoint(x: 640, y: 498), worldZ: 0.2, progress: 0.38, tint: SIMD3(1, 0.82, 0.3), scale: 1.25)
            ]
        ), time: 1.6), "05_minigame_arena_tournament.png")

        // 06 Trial Tower Floor 1 (Sunlit Meadow)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .trialTower(.sunlitMeadow),
            heroes: [MiniGameVoxelHero(id: "t1", style: h1, screenPos: CGPoint(x: 340, y: 500), actionProgress: 0.4)],
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "slime", screenPos: CGPoint(x: 860, y: 505), scale: 0.32)]
        ), time: 1.6), "06_tower_f01_sunlit.png")

        // 07 Trial Tower Floor 5 (Golden Dusk Mini-Boss)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .trialTower(.duskArena),
            heroes: [MiniGameVoxelHero(id: "t1", style: h1, screenPos: CGPoint(x: 340, y: 500)), MiniGameVoxelHero(id: "t2", style: h3, screenPos: CGPoint(x: 240, y: 460), actionProgress: 0.45)],
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "goblinWarlord", screenPos: CGPoint(x: 900, y: 520), scale: 0.46, isBoss: true)]
        ), time: 1.6), "07_tower_f05_dusk.png")

        // 08 Trial Tower Floor 8 (Volcanic Ember Sanctum)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .trialTower(.emberSanctum),
            heroes: [MiniGameVoxelHero(id: "t1", style: h4, screenPos: CGPoint(x: 330, y: 505), actionProgress: 0.35), MiniGameVoxelHero(id: "t2", style: h2, screenPos: CGPoint(x: 245, y: 455), actionProgress: 0.5)],
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "ruinDragon", screenPos: CGPoint(x: 920, y: 550), scale: 0.54, isBoss: true, shieldActive: true, shieldScale: 0.50)],
            effects: [MiniGameVoxelFX(id: "b1", style: .breathCone(dir: -1), screenPos: CGPoint(x: 780, y: 430), worldZ: 2.8, progress: 0.38, tint: SIMD3(1, 0.42, 0.12), scale: 1.0)]
        ), time: 1.6), "08_tower_f08_ember.png")

        // 09 Trial Tower Floor 9 (Glacial Frost Sanctum + Falling 3D Snow!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .trialTower(.frostSanctum),
            heroes: [MiniGameVoxelHero(id: "t1", style: h1, screenPos: CGPoint(x: 350, y: 505)), MiniGameVoxelHero(id: "t2", style: h3, screenPos: CGPoint(x: 250, y: 465), actionProgress: 0.45)],
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "frostPhoenix", screenPos: CGPoint(x: 920, y: 545), scale: 0.50, isBoss: true, shieldActive: true, shieldTint: SIMD4(0.45, 0.92, 1.0, 0.85), shieldScale: 0.48)]
        ), time: 1.6), "09_tower_f09_frost.png")

        // 10 Monster Brawl Colosseum (Floating 3D island, shrinking molten rim, meteors, power-ups, ring-out!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .brawlColosseum,
            monsters: [
                MiniGameVoxelMonster(id: "bm1", species: "caveTroll", screenPos: CGPoint(x: 490, y: 465), facing: 1, scale: 0.36, auraKind: 1),
                MiniGameVoxelMonster(id: "bm2", species: "wolf", screenPos: CGPoint(x: 690, y: 495), facing: -1, scale: 0.30, auraKind: 2),
                MiniGameVoxelMonster(id: "bm3", species: "slime", screenPos: CGPoint(x: 780, y: 420), facing: -1, scale: 0.28, shieldActive: true, shieldScale: 0.28, auraKind: 3)
            ],
            effects: [
                MiniGameVoxelFX(id: "dz1", style: .dangerZone(fillProgress: 0.62), screenPos: CGPoint(x: 640, y: 455), worldZ: 0.2, progress: 0.5, tint: SIMD3(1, 0.3, 0.15), scale: 1.65),
                MiniGameVoxelFX(id: "ro1", style: .ringOutBeam(angle: -0.45), screenPos: CGPoint(x: 960, y: 410), worldZ: 1.5, progress: 0.32, tint: SIMD3(1, 0.72, 0.22), scale: 1.2)
            ],
            craters: [VoxelCombatCraterActor(id: "c1", screenPos: CGPoint(x: 590, y: 525), scale: 1.15, alpha: 0.9, tint: SIMD3(1, 0.45, 0.14))],
            flyingMobs: [VoxelCombatFlyingMobActor(id: "fm1", species: "hopShroom", from: CGPoint(x: 840, y: 440), to: CGPoint(x: 1120, y: 310), progress: 0.48, arcWorldZ: 6.5, spinAngle: 3.2, scale: 0.24)],
            brawlItems: [
                MiniGameVoxelBrawlItem(id: "bi1", kind: "power", screenPos: CGPoint(x: 610, y: 395), tint: SIMD3(1, 0.45, 0.2)),
                MiniGameVoxelBrawlItem(id: "bi2", kind: "shield", screenPos: CGPoint(x: 420, y: 520), tint: SIMD3(0.35, 0.85, 1.0)),
                MiniGameVoxelBrawlItem(id: "bi3", kind: "heal", screenPos: CGPoint(x: 820, y: 520), tint: SIMD3(0.35, 0.96, 0.55))
            ],
            brawlMeteors: [MiniGameVoxelMeteor(id: "mt1", targetScreenPos: CGPoint(x: 640, y: 455), fallProgress: 0.62)],
            brawlRing: 0.86
        ), time: 1.6), "10_minigame_brawl_colosseum.png")

        // 11 Baked 3D Voxel Icons & Portraits Contact Sheet
        let iconKinds: [(String, UIImage?)] = [
            ("Crown", VoxelSpriteBaker.shared.uiIconImage(kind: .crown)),
            ("Star", VoxelSpriteBaker.shared.uiIconImage(kind: .star)),
            ("Hammer", VoxelSpriteBaker.shared.uiIconImage(kind: .hammer)),
            ("Battery", VoxelSpriteBaker.shared.uiIconImage(kind: .battery)),
            ("Blessing", VoxelSpriteBaker.shared.uiIconImage(kind: .blessing)),
            ("ChestClosed", VoxelSpriteBaker.shared.uiIconImage(kind: .chestClosed)),
            ("ChestOpen", VoxelSpriteBaker.shared.uiIconImage(kind: .chestOpen)),
            ("Sword", VoxelSpriteBaker.shared.itemIconImage(id: "dragonSword", item: nil)),
            ("Bow", VoxelSpriteBaker.shared.itemIconImage(id: "galeBow", item: nil)),
            ("Staff", VoxelSpriteBaker.shared.itemIconImage(id: "astralStaff", item: nil)),
            ("Shield", VoxelSpriteBaker.shared.itemIconImage(id: "aegisShield", item: nil)),
            ("Portrait", VoxelSpriteBaker.shared.heroPortraitImage(style: h1))
        ]
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: 1280, height: 720)).image { ctx in
            UIColor(red: 0.10, green: 0.13, blue: 0.18, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1280, height: 720))
            for (i, pair) in iconKinds.enumerated() {
                let col = i % 4, row = i / 4
                let cell = CGRect(x: 40 + col * 300, y: 30 + row * 225, width: 280, height: 205)
                UIColor(white: 1, alpha: 0.08).setFill()
                UIBezierPath(roundedRect: cell, cornerRadius: 18).fill()
                if let img = pair.1 { img.draw(in: CGRect(x: cell.midX - 75, y: cell.minY + 14, width: 150, height: 150)) }
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 20), .foregroundColor: UIColor.white]
                let ns = pair.0 as NSString
                let sz = ns.size(withAttributes: attrs)
                ns.draw(at: CGPoint(x: cell.midX - sz.width / 2, y: cell.maxY - 34), withAttributes: attrs)
            }
        }
        save(sheet, "11_voxel_icons_contact_sheet.png")

        // 12 Trial Tower Floor 10 (Cosmic Astral Sanctum)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .trialTower(.astralSanctum),
            heroes: [MiniGameVoxelHero(id: "t1", style: h3, screenPos: CGPoint(x: 340, y: 500), actionProgress: 0.42), MiniGameVoxelHero(id: "t2", style: h1, screenPos: CGPoint(x: 450, y: 525), actionProgress: 0.3)],
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "eclipseBehemoth", screenPos: CGPoint(x: 920, y: 550), scale: 0.56, isBoss: true, shieldActive: true, shieldTint: SIMD4(0.76, 0.42, 1.0, 0.85), shieldScale: 0.52)]
        ), time: 1.6), "12_tower_f10_astral.png")

        exit(0)
    }
}
