import MetalKit
import UIKit
import simd
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Live 3D Hero Actor Passed from Auto-Chess State

struct VoxelMapHeroActor: Equatable {
    let id: String
    let style: VoxelHeroStyle
    /// Exact 3D world position on the elevation field so Metal heroes & SwiftUI name pills stay 0.00px locked.
    let worldPosition: SIMD3<Float>
    let facingAngle: Float
    let bobOffset: Float
    let scale: Float
    let teamColorHex: UInt32
    var isWalking: Bool = false
    var animPhase: Float = 0
}

struct VoxelMapBeacon: Equatable {
    let position: SIMD3<Float>
    let color: SIMD4<Float>
    let scale: Float
    let showSparkles: Bool
}

// MARK: - Uniform & Vertex Structs (Exact Match with VoxelShaders.metal)

private struct VoxelMapFrameUniforms {
    var viewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var sunDirTime: SIMD4<Float>
    var cameraPos: SIMD4<Float>
    var skyTop: SIMD4<Float>      // rgb = zenith sky, w = fogStart
    var skyHorizon: SIMD4<Float>
    var options: SIMD4<Float>
}

private struct VoxelMapDrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>
    var animParams: SIMD4<Float> = .zero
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
    let opaqueIndexed: Bool
    let translucentBuffer: MTLBuffer?
    let translucentCount: Int
    let translucentIndexed: Bool
}

private struct VoxelMapPropInstance {
    let meshKey: String
    let model: simd_float4x4
    let centerXY: SIMD2<Float>
    let centerZ: Float
    let cullRadius: Float
    let isCloud: Bool
    let cloudPhase: Float
    let emissiveBoost: Float
    let castsShadow: Bool
}

private struct VoxelAmbientCreature {
    enum Motion { case soar, flutter, hop, graze, swim, glowDrift }
    let motion: Motion
    let meshKey: String
    let anchor: SIMD3<Float>
    let orbitRadiusX: Float
    let orbitRadiusY: Float
    let speed: Float
    let phase: Float
    let scale: Float
    let emissive: Float
}

// MARK: - Dynamic 3D Telephoto Diorama Camera (Auto-Follow, Pan & Overview)

struct AutoChessVoxelCamera: Equatable {
    static let defaultCloseDistance: Float = 84.0
    static let forkDistance: Float = 92.0
    static let walkDistance: Float = 82.0
    static let marchZoomDistance: Float = 64.0
    static let overviewDistance: Float = 152.0
    static let maxPanX: Float = 52.0
    static let minPanY: Float = -32.0
    static let maxPanY: Float = 36.0

    var target: SIMD2<Float> = .zero
    var distance: Float = AutoChessVoxelCamera.defaultCloseDistance
    var pitch: Float = 0.66 // ~38° diorama elevation
    var fovY: Float = 26.0 * .pi / 180.0
    var aspect: Float = 1280.0 / 720.0

    var clampedTarget: SIMD2<Float> {
        SIMD2(
            max(-Self.maxPanX, min(Self.maxPanX, target.x)),
            max(Self.minPanY, min(Self.maxPanY, target.y))
        )
    }

    var eye: SIMD3<Float> {
        let t = clampedTarget
        return SIMD3(
            t.x,
            t.y - distance * cos(pitch),
            distance * sin(pitch)
        )
    }

    var viewMatrix: simd_float4x4 {
        let t = clampedTarget
        return ShadowLabMath.lookAt(eye: eye, target: SIMD3(t.x, t.y, 0.4), up: SIMD3(0, 0, 1))
    }

    var projMatrix: simd_float4x4 {
        let f = 1.0 / tan(fovY * 0.5)
        let near: Float = 6.0
        let far: Float = 420.0
        return simd_float4x4(columns: (
            SIMD4(f / max(aspect, 0.01), 0, 0, 0),
            SIMD4(0, f, 0, 0),
            SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, (near * far) / (near - far), 0)
        ))
    }

    var viewProj: simd_float4x4 { projMatrix * viewMatrix }
    var invViewProj: simd_float4x4 { simd_inverse(viewProj) }

    /// Exact world-to-1280×720 screen pixel projection.
    func worldToScreen(_ world: SIMD3<Float>) -> CGPoint {
        let clip = viewProj * SIMD4<Float>(world.x, world.y, world.z, 1.0)
        guard clip.w > 1e-4 else { return CGPoint(x: -9999, y: -9999) }
        let invW = 1.0 / clip.w
        let ndcX = clip.x * invW
        let ndcY = clip.y * invW
        return CGPoint(x: CGFloat((ndcX + 1.0) * 640.0), y: CGFloat((1.0 - ndcY) * 360.0))
    }

    /// Exact ray-plane intersection from 1280×720 screen pixel to horizontal plane Z = z.
    func screenToWorld(_ pt: CGPoint, z: Float = 0.0) -> SIMD2<Float> {
        let ndcX = Float(pt.x / 1280.0) * 2.0 - 1.0
        let ndcY = 1.0 - Float(pt.y / 720.0) * 2.0
        let ivp = invViewProj
        let near4 = ivp * SIMD4<Float>(ndcX, ndcY, 0.0, 1.0)
        let far4 = ivp * SIMD4<Float>(ndcX, ndcY, 1.0, 1.0)
        let nearP = SIMD3<Float>(near4.x, near4.y, near4.z) / max(near4.w, 1e-6)
        let farP = SIMD3<Float>(far4.x, far4.y, far4.z) / max(far4.w, 1e-6)
        let dir = farP - nearP
        let t = abs(dir.z) > 1e-5 ? ((z - nearP.z) / dir.z) : 0.0
        let hit = nearP + dir * t
        return SIMD2(hit.x, hit.y)
    }

    /// Approximate world units per horizontal screen pixel at the focal plane (for 1:1 drag panning).
    var worldSpanPerScreenPixel: Float {
        let visibleH = 2.0 * distance * tan(fovY * 0.5)
        let visibleW = visibleH * aspect
        return visibleW / 1280.0
    }
}

// MARK: - Shared Sprawling Elevation Map (0.00px Sync Between Metal Renderer & SwiftUI Overlays)

final class AutoChessVoxelElevationMap {
    /// Sprawling ~1.95× expansion: 1280×720 logical layout maps to 121.6×68.4 world units!
    static let worldPerPixel: Float = 0.095
    static let worldBounds: (minX: Float, maxX: Float, minY: Float, maxY: Float) = (
        minX: -86.0, maxX: 86.0, minY: -54.0, maxY: 58.0
    )
    static let gridX = 224
    static let gridY = 152

    struct NodeWorld {
        let node: AutoChessWorldNode
        let pos: SIMD2<Float>
        let lmPos: SIMD2<Float>
        let z: Float
        let islandRadius: Float
    }

    struct RoadSeg {
        let fromID: Int
        let toID: Int
        let ax: Float; let ay: Float; let az: Float
        let bx: Float; let by: Float; let bz: Float
        let minX: Float; let maxX: Float; let minY: Float; let maxY: Float
        let angle: Float
    }

    struct SkyBridgeSpan {
        let start: SIMD3<Float>
        let end: SIMD3<Float>
        let angle: Float
        let slope: Float
        let length: Float
    }

    let signature: String
    let isSky: Bool
    let seed: UInt64
    let phase: Float
    let streamPhase: Float
    let nodeZ: [Int: Float]
    let nodeWorlds: [NodeWorld]
    let nodeByID: [Int: NodeWorld]
    let bossWorlds: [SIMD2<Float>]
    let roadSegs: [RoadSeg]
    let skyBridgeSpans: [SkyBridgeSpan]
    let roadPolylineMap: [String: [SIMD3<Float>]]
    let heightGrid: [Float]
    let gridW: Int
    let gridH: Int
    let lakeCenter: SIMD2<Float>
    let lakeRX: Float
    let lakeRY: Float

    private static let cacheLock = NSLock()
    private static var cache: [String: AutoChessVoxelElevationMap] = [:]

    static func cached(for topology: AutoChessWorldTopology) -> AutoChessVoxelElevationMap {
        let sig = topology.signature
        cacheLock.lock()
        if let existing = cache[sig] { cacheLock.unlock(); return existing }
        cacheLock.unlock()
        let built = AutoChessVoxelElevationMap(topology: topology)
        cacheLock.lock()
        if cache.count > 8 { cache.removeAll(keepingCapacity: true) }
        cache[sig] = built
        cacheLock.unlock()
        return built
    }

    static func logicalToWorldXY(_ pt: CGPoint) -> SIMD2<Float> {
        SIMD2(Float(pt.x - 640.0) * worldPerPixel, Float(360.0 - pt.y) * worldPerPixel)
    }

    static func hash2D(_ x: Int, _ y: Int, _ seed: UInt64) -> Float {
        var h = UInt64(bitPattern: Int64(x &* 374761393 &+ y &* 668265263)) ^ seed
        h = (h ^ (h >> 30)) &* 0xbf58476d1ce4e5b9
        h = (h ^ (h >> 27)) &* 0x94d049bb133111eb
        h = h ^ (h >> 31)
        return Float(h & 0xFFFF) / 65535.0
    }

    static func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
        let denom = e1 - e0
        if abs(denom) < 1e-5 { return x >= e1 ? 1.0 : 0.0 }
        let t = max(0, min(1, (x - e0) / denom))
        return t * t * (3 - 2 * t)
    }

    func riverCenterY(_ wx: Float) -> Float {
        -6.0 + sin(wx * 0.052 + streamPhase) * 12.5 + cos(wx * 0.092) * 3.4
    }

    func rawWaterDepth(_ wx: Float, _ wy: Float) -> Float {
        if isSky { return 0 }
        let dStream = abs(wy - riverCenterY(wx))
        let dLake = hypot((wx - lakeCenter.x) / lakeRX, (wy - lakeCenter.y) / lakeRY)
        // Broad gentle shoreline slopes (5.0 -> 1.35) prevent vertical sawtooth banks!
        return max(Self.smoothstep(5.0, 1.35, dStream), Self.smoothstep(1.22, 0.35, dLake))
    }

    func waterDepthAt(_ wx: Float, _ wy: Float, _ nDist: Float) -> Float {
        if isSky { return 0 }
        return rawWaterDepth(wx, wy) * Self.smoothstep(4.4, 7.6, nDist)
    }

    func nearestNodeInfo(_ wx: Float, _ wy: Float) -> (dist: Float, z: Float, radius: Float, id: Int) {
        var best: Float = 999
        var bestZ: Float = 0
        var bestR: Float = 6.2
        var bestID = -1
        for nw in nodeWorlds {
            let d = min(hypot(wx - nw.pos.x, wy - nw.pos.y), hypot(wx - nw.lmPos.x, wy - nw.lmPos.y))
            if d < best {
                best = d; bestZ = nw.z; bestR = nw.islandRadius; bestID = nw.node.id
            }
        }
        return (best, bestZ, bestR, bestID)
    }

    func nearestNodeDist(_ wx: Float, _ wy: Float) -> Float {
        nearestNodeInfo(wx, wy).dist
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

    func skyIslandAlpha(_ wx: Float, _ wy: Float) -> Float {
        if !isSky { return 1.0 }
        var best: Float = 0
        let wobble = sin(wx * 0.28 + phase) * 0.48 + cos(wy * 0.26 - phase) * 0.42
        for nw in nodeWorlds {
            let d = hypot(wx - nw.pos.x, wy - nw.pos.y)
            // Strict non-overlapping adaptive radius; zero terrain-mesh `bridgeA` in sky gaps!
            let a = Self.smoothstep(nw.islandRadius + wobble, max(2.2, nw.islandRadius - 1.35) + wobble, d)
            if a > best { best = a }
        }
        return best
    }

    func sampleHeight(_ wx: Float, _ wy: Float) -> Float {
        let b = Self.worldBounds
        let fx = max(0, min(Float(gridW - 1), (wx - b.minX) / (b.maxX - b.minX) * Float(gridW - 1)))
        let fy = max(0, min(Float(gridH - 1), (wy - b.minY) / (b.maxY - b.minY) * Float(gridH - 1)))
        let x0 = Int(floor(fx)), y0 = Int(floor(fy))
        let x1 = min(gridW - 1, x0 + 1), y1 = min(gridH - 1, y0 + 1)
        let tx = fx - Float(x0), ty = fy - Float(y0)
        let h00 = heightGrid[y0 * gridW + x0], h10 = heightGrid[y0 * gridW + x1]
        let h01 = heightGrid[y1 * gridW + x0], h11 = heightGrid[y1 * gridW + x1]
        let h0 = h00 + (h10 - h00) * tx
        let h1 = h01 + (h11 - h01) * tx
        return h0 + (h1 - h0) * ty
    }

    func worldPoint(forLogical pt: CGPoint) -> SIMD3<Float> {
        let xy = Self.logicalToWorldXY(pt)
        return SIMD3(xy.x, xy.y, sampleHeight(xy.x, xy.y))
    }

    func nodeWorldPoint(nodeID: Int) -> SIMD3<Float>? {
        guard let nw = nodeByID[nodeID] else { return nil }
        return SIMD3(nw.pos.x, nw.pos.y, nw.z)
    }

    func mapCentroidXY() -> SIMD2<Float> {
        guard !nodeWorlds.isEmpty else { return .zero }
        var sum = SIMD2<Float>.zero
        for nw in nodeWorlds { sum += nw.pos }
        return sum / Float(nodeWorlds.count)
    }

    func roadPolylineWorldPoints(nodeIDs: [Int], topology: AutoChessWorldTopology) -> [SIMD3<Float>] {
        guard nodeIDs.count >= 2 else { return [] }
        var out: [SIMD3<Float>] = []
        for i in 0..<(nodeIDs.count - 1) {
            let a = nodeIDs[i], b = nodeIDs[i + 1]
            let key = "\(a)->\(b)"
            let revKey = "\(b)->\(a)"
            let segPts: [SIMD3<Float>]
            if let direct = roadPolylineMap[key] {
                segPts = direct
            } else if let rev = roadPolylineMap[revKey] {
                segPts = rev.reversed()
            } else if let pA = nodeWorldPoint(nodeID: a), let pB = nodeWorldPoint(nodeID: b) {
                segPts = [pA, pB]
            } else {
                continue
            }
            if out.isEmpty { out.append(contentsOf: segPts) }
            else { out.append(contentsOf: segPts.dropFirst()) }
        }
        return out
    }

    init(topology: AutoChessWorldTopology) {
        let b = Self.worldBounds
        let spanX = b.maxX - b.minX
        let spanY = b.maxY - b.minY
        let seed = topology.boardSeed == 0 ? 482917 : topology.boardSeed
        let isSky = topology.theme == .skyIsland
        let phase = Float(seed % 1024) * 0.618034
        let streamPhase = Float(seed % 100) * 0.13

        self.signature = topology.signature
        self.isSky = isSky
        self.seed = seed
        self.phase = phase
        self.streamPhase = streamPhase
        self.lakeCenter = SIMD2<Float>(38.0, -14.5)
        self.lakeRX = 14.0
        self.lakeRY = 9.0

        func localRiverY(_ wx: Float) -> Float {
            -6.0 + sin(wx * 0.052 + streamPhase) * 12.5 + cos(wx * 0.092) * 3.4
        }
        func localRawWater(_ wx: Float, _ wy: Float) -> Float {
            if isSky { return 0 }
            let dStream = abs(wy - localRiverY(wx))
            let dLake = hypot((wx - 38.0) / 14.0, (wy + 14.5) / 9.0)
            return max(Self.smoothstep(5.0, 1.35, dStream), Self.smoothstep(1.22, 0.35, dLake))
        }

        // 0. Deterministic scenic node elevations
        var nZ: [Int: Float] = [:]
        var xyByID: [Int: SIMD2<Float>] = [:]
        for n in topology.nodes {
            xyByID[n.id] = Self.logicalToWorldXY(n.position)
        }
        for (idx, n) in topology.nodes.enumerated() {
            let tY = max(0, min(1, Float(620.0 - n.position.y) / 480.0))
            let h = Self.hash2D(n.id, 31 + idx, seed)
            let xy = xyByID[n.id] ?? .zero
            if isSky {
                switch n.role {
                case .camp: nZ[n.id] = 0.0
                case .finalBoss, .showdown: nZ[n.id] = 6.6
                case .wonder, .elite:
                    let tiers: [Float] = [2.4, 3.8, 5.2]
                    nZ[n.id] = tiers[Int(h * Float(tiers.count)) % tiers.count]
                default:
                    let tiers: [Float] = [-2.6, -0.8, 1.4, 3.4, 5.2]
                    let score = max(0, min(0.999, h * 0.58 + tY * 0.42))
                    nZ[n.id] = tiers[Int(score * Float(tiers.count)) % tiers.count]
                }
            } else {
                switch n.role {
                case .camp: nZ[n.id] = 0.0
                case .finalBoss, .showdown: nZ[n.id] = 5.8 + h * 0.8
                default:
                    let nearWater = localRawWater(xy.x, xy.y) > 0.10
                    if nearWater || tY < 0.25 {
                        nZ[n.id] = h * 0.60
                    } else if tY < 0.68 {
                        let tiers: [Float] = [1.8, 3.2, 4.4]
                        nZ[n.id] = tiers[Int(h * Float(tiers.count)) % tiers.count]
                    } else {
                        let tiers: [Float] = [4.2, 5.2, 6.0]
                        nZ[n.id] = tiers[Int(h * Float(tiers.count)) % tiers.count]
                    }
                }
            }
        }
        self.nodeZ = nZ

        // Adaptive non-overlapping island radii for Sky Island so sky chasms ALWAYS separate mismatched altitudes!
        var nWorlds: [NodeWorld] = []
        nWorlds.reserveCapacity(topology.nodes.count)
        for n in topology.nodes {
            let pos = xyByID[n.id] ?? .zero
            let lmPos = pos + SIMD2<Float>(0, 2.35)
            let z = nZ[n.id] ?? 0.0
            let radius: Float
            if isSky {
                var minOther: Float = 999
                for other in topology.nodes where other.id != n.id {
                    if let oPos = xyByID[other.id] {
                        minOther = min(minOther, hypot(pos.x - oPos.x, pos.y - oPos.y))
                    }
                }
                radius = max(5.2, min(7.6, minOther * 0.41))
            } else {
                radius = 5.4
            }
            nWorlds.append(NodeWorld(node: n, pos: pos, lmPos: lmPos, z: z, islandRadius: radius))
        }
        self.nodeWorlds = nWorlds
        let byID = Dictionary(uniqueKeysWithValues: nWorlds.map { ($0.node.id, $0) })
        self.nodeByID = byID
        self.bossWorlds = nWorlds.filter { $0.node.role == .finalBoss || $0.node.role == .showdown }.map(\.pos)

        // Precompute 3D road segments, polylines, and Sky Island exact-length pitched bridge spans!
        var segs: [RoadSeg] = []
        var skySpans: [SkyBridgeSpan] = []
        var polyMap: [String: [SIMD3<Float>]] = [:]

        for r in topology.roads {
            guard let nwA = byID[r.fromID], let nwB = byID[r.toID], r.points.count >= 2 else { continue }
            let xyPts = r.points.map { Self.logicalToWorldXY($0) }
            // Cumulative arc length along the curved road
            var arc: [Float] = [0]
            var totalLen: Float = 0
            for i in 1..<xyPts.count {
                totalLen += hypot(xyPts[i].x - xyPts[i - 1].x, xyPts[i].y - xyPts[i - 1].y)
                arc.append(totalLen)
            }
            totalLen = max(0.01, totalLen)

            var pts3: [SIMD3<Float>] = []
            pts3.reserveCapacity(xyPts.count)

            let startClear = max(0, nwA.islandRadius - 1.15)
            let endClear = max(0, totalLen - (nwB.islandRadius - 1.15))

            for i in 0..<xyPts.count {
                let d = arc[i]
                let t = d / totalLen
                var rz: Float
                if isSky {
                    if d <= startClear {
                        rz = nwA.z
                    } else if d >= endClear {
                        rz = nwB.z
                    } else {
                        let bt = max(0, min(1, (d - startClear) / max(0.01, endClear - startClear)))
                        rz = nwA.z + (nwB.z - nwA.z) * bt
                    }
                } else {
                    let st = t * t * (3.0 - 2.0 * t)
                    rz = nwA.z + (nwB.z - nwA.z) * st
                    if i > 0 && i < xyPts.count - 1 {
                        let wd = localRawWater(xyPts[i].x, xyPts[i].y)
                        let endKeep = Self.smoothstep(0.0, 0.25, min(t, 1.0 - t))
                        rz = rz + (0.14 - rz) * Self.smoothstep(0.05, 0.55, wd) * endKeep
                    }
                }
                pts3.append(SIMD3(xyPts[i].x, xyPts[i].y, rz))
            }

            polyMap["\(r.fromID)->\(r.toID)"] = pts3

            // For Sky Island, span the exact open-air gap between the two island rims with 1–2 pitched marble bridges!
            if isSky && endClear > startClear + 0.8 {
                func sampleAt(_ dist: Float) -> SIMD3<Float> {
                    if dist <= 0 { return pts3.first! }
                    if dist >= totalLen { return pts3.last! }
                    for k in 1..<arc.count {
                        if arc[k] >= dist {
                            let f = (dist - arc[k - 1]) / max(1e-4, arc[k] - arc[k - 1])
                            return pts3[k - 1] + (pts3[k] - pts3[k - 1]) * f
                        }
                    }
                    return pts3.last!
                }
                let gapLen = endClear - startClear
                let spanCount = gapLen > 13.5 ? 2 : 1
                let segLen = gapLen / Float(spanCount)
                for s in 0..<spanCount {
                    let d0 = max(0, startClear + Float(s) * segLen - 0.55)
                    let d1 = min(totalLen, startClear + Float(s + 1) * segLen + 0.55)
                    let p0 = sampleAt(d0)
                    let p1 = sampleAt(d1)
                    let dx = p1.x - p0.x, dy = p1.y - p0.y, dz = p1.z - p0.z
                    let horiz = max(0.2, hypot(dx, dy))
                    let len3 = hypot(horiz, dz)
                    skySpans.append(SkyBridgeSpan(
                        start: p0, end: p1,
                        angle: atan2(dy, dx),
                        slope: atan2(dz, horiz),
                        length: len3
                    ))
                }
            }

            for i in 0..<(pts3.count - 1) {
                let p0 = pts3[i], p1 = pts3[i + 1]
                segs.append(RoadSeg(
                    fromID: r.fromID, toID: r.toID,
                    ax: p0.x, ay: p0.y, az: p0.z,
                    bx: p1.x, by: p1.y, bz: p1.z,
                    minX: min(p0.x, p1.x) - 4.5, maxX: max(p0.x, p1.x) + 4.5,
                    minY: min(p0.y, p1.y) - 4.5, maxY: max(p0.y, p1.y) + 4.5,
                    angle: atan2(p1.y - p0.y, p1.x - p0.x)
                ))
            }
        }
        self.roadSegs = segs
        self.skyBridgeSpans = skySpans
        self.roadPolylineMap = polyMap

        // Build high-res 224×152 smooth broad heightfield
        let gx = Self.gridX, gy = Self.gridY
        let hW = gx + 1, hH = gy + 1
        var hGrid = [Float](repeating: 0, count: hW * hH)

        for iy in 0..<hH {
            let v = Float(iy) / Float(gy)
            let wy = b.minY + v * spanY
            for ix in 0..<hW {
                let u = Float(ix) / Float(gx)
                let wx = b.minX + u * spanX

                var bestN: Float = 999
                var bestNZ: Float = 0
                for nw in nWorlds {
                    let d = min(hypot(wx - nw.pos.x, wy - nw.pos.y), hypot(wx - nw.lmPos.x, wy - nw.lmPos.y))
                    if d < bestN { bestN = d; bestNZ = nw.z }
                }

                if isSky {
                    // Strictly flat staggered islands! No terrain slopes twisting cliff rims!
                    hGrid[iy * hW + ix] = bestNZ
                } else {
                    var bestR: Float = 999
                    var bestRZ: Float = 0
                    for seg in segs {
                        if wx < seg.minX || wx > seg.maxX || wy < seg.minY || wy > seg.maxY { continue }
                        let dx = seg.bx - seg.ax, dy = seg.by - seg.ay
                        let len2 = max(1e-4, dx * dx + dy * dy)
                        let t = max(0, min(1, ((wx - seg.ax) * dx + (wy - seg.ay) * dy) / len2))
                        let d = hypot(wx - (seg.ax + t * dx), wy - (seg.ay + t * dy))
                        if d < bestR { bestR = d; bestRZ = seg.az + t * (seg.bz - seg.az) }
                    }

                    // Dramatic staggered undulating ridges rising toward northern mountains & valley flanks
                    let northLift = Self.smoothstep(-2.0, 42.0, wy) * 5.2
                    let rimExtra = Self.smoothstep(22.0, 50.0, wy) * 3.8
                    let edgeRidge = Self.smoothstep(28.0, 72.0, abs(wx)) * 3.6
                    let hillWave = (sin(wx * 0.056 + phase) * cos(wy * 0.052 - phase * 0.65) * 0.5 + 0.5) * 2.5
                                 + (sin((wx * 0.032 - wy * 0.041) + phase * 1.4) * 0.5 + 0.5) * 1.1
                    var h = northLift + rimExtra + edgeRidge + hillWave

                    // Soft-quantized voxel terracing so hillside risers naturally expose stratified limestone cliffs!
                    let qStep: Float = 1.65
                    let k = floor(h / qStep)
                    let f = (h / qStep) - k
                    let terracedH = (k + Self.smoothstep(0.18, 0.82, f)) * qStep
                    h = h + (terracedH - h) * 0.72

                    // Flat-topped node terrace (r <= 4.3) with CRISP stepped hillside riser (4.3 -> 7.8)!
                    let pw = Self.smoothstep(7.8, 4.3, bestN)
                    h = h + (bestNZ - h) * pw

                    // Smooth walkable road ramp corridors (fading out over river so water flows under bridges!)
                    let wDepth = localRawWater(wx, wy) * Self.smoothstep(4.4, 7.6, bestN)
                    let roadCorridor = Self.smoothstep(5.4, 1.9, bestR) * (1.0 - Self.smoothstep(0.18, 0.45, wDepth))
                    h = h + (bestRZ - h) * roadCorridor

                    // Sculpted river gorge channel sinking cleanly beneath water level (-0.08)
                    let bankEase = Self.smoothstep(0.0, 0.14, wDepth) * (1.0 - Self.smoothstep(0.16, 0.36, wDepth))
                    h = h * (1.0 - bankEase * 0.58)
                    if wDepth > 0.015 {
                        let riverBed = -wDepth * 1.45 - 0.14
                        let waterBlend = Self.smoothstep(0.015, 0.18, wDepth)
                        h = h + (riverBed - h) * waterBlend
                    }
                    hGrid[iy * hW + ix] = h
                }
            }
        }
        self.heightGrid = hGrid
        self.gridW = hW
        self.gridH = hH
    }
}

// MARK: - Pure-Metal 3D Diorama World Map Renderer

final class AutoChessVoxelMapRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let shadowSize = 1280
    private let renderScale: Float = 0.75

    private let queue: MTLCommandQueue
    private let postProcess: MeadowPostProcess
    private let hybridGI: VoxelHybridGIPass
    private let skyPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let shadowInstancedPipeline: MTLRenderPipelineState
    private let terrainShadowPipeline: MTLRenderPipelineState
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
    private var mainDepthTexture: MTLTexture?

    // 2-slot double-buffered staging buffers for zero-alloc per-frame hardware instancing!
    private var instanceStagingBuffers: [MTLBuffer?] = [nil, nil]
    private var instanceStagingCapacity: [Int] = [0, 0]
    private var stagingSlot = 0

    // Shadow map & adaptive idle FPS caching
    private var hasValidShadow = false
    private var lastShadowSignature = ""
    private var lastShadowSnappedTarget = SIMD3<Float>(9999, 9999, 9999)
    private var lastShadowHalfW: Float = 0
    private var lastShadowUpdateTime: Float = -10
    private var lastCameraEye = SIMD3<Float>(9999, 9999, 9999)
    private var lastCameraTarget = SIMD2<Float>(9999, 9999)
    private var idleSinceTime: CFTimeInterval = CACurrentMediaTime()
    private var lastPerfLogSummary = ""

    private var meshLibrary: [String: VoxelMapGPUMesh] = [:]
    private var heroMeshCache: [VoxelHeroStyle: VoxelMapGPUMesh] = [:]
    private var maxQuadCount = 0
    private var sharedQuadIndexBuf: MTLBuffer?
    private var terrainBuffer: MTLBuffer?
    private var terrainIndexBuffer: MTLBuffer?
    private var terrainIndexCount = 0
    private var terrainVertexCount = 0
    private var waterBuffer: MTLBuffer?
    private var waterVertexCount = 0
    private var terrainMaskTexture: MTLTexture?
    private var terrainUniforms = VoxelTerrainUniforms(
        biomeParams: .zero,
        bossPoints: (.zero, .zero, .zero, .zero)
    )
    private var props: [VoxelMapPropInstance] = []
    private var creatures: [VoxelAmbientCreature] = []
    private var waterfallAnchors: [SIMD3<Float>] = []
    private var heroActors: [VoxelMapHeroActor] = []
    private var selectedHeroIDs: Set<String> = []
    private var mapBeacons: [VoxelMapBeacon] = []
    private var camera = AutoChessVoxelCamera()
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
        self.hybridGI = try VoxelHybridGIPass(device: device, library: library)

        var s = MeadowPostProcess.Settings.hd2d
        self.postProcess.settings = MeadowPostProcess.Settings.voxelPainterly(
            haze: SIMD4(0.95, 0.90, 0.78, 0.14),
            shaftColor: SIMD3(1.0, 0.90, 0.68),
            shaftIntensity: 0.14,
            focus: 0.50,
            clearHalfBand: 0.20,
            bloomThreshold: 0.68,
            bloomSmall: 0.32,
            bloomLarge: 0.20
        )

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

        func makePipe(_ vert: String, _ frag: String?, blend: Bool = false, mrt: Bool = false) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vert)
            d.fragmentFunction = frag.flatMap { library.makeFunction(name: $0) }
            if mrt {
                VoxelHybridGIPass.configureMRTPipeline(d)
            } else if blend && frag != nil {
                VoxelHybridGIPass.configureTranslucentHDRPipeline(d)
            } else {
                if frag != nil { d.colorAttachments[0].pixelFormat = .bgra8Unorm }
                d.depthAttachmentPixelFormat = .depth32Float
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }

        self.skyPipeline = try makePipe("voxelSkyVertex", "voxelSkyFragmentHDR", mrt: true)
        self.shadowPipeline = try makePipe("voxelShadowVertex", nil)
        self.shadowInstancedPipeline = try makePipe("voxelShadowInstancedVertex", nil)
        self.terrainShadowPipeline = try makePipe("voxelTerrainShadowVertex", nil)
        self.terrainPipeline = try makePipe("voxelTerrainVertex", "voxelTerrainFragmentHDR", mrt: true)
        self.waterPipeline = try makePipe("voxelTerrainVertex", "voxelWaterFragmentHDR", blend: true)
        self.opaquePipeline = try makePipe("voxelMainVertex", "voxelMainFragmentHDR", mrt: true)
        self.opaqueInstancedPipeline = try makePipe("voxelMainInstancedVertex", "voxelMainInstancedFragmentHDR", mrt: true)
        self.translucentPipeline = try makePipe("voxelMainVertex", "voxelTranslucentFragmentHDR", blend: true)
        self.translucentInstancedPipeline = try makePipe("voxelMainInstancedVertex", "voxelTranslucentInstancedFragmentHDR", blend: true)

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
        let opPacked = VoxelQuadPacker.pack(data.opaqueVertices)
        let trPacked = VoxelQuadPacker.pack(data.translucentVertices)
        let opBuf: MTLBuffer? = opPacked.verts.isEmpty ? nil : opPacked.verts.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = trPacked.verts.isEmpty ? nil : trPacked.verts.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        let quads = max(opPacked.isIndexed ? opPacked.indexCount / 6 : 0, trPacked.isIndexed ? trPacked.indexCount / 6 : 0)
        if quads > maxQuadCount {
            maxQuadCount = quads
            sharedQuadIndexBuf = VoxelQuadIndexPool.sharedBuffer(device: device, quadCount: quads)
        }
        return VoxelMapGPUMesh(
            opaqueBuffer: opBuf, opaqueCount: opPacked.indexCount, opaqueIndexed: opPacked.isIndexed,
            translucentBuffer: trBuf, translucentCount: trPacked.indexCount, translucentIndexed: trPacked.isIndexed
        )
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

    private func preloadPrototypeMeshes() {
        for kind in VoxelTreeKind.allCases {
            meshLibrary["tree:\(kind)"] = makeGPU(VoxelSculptedLibrary.buildTree(kind: kind))
        }
        for flora in VoxelFloraKind.allCases {
            meshLibrary["flora:\(flora)"] = makeGPU(VoxelSculptedLibrary.buildFlora(kind: flora))
        }
        meshLibrary["bridgeWood"] = makeGPU(VoxelSculptedLibrary.buildWoodArchBridge())
        meshLibrary["bridgeSky"] = makeGPU(VoxelSculptedLibrary.buildSkyMarbleBridge())
        meshLibrary["plinthMeadow"] = makeGPU(VoxelSculptedLibrary.buildPlateauRetainingPlinth(isSky: false))
        meshLibrary["plinthSky"] = makeGPU(VoxelSculptedLibrary.buildPlateauRetainingPlinth(isSky: true))
        meshLibrary["terraceStairsMeadow"] = makeGPU(VoxelSculptedLibrary.buildStoneTerraceStairs(isSky: false))
        meshLibrary["terraceStairsSky"] = makeGPU(VoxelSculptedLibrary.buildStoneTerraceStairs(isSky: true))
        meshLibrary["cliffBluffMeadow"] = makeGPU(VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: false))
        meshLibrary["cliffBluffSky"] = makeGPU(VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: true))
        meshLibrary["mountainPeak"] = makeGPU(VoxelSculptedLibrary.buildMountainPeak())
        meshLibrary["waterfallGorge"] = makeGPU(VoxelSculptedLibrary.buildWaterfallGorge())
        meshLibrary["islandBase"] = makeGPU(VoxelSculptedLibrary.buildFloatingIslandBase())
        meshLibrary["skyWaterfall"] = makeGPU(VoxelSculptedLibrary.buildSkyWaterfallRibbon())
        meshLibrary["lanternWarm"] = makeGPU(VoxelSculptedLibrary.buildLanternPost(cyan: false))
        meshLibrary["lanternCyan"] = makeGPU(VoxelSculptedLibrary.buildLanternPost(cyan: true))
        meshLibrary["skyCrystal"] = makeGPU(VoxelSculptedLibrary.buildSkyCrystalCluster())
        for v in 0...5 {
            meshLibrary["tuft:\(v)"] = makeGPU(VoxelSculptedLibrary.buildLushGrassFlowerTuft(variant: v))
        }
        meshLibrary["cloud"] = makeGPU(VoxelSculptedLibrary.buildCloudCluster())
        // Ambient 3D Voxel Wildlife & golden hero selection ring
        meshLibrary["butterflyGold"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0xFFD94A))
        meshLibrary["butterflyBlue"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0x68D6FF))
        meshLibrary["butterflyPink"] = makeGPU(VoxelSculptedLibrary.buildAmbientButterfly(hex: 0xFF9AC2))
        meshLibrary["birdMeadow"] = makeGPU(VoxelSculptedLibrary.buildAmbientBird(isSky: false))
        meshLibrary["birdSky"] = makeGPU(VoxelSculptedLibrary.buildAmbientBird(isSky: true))
        meshLibrary["bunny"] = makeGPU(VoxelSculptedLibrary.buildAmbientBunny())
        meshLibrary["sheep"] = makeGPU(VoxelSculptedLibrary.buildAmbientSheep())
        meshLibrary["duck"] = makeGPU(VoxelSculptedLibrary.buildAmbientDuck())
        meshLibrary["fireflyWarm"] = makeGPU(VoxelSculptedLibrary.buildAmbientFirefly(hex: 0xFFE680))
        meshLibrary["fireflyCyan"] = makeGPU(VoxelSculptedLibrary.buildAmbientFirefly(hex: 0x80F4FF))
        meshLibrary["selectionHalo"] = makeGPU(VoxelSculptedLibrary.buildSelectionHalo())
        meshLibrary["contactShadow"] = makeGPU(VoxelSculptedLibrary.buildContactShadowDisc())
        meshLibrary["fxStarCross"] = makeGPU(VoxelSculptedLibrary.buildFXStarCross())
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

    func updateCamera(_ camera: AutoChessVoxelCamera) {
        stateLock.lock()
        self.camera = camera
        stateLock.unlock()
    }

    func updateSelectedHeroes(_ ids: Set<String>) {
        stateLock.lock()
        self.selectedHeroIDs = ids
        stateLock.unlock()
    }

    func updateBeacons(_ beacons: [VoxelMapBeacon]) {
        stateLock.lock()
        self.mapBeacons = beacons
        stateLock.unlock()
    }

    private var cachedCustomRev: Int = -1

    private func heroGPU(for style: VoxelHeroStyle) -> VoxelMapGPUMesh {
        let rev = VoxelCustomAppearanceStore.shared.revision
        stateLock.lock()
        if cachedCustomRev != rev {
            cachedCustomRev = rev
            heroMeshCache.removeAll()
        }
        if let cached = heroMeshCache[style] { stateLock.unlock(); return cached }
        stateLock.unlock()
        let data = VoxelCustomAppearanceStore.shared.heroOverride?.mesh ?? VoxelSculptedLibrary.buildSculptedHero(style: style)
        let gpu = makeGPU(data)
        stateLock.lock()
        if heroMeshCache.count > 48 { heroMeshCache.removeAll() }
        heroMeshCache[style] = gpu
        stateLock.unlock()
        return gpu
    }

    // MARK: - Build Sprawling Distortion-Free Terrain + Voxel Retaining Plinths & Ecological Flora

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
            let elevMap = AutoChessVoxelElevationMap.cached(for: topology)
            let built = Self.buildWorld(elevMap: elevMap, landmarkKeys: landmarkKeys)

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
            let tIdxBuf = built.terrainIndices.withUnsafeBytes { raw in
                self.device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
            }
            let wBuf = built.waterVerts.withUnsafeBytes { raw in
                self.device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
            }

            self.stateLock.lock()
            guard self.buildGeneration == gen else { self.stateLock.unlock(); return }
            self.terrainBuffer = tBuf
            self.terrainIndexBuffer = tIdxBuf
            self.terrainIndexCount = built.terrainIndices.count
            self.terrainVertexCount = built.terrainVerts.count
            self.waterBuffer = wBuf
            self.waterVertexCount = built.waterVerts.count
            self.terrainMaskTexture = maskTex
            self.terrainUniforms = built.uniforms
            self.props = built.props
            self.creatures = built.creatures
            self.waterfallAnchors = built.waterfallAnchors
            self.currentTheme = topology.theme
            self.builtSignature = sig
            let isSkyMap = topology.theme == .skyIsland
            self.postProcess.settings = MeadowPostProcess.Settings.voxelPainterly(
                haze: isSkyMap ? SIMD4(0.76, 0.88, 0.98, 0.13) : SIMD4(0.95, 0.90, 0.78, 0.14),
                shaftColor: isSkyMap ? SIMD3(1.0, 0.96, 0.84) : SIMD3(1.0, 0.90, 0.68),
                shaftIntensity: isSkyMap ? 0.11 : 0.14,
                focus: 0.50,
                clearHalfBand: 0.20,
                bloomThreshold: isSkyMap ? 0.80 : 0.68,
                bloomSmall: isSkyMap ? 0.22 : 0.32,
                bloomLarge: isSkyMap ? 0.12 : 0.20
            )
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
        let terrainVerts: [VoxelTerrainVertex]
        let terrainIndices: [UInt32]
        let waterVerts: [VoxelTerrainVertex]
        let uniforms: VoxelTerrainUniforms
        let props: [VoxelMapPropInstance]
        let creatures: [VoxelAmbientCreature]
        let waterfallAnchors: [SIMD3<Float>]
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
        elevMap: AutoChessVoxelElevationMap,
        landmarkKeys: [Int: String]
    ) -> BuiltWorld {
        let b = AutoChessVoxelElevationMap.worldBounds
        let spanX = b.maxX - b.minX
        let spanY = b.maxY - b.minY
        let seed = elevMap.seed
        let isSky = elevMap.isSky
        let phase = elevMap.phase

        // 1. High-resolution 1024×768 smooth terrainMask (R=road, G=plaza, B=waterDepth, A=islandAlpha)
        let maskW = 1024, maskH = 768
        var maskBytes = [UInt8](repeating: 0, count: maskW * maskH * 4)
        for my in 0..<maskH {
            let v = Float(my) / Float(maskH - 1)
            let wy = b.minY + v * spanY
            for mx in 0..<maskW {
                let u = Float(mx) / Float(maskW - 1)
                let wx = b.minX + u * spanX
                let rDist = elevMap.distToRoads(wx, wy)
                let nDist = elevMap.nearestNodeDist(wx, wy)
                let roadCov = AutoChessVoxelElevationMap.smoothstep(2.05, 0.92, rDist)
                let plazaCov = AutoChessVoxelElevationMap.smoothstep(4.35, 3.05, nDist)
                let wDepth = elevMap.waterDepthAt(wx, wy, nDist)
                let iAlpha = elevMap.skyIslandAlpha(wx, wy)

                let idx = (my * maskW + mx) * 4
                maskBytes[idx]     = UInt8(max(0, min(255, Int((roadCov * 255).rounded()))))
                maskBytes[idx + 1] = UInt8(max(0, min(255, Int((plazaCov * 255).rounded()))))
                maskBytes[idx + 2] = UInt8(max(0, min(255, Int((wDepth * 255).rounded()))))
                maskBytes[idx + 3] = UInt8(max(0, min(255, Int((iAlpha * 255).rounded()))))
            }
        }

        // 2. Build 224×152 vertex normals & mesh directly from elevMap.heightGrid
        let gx = AutoChessVoxelElevationMap.gridX
        let gy = AutoChessVoxelElevationMap.gridY
        let hW = elevMap.gridW, hH = elevMap.gridH
        let stepX = spanX / Float(gx)
        let stepY = spanY / Float(gy)
        let hGrid = elevMap.heightGrid

        var normals = [SIMD4<Float>](repeating: SIMD4(0, 0, 1, 0), count: hW * hH)
        for iy in 0..<hH {
            let yD = max(0, iy - 1), yU = min(hH - 1, iy + 1)
            let dySpan = Float(yU - yD) * stepY
            for ix in 0..<hW {
                let xL = max(0, ix - 1), xR = min(hW - 1, ix + 1)
                let dxSpan = Float(xR - xL) * stepX
                let hL = hGrid[iy * hW + xL], hR = hGrid[iy * hW + xR]
                let hD = hGrid[yD * hW + ix], hU = hGrid[yU * hW + ix]
                let n = simd_normalize(SIMD3<Float>((hL - hR) / max(dxSpan, 1e-4), (hD - hU) / max(dySpan, 1e-4), 1.0))
                normals[iy * hW + ix] = SIMD4(n.x, n.y, n.z, 0)
            }
        }

        let step = 2
        let tCols = max(1, gx / step)
        let tRows = max(1, gy / step)
        var terrainVerts: [VoxelTerrainVertex] = []
        terrainVerts.reserveCapacity((tCols + 1) * (tRows + 1))
        for ry in 0...tRows {
            let iy = min(gy, ry * step)
            let v = Float(iy) / Float(gy)
            let y = b.minY + v * spanY
            for rx in 0...tCols {
                let ix = min(gx, rx * step)
                let u = Float(ix) / Float(gx)
                let x = b.minX + u * spanX
                let idx = iy * hW + ix
                terrainVerts.append(VoxelTerrainVertex(position: SIMD4(x, y, hGrid[idx], 0), normalExtra: normals[idx], uvExtra: SIMD4(u, v, x, y)))
            }
        }
        let stride = tCols + 1
        var terrainIndices: [UInt32] = []
        terrainIndices.reserveCapacity(tCols * tRows * 6)
        for ry in 0..<tRows {
            for rx in 0..<tCols {
                let i00 = UInt32(ry * stride + rx)
                let i10 = i00 + 1
                let i01 = i00 + UInt32(stride)
                let i11 = i01 + 1
                terrainIndices.append(i00); terrainIndices.append(i10); terrainIndices.append(i11)
                terrainIndices.append(i00); terrainIndices.append(i11); terrainIndices.append(i01)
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
            idx < elevMap.bossWorlds.count ? SIMD4(elevMap.bossWorlds[idx].x, elevMap.bossWorlds[idx].y, 1.0, 0.0) : .zero
        }
        let uniforms = VoxelTerrainUniforms(
            biomeParams: SIMD4(phase, isSky ? 1.0 : 0.0, 0.0, 0.0),
            bossPoints: (bossSlot(0), bossSlot(1), bossSlot(2), bossSlot(3))
        )

        var builtProps: [VoxelMapPropInstance] = []
        func addProp(_ key: String, _ model: simd_float4x4, center: SIMD2<Float>, radius: Float,
                     isCloud: Bool = false, cloudPhase: Float = 0, emissive: Float = 0, shadow: Bool = true) {
            builtProps.append(VoxelMapPropInstance(
                meshKey: key, model: model, centerXY: center, centerZ: model.columns.3.z, cullRadius: radius,
                isCloud: isCloud, cloudPhase: cloudPhase, emissiveBoost: emissive, castsShadow: shadow
            ))
        }

        // Precompute road exit angles per node so rim vines/trees/flora never block bridges or staircases
        var exitAnglesByNode: [Int: [Float]] = [:]
        for seg in elevMap.roadSegs {
            exitAnglesByNode[seg.fromID, default: []].append(seg.angle)
            exitAnglesByNode[seg.toID, default: []].append(seg.angle + Float.pi)
        }
        func angleClears(_ ang: Float, blocked: [Float], tol: Float) -> Bool {
            // Keep southern front (-pi/2) open so hero & landmark remain cleanly readable
            var frontDiff = abs(ang + Float.pi * 0.5).truncatingRemainder(dividingBy: Float.pi * 2.0)
            if frontDiff > Float.pi { frontDiff = Float.pi * 2.0 - frontDiff }
            if frontDiff < tol * 0.72 { return false }
            for b in blocked {
                var d = abs(ang - b).truncatingRemainder(dividingBy: Float.pi * 2.0)
                if d > Float.pi { d = Float.pi * 2.0 - d }
                if d < tol { return false }
            }
            return true
        }

        // 3. Place Realistically Proportioned 2× Sculpted Landmarks + Razor-Sharp 3D Voxel Retaining Plinths!
        for nw in elevMap.nodeWorlds {
            guard let lmKey = landmarkKeys[nw.node.id] else { continue }
            let lmScale: Float
            switch nw.node.role {
            case .finalBoss, .showdown: lmScale = 0.40
            case .combat, .elite: lmScale = 0.35
            case .wonder: lmScale = 0.32
            case .camp: lmScale = 0.30
            }
            addProp(lmKey, translation(SIMD3(nw.lmPos.x, nw.lmPos.y, nw.z)) * scale(lmScale),
                    center: nw.lmPos, radius: 6.5, emissive: 0.16, shadow: true)

            let blocked = exitAnglesByNode[nw.node.id] ?? []

            // Crisp 3D voxel octagonal retaining plinth anchored deep into staggered hillside risers!
            if !isSky && nw.z >= 1.0 {
                let sz = max(0.45, min(0.95, nw.z * 0.22 + 0.34))
                let pm = translation(SIMD3(nw.pos.x, nw.pos.y + 0.1, nw.z - 0.04 - sz)) * scale3(0.32, 0.31, sz)
                addProp("plinthMeadow", pm, center: nw.pos, radius: 6.0, shadow: true)
            } else if isSky && (nw.node.role == .finalBoss || nw.node.role == .showdown || nw.node.role == .elite) {
                let sz = nw.node.role == .finalBoss || nw.node.role == .showdown ? Float(0.56) : Float(0.42)
                let pm = translation(SIMD3(nw.pos.x, nw.pos.y + 0.1, nw.z - 0.05 - sz)) * scale3(0.31, 0.30, sz)
                addProp("plinthSky", pm, center: nw.pos, radius: 5.5, shadow: true)
            }

            // Realistic street-lantern height flanking every node plaza
            let lanternKey = isSky ? "lanternCyan" : "lanternWarm"
            for side: Float in [-2.85, 2.85] {
                let lx = nw.pos.x + side
                let ly = nw.pos.y - 0.5
                let lz = isSky ? nw.z : elevMap.sampleHeight(lx, ly)
                addProp(lanternKey, translation(SIMD3(lx, ly, lz)) * scale(0.18),
                        center: SIMD2(lx, ly), radius: 2.0, emissive: 0.42, shadow: true)
            }
        }

        // 4. Sculpted Bridges: Generous 3D Wood Arch Bridges (Meadow) & Exact-Length Pitched Marble Sky-Bridges!
        var bridgeCenters: [SIMD2<Float>] = []
        if isSky {
            for span in elevMap.skyBridgeSpans {
                let mid = (span.start + span.end) * 0.5
                let sx = max(0.24, span.length / 20.0)
                let m = translation(SIMD3(mid.x, mid.y, mid.z - 0.08))
                    * rotationZ(span.angle)
                    * rotationY(-span.slope)
                    * scale3(sx, 0.27, 0.24)
                addProp("bridgeSky", m, center: SIMD2(mid.x, mid.y), radius: span.length * 0.65 + 2.0, shadow: true)
                bridgeCenters.append(SIMD2(mid.x, mid.y))
            }
        } else {
            for seg in elevMap.roadSegs {
                let mid = SIMD2((seg.ax + seg.bx) * 0.5, (seg.ay + seg.by) * 0.5)
                let nDist = elevMap.nearestNodeDist(mid.x, mid.y)
                if elevMap.rawWaterDepth(mid.x, mid.y) > 0.34 && nDist > 5.0 {
                    if !bridgeCenters.contains(where: { hypot($0.x - mid.x, $0.y - mid.y) < 7.5 }) {
                        bridgeCenters.append(mid)
                        let midZ = max(-0.02, (seg.az + seg.bz) * 0.5 - 0.14)
                        let m = translation(SIMD3(mid.x, mid.y, midZ)) * rotationZ(seg.angle) * scale3(0.42, 0.30, 0.28)
                        addProp("bridgeWood", m, center: mid, radius: 6.5, shadow: true)
                    }
                }
            }
        }

        // 5. Environment Landforms: Sky Living Archipelago + Satellite Islets | Meadow Voxel Cliff Bluffs + Peaks + Waterfalls
        if isSky {
            let skyTreeKeys = ["tree:skySakura", "tree:skyGold", "tree:wisteria", "tree:skySakura"]
            let skyFloraKeys = ["flora:hedgerowMound", "flora:lupineSpires", "flora:floweringShrub", "flora:wildflowerBed"]
            for (nIdx, nw) in elevMap.nodeWorlds.enumerated() {
                let sXY = (nw.islandRadius / 12.0) * 0.94
                let bm = translation(SIMD3(nw.pos.x, nw.pos.y, nw.z - 0.30)) * scale3(sXY, sXY, 0.58)
                addProp("islandBase", bm, center: nw.pos, radius: nw.islandRadius + 2.5, shadow: false)

                let blocked = exitAnglesByNode[nw.node.id] ?? []

                // Cascading sky waterfalls plunging from every elevated island (dual ribbons on high citadels!)
                if nw.z >= 0.4 || nw.pos.y < -6.0 {
                    let wf = translation(SIMD3(nw.pos.x + 1.2, nw.pos.y - nw.islandRadius * 0.84, nw.z)) * scale(0.38)
                    addProp("skyWaterfall", wf, center: SIMD2(nw.pos.x, nw.pos.y - nw.islandRadius * 0.84), radius: 5.0, emissive: 0.24, shadow: false)
                    if nw.z >= 3.2 {
                        let wf2 = translation(SIMD3(nw.pos.x - nw.islandRadius * 0.58, nw.pos.y - nw.islandRadius * 0.62, nw.z)) * rotationZ(-0.55) * scale(0.34)
                        addProp("skyWaterfall", wf2, center: SIMD2(nw.pos.x - 2.0, nw.pos.y - 2.0), radius: 5.0, emissive: 0.24, shadow: false)
                    }
                }

                // Deterministically lush trees on northern/back half of EVERY sky island (keeping camp heroes 100% unobstructed!)
                var placedTrees = 0
                let isCamp = nw.node.role == .camp
                let wantedTrees = isCamp ? 2 : (nw.islandRadius >= 6.4 ? 4 : 3)
                for ti in 0..<16 {
                    if placedTrees >= wantedTrees { break }
                    let ang = Float(ti) / 16.0 * Float.pi * 2.0 + Float(nIdx) * 0.55
                    if sin(ang) <= 0.14 { continue }
                    if !angleClears(ang, blocked: blocked, tol: 0.42) { continue }
                    let r = nw.islandRadius * (0.72 + AutoChessVoxelElevationMap.hash2D(nw.node.id, ti + 17, seed) * 0.14)
                    let tx = nw.pos.x + cos(ang) * r
                    let ty = nw.pos.y + sin(ang) * r
                    let tk = skyTreeKeys[(nIdx + ti) % skyTreeKeys.count]
                    let sc = isCamp
                        ? (0.24 + AutoChessVoxelElevationMap.hash2D(nw.node.id, ti + 29, seed) * 0.04)
                        : (0.28 + AutoChessVoxelElevationMap.hash2D(nw.node.id, ti + 29, seed) * 0.10)
                    addProp(tk, translation(SIMD3(tx, ty, nw.z)) * rotationZ(Float(ti) * 1.37) * scale(sc),
                            center: SIMD2(tx, ty), radius: 5.5, shadow: true)
                    placedTrees += 1
                }

                // Lush flowering hedgerow / lupine / wildflower clusters bordering every sky plaza
                var placedFlora = 0
                for fi in 0..<16 {
                    if placedFlora >= 6 { break }
                    let ang = Float(fi) / 16.0 * Float.pi * 2.0 + 0.22 + Float(nIdx) * 0.41
                    if !angleClears(ang, blocked: blocked, tol: 0.34) { continue }
                    let r = nw.islandRadius * (0.62 + AutoChessVoxelElevationMap.hash2D(nw.node.id, fi + 61, seed) * 0.20)
                    let fx = nw.pos.x + cos(ang) * r
                    let fy = nw.pos.y + sin(ang) * r
                    let fk = skyFloraKeys[(nIdx + fi) % skyFloraKeys.count]
                    let fsc: Float = (fk == "flora:hedgerowMound" || fk == "flora:lupineSpires") ? 0.28 : 0.24
                    addProp(fk, translation(SIMD3(fx, fy, nw.z)) * rotationZ(ang) * scale(fsc),
                            center: SIMD2(fx, fy), radius: 3.5, shadow: false)
                    placedFlora += 1
                }

                // Cascading hanging vines & blossoms draping off EVERY floating island cliff rim!
                var placedVines = 0
                for vi in 0..<12 {
                    if placedVines >= 4 { break }
                    let ang = -Float.pi * 0.92 + Float(vi) / 11.0 * Float.pi * 1.84
                    if !angleClears(ang, blocked: blocked, tol: 0.28) { continue }
                    let vr = nw.islandRadius * 0.90
                    let vx = nw.pos.x + cos(ang) * vr
                    let vy = nw.pos.y + sin(ang) * vr
                    addProp("flora:hangingVines",
                            translation(SIMD3(vx, vy, nw.z - 0.02)) * rotationZ(ang - Float.pi * 0.5) * scale(0.34 + Float(vi % 3) * 0.05),
                            center: SIMD2(vx, vy), radius: 3.5, shadow: false)
                    placedVines += 1
                }
            }

            // 14 drifting vegetated satellite rock islets across sky chasms at dramatically staggered heights!
            var isletsPlaced = 0
            for attempt in 0..<180 {
                if isletsPlaced >= 14 { break }
                let ix = b.minX + 12.0 + AutoChessVoxelElevationMap.hash2D(attempt * 13, 401, seed) * (spanX - 24.0)
                let iy = b.minY + 10.0 + AutoChessVoxelElevationMap.hash2D(attempt * 17, 409, seed ^ 0x55) * (spanY - 20.0)
                var tooClose = false
                for nw in elevMap.nodeWorlds {
                    if hypot(ix - nw.pos.x, iy - nw.pos.y) < nw.islandRadius + 5.5 { tooClose = true; break }
                }
                if tooClose { continue }
                for span in elevMap.skyBridgeSpans {
                    let dx = span.end.x - span.start.x, dy = span.end.y - span.start.y
                    let len2 = max(1e-4, dx * dx + dy * dy)
                    let t = max(0, min(1, ((ix - span.start.x) * dx + (iy - span.start.y) * dy) / len2))
                    if hypot(ix - (span.start.x + t * dx), iy - (span.start.y + t * dy)) < 4.5 { tooClose = true; break }
                }
                if tooClose { continue }
                let iz = -3.6 + AutoChessVoxelElevationMap.hash2D(attempt, 419, seed) * 11.0
                let sXY = 0.28 + AutoChessVoxelElevationMap.hash2D(attempt, 421, seed) * 0.24
                let sZ = 0.42 + AutoChessVoxelElevationMap.hash2D(attempt, 431, seed) * 0.26
                addProp("islandBase", translation(SIMD3(ix, iy, iz - 0.16)) * scale3(sXY, sXY, sZ),
                        center: SIMD2(ix, iy), radius: 7.5, shadow: false)
                // Topped with 1–2 sky trees, crystal/lupine/hedgerow & hanging vines
                let tk = skyTreeKeys[isletsPlaced % skyTreeKeys.count]
                addProp(tk, translation(SIMD3(ix - 0.4, iy + 0.5, iz)) * rotationZ(Float(isletsPlaced) * 1.1) * scale(0.26 + sXY * 0.22),
                        center: SIMD2(ix, iy), radius: 5.5, shadow: true)
                if isletsPlaced % 2 == 0 {
                    let tk2 = skyTreeKeys[(isletsPlaced + 1) % skyTreeKeys.count]
                    addProp(tk2, translation(SIMD3(ix + 1.4, iy - 0.4, iz)) * rotationZ(Float(isletsPlaced) * 2.1) * scale(0.22 + sXY * 0.16),
                            center: SIMD2(ix, iy), radius: 5.0, shadow: true)
                }
                if isletsPlaced % 3 == 0 {
                    addProp("skyCrystal", translation(SIMD3(ix + 0.8, iy + 0.6, iz)) * scale(0.26),
                            center: SIMD2(ix, iy), radius: 3.0, emissive: 0.40, shadow: false)
                } else {
                    let fk = isletsPlaced % 2 == 0 ? "flora:lupineSpires" : "flora:hedgerowMound"
                    addProp(fk, translation(SIMD3(ix - 0.8, iy - 0.8, iz)) * scale(0.26),
                            center: SIMD2(ix, iy), radius: 3.0, shadow: false)
                }
                for vSide in 0..<2 {
                    let va = -Float.pi * 0.65 + Float(vSide) * 0.62
                    let vr = sXY * 10.6
                    addProp("flora:hangingVines",
                            translation(SIMD3(ix + cos(va) * vr, iy + sin(va) * vr, iz)) * rotationZ(va - Float.pi * 0.5) * scale(0.32),
                            center: SIMD2(ix, iy), radius: 3.5, shadow: false)
                }
                if isletsPlaced % 3 == 1 {
                    addProp("skyWaterfall", translation(SIMD3(ix, iy - sXY * 9.8, iz)) * scale(0.28),
                            center: SIMD2(ix, iy - 3.0), radius: 4.5, emissive: 0.24, shadow: false)
                }
                isletsPlaced += 1
            }

            let cloudCoords: [(Float, Float, Float, Float)] = [
                (-62, -26, -7.2, 1.35), (60, -24, -7.6, 1.45), (0, 38, -6.5, 1.55),
                (-48, 34, -7.0, 1.20), (50, 32, -6.4, 1.30), (-14, -34, -7.8, 1.35),
                (28, -8, -8.8, 1.15), (-32, 8, -8.4, 1.10), (70, 10, -8.0, 1.25),
                (-70, 12, -7.8, 1.20), (16, 20, -8.6, 1.05), (-18, -14, -8.2, 1.10)
            ]
            for (i, c) in cloudCoords.enumerated() {
                addProp("cloud", translation(SIMD3(c.0, c.1, c.2)) * scale(c.3),
                        center: SIMD2(c.0, c.1), radius: 14.0, isCloud: true, cloudPhase: Float(i) * 1.15, shadow: false)
            }
        } else {
            // Crisp sculpted 3D voxel cliff bluffs framing ridges, flanks & elevated terrain steps (22 forested bluffs!)
            var bluffsPlaced = 0
            let bluffTrees = ["tree:ancientOak", "tree:wisteria", "tree:blossom", "tree:alpinePine", "tree:autumnMaple", "tree:birch"]
            for i in 0..<240 {
                if bluffsPlaced >= 22 { break }
                let wx = b.minX + 8.0 + AutoChessVoxelElevationMap.hash2D(i * 11, 53, seed) * (spanX - 16.0)
                let wy = b.minY + 12.0 + AutoChessVoxelElevationMap.hash2D(i * 17, 67, seed ^ 0x42) * (spanY - 18.0)
                let elev = elevMap.sampleHeight(wx, wy)
                let edgePreferred = abs(wx) > 20.0 || wy > 10.0 || elev > 2.4
                if !edgePreferred { continue }
                let nDist = elevMap.nearestNodeDist(wx, wy)
                let rDist = elevMap.distToRoads(wx, wy)
                if nDist < 9.2 || rDist < 5.2 || elevMap.rawWaterDepth(wx, wy) > 0.08 { continue }
                let s = 0.36 + AutoChessVoxelElevationMap.hash2D(i, 79, seed) * 0.18
                let rot = AutoChessVoxelElevationMap.hash2D(i, 91, seed) * Float.pi * 2.0
                let sz = s * 0.86
                addProp("cliffBluffMeadow", translation(SIMD3(wx, wy, elev - 0.6)) * rotationZ(rot) * scale3(s, s * 0.9, sz),
                        center: SIMD2(wx, wy), radius: 9.0, shadow: true)
                // Crown EVERY bluff top organically with 1–2 biome trees + flowering shrub so zero bald green mesas appear!
                let topZ = elev - 0.6 + 13.6 * sz
                let bt1 = bluffTrees[bluffsPlaced % bluffTrees.count]
                addProp(bt1, translation(SIMD3(wx - 0.9 * s, wy + 0.4 * s, topZ)) * rotationZ(Float(i) * 1.1) * scale(0.28 + Float(bluffsPlaced % 3) * 0.045),
                        center: SIMD2(wx, wy), radius: 5.5, shadow: true)
                if bluffsPlaced % 2 == 0 {
                    let bt2 = bluffTrees[(bluffsPlaced + 2) % bluffTrees.count]
                    addProp(bt2, translation(SIMD3(wx + 2.4 * s, wy - 0.8 * s, topZ - 0.25)) * rotationZ(Float(i) * 2.3) * scale(0.24 + Float(bluffsPlaced % 2) * 0.05),
                            center: SIMD2(wx, wy), radius: 5.0, shadow: true)
                }
                let bfk = bluffsPlaced % 2 == 0 ? "flora:hedgerowMound" : "flora:lupineSpires"
                addProp(bfk, translation(SIMD3(wx + 0.6 * s, wy - 2.2 * s, topZ - 0.15)) * scale(0.26),
                        center: SIMD2(wx, wy), radius: 3.5, shadow: false)
                // Tuck hanging ivy flush against the vertical front rock face of alternate bluffs!
                if bluffsPlaced % 2 == 0 {
                    addProp("flora:hangingVines",
                            translation(SIMD3(wx, wy - 3.0 * s, elev + 11.4 * sz)) * scale(0.32),
                            center: SIMD2(wx, wy), radius: 4.5, shadow: false)
                }
                bluffsPlaced += 1
            }

            // Northern alpine snow-capped mountain peaks crowning the sprawling valley horizon
            let peakCount = 13
            for i in 0..<peakCount {
                let t = Float(i) / Float(peakCount - 1)
                let px = b.minX + 8.0 + t * (spanX - 16.0) + (AutoChessVoxelElevationMap.hash2D(i, 41, seed) - 0.5) * 8.0
                let py = b.maxY - 10.0 - AutoChessVoxelElevationMap.hash2D(i, 19, seed) * 7.5
                if elevMap.nearestNodeDist(px, py) < 10.5 { continue }
                let sXY = 0.52 + AutoChessVoxelElevationMap.hash2D(i, 7, seed) * 0.22
                let sZ = 0.42 + AutoChessVoxelElevationMap.hash2D(i, 13, seed) * 0.18
                let pz = max(3.6, elevMap.sampleHeight(px, py) - 0.8)
                addProp("mountainPeak", translation(SIMD3(px, py, pz)) * scale3(sXY, sXY * 0.9, sZ),
                        center: SIMD2(px, py), radius: 11.0, shadow: true)
            }

            // 2–3 dramatic Waterfall Gorges feeding the winding river along elevated banks!
            var wfPlaced = 0
            for wi in 0..<5 {
                if wfPlaced >= 3 { break }
                let wfX = max(b.minX + 18, min(b.maxX - 18, -36.0 + Float(wi) * 19.0 + Float(seed % 11)))
                let wfY = elevMap.riverCenterY(wfX) + 5.2
                let elev = elevMap.sampleHeight(wfX, wfY)
                if (wfPlaced == 0 || elev > 1.2) && elevMap.nearestNodeDist(wfX, wfY) > 9.0 && elevMap.distToRoads(wfX, wfY) > 5.8 {
                    let m = translation(SIMD3(wfX, wfY, elev - 0.35)) * scale(0.44 + Float(wfPlaced % 2) * 0.08)
                    addProp("waterfallGorge", m, center: SIMD2(wfX, wfY), radius: 9.0, emissive: 0.30, shadow: true)
                    wfPlaced += 1
                }
            }
        }

        // 6. Sprawling LivingWorld 4-Biome Realistic-Scale Ecological Flora
        func biomePalette(at wx: Float, _ wy: Float) -> (trees: [VoxelTreeKind], flora: [VoxelFloraKind]) {
            if isSky {
                return ([.skyGold, .skySakura, .wisteria, .skyGold], [.lupineSpires, .hedgerowMound, .floweringShrub, .wildflowerBed])
            }
            if elevMap.bossWorlds.contains(where: { hypot($0.x - wx, $0.y - wy) < 20.0 }) {
                return ([.alpinePine, .cypress, .ancientOak, .alpinePine], [.hedgerowMound, .berryBush, .fernCluster, .wildflowerBed, .riverBoulders])
            }
            let n1 = sin(wx * 0.044 + phase) * cos(wy * 0.046 - phase * 0.7)
            let n2 = sin((wx * 0.028 - wy * 0.032) + phase * 1.3)
            let bVal = max(0, min(1, 0.5 + 0.34 * n1 + 0.22 * n2))
            if bVal > 0.56 {
                return ([.autumnOak, .autumnMaple, .birch, .autumnOak, .wisteria], [.autumnShrub, .hedgerowMound, .lupineSpires, .berryBush, .mossyLogMushroom, .fernCluster])
            }
            if bVal < 0.38 {
                return ([.blossom, .wisteria, .birch, .willow, .oak], [.lupineSpires, .hedgerowMound, .floweringShrub, .wildflowerBed, .fernCluster])
            }
            return ([.ancientOak, .oak, .wisteria, .birch, .blossom, .autumnMaple, .alpinePine], [.lupineSpires, .hedgerowMound, .floweringShrub, .berryBush, .fernCluster, .mossyLogMushroom, .wildflowerBed])
        }

        func floraScale(_ fk: VoxelFloraKind, roll: Float) -> Float {
            switch fk {
            case .floweringShrub, .autumnShrub, .berryBush: return 0.24 + roll * 0.08
            case .hedgerowMound: return 0.26 + roll * 0.10
            case .lupineSpires: return 0.26 + roll * 0.11
            case .hangingVines: return 0.32 + roll * 0.08
            case .cattailReeds, .fernCluster, .mossyLogMushroom, .riverBoulders: return 0.23 + roll * 0.08
            case .wildflowerBed: return 0.22 + roll * 0.07
            case .lilyPadLotus: return 0.30 + roll * 0.08
            }
        }

        func clearsLandmarkFront(_ wx: Float, _ wy: Float) -> Bool {
            for nw in elevMap.nodeWorlds {
                if hypot(wx - nw.pos.x, wy - (nw.pos.y - 3.6)) < 4.8 { return false }
            }
            return true
        }

        var treePositions: [SIMD2<Float>] = []
        let targetTrees = isSky ? 56 : 370

        // Layer A: Dense multi-tier overlapping woodland groves + lush companion undergrowth
        for attempt in 0..<(targetTrees * 16) {
            if treePositions.count >= targetTrees { break }
            let wx = b.minX + 3.0 + AutoChessVoxelElevationMap.hash2D(attempt * 13, 7, seed) * (spanX - 6.0)
            let wy = b.minY + 3.0 + AutoChessVoxelElevationMap.hash2D(attempt * 17, 29, seed ^ 0x99) * (spanY - 8.0)
            let rDist = elevMap.distToRoads(wx, wy)
            let nDist = elevMap.nearestNodeDist(wx, wy)
            if rDist < (isSky ? 2.4 : 2.8) || nDist < (isSky ? 4.4 : 5.6) { continue }
            if !clearsLandmarkFront(wx, wy) { continue }
            if bridgeCenters.contains(where: { hypot($0.x - wx, $0.y - wy) < 4.6 }) { continue }
            if isSky && elevMap.skyIslandAlpha(wx, wy) < 0.48 { continue }
            if !isSky && elevMap.waterDepthAt(wx, wy, nDist) > 0.04 { continue }
            if treePositions.contains(where: { hypot($0.x - wx, $0.y - wy) < (isSky ? 2.8 : 2.80) }) { continue }
            treePositions.append(SIMD2(wx, wy))

            let (trees, flora) = biomePalette(at: wx, wy)
            let tKind = trees[Int(AutoChessVoxelElevationMap.hash2D(attempt, 71, seed) * Float(trees.count)) % trees.count]
            let sizeRoll = AutoChessVoxelElevationMap.hash2D(attempt, 41, seed)
            let rawBaseScale: Float
            switch tKind {
            case .ancientOak, .wisteria: rawBaseScale = 0.34 + sizeRoll * 0.14
            case .alpinePine, .cypress: rawBaseScale = 0.32 + sizeRoll * 0.14
            default: rawBaseScale = sizeRoll < 0.16 ? 0.22 : (0.28 + sizeRoll * 0.14)
            }
            let baseScale = isSky ? rawBaseScale : (rawBaseScale * 1.08)
            let rot = AutoChessVoxelElevationMap.hash2D(attempt, 19, seed) * Float.pi * 2
            let zBase = elevMap.sampleHeight(wx, wy)
            addProp("tree:\(tKind)", translation(SIMD3(wx, wy, zBase)) * rotationZ(rot) * scale(baseScale),
                    center: SIMD2(wx, wy), radius: 5.5, shadow: true)

            let compCount = isSky ? 1 : (attempt % 3 == 0 ? 2 : 1)
            for ci in 0..<compCount {
                if builtProps.count > 3450 { break }
                let ang = AutoChessVoxelElevationMap.hash2D(attempt * 5 + ci, 83, seed) * Float.pi * 2
                let rad: Float = 1.8 + AutoChessVoxelElevationMap.hash2D(attempt * 3 + ci, 97, seed) * 2.4
                let cx = wx + cos(ang) * rad
                let cy = wy + sin(ang) * rad
                let cnDist = elevMap.nearestNodeDist(cx, cy)
                let crDist = elevMap.distToRoads(cx, cy)
                if crDist < 2.0 || cnDist < 4.0 { continue }
                if isSky && elevMap.skyIslandAlpha(cx, cy) < 0.48 { continue }
                if !isSky && elevMap.waterDepthAt(cx, cy, cnDist) > 0.03 { continue }
                let fKind = flora[Int(AutoChessVoxelElevationMap.hash2D(attempt + ci, 113, seed) * Float(flora.count)) % flora.count]
                if fKind == .hangingVines { continue }
                let fRoll = AutoChessVoxelElevationMap.hash2D(attempt + ci, 131, seed)
                addProp("flora:\(fKind)", translation(SIMD3(cx, cy, elevMap.sampleHeight(cx, cy))) * rotationZ(ang) * scale(floraScale(fKind, roll: fRoll)),
                        center: SIMD2(cx, cy), radius: 3.0, shadow: false)
            }
        }

        // Layer B: Sprawling waterfront ecosystem (willows, wisteria, reeds, hedgerows, lupines & lotus pads!)
        if !isSky {
            for i in 0..<88 {
                let wx = b.minX + 5.0 + Float(i) / 87.0 * (spanX - 10.0)
                let side: Float = i % 2 == 0 ? 1.0 : -1.0
                let wy = elevMap.riverCenterY(wx) + side * (4.1 + AutoChessVoxelElevationMap.hash2D(i, 61, seed) * 1.8)
                let nDist = elevMap.nearestNodeDist(wx, wy), rDist = elevMap.distToRoads(wx, wy)
                if nDist < 4.8 || rDist < 2.2 || bridgeCenters.contains(where: { hypot($0.x - wx, $0.y - wy) < 4.8 }) { continue }
                if elevMap.waterDepthAt(wx, wy, nDist) > 0.04 { continue }
                let fKey: String
                switch i % 7 {
                case 0: fKey = "tree:willow"
                case 1: fKey = "flora:cattailReeds"
                case 2: fKey = "flora:hedgerowMound"
                case 3: fKey = "tree:wisteria"
                case 4: fKey = "flora:lupineSpires"
                case 5: fKey = "flora:riverBoulders"
                default: fKey = "flora:fernCluster"
                }
                let s: Float = fKey.hasPrefix("tree:") ? (0.28 + AutoChessVoxelElevationMap.hash2D(i, 89, seed) * 0.08) : (0.25 + AutoChessVoxelElevationMap.hash2D(i, 89, seed) * 0.08)
                addProp(fKey, translation(SIMD3(wx, wy, elevMap.sampleHeight(wx, wy))) * rotationZ(AutoChessVoxelElevationMap.hash2D(i, 23, seed) * 6.28) * scale(s),
                        center: SIMD2(wx, wy), radius: 4.5, shadow: fKey.hasPrefix("tree:"))
            }
            for i in 0..<30 {
                let ang = Float(i) / 30.0 * Float.pi * 2.0 + 0.15
                let rad: Float = i % 2 == 0 ? 0.45 : 0.78
                let lx = elevMap.lakeCenter.x + cos(ang) * elevMap.lakeRX * rad
                let ly = elevMap.lakeCenter.y + sin(ang) * elevMap.lakeRY * rad
                if elevMap.nearestNodeDist(lx, ly) < 4.8 { continue }
                addProp("flora:lilyPadLotus", translation(SIMD3(lx, ly, -0.05)) * rotationZ(ang) * scale(0.30 + AutoChessVoxelElevationMap.hash2D(i, 47, seed) * 0.08),
                        center: SIMD2(lx, ly), radius: 3.0, shadow: false)
            }
            // Dedicated roadside & terrace-rim wildflower border belt (~120 lush cottage-garden clusters!)
            var roadBorderPlaced = 0
            let borderKeys = ["flora:hedgerowMound", "flora:lupineSpires", "flora:wildflowerBed", "flora:fernCluster"]
            for attempt in 0..<900 {
                if roadBorderPlaced >= 110 || builtProps.count > 3500 { break }
                let wx = b.minX + 5.0 + AutoChessVoxelElevationMap.hash2D(attempt * 23, 331, seed ^ 0x1B) * (spanX - 10.0)
                let wy = b.minY + 5.0 + AutoChessVoxelElevationMap.hash2D(attempt * 31, 337, seed ^ 0x4E) * (spanY - 10.0)
                let rDist = elevMap.distToRoads(wx, wy)
                let nDist = elevMap.nearestNodeDist(wx, wy)
                if rDist < 2.1 || rDist > 3.8 || nDist < 4.3 { continue }
                if !clearsLandmarkFront(wx, wy) || elevMap.waterDepthAt(wx, wy, nDist) > 0.03 { continue }
                let key = borderKeys[(roadBorderPlaced + attempt) % borderKeys.count]
                let sc: Float = 0.22 + AutoChessVoxelElevationMap.hash2D(attempt, 349, seed) * 0.09
                addProp(key, translation(SIMD3(wx, wy, elevMap.sampleHeight(wx, wy))) * rotationZ(AutoChessVoxelElevationMap.hash2D(attempt, 353, seed) * 6.28) * scale(sc),
                        center: SIMD2(wx, wy), radius: 2.8, shadow: false)
                roadBorderPlaced += 1
            }
        }

        // Layer C: Glade undergrowth & sky crystals (fixed premature break bug!)
        let targetCarpet = isSky ? 72 : 180
        var placedCarpet = 0
        for attempt in 0..<(targetCarpet * 8) {
            if placedCarpet >= targetCarpet || builtProps.count > 3520 { break }
            let wx = b.minX + 4.0 + AutoChessVoxelElevationMap.hash2D(attempt * 19, 137, seed ^ 0x5A) * (spanX - 8.0)
            let wy = b.minY + 4.0 + AutoChessVoxelElevationMap.hash2D(attempt * 23, 149, seed ^ 0xC3) * (spanY - 10.0)
            let nDist = elevMap.nearestNodeDist(wx, wy), rDist = elevMap.distToRoads(wx, wy)
            if rDist < 2.2 || nDist < 4.5 { continue }
            if isSky && elevMap.skyIslandAlpha(wx, wy) < 0.45 { continue }
            if !isSky && elevMap.waterDepthAt(wx, wy, nDist) > 0.03 { continue }
            let (_, flora) = biomePalette(at: wx, wy)
            let pickKey: String
            let emissive: Float
            let s: Float
            let r = AutoChessVoxelElevationMap.hash2D(attempt, 173, seed)
            if isSky && AutoChessVoxelElevationMap.hash2D(attempt, 211, seed) < 0.24 {
                pickKey = "skyCrystal"; emissive = 0.38; s = 0.26
            } else {
                let fk = flora[Int(AutoChessVoxelElevationMap.hash2D(attempt, 193, seed) * Float(flora.count)) % flora.count]
                if fk == .hangingVines { continue }
                pickKey = "flora:\(fk)"; emissive = 0
                s = floraScale(fk, roll: r)
            }
            addProp(pickKey, translation(SIMD3(wx, wy, elevMap.sampleHeight(wx, wy))) * rotationZ(AutoChessVoxelElevationMap.hash2D(attempt, 157, seed) * 6.28) * scale(s),
                    center: SIMD2(wx, wy), radius: 3.0, emissive: emissive, shadow: false)
            placedCarpet += 1
        }

        // Layer D: Plush multi-variant 3D flower & grass cushions uniting terrain with trees/landmarks (fixed premature break bug!)
        let tuftCount = isSky ? 72 : 160
        var placedTufts = 0
        for i in 0..<(tuftCount * 6) {
            if placedTufts >= tuftCount || builtProps.count > 3600 { break }
            let wx = b.minX + 4.0 + AutoChessVoxelElevationMap.hash2D(i * 17, 251, seed ^ 0x2F) * (spanX - 8.0)
            let wy = b.minY + 4.0 + AutoChessVoxelElevationMap.hash2D(i * 29, 263, seed ^ 0x71) * (spanY - 8.0)
            let nDist = elevMap.nearestNodeDist(wx, wy), rDist = elevMap.distToRoads(wx, wy)
            if rDist < 1.9 || nDist < 4.1 { continue }
            if isSky && elevMap.skyIslandAlpha(wx, wy) < 0.50 { continue }
            if !isSky && elevMap.waterDepthAt(wx, wy, nDist) > 0.03 { continue }
            let tv: Int
            if isSky {
                tv = [4, 1, 0][i % 3]
            } else {
                let (trees, _) = biomePalette(at: wx, wy)
                if trees.contains(.blossom) { tv = [1, 0, 4][i % 3] }
                else if trees.contains(.autumnMaple) || trees.contains(.autumnOak) { tv = [2, 0, 5][i % 3] }
                else if trees.contains(.alpinePine) { tv = [3, 5, 0][i % 3] }
                else { tv = [0, 1, 5][i % 3] }
            }
            let sc: Float = (0.25 + AutoChessVoxelElevationMap.hash2D(i, 277, seed) * 0.12) * 1.10
            addProp("tuft:\(tv)", translation(SIMD3(wx, wy, elevMap.sampleHeight(wx, wy))) * rotationZ(AutoChessVoxelElevationMap.hash2D(i, 281, seed) * 6.28) * scale(sc),
                    center: SIMD2(wx, wy), radius: 2.4, shadow: false)
            placedTufts += 1
        }

        // 7. Ambient 3D Voxel Wildlife (soaring birds/sky-gulls, butterflies, bunnies, sheep, river ducks & fireflies!)
        var builtCreatures: [VoxelAmbientCreature] = []
        if isSky {
            for i in 0..<10 {
                let wx = -46.0 + AutoChessVoxelElevationMap.hash2D(i * 11, 301, seed) * 92.0
                let wy = -26.0 + AutoChessVoxelElevationMap.hash2D(i * 17, 307, seed) * 56.0
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .soar, meshKey: "birdSky",
                    anchor: SIMD3(wx, wy, 11.0 + AutoChessVoxelElevationMap.hash2D(i, 311, seed) * 5.0),
                    orbitRadiusX: 9.0 + Float(i % 3) * 3.0, orbitRadiusY: 6.5 + Float(i % 2) * 2.5,
                    speed: 0.42 + Float(i % 4) * 0.08, phase: Float(i) * 0.95, scale: 0.18, emissive: 0
                ))
            }
            let bKeys = ["butterflyGold", "butterflyPink", "butterflyBlue"]
            for i in 0..<8 {
                let nw = elevMap.nodeWorlds[i % max(1, elevMap.nodeWorlds.count)]
                let ang = Float(i) * 1.7
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .flutter, meshKey: bKeys[i % bKeys.count],
                    anchor: SIMD3(nw.pos.x + cos(ang) * 2.4, nw.pos.y + sin(ang) * 2.0, nw.z + 2.2),
                    orbitRadiusX: 2.2, orbitRadiusY: 1.8, speed: 1.45, phase: Float(i) * 1.3, scale: 0.20, emissive: 0
                ))
            }
            for i in 0..<10 {
                let wx = -42.0 + AutoChessVoxelElevationMap.hash2D(i * 19, 313, seed) * 84.0
                let wy = -24.0 + AutoChessVoxelElevationMap.hash2D(i * 23, 317, seed) * 48.0
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .glowDrift, meshKey: i % 3 == 0 ? "fireflyWarm" : "fireflyCyan",
                    anchor: SIMD3(wx, wy, 1.8 + AutoChessVoxelElevationMap.hash2D(i, 331, seed) * 4.5),
                    orbitRadiusX: 2.8, orbitRadiusY: 2.4, speed: 0.72, phase: Float(i) * 1.15, scale: 0.22, emissive: 0.90
                ))
            }
        } else {
            // 8 soaring songbirds orbiting above the forest canopy
            for i in 0..<8 {
                let wx = -48.0 + AutoChessVoxelElevationMap.hash2D(i * 11, 301, seed) * 96.0
                let wy = -26.0 + AutoChessVoxelElevationMap.hash2D(i * 17, 307, seed) * 58.0
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .soar, meshKey: "birdMeadow",
                    anchor: SIMD3(wx, wy, 13.0 + AutoChessVoxelElevationMap.hash2D(i, 311, seed) * 5.0),
                    orbitRadiusX: 10.5 + Float(i % 3) * 2.5, orbitRadiusY: 7.0,
                    speed: 0.48 + Float(i % 3) * 0.08, phase: Float(i) * 1.1, scale: 0.18, emissive: 0
                ))
            }
            // 12 colorful butterflies fluttering above flower glades & near nodes
            let bKeys = ["butterflyGold", "butterflyBlue", "butterflyPink"]
            for i in 0..<12 {
                let nw = elevMap.nodeWorlds[i % max(1, elevMap.nodeWorlds.count)]
                let ang = Float(i) * 2.1
                let ox = nw.pos.x + cos(ang) * (4.5 + Float(i % 3) * 1.8)
                let oy = nw.pos.y + sin(ang) * (4.0 + Float(i % 2) * 1.5)
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .flutter, meshKey: bKeys[i % bKeys.count],
                    anchor: SIMD3(ox, oy, elevMap.sampleHeight(ox, oy) + 1.8),
                    orbitRadiusX: 2.6, orbitRadiusY: 2.0, speed: 1.55 + Float(i % 3) * 0.25, phase: Float(i) * 1.4, scale: 0.21, emissive: 0
                ))
            }
            // 6 hopping bunnies on grassy meadows away from water & roads
            var bunnies = 0
            for attempt in 0..<80 where bunnies < 6 {
                let wx = -44.0 + AutoChessVoxelElevationMap.hash2D(attempt * 13, 347, seed) * 88.0
                let wy = -26.0 + AutoChessVoxelElevationMap.hash2D(attempt * 19, 349, seed) * 52.0
                let nDist = elevMap.nearestNodeDist(wx, wy)
                if nDist < 7.5 || elevMap.distToRoads(wx, wy) < 4.5 || elevMap.waterDepthAt(wx, wy, nDist) > 0.04 { continue }
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .hop, meshKey: "bunny",
                    anchor: SIMD3(wx, wy, elevMap.sampleHeight(wx, wy)),
                    orbitRadiusX: 2.2, orbitRadiusY: 1.6, speed: 0.85, phase: Float(bunnies) * 1.7, scale: 0.24, emissive: 0
                ))
                bunnies += 1
            }
            // 5 grazing fluffy sheep on open hills
            var sheep = 0
            for attempt in 0..<80 where sheep < 5 {
                let wx = -48.0 + AutoChessVoxelElevationMap.hash2D(attempt * 23, 353, seed) * 96.0
                let wy = -24.0 + AutoChessVoxelElevationMap.hash2D(attempt * 29, 359, seed) * 52.0
                let nDist = elevMap.nearestNodeDist(wx, wy)
                if nDist < 9.5 || elevMap.distToRoads(wx, wy) < 5.5 || elevMap.waterDepthAt(wx, wy, nDist) > 0.04 { continue }
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .graze, meshKey: "sheep",
                    anchor: SIMD3(wx, wy, elevMap.sampleHeight(wx, wy)),
                    orbitRadiusX: 1.8, orbitRadiusY: 1.4, speed: 0.34, phase: Float(sheep) * 2.1, scale: 0.28, emissive: 0
                ))
                sheep += 1
            }
            // 4 ducks gliding peacefully on the scenic lake surface!
            for i in 0..<4 {
                let ang = Float(i) * 1.57 + 0.3
                let dx = elevMap.lakeCenter.x + cos(ang) * elevMap.lakeRX * 0.38
                let dy = elevMap.lakeCenter.y + sin(ang) * elevMap.lakeRY * 0.38
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .swim, meshKey: "duck",
                    anchor: SIMD3(dx, dy, -0.06),
                    orbitRadiusX: 3.2, orbitRadiusY: 2.0, speed: 0.42 + Float(i % 2) * 0.12, phase: Float(i) * 1.8, scale: 0.24, emissive: 0
                ))
            }
            // 8 warm fireflies drifting near water & forest shrines
            for i in 0..<8 {
                let wx = -38.0 + AutoChessVoxelElevationMap.hash2D(i * 31, 367, seed) * 76.0
                let wy = elevMap.riverCenterY(wx) + (i % 2 == 0 ? 3.5 : -3.5)
                builtCreatures.append(VoxelAmbientCreature(
                    motion: .glowDrift, meshKey: "fireflyWarm",
                    anchor: SIMD3(wx, wy, max(0.8, elevMap.sampleHeight(wx, wy) + 1.4)),
                    orbitRadiusX: 2.5, orbitRadiusY: 2.0, speed: 0.78, phase: Float(i) * 1.1, scale: 0.20, emissive: 0.88
                ))
            }
        }

        let wfAnchors: [SIMD3<Float>] = builtProps.compactMap { p in
            if p.meshKey == "waterfallGorge" {
                let c = p.model.columns.3
                return SIMD3(c.x, c.y - 1.2, max(0.2, c.z + 0.5))
            }
            if p.meshKey == "skyWaterfall" {
                let c = p.model.columns.3
                let sy = simd_length(SIMD3(p.model.columns.1.x, p.model.columns.1.y, p.model.columns.1.z))
                return SIMD3(c.x, c.y, c.z - sy * 15.0)
            }
            return nil
        }

        return BuiltWorld(
            maskW: maskW, maskH: maskH, maskBytes: maskBytes,
            terrainVerts: terrainVerts, terrainIndices: terrainIndices, waterVerts: waterVerts,
            uniforms: uniforms, props: builtProps, creatures: builtCreatures, waterfallAnchors: wfAnchors
        )
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    private static func extractFrustumPlanes(_ m: simd_float4x4) -> [SIMD4<Float>] {
        let r0 = SIMD4<Float>(m.columns.0.x, m.columns.1.x, m.columns.2.x, m.columns.3.x)
        let r1 = SIMD4<Float>(m.columns.0.y, m.columns.1.y, m.columns.2.y, m.columns.3.y)
        let r2 = SIMD4<Float>(m.columns.0.z, m.columns.1.z, m.columns.2.z, m.columns.3.z)
        let r3 = SIMD4<Float>(m.columns.0.w, m.columns.1.w, m.columns.2.w, m.columns.3.w)
        let raw = [r3 + r0, r3 - r0, r3 + r1, r3 - r1, r2, r3 - r2]
        return raw.map { p in
            let len = max(1e-6, simd_length(SIMD3(p.x, p.y, p.z)))
            return p / len
        }
    }

    private static func sphereInFrustum(_ c: SIMD3<Float>, radius: Float, planes: [SIMD4<Float>]) -> Bool {
        for p in planes {
            if p.x * c.x + p.y * c.y + p.z * c.z + p.w < -radius { return false }
        }
        return true
    }

    private func ensureStagingBuffer(slot: Int, neededCount: Int) -> MTLBuffer? {
        let cap = max(neededCount, 512)
        if let existing = instanceStagingBuffers[slot], instanceStagingCapacity[slot] >= cap {
            return existing
        }
        let allocCap = max(cap, instanceStagingCapacity[slot] * 2)
        let buf = device.makeBuffer(length: allocCap * MemoryLayout<VoxelMapDrawUniforms>.stride, options: .storageModeShared)
        instanceStagingBuffers[slot] = buf
        instanceStagingCapacity[slot] = allocCap
        return buf
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if !paused { elapsed += Float(min(0.1, max(0.0, now - lastFrameTime))) }
        lastFrameTime = now

        // Adaptive idle FPS: 30fps while moving/marching, 20fps while stationary!
        stateLock.lock()
        let cam = camera
        let walking = heroActors.contains { $0.isWalking }
        stateLock.unlock()
        let camMoved = simd_distance(cam.eye, lastCameraEye) > 0.02 || simd_distance(cam.clampedTarget, lastCameraTarget) > 0.02
        if camMoved || walking {
            idleSinceTime = now
            lastCameraEye = cam.eye
            lastCameraTarget = cam.clampedTarget
            if view.preferredFramesPerSecond != 30 { view.preferredFramesPerSecond = 30 }
        } else if (now - idleSinceTime) > 1.5 {
            if view.preferredFramesPerSecond != 20 { view.preferredFramesPerSecond = 20 }
        }

        guard inFlight.wait(timeout: .now()) == .success else { return }
        guard let drawable = view.currentDrawable,
              let passDescriptor = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer() else {
            inFlight.signal(); return
        }
        let w = Int(view.drawableSize.width), h = Int(view.drawableSize.height)
        guard w > 0, h > 0 else { inFlight.signal(); return }

        do {
            try encodeFrame(command: command, finalPass: passDescriptor, width: w, height: h, time: elapsed, cameraOverride: nil)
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
        desc.usage = [.renderTarget, .shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { throw ShadowLabError.setup("无法分配 3D 地图深度缓冲") }
        mainDepthTexture = tex
        return tex
    }

    private func encodeFrame(
        command: MTLCommandBuffer,
        finalPass: MTLRenderPassDescriptor,
        width: Int,
        height: Int,
        time: Float,
        cameraOverride: AutoChessVoxelCamera?
    ) throws {
        stateLock.lock()
        let tBuf = terrainBuffer
        let tIdxBuf = terrainIndexBuffer
        let tIdxCount = terrainIndexCount
        let tCount = terrainVertexCount
        let wBuf = waterBuffer
        let wCount = waterVertexCount
        let maskTex = terrainMaskTexture
        var tUniforms = terrainUniforms
        let curProps = props
        let curCreatures = creatures
        let curWFAnchors = waterfallAnchors
        let curHeroes = heroActors
        let curSelected = selectedHeroIDs
        let curBeacons = mapBeacons
        let cam = cameraOverride ?? camera
        let theme = currentTheme
        let curSig = builtSignature
        stateLock.unlock()

        tUniforms.biomeParams.z = time

        let camTarget = cam.clampedTarget
        let sunDir = simd_normalize(SIMD3<Float>(-0.56, -0.44, 1.12))
        // Texel-snapped camera-centered directional shadow frustum (zero swimming when panning!)
        let halfW = max(44.0, cam.distance * 0.66)
        let halfH = max(36.0, cam.distance * 0.54)
        let texelSnap = (halfW * 2.0) / Float(shadowSize)
        let snappedTarget = SIMD3<Float>(
            (camTarget.x / texelSnap).rounded() * texelSnap,
            (camTarget.y / texelSnap).rounded() * texelSnap,
            0.0
        )
        let lightView = ShadowLabMath.lookAt(eye: snappedTarget + sunDir * 88.0, target: snappedTarget, up: SIMD3(0, 0, 1))
        let lightProj = ShadowLabMath.orthographic(halfWidth: halfW, halfHeight: halfH, near: 1.0, far: 210.0)
        let lightViewProj = lightProj * lightView

        let skyTop: SIMD3<Float> = theme == .skyIsland ? SIMD3(0.32, 0.56, 0.80) : SIMD3(0.42, 0.64, 0.84)
        let skyHorizon: SIMD3<Float> = theme == .skyIsland ? SIMD3(0.84, 0.90, 0.94) : SIMD3(0.92, 0.88, 0.78)
        let fogStart = max(56.0, cam.distance * 0.88)

        var frameU = VoxelMapFrameUniforms(
            viewProj: cam.viewProj,
            lightViewProj: lightViewProj,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(cam.eye, 0.0038),
            skyTop: SIMD4(skyTop, fogStart),
            skyHorizon: SIMD4(skyHorizon, theme == .skyIsland ? 8.0 : 1.0),
            options: SIMD4(1.0, 1.0 / Float(shadowSize), 0.92, 0.72)
        )

        // True 6-plane frustum culling + distance limit eliminates behind-camera & offscreen props!
        let planes = Self.extractFrustumPlanes(cam.viewProj)
        let cullLimit = max(54.0, cam.distance * 0.86)
        let smallPropLimit = min(cullLimit, max(42.0, cam.distance * 0.72))
        let skipTufts = cam.distance > 86.0
        let isOverview = cam.distance > 86.0
        let overviewSkipKeys: Set<String> = [
            "flora:wildflowerBed", "flora:fernCluster", "flora:mossyLogMushroom",
            "flora:cattailReeds", "flora:riverBoulders", "flora:lilyPadLotus"
        ]
        let visibleProps = curProps.filter { p in
            if p.isCloud {
                return Self.sphereInFrustum(SIMD3(p.centerXY.x, p.centerXY.y, p.centerZ), radius: p.cullRadius + 4.0, planes: planes)
            }
            if skipTufts && p.meshKey.hasPrefix("tuft:") { return false }
            if isOverview && overviewSkipKeys.contains(p.meshKey) { return false }
            let limit = p.cullRadius <= 3.0 ? smallPropLimit : cullLimit
            if hypot(p.centerXY.x - camTarget.x, p.centerXY.y - camTarget.y) > (limit + p.cullRadius) { return false }
            return Self.sphereInFrustum(SIMD3(p.centerXY.x, p.centerXY.y, p.centerZ + p.cullRadius * 0.4), radius: p.cullRadius + 3.5, planes: planes)
        }

        // Determine whether directional shadow map needs re-rendering (skip when stationary!)
        let anyHeroWalking = curHeroes.contains { $0.isWalking }
        let shadowInterval: Float = anyHeroWalking ? 0.08 : 0.25
        let needShadowUpdate = cameraOverride != nil
            || !hasValidShadow
            || curSig != lastShadowSignature
            || simd_distance(snappedTarget, lastShadowSnappedTarget) > 0.01
            || abs(halfW - lastShadowHalfW) > 0.05
            || (time - lastShadowUpdateTime) >= shadowInterval

        // Group visible props by meshKey into a single double-buffered GPU staging buffer for hardware instancing!
        var opaqueGroups: [String: [VoxelMapDrawUniforms]] = [:]
        var shadowGroups: [String: [VoxelMapDrawUniforms]] = [:]
        var transGroups: [String: [VoxelMapDrawUniforms]] = [:]
        var totalInst = 0
        for p in visibleProps {
            guard let gpu = meshLibrary[p.meshKey] else { continue }
            var model = p.model
            if p.isCloud {
                model = Self.translation(SIMD3(sin(time * 0.35 + p.cloudPhase) * 2.0, 0, cos(time * 0.28 + p.cloudPhase) * 0.4)) * model
            }
            let du = VoxelMapDrawUniforms(model: model, normalMatrix: model, tint: SIMD4(1, 1, 1, 1), params: SIMD4(p.emissiveBoost, 1, 0, 0))
            if gpu.opaqueBuffer != nil && gpu.opaqueCount > 0 {
                opaqueGroups[p.meshKey, default: []].append(du)
                totalInst += 1
                if needShadowUpdate && p.castsShadow && (!isOverview || p.cullRadius > 3.5) {
                    shadowGroups[p.meshKey, default: []].append(du)
                    totalInst += 1
                }
            }
            if gpu.translucentBuffer != nil && gpu.translucentCount > 0 {
                transGroups[p.meshKey, default: []].append(du)
                totalInst += 1
            }
        }

        // Soft ground contact shadows beneath WorldMap heroes (instanced in translucent pass!)
        if meshLibrary["contactShadow"] != nil {
            for actor in curHeroes {
                let wp = actor.worldPosition
                let csScale = actor.scale * 1.45 * max(0.55, 1.0 - actor.bobOffset * 0.14)
                let csm = Self.translation(SIMD3(wp.x, wp.y, wp.z + 0.05)) * Self.scale3(csScale, csScale * 0.85, 1.0)
                transGroups["contactShadow", default: []].append(VoxelMapDrawUniforms(
                    model: csm, normalMatrix: csm, tint: SIMD4(0.14, 0.18, 0.28, 0.85), params: SIMD4(0.0, -1.0, 0, 0)
                ))
                totalInst += 1
            }
        }

        // Animated waterfall plunge-pool splash mist & gentle Sky Island drifting motes (instanced fxStarCross!)
        if meshLibrary["fxStarCross"] != nil {
            for (wi, anc) in curWFAnchors.enumerated() {
                guard hypot(anc.x - camTarget.x, anc.y - camTarget.y) <= (cullLimit + 8.0) else { continue }
                for di in 0..<5 {
                    let ph = Float(wi * 5 + di) * 1.37
                    let cyc = (time * (0.95 + Float(di % 3) * 0.22) + ph).truncatingRemainder(dividingBy: 1.0)
                    let sx = sin(ph * 3.1) * (1.2 + cyc * 1.8)
                    let sy = -0.35 - cyc * 1.4
                    let dz = sin(cyc * Float.pi) * (1.2 + Float(di % 2) * 0.5)
                    let envA = sin(cyc * Float.pi)
                    let sm = Self.translation(SIMD3(anc.x + sx, anc.y + sy, anc.z + dz))
                        * Self.rotationZ(time * 2.1 + ph) * Self.scale(0.28 + envA * 0.16)
                    transGroups["fxStarCross", default: []].append(VoxelMapDrawUniforms(
                        model: sm, normalMatrix: sm, tint: SIMD4(0.86, 0.98, 1.0, 0.72 * envA), params: SIMD4(0.85, -2.0, 0, ph)
                    ))
                    totalInst += 1
                }
            }
            if theme == .skyIsland {
                for i in 0..<16 {
                    let ph = Float(i) * 1.618
                    let mx = sin(ph * 4.3) * 44.0 + sin(time * 0.45 + ph) * 3.0
                    let my = cos(ph * 3.1) * 28.0 + cos(time * 0.38 + ph) * 2.2
                    let mz = 1.5 + Float(i % 6) * 2.1 + sin(time * 1.1 + ph) * 0.9
                    let sm = Self.translation(SIMD3(mx, my, mz)) * Self.rotationZ(time * 1.5 + ph) * Self.scale(0.32)
                    let col: SIMD4<Float> = (i % 2 == 0) ? SIMD4(1.0, 0.96, 0.78, 0.78) : SIMD4(0.80, 0.95, 1.0, 0.78)
                    transGroups["fxStarCross", default: []].append(VoxelMapDrawUniforms(
                        model: sm, normalMatrix: sm, tint: col, params: SIMD4(1.05, -2.0, 0, ph)
                    ))
                    totalInst += 1
                }
            }
        }

        let slot = stagingSlot
        stagingSlot = (stagingSlot + 1) & 1
        let stagingBuf = ensureStagingBuffer(slot: slot, neededCount: max(1, totalInst))
        var writeIdx = 0
        let stride = MemoryLayout<VoxelMapDrawUniforms>.stride
        func packGroups(_ groups: [String: [VoxelMapDrawUniforms]]) -> [(VoxelMapGPUMesh, Int, Int)] {
            guard let buf = stagingBuf else { return [] }
            let basePtr = buf.contents().assumingMemoryBound(to: VoxelMapDrawUniforms.self)
            var batches: [(VoxelMapGPUMesh, Int, Int)] = []
            batches.reserveCapacity(groups.count)
            for (key, list) in groups {
                guard let gpu = meshLibrary[key], !list.isEmpty else { continue }
                let byteOffset = writeIdx * stride
                list.withUnsafeBufferPointer { src in
                    if let addr = src.baseAddress {
                        (basePtr + writeIdx).update(from: addr, count: list.count)
                    }
                }
                batches.append((gpu, byteOffset, list.count))
                writeIdx += list.count
            }
            return batches
        }
        let shadowBatches = needShadowUpdate ? packGroups(shadowGroups) : []
        let opaqueBatches = packGroups(opaqueGroups)
        let transBatches = packGroups(transGroups)
        lastPerfLogSummary = "draws=\(opaqueBatches.count)+\(transBatches.count) inst vis=\(visibleProps.count)/\(curProps.count) sh=\(needShadowUpdate ? 1 : 0)"

        // Exact 3D hero transforms directly from shared elevationMap worldPosition (0.00px alignment!)
        var heroDraws: [(VoxelMapGPUMesh, VoxelMapDrawUniforms)] = []
        heroDraws.reserveCapacity(curHeroes.count)
        for actor in curHeroes {
            let gpu = heroGPU(for: actor.style)
            let wp = actor.worldPosition
            let model = Self.translation(SIMD3(wp.x, wp.y, wp.z + actor.bobOffset))
                * Self.rotationZ(actor.facingAngle)
                * Self.scale(actor.scale)
            let heroAnim = SIMD4<Float>(2, 10.5, 0, actor.isWalking ? 1.0 : 0.0)
            heroDraws.append((gpu, VoxelMapDrawUniforms(
                model: model, normalMatrix: model, tint: SIMD4(1, 1, 1, 1),
                params: SIMD4(0.18, 1.0, 0.0, actor.animPhase),
                animParams: heroAnim
            )))
        }

        // Animated 3D ambient wildlife transforms (computed once so ground creatures cast live animated 3D shadows!)
        var creatureDraws: [(VoxelMapGPUMesh, VoxelMapDrawUniforms, Bool)] = []
        creatureDraws.reserveCapacity(curCreatures.count)
        for c in curCreatures {
            guard hypot(c.anchor.x - camTarget.x, c.anchor.y - camTarget.y) <= (cullLimit + 10.0),
                  let gpu = meshLibrary[c.meshKey], gpu.opaqueBuffer != nil, gpu.opaqueCount > 0 else { continue }
            let ang = time * c.speed + c.phase
            let x = c.anchor.x + cos(ang) * c.orbitRadiusX
            let y = c.anchor.y + sin(ang) * c.orbitRadiusY
            let z: Float
            let animP: SIMD4<Float>
            let castShadow: Bool
            switch c.motion {
            case .soar:
                z = c.anchor.z + sin(ang * 2.0) * 0.65
                animP = SIMD4(1, 7.2, 0, 1.40) // Bird/gull hinged wing flap
                castShadow = false
            case .flutter:
                z = c.anchor.z + sin(ang * 3.8) * 0.72
                animP = SIMD4(1, 15.5, 0, 0.55) // Butterfly rapid wing flutter
                castShadow = false
            case .hop:
                z = c.anchor.z + abs(sin(time * 5.2 + c.phase)) * 0.42
                animP = SIMD4(5, 5.2, 0, 1.0) // Bunny hop & ear twitch
                castShadow = true
            case .graze:
                z = c.anchor.z
                animP = SIMD4(6, 1.05, 0, 1.0) // Sheep grazing head dip + slow step
                castShadow = true
            case .swim:
                z = c.anchor.z + sin(time * 2.4 + c.phase) * 0.04
                animP = SIMD4(8, 2.8, 0, 1.0) // Duck bob + tail wag + water dip
                castShadow = false
            case .glowDrift:
                z = c.anchor.z + sin(ang * 2.3) * 0.60
                animP = .zero
                castShadow = false
            }
            let vx = -sin(ang) * c.orbitRadiusX
            let vy = cos(ang) * c.orbitRadiusY
            let yaw = atan2(vy, vx) - Float.pi * 0.5
            let cm = Self.translation(SIMD3(x, y, z)) * Self.rotationZ(yaw) * Self.scale(c.scale)
            creatureDraws.append((gpu, VoxelMapDrawUniforms(
                model: cm, normalMatrix: cm, tint: SIMD4(1, 1, 1, 1),
                params: SIMD4(c.emissive, 1, 0, c.phase),
                animParams: animP
            ), castShadow))
        }

        // 1. Directional Shadow Pass (cached when stationary! 1280×1280 instanced indexed quads!)
        let idxBuf = sharedQuadIndexBuf
        if needShadowUpdate {
            hasValidShadow = true
            lastShadowSignature = curSig
            lastShadowSnappedTarget = snappedTarget
            lastShadowHalfW = halfW
            lastShadowUpdateTime = time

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

                if theme != .skyIsland, let tBuf, let tIdxBuf, tIdxCount > 0 {
                    shEnc.setRenderPipelineState(terrainShadowPipeline)
                    shEnc.setDepthBias(2.2, slopeScale: 2.8, clamp: 0.02)
                    shEnc.setVertexBuffer(tBuf, offset: 0, index: 0)
                    shEnc.drawIndexedPrimitives(type: .triangle, indexCount: tIdxCount, indexType: .uint32, indexBuffer: tIdxBuf, indexBufferOffset: 0)
                    shEnc.setDepthBias(0, slopeScale: 0, clamp: 0)
                }

                if let stagingBuf {
                    shEnc.setRenderPipelineState(shadowInstancedPipeline)
                    for (gpu, offset, count) in shadowBatches {
                        guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                        shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                        shEnc.setVertexBuffer(stagingBuf, offset: offset, index: 2)
                        drawMesh(shEnc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf, instanceCount: count)
                    }
                }

                shEnc.setRenderPipelineState(shadowPipeline)
                for (gpu, var u) in heroDraws {
                    guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                    shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                    shEnc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                    drawMesh(shEnc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf)
                }
                for (gpu, var u, castShadow) in creatureDraws where castShadow {
                    guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                    shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                    shEnc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                    drawMesh(shEnc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf)
                }
                shEnc.endEncoding()
            }
        }

        // 2. Opaque Linear HDR MRT Pass (0.85× internal res) -> Hybrid Voxel GI -> Translucent HDR -> Fast ACES + Tilt-Shift!
        let intW = max(16, (Int((Float(width) * renderScale).rounded()) / 2) * 2)
        let intH = max(16, (Int((Float(height) * renderScale).rounded()) / 2) * 2)
        let depthTex = try ensureMainDepth(width: intW, height: intH)
        let mainPass = try hybridGI.opaqueRenderPassDescriptor(depthTexture: depthTex)
        let moodCode: Float = theme == .skyIsland ? 8.0 : 1.0
        let giMood = VoxelGIUniforms.moodSunAndExposure(moodCode)
        let giU = VoxelGIUniforms(
            viewProj: cam.viewProj,
            invViewProj: cam.invViewProj,
            lightViewProj: lightViewProj,
            cameraPos: SIMD4(cam.eye, 0.0038),
            sunDirTime: SIMD4(sunDir, time),
            sunColorStrength: SIMD4(giMood.sunLinear, giMood.godRay),
            skyTop: SIMD4(VoxelGIUniforms.linearizeSRGB(skyTop), fogStart),
            skyHorizon: SIMD4(VoxelGIUniforms.linearizeSRGB(skyHorizon), moodCode),
            giParams: SIMD4(giMood.giBounce, 0.85, giMood.exposure, 0),
            texSize: SIMD4(Float(intW), Float(intH), Float(max(8, (intW + 3) / 4)), Float(max(8, (intH + 3) / 4)))
        )

        guard let enc = command.makeRenderCommandEncoder(descriptor: mainPass) else {
            throw ShadowLabError.setup("无法创建 3D 体素大地图主通道")
        }

        // 2a. Sky Gradient
        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthStateNone)
        enc.setCullMode(.none)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // 2b. Distortion-Free Triplanar 4-Biome Ground Terrain (stride-2 indexed)
        if let tBuf, let tIdxBuf, tIdxCount > 0, let maskTex {
            enc.setRenderPipelineState(terrainPipeline)
            enc.setDepthStencilState(depthStateWrite)
            enc.setCullMode(.none)
            enc.setVertexBuffer(tBuf, offset: 0, index: 0)
            enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
            enc.setFragmentBytes(&tUniforms, length: MemoryLayout<VoxelTerrainUniforms>.stride, index: 2)
            enc.setFragmentTexture(shadowMap, index: 0)
            enc.setFragmentTexture(maskTex, index: 1)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: tIdxCount, indexType: .uint32, indexBuffer: tIdxBuf, indexBufferOffset: 0)
        }
        _ = tCount

        // 2c. Translucent water moved after Hybrid GI so indirect bounce colors riverbanks first!
        // 2d. Hardware-instanced 2× Sculpted Landmarks, Retaining Plinths, Cliffs, Bridges & Flora!
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)

        if let stagingBuf {
            enc.setRenderPipelineState(opaqueInstancedPipeline)
            for (gpu, offset, count) in opaqueBatches {
                guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
                enc.setVertexBuffer(buf, offset: 0, index: 0)
                enc.setVertexBuffer(stagingBuf, offset: offset, index: 2)
                enc.setFragmentBuffer(stagingBuf, offset: offset, index: 2)
                drawMesh(enc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf, instanceCount: count)
            }
        }

        enc.setRenderPipelineState(opaquePipeline)
        for (gpu, var u) in heroDraws {
            guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            drawMesh(enc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf)
        }

        // Golden glowing 3D selection rings under selected heroes!
        if !curSelected.isEmpty, let haloGPU = meshLibrary["selectionHalo"], let buf = haloGPU.opaqueBuffer, haloGPU.opaqueCount > 0 {
            let pulse: Float = 0.23 + 0.03 * sin(time * 5.0)
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            for actor in curHeroes where curSelected.contains(actor.id) {
                let wp = actor.worldPosition
                let hm = Self.translation(SIMD3(wp.x, wp.y, wp.z + 0.08)) * Self.scale(pulse)
                var u = VoxelMapDrawUniforms(model: hm, normalMatrix: hm, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0.85, 0, 0, 0))
                enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                drawMesh(enc, vertexCount: haloGPU.opaqueCount, indexed: haloGPU.opaqueIndexed, indexBuffer: idxBuf)
            }
        }

        // Ground-hugging 3D map beacons (soft warm storybook rings + gently orbiting 3D sparkle stars!)
        if !curBeacons.isEmpty, let haloGPU = meshLibrary["selectionHalo"], let buf = haloGPU.opaqueBuffer, haloGPU.opaqueCount > 0 {
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            for (bIdx, beacon) in curBeacons.enumerated() where beacon.scale > 0.01 {
                let p = 1.0 + 0.05 * sin(time * 4.2 + Float(bIdx) * 1.1)
                let hm = Self.translation(SIMD3(beacon.position.x, beacon.position.y, beacon.position.z + 0.10)) * Self.scale(beacon.scale * p)
                var u = VoxelMapDrawUniforms(model: hm, normalMatrix: hm, tint: beacon.color, params: SIMD4(0.32, 0, 0, 0))
                enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                drawMesh(enc, vertexCount: haloGPU.opaqueCount, indexed: haloGPU.opaqueIndexed, indexBuffer: idxBuf)
            }
            if let starGPU = meshLibrary["fxStarCross"], let sBuf = starGPU.opaqueBuffer, starGPU.opaqueCount > 0 {
                enc.setVertexBuffer(sBuf, offset: 0, index: 0)
                for (bIdx, beacon) in curBeacons.enumerated() where beacon.showSparkles {
                    for k in 0..<3 {
                        let ang = time * 2.1 + Float(k) * 2.094 + Float(bIdx) * 0.7
                        let r: Float = 2.9 + 0.35 * sin(time * 2.8 + Float(k))
                        let lift: Float = 1.2 + Float((time * 1.5 + Float(k) * 0.37).truncatingRemainder(dividingBy: 1.0)) * 3.0
                        let sx = beacon.position.x + cos(ang) * r
                        let sy = beacon.position.y + sin(ang) * r
                        let sz = beacon.position.z + lift
                        let sm = Self.translation(SIMD3(sx, sy, sz)) * Self.rotationZ(ang) * Self.scale(0.15)
                        var u = VoxelMapDrawUniforms(model: sm, normalMatrix: sm, tint: beacon.color, params: SIMD4(0.95, 0, 0, 0))
                        enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                        enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
                        drawMesh(enc, vertexCount: starGPU.opaqueCount, indexed: starGPU.opaqueIndexed, indexBuffer: idxBuf)
                    }
                }
            }
        }

        // Animated 3D ambient wildlife (distance-culled, live GPU animation!)
        for (gpu, var u, _) in creatureDraws {
            guard let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelMapDrawUniforms>.stride, index: 2)
            drawMesh(enc, vertexCount: gpu.opaqueCount, indexed: gpu.opaqueIndexed, indexBuffer: idxBuf)
        }

        enc.endEncoding()

        // 2e. 1/4-res Hybrid SSGI + Crevice AO + Shadow-Occluded Volumetric God Rays + 2-pass À-Trous
        hybridGI.encodeGIPasses(command: command, depthTexture: depthTex, shadowMap: shadowMap, uniforms: giU)

        // 2f. Translucent Linear HDR Pass (Animated Crystal Water & Sky Waterfall Ribbons)
        let trPass = hybridGI.translucentRenderPassDescriptor(depthTexture: depthTex)
        if let trEnc = command.makeRenderCommandEncoder(descriptor: trPass) {
            trEnc.setDepthStencilState(depthStateReadOnly)
            if theme != .skyIsland, let wBuf, wCount > 0, let maskTex {
                trEnc.setRenderPipelineState(waterPipeline)
                trEnc.setCullMode(.none)
                trEnc.setVertexBuffer(wBuf, offset: 0, index: 0)
                trEnc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
                trEnc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
                trEnc.setFragmentBytes(&tUniforms, length: MemoryLayout<VoxelTerrainUniforms>.stride, index: 2)
                trEnc.setFragmentTexture(shadowMap, index: 0)
                trEnc.setFragmentTexture(maskTex, index: 1)
                trEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: wCount)
            }
            if let stagingBuf, !transBatches.isEmpty {
                trEnc.setRenderPipelineState(translucentInstancedPipeline)
                trEnc.setCullMode(.back)
                trEnc.setFrontFacing(.counterClockwise)
                trEnc.setVertexBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
                trEnc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelMapFrameUniforms>.stride, index: 1)
                trEnc.setFragmentTexture(shadowMap, index: 0)
                for (gpu, offset, count) in transBatches {
                    guard let buf = gpu.translucentBuffer, gpu.translucentCount > 0 else { continue }
                    trEnc.setVertexBuffer(buf, offset: 0, index: 0)
                    trEnc.setVertexBuffer(stagingBuf, offset: offset, index: 2)
                    trEnc.setFragmentBuffer(stagingBuf, offset: offset, index: 2)
                    drawMesh(trEnc, vertexCount: gpu.translucentCount, indexed: gpu.translucentIndexed, indexBuffer: idxBuf, instanceCount: count)
                }
            }
            trEnc.endEncoding()
        }

        // 2g. Fast 4-pass ACES + Tilt-Shift + Bloom + Grade composite straight into finalPass (upscales 0.85× -> native!)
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

    // MARK: - Synchronous Offscreen Snapshot

    func renderOffscreenSnapshot(
        width: Int = 1280,
        height: Int = 720,
        time: Float = 1.6,
        camera: AutoChessVoxelCamera? = nil
    ) throws -> UIImage {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc), let command = queue.makeCommandBuffer() else {
            throw ShadowLabError.setup("无法分配 3D 地图离屏审图纹理")
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        try encodeFrame(command: command, finalPass: pass, width: width, height: height, time: time, cameraOverride: camera)
        command.commit()
        command.waitUntilCompleted()
        if let err = command.error { throw err }
        let gpuMs = max(0, (command.gpuEndTime - command.gpuStartTime) * 1000.0)
        print(String(format: "[VoxelPerf] WorldMap(%@) GPU: %.2f ms (%@)", currentTheme == .skyIsland ? "sky" : "meadow", gpuMs, lastPerfLogSummary))

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }

        if ProcessInfo.processInfo.environment["VOXEL_PERF_WARM"] == "1",
           let warmCmd = queue.makeCommandBuffer() {
            stateLock.lock()
            let prevCam = self.camera
            self.camera = camera ?? prevCam
            stateLock.unlock()
            let warmPass = MTLRenderPassDescriptor()
            warmPass.colorAttachments[0].texture = target
            try? encodeFrame(command: warmCmd, finalPass: warmPass, width: width, height: height, time: time, cameraOverride: nil)
            warmCmd.commit()
            warmCmd.waitUntilCompleted()
            let warmMs = max(0, (warmCmd.gpuEndTime - warmCmd.gpuStartTime) * 1000.0)
            print(String(format: "[VoxelPerfWarm] WorldMap(%@) GPU: %.2f ms (%@)", currentTheme == .skyIsland ? "sky" : "meadow", warmMs, lastPerfLogSummary))
            stateLock.lock()
            self.camera = prevCam
            stateLock.unlock()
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
