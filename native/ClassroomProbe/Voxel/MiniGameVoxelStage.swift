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
    let opaqueIndexed: Bool
    let translucentBuffer: MTLBuffer?
    let translucentCount: Int
    let translucentIndexed: Bool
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
    let shadowSize = 1024
    private let renderScale: Float = 0.75

    private let queue: MTLCommandQueue
    private let postProcess: MeadowPostProcess
    private let hybridGI: VoxelHybridGIPass
    private let skyPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let shadowInstancedPipeline: MTLRenderPipelineState
    private let terrainPipeline: MTLRenderPipelineState
    private let waterPipeline: MTLRenderPipelineState
    private let opaquePipeline: MTLRenderPipelineState
    private let opaqueInstancedPipeline: MTLRenderPipelineState
    private let translucentPipeline: MTLRenderPipelineState
    private let translucentInstancedPipeline: MTLRenderPipelineState
    private let depthStateWrite: MTLDepthStencilState
    private let depthStateReadOnly: MTLDepthStencilState
    private let depthStateNone: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private let staticShadowMap: MTLTexture
    private var staticShadowValid = false
    private var staticShadowLightVP = matrix_identity_float4x4
    private var lastStaticShadowRebuilt = false
    private var mainDepthTexture: MTLTexture?
    private var maxQuadCount = 0
    private var sharedQuadIndexBuf: MTLBuffer?

    private struct StaticMiniBatch {
        let gpu: MiniVoxelGPUMesh
        let opaqueBuffer: MTLBuffer?
        let opaqueCount: Int
        let shadowBuffer: MTLBuffer?
        let shadowCount: Int
        let translucentBuffer: MTLBuffer?
        let translucentCount: Int
    }
    private var staticBatches: [StaticMiniBatch] = []
    private var dynamicCloudProps: [MiniVoxelProp] = []
    private var waterfallSplashAnchors: [SIMD3<Float>] = []
    private var fxStagingBuffers: [MTLBuffer?] = [nil, nil]
    private var fxStagingCaps: [Int] = [0, 0]
    private var fxStagingSlot: Int = 0
    private var lastPerfLogSummary = ""

    private var meshLibrary: [String: MiniVoxelGPUMesh] = [:]
    private var heroMeshCache: [VoxelHeroStyle: MiniVoxelGPUMesh] = [:]
    private var monsterMeshCache: [String: MiniVoxelGPUMesh] = [:]
    private var bossMeshCache: [String: MiniVoxelGPUMesh] = [:]
    private var cachedCustomRev: Int = -1
    private let inFlight = DispatchSemaphore(value: 2)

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
        self.hybridGI = try VoxelHybridGIPass(device: device, library: lib)

        func makePipe(_ v: String, _ f: String?, blend: Bool = false, mrt: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v)
            d.fragmentFunction = f.flatMap { lib.makeFunction(name: $0) }
            if mrt {
                VoxelHybridGIPass.configureMRTPipeline(d)
            } else if blend && f != nil {
                VoxelHybridGIPass.configureTranslucentHDRPipeline(d)
            } else {
                if f != nil { d.colorAttachments[0].pixelFormat = .bgra8Unorm }
                d.depthAttachmentPixelFormat = .depth32Float
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }

        skyPipeline = try makePipe("voxelSkyVertex", "voxelSkyFragmentHDR", mrt: true)
        shadowPipeline = try makePipe("voxelShadowVertex", nil)
        shadowInstancedPipeline = try makePipe("voxelShadowInstancedVertex", nil)
        terrainPipeline = try makePipe("voxelTerrainVertex", "voxelTerrainFragmentHDR", mrt: true)
        waterPipeline = try makePipe("voxelTerrainVertex", "voxelWaterFragmentHDR", blend: true)
        opaquePipeline = try makePipe("voxelMainVertex", "voxelMainFragmentHDR", mrt: true)
        opaqueInstancedPipeline = try makePipe("voxelMainInstancedVertex", "voxelMainInstancedFragmentHDR", mrt: true)
        translucentPipeline = try makePipe("voxelMainVertex", "voxelTranslucentFragmentHDR", blend: true)
        translucentInstancedPipeline = try makePipe("voxelMainInstancedVertex", "voxelTranslucentInstancedFragmentHDR", blend: true)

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
        guard let sMap = device.makeTexture(descriptor: shDesc),
              let sStatic = device.makeTexture(descriptor: shDesc) else {
            throw ShadowLabError.setup("无法创建 Mini-Game 阴影贴图")
        }
        shadowMap = sMap
        staticShadowMap = sStatic

        super.init()
        preloadMeshes()
    }

    private func makeGPU(_ data: VoxelMeshData) -> MiniVoxelGPUMesh {
        let opPacked = VoxelQuadPacker.pack(data.opaqueVertices)
        let trPacked = VoxelQuadPacker.pack(data.translucentVertices)
        let opBuf: MTLBuffer? = opPacked.verts.isEmpty ? nil : opPacked.verts.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = trPacked.verts.isEmpty ? nil : trPacked.verts.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
        }
        let quads = max(opPacked.isIndexed ? opPacked.indexCount / 6 : 0, trPacked.isIndexed ? trPacked.indexCount / 6 : 0)
        if quads > maxQuadCount {
            maxQuadCount = quads
            sharedQuadIndexBuf = VoxelQuadIndexPool.sharedBuffer(device: device, quadCount: quads)
        }
        return MiniVoxelGPUMesh(opaqueBuffer: opBuf, opaqueCount: opPacked.indexCount, opaqueIndexed: opPacked.isIndexed,
                                translucentBuffer: trBuf, translucentCount: trPacked.indexCount, translucentIndexed: trPacked.isIndexed)
    }

    @inline(__always)
    private func drawMesh(
        _ enc: MTLRenderCommandEncoder,
        vertexCount: Int,
        indexed: Bool,
        indexBuffer: MTLBuffer?,
        instanceCount: Int = 1
    ) {
        if indexed, let idx = indexBuffer {
            enc.drawIndexedPrimitives(type: .triangle, indexCount: vertexCount, indexType: .uint32, indexBuffer: idx, indexBufferOffset: 0, instanceCount: instanceCount)
        } else {
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertexCount, instanceCount: instanceCount)
        }
    }

    private static func lightMatricesDiffer(_ a: simd_float4x4, _ b: simd_float4x4) -> Bool {
        let eps: Float = 1e-4
        return simd_length_squared(a.columns.0 - b.columns.0) > eps
            || simd_length_squared(a.columns.1 - b.columns.1) > eps
            || simd_length_squared(a.columns.2 - b.columns.2) > eps
            || simd_length_squared(a.columns.3 - b.columns.3) > eps
    }

    private func preloadMeshes() {
        for kind in VoxelTreeKind.allCases {
            meshLibrary["tree:\(kind)"] = makeGPU(VoxelSculptedLibrary.buildTree(kind: kind))
        }
        for flora in VoxelFloraKind.allCases {
            meshLibrary["flora:\(flora)"] = makeGPU(VoxelSculptedLibrary.buildFlora(kind: flora))
        }
        meshLibrary["cliffMeadow"] = makeGPU(VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: false))
        meshLibrary["cliffSky"] = makeGPU(VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: true))
        meshLibrary["waterfallGorge"] = makeGPU(VoxelSculptedLibrary.buildWaterfallGorge())
        meshLibrary["terraceStairsMeadow"] = makeGPU(VoxelSculptedLibrary.buildStoneTerraceStairs(isSky: false))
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
        meshLibrary["obsidianSpire"] = makeGPU(VoxelSculptedLibrary.buildObsidianSpireCluster())
        meshLibrary["ruinedPillar"] = makeGPU(VoxelSculptedLibrary.buildRuinedStonePillar())
        for v in 0...5 { meshLibrary["tuft:\(v)"] = makeGPU(VoxelSculptedLibrary.buildLushGrassFlowerTuft(variant: v)) }
        for st in 0...3 { meshLibrary["paver:\(st)"] = makeGPU(VoxelSculptedLibrary.buildSteppingPaverCluster(style: st)) }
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
        meshLibrary["contactShadow"] = makeGPU(VoxelSculptedLibrary.buildContactShadowDisc())
        // 3D VFX
        meshLibrary["fxBolt"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXBolt())
        meshLibrary["fxOrb"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXOrb())
        meshLibrary["fxSpark"] = makeGPU(VoxelSculptedLibrary.buildVoxelFXSparkCube())
        meshLibrary["fxShard"] = makeGPU(VoxelSculptedLibrary.buildFXCrystalShard())
        meshLibrary["fxFlameWisp"] = makeGPU(VoxelSculptedLibrary.buildFXFlameWisp())
        meshLibrary["fxFrostPlume"] = makeGPU(VoxelSculptedLibrary.buildFXFrostPlume())
        meshLibrary["fxStarCross"] = makeGPU(VoxelSculptedLibrary.buildFXStarCross())
        meshLibrary["fxRuneRing"] = makeGPU(VoxelSculptedLibrary.buildFXRuneRing())
        meshLibrary["fxPetalLeaf"] = makeGPU(VoxelSculptedLibrary.buildFXPetalLeaf())
        meshLibrary["fxPrismShard"] = makeGPU(VoxelSculptedLibrary.buildFXPrismShard())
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
        if heroMeshCache.count > 48 { heroMeshCache.removeAll() }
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

        func terrainZ(_ wx: Float, _ wy: Float) -> Float {
            self.arenaTerrainHeight(wx, wy)
        }
        func populateTerracedWoodland(
            palette: [String],
            floraPalette: [String],
            seed: Int,
            isSky: Bool,
            isVolcanic: Bool,
            skipFrontLeftCamp: Bool = false
        ) {
            if isSky {
                let islets: [(Float, Float, Float, Float, String)] = [
                    (-34.0, 12.0, 2.2, 0.56, palette[0 % palette.count]),
                    (34.0, 11.5, 3.2, 0.58, palette[1 % palette.count]),
                    (-22.0, 23.0, 4.0, 0.52, "tree:wisteria"),
                    (22.0, 23.5, 3.6, 0.54, palette[0 % palette.count]),
                    (-35.0, -5.0, -1.6, 0.44, palette[1 % palette.count]),
                    (35.0, -4.5, 1.8, 0.46, "tree:wisteria")
                ]
                for (i, iso) in islets.enumerated() {
                    addProp("islandBase", SIMD3(iso.0, iso.1, iso.2 - 0.18), yaw: 0, s: iso.3, emissive: 0, shadow: false)
                    addProp(iso.4, SIMD3(iso.0, iso.1 + 0.4, iso.2), yaw: Float(i) * 1.3, s: 0.36 + iso.3 * 0.10, emissive: 0, shadow: true)
                    addProp(i % 2 == 0 ? "flora:lupineSpires" : "flora:hedgerowMound", SIMD3(iso.0 - 1.4, iso.1 - 1.2, iso.2), yaw: Float(i), s: 0.30, emissive: 0, shadow: false)
                    addProp("flora:hangingVines", SIMD3(iso.0, iso.1 - iso.3 * 9.0, iso.2), yaw: 0, s: 0.38, emissive: 0, shadow: false)
                    if i % 2 == 0 {
                        addProp("skyWaterfall", SIMD3(iso.0 + 1.2, iso.1 - iso.3 * 8.6, iso.2), yaw: 0, s: 0.34, emissive: 0.28, shadow: false)
                    }
                    if i < 2 {
                        addProp("skyCrystal", SIMD3(iso.0 + (i == 0 ? 1.8 : -1.8), iso.1 + 1.2, iso.2), yaw: 0, s: 0.36, emissive: 0.65, shadow: true)
                    }
                }
                for (vx, vy, sc) in [(-18, -11.8, 0.38), (-9, -12.2, 0.40), (9, -12.2, 0.40), (18, -11.8, 0.38)] as [(Float, Float, Float)] {
                    addProp("flora:hangingVines", SIMD3(vx, vy, 0.0), yaw: 0, s: sc, emissive: 0, shadow: false)
                }
                return
            }
            if isVolcanic {
                let crags: [(Float, Float, Float)] = [
                    (-34.0, 14.5, 0.68), (-31.5, 22.5, 0.78), (-19.0, 26.0, 0.74), (19.0, 26.0, 0.76), (31.5, 22.5, 0.78), (34.0, 14.5, 0.68)
                ]
                for (i, c) in crags.enumerated() {
                    addProp("obsidianSpire", SIMD3(c.0, c.1, terrainZ(c.0, c.1) - 0.5), yaw: Float(i) * 1.15, s: c.2, emissive: 0.72, shadow: true)
                }
                for (px, py, sc) in [(-26.5, 19.0, 0.46), (26.5, 19.0, 0.46), (-32.5, 2.5, 0.40), (32.5, 2.5, 0.40)] as [(Float, Float, Float)] {
                    addProp("ruinedPillar", SIMD3(px, py, terrainZ(px, py) - 0.1), yaw: px * 0.1, s: sc, emissive: 0, shadow: true)
                }
                return
            }
            // Non-sky, non-volcanic meadow/garden/woodland: stepped forested cliffs + lush midground border + 38 overlapping trees!
            let bluffs: [(Float, Float, Float)] = [
                (-34.5, 13.5, 0.56), (-29.5, 18.8, 0.54), (-16.5, 19.2, 0.52), (-2.0, 18.5, 0.50),
                (14.5, 18.8, 0.54), (29.5, 18.2, 0.54), (34.5, 13.5, 0.56)
            ]
            for (i, bf) in bluffs.enumerated() {
                if skipFrontLeftCamp && bf.0 < -14.0 && bf.1 < 20.5 { continue }
                let bz = terrainZ(bf.0, bf.1)
                addProp("cliffMeadow", SIMD3(bf.0, bf.1, bz - 1.0), yaw: Float(i) * 1.15, s: bf.2, emissive: 0, shadow: true)
                addProp("flora:hangingVines", SIMD3(bf.0, bf.1 - 2.8 * bf.2, bz + 8.0 * bf.2), yaw: 0, s: 0.32, emissive: 0, shadow: false)
                // Crown bluff top with tree + hedgerow so zero bald green mesas appear!
                let topZ = bz - 1.0 + 13.2 * bf.2
                addProp(palette[(i + seed + 1) % palette.count], SIMD3(bf.0, bf.1 + 0.3, topZ), yaw: Float(i) * 1.9, s: 0.32, emissive: 0, shadow: true)
                addProp(i % 2 == 0 ? "flora:hedgerowMound" : "flora:lupineSpires", SIMD3(bf.0 + 1.0, bf.1 - 1.2, topZ - 0.1), yaw: Float(i), s: 0.28, emissive: 0, shadow: false)
            }
            let groves: [(Float, Float, Float)] = [
                // Closer mid-ground crisp framing row filling the void between road & rear ridge!
                (-22.8, 15.2, 0.36), (-13.5, 15.0, 0.34), (-4.5, 15.8, 0.38), (5.5, 15.5, 0.35), (14.8, 14.8, 0.36), (24.5, 15.2, 0.38),
                // Mid-rear terraced row
                (-36.0, 15.5, 0.44), (-30.8, 17.8, 0.36), (-25.0, 19.2, 0.40), (-18.8, 19.5, 0.34),
                (-12.2, 20.0, 0.40), (-5.8, 20.2, 0.35), (5.8, 20.2, 0.40), (12.4, 19.8, 0.34),
                (19.0, 19.4, 0.42), (25.2, 18.8, 0.36), (31.0, 17.4, 0.42), (36.2, 14.8, 0.38),
                // Towering upper ridge canopy row
                (-40.0, 23.0, 0.54), (-33.5, 24.5, 0.52), (-26.5, 25.8, 0.48), (-19.5, 26.8, 0.56),
                (-12.5, 27.2, 0.50), (-5.0, 27.0, 0.54), (4.5, 27.0, 0.52), (12.2, 27.0, 0.56),
                (19.8, 26.2, 0.48), (27.0, 25.4, 0.54), (33.8, 24.0, 0.50), (40.2, 22.0, 0.52),
                // Flanking side groves + corner overhang framing trees
                (-34.2, 8.2, 0.42), (-32.0, 3.6, 0.36), (-35.2, -1.8, 0.44), (-33.2, -8.8, 0.40),
                (34.2, 8.2, 0.42), (32.0, 3.6, 0.36), (35.2, -1.8, 0.44), (33.2, -8.8, 0.40)
            ]
            for (i, tr) in groves.enumerated() {
                if skipFrontLeftCamp && tr.0 < -12.5 && tr.1 < 20.5 && tr.1 > 8.5 { continue }
                let k = palette[(i + seed) % palette.count]
                addProp(k, SIMD3(tr.0, tr.1, terrainZ(tr.0, tr.1) - 0.1), yaw: Float(i) * 1.37, s: tr.2, emissive: 0, shadow: true)
            }
            let borders: [(Float, Float, String, Float)] = [
                (-30.0, -9.8, "flora:lupineSpires", 0.36), (-26.0, -11.0, "flora:hedgerowMound", 0.32),
                (-21.2, -11.8, "flora:lupineSpires", 0.29), (-16.0, -12.4, "flora:hedgerowMound", 0.27),
                (-10.0, -12.6, "flora:lupineSpires", 0.26), (10.0, -12.6, "flora:lupineSpires", 0.26),
                (16.0, -12.4, "flora:hedgerowMound", 0.27), (21.2, -11.8, "flora:lupineSpires", 0.29),
                (26.0, -11.0, "flora:hedgerowMound", 0.32), (30.0, -9.8, "flora:lupineSpires", 0.36),
                (-28.8, -4.5, "flora:hedgerowMound", 0.32), (-27.0, 4.2, "flora:lupineSpires", 0.30),
                (28.8, -4.5, "flora:hedgerowMound", 0.32), (27.0, 4.2, "flora:lupineSpires", 0.30),
                // Rich mid-ground botanical belt filling between the road & rear terrace!
                (-18.5, 11.8, "flora:hedgerowMound", 0.32), (-9.0, 12.2, "flora:lupineSpires", 0.30),
                (0.0, 12.4, "flora:hedgerowMound", 0.32), (9.0, 12.2, "flora:lupineSpires", 0.30), (18.5, 11.8, "flora:hedgerowMound", 0.32),
                (-12.5, 14.2, "flora:floweringShrub", 0.30), (-4.0, 14.0, "flora:wildflowerBed", 0.28),
                (3.5, 14.4, "flora:mossyLogMushroom", 0.30), (11.5, 14.0, "flora:hedgerowMound", 0.32),
                (19.5, 14.2, "flora:lupineSpires", 0.32), (26.0, 13.8, "flora:floweringShrub", 0.30)
            ]
            for (i, fl) in borders.enumerated() {
                if skipFrontLeftCamp && fl.0 < -14.0 && fl.1 > 4.0 && fl.1 < 14.0 { continue }
                let k = (i % 3 == 2 && !floraPalette.isEmpty) ? floraPalette[(i + seed) % floraPalette.count] : fl.2
                addProp(k, SIMD3(fl.0, fl.1, terrainZ(fl.0, fl.1)), yaw: Float(i) * 1.15, s: fl.3, emissive: 0, shadow: false)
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
            addProp("bossSanctum", SIMD3(12, 22, terrainZ(12, 22) - 0.3), yaw: -0.22, s: 0.72, emissive: 0.65)
            addProp("archFinal", SIMD3(-4, 15.5, terrainZ(-4, 15.5)), yaw: 0.12, s: 0.52, emissive: 0.35)
            addProp("parapetFinal", SIMD3(-17, 13.5, terrainZ(-17, 13.5)), yaw: 0.24, s: 0.42, emissive: 0.25)
            addProp("parapetFinal", SIMD3(22, 13.5, terrainZ(22, 13.5)), yaw: -0.26, s: 0.42, emissive: 0.25)
            addProp("obsidianSpire", SIMD3(-28, 16, terrainZ(-28, 16)), yaw: 0.4, s: 0.62, emissive: 0.65)
            addProp("obsidianSpire", SIMD3(29, 15.5, terrainZ(29, 15.5)), yaw: -0.4, s: 0.62, emissive: 0.65)
            addProp("ruinedPillar", SIMD3(-29, -9.5, terrainZ(-29, -9.5)), yaw: 0.3, s: 0.40)
            addProp("ruinedPillar", SIMD3(29, -9.5, terrainZ(29, -9.5)), yaw: -0.3, s: 0.40)
            addProp("bannerViolet", SIMD3(-14, 12.2, terrainZ(-14, 12.2)), s: 0.44, emissive: 0.28, animMode: 9, animPhase: 0.4)
            addProp("bannerCrimson", SIMD3(19, 12.2, terrainZ(19, 12.2)), s: 0.44, emissive: 0.28, animMode: 9, animPhase: 1.7)
            populateTerracedWoodland(palette: [], floraPalette: [], seed: 1, isSky: false, isVolcanic: true)
            addBrazier(screenX: 708, screenY: 484, flame: SIMD3(1.0, 0.56, 0.18), scale: 0.36)
            addBrazier(screenX: 1172, screenY: 500, flame: SIMD3(0.84, 0.46, 1.0), scale: 0.36)
            seedParticles(.ember, count: 28, tint: SIMD4(0.86, 0.56, 1.0, 1.0), size: 0.16)
            creatures.append(MiniVoxelCreature(motion: .glowDrift, meshKey: "fireflyCyan", anchor: SIMD3(0, 6, 4.0), radiusX: 18, radiusY: 6, bobAmp: 1.1, speed: 0.42, phase: 0.2, scale: 0.22, emissive: 1.3))

        case .campDefense:
            lightingMood = 1.0
            skyTop = SIMD3(0.28, 0.62, 0.90)
            skyHorizon = SIMD3(0.86, 0.92, 0.82)
            biomeBias = SIMD4(0.08, 0.08, 0.0, 0.0)
            hasWater = false
            // Fortified timber palisade wall + camp tent + watchtower elevated on left bluff!
            addProp("campPalisade", SIMD3(-22.5, 11.5, terrainZ(-22.5, 11.5)), yaw: 0.35, s: 0.58)
            addProp("watchtower", SIMD3(-27.0, 16.5, terrainZ(-27.0, 16.5)), yaw: 0.48, s: 0.56, emissive: 0.42)
            addProp("campTent", SIMD3(-17.5, 13.5, terrainZ(-17.5, 13.5)), yaw: 0.52, s: 0.42)
            addProp("campfire", SIMD3(-16.5, 4.5, 0), s: 0.38, emissive: 0.95)
            addProp("weaponRack", SIMD3(-20.2, 6.2, 0), yaw: 0.6, s: 0.36)
            addProp("bannerRed", SIMD3(-12.2, 10.6, terrainZ(-12.2, 10.6)), s: 0.42, animMode: 9, animPhase: 0.6)
            addProp("terraceStairsMeadow", SIMD3(-11.0, 14.5, terrainZ(-11.0, 14.5) - 0.3), yaw: -0.25, s: 0.58)
            addProp("waterfallGorge", SIMD3(18.5, 22.8, terrainZ(18.5, 22.8) - 0.6), s: 0.46, emissive: 0.30)
            // 6 carved 3D stepping stones along the packed-earth road (exact HUD alignment at z = 0!)
            for step in 1...6 {
                let cx = CGFloat(420 + (step - 1) * 132 + 66)
                let wp = AutoChessCombatProjection.screenToWorld(CGPoint(x: cx, y: 532), z: 0)
                steppingStoneWorlds.append(wp)
            }
            populateTerracedWoodland(
                palette: ["tree:ancientOak", "tree:wisteria", "tree:oak", "tree:birch", "tree:blossom", "tree:alpinePine"],
                floraPalette: ["flora:floweringShrub", "flora:wildflowerBed", "flora:berryBush", "flora:fernCluster"],
                seed: 2, isSky: false, isVolcanic: false, skipFrontLeftCamp: true
            )
            seedParticles(.petal, count: 24, tint: SIMD4(1.0, 0.94, 0.80, 1.0), size: 0.14)
            creatures.append(MiniVoxelCreature(motion: .soar, meshKey: "birdMeadow", anchor: SIMD3(4, 14, 11.5), radiusX: 16, radiusY: 5, bobAmp: 0.8, speed: 0.52, phase: 0.1, scale: 0.20, emissive: 0.15))
            creatures.append(MiniVoxelCreature(motion: .hop, meshKey: "bunny", anchor: SIMD3(6, 12, terrainZ(6, 12)), radiusX: 3.5, radiusY: 1.5, bobAmp: 0.45, speed: 0.65, phase: 1.2, scale: 0.22, emissive: 0.12))

        case .festivalRace(let finishX):
            lightingMood = 1.0
            skyTop = SIMD3(0.24, 0.60, 0.92)
            skyHorizon = SIMD3(0.86, 0.94, 0.84)
            biomeBias = SIMD4(0.06, 0.32, 0.0, 0.0)
            // Sculpted wooden festival finish arch aligned above the finish column (fully inside frame, z = 0!)
            let archWP = AutoChessCombatProjection.screenToWorld(CGPoint(x: CGFloat(min(1100, finishX)), y: 295), z: 0)
            addProp("raceFinishArch", SIMD3(archWP.x, archWP.y + 1.5, 0), s: 0.48, emissive: 0.34)
            addProp("bannerRed", SIMD3(-22, 13.5, terrainZ(-22, 13.5)), s: 0.44, animMode: 9, animPhase: 0.2)
            addProp("bannerBlue", SIMD3(-8, 15.0, terrainZ(-8, 15.0)), s: 0.44, animMode: 9, animPhase: 1.4)
            addProp("bannerGold", SIMD3(6, 15.0, terrainZ(6, 15.0)), s: 0.44, animMode: 9, animPhase: 2.3)
            addProp("bannerRed", SIMD3(28, 13.5, terrainZ(28, 13.5)), s: 0.44, animMode: 9, animPhase: 0.9)
            populateTerracedWoodland(
                palette: ["tree:blossom", "tree:wisteria", "tree:ancientOak", "tree:oak", "tree:birch"],
                floraPalette: ["flora:floweringShrub", "flora:wildflowerBed", "flora:fernCluster"],
                seed: 3, isSky: false, isVolcanic: false
            )
            seedParticles(.petal, count: 28, tint: SIMD4(1.0, 0.84, 0.90, 1.0), size: 0.15)
            creatures.append(MiniVoxelCreature(motion: .flutter, meshKey: "butterflyGold", anchor: SIMD3(-10, 12, 4.2), radiusX: 8, radiusY: 3, bobAmp: 0.9, speed: 0.95, phase: 0.4, scale: 0.20, emissive: 0.45))
            creatures.append(MiniVoxelCreature(motion: .flutter, meshKey: "butterflyPink", anchor: SIMD3(10, 12, 4.5), radiusX: 9, radiusY: 3, bobAmp: 0.8, speed: 0.85, phase: 2.1, scale: 0.20, emissive: 0.45))

        case .memoryGarden:
            lightingMood = 5.0 // Warm golden afternoon library garden
            skyTop = SIMD3(0.28, 0.48, 0.78)
            skyHorizon = SIMD3(0.96, 0.84, 0.66)
            biomeBias = SIMD4(0.18, 0.62, 0.0, 0.0)
            terrainTint = SIMD4(0.36, 0.30, 0.24, 0.22)
            addProp("shrine", SIMD3(-25, 16, terrainZ(-25, 16)), yaw: 0.42, s: 0.50, emissive: 0.45)
            addProp("crateOpen", SIMD3(23, 14, terrainZ(23, 14)), yaw: -0.45, s: 0.46, emissive: 0.85)
            addProp("lantern", SIMD3(-22, 6, 0), s: 0.38, emissive: 1.05)
            addProp("lantern", SIMD3(24, 6, 0), s: 0.38, emissive: 1.05)
            addProp("terraceStairsMeadow", SIMD3(0, 12.2, terrainZ(0, 12.2) - 0.3), s: 0.62)
            populateTerracedWoodland(
                palette: ["tree:blossom", "tree:wisteria", "tree:autumnMaple", "tree:ancientOak", "tree:birch"],
                floraPalette: ["flora:floweringShrub", "flora:autumnShrub", "flora:wildflowerBed"],
                seed: 4, isSky: false, isVolcanic: false
            )
            seedParticles(.petal, count: 26, tint: SIMD4(1.0, 0.88, 0.74, 1.0), size: 0.14)
            creatures.append(MiniVoxelCreature(motion: .glowDrift, meshKey: "fireflyWarm", anchor: SIMD3(0, 8, 5.2), radiusX: 20, radiusY: 5, bobAmp: 0.8, speed: 0.36, phase: 0.5, scale: 0.20, emissive: 1.25))

        case .arenaTournament:
            isSkyScene = true
            lightingMood = 8.0 // Sky Celestial Radiant!
            skyTop = SIMD3(0.18, 0.48, 0.86)
            skyHorizon = SIMD3(0.84, 0.92, 0.99)
            fogDensity = 0.0028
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
            populateTerracedWoodland(palette: ["tree:skySakura", "tree:skyGold"], floraPalette: ["flora:lupineSpires"], seed: 5, isSky: true, isVolcanic: false)
            creatures.append(MiniVoxelCreature(motion: .soar, meshKey: "birdSky", anchor: SIMD3(0, 12, 11.8), radiusX: 18, radiusY: 5, bobAmp: 0.9, speed: 0.46, phase: 0.7, scale: 0.20, emissive: 0.18))
            seedParticles(.petal, count: 22, tint: SIMD4(1.0, 0.94, 0.68, 1.0), size: 0.14)

        case .trialTower(let biome):
            rebuildTrialTowerBiome(biome, addProp: addProp, addBrazier: addBrazier, seedParticles: seedParticles, populateWoodland: populateTerracedWoodland)

        case .brawlColosseum:
            hasTerrain = false
            lightingMood = 3.0 // Dramatic volcanic chasm uplight
            skyTop = SIMD3(0.14, 0.06, 0.10)
            skyHorizon = SIMD3(0.64, 0.22, 0.10)
            fogDensity = 0.0052
            // Flanking obsidian cliffs & jagged volcanic spires framing the floating basalt pit!
            addProp("cliffMeadow", SIMD3(-30, 14, -6.2), yaw: 0.4, s: 0.78, shadow: false)
            addProp("cliffMeadow", SIMD3(30, 14, -6.2), yaw: -0.4, s: 0.78, shadow: false)
            addProp("obsidianSpire", SIMD3(-27.5, 16.5, -1.8), yaw: 0.5, s: 0.74, emissive: 0.82, shadow: false)
            addProp("obsidianSpire", SIMD3(27.5, 16.5, -1.8), yaw: -0.5, s: 0.74, emissive: 0.82, shadow: false)
            addProp("obsidianSpire", SIMD3(-15.5, 22.0, -3.5), yaw: 1.1, s: 0.68, emissive: 0.72, shadow: false)
            addProp("obsidianSpire", SIMD3(15.5, 22.0, -3.5), yaw: -1.1, s: 0.68, emissive: 0.72, shadow: false)
            addProp("brazier", SIMD3(-25.5, 11.2, 0.2), s: 0.42, emissive: 0.95, shadow: false)
            braziers.append(MiniVoxelBrazier(worldPos: SIMD3(-25.5, 11.2, 0.2), flameColor: SIMD3(1.0, 0.56, 0.16), scale: 0.42))
            addProp("brazier", SIMD3(25.5, 11.2, 0.2), s: 0.42, emissive: 0.95, shadow: false)
            braziers.append(MiniVoxelBrazier(worldPos: SIMD3(25.5, 11.2, 0.2), flameColor: SIMD3(1.0, 0.56, 0.16), scale: 0.42))
            addProp("cloud", SIMD3(-28, 20, -10.5), s: 1.5, shadow: false, cloud: true, animPhase: 0.1, tint: SIMD4(0.66, 0.28, 0.18, 1))
            addProp("cloud", SIMD3(26, 22, -12.0), s: 1.6, shadow: false, cloud: true, animPhase: 1.9, tint: SIMD4(0.58, 0.22, 0.18, 1))
            addProp("cloud", SIMD3(0, 26, -13.0), s: 1.8, shadow: false, cloud: true, animPhase: 3.1, tint: SIMD4(0.50, 0.18, 0.16, 1))
            seedParticles(.ember, count: 16, tint: SIMD4(1.0, 0.58, 0.20, 1.0), size: 0.18)
        }

        if hasTerrain {
            buildArenaTerrainAndMask()
        }

        // Dense variegated 3D grass/flower carpets & stepping pavers across non-volcanic mini-games & tower floors!
        let tuftVariants: [Int] = {
            switch preset {
            case .campDefense, .trialTower(.sunlitMeadow): return [0, 1, 5]
            case .festivalRace, .memoryGarden, .trialTower(.woodlandTrail): return [1, 0, 4]
            case .trialTower(.duskArena): return [2, 0, 5]
            case .trialTower(.deepWoods), .trialTower(.emeraldAbyss): return [5, 3, 0]
            case .arenaTournament, .trialTower(.sunlitArena): return [4, 1, 0]
            default: return []
            }
        }()
        let paverStyle: Int = {
            switch preset {
            case .bossSanctum, .trialTower(.moonlitRuins), .trialTower(.emberSanctum), .trialTower(.astralSanctum): return 2
            case .arenaTournament, .trialTower(.sunlitArena), .trialTower(.frostSanctum): return 3
            case .trialTower(.deepWoods), .trialTower(.emeraldAbyss): return 1
            default: return 0
            }
        }()
        if !tuftVariants.isEmpty {
            for i in 0..<30 {
                let fx = -34.0 + Float(i) * (68.0 / 29.0) + sin(Float(i) * 3.3) * 0.8
                let fy: Float = -10.4 - Float((i * 5) % 4) * 0.72
                if isSkyScene && hypot(fx / 30.0, (fy + 0.5) / 15.0) > 0.90 { continue }
                let tKey = "tuft:\(tuftVariants[i % tuftVariants.count])"
                addProp(tKey, SIMD3(fx, fy, terrainZ(fx, fy)), yaw: Float(i) * 1.37, s: 0.32 + Float(i % 4) * 0.04, emissive: 0, shadow: false)
            }
            for i in 0..<24 {
                let side: Float = i % 2 == 0 ? -1.0 : 1.0
                let fx = side * (23.8 + Float((i * 3) % 8) * 1.2)
                let fy = -6.5 + Float((i / 2) % 10) * 2.0
                if isSkyScene && hypot(fx / 30.0, (fy + 0.5) / 15.0) > 0.90 { continue }
                let tKey = "tuft:\(tuftVariants[(i + 1) % tuftVariants.count])"
                addProp(tKey, SIMD3(fx, fy, terrainZ(fx, fy)), yaw: Float(i) * 1.81, s: 0.32 + Float(i % 3) * 0.045, emissive: 0, shadow: false)
            }
            for i in 0..<22 {
                let fx = -28.0 + Float(i) * (56.0 / 21.0)
                let fy: Float = 10.6 + Float((i * 7) % 3) * 0.9
                if isSkyScene && hypot(fx / 30.0, (fy + 0.5) / 15.0) > 0.88 { continue }
                let tKey = "tuft:\(tuftVariants[(i + 2) % tuftVariants.count])"
                addProp(tKey, SIMD3(fx, fy, terrainZ(fx, fy)), yaw: Float(i) * 2.13, s: 0.30 + Float(i % 4) * 0.04, emissive: 0, shadow: false)
            }
        }
        if hasTerrain {
            for (px, py, sc) in [(-24.0, -9.2, 0.34), (-12.0, -10.2, 0.32), (12.0, -10.2, 0.32), (24.0, -9.2, 0.34), (-22.0, 9.8, 0.32), (22.0, 9.8, 0.32)] as [(Float, Float, Float)] {
                if isSkyScene && hypot(px / 30.0, (py + 0.5) / 15.0) > 0.90 { continue }
                addProp("paver:\(paverStyle)", SIMD3(px, py, terrainZ(px, py)), yaw: px * 0.25, s: sc, emissive: paverStyle == 2 ? 0.55 : 0, shadow: false)
            }
        }

        // Apply painterly warm-GI post-process while keeping crisp tilt-shift DOF across every mini-game & tower biome!
        let shaftCol: SIMD3<Float>
        let shaftInt: Float
        let bloomThr: Float
        let bloomSm: Float
        let bloomLg: Float
        let hazeAlpha: Float
        if lightingMood < 1.5 {
            shaftCol = SIMD3(1.0, 0.90, 0.68); shaftInt = 0.14
            bloomThr = 0.68; bloomSm = 0.32; bloomLg = 0.20; hazeAlpha = 0.14
        } else if lightingMood > 7.5 {
            shaftCol = SIMD3(1.0, 0.96, 0.84); shaftInt = 0.10
            bloomThr = 0.80; bloomSm = 0.22; bloomLg = 0.12; hazeAlpha = 0.12
        } else if lightingMood > 4.5 && lightingMood < 5.5 {
            shaftCol = SIMD3(1.0, 0.78, 0.44); shaftInt = 0.15
            bloomThr = 0.68; bloomSm = 0.32; bloomLg = 0.20; hazeAlpha = 0.15
        } else if lightingMood > 2.5 && lightingMood < 3.5 {
            shaftCol = SIMD3(1.0, 0.54, 0.26); shaftInt = 0.10
            bloomThr = 0.62; bloomSm = 0.36; bloomLg = 0.24; hazeAlpha = 0.15
        } else if lightingMood > 3.5 && lightingMood < 4.5 {
            shaftCol = SIMD3(0.76, 0.92, 1.0); shaftInt = 0.10
            bloomThr = 0.78; bloomSm = 0.22; bloomLg = 0.12; hazeAlpha = 0.13
        } else if lightingMood > 6.5 && lightingMood < 7.5 {
            shaftCol = SIMD3(0.56, 0.94, 0.76); shaftInt = 0.11
            bloomThr = 0.64; bloomSm = 0.34; bloomLg = 0.22; hazeAlpha = 0.14
        } else {
            shaftCol = SIMD3(0.78, 0.70, 1.0); shaftInt = 0.10
            bloomThr = 0.62; bloomSm = 0.36; bloomLg = 0.24; hazeAlpha = 0.15
        }
        postProcess.settings = MeadowPostProcess.Settings.voxelPainterly(
            haze: SIMD4(skyHorizon.x, skyHorizon.y, skyHorizon.z, hazeAlpha),
            shaftColor: shaftCol,
            shaftIntensity: shaftInt,
            focus: 0.54,
            clearHalfBand: 0.21,
            bloomThreshold: bloomThr,
            bloomSmall: bloomSm,
            bloomLarge: bloomLg
        )

        // Pre-build static GPU instanced batches once per mini-game / tower floor load!
        var opGroups: [String: [MiniVoxelDrawUniforms]] = [:]
        var shGroups: [String: [MiniVoxelDrawUniforms]] = [:]
        var trGroups: [String: [MiniVoxelDrawUniforms]] = [:]
        var clouds: [MiniVoxelProp] = []
        var wfAnchors: [SIMD3<Float>] = []
        for p in props {
            if p.meshKey == "waterfallGorge" {
                let c = p.model.columns.3
                wfAnchors.append(SIMD3(c.x, c.y - 1.2, max(0.2, c.z + 0.5)))
            } else if p.meshKey == "skyWaterfall" {
                let c = p.model.columns.3
                let sy = simd_length(SIMD3(p.model.columns.1.x, p.model.columns.1.y, p.model.columns.1.z))
                wfAnchors.append(SIMD3(c.x, c.y, c.z - sy * 15.0))
            }
            if p.isCloud { clouds.append(p); continue }
            guard let gpu = meshLibrary[p.meshKey] else { continue }
            let du = MiniVoxelDrawUniforms(
                model: p.model, normalMatrix: p.model, tint: p.tint,
                params: SIMD4(p.emissiveBoost, 1, 0, p.animPhase),
                animParams: SIMD4(p.animMode, 0, 0, 0)
            )
            if gpu.opaqueBuffer != nil && gpu.opaqueCount > 0 {
                opGroups[p.meshKey, default: []].append(du)
                if p.castsShadow { shGroups[p.meshKey, default: []].append(du) }
            }
            if gpu.translucentBuffer != nil && gpu.translucentCount > 0 {
                trGroups[p.meshKey, default: []].append(du)
            }
        }
        func makeBuf(_ arr: [MiniVoxelDrawUniforms]?) -> (MTLBuffer?, Int) {
            guard let arr, !arr.isEmpty else { return (nil, 0) }
            let b = arr.withUnsafeBytes { raw in
                device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
            }
            return (b, arr.count)
        }
        let allKeys = Set(opGroups.keys).union(trGroups.keys)
        var builtBatches: [StaticMiniBatch] = []
        builtBatches.reserveCapacity(allKeys.count)
        for key in allKeys {
            guard let gpu = meshLibrary[key] else { continue }
            let (ob, oc) = makeBuf(opGroups[key])
            let (sb, sc) = makeBuf(shGroups[key])
            let (tb, tc) = makeBuf(trGroups[key])
            builtBatches.append(StaticMiniBatch(gpu: gpu, opaqueBuffer: ob, opaqueCount: oc, shadowBuffer: sb, shadowCount: sc, translucentBuffer: tb, translucentCount: tc))
        }
        staticBatches = builtBatches
        staticShadowValid = false
        dynamicCloudProps = clouds
        waterfallSplashAnchors = wfAnchors
    }

    private func rebuildTrialTowerBiome(
        _ biome: TrialTowerBiome,
        addProp: (String, SIMD3<Float>, Float, Float, Float, Bool, Bool, Float, Float, SIMD4<Float>) -> Void,
        addBrazier: (CGFloat, CGFloat, SIMD3<Float>, Float) -> Void,
        seedParticles: (MiniVoxelParticle.Kind, Int, SIMD4<Float>, Float) -> Void,
        populateWoodland: ([String], [String], Int, Bool, Bool, Bool) -> Void
    ) {
        let p = addProp
        func place(_ key: String, _ pos: SIMD3<Float>, yaw: Float = 0, s: Float = 0.46, em: Float = 0.28, sh: Bool = true, cloud: Bool = false, anim: Float = 0, phase: Float = 0) {
            let z = pos.z == 0 ? arenaTerrainHeight(pos.x, pos.y) : pos.z
            p(key, SIMD3(pos.x, pos.y, z), yaw, s, em, sh, cloud, anim, phase, SIMD4(1, 1, 1, 1))
        }
        switch biome {
        case .sunlitMeadow:
            lightingMood = 1.0; skyTop = SIMD3(0.42, 0.64, 0.84); skyHorizon = SIMD3(0.92, 0.89, 0.78)
            biomeBias = SIMD4(0.05, 0.10, 0, 0)
            place("woodBridge", SIMD3(0, 15.5, 0), s: 0.56)
            place("campPalisade", SIMD3(-25, 10.5, 0), yaw: 0.3, s: 0.42)
            place("bannerRed", SIMD3(-15, 12.0, 0), s: 0.40, anim: 9, phase: 0.3)
            populateWoodland(["tree:ancientOak", "tree:wisteria", "tree:oak", "tree:birch", "tree:blossom"], ["flora:floweringShrub", "flora:wildflowerBed", "flora:berryBush"], 10, false, false, false)
            seedParticles(.petal, 24, SIMD4(1, 0.95, 0.82, 1), 0.14)
        case .woodlandTrail:
            lightingMood = 1.0; skyTop = SIMD3(0.26, 0.56, 0.86); skyHorizon = SIMD3(0.92, 0.86, 0.88)
            biomeBias = SIMD4(0.08, 0.72, 0, 0)
            place("waystone", SIMD3(0, 16.5, 0), s: 0.54, em: 0.65)
            for (lx, ly) in [(-12, 12.0), (12, 12.0), (-26, -8.8), (26, -8.8)] as [(Float, Float)] {
                place("lantern", SIMD3(lx, ly, 0), s: 0.36, em: 0.90)
            }
            populateWoodland(["tree:blossom", "tree:wisteria", "tree:willow", "tree:birch", "tree:skySakura"], ["flora:wildflowerBed", "flora:floweringShrub", "flora:mossyLogMushroom"], 11, false, false, false)
            seedParticles(.petal, 30, SIMD4(1, 0.80, 0.88, 1), 0.15)
        case .deepWoods:
            lightingMood = 7.0; skyTop = SIMD3(0.11, 0.23, 0.22); skyHorizon = SIMD3(0.24, 0.42, 0.38)
            terrainTint = SIMD4(0.12, 0.28, 0.22, 0.52)
            place("archMeadow", SIMD3(4, 15.5, 0), s: 0.54)
            place("ruinedPillar", SIMD3(-14, 13.5, 0), yaw: 0.3, s: 0.48)
            place("ruinedPillar", SIMD3(18, 12.8, 0), yaw: -0.4, s: 0.44)
            place("ruinedPillar", SIMD3(-28, -9.2, 0), yaw: 0.5, s: 0.42)
            place("ruinedPillar", SIMD3(28, -9.2, 0), yaw: -0.5, s: 0.42)
            populateWoodland(["tree:cypress", "tree:alpinePine", "tree:ancientOak", "tree:willow", "tree:wisteria"], ["flora:fernCluster", "flora:mossyLogMushroom"], 12, false, false, false)
            seedParticles(.ember, 28, SIMD4(0.56, 1.0, 0.76, 1), 0.16)
        case .sunlitArena:
            isSkyScene = true; lightingMood = 8.0; skyTop = SIMD3(0.32, 0.56, 0.82); skyHorizon = SIMD3(0.84, 0.90, 0.95)
            place("arenaDais", SIMD3(0, 0, -0.35), s: 0.66); place("archSky", SIMD3(0, 15, 0), s: 0.54)
            place("pillarSky", SIMD3(-16, 11.5, 0), s: 0.52); place("pillarSky", SIMD3(16, 11.5, 0), s: 0.52)
            place("skyCrystal", SIMD3(-22, 13.5, 0), s: 0.44, em: 0.85); place("skyCrystal", SIMD3(22, 13.5, 0), s: 0.44, em: 0.85)
            place("islandBase", SIMD3(0, -1, -5.6), s: 1.15, sh: false)
            place("cloud", SIMD3(-30, 16, -2.5), s: 1.15, sh: false, cloud: true, phase: 0.3)
            place("cloud", SIMD3(32, 18, -3.0), s: 1.25, sh: false, cloud: true, phase: 2.1)
            populateWoodland(["tree:skySakura", "tree:skyGold"], ["flora:lupineSpires"], 13, true, false, false)
            seedParticles(.petal, 22, SIMD4(1, 0.94, 0.72, 1), 0.14)
        case .duskArena:
            lightingMood = 5.0; skyTop = SIMD3(0.40, 0.30, 0.46); skyHorizon = SIMD3(0.90, 0.68, 0.50)
            biomeBias = SIMD4(0.86, 0.02, 0, 1.0)
            place("watchtower", SIMD3(-18, 16, 0), yaw: 0.35, s: 0.54); place("watchtower", SIMD3(20, 16, 0), yaw: -0.35, s: 0.54)
            place("campPalisade", SIMD3(-5, 13.8, 0), s: 0.50); place("campPalisade", SIMD3(7, 13.8, 0), s: 0.50)
            place("bannerRed", SIMD3(-11, 12.5, 0), s: 0.44, anim: 9, phase: 0.5)
            place("bannerGold", SIMD3(13, 12.5, 0), s: 0.44, anim: 9, phase: 1.8)
            populateWoodland(["tree:autumnMaple", "tree:autumnOak", "tree:birch", "tree:wisteria"], ["flora:autumnShrub", "flora:riverBoulders"], 14, false, false, false)
            seedParticles(.petal, 28, SIMD4(1, 0.68, 0.28, 1), 0.15)
        case .moonlitRuins:
            lightingMood = 2.0; skyTop = SIMD3(0.14, 0.17, 0.34); skyHorizon = SIMD3(0.28, 0.30, 0.48)
            isFinalRingStyle = true; terrainTint = SIMD4(0.18, 0.20, 0.30, 0.48)
            place("archFinal", SIMD3(0, 15.5, 0), s: 0.54); place("bossSanctum", SIMD3(14, 21, 0), yaw: -0.2, s: 0.62, em: 0.55)
            place("ruinedPillar", SIMD3(-18, 13.5, 0), s: 0.48); place("ruinedPillar", SIMD3(24, 13.5, 0), s: 0.46)
            place("obsidianSpire", SIMD3(-27, 15.5, 0), s: 0.58, em: 0.65); place("obsidianSpire", SIMD3(28, 16, 0), s: 0.58, em: 0.65)
            populateWoodland([], [], 15, false, true, false)
            addBrazier(688, 484, SIMD3(0.76, 0.56, 1.0), 0.34); addBrazier(1180, 500, SIMD3(0.76, 0.56, 1.0), 0.34)
            seedParticles(.star, 28, SIMD4(0.82, 0.78, 1.0, 1), 0.15)
        case .emeraldAbyss:
            lightingMood = 7.0; skyTop = SIMD3(0.10, 0.24, 0.22); skyHorizon = SIMD3(0.26, 0.46, 0.40)
            isFinalRingStyle = true; terrainTint = SIMD4(0.12, 0.32, 0.24, 0.54)
            place("shrine", SIMD3(12, 18, 0), s: 0.60, em: 0.55); place("archMeadow", SIMD3(-6, 15, 0), s: 0.52)
            place("ruinedPillar", SIMD3(-20, 13.5, 0), s: 0.48); place("ruinedPillar", SIMD3(24, 13.5, 0), s: 0.46)
            populateWoodland([], [], 16, false, true, false)
            addBrazier(688, 484, SIMD3(0.32, 1.0, 0.72), 0.34); addBrazier(1180, 500, SIMD3(0.32, 1.0, 0.72), 0.34)
            seedParticles(.ember, 28, SIMD4(0.42, 1.0, 0.76, 1), 0.16)
        case .emberSanctum:
            lightingMood = 3.0; skyTop = SIMD3(0.20, 0.13, 0.18); skyHorizon = SIMD3(0.56, 0.32, 0.26)
            isFinalRingStyle = true; biomeBias = SIMD4(0.2, 0, 0.35, 2.0); terrainTint = SIMD4(0.22, 0.12, 0.12, 0.58)
            place("bossSanctum", SIMD3(12, 21, 0), yaw: -0.2, s: 0.70, em: 0.85); place("parapetFinal", SIMD3(-16, 13.5, 0), s: 0.42)
            place("obsidianSpire", SIMD3(-27, 15, 0), s: 0.68, em: 0.85); place("obsidianSpire", SIMD3(28, 15.5, 0), s: 0.68, em: 0.85)
            populateWoodland([], [], 17, false, true, false)
            addBrazier(688, 484, SIMD3(1.0, 0.48, 0.12), 0.38); addBrazier(1180, 500, SIMD3(1.0, 0.48, 0.12), 0.38)
            seedParticles(.ember, 36, SIMD4(1.0, 0.56, 0.18, 1), 0.18)
        case .frostSanctum:
            isSkyScene = true; lightingMood = 4.0; skyTop = SIMD3(0.26, 0.42, 0.62); skyHorizon = SIMD3(0.76, 0.85, 0.93)
            terrainTint = SIMD4(0.56, 0.70, 0.86, 0.52)
            place("skyBastion", SIMD3(12, 21, 0), yaw: -0.2, s: 0.64, em: 0.65); place("skyCrystal", SIMD3(-18, 14, 0), s: 0.56, em: 0.95)
            place("skyCrystal", SIMD3(22, 14, 0), s: 0.52, em: 0.95); place("islandBase", SIMD3(0, -1, -5.6), s: 1.15, sh: false)
            place("cloud", SIMD3(-32, 18, -3.0), s: 1.2, sh: false, cloud: true, phase: 0.5)
            populateWoodland(["tree:skySakura", "tree:skyGold"], ["flora:lupineSpires"], 18, true, false, false)
            addBrazier(688, 484, SIMD3(0.45, 0.92, 1.0), 0.34); addBrazier(1180, 500, SIMD3(0.45, 0.92, 1.0), 0.34)
            seedParticles(.snow, 44, SIMD4(0.92, 0.98, 1.0, 1), 0.16)
        case .astralSanctum:
            lightingMood = 6.0; skyTop = SIMD3(0.14, 0.10, 0.30); skyHorizon = SIMD3(0.36, 0.28, 0.54)
            isFinalRingStyle = true; terrainTint = SIMD4(0.20, 0.14, 0.36, 0.60)
            place("skyBossSanctum", SIMD3(12, 21, 0), yaw: -0.2, s: 0.68, em: 0.90); place("bannerViolet", SIMD3(-12, 12.5, 0), s: 0.44, anim: 9, phase: 0.8)
            place("obsidianSpire", SIMD3(-26, 15, 0), s: 0.64, em: 0.85); place("obsidianSpire", SIMD3(27, 15, 0), s: 0.64, em: 0.85)
            populateWoodland([], [], 19, false, true, false)
            addBrazier(688, 484, SIMD3(0.88, 0.48, 1.0), 0.36); addBrazier(1180, 500, SIMD3(1.0, 0.84, 0.42), 0.36)
            seedParticles(.star, 38, SIMD4(0.92, 0.82, 1.0, 1), 0.18)
        }
    }

    /// Stepped terraced amphitheater heightfield (strictly z = 0 on playable center |wx|<=21.5, wy in [-8.0, 8.5]!).
    private func arenaTerrainHeight(_ wx: Float, _ wy: Float) -> Float {
        if isSkyScene { return 0.0 }
        if abs(wx) <= 21.5 && wy >= -8.0 && wy <= 8.5 { return 0.0 }
        let roadEase: Float = 1.0 - Self.smoothstep(7.0, 3.0, abs(wy + 1.8)) * 0.82
        let tier1Rear = Self.smoothstep(10.2, 12.4, wy) * 2.8
        let tier2Rear = Self.smoothstep(19.0, 22.5, wy) * 3.4
        let wave = sin(wx * 0.10 + 0.5) * 0.45 * Self.smoothstep(12.0, 17.5, wy)
        let sideTier1 = Self.smoothstep(23.0, 26.5, abs(wx)) * 2.2 * roadEase
        let sideTier2 = Self.smoothstep(31.5, 35.0, abs(wx)) * 2.0 * roadEase
        return tier1Rear + tier2Rear + wave + max(0, sideTier1 + sideTier2 - tier1Rear * 0.30)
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

        let gx = 72, gy = 48
        let dx: Float = spanX / Float(gx)
        let dy: Float = spanY / Float(gy)
        var verts: [MiniVoxelTerrainVertex] = []
        verts.reserveCapacity(gx * gy * 6)
        func pt(_ ix: Int, _ iy: Int) -> MiniVoxelTerrainVertex {
            let u = Float(ix) / Float(gx)
            let v = Float(iy) / Float(gy)
            let wx = minX + u * spanX
            let wy = minY + v * spanY
            let z = arenaTerrainHeight(wx, wy)
            let zl = arenaTerrainHeight(wx - dx, wy)
            let zr = arenaTerrainHeight(wx + dx, wy)
            let zd = arenaTerrainHeight(wx, wy - dy)
            let zu = arenaTerrainHeight(wx, wy + dy)
            let n = simd_normalize(SIMD3<Float>(-(zr - zl) / max(0.01, dx * 2.0), -(zu - zd) / max(0.01, dy * 2.0), 1.0))
            return MiniVoxelTerrainVertex(position: SIMD4(wx, wy, z, 0), normalExtra: SIMD4(n.x, n.y, n.z, 0), uvExtra: SIMD4(u, v, wx, wy))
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
        d.usage = [.renderTarget, .shaderRead]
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
        stateLock.lock()
        let curSnap = snapshot
        stateLock.unlock()
        if let s = curSnap, case .brawlColosseum = s.preset {
            let idle = s.effects.isEmpty && s.brawlMeteors.isEmpty && s.flyingMobs.isEmpty
                && s.cameraShake == .zero && s.brawlRing >= 0.999
            let desiredFPS = idle ? 15 : 30
            if view.preferredFramesPerSecond != desiredFPS { view.preferredFramesPerSecond = desiredFPS }
        } else if view.preferredFramesPerSecond != 30 {
            view.preferredFramesPerSecond = 30
        }
        guard inFlight.wait(timeout: .now()) == .success else { return }
        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let cmd = queue.makeCommandBuffer() else {
            inFlight.signal()
            return
        }
        let w = Int(view.drawableSize.width)
        let h = Int(view.drawableSize.height)
        guard w > 0, h > 0 else {
            inFlight.signal()
            return
        }
        let now = CACurrentMediaTime()
        let frameDt = Float(max(0.004, min(0.05, now - lastDrawTime)))
        lastDrawTime = now
        let elapsed = Float(now - startTime)
        do {
            try encodeFrame(command: cmd, finalPass: pass, width: w, height: h, time: elapsed, dt: frameDt, useSmoothing: true)
            let sem = inFlight
            cmd.addCompletedHandler { _ in sem.signal() }
            cmd.present(drawable)
            cmd.commit()
        } catch {
            inFlight.signal()
            // Keep UI alive if a transient frame fails
        }
    }

    private func ensureFXStagingBuffer(slot: Int, neededCount: Int) -> MTLBuffer? {
        let cap = max(neededCount, 256)
        if let existing = fxStagingBuffers[slot], fxStagingCaps[slot] >= cap {
            return existing
        }
        let allocCap = max(cap, fxStagingCaps[slot] * 2)
        let buf = device.makeBuffer(length: allocCap * MemoryLayout<MiniVoxelDrawUniforms>.stride, options: .storageModeShared)
        fxStagingBuffers[slot] = buf
        fxStagingCaps[slot] = allocCap
        return buf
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
        var dynOpaqueGroups: [String: [MiniVoxelDrawUniforms]] = [:]
        var dynTransGroups: [String: [MiniVoxelDrawUniforms]] = [:]
        func addDynFX(_ key: String, _ u: MiniVoxelDrawUniforms, opaque: Bool = true, translucent: Bool = true, transParamsY: Float? = nil) {
            guard let gpu = meshLibrary[key] else { return }
            if opaque && gpu.opaqueCount > 0 {
                dynOpaqueGroups[key, default: []].append(u)
            }
            if translucent && gpu.translucentCount > 0 {
                var tu = u
                if let py = transParamsY { tu.params.y = py }
                dynTransGroups[key, default: []].append(tu)
            }
        }

        // Dynamic cloud props only (all static props drawn via pre-built instanced batches!)
        for p in dynamicCloudProps {
            guard let gpu = meshLibrary[p.meshKey] else { continue }
            let m = Self.translation(SIMD3(sin(time * 0.35 + p.cloudPhase) * 1.8, 0, cos(time * 0.28 + p.cloudPhase) * 0.3)) * p.model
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
            opaqueDraws.append((islandGPU, MiniVoxelDrawUniforms(model: im, normalMatrix: im, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.32, 0, 0, 0)), false))
            if r < 0.995 {
                // Crumbling glowing rubble chunks around shrinking edge
                for i in 0..<8 {
                    let seed = Float(i) * 2.13
                    let cycle = (time * (0.85 + Float(i % 3) * 0.2) + seed).truncatingRemainder(dividingBy: 1.0)
                    let ang = seed * 3.1 + floor(time * 0.85 + seed) * 1.4
                    let x = cos(ang) * r * 28.0
                    let y = -1.6 + sin(ang) * r * 19.0
                    let z = snap.brawlFloatZ - cycle * cycle * 12.0
                    let cm = Self.translation(SIMD3(x, y, z)) * Self.rotationZ(time * 4.0 + seed) * Self.rotationX(cycle * 5.0) * Self.scale(0.42 * (1.0 - cycle * 0.4))
                    let col: SIMD4<Float> = cycle < 0.35 ? SIMD4(1.0, 0.56, 0.16, 1) : SIMD4(0.55, 0.42, 0.34, 1)
                    addDynFX(cycle < 0.35 ? "fxFlameWisp" : "fxPrismShard", MiniVoxelDrawUniforms(model: cm, normalMatrix: cm, tint: col, params: SIMD4(cycle < 0.35 ? 1.15 : 0.45, 0, 0, 0)), transParamsY: -2.0)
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

        // Live 3D Brazier Flame Tongues (real sculpted flame wisps above every brazier!)
        for (bi, br) in braziers.enumerated() {
            for f in 0..<4 {
                let seed = Float(bi * 7 + f) * 1.9
                let age = (time * (1.6 + Float(f % 3) * 0.35) + seed).truncatingRemainder(dividingBy: 1.0)
                let fx = br.worldPos.x + sin(age * 9.0 + seed) * 0.38
                let fy = br.worldPos.y + cos(age * 7.0 + seed) * 0.28
                let fz = br.worldPos.z + br.scale * 10.6 + age * 2.1
                let sc = (1.15 - age * 0.65) * br.scale * 2.4
                let fm = Self.translation(SIMD3(fx, fy, fz)) * Self.rotationZ(time * 3.5 + seed) * Self.scale(sc)
                let col: SIMD3<Float> = age < 0.35 ? SIMD3(1.0, 0.94, 0.72) : br.flameColor
                addDynFX("fxFlameWisp", MiniVoxelDrawUniforms(model: fm, normalMatrix: fm, tint: SIMD4(col, 1.0 - age * 0.5), params: SIMD4(1.30, 0, 0, 0)), transParamsY: -2.0)
            }
        }
        // Theme-matched sculpted ambient particles (snowflakes/ice feathers, embers, curled petals, stardust!)
        for (pi, pt) in particles.enumerated() {
            let x: Float, y: Float, z: Float
            let pKey: String
            let pEm: Float
            let pScale: Float
            let pRot: simd_float4x4
            switch pt.kind {
            case .snow:
                let cycle = (time * pt.speed * 2.6 + pt.phase).truncatingRemainder(dividingBy: 18.0)
                x = pt.basePos.x + sin(time * 0.9 + pt.phase) * 2.4
                y = pt.basePos.y
                z = 17.5 - cycle
                pKey = (pi % 3 == 0) ? "fxFrostPlume" : "fxStarCross"
                pEm = 0.95
                pScale = pt.size * 2.1
                pRot = Self.rotationZ(time * 1.4 + pt.phase) * Self.rotationX(sin(time * 1.8 + pt.phase) * 0.5)
            case .ember:
                let cycle = (time * pt.speed * 2.8 + pt.phase).truncatingRemainder(dividingBy: 16.0)
                x = pt.basePos.x + sin(time * 1.2 + pt.phase) * 1.8
                y = pt.basePos.y
                z = 0.5 + cycle
                pKey = "fxFlameWisp"
                pEm = 1.15
                pScale = pt.size * 2.2
                pRot = Self.rotationZ(time * 2.0 + pt.phase)
            case .petal:
                let cycle = (time * pt.speed * 3.4 + pt.phase).truncatingRemainder(dividingBy: 56.0)
                x = -28.0 + cycle
                y = pt.basePos.y + sin(time * 1.5 + pt.phase) * 2.0
                z = pt.basePos.z + sin(time * 2.2 + pt.phase) * 0.8
                pKey = "fxPetalLeaf"
                pEm = 0.15
                pScale = pt.size * 2.6
                pRot = Self.rotationZ(time * 1.8 + pt.phase) * Self.rotationX(time * 1.4 + pt.phase) * Self.rotationY(sin(time * 2.2 + pt.phase) * 0.8)
            case .star:
                x = pt.basePos.x + sin(time * 0.6 + pt.phase) * 1.4
                y = pt.basePos.y
                z = pt.basePos.z + cos(time * 1.1 + pt.phase) * 0.9
                pKey = "fxStarCross"
                pEm = 1.05
                pScale = pt.size * 2.2
                pRot = Self.rotationZ(time * 1.8 + pt.phase)
            }
            let pm = Self.translation(SIMD3(x, y, z)) * pRot * Self.scale(pScale)
            addDynFX(pKey, MiniVoxelDrawUniforms(model: pm, normalMatrix: pm, tint: pt.tint, params: SIMD4(pEm, 0, 0, 0)), transParamsY: -2.0)
        }
        // Waterfall splash & mist droplets
        for (wi, anc) in waterfallSplashAnchors.enumerated() {
            for di in 0..<5 {
                let ph = Float(wi * 5 + di) * 1.37
                let cyc = (time * (0.95 + Float(di % 3) * 0.22) + ph).truncatingRemainder(dividingBy: 1.0)
                let spreadX = sin(ph * 3.1) * (1.2 + cyc * 1.8)
                let spreadY = -0.35 - cyc * 1.4
                let dz = sin(cyc * Float.pi) * (1.3 + Float(di % 2) * 0.5)
                let envA = sin(cyc * Float.pi)
                let sm = Self.translation(SIMD3(anc.x + spreadX, anc.y + spreadY, anc.z + dz)) * Self.rotationZ(time * 2.2 + ph) * Self.scale(0.28 + envA * 0.16)
                addDynFX("fxStarCross", MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(0.86, 0.98, 1.0, 0.72 * envA), params: SIMD4(0.85, 0, 0, 0)), opaque: false, translucent: true, transParamsY: -2.0)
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
            if h.alive {
                // Soft dark contact shadow grounding hero boots
                let csScale = h.scale * 1.45 * max(0.55, 1.0 - h.hopOffset * 0.12)
                let csm = Self.translation(SIMD3(wp.x, wp.y, 0.05)) * Self.scale3(csScale, csScale * 0.85, 1.0)
                addDynFX("contactShadow", MiniVoxelDrawUniforms(model: csm, normalMatrix: csm, tint: SIMD4(0.14, 0.18, 0.28, 0.85), params: SIMD4(0.0, -1.0, 0, 0)), opaque: false, translucent: true, transParamsY: -1.0)

                if (h.style.archetype == .knight || h.style.archetype == .paladin) && h.actionProgress > 0.24 && h.actionProgress < 0.58 {
                    let hasNearSlash = snap.effects.contains { fx in
                        if case .slashArc = fx.style {
                            let fwp = AutoChessCombatProjection.screenToWorld(fx.screenPos, z: 0)
                            return simd_distance(fwp, wp) < 6.0
                        }
                        return false
                    }
                    if !hasNearSlash {
                        let sk = (h.actionProgress - 0.24) / 0.34
                        let fadeS = sin(sk * Float.pi)
                        let fDir = SIMD2<Float>(sin(yaw), -cos(yaw))
                        let sm = Self.translation(SIMD3(wp.x + fDir.x * 2.2, wp.y + fDir.y * 2.2, h.hopOffset + 1.8))
                            * Self.rotationZ(yaw - Float.pi * 0.5 + (sk - 0.5) * 1.25)
                            * Self.rotationX(0.30)
                            * Self.scale(h.scale * 1.25)
                        let sTint: SIMD3<Float> = (h.style.archetype == .paladin) ? SIMD3(1.0, 0.90, 0.52) : SIMD3(0.76, 0.94, 1.0)
                        addDynFX("fxSlashArc", MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(sTint, fadeS * 0.58), params: SIMD4(0.90, -2.0, 0, 0)), transParamsY: -2.0)
                    }
                }
                let hwAura = VoxelHeroWeaponAura.particles(style: h.style, time: time, phase: h.animPhase, actionProgress: h.actionProgress)
                if !hwAura.isEmpty {
                    let heroBase = Self.translation(SIMD3(wp.x, wp.y, h.hopOffset)) * Self.rotationZ(yaw) * Self.rotationX(h.tiltAngle)
                    for p in hwAura {
                        let fxKey: String
                        switch p.shape {
                        case .flameWisp: fxKey = "fxFlameWisp"
                        case .frostPlume: fxKey = "fxFrostPlume"
                        case .starCross: fxKey = "fxStarCross"
                        case .runeRing: fxKey = "fxRuneRing"
                        case .petalLeaf: fxKey = "fxPetalLeaf"
                        case .prismShard: fxKey = "fxPrismShard"
                        }
                        let pm = heroBase
                            * Self.translation(p.localOffset * h.scale)
                            * Self.rotationZ(p.rotEuler.z)
                            * Self.rotationY(p.rotEuler.y)
                            * Self.rotationX(p.rotEuler.x)
                            * Self.scale3(p.scale.x * h.scale, p.scale.y * h.scale, p.scale.z * h.scale)
                        let u = MiniVoxelDrawUniforms(model: pm, normalMatrix: pm, tint: p.tint, params: SIMD4(p.emissive, 0, 0, 0))
                        addDynFX(fxKey, u, opaque: true, translucent: p.translucent, transParamsY: -2.0)
                    }
                }
            }
            if h.hasCrown, let crownGPU = meshLibrary["crown"] {
                let cz = h.hopOffset + h.scale * 24.5 + sin(time * 3.4) * 0.25
                let cm = Self.translation(SIMD3(wp.x, wp.y, cz)) * Self.rotationZ(time * 1.4) * Self.scale(h.scale * 0.72)
                opaqueDraws.append((crownGPU, MiniVoxelDrawUniforms(model: cm, normalMatrix: cm, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.75, 0, 0, 0)), false))
            }
            if let rc = h.ringColor {
                let rm = Self.translation(SIMD3(wp.x, wp.y, 0.08)) * Self.scale3(h.scale * 0.85, h.scale * 0.85, 0.26)
                addDynFX("fxShockRing", MiniVoxelDrawUniforms(model: rm, normalMatrix: rm, tint: rc, params: SIMD4(0.95, -2.0, 0, 0)), transParamsY: -2.0)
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

            // Soft dark contact shadow grounding monster/boss
            let isHovering = (mon.species == "frostPhoenix" || mon.species == "stingWasp" || mon.species == "shadowOwl")
            let csScale = effectiveScale * (mon.isBoss ? 2.45 : 1.50) * (isHovering ? 0.65 : 1.0) * max(0.50, 1.0 - mon.hopOffset * 0.08)
            let csAlpha: Float = isHovering ? 0.55 : 0.85
            let csm = Self.translation(SIMD3(wp.x, wp.y, 0.05)) * Self.scale3(csScale, csScale * 0.85, 1.0)
            addDynFX("contactShadow", MiniVoxelDrawUniforms(model: csm, normalMatrix: csm, tint: SIMD4(0.14, 0.18, 0.28, csAlpha), params: SIMD4(0.0, -1.0, 0, 0)), opaque: false, translucent: true, transParamsY: -1.0)

            let auraParticles = VoxelCreatureAura.particles(for: mon.species, isBoss: mon.isBoss, time: time, phase: mon.animPhase)
            if !auraParticles.isEmpty {
                let actorBase = Self.translation(SIMD3(wp.x, wp.y, mon.hopOffset)) * Self.rotationZ(yaw)
                for p in auraParticles {
                    let fxKey: String
                    switch p.shape {
                    case .flameWisp: fxKey = "fxFlameWisp"
                    case .frostPlume: fxKey = "fxFrostPlume"
                    case .starCross: fxKey = "fxStarCross"
                    case .runeRing: fxKey = "fxRuneRing"
                    case .petalLeaf: fxKey = "fxPetalLeaf"
                    case .prismShard: fxKey = "fxPrismShard"
                    }
                    let pm = actorBase
                        * Self.translation(p.localOffset * effectiveScale)
                        * Self.rotationZ(p.rotEuler.z)
                        * Self.rotationY(p.rotEuler.y)
                        * Self.rotationX(p.rotEuler.x)
                        * Self.scale3(p.scale.x * effectiveScale, p.scale.y * effectiveScale, p.scale.z * effectiveScale)
                    let u = MiniVoxelDrawUniforms(model: pm, normalMatrix: pm, tint: p.tint, params: SIMD4(p.emissive, 0, 0, 0))
                    addDynFX(fxKey, u, opaque: true, translucent: p.translucent, transParamsY: -2.0)
                }
            }

            if mon.auraKind > 0 {
                let col: SIMD4<Float> = mon.auraKind == 1 ? SIMD4(0.76, 0.42, 1.0, 0.85) : (mon.auraKind == 2 ? SIMD4(1.0, 0.36, 0.16, 0.90) : SIMD4(0.32, 0.95, 1.0, 0.88))
                let rm = Self.translation(SIMD3(wp.x, wp.y, 0.12)) * Self.rotationZ(time * 2.4 + mon.animPhase) * Self.scale3(effectiveScale * 1.15, effectiveScale * 1.15, 0.32)
                addDynFX("fxShockRing", MiniVoxelDrawUniforms(model: rm, normalMatrix: rm, tint: col, params: SIMD4(1.25, -2.0, 0, 0)), transParamsY: -2.0)
            }

            if mon.shieldActive {
                let shieldCenter = SIMD3<Float>(wp.x, wp.y, mon.hopOffset + effectiveScale * (profile.heightVoxels * 0.50))
                let sScale = mon.shieldScale * (mon.isBoss ? profile.bossShieldMultiplier : 1.0)
                let sm = Self.translation(shieldCenter) * Self.scale(sScale)
                addDynFX("shieldShell", MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: mon.shieldTint, params: SIMD4(0.32, 0, mon.shieldFlash, 0)), opaque: false, translucent: true)
                let r1 = Self.translation(shieldCenter) * Self.rotationX(0.46) * Self.rotationZ(time * 0.85) * Self.scale(sScale * 0.94)
                let r2 = Self.translation(shieldCenter) * Self.rotationY(0.58) * Self.rotationZ(-time * 0.65 + 1.2) * Self.scale(sScale * 1.00)
                addDynFX("shieldRing", MiniVoxelDrawUniforms(model: r1, normalMatrix: r1, tint: mon.shieldTint, params: SIMD4(0.80, 0, mon.shieldFlash, 0)), opaque: true, translucent: true, transParamsY: -2.0)
                addDynFX("shieldRing", MiniVoxelDrawUniforms(model: r2, normalMatrix: r2, tint: SIMD4(1.0, 0.95, 0.72, 1.0), params: SIMD4(0.70, 0, mon.shieldFlash, 0)), opaque: true, translucent: true, transParamsY: -2.0)
            }
        }

        // Monster Brawl 3D Spinning Power-Up Items
        for it in snap.brawlItems {
            guard let gpu = meshLibrary["item:\(it.kind)"] else { continue }
            let wp = AutoChessCombatProjection.screenToWorld(it.screenPos, z: 0)
            let im = Self.translation(SIMD3(wp.x, wp.y, 1.8 + it.bobOffset)) * Self.rotationZ(time * 2.2) * Self.scale(0.24 * it.popScale)
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: im, normalMatrix: im, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.55, 0, 0, 0)), true))
            let rm = Self.translation(SIMD3(wp.x, wp.y, 0.14)) * Self.scale3(0.24 * it.popScale, 0.24 * it.popScale, 0.24)
            addDynFX("fxShockRing", MiniVoxelDrawUniforms(model: rm, normalMatrix: rm, tint: SIMD4(it.tint, 0.78), params: SIMD4(1.2, -2.0, 0, 0)), transParamsY: -2.0)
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
        for fm in snap.flyingMobs {
            let gpu = monsterGPU(fm.species, isBoss: false)
            let wpFrom = AutoChessCombatProjection.screenToWorld(fm.from, z: 0)
            let wpTo = AutoChessCombatProjection.screenToWorld(fm.to, z: 0)
            let curXY = wpFrom + (wpTo - wpFrom) * fm.progress
            let curZ = sin(fm.progress * Float.pi) * fm.arcWorldZ + 0.6
            let m = Self.translation(SIMD3(curXY.x, curXY.y, curZ)) * Self.rotationZ(fm.spinAngle * 0.7) * Self.rotationY(fm.spinAngle) * Self.scale(fm.scale)
            opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.28, 0, 0.22 * sin(fm.progress * Float.pi), 0)), false))
            for step in 1...4 {
                let st = max(0, fm.progress - Float(step) * 0.055)
                let tXY = wpFrom + (wpTo - wpFrom) * st
                let tZ = sin(st * Float.pi) * fm.arcWorldZ + 0.6
                let sm = Self.translation(SIMD3(tXY.x, tXY.y, tZ)) * Self.scale(0.42 - Float(step) * 0.06)
                addDynFX(step % 2 == 0 ? "fxStarCross" : "fxSpark", MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(1.0, 0.80, 0.26, 1), params: SIMD4(1.25, 0, 0, 0)), transParamsY: -2.0)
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
            let m = Self.translation(SIMD3(curXY.x, curXY.y, curZ)) * Self.rotationZ(yaw) * Self.rotationX(pitch) * Self.scale(pj.scale * 1.15)
            addDynFX(pj.isOrb ? "fxOrb" : "fxBolt", MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(pj.tint, 1), params: SIMD4(1.40, 0, 0, 0)), transParamsY: -2.0)
        }

        // 3D Boss Loot Orbs
        for lo in snap.lootOrbs {
            let wp = AutoChessCombatProjection.screenToWorld(lo.screenPos, z: 0)
            let om = Self.translation(SIMD3(wp.x, wp.y, lo.worldZ)) * Self.scale(0.32 * lo.scale)
            addDynFX("fxOrb", MiniVoxelDrawUniforms(model: om, normalMatrix: om, tint: SIMD4(lo.tint, 1), params: SIMD4(1.30, 0, 0, 0)), transParamsY: -2.0)
            if lo.settled {
                let pm = Self.translation(SIMD3(wp.x, wp.y, 0.05)) * Self.rotationZ(time * 1.8) * Self.scale3(0.24, 0.24, 0.65)
                addDynFX("fxPillar", MiniVoxelDrawUniforms(model: pm, normalMatrix: pm, tint: SIMD4(lo.tint, 0.42), params: SIMD4(1.2, -2.0, 0, 0)), transParamsY: -2.0)
            }
        }

        // Unified 3D Combat Effects (all routed through instanced FX groups!)
        for fx in snap.effects {
            let wp = AutoChessCombatProjection.screenToWorld(fx.screenPos, z: 0)
            let k = max(0, min(1, fx.progress))
            let fade = max(0, 1.0 - k)
            switch fx.style {
            case .slashArc(let dir):
                let yaw: Float = dir >= 0 ? 0.0 : Float.pi
                let m = Self.translation(SIMD3(wp.x, wp.y, fx.worldZ)) * Self.rotationZ(yaw + (k - 0.5) * 0.6 * dir) * Self.scale(fx.scale * (0.45 + k * 0.25))
                addDynFX("fxSlashArc", MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.92), params: SIMD4(1.35, -2.0, 0, 0)), transParamsY: -2.0)
            case .shockRing:
                let sc = fx.scale * (0.28 + k * 0.85)
                let m = Self.translation(SIMD3(wp.x, wp.y, 0.14 + k * 0.25)) * Self.scale3(sc, sc * 0.85, 0.28)
                addDynFX("fxShockRing", MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.92), params: SIMD4(1.25, -2.0, 0, 0)), transParamsY: -2.0)
            case .pillar:
                let sc = fx.scale * (0.38 - k * 0.10)
                let h = fx.scale * (0.45 + sin(k * Float.pi) * 0.35)
                let m = Self.translation(SIMD3(wp.x, wp.y, 0.05)) * Self.rotationZ(time * 2.5) * Self.scale3(sc, sc, h)
                addDynFX("fxPillar", MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.82), params: SIMD4(1.35, -2.0, 0, 0)), transParamsY: -2.0)
            case .burstSparks:
                for si in 0..<8 {
                    let ang = Float(si) * (Float.pi * 2.0 / 8.0) + fx.scale
                    let dist = 0.5 + k * 4.2 * fx.scale
                    let zOff = fx.worldZ + sin(k * Float.pi) * 2.2
                    let sm = Self.translation(SIMD3(wp.x + cos(ang) * dist, wp.y + sin(ang) * dist * 0.7, zOff)) * Self.rotationZ(ang + k * 4.0) * Self.scale(max(0.10, 0.42 * fade * fx.scale))
                    addDynFX(si % 2 == 0 ? "fxStarCross" : "fxSpark", MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(fx.tint, 1), params: SIMD4(1.35, 0, 0, 0)), transParamsY: -2.0)
                }
            case .barrierWall:
                let m = Self.translation(SIMD3(wp.x, wp.y, 0.1)) * Self.scale(fx.scale * (0.42 + sin(k * Float.pi) * 0.08))
                addDynFX("fxShieldWall", MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.82), params: SIMD4(1.25, -2.0, 0, 0)), transParamsY: -2.0)
            case .breathCone(let dir):
                let isFrost = fx.tint.z > fx.tint.x + 0.15
                let plumeKey = isFrost ? "fxFrostPlume" : "fxFlameWisp"
                for si in 0..<12 {
                    let spread = (Float(si % 4) - 1.5) * 0.65
                    let reach = (k * 12.0 + Float(si) * 0.6) * fx.scale
                    let bx = wp.x + dir * reach
                    let by = wp.y + spread * (0.5 + k * 2.0)
                    let bz = fx.worldZ + sin(Float(si) + time * 10.0) * 0.75
                    let sm = Self.translation(SIMD3(bx, by, bz)) * Self.rotationZ(dir > 0 ? -Float.pi * 0.5 : Float.pi * 0.5) * Self.rotationX(1.15) * Self.scale(max(0.18, (0.52 + k * 0.30) * fade))
                    addDynFX(si % 3 == 0 ? "fxStarCross" : plumeKey, MiniVoxelDrawUniforms(model: sm, normalMatrix: sm, tint: SIMD4(fx.tint, fade), params: SIMD4(1.30, 0, 0, 0)), transParamsY: -2.0)
                }
            case .vineErupt:
                if let gpu = meshLibrary["fxVineErupt"] {
                    let m = Self.translation(SIMD3(wp.x, wp.y, 0.0)) * Self.scale3(fx.scale * 0.42, fx.scale * 0.42, fx.scale * 0.50 * sin(k * Float.pi))
                    opaqueDraws.append((gpu, MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, 1), params: SIMD4(0.45, 0, 0, 0)), true))
                }
            case .ringOutBeam(let angle):
                let m = Self.translation(SIMD3(wp.x, wp.y, 1.5)) * Self.rotationZ(angle) * Self.rotationX(Float.pi * 0.5) * Self.scale3(0.30 * fade, 0.30 * fade, 1.55 * (0.4 + k * 0.9))
                addDynFX("fxPillar", MiniVoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(fx.tint, fade * 0.68), params: SIMD4(1.15, -2.0, 0, 0)), transParamsY: -2.0)
            case .dangerZone(let fill):
                let m1 = Self.translation(SIMD3(wp.x, wp.y, 0.14)) * Self.scale3(fx.scale * 0.82, fx.scale * 0.72, 0.24)
                let m2 = Self.translation(SIMD3(wp.x, wp.y, 0.18)) * Self.scale3(fx.scale * 0.82 * fill, fx.scale * 0.72 * fill, 0.24)
                addDynFX("fxShockRing", MiniVoxelDrawUniforms(model: m1, normalMatrix: m1, tint: SIMD4(1.0, 0.24, 0.12, 0.82), params: SIMD4(1.3, -2.0, 0, 0)), transParamsY: -2.0)
                addDynFX("fxShockRing", MiniVoxelDrawUniforms(model: m2, normalMatrix: m2, tint: SIMD4(1.0, 0.68, 0.20, 0.56), params: SIMD4(1.3, -2.0, 0, 0)), transParamsY: -2.0)
            }
        }

        // Pack dynamic FX batches into double-buffered GPU staging buffer for hardware instancing!
        var totalFXInst = 0
        for (_, list) in dynOpaqueGroups { totalFXInst += list.count }
        for (_, list) in dynTransGroups { totalFXInst += list.count }
        let fxSlot = fxStagingSlot
        fxStagingSlot = (fxStagingSlot + 1) & 1
        let fxStagingBuf = totalFXInst > 0 ? ensureFXStagingBuffer(slot: fxSlot, neededCount: totalFXInst) : nil
        var fxWriteIdx = 0
        let fxStride = MemoryLayout<MiniVoxelDrawUniforms>.stride
        func packFX(_ groups: [String: [MiniVoxelDrawUniforms]]) -> [(MiniVoxelGPUMesh, Int, Int)] {
            guard let buf = fxStagingBuf else { return [] }
            let basePtr = buf.contents().assumingMemoryBound(to: MiniVoxelDrawUniforms.self)
            var out: [(MiniVoxelGPUMesh, Int, Int)] = []
            out.reserveCapacity(groups.count)
            for (key, list) in groups {
                guard let gpu = meshLibrary[key], !list.isEmpty else { continue }
                let byteOffset = fxWriteIdx * fxStride
                list.withUnsafeBufferPointer { src in
                    if let addr = src.baseAddress {
                        (basePtr + fxWriteIdx).update(from: addr, count: list.count)
                    }
                }
                out.append((gpu, byteOffset, list.count))
                fxWriteIdx += list.count
            }
            return out
        }
        let dynOpaqueBatches = packFX(dynOpaqueGroups)
        let dynTransBatches = packFX(dynTransGroups)

        // 1. Static Shadow Map Cache + Blit + Dynamic Actor Shadow Pass (1024×1024 indexed quads!)
        let idxBuf = sharedQuadIndexBuf
        let lightVP = lightProj * lightView
        let needStaticShadow = !staticShadowValid || Self.lightMatricesDiffer(lightVP, staticShadowLightVP)
        lastStaticShadowRebuilt = needStaticShadow
        lastPerfLogSummary = "batches=\(staticBatches.count) fx=\(dynOpaqueBatches.count)+\(dynTransBatches.count) inst=\(totalFXInst) staticSh=\(needStaticShadow ? 1 : 0)"
        if needStaticShadow {
            let stPass = MTLRenderPassDescriptor()
            stPass.depthAttachment.texture = staticShadowMap
            stPass.depthAttachment.loadAction = .clear
            stPass.depthAttachment.storeAction = .store
            stPass.depthAttachment.clearDepth = 1.0
            if let stEnc = command.makeRenderCommandEncoder(descriptor: stPass) {
                stEnc.setDepthStencilState(depthStateWrite)
                stEnc.setCullMode(.back)
                stEnc.setFrontFacing(.counterClockwise)
                stEnc.setVertexBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
                stEnc.setRenderPipelineState(shadowInstancedPipeline)
                for b in staticBatches {
                    guard let vbuf = b.gpu.opaqueBuffer, b.gpu.opaqueCount > 0, let sbuf = b.shadowBuffer, b.shadowCount > 0 else { continue }
                    stEnc.setVertexBuffer(vbuf, offset: 0, index: 0)
                    stEnc.setVertexBuffer(sbuf, offset: 0, index: 2)
                    drawMesh(stEnc, vertexCount: b.gpu.opaqueCount, indexed: b.gpu.opaqueIndexed, indexBuffer: idxBuf, instanceCount: b.shadowCount)
                }
                stEnc.endEncoding()
            }
            staticShadowValid = true
            staticShadowLightVP = lightVP
        }
        if let blit = command.makeBlitCommandEncoder() {
            blit.copy(from: staticShadowMap, sourceSlice: 0, sourceLevel: 0,
                      sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                      sourceSize: MTLSize(width: shadowSize, height: shadowSize, depth: 1),
                      to: shadowMap, destinationSlice: 0, destinationLevel: 0,
                      destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
            blit.endEncoding()
        }
        let shPass = MTLRenderPassDescriptor()
        shPass.depthAttachment.texture = shadowMap
        shPass.depthAttachment.loadAction = .load
        shPass.depthAttachment.storeAction = .store
        if let shEnc = command.makeRenderCommandEncoder(descriptor: shPass) {
            shEnc.setDepthStencilState(depthStateWrite)
            shEnc.setCullMode(.back)
            shEnc.setFrontFacing(.counterClockwise)
            shEnc.setVertexBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
            shEnc.setRenderPipelineState(shadowPipeline)
            for (gpu, var u, castShadow) in opaqueDraws where castShadow {
                guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
                drawMesh(shEnc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf)
            }
            shEnc.endEncoding()
        }

        // 2. Opaque Linear HDR MRT Pass (0.85× internal res) -> Hybrid GI -> Translucent HDR -> Fast ACES + Tilt-Shift!
        let intW = max(16, (Int((Float(width) * renderScale).rounded()) / 2) * 2)
        let intH = max(16, (Int((Float(height) * renderScale).rounded()) / 2) * 2)
        let depthTex = try ensureMainDepth(width: intW, height: intH)
        let mainPass = try hybridGI.opaqueRenderPassDescriptor(depthTexture: depthTex)
        let giMood = VoxelGIUniforms.moodSunAndExposure(lightingMood)
        let giU = VoxelGIUniforms(
            viewProj: viewProj,
            invViewProj: simd_inverse(viewProj),
            lightViewProj: lightVP,
            cameraPos: SIMD4(AutoChessCombatProjection.eye, fogDensity),
            sunDirTime: SIMD4(sunDir, time),
            sunColorStrength: SIMD4(giMood.sunLinear, giMood.godRay),
            skyTop: SIMD4(VoxelGIUniforms.linearizeSRGB(skyTop), 68.0),
            skyHorizon: SIMD4(VoxelGIUniforms.linearizeSRGB(skyHorizon), lightingMood),
            giParams: SIMD4(giMood.giBounce, 0.85, giMood.exposure, 0),
            texSize: SIMD4(Float(intW), Float(intH), Float(max(8, (intW + 3) / 4)), Float(max(8, (intH + 3) / 4)))
        )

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

        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)
        enc.setRenderPipelineState(opaqueInstancedPipeline)
        for b in staticBatches {
            guard let vbuf = b.gpu.opaqueBuffer, b.gpu.opaqueCount > 0, let obuf = b.opaqueBuffer, b.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(vbuf, offset: 0, index: 0)
            enc.setVertexBuffer(obuf, offset: 0, index: 2)
            enc.setFragmentBuffer(obuf, offset: 0, index: 2)
            drawMesh(enc, vertexCount: b.gpu.opaqueCount, indexed: b.gpu.opaqueIndexed, indexBuffer: idxBuf, instanceCount: b.opaqueCount)
        }
        if let fxStagingBuf {
            for (gpu, offset, count) in dynOpaqueBatches {
                guard let vbuf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                enc.setVertexBuffer(vbuf, offset: 0, index: 0)
                enc.setVertexBuffer(fxStagingBuf, offset: offset, index: 2)
                enc.setFragmentBuffer(fxStagingBuf, offset: offset, index: 2)
                drawMesh(enc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf, instanceCount: count)
            }
        }

        enc.setRenderPipelineState(opaquePipeline)
        for (gpu, var u, _) in opaqueDraws {
            guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
            drawMesh(enc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf)
        }

        enc.endEncoding()

        hybridGI.encodeGIPasses(command: command, depthTexture: depthTex, shadowMap: shadowMap, uniforms: giU)

        let trPass = hybridGI.translucentRenderPassDescriptor(depthTexture: depthTex)
        if let trEnc = command.makeRenderCommandEncoder(descriptor: trPass) {
            trEnc.setDepthStencilState(depthStateReadOnly)
            trEnc.setCullMode(.back)
            trEnc.setFrontFacing(.counterClockwise)
            trEnc.setVertexBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
            trEnc.setFragmentBytes(&frameU, length: MemoryLayout<MiniVoxelFrameUniforms>.stride, index: 1)
            trEnc.setFragmentTexture(shadowMap, index: 0)
            trEnc.setRenderPipelineState(translucentInstancedPipeline)
            for b in staticBatches {
                guard let vbuf = b.gpu.translucentBuffer, b.gpu.translucentCount > 0, let tbuf = b.translucentBuffer, b.translucentCount > 0 else { continue }
                trEnc.setVertexBuffer(vbuf, offset: 0, index: 0)
                trEnc.setVertexBuffer(tbuf, offset: 0, index: 2)
                trEnc.setFragmentBuffer(tbuf, offset: 0, index: 2)
                drawMesh(trEnc, vertexCount: b.gpu.translucentCount, indexed: b.gpu.translucentIndexed, indexBuffer: idxBuf, instanceCount: b.translucentCount)
            }
            if let fxStagingBuf {
                for (gpu, offset, count) in dynTransBatches {
                    guard let vbuf = gpu.translucentBuffer, gpu.translucentCount > 0 else { continue }
                    trEnc.setVertexBuffer(vbuf, offset: 0, index: 0)
                    trEnc.setVertexBuffer(fxStagingBuf, offset: offset, index: 2)
                    trEnc.setFragmentBuffer(fxStagingBuf, offset: offset, index: 2)
                    drawMesh(trEnc, vertexCount: gpu.translucentCount, indexed: gpu.translucentIndexed, indexBuffer: idxBuf, instanceCount: count)
                }
            }
            trEnc.setRenderPipelineState(translucentPipeline)
            for (gpu, var u) in transDraws {
                guard let buf = gpu.translucentBuffer, gpu.translucentCount > 0 else { continue }
                trEnc.setVertexBuffer(buf, offset: 0, index: 0)
                trEnc.setVertexBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
                trEnc.setFragmentBytes(&u, length: MemoryLayout<MiniVoxelDrawUniforms>.stride, index: 2)
                drawMesh(trEnc, vertexCount: gpu.translucentCount, indexed: gpu.translucentIndexed, indexBuffer: idxBuf)
            }
            trEnc.endEncoding()
        }

        try hybridGI.encodeFastPostComposite(
            command: command,
            finalPass: finalPass,
            outputWidth: width,
            outputHeight: height,
            depthTexture: depthTex,
            uniforms: giU,
            postSettings: postProcess.settings,
            time: time,
            applyPostProcess: true
        )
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
        let gpuMs = max(0, (cmd.gpuEndTime - cmd.gpuStartTime) * 1000.0)
        print(String(format: "[VoxelPerf] MiniGame(%@) GPU: %.2f ms (%@)", activePreset.signature, gpuMs, lastPerfLogSummary))

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }

        if ProcessInfo.processInfo.environment["VOXEL_PERF_WARM"] == "1",
           let warmCmd = queue.makeCommandBuffer() {
            let warmPass = MTLRenderPassDescriptor()
            warmPass.colorAttachments[0].texture = target
            try? encodeFrame(command: warmCmd, finalPass: warmPass, width: width, height: height, time: time, useSmoothing: false)
            warmCmd.commit()
            warmCmd.waitUntilCompleted()
            let warmMs = max(0, (warmCmd.gpuEndTime - warmCmd.gpuStartTime) * 1000.0)
            print(String(format: "[VoxelPerfWarm] MiniGame(%@) GPU: %.2f ms (%@)", activePreset.signature, warmMs, lastPerfLogSummary))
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
        mtk.presentsWithTransaction = false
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
            monsters: [MiniGameVoxelMonster(id: "boss", species: "ruinDragon", screenPos: CGPoint(x: 915, y: 558), scale: 0.50, isBoss: true, shieldActive: true, shieldScale: 0.50, actionProgress: 0.3)],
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
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "ruinDragon", screenPos: CGPoint(x: 900, y: 548), scale: 0.50, isBoss: true, shieldActive: true, shieldScale: 0.48)],
            effects: [MiniGameVoxelFX(id: "b1", style: .breathCone(dir: -1), screenPos: CGPoint(x: 780, y: 430), worldZ: 2.8, progress: 0.38, tint: SIMD3(1, 0.42, 0.12), scale: 1.0)]
        ), time: 1.6), "08_tower_f08_ember.png")

        // 09 Trial Tower Floor 9 (Glacial Frost Sanctum + Falling 3D Snow!)
        save(MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: MiniGameVoxelSnapshot(
            preset: .trialTower(.frostSanctum),
            heroes: [MiniGameVoxelHero(id: "t1", style: h1, screenPos: CGPoint(x: 350, y: 505)), MiniGameVoxelHero(id: "t2", style: h3, screenPos: CGPoint(x: 250, y: 465), actionProgress: 0.45)],
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "frostPhoenix", screenPos: CGPoint(x: 872, y: 538), scale: 0.46, isBoss: true, shieldActive: true, shieldTint: SIMD4(0.45, 0.92, 1.0, 0.85), shieldScale: 0.46)]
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
            monsters: [MiniGameVoxelMonster(id: "tm1", species: "eclipseBehemoth", screenPos: CGPoint(x: 900, y: 548), scale: 0.52, isBoss: true, shieldActive: true, shieldTint: SIMD4(0.76, 0.42, 1.0, 0.85), shieldScale: 0.50)]
        ), time: 1.6), "12_tower_f10_astral.png")

        exit(0)
    }
}
