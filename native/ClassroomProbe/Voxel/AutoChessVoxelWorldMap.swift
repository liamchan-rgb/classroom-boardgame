import MetalKit
import UIKit
import simd
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Live 3D Hero Actor Passed from Auto-Chess State

struct VoxelMapHeroActor: Equatable {
    let id: String
    let style: VoxelHeroStyle
    let screenPosition: CGPoint
    let facingAngle: Float
    let bobOffset: Float
    let scale: Float
    let teamColorHex: UInt32
}

// MARK: - Uniform & Vertex Structs (Exact Match with VoxelShaders.metal)

private struct VoxelMapFrameUniforms {
    var viewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var sunDirTime: SIMD4<Float>
    var cameraPos: SIMD4<Float>
    var skyTop: SIMD4<Float>
    var skyHorizon: SIMD4<Float>
    var options: SIMD4<Float>
}

private struct VoxelMapDrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>
}

private struct VoxelTerrainVertex {
    var position: SIMD4<Float>
    var normalExtra: SIMD4<Float>
    var uvExtra: SIMD4<Float>
}

private struct VoxelTerrainUniforms {
    var biomeParams: SIMD4<Float>
    var bossPoints: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>)
}

private struct VoxelMapGPUMesh {
    let opaqueBuffer: MTLBuffer?
    let opaqueCount: Int
    let translucentBuffer: MTLBuffer?
    let translucentCount: Int
}

private struct VoxelMapPropInstance {
    let meshKey: String
    let model: simd_float4x4
    let isCloud: Bool
    let cloudPhase: Float
    let emissiveBoost: Float
    let castsShadow: Bool
}

// MARK: - True Telephoto 26° 3D Perspective Projection (0-Pixel Ground Alignment)

enum AutoChessVoxelProjection {
    static let fovY: Float = 26.0 * .pi / 180.0
    static let aspect: Float = 1280.0 / 720.0
    static let pitch: Float = 0.68 // ~39° diorama elevation for dramatic macro depth!
    static let distance: Float = 97.5
    static let eye = SIMD3<Float>(0, -distance * cos(pitch), distance * sin(pitch))

    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let f = 1.0 / tan(fovY * 0.5)
        return simd_float4x4(columns: (
            SIMD4(f / max(aspect, 0.01), 0, 0, 0),
            SIMD4(0, f, 0, 0),
            SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, (near * far) / (near - far), 0)
        ))
    }

    static let viewMatrix: simd_float4x4 = ShadowLabMath.lookAt(eye: eye, target: .zero, up: SIMD3(0, 0, 1))
    static let projMatrix: simd_float4x4 = perspective(fovY: fovY, aspect: aspect, near: 4.0, far: 300.0)
    static let viewProj: simd_float4x4 = projMatrix * viewMatrix
    static let invViewProj: simd_float4x4 = simd_inverse(viewProj)

    /// Exact ray-plane intersection from 1280×720 screen pixel to horizontal plane Z = z.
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

    /// Exact world-to-1280×720 screen pixel projection.
    static func worldToScreen(_ world: SIMD3<Float>) -> CGPoint {
        let clip = viewProj * SIMD4<Float>(world.x, world.y, world.z, 1.0)
        let invW = 1.0 / max(clip.w, 1e-5)
        let ndcX = clip.x * invW
        let ndcY = clip.y * invW
        return CGPoint(x: CGFloat((ndcX + 1.0) * 640.0), y: CGFloat((1.0 - ndcY) * 360.0))
    }

    /// Padded ground bounding box covering the entire screen including 1.22× battle-entry zoom!
    static let worldBounds: (minX: Float, maxX: Float, minY: Float, maxY: Float) = {
        let corners = [
            screenToWorld(CGPoint(x: -180, y: -150)),
            screenToWorld(CGPoint(x: 1460, y: -150)),
            screenToWorld(CGPoint(x: -180, y: 880)),
            screenToWorld(CGPoint(x: 1460, y: 880))
        ]
        return (
            minX: corners.map(\.x).min()! - 4.0,
            maxX: corners.map(\.x).max()! + 4.0,
            minY: corners.map(\.y).min()! - 4.0,
            maxY: corners.map(\.y).max()! + 6.0
        )
    }()
}

// MARK: - Pure-Metal 3D Diorama World Map Renderer

final class AutoChessVoxelMapRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let shadowSize = 2048

    private let queue: MTLCommandQueue
    private let postProcess: MeadowPostProcess
    private let skyPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let terrainShadowPipeline: MTLRenderPipelineState
    private let terrainPipeline: MTLRenderPipelineState
    private let waterPipeline: MTLRenderPipelineState
    private let opaquePipeline: MTLRenderPipelineState
    private let translucentPipeline: MTLRenderPipelineState
    private let depthStateWrite: MTLDepthStencilState
    private let depthStateReadOnly: MTLDepthStencilState
    private let depthStateNone: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private var mainDepthTexture: MTLTexture?

    private var meshLibrary: [String: VoxelMapGPUMesh] = [:]
    private var heroMeshCache: [VoxelHeroStyle: VoxelMapGPUMesh] = [:]
    private var terrainBuffer: MTLBuffer?
    private var terrainVertexCount = 0
    private var waterBuffer: MTLBuffer?
    private var waterVertexCount = 0
    private var terrainMaskTexture: MTLTexture?
    private var heightGrid: [Float] = []
    private var heightGridW: Int = 0
    private var heightGridH: Int = 0
    private var terrainUniforms = VoxelTerrainUniforms(
        biomeParams: .zero,
        bossPoints: (.zero, .zero, .zero, .zero)
    )
    private var props: [VoxelMapPropInstance] = []
    private var heroActors: [VoxelMapHeroActor] = []
    private var currentTheme: MeadowMapTheme = .meadow
    private var builtSignature: String = ""
    private var buildGeneration: Int = 0
    private var paused = false
    private var elapsed: Float = 0
    private var lastFrameTime = CACurrentMediaTime()
    private let inFlight = DispatchSemaphore(value: 2)
    private let stateLock = NSLock()

    var onReady: (() -> Void)?

    init(device: MTLDevice) throws {
        self.device = device
        guard let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary() else {
            throw ShadowLabError.setup("无法创建 3D 体素地图 Metal 管线")
        }
        self.queue = queue
        self.postProcess = try MeadowPostProcess(device: device, library: library, enabled: true)

        // Stronger macro-lens tilt-shift & warm sunlit atmosphere for diorama spatial depth!
        var s = MeadowPostProcess.Settings.hd2d
        s.focus = 0.52
        s.clearHalfBand = 0.18
        s.smallReached = 0.34
        s.largeReached = 0.54
        s.tiltSmallSigma = 0.0028
        s.tiltLargeSigma = 0.0076
        s.bloomThreshold = 0.80
        s.bloomKnee = 0.18
        s.bloomSmall = 0.28
        s.bloomLarge = 0.16
        s.sCurve = 0.32
        s.saturation = 1.15
        s.warmHighlights = 0.030
        s.coolShadows = 0.028
        s.vignette = 0.28
        s.shaftIntensity = 0.082
        self.postProcess.settings = s

        let sDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: shadowSize, height: shadowSize, mipmapped: false
        )
        sDesc.storageMode = .private
        sDesc.usage = [.renderTarget, .shaderRead]
        guard let sMap = device.makeTexture(descriptor: sDesc) else {
            throw ShadowLabError.setup("无法分配体素大地图阴影贴图")
        }
        sMap.label = "AutoChess voxel map shadow"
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
        self.terrainShadowPipeline = try makePipe("voxelTerrainShadowVertex", nil)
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
        preloadPrototypeMeshes()
    }

    private func makeGPU(_ data: VoxelMeshData) -> VoxelMapGPUMesh {
        let opBuf: MTLBuffer? = data.opaqueVertices.isEmpty ? nil : data.opaqueVertices.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = data.translucentVertices.isEmpty ? nil : data.translucentVertices.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        return VoxelMapGPUMesh(
            opaqueBuffer: opBuf, opaqueCount: data.opaqueVertices.count,
            translucentBuffer: trBuf, translucentCount: data.translucentVertices.count
        )
    }

    private func preloadPrototypeMeshes() {
        for kind in VoxelTreeKind.allCases {
            meshLibrary["tree:\(kind)"] = makeGPU(VoxelSculptedLibrary.buildTree(kind: kind))
        }
        for flora in VoxelFloraKind.allCases {
            meshLibrary["flora:\(flora)"] = makeGPU(VoxelSculptedLibrary.buildFlora(kind: flora))
        }
        meshLibrary["bridgeWood"] = makeGPU(VoxelSculptedLibrary.buildWoodArchBridge())
        meshLibrary["bridgeSky"] = makeGPU(VoxelSculptedLibrary.buildSkyMarbleBridge())
        meshLibrary["mountainPeak"] = makeGPU(VoxelSculptedLibrary.buildMountainPeak())
        meshLibrary["waterfallGorge"] = makeGPU(VoxelSculptedLibrary.buildWaterfallGorge())
        meshLibrary["islandBase"] = makeGPU(VoxelSculptedLibrary.buildFloatingIslandBase())
        meshLibrary["skyWaterfall"] = makeGPU(VoxelSculptedLibrary.buildSkyWaterfallRibbon())
        meshLibrary["lanternWarm"] = makeGPU(VoxelSculptedLibrary.buildLanternPost(cyan: false))
        meshLibrary["lanternCyan"] = makeGPU(VoxelSculptedLibrary.buildLanternPost(cyan: true))
        meshLibrary["skyCrystal"] = makeGPU(VoxelSculptedLibrary.buildSkyCrystalCluster())
        meshLibrary["cloud"] = makeGPU(VoxelSculptedLibrary.buildCloudCluster())
    }

    private func landmarkGPU(asset: String, role: AutoChessWorldNode.Role, theme: MeadowMapTheme) -> (key: String, gpu: VoxelMapGPUMesh) {
        let key = "lm:\(theme.rawValue):\(asset):\(role)"
        if let existing = meshLibrary[key] { return (key, existing) }
        let gpu = makeGPU(VoxelSculptedLibrary.buildLandmark(asset: asset, role: role, theme: theme))
        meshLibrary[key] = gpu
        return (key, gpu)
    }

    func setPaused(_ paused: Bool) { self.paused = paused }

    func updateHeroes(_ actors: [VoxelMapHeroActor]) {
        stateLock.lock()
        self.heroActors = actors
        stateLock.unlock()
    }

    private func heroGPU(for style: VoxelHeroStyle) -> VoxelMapGPUMesh {
        stateLock.lock()
        if let cached = heroMeshCache[style] { stateLock.unlock(); return cached }
        stateLock.unlock()
        let gpu = makeGPU(VoxelSculptedLibrary.buildSculptedHero(style: style))
        stateLock.lock()
        heroMeshCache[style] = gpu
        stateLock.unlock()
        return gpu
    }

    // MARK: - Build Smooth Biome Terrain + 3D Ecological World from `AutoChessWorldTopology`

    func configure(topology: AutoChessWorldTopology, clearedStages: Int, async: Bool = true) {
        let sig = "\(topology.signature):c\(clearedStages)"
        stateLock.lock()
        if builtSignature == sig { stateLock.unlock(); onReady?(); return }
        buildGeneration += 1
        let gen = buildGeneration
        stateLock.unlock()

        var landmarkKeys: [Int: String] = [:]
        for node in topology.nodes {
            landmarkKeys[node.id] = landmarkGPU(asset: node.asset, role: node.role, theme: topology.theme).key
        }

        let work = { [weak self] in
            guard let self else { return }
            let built = Self.buildWorld(topology: topology, landmarkKeys: landmarkKeys)

            // Upload 512×384 smooth terrainMask RGBA8 texture
            let mDesc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: built.maskW, height: built.maskH, mipmapped: false
            )
            mDesc.storageMode = .shared
            mDesc.usage = .shaderRead
            let maskTex = self.device.makeTexture(descriptor: mDesc)
            built.maskBytes.withUnsafeBytes { raw in
                maskTex?.replace(region: MTLRegionMake2D(0, 0, built.maskW, built.maskH), mipmapLevel: 0,
                                 withBytes: raw.baseAddress!, bytesPerRow: built.maskW * 4)
            }

            let tBuf = built.terrainVerts.withUnsafeBytes { raw in
                self.device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
            }
            let wBuf = built.waterVerts.withUnsafeBytes { raw in
                self.device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
            }

            self.stateLock.lock()
            guard self.buildGeneration == gen else { self.stateLock.unlock(); return }
            self.terrainBuffer = tBuf
            self.terrainVertexCount = built.terrainVerts.count
            self.waterBuffer = wBuf
            self.waterVertexCount = built.waterVerts.count
            self.terrainMaskTexture = maskTex
            self.heightGrid = built.heightGrid
            self.heightGridW = built.heightGridW
            self.heightGridH = built.heightGridH
            self.terrainUniforms = built.uniforms
            self.props = built.props
            self.currentTheme = topology.theme
            self.builtSignature = sig
            self.postProcess.settings.haze = topology.theme == .skyIsland
                ? SIMD4(0.76, 0.89, 0.99, 0.14)
                : SIMD4(0.86, 0.81, 0.69, 0.12)
            self.stateLock.unlock()

            DispatchQueue.main.async { [weak self] in
                self?.onReady?()
            }
        }

        if async {
            DispatchQueue.global(qos: .userInitiated).async(execute: work)
        } else {
            work()
        }
    }

    private struct BuiltWorld {
        let maskW: Int
        let maskH: Int
        let maskBytes: [UInt8]
        let heightGrid: [Float]
        let heightGridW: Int
        let heightGridH: Int
        let terrainVerts: [VoxelTerrainVertex]
        let waterVerts: [VoxelTerrainVertex]
        let uniforms: VoxelTerrainUniforms
        let props: [VoxelMapPropInstance]
    }

    private static func sampleHeight(grid: [Float], w: Int, h: Int, wx: Float, wy: Float) -> Float {
        guard w > 1, h > 1, grid.count == w * h else { return 0 }
        let b = AutoChessVoxelProjection.worldBounds
        let fx = max(0, min(Float(w - 1), (wx - b.minX) / (b.maxX - b.minX) * Float(w - 1)))
        let fy = max(0, min(Float(h - 1), (wy - b.minY) / (b.maxY - b.minY) * Float(h - 1)))
        let x0 = Int(floor(fx)), y0 = Int(floor(fy))
        let x1 = min(w - 1, x0 + 1), y1 = min(h - 1, y0 + 1)
        let tx = fx - Float(x0), ty = fy - Float(y0)
        let h00 = grid[y0 * w + x0], h10 = grid[y0 * w + x1]
        let h01 = grid[y1 * w + x0], h11 = grid[y1 * w + x1]
        let h0 = h00 + (h10 - h00) * tx
        let h1 = h01 + (h11 - h01) * tx
        return h0 + (h1 - h0) * ty
    }

    private static func hash2D(_ x: Int, _ y: Int, _ seed: UInt64) -> Float {
        var h = UInt64(bitPattern: Int64(x &* 374761393 &+ y &* 668265263)) ^ seed
        h = (h ^ (h >> 30)) &* 0xbf58476d1ce4e5b9
        h = (h ^ (h >> 27)) &* 0x94d049bb133111eb
        h = h ^ (h >> 31)
        return Float(h & 0xFFFF) / 65535.0
    }

    private static func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
        let denom = e1 - e0
        if abs(denom) < 1e-5 { return x >= e1 ? 1.0 : 0.0 }
        let t = max(0, min(1, (x - e0) / denom))
        return t * t * (3 - 2 * t)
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

    private static func rotationY(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (SIMD4(c, 0, -s, 0), SIMD4(0, 1, 0, 0), SIMD4(s, 0, c, 0), SIMD4(0, 0, 0, 1)))
    }

    private static func rotationZ(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (SIMD4(c, s, 0, 0), SIMD4(-s, c, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1)))
    }

    private static func buildWorld(
        topology: AutoChessWorldTopology,
        landmarkKeys: [Int: String]
    ) -> BuiltWorld {
        let b = AutoChessVoxelProjection.worldBounds
        let spanX = b.maxX - b.minX
        let spanY = b.maxY - b.minY
        let seed = topology.boardSeed == 0 ? 482917 : topology.boardSeed
        let isSky = topology.theme == .skyIsland
        let phase = Float(seed % 1024) * 0.618034
        let streamPhase = Float(seed % 100) * 0.13

        // Organic meandering river + scenic lake (Meadow)
        let lakeCenter = SIMD2<Float>(25.0, -9.5)
        let lakeRX: Float = 9.5, lakeRY: Float = 6.2
        func riverCenterY(_ wx: Float) -> Float {
            -4.5 + sin(wx * 0.082 + streamPhase) * 9.0 + cos(wx * 0.14) * 2.4
        }
        func rawWaterDepth(_ wx: Float, _ wy: Float) -> Float {
            if isSky { return 0 }
            let dStream = abs(wy - riverCenterY(wx))
            let dLake = hypot((wx - lakeCenter.x) / lakeRX, (wy - lakeCenter.y) / lakeRY)
            return max(smoothstep(2.45, 0.85, dStream), smoothstep(1.10, 0.35, dLake))
        }

        // 0. Assign deterministic multi-tier scenic elevation `nodeZ` to every node!
        var nodeZ: [Int: Float] = [:]
        for (idx, n) in topology.nodes.enumerated() {
            let tY = max(0, min(1, Float(620.0 - n.position.y) / 480.0))
            let h = hash2D(n.id, 31 + idx, seed)
            if isSky {
                switch n.role {
                case .camp:
                    nodeZ[n.id] = 0.0
                case .finalBoss, .showdown:
                    nodeZ[n.id] = 3.2
                default:
                    let stagger = (h - 0.36) * 3.4 + (tY - 0.4) * 1.4
                    nodeZ[n.id] = max(-1.2, min(2.7, stagger))
                }
            } else {
                switch n.role {
                case .camp:
                    nodeZ[n.id] = 0.0
                case .finalBoss, .showdown:
                    nodeZ[n.id] = 3.2 + h * 0.8
                default:
                    let g0 = AutoChessVoxelProjection.screenToWorld(n.position, z: 0.0)
                    let nearWater = rawWaterDepth(g0.x, g0.y) > 0.12
                    if nearWater || tY < 0.30 {
                        nodeZ[n.id] = h * 0.55
                    } else if tY < 0.72 {
                        let tier = Float(Int(h * 3.0)) * 0.48
                        nodeZ[n.id] = 1.4 + tier
                    } else {
                        nodeZ[n.id] = 2.1 + h * 1.0
                    }
                }
            }
        }

        // Project every node apron & landmark base at its exact plateau elevation (0.0 px alignment!)
        let nodeWorlds: [(node: AutoChessWorldNode, pos: SIMD2<Float>, lmPos: SIMD2<Float>, z: Float)] = topology.nodes.map { n in
            let nz = nodeZ[n.id] ?? 0.0
            let apron = AutoChessVoxelProjection.screenToWorld(n.position, z: nz)
            let lm = AutoChessVoxelProjection.screenToWorld(CGPoint(x: n.position.x, y: n.position.y - 22), z: nz)
            return (n, apron, lm, nz)
        }
        let bossWorlds: [SIMD2<Float>] = nodeWorlds
            .filter { $0.node.role == .finalBoss || $0.node.role == .showdown }
            .map(\.pos)

        func nearestNodeInfo(_ wx: Float, _ wy: Float) -> (dist: Float, z: Float) {
            var best: Float = 999
            var bestZ: Float = 0
            for nw in nodeWorlds {
                let d = min(hypot(wx - nw.pos.x, wy - nw.pos.y), hypot(wx - nw.lmPos.x, wy - nw.lmPos.y))
                if d < best { best = d; bestZ = nw.z }
            }
            return (best, bestZ)
        }
        func nearestNodeDist(_ wx: Float, _ wy: Float) -> Float {
            nearestNodeInfo(wx, wy).dist
        }

        // Precompute smoothly ramped 3D road segments in world space with bounding boxes
        struct RoadSeg {
            let ax: Float; let ay: Float; let az: Float
            let bx: Float; let by: Float; let bz: Float
            let minX: Float; let maxX: Float; let minY: Float; let maxY: Float
            let angle: Float
        }
        var roadSegs: [RoadSeg] = []
        for r in topology.roads {
            let zA = nodeZ[r.fromID] ?? 0.0
            let zB = nodeZ[r.toID] ?? 0.0
            let cnt = r.points.count
            guard cnt >= 2 else { continue }
            var wpts: [SIMD3<Float>] = []
            wpts.reserveCapacity(cnt)
            for i in 0..<cnt {
                let t = Float(i) / Float(cnt - 1)
                let st = t * t * (3.0 - 2.0 * t)
                var rz = zA + (zB - zA) * st
                if !isSky && i > 0 && i < cnt - 1 {
                    let g0 = AutoChessVoxelProjection.screenToWorld(r.points[i], z: rz)
                    let wd = rawWaterDepth(g0.x, g0.y)
                    let endKeep = smoothstep(0.0, 0.24, min(t, 1.0 - t))
                    rz = rz + (0.14 - rz) * smoothstep(0.05, 0.50, wd) * endKeep
                }
                let wp = AutoChessVoxelProjection.screenToWorld(r.points[i], z: rz)
                wpts.append(SIMD3(wp.x, wp.y, rz))
            }
            for i in 0..<(wpts.count - 1) {
                let p0 = wpts[i], p1 = wpts[i + 1]
                let ang = atan2(p1.y - p0.y, p1.x - p0.x)
                roadSegs.append(RoadSeg(
                    ax: p0.x, ay: p0.y, az: p0.z,
                    bx: p1.x, by: p1.y, bz: p1.z,
                    minX: min(p0.x, p1.x) - 3.6, maxX: max(p0.x, p1.x) + 3.6,
                    minY: min(p0.y, p1.y) - 3.6, maxY: max(p0.y, p1.y) + 3.6,
                    angle: ang
                ))
            }
        }
        func nearestRoadInfo(_ wx: Float, _ wy: Float) -> (dist: Float, z: Float) {
            var best: Float = 999
            var bestZ: Float = 0
            for seg in roadSegs {
                if wx < seg.minX || wx > seg.maxX || wy < seg.minY || wy > seg.maxY { continue }
                let dx = seg.bx - seg.ax, dy = seg.by - seg.ay
                let len2 = max(1e-4, dx * dx + dy * dy)
                let t = max(0, min(1, ((wx - seg.ax) * dx + (wy - seg.ay) * dy) / len2))
                let d = hypot(wx - (seg.ax + t * dx), wy - (seg.ay + t * dy))
                if d < best {
                    best = d
                    bestZ = seg.az + t * (seg.bz - seg.az)
                }
            }
            return (best, bestZ)
        }
        func distToRoads(_ wx: Float, _ wy: Float) -> Float {
            nearestRoadInfo(wx, wy).dist
        }

        func waterDepthAt(_ wx: Float, _ wy: Float, _ nDist: Float) -> Float {
            if isSky { return 0 }
            var d = rawWaterDepth(wx, wy)
            // Keep node plazas high & dry
            d *= smoothstep(3.6, 5.4, nDist)
            return d
        }
        func skyIslandAlpha(_ wx: Float, _ wy: Float, _ nDist: Float, _ rDist: Float) -> Float {
            if !isSky { return 1.0 }
            let wobble = sin(wx * 0.32 + phase) * 0.75 + cos(wy * 0.30 - phase) * 0.65
            let islandA = smoothstep(8.2 + wobble, 6.2 + wobble, nDist)
            let bridgeA = smoothstep(1.65, 0.95, rDist)
            return max(islandA, bridgeA)
        }

        // 1. Rasterize smooth 512×384 `terrainMask` texture (R=road, G=plaza, B=waterDepth, A=islandAlpha)
        let maskW = 512, maskH = 384
        var maskBytes = [UInt8](repeating: 0, count: maskW * maskH * 4)
        for my in 0..<maskH {
            let v = Float(my) / Float(maskH - 1)
            let wy = b.minY + v * spanY
            for mx in 0..<maskW {
                let u = Float(mx) / Float(maskW - 1)
                let wx = b.minX + u * spanX
                let rDist = distToRoads(wx, wy)
                let nDist = nearestNodeDist(wx, wy)
                let roadCov = smoothstep(1.75, 0.82, rDist)
                let plazaCov = smoothstep(3.85, 2.75, nDist)
                let wDepth = waterDepthAt(wx, wy, nDist)
                let iAlpha = skyIslandAlpha(wx, wy, nDist, rDist)

                let idx = (my * maskW + mx) * 4
                maskBytes[idx]     = UInt8(max(0, min(255, Int((roadCov * 255).rounded()))))
                maskBytes[idx + 1] = UInt8(max(0, min(255, Int((plazaCov * 255).rounded()))))
                maskBytes[idx + 2] = UInt8(max(0, min(255, Int((wDepth * 255).rounded()))))
                maskBytes[idx + 3] = UInt8(max(0, min(255, Int((iAlpha * 255).rounded()))))
            }
        }

        // 2. Build 160×120 multi-tier terraced heightGrid + exact 3D vertex normals
        let gx = 160, gy = 120
        let hW = gx + 1, hH = gy + 1
        let stepX = spanX / Float(gx)
        let stepY = spanY / Float(gy)
        var heightGrid = [Float](repeating: 0, count: hW * hH)

        for iy in 0..<hH {
            let v = Float(iy) / Float(gy)
            let wy = b.minY + v * spanY
            for ix in 0..<hW {
                let u = Float(ix) / Float(gx)
                let wx = b.minX + u * spanX
                let nInfo = nearestNodeInfo(wx, wy)
                let rInfo = nearestRoadInfo(wx, wy)

                let zVal: Float
                if isSky {
                    // Each floating island sits at its own staggered altitude; sky-bridges ramp smoothly!
                    var h = nInfo.z
                    let rw = smoothstep(2.6, 1.15, rInfo.dist)
                    // Keep flat island center near exact nodeZ, ramp smoothly in inter-island gaps
                    let bridgeKeep = rw * smoothstep(4.6, 7.6, nInfo.dist)
                    h = h + (rInfo.z - h) * bridgeKeep
                    zVal = h
                } else {
                    // Base rolling JRPG stepped hills rising toward northern foothills & side ridges
                    let northLift = smoothstep(4.0, 26.0, wy) * 2.25
                    let rimExtra = smoothstep(16.0, 32.0, wy) * 2.15
                    let edgeRidge = smoothstep(15.0, 38.0, abs(wx)) * 1.45
                    let hillWave = (sin(wx * 0.095 + phase) * cos(wy * 0.088 - phase * 0.65) * 0.5 + 0.5) * 2.35
                                 + (sin((wx * 0.052 - wy * 0.068) + phase * 1.4) * 0.5 + 0.5) * 0.95
                    let rawH = northLift + edgeRidge + hillWave * 0.85
                    // Soft-stepped terraces every 1.3 units for crisp granite cliff bands!
                    let tierUnit: Float = 1.30
                    let fl = floor(rawH / tierUnit)
                    let fr = rawH / tierUnit - fl
                    let stepped = (fl + smoothstep(0.28, 0.72, fr)) * tierUnit
                    var h = stepped + rimExtra

                    // Flat-topped node plateaus with crisp sculpted cliff drop-off (4.4...6.8)
                    let pw = smoothstep(6.8, 4.4, nInfo.dist)
                    h = h + (nInfo.z - h) * pw

                    // Smooth walkable 3D road ramp corridors connecting every plateau
                    let wDepth = waterDepthAt(wx, wy, nInfo.dist)
                    let roadCorridor = smoothstep(3.15, 1.55, rInfo.dist) * (1.0 - smoothstep(0.28, 0.62, wDepth))
                    h = h + (rInfo.z - h) * roadCorridor

                    // Keep riverbanks naturally low near the valley channel & carve riverbed (-0.82) below water sheet (-0.08)
                    let bankEase = smoothstep(0.0, 0.14, wDepth) * (1.0 - smoothstep(0.08, 0.24, wDepth))
                    h = h * (1.0 - bankEase * 0.65)
                    if wDepth > 0.02 {
                        let riverBed = -wDepth * 0.78 - 0.04
                        let waterBlend = smoothstep(0.02, 0.20, wDepth)
                        h = h + (riverBed - h) * waterBlend
                    }
                    zVal = h
                }
                heightGrid[iy * hW + ix] = zVal
            }
        }

        func terrainZ(_ wx: Float, _ wy: Float) -> Float {
            Self.sampleHeight(grid: heightGrid, w: hW, h: hH, wx: wx, wy: wy)
        }

        var normals = [SIMD4<Float>](repeating: SIMD4(0, 0, 1, 0), count: hW * hH)
        for iy in 0..<hH {
            let yD = max(0, iy - 1), yU = min(hH - 1, iy + 1)
            let dySpan = Float(yU - yD) * stepY
            for ix in 0..<hW {
                let xL = max(0, ix - 1), xR = min(hW - 1, ix + 1)
                let dxSpan = Float(xR - xL) * stepX
                let hL = heightGrid[iy * hW + xL], hR = heightGrid[iy * hW + xR]
                let hD = heightGrid[yD * hW + ix], hU = heightGrid[yU * hW + ix]
                let n = simd_normalize(SIMD3<Float>((hL - hR) / max(dxSpan, 1e-4), (hD - hU) / max(dySpan, 1e-4), 1.0))
                normals[iy * hW + ix] = SIMD4(n.x, n.y, n.z, 0)
            }
        }

        var terrainVerts: [VoxelTerrainVertex] = []
        terrainVerts.reserveCapacity(gx * gy * 6)
        for iy in 0..<gy {
            let v0 = Float(iy) / Float(gy), v1 = Float(iy + 1) / Float(gy)
            let y0 = b.minY + v0 * spanY, y1 = b.minY + v1 * spanY
            for ix in 0..<gx {
                let u0 = Float(ix) / Float(gx), u1 = Float(ix + 1) / Float(gx)
                let x0 = b.minX + u0 * spanX, x1 = b.minX + u1 * spanX
                let i00 = iy * hW + ix, i10 = iy * hW + (ix + 1)
                let i11 = (iy + 1) * hW + (ix + 1), i01 = (iy + 1) * hW + ix
                let p00 = VoxelTerrainVertex(position: SIMD4(x0, y0, heightGrid[i00], 0), normalExtra: normals[i00], uvExtra: SIMD4(u0, v0, x0, y0))
                let p10 = VoxelTerrainVertex(position: SIMD4(x1, y0, heightGrid[i10], 0), normalExtra: normals[i10], uvExtra: SIMD4(u1, v0, x1, y0))
                let p11 = VoxelTerrainVertex(position: SIMD4(x1, y1, heightGrid[i11], 0), normalExtra: normals[i11], uvExtra: SIMD4(u1, v1, x1, y1))
                let p01 = VoxelTerrainVertex(position: SIMD4(x0, y1, heightGrid[i01], 0), normalExtra: normals[i01], uvExtra: SIMD4(u0, v1, x0, y1))
                terrainVerts.append(p00); terrainVerts.append(p10); terrainVerts.append(p11)
                terrainVerts.append(p00); terrainVerts.append(p11); terrainVerts.append(p01)
            }
        }
        let waterN = SIMD4<Float>(0, 0, 1, 0)
        let waterVerts: [VoxelTerrainVertex] = [
            VoxelTerrainVertex(position: SIMD4(b.minX, b.minY, -0.08, 0), normalExtra: waterN, uvExtra: SIMD4(0, 0, b.minX, b.minY)),
            VoxelTerrainVertex(position: SIMD4(b.maxX, b.minY, -0.08, 0), normalExtra: waterN, uvExtra: SIMD4(1, 0, b.maxX, b.minY)),
            VoxelTerrainVertex(position: SIMD4(b.maxX, b.maxY, -0.08, 0), normalExtra: waterN, uvExtra: SIMD4(1, 1, b.maxX, b.maxY)),
            VoxelTerrainVertex(position: SIMD4(b.minX, b.minY, -0.08, 0), normalExtra: waterN, uvExtra: SIMD4(0, 0, b.minX, b.minY)),
            VoxelTerrainVertex(position: SIMD4(b.maxX, b.maxY, -0.08, 0), normalExtra: waterN, uvExtra: SIMD4(1, 1, b.maxX, b.maxY)),
            VoxelTerrainVertex(position: SIMD4(b.minX, b.maxY, -0.08, 0), normalExtra: waterN, uvExtra: SIMD4(0, 1, b.minX, b.maxY)),
        ]

        func bossSlot(_ idx: Int) -> SIMD4<Float> {
            idx < bossWorlds.count ? SIMD4(bossWorlds[idx].x, bossWorlds[idx].y, 1.0, 0.0) : .zero
        }
        let uniforms = VoxelTerrainUniforms(
            biomeParams: SIMD4(phase, isSky ? 1.0 : 0.0, 0.0, 0.0),
            bossPoints: (bossSlot(0), bossSlot(1), bossSlot(2), bossSlot(3))
        )

        var builtProps: [VoxelMapPropInstance] = []

        // 3. Place Realistically Proportioned 2× Sculpted Landmarks on their elevated plateaus
        for nw in nodeWorlds {
            guard let lmKey = landmarkKeys[nw.node.id] else { continue }
            let lmScale: Float
            switch nw.node.role {
            case .finalBoss, .showdown: lmScale = 0.38
            case .combat, .elite: lmScale = 0.34
            case .wonder: lmScale = 0.31
            case .camp: lmScale = 0.29
            }
            let zBase = nw.z
            let m = translation(SIMD3(nw.lmPos.x, nw.lmPos.y, zBase)) * scale(lmScale)
            builtProps.append(VoxelMapPropInstance(meshKey: lmKey, model: m, isCloud: false, cloudPhase: 0, emissiveBoost: 0.16, castsShadow: true))

            // Realistic street-lantern height flanking every node plaza
            let lanternKey = isSky ? "lanternCyan" : "lanternWarm"
            for side: Float in [-2.6, 2.6] {
                let lx = nw.pos.x + side
                let ly = nw.pos.y - 0.6
                let lm = translation(SIMD3(lx, ly, terrainZ(lx, ly))) * scale(0.18)
                builtProps.append(VoxelMapPropInstance(meshKey: lanternKey, model: lm, isCloud: false, cloudPhase: 0, emissiveBoost: 0.42, castsShadow: true))
            }
        }

        // 4. Sculpted 3D Arch Bridges (Meadow) & Sloping Marble Sky-Bridges connecting staggered altitudes (Sky Island)!
        var bridgeCenters: [SIMD2<Float>] = []
        for seg in roadSegs {
            let mid = SIMD2((seg.ax + seg.bx) * 0.5, (seg.ay + seg.by) * 0.5)
            let nDist = nearestNodeDist(mid.x, mid.y)
            let needsBridge: Bool
            if isSky {
                needsBridge = nDist > 5.0
            } else {
                needsBridge = rawWaterDepth(mid.x, mid.y) > 0.35 && nDist > 3.6
            }
            if needsBridge && !bridgeCenters.contains(where: { hypot($0.x - mid.x, $0.y - mid.y) < 5.2 }) {
                bridgeCenters.append(mid)
                if isSky {
                    let midZ = (seg.az + seg.bz) * 0.5
                    let horiz = max(0.1, hypot(seg.bx - seg.ax, seg.by - seg.ay))
                    let slope = atan2(seg.bz - seg.az, horiz)
                    let m = translation(SIMD3(mid.x, mid.y, midZ - 0.14))
                        * rotationZ(seg.angle)
                        * rotationY(-slope)
                        * scale3(0.32, 0.27, 0.24)
                    builtProps.append(VoxelMapPropInstance(meshKey: "bridgeSky", model: m, isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                } else {
                    let midZ = (seg.az + seg.bz) * 0.5
                    let m = translation(SIMD3(mid.x, mid.y, max(-0.02, midZ - 0.16)))
                        * rotationZ(seg.angle)
                        * scale3(0.30, 0.27, 0.26)
                    builtProps.append(VoxelMapPropInstance(meshKey: "bridgeWood", model: m, isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
                }
            }
        }

        // 5. Meadow Northern Alpine Mountain Massif + Waterfall Gorge | Sky Island Staggered Rock Undersides + Waterfalls
        if isSky {
            for nw in nodeWorlds {
                // Tucked strictly beneath the green plateau rim so limestone never pokes through sloping roads!
                let bm = translation(SIMD3(nw.pos.x, nw.pos.y, nw.z - 0.65)) * scale3(0.58, 0.54, 0.44)
                builtProps.append(VoxelMapPropInstance(meshKey: "islandBase", model: bm, isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false))
                if nw.pos.y < 3.5 || nw.z >= 1.2 {
                    let wf = translation(SIMD3(nw.pos.x + 1.5, nw.pos.y - 6.6, nw.z)) * scale(0.34)
                    builtProps.append(VoxelMapPropInstance(meshKey: "skyWaterfall", model: wf, isCloud: false, cloudPhase: 0, emissiveBoost: 0.22, castsShadow: false))
                }
            }
            let cloudCoords: [(Float, Float, Float, Float)] = [
                (-38, -16, -6.5, 0.95), (36, -14, -7.0, 1.05), (0, 24, -5.5, 1.15),
                (-30, 22, -6.4, 0.85), (32, 20, -5.6, 0.95), (-8, -22, -7.2, 1.00),
                (18, -4, -8.5, 0.82), (-20, 4, -8.0, 0.78), (44, 6, -7.4, 0.90)
            ]
            for (i, c) in cloudCoords.enumerated() {
                let m = translation(SIMD3(c.0, c.1, c.2)) * scale(c.3)
                builtProps.append(VoxelMapPropInstance(meshKey: "cloud", model: m, isCloud: true, cloudPhase: Float(i) * 1.15, emissiveBoost: 0, castsShadow: false))
            }
        } else {
            // Northern horizon snow-capped alpine peaks sized so white snow ridges clearly crown the upper valley!
            let peakCount = 7
            for i in 0..<peakCount {
                let t = Float(i) / Float(peakCount - 1)
                let sx = CGFloat(100.0 + t * 1080.0 + (hash2D(i, 41, seed) - 0.5) * 60.0)
                let sy = CGFloat(58.0 + hash2D(i, 19, seed) * 34.0)
                let pw = AutoChessVoxelProjection.screenToWorld(CGPoint(x: sx, y: sy), z: 3.4)
                if nearestNodeDist(pw.x, pw.y) < 7.2 { continue }
                let sXY = 0.36 + hash2D(i, 7, seed) * 0.14
                let sZ = 0.25 + hash2D(i, 13, seed) * 0.09
                let pz = max(2.2, terrainZ(pw.x, pw.y) - 0.7)
                let m = translation(SIMD3(pw.x, pw.y, pz)) * scale3(sXY, sXY * 0.9, sZ)
                builtProps.append(VoxelMapPropInstance(meshKey: "mountainPeak", model: m, isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true))
            }
            // Dramatic Waterfall Gorge feeding the upper river edge!
            let wfX = max(b.minX + 12, min(b.maxX - 12, Float(-12.0 + Float(seed % 24))))
            let wfY = riverCenterY(wfX) + 3.2
            if nearestNodeDist(wfX, wfY) > 7.5 {
                let m = translation(SIMD3(wfX, wfY, terrainZ(wfX, wfY) - 0.1)) * scale(0.34)
                builtProps.append(VoxelMapPropInstance(meshKey: "waterfallGorge", model: m, isCloud: false, cloudPhase: 0, emissiveBoost: 0.30, castsShadow: true))
            }
        }

        // 6. LivingWorld 4-Biome Realistic-Scale Ecological Flora (tall giant oaks/pines towering beside cottages!)
        func biomePalette(at wx: Float, _ wy: Float) -> (trees: [VoxelTreeKind], flora: [VoxelFloraKind]) {
            if isSky {
                return ([.skyGold, .skyGold, .skySakura, .birch], [.floweringShrub, .wildflowerBed, .fernCluster])
            }
            if bossWorlds.contains(where: { hypot($0.x - wx, $0.y - wy) < 13.5 }) {
                return ([.alpinePine, .cypress, .ancientOak, .alpinePine], [.berryBush, .fernCluster, .wildflowerBed, .riverBoulders])
            }
            let n1 = sin(wx * 0.068 + phase) * cos(wy * 0.072 - phase * 0.7)
            let n2 = sin((wx * 0.042 - wy * 0.050) + phase * 1.3)
            let bVal = max(0, min(1, 0.5 + 0.34 * n1 + 0.22 * n2))
            if bVal > 0.56 {
                return ([.autumnOak, .autumnMaple, .birch, .autumnOak], [.autumnShrub, .berryBush, .mossyLogMushroom, .fernCluster, .wildflowerBed])
            }
            if bVal < 0.38 {
                return ([.blossom, .birch, .willow, .oak], [.floweringShrub, .wildflowerBed, .fernCluster, .berryBush])
            }
            return ([.ancientOak, .oak, .birch, .blossom, .autumnMaple, .alpinePine], [.floweringShrub, .berryBush, .fernCluster, .mossyLogMushroom, .wildflowerBed])
        }

        // Keep the foreground corridor south of each landmark clear so tall trees never hide heroes/badges
        func clearsLandmarkFront(_ wx: Float, _ wy: Float) -> Bool {
            for nw in nodeWorlds {
                if hypot(wx - nw.pos.x, wy - (nw.pos.y - 2.6)) < 5.2 { return false }
            }
            return true
        }

        var treePositions: [SIMD2<Float>] = []
        let targetTrees = isSky ? 66 : 155

        // Layer A: Realistic-height biome woodland groves + waist-high companion undergrowth hugging every tree root!
        for attempt in 0..<(targetTrees * 18) {
            if treePositions.count >= targetTrees { break }
            let wx = b.minX + 2.5 + hash2D(attempt * 13, 7, seed) * (spanX - 5.0)
            let wy = b.minY + 2.5 + hash2D(attempt * 17, 29, seed ^ 0x99) * (spanY - 6.0)
            let rDist = distToRoads(wx, wy)
            let nDist = nearestNodeDist(wx, wy)
            if rDist < (isSky ? 2.6 : 3.0) || nDist < (isSky ? 5.8 : 6.4) { continue }
            if !clearsLandmarkFront(wx, wy) { continue }
            if bridgeCenters.contains(where: { hypot($0.x - wx, $0.y - wy) < 4.5 }) { continue }
            if isSky && skyIslandAlpha(wx, wy, nDist, rDist) < 0.64 { continue }
            if !isSky && waterDepthAt(wx, wy, nDist) > 0.06 { continue }
            if treePositions.contains(where: { hypot($0.x - wx, $0.y - wy) < (isSky ? 3.3 : 3.0) }) { continue }
            treePositions.append(SIMD2(wx, wy))

            let (trees, flora) = biomePalette(at: wx, wy)
            let tKind = trees[Int(hash2D(attempt, 71, seed) * Float(trees.count)) % trees.count]
            let sizeRoll = hash2D(attempt, 41, seed)
            let baseScale: Float
            switch tKind {
            case .ancientOak:
                baseScale = 0.36 + sizeRoll * 0.08
            case .alpinePine, .cypress:
                baseScale = 0.34 + sizeRoll * 0.10
            default:
                // Occasional young saplings (0.23) mixed among mature realistic canopies (0.28...0.37)
                baseScale = sizeRoll < 0.14 ? 0.23 : (0.28 + sizeRoll * 0.09)
            }
            let rot = hash2D(attempt, 19, seed) * Float.pi * 2
            let zBase = terrainZ(wx, wy)
            builtProps.append(VoxelMapPropInstance(
                meshKey: "tree:\(tKind)",
                model: translation(SIMD3(wx, wy, zBase)) * rotationZ(rot) * scale(baseScale),
                isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: true
            ))

            // 2-3 lush waist-high companion shrubs / ferns / wildflowers / mossy logs hugging the tree roots!
            let compCount = isSky ? 2 : 3
            for ci in 0..<compCount {
                let ang = hash2D(attempt * 5 + ci, 83, seed) * Float.pi * 2
                let rad: Float = 1.8 + hash2D(attempt * 3 + ci, 97, seed) * 1.9
                let cx = wx + cos(ang) * rad
                let cy = wy + sin(ang) * rad
                let cnDist = nearestNodeDist(cx, cy)
                let crDist = distToRoads(cx, cy)
                if crDist < 2.2 || cnDist < 4.9 { continue }
                if isSky && skyIslandAlpha(cx, cy, cnDist, crDist) < 0.56 { continue }
                if !isSky && waterDepthAt(cx, cy, cnDist) > 0.04 { continue }
                let fKind = flora[Int(hash2D(attempt + ci, 113, seed) * Float(flora.count)) % flora.count]
                let fRoll = hash2D(attempt + ci, 131, seed)
                let fs: Float
                switch fKind {
                case .floweringShrub, .autumnShrub, .berryBush: fs = 0.22 + fRoll * 0.06
                case .cattailReeds, .fernCluster, .mossyLogMushroom, .riverBoulders: fs = 0.22 + fRoll * 0.08
                case .wildflowerBed: fs = 0.20 + fRoll * 0.05
                case .lilyPadLotus: fs = 0.28 + fRoll * 0.06
                }
                builtProps.append(VoxelMapPropInstance(
                    meshKey: "flora:\(fKind)",
                    model: translation(SIMD3(cx, cy, terrainZ(cx, cy))) * rotationZ(ang) * scale(fs),
                    isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false
                ))
            }
        }

        // Layer B: Waterfront ecosystem (tall weeping willows, shoulder-high cattail reeds, river boulders & lotus pads!)
        if !isSky {
            for i in 0..<26 {
                let wx = b.minX + 5.0 + Float(i) / 25.0 * (spanX - 10.0)
                let side: Float = i % 2 == 0 ? 1.0 : -1.0
                let wy = riverCenterY(wx) + side * (2.6 + hash2D(i, 61, seed) * 0.9)
                let nDist = nearestNodeDist(wx, wy), rDist = distToRoads(wx, wy)
                if nDist < 5.0 || rDist < 2.4 || bridgeCenters.contains(where: { hypot($0.x - wx, $0.y - wy) < 4.2 }) { continue }
                if waterDepthAt(wx, wy, nDist) > 0.06 { continue }
                let fKey = i % 4 == 0 ? "tree:willow" : (i % 3 == 0 ? "flora:riverBoulders" : (i % 2 == 0 ? "flora:cattailReeds" : "flora:fernCluster"))
                let s: Float = fKey == "tree:willow" ? 0.30 : (0.24 + hash2D(i, 89, seed) * 0.06)
                builtProps.append(VoxelMapPropInstance(
                    meshKey: fKey,
                    model: translation(SIMD3(wx, wy, terrainZ(wx, wy))) * rotationZ(hash2D(i, 23, seed) * 6.28) * scale(s),
                    isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: fKey == "tree:willow"
                ))
            }
            // Lush floating lily pads & pink lotus blossoms on the lake surface
            for i in 0..<10 {
                let ang = Float(i) / 10.0 * Float.pi * 2.0 + 0.2
                let rad: Float = i % 2 == 0 ? 0.56 : 0.80
                let lx = lakeCenter.x + cos(ang) * lakeRX * rad
                let ly = lakeCenter.y + sin(ang) * lakeRY * rad
                if nearestNodeDist(lx, ly) < 4.2 { continue }
                builtProps.append(VoxelMapPropInstance(
                    meshKey: "flora:lilyPadLotus",
                    model: translation(SIMD3(lx, ly, -0.05)) * rotationZ(ang) * scale(0.28 + hash2D(i, 47, seed) * 0.06),
                    isCloud: false, cloudPhase: 0, emissiveBoost: 0, castsShadow: false
                ))
            }
        }

        // Layer C: Carpeted glade undergrowth (wildflowers, ferns, shrubs & sky crystals)
        let targetCarpet = isSky ? 85 : 220
        for attempt in 0..<(targetCarpet * 6) {
            if attempt >= targetCarpet * 2 && builtProps.count > 920 { break }
            let wx = b.minX + 3.0 + hash2D(attempt * 19, 137, seed ^ 0x5A) * (spanX - 6.0)
            let wy = b.minY + 3.0 + hash2D(attempt * 23, 149, seed ^ 0xC3) * (spanY - 8.0)
            let nDist = nearestNodeDist(wx, wy), rDist = distToRoads(wx, wy)
            if rDist < 2.3 || nDist < 4.8 { continue }
            if isSky && skyIslandAlpha(wx, wy, nDist, rDist) < 0.62 { continue }
            if !isSky && waterDepthAt(wx, wy, nDist) > 0.04 { continue }
            let (_, flora) = biomePalette(at: wx, wy)
            let pickKey: String
            let emissive: Float
            let s: Float
            let r = hash2D(attempt, 173, seed)
            if isSky && hash2D(attempt, 211, seed) < 0.22 {
                pickKey = "skyCrystal"; emissive = 0.35; s = 0.26
            } else {
                let fk = flora[Int(hash2D(attempt, 193, seed) * Float(flora.count)) % flora.count]
                pickKey = "flora:\(fk)"; emissive = 0
                switch fk {
                case .floweringShrub, .autumnShrub, .berryBush: s = 0.22 + r * 0.06
                case .cattailReeds, .fernCluster, .mossyLogMushroom, .riverBoulders: s = 0.22 + r * 0.07
                case .wildflowerBed: s = 0.20 + r * 0.05
                case .lilyPadLotus: s = 0.28 + r * 0.05
                }
            }
            builtProps.append(VoxelMapPropInstance(
                meshKey: pickKey,
                model: translation(SIMD3(wx, wy, terrainZ(wx, wy))) * rotationZ(hash2D(attempt, 157, seed) * 6.28) * scale(s),
                isCloud: false, cloudPhase: 0, emissiveBoost: emissive, castsShadow: false
            ))
            if attempt >= targetCarpet { break }
        }

        return BuiltWorld(
            maskW: maskW, maskH: maskH, maskBytes: maskBytes,
            heightGrid: heightGrid, heightGridW: hW, heightGridH: hH,
            terrainVerts: terrainVerts, waterVerts: waterVerts,
            uniforms: uniforms, props: builtProps
        )
    }

    // MARK: - MTKViewDelegate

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
        guard let tex = device.makeTexture(descriptor: desc) else { throw ShadowLabError.setup("无法分配 3D 地图深度缓冲") }
        mainDepthTexture = tex
        return tex
    }

    private func encodeFrame(
        command: MTLCommandBuffer,
        finalPass: MTLRenderPassDescriptor,
        width: Int,
        height: Int,
        time: Float
    ) throws {
        stateLock.lock()
        let tBuf = terrainBuffer
        let tCount = terrainVertexCount
        let wBuf = waterBuffer
        let wCount = waterVertexCount
        let maskTex = terrainMaskTexture
        let hGrid = heightGrid
        let hW = heightGridW
        let hH = heightGridH
        var tUniforms = terrainUniforms
        let curProps = props
        let curHeroes = heroActors
        let theme = currentTheme
        stateLock.unlock()

        tUniforms.biomeParams.z = time

        let sunDir = simd_normalize(SIMD3<Float>(-0.56, -0.44, 1.12))
        let lightView = ShadowLabMath.lookAt(eye: sunDir * 72.0, target: .zero, up: SIMD3(0, 0, 1))
        let lightProj = ShadowLabMath.orthographic(halfWidth: 62.0, halfHeight: 50.0, near: 1.0, far: 175.0)
        let lightViewProj = lightProj * lightView

        let skyTop: SIMD3<Float> = theme == .skyIsland ? SIMD3(0.20, 0.52, 0.88) : SIMD3(0.30, 0.60, 0.88)
        let skyHorizon: SIMD3<Float> = theme == .skyIsland ? SIMD3(0.76, 0.91, 0.99) : SIMD3(0.84, 0.90, 0.80)

        var frameU = VoxelMapFrameUniforms(
            viewProj: AutoChessVoxelProjection.viewProj,
            lightViewProj: lightViewProj,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(AutoChessVoxelProjection.eye, 0.0042),
            skyTop: SIMD4(skyTop, 1.0),
            skyHorizon: SIMD4(skyHorizon, 1.0),
            options: SIMD4(1.0, 1.0 / Float(shadowSize), 0.92, 0.72)
        )

        // 3-iteration ray-heightfield intersection so heroes stand cleanly on elevated plateaus with 0.0px name-pill alignment!
        var heroDraws: [(VoxelMapGPUMesh, VoxelMapDrawUniforms)] = []
        heroDraws.reserveCapacity(curHeroes.count)
        for actor in curHeroes {
            let gpu = heroGPU(for: actor.style)
            var hz: Float = 0.0
            var wpt = AutoChessVoxelProjection.screenToWorld(actor.screenPosition, z: hz)
            for _ in 0..<3 {
                wpt = AutoChessVoxelProjection.screenToWorld(actor.screenPosition, z: hz)
                hz = Self.sampleHeight(grid: hGrid, w: hW, h: hH, wx: wpt.x, wy: wpt.y)
            }
            wpt = AutoChessVoxelProjection.screenToWorld(actor.screenPosition, z: hz)
            let model = Self.translation(SIMD3(wpt.x, wpt.y, hz + actor.bobOffset))
                * Self.rotationZ(actor.facingAngle)
                * Self.scale(actor.scale)
            heroDraws.append((gpu, VoxelMapDrawUniforms(model: model, normalMatrix: model, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.18, 1.0, 0.0, 0.0))))
        }

        // 1. Directional Shadow Pass (2048×2048) — includes 3D terrain on Meadow so plateaus & cliffs cast real shadows!
        let shPass = MTLRenderPassDescriptor()
        shPass.depthAttachment.texture = shadowMap
        shPass.depthAttachment.loadAction = .clear
        shPass.depthAttachment.storeAction = .store
        shPass.depthAttachment.clearDepth = 1.0
        if let shEnc = command.makeRenderCommandEncoder(descriptor: shPass) {
            shEnc.setDepthStencilState(depthStateWrite)
            shEnc.setCullMode(.back)
            shEnc.setFrontFacing(.counterClockwise)
            shEnc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)

            if theme != .skyIsland, let tBuf, tCount > 0 {
                shEnc.setRenderPipelineState(terrainShadowPipeline)
                shEnc.setDepthBias(2.2, slopeScale: 2.8, clamp: 0.02)
                shEnc.setVertexBuffer(tBuf, offset: 0, index: 0)
                shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: tCount)
                shEnc.setDepthBias(0, slopeScale: 0, clamp: 0)
            }

            shEnc.setRenderPipelineState(shadowPipeline)
            for p in curProps where p.castsShadow {
                guard let gpu = meshLibrary[p.meshKey], let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                var u = VoxelMapDrawUniforms(model: p.model, normalMatrix: p.model, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0))
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
            }
            for (gpu, var u) in heroDraws {
                guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
            }
            shEnc.endEncoding()
        }

        // 2. Main 3D Pass -> MeadowPostProcess offscreen target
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
            throw ShadowLabError.setup("无法创建 3D 体素大地图主通道")
        }

        // 2a. Sky Gradient
        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthStateNone)
        enc.setCullMode(.none)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // 2b. Smooth 4-Biome Ground Terrain (Cobblestone / Marble roads, Voronoi riverbed, PCF shadows!)
        if let tBuf, tCount > 0, let maskTex {
            enc.setRenderPipelineState(terrainPipeline)
            enc.setDepthStencilState(depthStateWrite)
            enc.setCullMode(.none)
            enc.setVertexBuffer(tBuf, offset: 0, index: 0)
            enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&tUniforms, length: MemoryLayout<VoxelTerrainUniforms>.stride, index: 2)
            enc.setFragmentTexture(shadowMap, index: 0)
            enc.setFragmentTexture(maskTex, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: tCount)
        }

        // 2c. Translucent Animated Crystal Water Surface
        if theme != .skyIsland, let wBuf, wCount > 0, let maskTex {
            enc.setRenderPipelineState(waterPipeline)
            enc.setDepthStencilState(depthStateReadOnly)
            enc.setCullMode(.none)
            enc.setVertexBuffer(wBuf, offset: 0, index: 0)
            enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&tUniforms, length: MemoryLayout<VoxelTerrainUniforms>.stride, index: 2)
            enc.setFragmentTexture(shadowMap, index: 0)
            enc.setFragmentTexture(maskTex, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: wCount)
        }

        // 2d. 2× Sculpted Landmarks, Bridges, Mountains, 11 Tree Species, 9 Flora Species & Live 3D Heroes
        enc.setRenderPipelineState(opaquePipeline)
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)

        for p in curProps {
            guard let gpu = meshLibrary[p.meshKey], let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            var model = p.model
            if p.isCloud {
                model = Self.translation(SIMD3(sin(time * 0.35 + p.cloudPhase) * 1.6, 0, cos(time * 0.28 + p.cloudPhase) * 0.35)) * model
            }
            var u = VoxelMapDrawUniforms(model: model, normalMatrix: model, tint: SIMD4(1, 1, 1, 1), params: SIMD4(p.emissiveBoost, 1, 0, 0))
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
        }
        for (gpu, var u) in heroDraws {
            guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
        }

        // 2e. Translucent Sky Waterfall Ribbons
        enc.setRenderPipelineState(translucentPipeline)
        enc.setDepthStencilState(depthStateReadOnly)
        enc.setCullMode(.back)
        for p in curProps {
            guard let gpu = meshLibrary[p.meshKey], let buf = gpu.translucentBuffer, gpu.translucentCount > 0 else { continue }
            var u = VoxelMapDrawUniforms(model: p.model, normalMatrix: p.model, tint: SIMD4(1, 1, 1, 1), params: SIMD4(p.emissiveBoost, 1, 0, 0))
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.translucentCount)
        }
        enc.endEncoding()

        // 3. MeadowPostProcess macro-lens tilt-shift, bloom, warm haze, golden shafts & grade!
        let vp = MeadowViewport(size: CGSize(width: width, height: height), center: CGPoint(x: 640, y: 360), scale: 1.0)
        try postProcess.encode(command: command, target: finalPass, camera: vp, time: TimeInterval(time))
    }

    // MARK: - Synchronous Offscreen Snapshot

    func renderOffscreenSnapshot(width: Int = 1280, height: Int = 720, time: Float = 1.6) throws -> UIImage {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc), let command = queue.makeCommandBuffer() else {
            throw ShadowLabError.setup("无法分配 3D 地图离屏审图纹理")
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
            throw ShadowLabError.setup("离屏 PNG 生成失败")
        }
        return UIImage(cgImage: cg)
    }
}
