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
}

struct VoxelCombatCrateActor: Equatable {
    let screenPos: CGPoint
    let bobOffset: Float
    let wiggleAngle: Float
    let scale: Float
}

struct VoxelCombatSceneSnapshot: Equatable {
    let theme: MeadowMapTheme
    let stage: Int
    let kind: AutoChessBattleKind
    let laneCount: Int
    let teamIndices: [Int]
    let heroes: [VoxelCombatHeroActor]
    let monsters: [VoxelCombatMonsterActor]
    let crate: VoxelCombatCrateActor?
    let showdownChestPos: CGPoint?

    var arenaSignature: String {
        "\(theme.rawValue):\(stage % 4):\(kind.rawValue):L\(laneCount):T\(teamIndices.map(String.init).joined(separator: ","))"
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
    var params: SIMD4<Float>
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
}

private struct VoxelCombatCreature {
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

// MARK: - Heroic Telephoto 3D Battle Camera (0.00px Ground Alignment with SwiftUI HUD)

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

    private var terrainBuffer: MTLBuffer?
    private var terrainVertexCount = 0
    private var terrainMaskTexture: MTLTexture?
    private var terrainUniforms = VoxelCombatTerrainUniforms(biomeParams: .zero, bossPoints: (.zero, .zero, .zero, .zero))
    private var arenaProps: [VoxelCombatProp] = []
    private var ambientCreatures: [VoxelCombatCreature] = []
    private var builtArenaSig = ""
    private var snapshot = VoxelCombatSceneSnapshot(
        theme: .meadow, stage: 1, kind: .standardWave, laneCount: 1, teamIndices: [0],
        heroes: [], monsters: [], crate: nil, showdownChestPos: nil
    )

    private var paused = false
    private var elapsed: Float = 0
    private var lastFrameTime = CACurrentMediaTime()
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
        for flora in [VoxelFloraKind.floweringShrub, .autumnShrub, .berryBush, .fernCluster, .wildflowerBed, .riverBoulders] {
            meshLibrary["flora:\(flora)"] = makeGPU(VoxelSculptedLibrary.buildFlora(kind: flora))
        }
        meshLibrary["cliffMeadow"] = makeGPU(VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: false))
        meshLibrary["islandBase"] = makeGPU(VoxelSculptedLibrary.buildFloatingIslandBase())
        meshLibrary["skyWaterfall"] = makeGPU(VoxelSculptedLibrary.buildSkyWaterfallRibbon())
        meshLibrary["skyCrystal"] = makeGPU(VoxelSculptedLibrary.buildSkyCrystalCluster())
        meshLibrary["cloud"] = makeGPU(VoxelSculptedLibrary.buildCloudCluster())
        meshLibrary["pillarMeadow"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerPillar(isSky: false))
        meshLibrary["pillarSky"] = makeGPU(VoxelSculptedLibrary.buildCombatDividerPillar(isSky: true))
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
        meshLibrary["fireflyWarm"] = makeGPU(VoxelSculptedLibrary.buildAmbientFirefly(hex: 0xFFE680))
        meshLibrary["fireflyCyan"] = makeGPU(VoxelSculptedLibrary.buildAmbientFirefly(hex: 0x80F4FF))
    }

    private func heroGPU(_ style: VoxelHeroStyle) -> VoxelCombatGPUMesh {
        stateLock.lock()
        if let hit = heroMeshCache[style] { stateLock.unlock(); return hit }
        stateLock.unlock()
        let gpu = makeGPU(VoxelSculptedLibrary.buildSculptedHero(style: style))
        stateLock.lock()
        heroMeshCache[style] = gpu
        stateLock.unlock()
        return gpu
    }

    private func monsterGPU(_ species: String, isBoss: Bool) -> VoxelCombatGPUMesh {
        stateLock.lock()
        if isBoss, let hit = bossMeshCache[species] { stateLock.unlock(); return hit }
        if !isBoss, let hit = monsterMeshCache[species] { stateLock.unlock(); return hit }
        stateLock.unlock()
        let data = isBoss ? VoxelSculptedLibrary.buildSculptedBoss(species: species) : VoxelSculptedLibrary.buildSculptedMonster(species: species)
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
        let isSky = snap.theme == .skyIsland
        let phase = Float(snap.stage * 3 + (isSky ? 7 : 1)) * 0.71
        let minX: Float = -48, maxX: Float = 48
        let minY: Float = -24, maxY: Float = 38
        let spanX = maxX - minX, spanY = maxY - minY

        // 1. 512×384 terrainMask (R=road/arena stone path, G=plaza terrace, B=0, A=island silhouette)
        let maskW = 512, maskH = 384
        var maskBytes = [UInt8](repeating: 0, count: maskW * maskH * 4)
        for my in 0..<maskH {
            let v = Float(my) / Float(maskH - 1)
            let wy = minY + v * spanY
            for mx in 0..<maskW {
                let u = Float(mx) / Float(maskW - 1)
                let wx = minX + u * spanX
                let dArena = hypot(wx / 29.0, (wy + 1.5) / 14.5)
                let plazaCov = Self.smoothstep(1.06, 0.72, dArena)
                let roadCov = Self.smoothstep(1.22, 0.90, abs(wy + 1.5) / 10.5) * Self.smoothstep(34.0, 26.0, abs(wx)) * 0.65
                let iAlpha: Float = isSky ? Self.smoothstep(1.08, 0.86, hypot(wx / 32.0, (wy - 0.5) / 18.5)) : 1.0
                let idx = (my * maskW + mx) * 4
                maskBytes[idx]     = UInt8(max(0, min(255, Int((roadCov * 255).rounded()))))
                maskBytes[idx + 1] = UInt8(max(0, min(255, Int((plazaCov * 255).rounded()))))
                maskBytes[idx + 2] = 0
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

        // 2. Smooth arena ground mesh (flat combat plane z=0, gentle scenic rise behind treeline y > 13)
        let gx = 48, gy = 36
        var verts: [VoxelCombatTerrainVertex] = []
        verts.reserveCapacity(gx * gy * 6)
        func tz(_ wx: Float, _ wy: Float) -> Float {
            if isSky { return 0 }
            let back = Self.smoothstep(12.5, 34.0, wy) * 3.2
            let side = Self.smoothstep(29.0, 44.0, abs(wx)) * 1.4
            return back + side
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

        // 3. Backline scenery props (never occluding fighters!)
        var props: [VoxelCombatProp] = []
        if isSky {
            props.append(VoxelCombatProp(meshKey: "islandBase", model: Self.translation(SIMD3(0, 0, -0.35)) * Self.scale3(2.9, 1.65, 0.85), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
            for wx: Float in [-26, 26] {
                props.append(VoxelCombatProp(meshKey: "skyWaterfall", model: Self.translation(SIMD3(wx, -16.5, 0)) * Self.scale(0.45), isCloud: false, cloudPhase: 0, emissiveBoost: 0.25, castsShadow: false))
            }
            for (idx, cx) in ([-34, -22, 0, 22, 34] as [Float]).enumerated() {
                props.append(VoxelCombatProp(meshKey: "cloud", model: Self.translation(SIMD3(cx, idx % 2 == 0 ? 22 : -18, -5.5)) * Self.scale(1.15), isCloud: true, cloudPhase: Float(idx) * 1.3, emissiveBoost: 0, castsShadow: false))
            }
            for (i, tx) in ([-24, -14, -4, 6, 16, 24] as [Float]).enumerated() {
                let k = i % 2 == 0 ? "tree:skyGold" : "tree:skySakura"
                props.append(VoxelCombatProp(meshKey: k, model: Self.translation(SIMD3(tx, 14.5 + Float(i % 2) * 2.0, 0)) * Self.rotationZ(Float(i) * 1.1) * Self.scale(0.36), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            for sx: Float in [-19, 19] {
                props.append(VoxelCombatProp(meshKey: "skyCrystal", model: Self.translation(SIMD3(sx, 11.5, 0)) * Self.scale(0.32), isCloud: false, cloudPhase: 0, emissiveBoost: 0.45, castsShadow: true))
            }
        } else {
            // Northern cliff bluffs & lush multi-biome treeline framing the clearing
            for (i, bx) in ([-30, -14, 14, 30] as [Float]).enumerated() {
                props.append(VoxelCombatProp(meshKey: "cliffMeadow", model: Self.translation(SIMD3(bx, 22.5 + Float(i % 2) * 2.5, tz(bx, 23) - 0.8)) * Self.rotationZ(Float(i) * 0.9) * Self.scale3(0.65, 0.55, 0.55), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            let treeOrder = ["tree:ancientOak", "tree:alpinePine", "tree:autumnMaple", "tree:birch", "tree:blossom", "tree:oak", "tree:cypress"]
            for i in 0..<15 {
                let frac = Float(i) / 14.0
                let tx = -34.0 + frac * 68.0
                let ty: Float = 13.5 + Float((i * 7) % 5) * 1.8
                let k = treeOrder[i % treeOrder.count]
                let sc: Float = (k == "tree:ancientOak" || k == "tree:alpinePine") ? 0.42 : 0.34
                props.append(VoxelCombatProp(meshKey: k, model: Self.translation(SIMD3(tx, ty, tz(tx, ty))) * Self.rotationZ(Float(i) * 1.4) * Self.scale(sc), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            for sx: Float in [-32, -29, 29, 32] {
                let k = abs(sx) > 30 ? "tree:oak" : "flora:floweringShrub"
                props.append(VoxelCombatProp(meshKey: k, model: Self.translation(SIMD3(sx, -2.0 + (sx > 0 ? 1.5 : -1.0), tz(sx, 0))) * Self.scale(k.hasPrefix("tree:") ? 0.38 : 0.28), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            for i in 0..<12 {
                let fx = -27.0 + Float(i) / 11.0 * 54.0
                let fy: Float = 10.5 + Float(i % 3) * 1.2
                let fk = i % 3 == 0 ? "flora:wildflowerBed" : (i % 2 == 0 ? "flora:fernCluster" : "flora:berryBush")
                props.append(VoxelCombatProp(meshKey: fk, model: Self.translation(SIMD3(fx, fy, tz(fx, fy))) * Self.scale(0.24), isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
            }
        }

        // Flanking warm arena braziers
        for bx: Float in [-26.5, 26.5] {
            props.append(VoxelCombatProp(meshKey: "brazier", model: Self.translation(SIMD3(bx, 9.5, 0)) * Self.scale(0.28), isCloud: false, cloudPhase: 0, emissiveBoost: 0.55, castsShadow: true))
        }

        // Real 3D sculpted divider walls & rune pillars for 2-team / 3-team standard waves!
        if snap.kind == .standardWave && snap.laneCount >= 2 {
            let pKey = isSky ? "pillarSky" : "pillarMeadow"
            for divIdx in 0..<(snap.laneCount - 1) {
                for step in 0..<5 {
                    let sy: CGFloat = 342.0 + CGFloat(step) * 65.0
                    let sx = AutoChessBattleChoreographer.dividerX(index: divIdx, laneCount: snap.laneCount, atY: sy)
                    let wp = AutoChessCombatProjection.screenToWorld(CGPoint(x: sx, y: sy), z: 0)
                    let isEnd = step == 0 || step == 4
                    let pScale: Float = isEnd ? 0.28 : 0.20
                    props.append(VoxelCombatProp(meshKey: pKey, model: Self.translation(SIMD3(wp.x, wp.y, 0)) * Self.scale3(pScale, pScale, isEnd ? 0.32 : 0.20), isCloud: false, cloudPhase: 0, emissiveBoost: 0.35, castsShadow: true))
                    if step == 2 {
                        props.append(VoxelCombatProp(meshKey: "brazier", model: Self.translation(SIMD3(wp.x, wp.y + 0.6, 0)) * Self.scale(0.22), isCloud: false, cloudPhase: 0, emissiveBoost: 0.60, castsShadow: true))
                    }
                }
            }
        }

        // 4. Subtle animated ambient wildlife around the arena perimeter
        var creatures: [VoxelCombatCreature] = []
        let birdKey = isSky ? "birdSky" : "birdMeadow"
        for i in 0..<4 {
            let side: Float = i % 2 == 0 ? -1.0 : 1.0
            creatures.append(VoxelCombatCreature(
                meshKey: birdKey,
                anchor: SIMD3(side * 12.0, 14.0 + Float(i) * 2.5, 11.5 + Float(i % 2) * 2.5),
                radiusX: 11.0, radiusY: 4.5, bobAmp: 0.45,
                speed: 0.42 + Float(i) * 0.08, phase: Float(i) * 1.57,
                scale: 0.18, emissive: 0
            ))
        }
        let bKeys = ["butterflyGold", "butterflyPink", "butterflyBlue"]
        for i in 0..<4 {
            let fx = -20.0 + Float(i) * 13.0
            creatures.append(VoxelCombatCreature(
                meshKey: bKeys[i % bKeys.count],
                anchor: SIMD3(fx, 10.5, 2.2),
                radiusX: 2.2, radiusY: 1.5, bobAmp: 0.55,
                speed: 1.45 + Float(i) * 0.2, phase: Float(i) * 1.9,
                scale: 0.20, emissive: 0
            ))
        }
        let ffKey = isSky ? "fireflyCyan" : "fireflyWarm"
        for i in 0..<5 {
            let fx = -24.0 + Float(i) * 12.0
            creatures.append(VoxelCombatCreature(
                meshKey: ffKey,
                anchor: SIMD3(fx, 9.0 + Float(i % 2) * 3.0, 1.8 + Float(i % 3) * 0.9),
                radiusX: 1.8, radiusY: 1.4, bobAmp: 0.45,
                speed: 0.9 + Float(i) * 0.15, phase: Float(i) * 1.25,
                scale: 0.18, emissive: 0.85
            ))
        }

        let u = VoxelCombatTerrainUniforms(biomeParams: SIMD4(phase, isSky ? 1.0 : 0.0, 0.0, 0.0), bossPoints: (.zero, .zero, .zero, .zero))

        stateLock.lock()
        self.terrainBuffer = tBuf
        self.terrainVertexCount = verts.count
        self.terrainMaskTexture = maskTex
        self.terrainUniforms = u
        self.arenaProps = props
        self.ambientCreatures = creatures
        self.builtArenaSig = snap.arenaSignature
        self.postProcess.settings.haze = isSky ? SIMD4(0.76, 0.89, 0.99, 0.12) : SIMD4(0.86, 0.81, 0.69, 0.10)
        stateLock.unlock()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if !paused { elapsed += Float(min(0.1, max(0.0, now - lastFrameTime))) }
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
            try encodeFrame(command: command, finalPass: passDescriptor, width: w, height: h, time: elapsed)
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

    private func encodeFrame(command: MTLCommandBuffer, finalPass: MTLRenderPassDescriptor, width: Int, height: Int, time: Float) throws {
        stateLock.lock()
        let snap = snapshot
        let tBuf = terrainBuffer
        let tCount = terrainVertexCount
        let maskTex = terrainMaskTexture
        var tUniforms = terrainUniforms
        let props = arenaProps
        let creatures = ambientCreatures
        stateLock.unlock()

        tUniforms.biomeParams.z = time

        // Stage mood lighting matching `stageGradeTint`
        let isSky = snap.theme == .skyIsland
        let skyTop: SIMD3<Float>
        let skyHorizon: SIMD3<Float>
        if snap.kind == .finalBoss {
            skyTop = SIMD3(0.24, 0.14, 0.34); skyHorizon = SIMD3(0.58, 0.32, 0.42)
        } else if isSky {
            skyTop = SIMD3(0.20, 0.52, 0.88); skyHorizon = SIMD3(0.76, 0.91, 0.99)
        } else {
            switch snap.stage % 4 {
            case 2: skyTop = SIMD3(0.42, 0.42, 0.62); skyHorizon = SIMD3(0.95, 0.68, 0.42) // Amber dusk
            case 3: skyTop = SIMD3(0.10, 0.16, 0.34); skyHorizon = SIMD3(0.28, 0.38, 0.58) // Moonlit
            case 0: skyTop = SIMD3(0.36, 0.24, 0.22); skyHorizon = SIMD3(0.86, 0.48, 0.26) // Ember
            default: skyTop = SIMD3(0.30, 0.60, 0.88); skyHorizon = SIMD3(0.84, 0.90, 0.80)
            }
        }

        let sunDir = simd_normalize(SIMD3<Float>(-0.52, -0.45, 1.15))
        let lightView = ShadowLabMath.lookAt(eye: sunDir * 72.0, target: AutoChessCombatProjection.target, up: SIMD3(0, 0, 1))
        let lightProj = ShadowLabMath.orthographic(halfWidth: 46.0, halfHeight: 36.0, near: 1.0, far: 165.0)
        var frameU = VoxelCombatFrameUniforms(
            viewProj: AutoChessCombatProjection.viewProj,
            lightViewProj: lightProj * lightView,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(AutoChessCombatProjection.eye, 0.0040),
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
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(p.emissiveBoost, 1, 0, 0)), p.castsShadow))
        }

        // Animated ambient wildlife
        for c in creatures {
            guard let gpu = meshLibrary[c.meshKey] else { continue }
            let ang = time * c.speed + c.phase
            let x = c.anchor.x + cos(ang) * c.radiusX
            let y = c.anchor.y + sin(ang) * c.radiusY
            let z = c.anchor.z + sin(ang * 2.2) * c.bobAmp
            let vx = -sin(ang) * c.radiusX
            let vy = cos(ang) * c.radiusY
            let yaw = atan2(vy, vx) - Float.pi * 0.5
            let m = Self.translation(SIMD3(x, y, z)) * Self.rotationZ(yaw) * Self.scale(c.scale)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(c.emissive, 1, 0, 0)), false))
        }

        // Live 3D sculpted Heroes (front faces -Y -> rotate ±52° so they face enemies in heroic 3/4 view!)
        for h in snap.heroes {
            let gpu = heroGPU(h.style)
            let wp = AutoChessCombatProjection.screenToWorld(h.screenPos, z: 0)
            let yaw: Float = h.facing >= 0 ? 0.92 : -0.92
            let m = Self.translation(SIMD3(wp.x, wp.y, h.hopOffset)) * Self.rotationZ(yaw) * Self.rotationX(h.tiltAngle) * Self.scale(h.scale)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: h.tint, params: SIMD4(0.16, 1.0, h.flashWhite, 0.0)), h.alive))
        }

        // Live 3D sculpted Monsters, Minions & Bosses (+ dual-ring spherical Boss Shields!)
        for mon in snap.monsters where !mon.dead {
            let gpu = monsterGPU(mon.species, isBoss: mon.isBoss)
            let wp = AutoChessCombatProjection.screenToWorld(mon.screenPos, z: 0)
            let spLow = mon.species.lowercased()
            let frontIsPosY = spLow.contains("wolf") || spLow.contains("hound") || spLow.contains("boar") || spLow.contains("beast")
            let yaw: Float
            if mon.isBoss {
                // Heroic 3/4 angle toward camera so chest runes, crown, horns & eyes shine cleanly!
                yaw = mon.facing >= 0 ? 0.62 : -0.62
            } else if frontIsPosY {
                yaw = mon.facing >= 0 ? -2.20 : 2.20
            } else {
                yaw = mon.facing >= 0 ? 0.95 : -0.95
            }
            let m = Self.translation(SIMD3(wp.x, wp.y, mon.hopOffset)) * Self.rotationZ(yaw) * Self.scale(mon.scale)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: mon.tint, params: SIMD4(mon.isBoss ? 0.22 : 0.14, 1.0, mon.flashWhite, 0.0)), true))

            if mon.isBoss && mon.shieldActive {
                let shieldCenter = SIMD3<Float>(wp.x, wp.y, mon.hopOffset + mon.scale * 11.2)
                let sScale = mon.shieldScale
                if let shell = meshLibrary["shieldShell"] {
                    let sm = Self.translation(shieldCenter) * Self.scale(sScale)
                    transDraws.append((shell, VoxelCombatDrawUniforms(model: sm, normalMatrix: sm, tint: mon.shieldTint, params: SIMD4(0.32, 0, mon.shieldFlash, 0))))
                }
                if let ring = meshLibrary["shieldRing"] {
                    let r1 = Self.translation(shieldCenter) * Self.rotationX(0.46) * Self.rotationZ(time * 0.85) * Self.scale(sScale * 0.94)
                    let r2 = Self.translation(shieldCenter) * Self.rotationY(0.58) * Self.rotationZ(-time * 0.65 + 1.2) * Self.scale(sScale * 1.00)
                    opaqueDraws.append((ring, VoxelCombatDrawUniforms(model: r1, normalMatrix: r1, tint: mon.shieldTint, params: SIMD4(0.80, 0, mon.shieldFlash, 0)), false))
                    opaqueDraws.append((ring, VoxelCombatDrawUniforms(model: r2, normalMatrix: r2, tint: SIMD4(1.0, 0.95, 0.72, 1.0), params: SIMD4(0.70, 0, mon.shieldFlash, 0)), false))
                }
            }
        }

        // Border mystery crate / Showdown chest
        if let crate = snap.crate, let gpu = meshLibrary["crate"] {
            let wp = AutoChessCombatProjection.screenToWorld(crate.screenPos, z: 0)
            let m = Self.translation(SIMD3(wp.x, wp.y, crate.bobOffset)) * Self.rotationZ(crate.wiggleAngle) * Self.scale(crate.scale)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.35, 1, 0, 0)), true))
        }
        if let chestPos = snap.showdownChestPos, let gpu = meshLibrary["crate"] {
            let wp = AutoChessCombatProjection.screenToWorld(chestPos, z: 0)
            let m = Self.translation(SIMD3(wp.x, wp.y, 0)) * Self.scale(0.32)
            opaqueDraws.append((gpu, VoxelCombatDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.35, 1, 0, 0)), true))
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
        try encodeFrame(command: command, finalPass: pass, width: width, height: height, time: time)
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
        mtk.preferredFramesPerSecond = 30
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
