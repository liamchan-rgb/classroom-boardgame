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

// MARK: - Uniform Structs (Exact Match with VoxelShaders.metal)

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
}

// MARK: - Exact 1280×720 Orthographic Coordinate Bridge

enum AutoChessVoxelProjection {
    static let pixelsPerUnit: Float = 16.0
    static let pitch: Float = 0.88 // ~50.4° Meadow diorama angle
    static let sinP: Float = sin(pitch)
    static let cosP: Float = cos(pitch)
    static let halfWidth: Float = 40.0   // 1280 / 32
    static let halfHeight: Float = 22.5  // 720 / 32

    static func screenToWorld(_ pt: CGPoint) -> SIMD2<Float> {
        let wx = Float(pt.x - 640.0) / pixelsPerUnit
        let wy = Float(360.0 - pt.y) / (pixelsPerUnit * sinP)
        return SIMD2(wx, wy)
    }

    static func worldToScreen(_ world: SIMD3<Float>) -> CGPoint {
        let sx = 640.0 + CGFloat(world.x * pixelsPerUnit)
        let sy = 360.0 - CGFloat((world.y * sinP + world.z * cosP) * pixelsPerUnit)
        return CGPoint(x: sx, y: sy)
    }
}

// MARK: - Pure-Metal 3D Voxel World Map Renderer for Auto-Chess

final class AutoChessVoxelMapRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let shadowSize = 2048

    private let queue: MTLCommandQueue
    private let postProcess: MeadowPostProcess
    private let skyPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let opaquePipeline: MTLRenderPipelineState
    private let translucentPipeline: MTLRenderPipelineState
    private let depthStateWrite: MTLDepthStencilState
    private let depthStateReadOnly: MTLDepthStencilState
    private let depthStateNone: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private var mainDepthTexture: MTLTexture?

    private var meshLibrary: [String: VoxelMapGPUMesh] = [:]
    private var heroMeshCache: [VoxelHeroStyle: VoxelMapGPUMesh] = [:]
    private var terrainGPU: VoxelMapGPUMesh?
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

        var s = MeadowPostProcess.Settings.hd2d
        s.focus = 0.50
        s.clearHalfBand = 0.28
        s.smallReached = 0.44
        s.largeReached = 0.66
        s.tiltSmallSigma = 0.0018
        s.tiltLargeSigma = 0.0044
        s.bloomThreshold = 0.80
        s.bloomKnee = 0.18
        s.bloomSmall = 0.25
        s.bloomLarge = 0.14
        s.sCurve = 0.26
        s.saturation = 1.13
        s.warmHighlights = 0.025
        s.coolShadows = 0.026
        s.vignette = 0.22
        s.shaftIntensity = 0.058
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

        let skyDesc = MTLRenderPipelineDescriptor()
        skyDesc.vertexFunction = library.makeFunction(name: "voxelSkyVertex")
        skyDesc.fragmentFunction = library.makeFunction(name: "voxelSkyFragment")
        skyDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        skyDesc.depthAttachmentPixelFormat = .depth32Float
        self.skyPipeline = try device.makeRenderPipelineState(descriptor: skyDesc)

        let shDesc = MTLRenderPipelineDescriptor()
        shDesc.vertexFunction = library.makeFunction(name: "voxelShadowVertex")
        shDesc.fragmentFunction = nil
        shDesc.depthAttachmentPixelFormat = .depth32Float
        self.shadowPipeline = try device.makeRenderPipelineState(descriptor: shDesc)

        let opDesc = MTLRenderPipelineDescriptor()
        opDesc.vertexFunction = library.makeFunction(name: "voxelMainVertex")
        opDesc.fragmentFunction = library.makeFunction(name: "voxelMainFragment")
        opDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        opDesc.depthAttachmentPixelFormat = .depth32Float
        self.opaquePipeline = try device.makeRenderPipelineState(descriptor: opDesc)

        let trDesc = MTLRenderPipelineDescriptor()
        trDesc.vertexFunction = library.makeFunction(name: "voxelMainVertex")
        trDesc.fragmentFunction = library.makeFunction(name: "voxelMainFragment")
        trDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        trDesc.depthAttachmentPixelFormat = .depth32Float
        if let ca = trDesc.colorAttachments[0] {
            ca.isBlendingEnabled = true
            ca.sourceRGBBlendFactor = .sourceAlpha
            ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
            ca.sourceAlphaBlendFactor = .one
            ca.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        self.translucentPipeline = try device.makeRenderPipelineState(descriptor: trDesc)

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
        meshLibrary["rock"] = makeGPU(VoxelSculptedLibrary.buildRockCluster())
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

    func setPaused(_ paused: Bool) {
        self.paused = paused
    }

    func updateHeroes(_ actors: [VoxelMapHeroActor]) {
        stateLock.lock()
        self.heroActors = actors
        stateLock.unlock()
    }

    private func heroGPU(for style: VoxelHeroStyle) -> VoxelMapGPUMesh {
        stateLock.lock()
        if let cached = heroMeshCache[style] {
            stateLock.unlock()
            return cached
        }
        stateLock.unlock()
        let gpu = makeGPU(VoxelSculptedLibrary.buildSculptedHero(style: style))
        stateLock.lock()
        heroMeshCache[style] = gpu
        stateLock.unlock()
        return gpu
    }

    // MARK: - Build Sculpted 3D Voxel World from `AutoChessWorldTopology`

    func configure(topology: AutoChessWorldTopology, clearedStages: Int, async: Bool = true) {
        let sig = "\(topology.signature):c\(clearedStages)"
        stateLock.lock()
        if builtSignature == sig {
            stateLock.unlock()
            onReady?()
            return
        }
        buildGeneration += 1
        let gen = buildGeneration
        stateLock.unlock()

        // Ensure all landmark meshes exist on current thread (tiny & cached)
        var landmarkKeys: [Int: String] = [:]
        for node in topology.nodes {
            let res = landmarkGPU(asset: node.asset, role: node.role, theme: topology.theme)
            landmarkKeys[node.id] = res.key
        }

        let work = { [weak self] in
            guard let self else { return }
            let (terrainMesh, builtProps) = Self.buildWorldGeometry(
                topology: topology,
                landmarkKeys: landmarkKeys
            )
            let gpuTerrain = self.makeGPU(terrainMesh)
            self.stateLock.lock()
            guard self.buildGeneration == gen else {
                self.stateLock.unlock()
                return
            }
            self.terrainGPU = gpuTerrain
            self.props = builtProps
            self.currentTheme = topology.theme
            self.builtSignature = sig
            self.postProcess.settings.haze = topology.theme == .skyIsland
                ? SIMD4(0.76, 0.89, 0.98, 0.08)
                : SIMD4(0.86, 0.80, 0.68, 0.07)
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

    private static func hash2D(_ x: Int, _ y: Int, _ seed: UInt64) -> Float {
        var h = UInt64(bitPattern: Int64(x &* 374761393 &+ y &* 668265263)) ^ seed
        h = (h ^ (h >> 30)) &* 0xbf58476d1ce4e5b9
        h = (h ^ (h >> 27)) &* 0x94d049bb133111eb
        h = h ^ (h >> 31)
        return Float(h & 0xFFFF) / 65535.0
    }

    private static func translation(_ p: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(p.x, p.y, p.z, 1)))
    }

    private static func scale(_ s: Float) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(s, 0, 0, 0), SIMD4(0, s, 0, 0), SIMD4(0, 0, s, 0), SIMD4(0, 0, 0, 1)))
    }

    private static func rotationZ(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (SIMD4(c, s, 0, 0), SIMD4(-s, c, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1)))
    }

    private static func buildWorldGeometry(
        topology: AutoChessWorldTopology,
        landmarkKeys: [Int: String]
    ) -> (VoxelMeshData, [VoxelMapPropInstance]) {
        // 176×132×10 terrain grid at 0.50 world units per voxel (covers X∈[-44,+44], Y∈[-33,+33])
        let sx = 176, sy = 132, sz = 10
        let baseZ = 5
        let vScale: Float = 0.50
        let originOffset = SIMD3<Float>(-Float(sx) * 0.5, -Float(sy) * 0.5, -Float(baseZ + 1))
        var g = VoxelGrid(sizeX: sx, sizeY: sy, sizeZ: sz)

        // Precompute road segments & node centers in world units
        struct RoadSeg { let ax: Float; let ay: Float; let bx: Float; let by: Float; let minX: Float; let maxX: Float; let minY: Float; let maxY: Float }
        var roadSegs: [RoadSeg] = []
        for r in topology.roads {
            let wpts = r.points.map { AutoChessVoxelProjection.screenToWorld($0) }
            for i in 0..<max(0, wpts.count - 1) {
                let a = wpts[i], b = wpts[i + 1]
                roadSegs.append(RoadSeg(
                    ax: a.x, ay: a.y, bx: b.x, by: b.y,
                    minX: min(a.x, b.x) - 3.6, maxX: max(a.x, b.x) + 3.6,
                    minY: min(a.y, b.y) - 3.6, maxY: max(a.y, b.y) + 3.6
                ))
            }
        }
        func distToRoads(_ wx: Float, _ wy: Float) -> Float {
            var best: Float = 999
            for seg in roadSegs {
                if wx < seg.minX || wx > seg.maxX || wy < seg.minY || wy > seg.maxY { continue }
                let dx = seg.bx - seg.ax, dy = seg.by - seg.ay
                let len2 = max(1e-4, dx * dx + dy * dy)
                let t = max(0, min(1, ((wx - seg.ax) * dx + (wy - seg.ay) * dy) / len2))
                let d = hypot(wx - (seg.ax + t * dx), wy - (seg.ay + t * dy))
                if d < best { best = d }
            }
            return best
        }

        let nodeWorlds: [(node: AutoChessWorldNode, pos: SIMD2<Float>, lmPos: SIMD2<Float>)] = topology.nodes.map { n in
            let apron = AutoChessVoxelProjection.screenToWorld(n.position)
            let lm = AutoChessVoxelProjection.screenToWorld(CGPoint(x: n.position.x, y: n.position.y - 20))
            return (n, apron, lm)
        }
        func nearestNodeDist(_ wx: Float, _ wy: Float) -> Float {
            var best: Float = 999
            for nw in nodeWorlds {
                let d = min(hypot(wx - nw.pos.x, wy - nw.pos.y), hypot(wx - nw.lmPos.x, wy - nw.lmPos.y))
                if d < best { best = d }
            }
            return best
        }

        let seed = topology.boardSeed == 0 ? 482917 : topology.boardSeed
        let isSky = topology.theme == .skyIsland

        // Cohesive palettes
        let meadowGrass: [UInt32] = [0x6CA843, 0x76B249, 0x629D3C, 0x7EB952]
        let meadowLush: [UInt32] = [0x589639, 0x4E8934, 0x66A442]
        let skyGrass: [UInt32] = [0x7BC25C, 0x88CC66, 0x70B552]
        let cobble: [UInt32] = [0xE3CFA5, 0xD8C193, 0xEADAB6, 0xCCB486]
        let cobbleCurb = VoxelCell(hex: 0xB89F74)
        let stoneLight = VoxelCell(hex: 0xCFCAC0)
        let stoneMid = VoxelCell(hex: 0xACA69A)
        let stoneDark = VoxelCell(hex: 0x79746A)
        let dirt = VoxelCell(hex: 0x996F47)
        let limestone = VoxelCell(hex: 0xC9BFA8)
        let limestoneDark = VoxelCell(hex: 0x9C907A)
        let marbleLight = VoxelCell(hex: 0xE6E0D0)
        let marbleGold = VoxelCell(hex: 0xD9B34E)
        let waterMid = VoxelCell(hex: 0x42B8CF, alpha: 205, material: .water)
        let waterDeep = VoxelCell(hex: 0x2C98B2, alpha: 220, material: .water)
        let waterFoam = VoxelCell(hex: 0xDCF7FC, alpha: 235, material: .water)
        let bridgeWood = VoxelCell(hex: 0xA8703C)
        let bridgeRail = VoxelCell(hex: 0x6C4523)

        // Track occupied road/water grid for props
        var isBlockedForTree = [Bool](repeating: false, count: sx * sy)
        var isWaterCell = [Bool](repeating: false, count: sx * sy)
        let streamPhase = Float(seed % 100) * 0.13

        for y in 0..<sy {
            let wy = (Float(y) + 0.5 + originOffset.y) * vScale
            for x in 0..<sx {
                let wx = (Float(x) + 0.5 + originOffset.x) * vScale
                let rDist = distToRoads(wx, wy)
                let nDist = nearestNodeDist(wx, wy)
                let hVal = hash2D(x, y, seed)
                let idx = y * sx + x

                if isSky {
                    // Floating archipelago island beneath nodes + marble sky-bridges along roads!
                    let onIsland = nDist < 9.2 + sin(wx * 0.25 + streamPhase) * 1.4
                    let onBridge = rDist < 1.35
                    if !onIsland && !onBridge {
                        isBlockedForTree[idx] = true
                        continue
                    }
                    if onBridge && !onIsland {
                        let isRail = rDist > 0.98
                        g.set(x, y, baseZ, isRail ? marbleGold : marbleLight)
                        if isRail && (x + y) % 5 == 0 {
                            g.set(x, y, baseZ + 1, marbleLight)
                        }
                        isBlockedForTree[idx] = true
                        continue
                    }
                    // Inverted floating limestone underside
                    let edgeRatio = max(0, 1.0 - nDist / 9.8)
                    let bottomZ = max(0, baseZ - Int((edgeRatio * 4.5 + hVal * 1.2).rounded()))
                    for z in bottomZ...baseZ {
                        if z == baseZ {
                            if nDist < 3.4 {
                                let ring = nDist > 2.8
                                g.set(x, y, z, ring ? marbleGold : marbleLight)
                            } else if rDist < 1.30 {
                                g.set(x, y, z, rDist > 0.96 ? marbleGold : marbleLight)
                            } else {
                                g.set(x, y, z, VoxelCell(hex: skyGrass[min(2, Int(hVal * 3))]))
                            }
                        } else if z == baseZ - 1 {
                            g.set(x, y, z, dirt)
                        } else {
                            g.set(x, y, z, ((x + y + z) % 2 == 0) ? limestone : limestoneDark)
                        }
                    }
                    if nDist < 5.6 || rDist < 2.2 {
                        isBlockedForTree[idx] = true
                    }
                } else {
                    // Sunlit Meadow world with meandering crystal stream & subtle elevated rim hills!
                    let streamY = -5.5 + sin(wx * 0.085 + streamPhase) * 8.5 + cos(wx * 0.14) * 2.2
                    let dStream = abs(wy - streamY)
                    let pondDist = hypot((wx - 24.0) / 8.5, (wy + 10.0) / 6.0)
                    let inWater = (dStream < 2.05 || pondDist < 1.0) && nDist > 4.2

                    // Organic undulating hillside terrace ridges along northern edges
                    let ridge1Y = 17.0 + sin(wx * 0.10 + streamPhase) * 3.0 + cos(wx * 0.21) * 1.3
                    let ridge2Y = 23.0 + sin(wx * 0.09 + streamPhase + 1.2) * 2.5 + cos(wx * 0.18) * 1.0
                    let nearEdgeHill = (wy > ridge1Y && nDist > 7.5 && rDist > 3.6 && !inWater)
                    let hillH = nearEdgeHill ? (wy > ridge2Y ? 2 : 1) : 0

                    for z in 0...(baseZ + hillH) {
                        if z < baseZ - 1 {
                            g.set(x, y, z, ((x + y + z) % 3 == 0) ? stoneMid : stoneDark)
                        } else if z == baseZ - 1 {
                            g.set(x, y, z, inWater ? waterDeep : dirt)
                        } else if z == baseZ {
                            if inWater && rDist < 1.45 {
                                // Wooden bridge crossing over water!
                                let isRail = rDist > 1.05
                                g.set(x, y, z, isRail ? bridgeRail : bridgeWood)
                                if isRail && (x + y) % 4 == 0 {
                                    g.set(x, y, z + 1, bridgeRail)
                                }
                            } else if inWater {
                                isWaterCell[idx] = true
                                let foam = (pondDist > 0.80 && pondDist < 1.0) || (dStream > 1.55 && dStream < 2.05 && hVal > 0.55)
                                g.set(x, y, z, foam ? waterFoam : waterMid)
                            } else if nDist < 3.4 {
                                let border = nDist > 2.85
                                g.set(x, y, z, border ? stoneMid : stoneLight)
                            } else if rDist < 1.42 {
                                g.set(x, y, z, rDist > 1.06 ? cobbleCurb : VoxelCell(hex: cobble[min(3, Int(hVal * 4))]))
                            } else {
                                let bank = dStream < 3.1 || pondDist < 1.3
                                let pal = bank ? meadowLush : meadowGrass
                                g.set(x, y, z, VoxelCell(hex: pal[min(pal.count - 1, Int(hVal * Float(pal.count)))]))
                            }
                        } else {
                            // Elevated hill blocks
                            g.set(x, y, z, z == baseZ + hillH ? VoxelCell(hex: meadowGrass[min(3, Int(hVal * 4))]) : dirt)
                        }
                    }

                    if inWater || nDist < 5.4 || rDist < 2.4 {
                        isBlockedForTree[idx] = true
                    } else if hillH == 0 && hVal > 0.992 {
                        // Occasional tiny sunlit wildflower tuft
                        let fc: [UInt32] = [0xFFE166, 0xFF8FB1, 0x99D1FF, 0xFFFFFF]
                        g.set(x, y, baseZ + 1, VoxelCell(hex: fc[Int(hash2D(x + 9, y, seed) * 4)]))
                    }
                }
            }
        }

        let terrainMesh = VoxelMesher.mesh(g, originOffset: originOffset, voxelScale: vScale, skipBottomFaceAtZ0: true)

        // Place 2× sculpted landmarks behind each road apron
        var builtProps: [VoxelMapPropInstance] = []
        for nw in nodeWorlds {
            guard let lmKey = landmarkKeys[nw.node.id] else { continue }
            let lmScale: Float = (nw.node.role == .finalBoss || nw.node.role == .showdown) ? 0.28 : (nw.node.role == .camp ? 0.25 : 0.23)
            let m = translation(SIMD3(nw.lmPos.x, nw.lmPos.y, 0.02)) * scale(lmScale)
            builtProps.append(VoxelMapPropInstance(meshKey: lmKey, model: m, isCloud: false, cloudPhase: 0, emissiveBoost: 0.15))

            // Warm flanking lanterns beside each landmark apron
            let lanternKey = isSky ? "lanternCyan" : "lanternWarm"
            for side: Float in [-2.6, 2.6] {
                let lx = nw.pos.x + side
                let ly = nw.pos.y - 0.8
                let lm = translation(SIMD3(lx, ly, 0.02)) * scale(0.18)
                builtProps.append(VoxelMapPropInstance(meshKey: lanternKey, model: lm, isCloud: false, cloudPhase: 0, emissiveBoost: 0.35))
            }
        }

        // Scatter 2× sculpted trees, rocks & sky crystals in open non-road spaces
        var placedTreePositions: [SIMD2<Float>] = []
        let targetProps = isSky ? 34 : 76
        let treeKinds: [VoxelTreeKind] = isSky ? [.skyGold, .skySakura] : [.oak, .oak, .pine, .autumnMaple, .blossom]

        for attempt in 0..<(targetProps * 18) {
            if placedTreePositions.count >= targetProps { break }
            let hx = hash2D(attempt * 13, 7, seed)
            let hy = hash2D(attempt * 17, 29, seed ^ 0x99)
            let gx = 4 + Int(hx * Float(sx - 8))
            let gy = 4 + Int(hy * Float(sy - 8))
            guard gx >= 0, gx < sx, gy >= 0, gy < sy else { continue }
            if isBlockedForTree[gy * sx + gx] { continue }

            let wx = (Float(gx) + 0.5 + originOffset.x) * vScale
            let wy = (Float(gy) + 0.5 + originOffset.y) * vScale
            // Keep clean visual spacing between trees
            if placedTreePositions.contains(where: { hypot($0.x - wx, $0.y - wy) < (isSky ? 4.4 : 3.4) }) { continue }
            placedTreePositions.append(SIMD2(wx, wy))

            let rPick = hash2D(attempt, 101, seed)
            let ridge1Y = 17.0 + sin(wx * 0.10 + streamPhase) * 3.0 + cos(wx * 0.21) * 1.3
            let ridge2Y = 23.0 + sin(wx * 0.09 + streamPhase + 1.2) * 2.5 + cos(wx * 0.18) * 1.0
            let hillLift: Float = (!isSky && wy > ridge2Y) ? 1.0 : ((!isSky && wy > ridge1Y) ? 0.5 : 0.0)
            if rPick < 0.14 {
                let key = isSky ? "skyCrystal" : "rock"
                let s = (isSky ? 0.22 : 0.20) + hash2D(attempt, 31, seed) * 0.08
                let rot = hash2D(attempt, 53, seed) * Float.pi * 2
                let m = translation(SIMD3(wx, wy, hillLift)) * rotationZ(rot) * scale(s)
                builtProps.append(VoxelMapPropInstance(meshKey: key, model: m, isCloud: false, cloudPhase: 0, emissiveBoost: isSky ? 0.35 : 0))
            } else {
                let kind = treeKinds[Int(hash2D(attempt, 71, seed) * Float(treeKinds.count)) % treeKinds.count]
                let s = (isSky ? 0.20 : 0.22) + hash2D(attempt, 41, seed) * 0.09
                let rot = hash2D(attempt, 19, seed) * Float.pi * 2
                let m = translation(SIMD3(wx, wy, hillLift)) * rotationZ(rot) * scale(s)
                builtProps.append(VoxelMapPropInstance(meshKey: "tree:\(kind)", model: m, isCloud: false, cloudPhase: 0, emissiveBoost: 0))
            }
        }

        // Drifting voxel cumulus clouds beneath Sky Islands
        if isSky {
            let cloudCoords: [(Float, Float, Float, Float)] = [
                (-30, -14, -4.5, 0.72), (28, -12, -5.0, 0.85), (0, 15, -4.2, 0.90),
                (-24, 16, -4.8, 0.68), (24, 14, -4.0, 0.78), (-6, -18, -5.2, 0.82),
                (14, -2, -6.0, 0.70), (-16, 2, -5.5, 0.65)
            ]
            for (i, c) in cloudCoords.enumerated() {
                let m = translation(SIMD3(c.0, c.1, c.2)) * scale(c.3)
                builtProps.append(VoxelMapPropInstance(meshKey: "cloud", model: m, isCloud: true, cloudPhase: Float(i) * 1.15, emissiveBoost: 0))
            }
        }

        return (terrainMesh, builtProps)
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if !paused {
            elapsed += Float(min(0.1, max(0.0, now - lastFrameTime)))
        }
        lastFrameTime = now

        guard inFlight.wait(timeout: .now()) == .success else { return }
        guard let drawable = view.currentDrawable,
              let passDescriptor = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer() else {
            inFlight.signal()
            return
        }
        let w = Int(view.drawableSize.width)
        let h = Int(view.drawableSize.height)
        guard w > 0, h > 0 else { inFlight.signal(); return }

        do {
            try encodeFrame(command: command, finalPass: passDescriptor, width: w, height: h, time: elapsed)
            let sem = inFlight
            command.addCompletedHandler { _ in sem.signal() }
            command.present(drawable)
            command.commit()
        } catch {
            inFlight.signal()
        }
    }

    private func ensureMainDepth(width: Int, height: Int) throws -> MTLTexture {
        if let existing = mainDepthTexture, existing.width == width, existing.height == height {
            return existing
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: width, height: height, mipmapped: false
        )
        desc.storageMode = .private
        desc.usage = .renderTarget
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ShadowLabError.setup("无法分配 3D 地图深度缓冲")
        }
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
        let tGPU = terrainGPU
        let curProps = props
        let curHeroes = heroActors
        let theme = currentTheme
        stateLock.unlock()

        // Exact tilted orthographic camera (0-pixel alignment with 1280×720 SwiftUI overlays!)
        let eye = SIMD3<Float>(0, -70.0 * AutoChessVoxelProjection.cosP, 70.0 * AutoChessVoxelProjection.sinP)
        let viewMat = ShadowLabMath.lookAt(eye: eye, target: .zero, up: SIMD3(0, 0, 1))
        let projMat = ShadowLabMath.orthographic(
            halfWidth: AutoChessVoxelProjection.halfWidth,
            halfHeight: AutoChessVoxelProjection.halfHeight,
            near: 1.0, far: 180.0
        )
        let viewProj = projMat * viewMat

        let sunDir = simd_normalize(SIMD3<Float>(-0.56, -0.44, 1.15))
        let lightView = ShadowLabMath.lookAt(eye: sunDir * 68.0, target: .zero, up: SIMD3(0, 0, 1))
        let lightProj = ShadowLabMath.orthographic(halfWidth: 50.0, halfHeight: 38.0, near: 1.0, far: 160.0)
        let lightViewProj = lightProj * lightView

        let skyTop: SIMD3<Float> = theme == .skyIsland ? SIMD3(0.20, 0.52, 0.88) : SIMD3(0.32, 0.62, 0.88)
        let skyHorizon: SIMD3<Float> = theme == .skyIsland ? SIMD3(0.76, 0.91, 0.99) : SIMD3(0.84, 0.90, 0.80)

        var frameU = VoxelMapFrameUniforms(
            viewProj: viewProj,
            lightViewProj: lightViewProj,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(eye, 0.0040),
            skyTop: SIMD4(skyTop, 1.0),
            skyHorizon: SIMD4(skyHorizon, 1.0),
            options: SIMD4(1.0, 1.0 / Float(shadowSize), 0.90, 0.78)
        )

        let identity = matrix_identity_float4x4

        // Prepare hero draw list
        var heroDraws: [(VoxelMapGPUMesh, VoxelMapDrawUniforms)] = []
        heroDraws.reserveCapacity(curHeroes.count)
        for actor in curHeroes {
            let gpu = heroGPU(for: actor.style)
            let wpt = AutoChessVoxelProjection.screenToWorld(actor.screenPosition)
            let model = Self.translation(SIMD3(wpt.x, wpt.y, actor.bobOffset))
                * Self.rotationZ(actor.facingAngle)
                * Self.scale(actor.scale)
            let u = VoxelMapDrawUniforms(model: model, normalMatrix: model, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.15, 1.0, 0.0, 0.0))
            heroDraws.append((gpu, u))
        }

        // 1. Shadow Pass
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
            shEnc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)

            if let t = tGPU, let buf = t.opaqueBuffer, t.opaqueCount > 0 {
                var u = VoxelMapDrawUniforms(model: identity, normalMatrix: identity, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0))
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: t.opaqueCount)
            }
            for p in curProps where !p.isCloud {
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

        // 2. Main 3D Pass -> MeadowPostProcess offscreen worldTarget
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
        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthStateNone)
        enc.setCullMode(.none)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        enc.setRenderPipelineState(opaquePipeline)
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)

        if let t = tGPU, let buf = t.opaqueBuffer, t.opaqueCount > 0 {
            var u = VoxelMapDrawUniforms(model: identity, normalMatrix: identity, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0))
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: t.opaqueCount)
        }
        for p in curProps {
            guard let gpu = meshLibrary[p.meshKey], let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            var model = p.model
            if p.isCloud {
                model = Self.translation(SIMD3(sin(time * 0.35 + p.cloudPhase) * 1.4, 0, cos(time * 0.28 + p.cloudPhase) * 0.35)) * model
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

        // Translucent water pass
        enc.setRenderPipelineState(translucentPipeline)
        enc.setDepthStencilState(depthStateReadOnly)
        enc.setCullMode(.back)
        if let t = tGPU, let buf = t.translucentBuffer, t.translucentCount > 0 {
            var u = VoxelMapDrawUniforms(model: identity, normalMatrix: identity, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0))
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: t.translucentCount)
        }
        enc.endEncoding()

        // 3. MeadowPostProcess tilt-shift, bloom, warm haze, light shafts & grade!
        let vp = MeadowViewport(size: CGSize(width: width, height: height), center: CGPoint(x: 640, y: 360), scale: 1.0)
        try postProcess.encode(command: command, target: finalPass, camera: vp, time: TimeInterval(time))
    }

    // MARK: - Synchronous Offscreen Snapshot for Automated Audits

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
