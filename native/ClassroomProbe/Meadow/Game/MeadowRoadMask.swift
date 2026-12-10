import UIKit
import MeadowWorldSupport

/// Complete deterministic terrain, elevation, terraced plateaus, water flow,
/// strictly aligned bridge, cliff-embedded staircase, and Sky Island archipelago layout.
struct MeadowWaterSystem {
    struct SkyLobe {
        let center: CGPoint
        let rx: CGFloat
        let ry: CGFloat
        let islandID: Int
    }
    struct SkyCauseway {
        let a: CGPoint
        let b: CGPoint
        let halfWidth: CGFloat
        let islandID: Int
    }
    struct Lake {
        let center: CGPoint
        let rx: CGFloat
        let ry: CGFloat
        let lobeCenter: CGPoint
        let lobeRx: CGFloat
        let lobeRy: CGFloat
    }
    struct Bridge {
        enum Orientation { case horizontal, vertical }
        let center: CGPoint
        /// Unit tangent along the road in map coordinates (+X right, +Y down).
        let roadDir: CGVector
        /// Exact SpriteKit zRotation aligning the chosen sprite axis to the road tangent.
        let angle: CGFloat
        let orientation: Orientation
        let mirror: Bool
        let spriteWidth: CGFloat
        let halfSpan: CGFloat
        let halfWidth: CGFloat

        /// Oriented bounding box containment test so no boulders/trees/flowers ever clip bridge deck or railings.
        func contains(_ p: CGPoint, padAlong: CGFloat = 12, padAcross: CGFloat = 18) -> Bool {
            let dx = p.x - center.x, dy = p.y - center.y
            let along = abs(dx * roadDir.dx + dy * roadDir.dy)
            let across = abs(-dx * roadDir.dy + dy * roadDir.dx)
            return along < halfSpan + padAlong && across < halfWidth + padAcross
        }
    }
    struct Stair {
        enum Orientation { case front, diagNE, diagNW, sideE, sideW }
        let center: CGPoint
        let uphillDir: CGVector
        let orientation: Orientation
    }
    struct Plateau {
        let center: CGPoint
        let rx: CGFloat
        let ry: CGFloat
        let height: CGFloat
    }
    struct Hill {
        let center: CGPoint
        let rx: CGFloat
        let ry: CGFloat
        let height: CGFloat
    }

    struct SkyIslandGroup {
        let islandID: Int
        let minX: CGFloat
        let maxX: CGFloat
        let minY: CGFloat
        let maxY: CGFloat
        let lobes: [SkyLobe]
        let causeways: [SkyCauseway]
    }

    let theme: MeadowMapTheme
    let waterfall: CGPoint?
    let plungePool: CGPoint?
    let riverPoints: [CGPoint]
    let lake: Lake?
    let bridges: [Bridge]
    let stairs: [Stair]
    let plateaus: [Plateau]
    let hills: [Hill]
    let skyLobes: [SkyLobe]
    let skyCauseways: [SkyCauseway]
    let skyGroups: [SkyIslandGroup]
    let skyDecorLobes: [SkyLobe]
    let skyNodeCenters: [CGPoint]
    let skyWaterfalls: [CGPoint]
    let seed: UInt64
    let mapHeight: CGFloat

    init(
        theme: MeadowMapTheme = .meadow,
        waterfall: CGPoint?,
        plungePool: CGPoint?,
        riverPoints: [CGPoint],
        lake: Lake?,
        bridges: [Bridge],
        stairs: [Stair],
        plateaus: [Plateau],
        hills: [Hill],
        skyLobes: [SkyLobe] = [],
        skyCauseways: [SkyCauseway] = [],
        skyNodeCenters: [CGPoint] = [],
        skyWaterfalls: [CGPoint] = [],
        seed: UInt64,
        mapHeight: CGFloat
    ) {
        self.theme = theme
        self.waterfall = waterfall
        self.plungePool = plungePool
        self.riverPoints = riverPoints
        self.lake = lake
        self.bridges = bridges
        self.stairs = stairs
        self.plateaus = plateaus
        self.hills = hills
        self.skyLobes = skyLobes
        self.skyCauseways = skyCauseways
        self.skyNodeCenters = skyNodeCenters
        self.skyWaterfalls = skyWaterfalls
        self.seed = seed
        self.mapHeight = mapHeight

        if theme == .skyIsland, !skyLobes.isEmpty {
            var lobesByID: [Int: [SkyLobe]] = [:]
            var decor: [SkyLobe] = []
            for l in skyLobes {
                if l.islandID < 0 { decor.append(l) }
                else { lobesByID[l.islandID, default: []].append(l) }
            }
            var cwsByID: [Int: [SkyCauseway]] = [:]
            for c in skyCauseways { cwsByID[c.islandID, default: []].append(c) }
            var groups: [SkyIslandGroup] = []
            groups.reserveCapacity(lobesByID.count)
            for (id, ls) in lobesByID.sorted(by: { $0.key < $1.key }) {
                let cs = cwsByID[id] ?? []
                var minX: CGFloat = .greatestFiniteMagnitude, maxX: CGFloat = -.greatestFiniteMagnitude
                var minY: CGFloat = .greatestFiniteMagnitude, maxY: CGFloat = -.greatestFiniteMagnitude
                for l in ls {
                    minX = min(minX, l.center.x - l.rx); maxX = max(maxX, l.center.x + l.rx)
                    minY = min(minY, l.center.y - l.ry); maxY = max(maxY, l.center.y + l.ry)
                }
                for c in cs {
                    minX = min(minX, min(c.a.x, c.b.x) - c.halfWidth); maxX = max(maxX, max(c.a.x, c.b.x) + c.halfWidth)
                    minY = min(minY, min(c.a.y, c.b.y) - c.halfWidth); maxY = max(maxY, max(c.a.y, c.b.y) + c.halfWidth)
                }
                groups.append(SkyIslandGroup(islandID: id, minX: minX, maxX: maxX, minY: minY, maxY: maxY, lobes: ls, causeways: cs))
            }
            self.skyGroups = groups
            self.skyDecorLobes = decor
        } else {
            self.skyGroups = []
            self.skyDecorLobes = []
        }
    }

    /// Polynomial smooth minimum for organic floating island lobe merging.
    @inline(__always)
    private static func smin(_ a: CGFloat, _ b: CGFloat, k: CGFloat = 28.0) -> CGFloat {
        let h = max(k - abs(a - b), 0.0) / k
        return min(a, b) - h * h * k * 0.25
    }

    /// Zero-allocation, bounding-box-accelerated signed distance in world pixels to the Sky Island archipelago:
    /// negative = solid island top, 0 = island cliff rim, positive = open sky chasm.
    func skyIslandSignedDist(at p: CGPoint) -> CGFloat {
        guard theme == .skyIsland, !skyGroups.isEmpty else { return -999 }
        let phase = Double(seed % 1024) * 0.61803398875
        let px = Double(p.x), py = Double(p.y)
        let warpX = CGFloat(11.0 * sin(py * 0.015 + phase) + 5.2 * cos(px * 0.024 - phase * 0.7) + 2.6 * sin((px + py) * 0.044))
        let warpY = CGFloat(9.0 * cos(px * 0.016 - phase * 0.8) + 4.4 * sin(py * 0.025 + phase * 1.1) + 2.2 * cos((px - py) * 0.042))
        let wx = p.x + warpX, wy = p.y + warpY

        var d1: CGFloat = 1e6
        var d2: CGFloat = 1e6

        for g in skyGroups {
            // Fast AABB lower-bound reject: if farther than d2 + 40, this island cannot affect d1 or d2!
            let bx = max(g.minX - wx, max(0, wx - g.maxX))
            let by = max(g.minY - wy, max(0, wy - g.maxY))
            if bx > 0 || by > 0 {
                let boxLB = hypot(bx, by)
                if boxLB > d2 + 36 && boxLB > 140 { continue }
            }
            var gDist: CGFloat = 1e6
            for lobe in g.lobes {
                let nx = (wx - lobe.center.x) / max(1, lobe.rx)
                let ny = (wy - lobe.center.y) / max(1, lobe.ry)
                let r = hypot(nx, ny)
                let avgR = (lobe.rx + lobe.ry) * 0.5
                let d = (r - 1.0) * avgR
                gDist = gDist > 1e5 ? d : Self.smin(gDist, d, k: 30.0)
            }
            for cw in g.causeways {
                let dx = cw.b.x - cw.a.x, dy = cw.b.y - cw.a.y
                let l2 = max(0.001, dx * dx + dy * dy)
                let t = max(0, min(1, ((wx - cw.a.x) * dx + (wy - cw.a.y) * dy) / l2))
                let d = hypot(wx - cw.a.x - t * dx, wy - cw.a.y - t * dy) - cw.halfWidth
                gDist = gDist > 1e5 ? d : Self.smin(gDist, d, k: 26.0)
            }
            if gDist < d1 {
                d2 = d1
                d1 = gDist
            } else if gDist < d2 {
                d2 = gDist
            }
        }

        // Voronoi chasm separator guarantees crisp ~56px open cloud sea between any two distinct floating islands,
        // while relaxing smoothly around landmark footprints so no building is ever clipped!
        var chasmHalf: CGFloat = 28.0
        if d2 < d1 + 120 {
            for n in skyNodeCenters {
                let nd = hypot(p.x - n.x, p.y - n.y)
                if nd < 68 {
                    let protect = max(0, min(1, (68 - nd) / 26.0))
                    chasmHalf = min(chasmHalf, 28.0 * (1.0 - protect * 0.72))
                }
            }
        }
        var mainDist: CGFloat
        if d2 < 1e5 {
            let bisectorCarve = chasmHalf - 0.5 * (d2 - d1)
            mainDist = max(d1, bisectorCarve)
        } else {
            mainDist = d1
        }

        for lobe in skyDecorLobes {
            let dx = wx - lobe.center.x, dy = wy - lobe.center.y
            if abs(dx) > lobe.rx + mainDist + 20 && mainDist < 120 { continue }
            if abs(dy) > lobe.ry + mainDist + 20 && mainDist < 120 { continue }
            let r = hypot(dx / max(1, lobe.rx), dy / max(1, lobe.ry))
            let d = (r - 1.0) * (lobe.rx + lobe.ry) * 0.5
            if d < mainDist { mainDist = d }
        }
        return mainDist
    }

    /// Continuous floating island top mask in [0, 1] (1 = solid island turf, 0 = open sky void).
    func skyIslandMask(at p: CGPoint) -> CGFloat {
        guard theme == .skyIsland else { return 1.0 }
        let d = skyIslandSignedDist(at: p)
        let t = max(0, min(1, (4.5 - d) / 9.0))
        return t * t * (3.0 - 2.0 * t)
    }

    /// True if `p` is over open sky chasm or within `margin` px of a floating island cliff rim.
    func isOverSkyVoid(_ p: CGPoint, margin: CGFloat = 18) -> Bool {
        guard theme == .skyIsland else { return false }
        return skyIslandSignedDist(at: p) > -margin
    }

    /// Smooth continuous rolling valley elevation in [0, 1] (ZERO sharp max() creases / black hairlines!):
    /// Used for silky broad sunlit-vs-shaded hillside undulation across the entire meadow.
    func elevation(at p: CGPoint) -> CGFloat {
        if theme == .skyIsland {
            let d = skyIslandSignedDist(at: p)
            if d > 8 { return 0.04 }
            let phase = Double(seed % 1024) * 0.61803398875
            let px = Double(p.x), py = Double(p.y)
            let swell = sin(px * 0.0055 + phase) * cos(py * 0.0058 - phase * 0.6) * 0.065
            let dome = max(0, min(1, (-d) / 88.0))
            let smoothDome = dome * dome * (3.0 - 2.0 * dome)
            return max(0.04, min(0.95, 0.34 + 0.34 * smoothDome + CGFloat(swell)))
        }
        let phase = Double(seed % 1024) * 0.61803398875
        let px = Double(p.x), py = Double(p.y)

        // 1. Broad silky rolling meadow swells (pure smooth C-infinity harmonics, no sharp abs() creases!)
        let swell1: Double = sin(px * 0.0042 + phase) * cos(py * 0.0046 - phase * 0.6)
        let swell2: Double = sin((px * 0.0068 + py * 0.0052) + phase * 1.35)
        let swell3: Double = cos((px * 0.0031 - py * 0.0059) + phase * 0.45)
        let baseDelta: Double = swell1 * 0.085 + swell2 * 0.048 + swell3 * 0.042
        var h: CGFloat = 0.36 + CGFloat(baseDelta)

        // 2. Wide, smooth additive Gaussian hills (never hard-creased!)
        for hill in hills {
            let nx = (p.x - hill.center.x) / max(1, hill.rx)
            let ny = (p.y - hill.center.y) / max(1, hill.ry)
            let r2 = nx * nx + ny * ny
            if r2 < 3.2 {
                h += hill.height * CGFloat(exp(-Double(r2) * 1.35))
            }
        }

        // 3. Gentle smooth elevation boost over highland plateaus (true vertical cliff wall comes from plateauMask!)
        let platMask = plateauMask(at: p)
        h += platMask * 0.14

        // 4. Smooth Northern Alpine Foothill rise
        let northLine = CGFloat(92 + 24 * sin(px * 0.0052 + phase) + 12 * cos(px * 0.012 - phase))
        if p.y < northLine + 90 {
            let t = max(0, min(1, (northLine + 90 - p.y) / 195.0))
            let smooth = t * t * (3.0 - 2.0 * t)
            h += 0.42 * smooth
        }

        // 5. Recessed river gorge & lake basin smoothly carved below meadow level
        let waterCarve = waterDepthFactor(at: p)
        if waterCarve > 0.001 {
            let carve = pow(waterCarve, 0.70)
            h = h * (1.0 - carve * 0.72) + 0.05 * carve
        }

        return max(0.02, min(1.0, h))
    }

    /// Crisp flat-fronted organic mesa plateau footprint in [0, 1]:
    /// Uses a superellipse (p=2.5) with gentle organic contour modulation so the south-facing cliff runs
    /// naturally east-west like classic HD-2D highlands (NOT a pinched smiley-face bowl!).
    func plateauMask(at p: CGPoint) -> CGFloat {
        guard !plateaus.isEmpty else { return 0 }
        let phase = Double(seed % 1024) * 0.61803398875
        let px = Double(p.x), py = Double(p.y)
        let warpX = CGFloat(14.0 * sin(py * 0.012 + phase) + 6.0 * cos(px * 0.020 - phase))
        let warpY = CGFloat(9.0 * cos(px * 0.013 - phase * 0.7) + 4.0 * sin(py * 0.018 + phase))

        var best: CGFloat = 0
        for plat in plateaus {
            let dx = (p.x + warpX) - plat.center.x
            let dy = (p.y + warpY) - plat.center.y
            let nx = abs(dx) / max(1, plat.rx)
            let ny = abs(dy) / max(1, plat.ry)
            let ang = atan2(Double(dy), Double(dx))
            let wob = CGFloat(1.0 + 0.07 * sin(ang * 2.0 + phase) + 0.04 * cos(ang * 3.0 - phase * 1.1))
            // Superellipse p=2.5 creates a crisp broad flat-topped mesa with natural rounded corners!
            let d = CGFloat(pow(pow(Double(nx), 2.5) + pow(Double(ny), 2.5), 1.0 / 2.5)) / wob
            if d < 1.14 {
                let t = max(0, min(1, (1.07 - d) / 0.16))
                let smooth = t * t * (3.0 - 2.0 * t)
                best = max(best, smooth)
            }
        }
        return best
    }

    /// True if `p` falls on or immediately adjacent to any exposed 36px south-facing vertical cliff wall,
    /// or on the hanging rocky underside / cliff rim of a Sky Island,
    /// so boulders, trees, shrubs, and fences NEVER float mid-cliff!
    func isOnCliffWall(_ p: CGPoint, margin: CGFloat = 14) -> Bool {
        if theme == .skyIsland {
            let dHere = skyIslandSignedDist(at: p)
            if dHere > -margin { return true }
            let dSouth = skyIslandSignedDist(at: CGPoint(x: p.x, y: p.y + margin))
            if dSouth > 0 { return true }
            return false
        }
        guard !plateaus.isEmpty else { return false }
        let pHere = plateauMask(at: p)
        let pNorth = plateauMask(at: CGPoint(x: p.x, y: p.y - 36 - margin * 0.5))
        let pSouth = plateauMask(at: CGPoint(x: p.x, y: p.y + margin))
        // Either sitting on the vertical cliff face itself (pNorth high, pHere low) OR straddling the grass lip
        if pNorth > 0.35 && pHere < 0.85 { return true }
        if pHere > 0.25 && pSouth < 0.75 && pNorth > 0.75 { return true }
        return false
    }

    /// Continuous smooth water depth factor in [0, 1] used by both heightfield carving, pier ray-marching & GPU water mask.
    func waterDepthFactor(at p: CGPoint) -> CGFloat {
        var best: CGFloat = 0
        if let plunge = plungePool {
            let nx = (p.x - plunge.x) / 60.0
            let ny = (p.y - plunge.y) / 42.0
            let ang = atan2(ny, nx)
            let wob = 1.0 + 0.08 * sin(ang * 3.0 + 0.5) + 0.05 * cos(ang * 5.0 - 0.3)
            let d = hypot(nx, ny) / wob
            if d < 1.0 { best = max(best, pow(1.0 - d, 0.62) * 0.96) }
        }
        if let lake {
            let d1: CGFloat = {
                let nx = (p.x - lake.center.x) / max(1, lake.rx)
                let ny = (p.y - lake.center.y) / max(1, lake.ry)
                let ang = atan2(ny, nx)
                let wob = 1.0 + 0.09 * sin(ang * 3.0 + 0.7) + 0.05 * cos(ang * 5.0 - 0.4)
                return hypot(nx, ny) / wob
            }()
            if d1 < 1.0 { best = max(best, pow(1.0 - d1, 0.58)) }
            let d2: CGFloat = {
                let nx = (p.x - lake.lobeCenter.x) / max(1, lake.lobeRx)
                let ny = (p.y - lake.lobeCenter.y) / max(1, lake.lobeRy)
                let ang = atan2(ny, nx)
                let wob = 1.0 + 0.08 * sin(ang * 4.0 - 0.6) + 0.04 * cos(ang * 6.0 + 0.2)
                return hypot(nx, ny) / wob
            }()
            if d2 < 1.0 { best = max(best, pow(1.0 - d2, 0.60) * 0.95) }
        }
        if riverPoints.count >= 2 {
            let count = riverPoints.count - 1
            for (segIdx, (a, b)) in zip(riverPoints, riverPoints.dropFirst()).enumerated() {
                let dx = b.x - a.x, dy = b.y - a.y
                let l2 = max(0.001, dx * dx + dy * dy)
                let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2))
                let u = (CGFloat(segIdx) + t) / CGFloat(count)
                let estuaryFlare = pow(max(0, (u - 0.80) / 0.20), 2.0) * 18.0
                var radius = 22 + 10 * u + sin(u * .pi * 4.0) * 3.0 + estuaryFlare
                // Keep channel neatly pinched to uniform 22px right under bridges so both abutments sit firmly on dry bank!
                for br in bridges {
                    let bd = hypot(p.x - br.center.x, p.y - br.center.y)
                    if bd < 52 {
                        let w = max(0, 1 - bd / 52)
                        radius = radius * (1 - w * 0.65) + 21.0 * (w * 0.65)
                    }
                }
                let dist = hypot(p.x - a.x - t * dx, p.y - a.y - t * dy)
                if dist < radius {
                    best = max(best, pow(1.0 - dist / radius, 0.66) * 0.88)
                }
            }
        }
        return best
    }

    func isNearBridge(_ p: CGPoint, padAlong: CGFloat = 14, padAcross: CGFloat = 20) -> Bool {
        bridges.contains { $0.contains(p, padAlong: padAlong, padAcross: padAcross) }
    }

    func isNearStair(_ p: CGPoint, radius: CGFloat = 34) -> Bool {
        stairs.contains { hypot($0.center.x - p.x, $0.center.y - p.y) < radius }
    }

    func isNearWater(_ p: CGPoint, margin: CGFloat = 18) -> Bool {
        if theme == .skyIsland {
            return isOverSkyVoid(p, margin: margin)
        }
        if let plunge = plungePool, hypot(p.x - plunge.x, p.y - plunge.y) < 48 + margin { return true }
        if let wf = waterfall, abs(p.x - wf.x) < 70 + margin && abs(p.y - wf.y) < 62 + margin { return true }
        if let lake {
            let d1 = hypot((p.x - lake.center.x) / max(1, lake.rx + margin), (p.y - lake.center.y) / max(1, lake.ry + margin))
            if d1 < 1.0 { return true }
            let d2 = hypot((p.x - lake.lobeCenter.x) / max(1, lake.lobeRx + margin), (p.y - lake.lobeCenter.y) / max(1, lake.lobeRy + margin))
            if d2 < 1.0 { return true }
        }
        if riverPoints.count >= 2 {
            let riverR: CGFloat = 25 + margin
            for (a, b) in zip(riverPoints, riverPoints.dropFirst()) {
                let dx = b.x - a.x, dy = b.y - a.y
                let l2 = max(0.001, dx * dx + dy * dy)
                let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2))
                if hypot(p.x - a.x - t * dx, p.y - a.y - t * dy) < riverR { return true }
            }
        }
        return false
    }
}

/// Synchronized GPU world masks:
/// - `roadMask` (full-res RGBA, opaque A=255):
///   - R: road coverage (cleanly cleared over open river water beneath bridges)
///   - G: 0..0.44 rural packed earth & wheel wear, 0.52..1.0 weathered cobblestone paving (nodes, bridges, stairs)
///   - B: connected mountain waterfall plunge -> winding river -> woodland lake water depth field
/// - `terrainField` (half-res RGBA, raw unpremultiplied):
///   - R: smooth continuous rolling elevation heightfield H(x,y) for silky hillshading
///   - G: water flow velocity X (0.5 + 0.5 * vx) inside water; OR 0.5 on dry land
///   - B: water flow velocity Y (0.5 + 0.5 * vy) inside water; OR 0.5 on dry land
///   - A: DUAL-USE CHANNEL! Inside water (roadMask.b > 0.02): water turbulence/foam energy;
///        On dry land: crisp elevated terrace plateau mask P(x,y) driving true 3/4 24px vertical cliff walls!
enum MeadowRoadMask {
    /// Half-resolution 16-bit-per-channel (`rgba16Unorm`) seamless water field:
    /// - R: smooth-union water depth in [0, 1] (ZERO segment kinks or pool/lake splicing seams)
    /// - G: continuous monotonic downstream arc-length S / 4096.0 (0.06px precision!)
    /// - B: continuous signed cross-channel coordinate (N + 256.0) / 512.0 (0.008px precision!)
    /// - A: flowStrength in [0, 1] (1.0 rushing waterfall/river -> 0.0 calm woodland lake)
    struct WaterFlowField {
        let width: Int
        let height: Int
        let data: Data
    }

    struct TerrainTextures {
        let roadMask: CGImage
        let terrainField: CGImage
        let waterFlowField: WaterFlowField?
    }

    /// Zero-preserving polynomial smooth-max: returns exact 0 on dry land while smoothly blending
    /// overlapping water basins (plunge pool <-> river <-> lake) with ZERO hard junction seams!
    @inline(__always)
    private static func smoothMax(_ a: Float, _ b: Float, k: Float = 0.22) -> Float {
        if a <= 0.0001 { return b }
        if b <= 0.0001 { return a }
        let h = max(k - abs(a - b), 0.0) / k
        let overlap = min(a, b)
        return max(a, b) + h * h * min(k * 0.25, overlap * 0.50)
    }

    /// Subdivides a coarse polyline into a silky C1-continuous Catmull-Rom spline (~6px spacing).
    private static func catmullRomSpline(_ pts: [CGPoint], subdivisions: Int = 5) -> [CGPoint] {
        guard pts.count >= 2 else { return pts }
        var out: [CGPoint] = []
        out.reserveCapacity((pts.count - 1) * subdivisions + 1)
        let n = pts.count
        for i in 0..<(n - 1) {
            let p0 = pts[max(0, i - 1)]
            let p1 = pts[i]
            let p2 = pts[i + 1]
            let p3 = pts[min(n - 1, i + 2)]
            for s in 0..<subdivisions {
                let t = CGFloat(s) / CGFloat(subdivisions)
                let t2 = t * t
                let t3 = t2 * t
                let x = 0.5 * ((2 * p1.x)
                    + (-p0.x + p2.x) * t
                    + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2
                    + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3)
                let y = 0.5 * ((2 * p1.y)
                    + (-p0.y + p2.y) * t
                    + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2
                    + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3)
                out.append(CGPoint(x: x, y: y))
            }
        }
        out.append(pts[n - 1])
        return out
    }

    private static func segmentIntersection(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint) -> CGPoint? {
        let r = CGPoint(x: b.x - a.x, y: b.y - a.y)
        let s = CGPoint(x: d.x - c.x, y: d.y - c.y)
        let denom = r.x * s.y - r.y * s.x
        guard abs(denom) > 1e-4 else { return nil }
        let u = ((c.x - a.x) * r.y - (c.y - a.y) * r.x) / denom
        let t = ((c.x - a.x) * s.y - (c.y - a.y) * s.x) / denom
        guard t >= -1e-4 && t <= 1.0 + 1e-4 && u >= -1e-4 && u <= 1.0 + 1e-4 else { return nil }
        let tc = max(0, min(1, t))
        return CGPoint(x: a.x + tc * r.x, y: a.y + tc * r.y)
    }

    /// A bridge across the river at `hit`, laid along the road (horizontal or vertical sprite, slightly tilted).
    private static func makeBridge(at hit: CGPoint, roadDir: CGVector, compact: Bool) -> MeadowWaterSystem.Bridge {
        var dx = roadDir.dx
        var dy = roadDir.dy
        let orientation: MeadowWaterSystem.Bridge.Orientation
        let skAngle: CGFloat
        let spriteW: CGFloat
        let halfSpan: CGFloat
        let halfWidth: CGFloat
        if abs(dx) >= abs(dy) * 0.92 {
            orientation = .horizontal
            if dx < 0 { dx = -dx; dy = -dy }
            skAngle = max(-0.46, min(0.46, atan2(-dy, dx)))
            spriteW = compact ? 76 : 90
            halfSpan = spriteW * 0.50; halfWidth = 22
        } else {
            orientation = .vertical
            if dy < 0 { dx = -dx; dy = -dy }
            let raw = atan2(-dy, dx)
            skAngle = max(-0.46, min(0.46, raw + .pi / 2))
            spriteW = compact ? 44 : 50
            halfSpan = spriteW * 0.94; halfWidth = 22
        }
        return MeadowWaterSystem.Bridge(
            center: hit, roadDir: CGVector(dx: dx, dy: dy), angle: skAngle, orientation: orientation,
            mirror: false, spriteWidth: spriteW, halfSpan: halfSpan, halfWidth: halfWidth
        )
    }

    /// A sky-bridge spanning an open cloud chasm between two floating islands, sized dynamically to anchor firmly on both rims.
    private static func makeSkyBridge(at hit: CGPoint, roadDir: CGVector, chasmLength: CGFloat) -> MeadowWaterSystem.Bridge {
        var dx = roadDir.dx
        var dy = roadDir.dy
        let orientation: MeadowWaterSystem.Bridge.Orientation
        let skAngle: CGFloat
        let spriteW: CGFloat
        let halfSpan: CGFloat
        let halfWidth: CGFloat
        if abs(dx) >= abs(dy) * 0.90 {
            orientation = .horizontal
            if dx < 0 { dx = -dx; dy = -dy }
            skAngle = max(-0.56, min(0.56, atan2(-dy, dx)))
            spriteW = max(86, min(146, chasmLength + 44))
            halfSpan = spriteW * 0.50; halfWidth = 23
        } else {
            orientation = .vertical
            if dy < 0 { dx = -dx; dy = -dy }
            let raw = atan2(-dy, dx)
            skAngle = max(-0.56, min(0.56, raw + .pi / 2))
            // Vertical SkyBridgeVert asset is tall (height ≈ 2.32 * width), so scale width to match vertical chasm span cleanly.
            spriteW = max(38, min(62, (chasmLength + 40) * 0.45))
            halfSpan = spriteW * 1.12; halfWidth = 22
        }
        return MeadowWaterSystem.Bridge(
            center: hit, roadDir: CGVector(dx: dx, dy: dy), angle: skAngle, orientation: orientation,
            mirror: false, spriteWidth: spriteW, halfSpan: halfSpan, halfWidth: halfWidth
        )
    }

    /// Deterministic floating-island archipelago planner for `.skyIsland`:
    /// - Partitions nodes into 2..7 distinct floating islands (Start & Boss anchor prominent islands)
    /// - Grounds intra-island roads on smooth organic land causeways
    /// - Separates distinct islands with clean open cloud-sea chasms (~56-100px)
    /// - Drops floating stepping-stone islets along extra-wide gaps and spans EVERY chasm with aligned sky-bridges!
    private static func planSkyArchipelago(
        network: TrailNetwork,
        nodePoints: [CGPoint],
        bossPoints: [CGPoint],
        startPoint: CGPoint?,
        mapHeight: CGFloat,
        seed: UInt64
    ) -> MeadowWaterSystem {
        let safeH = max(720, mapHeight)
        var rng = MeadowRandom(seed: seed ^ 0x534b5949534c414e)
        guard !nodePoints.isEmpty else {
            return MeadowWaterSystem(
                theme: .skyIsland, waterfall: nil, plungePool: nil, riverPoints: [], lake: nil,
                bridges: [], stairs: [], plateaus: [], hills: [],
                skyLobes: [MeadowWaterSystem.SkyLobe(center: CGPoint(x: 640, y: safeH * 0.5), rx: 320, ry: 220, islandID: 0)],
                seed: seed, mapHeight: safeH
            )
        }

        // 1. Choose K floating island clusters (2..7 depending on map size)
        let n = nodePoints.count
        let targetK: Int
        if n <= 3 { targetK = 1 }
        else if n <= 5 { targetK = 2 }
        else if n <= 9 { targetK = 3 }
        else if n <= 14 { targetK = 4 }
        else if n <= 20 { targetK = 5 }
        else if n <= 25 { targetK = 6 }
        else { targetK = 7 }

        var seeds: [CGPoint] = []
        if let sp = startPoint { seeds.append(sp) }
        for bp in bossPoints where seeds.count < targetK {
            if seeds.allSatisfy({ hypot($0.x - bp.x, $0.y - bp.y) > 170 }) {
                seeds.append(bp)
            }
        }
        if seeds.isEmpty { seeds.append(nodePoints[0]) }
        while seeds.count < targetK {
            var bestPt: CGPoint?
            var bestMinD: CGFloat = -1
            for pt in nodePoints {
                let md = seeds.map { hypot($0.x - pt.x, $0.y - pt.y) }.min() ?? 0
                if md > bestMinD {
                    bestMinD = md
                    bestPt = pt
                }
            }
            guard let pick = bestPt, bestMinD > 120 else { break }
            seeds.append(pick)
        }

        var assignments = [Int](repeating: 0, count: n)
        for iter in 0..<3 {
            for i in 0..<n {
                let p = nodePoints[i]
                var bestIdx = 0
                var bestD: CGFloat = .greatestFiniteMagnitude
                for (si, s) in seeds.enumerated() {
                    let d = hypot(p.x - s.x, p.y - s.y)
                    if d < bestD { bestD = d; bestIdx = si }
                }
                assignments[i] = bestIdx
            }
            if iter < 2 {
                for si in 0..<seeds.count {
                    // Keep Start & Boss seeds anchored so they always headline their own island
                    if si == 0 && startPoint != nil { continue }
                    let members = (0..<n).filter { assignments[$0] == si }
                    guard !members.isEmpty else { continue }
                    let cx = members.reduce(CGFloat(0)) { $0 + nodePoints[$1].x } / CGFloat(members.count)
                    let cy = members.reduce(CGFloat(0)) { $0 + nodePoints[$1].y } / CGFloat(members.count)
                    seeds[si] = CGPoint(x: cx, y: cy)
                }
            }
        }

        func islandOf(point p: CGPoint) -> Int {
            var bestIdx = 0
            var bestD: CGFloat = .greatestFiniteMagnitude
            for i in 0..<n {
                let d = hypot(nodePoints[i].x - p.x, nodePoints[i].y - p.y)
                if d < bestD { bestD = d; bestIdx = i }
            }
            return assignments[bestIdx]
        }

        // 2. Build organic floating island lobes around every node
        var lobes: [MeadowWaterSystem.SkyLobe] = []
        for i in 0..<n {
            let np = nodePoints[i]
            let isBoss = bossPoints.contains { hypot($0.x - np.x, $0.y - np.y) < 12 }
            let isStart = startPoint.map { hypot($0.x - np.x, $0.y - np.y) < 12 } ?? false
            let baseRx: CGFloat = isBoss ? 148 : (isStart ? 140 : 118)
            let baseRy: CGFloat = isBoss ? 108 : (isStart ? 102 : 88)
            let rx = baseRx + rng.value(-8, 12)
            let ry = baseRy + rng.value(-6, 10)
            lobes.append(.init(center: CGPoint(x: np.x, y: np.y - 12), rx: rx, ry: ry, islandID: assignments[i]))
        }

        // 3. Ground intra-island roads on lush island land necks; leave inter-island road middles open sky chasm!
        var causeways: [MeadowWaterSystem.SkyCauseway] = []
        for edge in network.edges where edge.trail.length >= 24 {
            let p0 = edge.trail.point(at: 0)
            let p1 = edge.trail.point(at: edge.trail.length)
            let id0 = islandOf(point: p0)
            let id1 = islandOf(point: p1)
            if id0 == id1 {
                var d: CGFloat = 0
                let step: CGFloat = 38
                while d < edge.trail.length {
                    let nextD = min(edge.trail.length, d + step)
                    causeways.append(.init(
                        a: edge.trail.point(at: d),
                        b: edge.trail.point(at: nextD),
                        halfWidth: 46,
                        islandID: id0
                    ))
                    d = nextD
                }
            }
        }

        // 4. Insert charming floating stepping-stone islets along extra-wide inter-island chasms (>118px)
        var nextSteppingID = seeds.count + 10
        var prelim = MeadowWaterSystem(
            theme: .skyIsland, waterfall: nil, plungePool: nil, riverPoints: [], lake: nil,
            bridges: [], stairs: [], plateaus: [], hills: [],
            skyLobes: lobes, skyCauseways: causeways, skyNodeCenters: nodePoints,
            seed: seed, mapHeight: safeH
        )
        for edge in network.edges where edge.trail.length >= 56 {
            var gapStart: CGFloat? = nil
            var d: CGFloat = 8
            while d <= edge.trail.length - 8 {
                let inVoid = prelim.skyIslandSignedDist(at: edge.trail.point(at: d)) > 0
                if inVoid && gapStart == nil {
                    gapStart = d
                } else if !inVoid, let gs = gapStart {
                    let gapLen = d - gs
                    if gapLen > 122 {
                        let count = gapLen > 235 ? 2 : 1
                        for k in 1...count {
                            let frac = CGFloat(k) / CGFloat(count + 1)
                            let midPt = edge.trail.point(at: gs + gapLen * frac)
                            // Only drop stepping islet if well clear of existing nodes
                            if nodePoints.allSatisfy({ hypot($0.x - midPt.x, $0.y - midPt.y) > 95 }) {
                                lobes.append(.init(center: midPt, rx: 44, ry: 33, islandID: nextSteppingID))
                                nextSteppingID += 1
                            }
                        }
                    }
                    gapStart = nil
                }
                d += 6
            }
        }

        // 5. Place an aligned ancient sky-bridge over EVERY remaining sky chasm crossed by a road!
        prelim = MeadowWaterSystem(
            theme: .skyIsland, waterfall: nil, plungePool: nil, riverPoints: [], lake: nil,
            bridges: [], stairs: [], plateaus: [], hills: [],
            skyLobes: lobes, skyCauseways: causeways, skyNodeCenters: nodePoints,
            seed: seed, mapHeight: safeH
        )
        var bridges: [MeadowWaterSystem.Bridge] = []
        for edge in network.edges where edge.trail.length >= 40 {
            var gapStart: CGFloat? = nil
            var d: CGFloat = 4
            while d <= edge.trail.length - 4 {
                let inVoid = prelim.skyIslandSignedDist(at: edge.trail.point(at: d)) > -2.0
                if inVoid && gapStart == nil {
                    gapStart = d
                } else if (!inVoid || d >= edge.trail.length - 8), let gs = gapStart {
                    let gapEnd = inVoid ? d : (d - 4)
                    let gapLen = gapEnd - gs
                    if gapLen >= 14 {
                        let midD = (gs + gapEnd) * 0.5
                        let hit = edge.trail.point(at: midD)
                        if bridges.allSatisfy({ hypot($0.center.x - hit.x, $0.center.y - hit.y) > 34 }) {
                            let pB = edge.trail.point(at: max(0, midD - 24))
                            let pF = edge.trail.point(at: min(edge.trail.length, midD + 24))
                            let rdx = pF.x - pB.x, rdy = pF.y - pB.y
                            let rlen = max(0.001, hypot(rdx, rdy))
                            let rDir = CGVector(dx: rdx / rlen, dy: rdy / rlen)
                            bridges.append(makeSkyBridge(at: hit, roadDir: rDir, chasmLength: gapLen))
                        }
                    }
                    gapStart = nil
                }
                d += 4
            }
        }

        // 6. Scatter 5..8 small uninhabited floating scenic rock islets in open sky margins for Ghibli depth!
        let decorTarget = min(9, max(5, Int(safeH / 160)))
        var decorCount = 0
        for _ in 0..<(decorTarget * 18) where decorCount < decorTarget {
            let cx = rng.value(40, 1240)
            let cy = rng.value(40, safeH - 40)
            let pt = CGPoint(x: cx, y: cy)
            guard prelim.skyIslandSignedDist(at: pt) > 96 else { continue }
            guard network.project(pt).error > 88 else { continue }
            guard lobes.allSatisfy({ hypot($0.center.x - cx, $0.center.y - cy) > max($0.rx, $0.ry) + 84 }) else { continue }
            let rx = rng.value(34, 58)
            let ry = rx * rng.value(0.66, 0.78)
            lobes.append(.init(center: pt, rx: rx, ry: ry, islandID: -(decorCount + 1)))
            decorCount += 1
        }

        // 7. Pick 1..3 scenic south-facing cliff-rim points for cascading cloud-sea waterfalls (Phase 5!)
        var skyWaterfalls: [CGPoint] = []
        let finalPrelim = MeadowWaterSystem(
            theme: .skyIsland, waterfall: nil, plungePool: nil, riverPoints: [], lake: nil,
            bridges: bridges, stairs: [], plateaus: [], hills: [],
            skyLobes: lobes, skyCauseways: causeways, skyNodeCenters: nodePoints,
            seed: seed, mapHeight: safeH
        )
        let wfTarget = min(3, max(1, seeds.count / 2))
        for lobe in lobes where lobe.islandID >= 0 && skyWaterfalls.count < wfTarget {
            let cand = CGPoint(x: lobe.center.x + rng.value(-28, 28), y: lobe.center.y + lobe.ry - 4)
            // Walk south until right at the island rim (signedDist ≈ 0)
            var rimY = cand.y
            for step in 0..<18 {
                let probe = CGPoint(x: cand.x, y: cand.y + CGFloat(step) * 4)
                if finalPrelim.skyIslandSignedDist(at: probe) >= -2 {
                    rimY = probe.y
                    break
                }
            }
            let wfPt = CGPoint(x: cand.x, y: rimY)
            // Verify clear open sky for 64px south of the waterfall rim and away from bridges/roads!
            let southCheck = CGPoint(x: wfPt.x, y: wfPt.y + 54)
            guard finalPrelim.skyIslandSignedDist(at: southCheck) > 22,
                  network.project(wfPt).error > 42,
                  !finalPrelim.isNearBridge(wfPt, padAlong: 30, padAcross: 36),
                  skyWaterfalls.allSatisfy({ hypot($0.x - wfPt.x, $0.y - wfPt.y) > 260 }) else { continue }
            skyWaterfalls.append(wfPt)
        }

        return MeadowWaterSystem(
            theme: .skyIsland, waterfall: nil, plungePool: nil, riverPoints: [], lake: nil,
            bridges: bridges, stairs: [], plateaus: [], hills: [],
            skyLobes: lobes, skyCauseways: causeways, skyNodeCenters: nodePoints,
            skyWaterfalls: skyWaterfalls, seed: seed, mapHeight: safeH
        )
    }

    static func planWaterSystem(
        network: TrailNetwork,
        nodePoints: [CGPoint],
        bossPoints: [CGPoint] = [],
        startPoint: CGPoint? = nil,
        mapHeight: CGFloat,
        seed: UInt64,
        theme: MeadowMapTheme = .meadow
    ) -> MeadowWaterSystem {
        if theme == .skyIsland {
            return planSkyArchipelago(
                network: network, nodePoints: nodePoints, bossPoints: bossPoints,
                startPoint: startPoint, mapHeight: mapHeight, seed: seed
            )
        }
        let safeH = max(720, mapHeight)
        var rng = MeadowRandom(seed: seed ^ 0x5741544552504c41)

        // 1. Find the largest scenic off-road clearing for a generous organic mountain lake
        var bestLakeCenter: CGPoint?
        var bestLakeClear: CGFloat = 0
        let stepX: CGFloat = 46, stepY: CGFloat = 42
        var y: CGFloat = max(210, safeH * 0.30)
        while y <= safeH - 65 {
            var x: CGFloat = 150
            while x <= 1130 {
                let p = CGPoint(x: x, y: y)
                let minNode = nodePoints.map { hypot($0.x - p.x, ($0.y - 14) - p.y) }.min() ?? 500
                let minRoad = network.project(p).error
                let clear = min(minNode - 58, minRoad * 1.48)
                let flankBonus: CGFloat = (y > safeH * 0.48 ? 14 : 0) + (abs(x - 640) > 180 ? 10 : 0)
                let score = clear + flankBonus
                if clear > 74 && score > bestLakeClear {
                    bestLakeClear = score
                    bestLakeCenter = p
                }
                x += stepX
            }
            y += stepY
        }

        let lake: MeadowWaterSystem.Lake?
        if let lc = bestLakeCenter {
            let minNode = nodePoints.map { hypot($0.x - lc.x, ($0.y - 14) - lc.y) }.min() ?? 260
            let minRoad = network.project(lc).error
            let usable = min(minNode - 62, minRoad * 1.30)
            let rx = max(82, min(148, usable * 0.94))
            let ry = rx * 0.66
            let leftClear = nodePoints.map { hypot($0.x - (lc.x - rx * 0.45), $0.y - lc.y) }.min() ?? 200
            let rightClear = nodePoints.map { hypot($0.x - (lc.x + rx * 0.45), $0.y - lc.y) }.min() ?? 200
            let lobeDir: CGFloat = rightClear >= leftClear ? 1 : -1
            let lobeCenter = CGPoint(x: lc.x + lobeDir * rx * 0.40, y: lc.y + ry * 0.14)
            lake = MeadowWaterSystem.Lake(
                center: lc, rx: rx, ry: ry,
                lobeCenter: lobeCenter, lobeRx: rx * 0.66, lobeRy: ry * 0.62
            )
        } else {
            lake = nil
        }

        // 2. Choose northern mountain gorge waterfall source upstream from the lake
        let targetFlowX = lake.map { $0.center.x > 640 ? max(180, $0.center.x - 260) : min(1100, $0.center.x + 260) } ?? 420
        var bestWF: CGPoint?
        var bestWFScore: CGFloat = -1e9
        for candX in stride(from: CGFloat(150), through: CGFloat(1130), by: 40) {
            for candY in [CGFloat(16), CGFloat(44), CGFloat(74)] {
                let p = CGPoint(x: candX, y: candY)
                let minNode = nodePoints.map { hypot($0.x - p.x, ($0.y - 20) - p.y) }.min() ?? 500
                let minRoad = network.project(p).error
                guard minNode > 112 && minRoad > 58 else { continue }
                let alignScore = -abs(candX - targetFlowX) * 0.34 - candY * 0.48
                let score = min(minNode, 240) + alignScore
                if score > bestWFScore {
                    bestWFScore = score
                    bestWF = p
                }
            }
        }
        let plungePool = bestWF.map { CGPoint(x: $0.x, y: $0.y + 42) }

        // 3. Trace smooth winding mountain river from waterfall plunge pool down to woodland lake,
        //    deflecting cleanly away from ALL buildings AND sharp road junctions!
        var river: [CGPoint] = []
        if let start = plungePool, let end = lake?.center {
            let distTotal = hypot(end.x - start.x, end.y - start.y)
            let steps = max(32, min(72, Int(distTotal / 30.0)))
            let waves = max(2.0, min(4.5, distTotal / 360.0))
            let swayDir: CGFloat = (seed & 1) == 0 ? 1 : -1
            for i in 0...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let bx = start.x + (end.x - start.x) * t
                let by = start.y + (end.y - start.y) * t
                let perpX = -(end.y - start.y)
                let perpY = (end.x - start.x)
                let plen = max(1, hypot(perpX, perpY))
                let sway = sin(t * .pi * waves) * 62 * swayDir * sin(t * .pi)
                river.append(CGPoint(x: bx + perpX / plen * sway, y: by + perpY / plen * sway))
            }
            // Where two roads run close together (out of a junction, before they part), a river crossing there would put
            // one bridge's far end on the other bridge: keep the river clear of that stretch as well.
            var sharedTrack: [CGPoint] = []
            for (ei, edge) in network.edges.enumerated() {
                var dAt: CGFloat = 0
                while dAt <= edge.trail.length {
                    let sp = edge.trail.point(at: dAt)
                    dAt += 10
                    guard nodePoints.allSatisfy({ hypot($0.x - sp.x, $0.y - sp.y) > 36 }),
                          sharedTrack.allSatisfy({ hypot($0.x - sp.x, $0.y - sp.y) > 14 }) else { continue }
                    // Another road within 30: the two run together or are about to part.
                    let alongOther = network.edges.enumerated().contains { oi, other in
                        guard oi != ei else { return false }
                        let q = other.trail.point(at: other.trail.distance(nearestTo: sp))
                        return hypot(q.x - sp.x, q.y - sp.y) < 30
                    }
                    if alongOther { sharedTrack.append(sp) }
                }
            }
            for _ in 0..<28 {
                for i in 1..<(river.count - 1) {
                    var p = river[i]
                    for t in sharedTrack {
                        let dx = p.x - t.x, dy = p.y - t.y
                        let d = hypot(dx, dy)
                        // Gentler than the clearance around places, which must win when the two disagree.
                        let minClear: CGFloat = 96
                        if d < minClear && d > 0.1 {
                            let push = (minClear - d) * 0.40
                            p.x += dx / d * push
                            p.y += dy / d * push
                        }
                    }
                    for n in nodePoints {
                        // Push river at least 124px away from every node/building apron so bridges NEVER crowd a building or road junction!
                        let bCenter = CGPoint(x: n.x, y: n.y - 12)
                        let dx = p.x - bCenter.x, dy = p.y - bCenter.y
                        let d = hypot(dx, dy)
                        let minClear: CGFloat = 124
                        if d < minClear && d > 0.1 {
                            let push = (minClear - d) * 0.48
                            p.x += dx / d * push
                            p.y += dy / d * push
                        }
                    }
                    let prev = river[i - 1], next = river[i + 1]
                    p.x = p.x * 0.62 + (prev.x + next.x) * 0.19
                    p.y = p.y * 0.62 + (prev.y + next.y) * 0.19
                    p.x = max(72, min(1208, p.x))
                    p.y = max(36, min(safeH - 42, p.y))
                    river[i] = p
                }
            }
        }

        // 4. IRONCLAD ZERO-MISSING-BRIDGE PLANNER:
        //    - GUARANTEES every single road-river crossing gets a clean perpendicular bridge (NEVER drops a crossing!)
        //    - When a crossing sits close to a building apron (like a squeezed valley gap), gently slides the
        //      local river crossing 16..34px along the road away from the building toward the open road span
        //      and uses a compact bridge width so neither abutment touches the building!
        var bridges: [MeadowWaterSystem.Bridge] = []
        if river.count >= 6 {
            struct RawCrossing {
                let hit: CGPoint
                let roadDir: CGVector
                let riverSegIdx: Int
                let minNodeDist: CGFloat
            }
            var candidates: [RawCrossing] = []
            for edge in network.edges {
                guard edge.trail.length >= 44 else { continue }
                // 1) Exact segment-segment intersection scan (allows exact vertex hits via inclusive [0,1] bounds!)
                var edgeCrossings: [(hit: CGPoint, segIdx: Int, dAt: CGFloat)] = []
                for (ra, rb) in zip(edge.trail.points, edge.trail.points.dropFirst()) {
                    for segIdx in 1..<(river.count - 2) {
                        guard let hit = segmentIntersection(ra, rb, river[segIdx], river[segIdx + 1]) else { continue }
                        let dAt = edge.trail.distance(nearestTo: hit)
                        if edgeCrossings.allSatisfy({ abs($0.dAt - dAt) > 72 }) {
                            edgeCrossings.append((hit, segIdx, dAt))
                        }
                    }
                }
                // 2) Dense proximity safety net along the road polyline so tangent/vertex crossings can NEVER be missed!
                var sampleD: CGFloat = 10
                while sampleD <= edge.trail.length - 10 {
                    let sp = edge.trail.point(at: sampleD)
                    var bestDist: CGFloat = 10.0
                    var bestSeg = -1
                    for segIdx in 1..<(river.count - 2) {
                        let a = river[segIdx], b = river[segIdx + 1]
                        let dx = b.x - a.x, dy = b.y - a.y
                        let l2 = max(0.001, dx * dx + dy * dy)
                        let t = max(0, min(1, ((sp.x - a.x) * dx + (sp.y - a.y) * dy) / l2))
                        let dist = hypot(sp.x - a.x - t * dx, sp.y - a.y - t * dy)
                        if dist < bestDist {
                            bestDist = dist
                            bestSeg = segIdx
                        }
                    }
                    if bestSeg >= 0 && edgeCrossings.allSatisfy({ abs($0.dAt - sampleD) > 72 }) {
                        edgeCrossings.append((sp, bestSeg, sampleD))
                    }
                    sampleD += 6
                }
                for raw in edgeCrossings {
                    // Search nearby along this road edge (±36px) to maximize distance from buildings AND road straightness
                    let minD = min(edge.trail.length * 0.5, 36)
                    let maxD = max(edge.trail.length * 0.5, edge.trail.length - 36)
                    var bestD = max(minD, min(maxD, raw.dAt))
                    var bestScore: CGFloat = -1e9
                    for delta in stride(from: CGFloat(-34), through: CGFloat(34), by: 6) {
                        let candD = max(minD, min(maxD, raw.dAt + delta))
                        let pt = edge.trail.point(at: candD)
                        let pB = edge.trail.point(at: max(0, candD - 24))
                        let pF = edge.trail.point(at: min(edge.trail.length, candD + 24))
                        let inDx = pt.x - pB.x, inDy = pt.y - pB.y
                        let outDx = pF.x - pt.x, outDy = pF.y - pt.y
                        let straight = (inDx * outDx + inDy * outDy) / max(0.001, hypot(inDx, inDy) * hypot(outDx, outDy))
                        let minBldg = nodePoints.map { hypot($0.x - pt.x, ($0.y - 16) - pt.y) }.min() ?? 300
                        // Strongly prefer shifting away from cramped buildings while staying close to the river's natural path
                        let score = min(minBldg, 105) * 1.6 + straight * 45.0 - abs(delta) * 0.75
                        if score > bestScore {
                            bestScore = score
                            bestD = candD
                        }
                    }
                    let placed = edge.trail.point(at: bestD)
                    // Only the same spot counts as a duplicate (two roads sharing their first stretch out of a junction);
                    // a second road crossing the river nearby still needs its own bridge.
                    guard candidates.allSatisfy({ hypot($0.hit.x - placed.x, $0.hit.y - placed.y) > 28 }) else { continue }
                    let pBack = edge.trail.point(at: max(0, bestD - 22))
                    let pFwd  = edge.trail.point(at: min(edge.trail.length, bestD + 22))
                    let rdx = pFwd.x - pBack.x, rdy = pFwd.y - pBack.y
                    let rlen = max(0.001, hypot(rdx, rdy))
                    let rDir = CGVector(dx: rdx / rlen, dy: rdy / rlen)
                    let minNodeDist = nodePoints.map { hypot($0.x - placed.x, ($0.y - 16) - placed.y) }.min() ?? 300
                    candidates.append(RawCrossing(hit: placed, roadDir: rDir, riverSegIdx: raw.segIdx, minNodeDist: minNodeDist))
                }
            }

            // Bridge EVERY single crossing (no cap dropping bridges!) and steer river perpendicular across ±54px!
            for cand in candidates {
                let i = cand.riverSegIdx
                let curDirX = river[min(river.count - 1, i + 2)].x - river[max(0, i - 1)].x
                let curDirY = river[min(river.count - 1, i + 2)].y - river[max(0, i - 1)].y
                var px = -cand.roadDir.dy
                var py = cand.roadDir.dx
                if px * curDirX + py * curDirY < 0 { px = -px; py = -py }

                let offsets: [(Int, CGFloat, CGFloat)] = [
                    (i - 1, -54, 0.86),
                    (i,     -21, 1.00),
                    (i + 1, +21, 1.00),
                    (i + 2, +54, 0.86)
                ]
                for (idx, off, w) in offsets where idx > 0 && idx < river.count - 1 {
                    let target = CGPoint(x: cand.hit.x + px * off, y: cand.hit.y + py * off)
                    river[idx] = CGPoint(
                        x: river[idx].x * (1 - w) + target.x * w,
                        y: river[idx].y * (1 - w) + target.y * w
                    )
                }

                bridges.append(makeBridge(at: cand.hit, roadDir: cand.roadDir, compact: cand.minNodeDist < 84))
            }

            // Bending the river under one bridge can move where it meets another road, and the river is drawn as a
            // smooth spline: check the final drawn river against every road and bridge any crossing still left open.
            let drawn = catmullRomSpline(river, subdivisions: 5)
            for edge in network.edges where edge.trail.length >= 44 {
                for (ra, rb) in zip(edge.trail.points, edge.trail.points.dropFirst()) {
                    for (ca, cb) in zip(drawn, drawn.dropFirst()) {
                        guard let hit = segmentIntersection(ra, rb, ca, cb) else { continue }
                        guard !bridges.contains(where: { $0.contains(hit, padAlong: 8, padAcross: 6) }),
                              bridges.allSatisfy({ hypot($0.center.x - hit.x, $0.center.y - hit.y) > 30 }) else { continue }
                        let dAt = edge.trail.distance(nearestTo: hit)
                        let pB = edge.trail.point(at: max(0, dAt - 22)), pF = edge.trail.point(at: min(edge.trail.length, dAt + 22))
                        let len = max(0.001, hypot(pF.x - pB.x, pF.y - pB.y))
                        let dir = CGVector(dx: (pF.x - pB.x) / len, dy: (pF.y - pB.y) / len)
                        let nodeDist = nodePoints.map { hypot($0.x - hit.x, ($0.y - 16) - hit.y) }.min() ?? 300
                        let crowded = bridges.contains { hypot($0.center.x - hit.x, $0.center.y - hit.y) < 96 }
                        bridges.append(makeBridge(at: hit, roadDir: dir, compact: nodeDist < 84 || crowded))
                    }
                }
            }

            // Two roads leaving one place can cross the river close together: give both bridges the compact size and
            // slide each along its own road away from the other (at most 16, so the deck still spans the narrowed river).
            for _ in 0..<2 {
                for i in bridges.indices {
                    for j in bridges.indices where j > i {
                        let a = bridges[i], b = bridges[j]
                        let gap = hypot(a.center.x - b.center.x, a.center.y - b.center.y)
                        guard gap < 88 else { continue }
                        func slid(_ me: MeadowWaterSystem.Bridge, from other: CGPoint) -> MeadowWaterSystem.Bridge {
                            let side: CGFloat = ((me.center.x - other.x) * me.roadDir.dx + (me.center.y - other.y) * me.roadDir.dy) >= 0 ? 1 : -1
                            let step = min(8, max(0, (88 - gap) * 0.5))
                            return makeBridge(at: CGPoint(x: me.center.x + me.roadDir.dx * step * side, y: me.center.y + me.roadDir.dy * step * side),
                                              roadDir: me.roadDir, compact: true)
                        }
                        bridges[i] = slid(a, from: b.center)
                        bridges[j] = slid(b, from: a.center)
                    }
                }
            }
            // A bridge end next to a place lands on the building: compact size, slid along the road away from it.
            for i in bridges.indices {
                let b = bridges[i]
                let ends = [CGPoint(x: b.center.x - b.roadDir.dx * b.halfSpan, y: b.center.y - b.roadDir.dy * b.halfSpan),
                            CGPoint(x: b.center.x + b.roadDir.dx * b.halfSpan, y: b.center.y + b.roadDir.dy * b.halfSpan)]
                guard let (end, place) = ends.flatMap({ e in nodePoints.map { (e, $0) } })
                    .min(by: { hypot($0.0.x - $0.1.x, $0.0.y - $0.1.y) < hypot($1.0.x - $1.1.x, $1.0.y - $1.1.y) }),
                      hypot(end.x - place.x, end.y - place.y) < 34 else { continue }
                let side: CGFloat = ((b.center.x - place.x) * b.roadDir.dx + (b.center.y - place.y) * b.roadDir.dy) >= 0 ? 1 : -1
                bridges[i] = makeBridge(at: CGPoint(x: b.center.x + b.roadDir.dx * 12 * side, y: b.center.y + b.roadDir.dy * 12 * side),
                                        roadDir: b.roadDir, compact: true)
            }
        }

        // 5. Design organic elevated highland mesa plateaus (rendered with hand-painted 32-bit MapCliffWallTile!)
        //    Stairs are intentionally removed: wherever a road crosses a plateau edge, `makeTerrainTextures` carves
        //    a wide, organically tapered mossy-cheek earthen & cobblestone hillside ramp into `terrainField.a`!
        var plateaus: [MeadowWaterSystem.Plateau] = []
        let tempWater = MeadowWaterSystem(
            waterfall: bestWF, plungePool: plungePool, riverPoints: river, lake: lake,
            bridges: bridges, stairs: [], plateaus: [], hills: [], seed: seed, mapHeight: safeH
        )

        func isCleanPlateau(_ cand: MeadowWaterSystem.Plateau) -> Bool {
            let checkRadius = max(cand.rx, cand.ry) + 34
            guard !tempWater.isNearWater(cand.center, margin: checkRadius * 0.76) else { return false }
            guard plateaus.allSatisfy({ hypot($0.center.x - cand.center.x, $0.center.y - cand.center.y) > ($0.rx + cand.rx) * 1.18 }) else { return false }
            let testSys = MeadowWaterSystem(
                waterfall: bestWF, plungePool: plungePool, riverPoints: river, lake: lake,
                bridges: bridges, stairs: [], plateaus: [cand], hills: [], seed: seed, mapHeight: safeH
            )
            // Keep ALL building aprons, bodies, and upper roofs completely off the 36px cliff face
            for n in nodePoints {
                for probe in [n, CGPoint(x: n.x, y: n.y - 34), CGPoint(x: n.x, y: n.y - 68)] {
                    if testSys.isOnCliffWall(probe, margin: 18) { return false }
                }
            }
            // Keep bridges cleanly away from cliff drops
            for br in bridges {
                if testSys.isOnCliffWall(br.center, margin: 42) { return false }
            }
            return true
        }

        func tryAddPlateau(center: CGPoint, rx: CGFloat, ry: CGFloat, height: CGFloat) {
            let shifts: [(CGFloat, CGFloat, CGFloat)] = [
                (0, 0, 1.0), (0, -18, 0.92), (0, 16, 0.92),
                (-28, 0, 0.92), (28, 0, 0.92),
                (0, -14, 0.80), (-22, -14, 0.82), (22, -14, 0.82)
            ]
            for (dx, dy, sc) in shifts {
                let cand = MeadowWaterSystem.Plateau(
                    center: CGPoint(x: center.x + dx, y: center.y + dy),
                    rx: rx * sc, ry: ry * sc, height: height
                )
                if isCleanPlateau(cand) {
                    plateaus.append(cand)
                    return
                }
            }
        }

        for bp in bossPoints {
            tryAddPlateau(center: CGPoint(x: bp.x, y: bp.y - 18), rx: 142, ry: 88, height: 0.24)
        }
        for np in nodePoints {
            if let sp = startPoint, hypot(np.x - sp.x, np.y - sp.y) < 130 { continue }
            if bossPoints.contains(where: { hypot($0.x - np.x, $0.y - np.y) < 160 }) { continue }
            if np.y > 180 && np.y < safeH - 180 && plateaus.count < bossPoints.count + 2 {
                tryAddPlateau(center: CGPoint(x: np.x, y: np.y - 16), rx: 132, ry: 82, height: 0.20)
            }
        }

        // Wide, silky rolling hills across the meadow (large radii 150-240px for smooth painterly undulation, ZERO black lines!)
        var hills: [MeadowWaterSystem.Hill] = []
        let hillTarget = min(14, max(8, Int(safeH / 160)))
        for _ in 0..<80 where hills.count < hillTarget {
            let hx = rng.value(40, 1240)
            let hy = rng.value(140, safeH - 50)
            if let lc = lake?.center, hypot(lc.x - hx, lc.y - hy) < 165 { continue }
            if hills.contains(where: { hypot($0.center.x - hx, $0.center.y - hy) < 195 }) { continue }
            let rx = rng.value(145, 230)
            let ry = rx * rng.value(0.68, 0.88)
            hills.append(.init(center: CGPoint(x: hx, y: hy), rx: rx, ry: ry, height: rng.value(0.08, 0.14)))
        }

        return MeadowWaterSystem(
            waterfall: bestWF, plungePool: plungePool, riverPoints: river, lake: lake,
            bridges: bridges, stairs: [], plateaus: plateaus, hills: hills, seed: seed, mapHeight: safeH
        )
    }

    static func make(network: TrailNetwork, bounds: CGRect, progress: ((Double) -> Void)? = nil) -> CGImage {
        makeTerrainTextures(network: network, bounds: bounds, water: nil, cobbleCenters: [], progress: progress).roadMask
    }

    static func makeWithWater(
        network: TrailNetwork,
        bounds: CGRect,
        water: MeadowWaterSystem?,
        cobbleCenters: [(point: CGPoint, radius: CGFloat)],
        progress: ((Double) -> Void)? = nil
    ) -> CGImage {
        makeTerrainTextures(network: network, bounds: bounds, water: water, cobbleCenters: cobbleCenters, progress: progress).roadMask
    }

    static func makeTerrainTextures(
        network: TrailNetwork,
        bounds: CGRect,
        water: MeadowWaterSystem?,
        cobbleCenters: [(point: CGPoint, radius: CGFloat)],
        progress: ((Double) -> Void)? = nil
    ) -> TerrainTextures {
        let width = Int(bounds.width), height = Int(bounds.height)
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let segments = network.edges.reduce(0) { $0 + max(0, $1.trail.points.count - 1) }
        var completed = 0

        var allCobbles = cobbleCenters
        if let water {
            for b in water.bridges {
                let offset = max(32, b.halfSpan - 6)
                allCobbles.append((CGPoint(x: b.center.x - b.roadDir.dx * offset, y: b.center.y - b.roadDir.dy * offset), 40))
                allCobbles.append((CGPoint(x: b.center.x + b.roadDir.dx * offset, y: b.center.y + b.roadDir.dy * offset), 40))
            }
            // Add subtle weathered cobblestone paving smoothly across every road-plateau hillside pass!
            if !water.plateaus.isEmpty {
                for edge in network.edges {
                    var d: CGFloat = 12
                    var lastP = water.plateauMask(at: edge.trail.point(at: 0))
                    while d <= edge.trail.length {
                        let pt = edge.trail.point(at: d)
                        let curP = water.plateauMask(at: pt)
                        if (lastP < 0.5 && curP >= 0.5) || (lastP >= 0.5 && curP < 0.5) {
                            allCobbles.append((CGPoint(x: pt.x, y: pt.y + 12), 64))
                        }
                        lastP = curP
                        d += 10
                    }
                }
            }
        }

        // Track half-res road distance field so plateau cliffs smoothly taper into natural hillside ramps at road openings!
        let fw = max(1, width / 2), fh = max(1, height / 2)
        var roadDistField = [Float](repeating: 999.0, count: fw * fh)

        // 1. Rasterize road coverage (R) + rural wear / cobblestone paving (G) + half-res roadDistField
        for edge in network.edges {
            let radius = edge.width * 0.5 + 10
            let rampScanRadius: CGFloat = 72
            for (a, b) in zip(edge.trail.points, edge.trail.points.dropFirst()) {
                defer { completed += 1; progress?(Double(completed) / Double(max(1, segments)) * 0.52) }
                let dx = b.x - a.x, dy = b.y - a.y
                let length2 = dx * dx + dy * dy
                guard length2 > 0.001 else { continue }
                // Update half-res road distance field for organic tapered cliff-opening ramps!
                let fMinX = max(0, Int(floor((min(a.x, b.x) - rampScanRadius - bounds.minX) * 0.5)))
                let fMaxX = min(fw - 1, Int(ceil((max(a.x, b.x) + rampScanRadius - bounds.minX) * 0.5)))
                let fMinY = max(0, Int(floor((min(a.y, b.y) - rampScanRadius - bounds.minY) * 0.5)))
                let fMaxY = min(fh - 1, Int(ceil((max(a.y, b.y) + rampScanRadius - bounds.minY) * 0.5)))
                if fMinX <= fMaxX && fMinY <= fMaxY {
                    for fy in fMinY...fMaxY {
                        let py = bounds.minY + (CGFloat(fy) + 0.5) * 2.0
                        let row = fy * fw
                        for fx in fMinX...fMaxX {
                            let px = bounds.minX + (CGFloat(fx) + 0.5) * 2.0
                            let t = max(0, min(1, ((px - a.x) * dx + (py - a.y) * dy) / length2))
                            let dist = Float(hypot(px - a.x - t * dx, py - a.y - t * dy))
                            if dist < roadDistField[row + fx] { roadDistField[row + fx] = dist }
                        }
                    }
                }
                let minX = max(0, Int(floor(min(a.x, b.x) - radius - bounds.minX)))
                let maxX = min(width - 1, Int(ceil(max(a.x, b.x) + radius - bounds.minX)))
                let minY = max(0, Int(floor(min(a.y, b.y) - radius - bounds.minY)))
                let maxY = min(height - 1, Int(ceil(max(a.y, b.y) + radius - bounds.minY)))
                guard minX <= maxX, minY <= maxY else { continue }
                for y in minY...maxY { for x in minX...maxX {
                    let px = CGFloat(x) + bounds.minX + 0.5, py = CGFloat(y) + bounds.minY + 0.5
                    let t = max(0, min(1, ((px - a.x) * dx + (py - a.y) * dy) / length2))
                    let distance = hypot(px - a.x - t * dx, py - a.y - t * dy)
                    guard distance < radius else { continue }
                    let coverage = UInt8(min(255, max(0, (1 - distance / radius) * 255)))
                    var cobble: CGFloat = 0
                    for zone in allCobbles {
                        let cd = hypot(px - zone.point.x, py - zone.point.y)
                        if cd < zone.radius {
                            cobble = max(cobble, 1 - cd / zone.radius)
                        }
                    }
                    let greenByte: UInt8
                    if cobble > 0.05 {
                        greenByte = UInt8(min(255, max(136, Int(136 + cobble * 119))))
                    } else {
                        let rutDistance = abs(distance - edge.width * 0.22)
                        let rut = max(0, 1 - rutDistance / max(2, edge.width * 0.10))
                        greenByte = UInt8(min(115, max(0, Int(rut * 115))))
                    }
                    let i = (y * width + x) * 4
                    rgba[i] = max(rgba[i], coverage)
                    rgba[i + 1] = max(rgba[i + 1], greenByte)
                } }
            }
        }

        // 2. Rasterize SEAMLESS smooth-union water depth into BOTH full-res roadMask.b AND half-res 16-bit waterFlowField!
        //    - Uses Catmull-Rom C1 smooth river spline + polynomial smoothMax across plungePool/river/lake
        //      (ZERO polygon kinks, ZERO hard junctions, ZERO segment splicing!)
        //    - Computes C-infinity continuous curvilinear river coordinates (S, N) via Gaussian-weighted spline projection
        //      so waves travel continuously downstream along EVERY bend without EVER breaking phase between segments!
        var wfDepth = [Float](repeating: 0, count: fw * fh)
        var wfS     = [Float](repeating: 0, count: fw * fh)
        var wfN     = [Float](repeating: 0, count: fw * fh)
        var wfFlow  = [Float](repeating: 0, count: fw * fh)
        var hasWaterField = false

        if let water, water.theme == .skyIsland {
            // Sky Island archipelago rasterization:
            // - Half-res island landmass mask + signed distance field
            // - Full-res roadMask.b = sky void (1 - islandMask), roadMask.r clipped cleanly to solid island top,
            //   roadMask.g boosted for ancient white-marble flagstone walkways!
            var skyMask = [Float](repeating: 0, count: fw * fh)
            var skyDistNorm = [Float](repeating: 1, count: fw * fh)
            for fy in 0..<fh {
                let py = bounds.minY + (CGFloat(fy) + 0.5) * 2.0
                let row = fy * fw
                for fx in 0..<fw {
                    let px = bounds.minX + (CGFloat(fx) + 0.5) * 2.0
                    let d = Float(water.skyIslandSignedDist(at: CGPoint(x: px, y: py)))
                    let t = max(0.0, min(1.0, (4.5 - d) / 9.0))
                    skyMask[row + fx] = t * t * (3.0 - 2.0 * t)
                    skyDistNorm[row + fx] = max(0.0, min(1.0, (d + 80.0) / 160.0))
                }
            }
            for y in 0..<height {
                let ffy = max(0.0, min(Float(fh - 1), (Float(y) + 0.5) * 0.5 - 0.5))
                let y0 = Int(floor(ffy)), y1 = min(fh - 1, y0 + 1)
                let ty = ffy - Float(y0)
                let r0 = y0 * fw, r1 = y1 * fw
                for x in 0..<width {
                    let ffx = max(0.0, min(Float(fw - 1), (Float(x) + 0.5) * 0.5 - 0.5))
                    let x0 = Int(floor(ffx)), x1 = min(fw - 1, x0 + 1)
                    let tx = ffx - Float(x0)
                    let m00 = skyMask[r0 + x0], m10 = skyMask[r0 + x1]
                    let m01 = skyMask[r1 + x0], m11 = skyMask[r1 + x1]
                    let mVal = (m00 * (1 - tx) + m10 * tx) * (1 - ty) + (m01 * (1 - tx) + m11 * tx) * ty
                    let i = (y * width + x) * 4
                    let voidVal = 1.0 - mVal
                    rgba[i + 2] = UInt8(min(255, max(0, Int(voidVal * 255.0))))
                    // Keep marble walkways strictly on solid island tops; sky-bridges span open chasms cleanly.
                    if rgba[i] > 0 {
                        let roadClip = max(0.0, min(1.0, (mVal - 0.36) / 0.30))
                        rgba[i] = UInt8(Float(rgba[i]) * roadClip)
                        if rgba[i] > 8 {
                            rgba[i + 1] = max(rgba[i + 1], 196)
                        }
                    }
                }
            }
            progress?(0.74)

            var tBytes = [UInt8](repeating: 0, count: fw * fh * 4)
            for fy in 0..<fh {
                let py = bounds.minY + (CGFloat(fy) + 0.5) * 2.0
                let row = fy * fw
                for fx in 0..<fw {
                    let px = bounds.minX + (CGFloat(fx) + 0.5) * 2.0
                    let hVal = water.elevation(at: CGPoint(x: px, y: py))
                    let idx = (row + fx) * 4
                    tBytes[idx]     = UInt8(min(255, max(0, Int(hVal * 255.0))))
                    tBytes[idx + 1] = UInt8(min(255, max(0, Int(skyDistNorm[row + fx] * 255.0))))
                    tBytes[idx + 2] = 128
                    tBytes[idx + 3] = UInt8(min(255, max(0, Int(skyMask[row + fx] * 255.0))))
                }
            }
            for i in stride(from: 3, to: rgba.count, by: 4) { rgba[i] = 255 }
            progress?(1.0)

            let roadData = Data(rgba) as CFData
            let terrData = Data(tBytes) as CFData
            guard let roadProvider = CGDataProvider(data: roadData),
                  let roadImg = CGImage(
                    width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                    provider: roadProvider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
                  ),
                  let terrProvider = CGDataProvider(data: terrData),
                  let terrImg = CGImage(
                    width: fw, height: fh, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: fw * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                    provider: terrProvider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
                  )
            else { fatalError("Sky Island terrain mask allocation failed") }
            return TerrainTextures(roadMask: roadImg, terrainField: terrImg, waterFlowField: nil)
        }

        if let water {
            hasWaterField = water.plungePool != nil || water.lake != nil || water.riverPoints.count >= 2
            let smoothPts = catmullRomSpline(water.riverPoints, subdivisions: 5)

            // Precompute cumulative arc-length S and smooth unit tangents along the dense Catmull-Rom river spline
            struct SplineSample {
                let x: Float, y: Float
                let tx: Float, ty: Float // unit downstream tangent
                let nx: Float, ny: Float // unit right-hand normal (-ty, tx)
                let s: Float             // cumulative downstream arc-length in world pixels
                let radius: Float        // local channel half-width
                let u: Float             // normalized 0..1 from waterfall to lake
            }
            var spline: [SplineSample] = []
            var totalArcLen: Float = 1.0
            if smoothPts.count >= 2 {
                var cumS: Float = 0
                let count = Float(smoothPts.count - 1)
                for idx in 0..<smoothPts.count {
                    let cur = smoothPts[idx]
                    if idx > 0 {
                        let prev = smoothPts[idx - 1]
                        cumS += Float(hypot(cur.x - prev.x, cur.y - prev.y))
                    }
                    // Wide tangent window (±3 samples ≈ ±18px) guarantees C2 smooth tangents everywhere!
                    let pA = smoothPts[max(0, idx - 3)]
                    let pB = smoothPts[min(smoothPts.count - 1, idx + 3)]
                    let dx = Float(pB.x - pA.x), dy = Float(pB.y - pA.y)
                    let len = max(0.001, sqrt(dx * dx + dy * dy))
                    let tx = dx / len, ty = dy / len
                    let u = Float(idx) / count
                    let estuaryFlare = pow(max(0.0, (u - 0.78) / 0.22), 2.0) * 22.0
                    var radius: Float = 22.0 + 10.0 * u + sin(u * .pi * 4.0) * 2.5 + estuaryFlare
                    for br in water.bridges {
                        let bd = Float(hypot(cur.x - br.center.x, cur.y - br.center.y))
                        if bd < 54.0 {
                            let w = max(0.0, 1.0 - bd / 54.0)
                            let sw = w * w * (3.0 - 2.0 * w)
                            radius = radius * (1.0 - sw * 0.65) + 21.0 * (sw * 0.65)
                        }
                    }
                    spline.append(SplineSample(
                        x: Float(cur.x), y: Float(cur.y),
                        tx: tx, ty: ty, nx: -ty, ny: tx,
                        s: cumS, radius: radius, u: u
                    ))
                }
                totalArcLen = max(1.0, cumS)
            }

            // Helper: smooth-union water depth at any world point (px, py)
            @inline(__always)
            func evalBasinDepth(px: Float, py: Float) -> (plunge: Float, lake: Float) {
                var dPlunge: Float = 0
                if let plunge = water.plungePool {
                    let nx = (px - Float(plunge.x)) / 62.0
                    let ny = (py - Float(plunge.y)) / 44.0
                    let ang = atan2(ny, nx)
                    let wob = 1.0 + 0.08 * sin(ang * 3.0 + 0.7) + 0.04 * cos(ang * 5.0 - 0.4)
                    let d = sqrt(nx * nx + ny * ny) / wob
                    if d < 1.0 { dPlunge = pow(max(0, 1.0 - d), 0.60) * 0.96 }
                }
                var dLake: Float = 0
                if let lake = water.lake {
                    let nx1 = (px - Float(lake.center.x)) / max(1.0, Float(lake.rx))
                    let ny1 = (py - Float(lake.center.y)) / max(1.0, Float(lake.ry))
                    let a1 = atan2(ny1, nx1)
                    let w1 = 1.0 + 0.08 * sin(a1 * 3.0 + 0.7) + 0.04 * cos(a1 * 5.0 - 0.4)
                    let d1 = sqrt(nx1 * nx1 + ny1 * ny1) / w1
                    let v1: Float = d1 < 1.0 ? pow(max(0, 1.0 - d1), 0.58) : 0

                    let nx2 = (px - Float(lake.lobeCenter.x)) / max(1.0, Float(lake.lobeRx))
                    let ny2 = (py - Float(lake.lobeCenter.y)) / max(1.0, Float(lake.lobeRy))
                    let a2 = atan2(ny2, nx2)
                    let w2 = 1.0 + 0.07 * sin(a2 * 4.0 - 0.6) + 0.04 * cos(a2 * 6.0 + 0.2)
                    let d2 = sqrt(nx2 * nx2 + ny2 * ny2) / w2
                    let v2: Float = d2 < 1.0 ? pow(max(0, 1.0 - d2), 0.60) * 0.96 : 0
                    dLake = smoothMax(v1, v2, k: 0.24)
                }
                return (dPlunge, dLake)
            }

            // Build spatial buckets by half-res row (every 16 world px) so evaluating exact smooth river + (S, N) is O(1) fast!
            let bucketH: Float = 16.0
            let numBuckets = max(1, Int(ceil(Float(height) / bucketH)) + 2)
            var splineBuckets = [[Int]](repeating: [], count: numBuckets)
            for (idx, sp) in spline.enumerated() {
                let bMin = max(0, Int(floor((sp.y - Float(bounds.minY) - 115.0) / bucketH)))
                let bMax = min(numBuckets - 1, Int(ceil((sp.y - Float(bounds.minY) + 115.0) / bucketH)))
                if bMin <= bMax {
                    for b in bMin...bMax { splineBuckets[b].append(idx) }
                }
            }

            // 2a. Compute silky half-res 16-bit WaterFlowField (depth, continuous S, continuous N, flowStrength)
            let invTwoSigma2: Float = 1.0 / (2.0 * 24.0 * 24.0)
            for fy in 0..<fh {
                let py = Float(bounds.minY) + (Float(fy) + 0.5) * 2.0
                let row = fy * fw
                let bIdx = max(0, min(numBuckets - 1, Int(floor((py - Float(bounds.minY)) / bucketH))))
                let nearIndices = splineBuckets[bIdx]
                for fx in 0..<fw {
                    let px = Float(bounds.minX) + (Float(fx) + 0.5) * 2.0
                    let (dPlunge, dLake) = evalBasinDepth(px: px, py: py)

                    // Smooth river distance + Gaussian-weighted continuous curvilinear (S, N)
                    var bestDist: Float = 1e6
                    var bestIdx = -1
                    var wSum: Float = 0
                    var sAcc: Float = 0
                    var nAcc: Float = 0
                    var uAcc: Float = 0
                    var radAcc: Float = 0

                    for si in nearIndices {
                        let sp = spline[si]
                        let dx = px - sp.x, dy = py - sp.y
                        let d2 = dx * dx + dy * dy
                        if d2 < 110.0 * 110.0 {
                            let d = sqrt(d2)
                            if d < bestDist { bestDist = d; bestIdx = si }
                            let w = exp(-d2 * invTwoSigma2)
                            let localS = sp.s + dx * sp.tx + dy * sp.ty
                            let localN = dx * sp.nx + dy * sp.ny
                            wSum += w
                            sAcc += w * localS
                            nAcc += w * localN
                            uAcc += w * sp.u
                            radAcc += w * sp.radius
                        }
                    }

                    var dRiver: Float = 0
                    var curS: Float = 0
                    var curN: Float = 0
                    var curU: Float = 0
                    if wSum > 1e-6 && bestIdx >= 0 {
                        curS = sAcc / wSum
                        curN = nAcc / wSum
                        curU = uAcc / wSum
                        let smoothRad = radAcc / wSum
                        // Use true perpendicular distance |curN| inside river corridor (zero circle-cap bumps!)
                        let effDist = min(bestDist, abs(curN) * 0.35 + bestDist * 0.65)
                        if effDist < smoothRad {
                            dRiver = pow(max(0.0, 1.0 - effDist / smoothRad), 0.66) * 0.90
                        }
                    } else if let lake = water.lake, dLake > 0.001 {
                        // Smoothly extrapolate S/N into the far lake basin along the inflow axis
                        let lastSp = spline.last
                        let tx = lastSp?.tx ?? 0.0, ty = lastSp?.ty ?? 1.0
                        let nx = -ty, ny = tx
                        let dx = px - Float(lake.center.x), dy = py - Float(lake.center.y)
                        curS = totalArcLen + dx * tx + dy * ty
                        curN = dx * nx + dy * ny
                        curU = 1.0
                    }

                    // Smooth-union plunge pool + river + lake (ZERO sharp junctions or splicing creases!)
                    let dPR = smoothMax(dPlunge, dRiver, k: 0.22)
                    let depth = min(1.0, smoothMax(dPR, dLake, k: 0.24))
                    wfDepth[row + fx] = depth
                    wfS[row + fx] = curS
                    wfN[row + fx] = curN

                    // Smooth flowStrength: 1.0 in waterfall/river -> smoothly calms down to 0.08 in lake basin!
                    var flowStr: Float = 0.0
                    if depth > 0.001 || wSum > 1e-4 {
                        let riverContrib = max(dPlunge, dRiver)
                        let lakeCalm = dLake > 0.01 ? min(1.0, max(0.0, (dLake - riverContrib * 0.45) * 1.45)) : 0.0
                        let estuaryFade = 1.0 - max(0.0, min(1.0, (curU - 0.84) / 0.16)) * 0.65
                        flowStr = max(0.0, min(1.0, estuaryFade * (1.0 - lakeCalm * 0.90)))
                        if dPlunge > 0.08 { flowStr = max(flowStr, min(1.0, dPlunge * 1.35)) }
                    }
                    wfFlow[row + fx] = flowStr
                }
            }

            // Gentle 1-pass 3x3 smoothing on wfDepth (eliminates any micro-kinks along shoreline)
            var depthTmp = wfDepth
            for fy in 1..<(fh - 1) {
                let row = fy * fw
                for fx in 1..<(fw - 1) {
                    let c = wfDepth[row + fx]
                    if c > 0.0005 || wfDepth[row + fx - 1] > 0.0005 || wfDepth[row + fx + 1] > 0.0005
                        || wfDepth[(fy - 1) * fw + fx] > 0.0005 || wfDepth[(fy + 1) * fw + fx] > 0.0005 {
                        let avg = (c * 4.0
                            + wfDepth[row + fx - 1] + wfDepth[row + fx + 1]
                            + wfDepth[(fy - 1) * fw + fx] + wfDepth[(fy + 1) * fw + fx]
                            + (wfDepth[(fy - 1) * fw + fx - 1] + wfDepth[(fy - 1) * fw + fx + 1]
                               + wfDepth[(fy + 1) * fw + fx - 1] + wfDepth[(fy + 1) * fw + fx + 1]) * 0.5) / 10.0
                        depthTmp[row + fx] = avg
                    }
                }
            }
            wfDepth = depthTmp

            // 2b. Mirror the exact smooth water depth & turbulence into full-res roadMask.b / roadMask.a
            //     by bilinearly upsampling wfDepth & wfFlow so roadMask and waterFlowField match 100% identically!
            for y in 0..<height {
                let ffy = max(0.0, min(Float(fh - 1), (Float(y) + 0.5) * 0.5 - 0.5))
                let y0 = Int(floor(ffy)), y1 = min(fh - 1, y0 + 1)
                let ty = ffy - Float(y0)
                let r0 = y0 * fw, r1 = y1 * fw
                for x in 0..<width {
                    let ffx = max(0.0, min(Float(fw - 1), (Float(x) + 0.5) * 0.5 - 0.5))
                    let x0 = Int(floor(ffx)), x1 = min(fw - 1, x0 + 1)
                    let tx = ffx - Float(x0)
                    let d00 = wfDepth[r0 + x0], d10 = wfDepth[r0 + x1]
                    let d01 = wfDepth[r1 + x0], d11 = wfDepth[r1 + x1]
                    let dVal = (d00 * (1 - tx) + d10 * tx) * (1 - ty) + (d01 * (1 - tx) + d11 * tx) * ty
                    guard dVal > 0.002 else { continue }
                    let f00 = wfFlow[r0 + x0], f10 = wfFlow[r0 + x1]
                    let f01 = wfFlow[r1 + x0], f11 = wfFlow[r1 + x1]
                    let fVal = (f00 * (1 - tx) + f10 * tx) * (1 - ty) + (f01 * (1 - tx) + f11 * tx) * ty
                    let i = (y * width + x) * 4
                    rgba[i + 2] = UInt8(min(255, max(0, Int(dVal * 255.0))))
                    rgba[i + 3] = UInt8(min(255, max(0, Int((0.15 + fVal * 0.72) * pow(dVal, 0.7) * 255.0))))
                }
            }

            // Clear muddy road dirt cleanly under the entire open water span beneath every bridge!
            for bridge in water.bridges {
                let rad: CGFloat = 36
                let minX = max(0, Int(floor(bridge.center.x - rad - bounds.minX)))
                let maxX = min(width - 1, Int(ceil(bridge.center.x + rad - bounds.minX)))
                let minY = max(0, Int(floor(bridge.center.y - rad - bounds.minY)))
                let maxY = min(height - 1, Int(ceil(bridge.center.y + rad - bounds.minY)))
                guard minX <= maxX, minY <= maxY else { continue }
                for y in minY...maxY { for x in minX...maxX {
                    let i = (y * width + x) * 4
                    if rgba[i + 2] > 28 {
                        let px = CGFloat(x) + bounds.minX + 0.5, py = CGFloat(y) + bounds.minY + 0.5
                        let along = abs((px - bridge.center.x) * bridge.roadDir.dx + (py - bridge.center.y) * bridge.roadDir.dy)
                        if along < 30 {
                            let fade = max(0, min(1, (along - 18) / 12.0))
                            rgba[i] = UInt8(CGFloat(rgba[i]) * fade)
                        }
                    }
                } }
            }
        }
        progress?(0.74)

        // 3. Generate half-res Terrain Field:
        //    - R = smooth rolling elevation H(x,y)
        //    - G = downstream flowX (in water) / 0.5 (dry land)
        //    - B = downstream flowY (in water) / 0.5 (dry land)
        //    - A = water turbulence (when roadMask.b > 4) OR organically road-tapered plateauMask P(x,y) (on dry land!)
        //          Near road openings (dRoad < 48px), `plateauMask` smoothly fans into a gentle sloped ramp so
        //          the 36px MapCliffWallTile cheeks taper naturally down into the roadside with ZERO scissor-cut!
        var rawPlat = [Float](repeating: 0, count: fw * fh)
        if let water, !water.plateaus.isEmpty {
            for fy in 0..<fh {
                let py = bounds.minY + (CGFloat(fy) + 0.5) * 2.0
                let row = fy * fw
                for fx in 0..<fw {
                    let px = bounds.minX + (CGFloat(fx) + 0.5) * 2.0
                    rawPlat[row + fx] = Float(water.plateauMask(at: CGPoint(x: px, y: py)))
                }
            }
        }
        // 2-pass separable box blur (radius 20 half-res texels = 40 world px each -> silky ~90px Gaussian hillside ramp)
        // ONLY blended inside road ramp corridors so cliffs away from roads remain 100% crisp 36px vertical granite!
        var rampPlat = rawPlat
        if let water, !water.plateaus.isEmpty {
            var tmp = [Float](repeating: 0, count: fw * fh)
            let rad = 20
            let inv = 1.0 / Float(rad * 2 + 1)
            for _ in 0..<2 {
                for fy in 0..<fh {
                    let row = fy * fw
                    var acc: Float = 0
                    for k in -rad...rad { acc += rampPlat[row + max(0, min(fw - 1, k))] }
                    for fx in 0..<fw {
                        tmp[row + fx] = acc * inv
                        let outIdx = max(0, min(fw - 1, fx - rad))
                        let inIdx  = max(0, min(fw - 1, fx + rad + 1))
                        acc += rampPlat[row + inIdx] - rampPlat[row + outIdx]
                    }
                }
                for fx in 0..<fw {
                    var acc: Float = 0
                    for k in -rad...rad { acc += tmp[max(0, min(fh - 1, k)) * fw + fx] }
                    for fy in 0..<fh {
                        rampPlat[fy * fw + fx] = acc * inv
                        let outY = max(0, min(fh - 1, fy - rad))
                        let inY  = max(0, min(fh - 1, fy + rad + 1))
                        acc += tmp[inY * fw + fx] - tmp[outY * fw + fx]
                    }
                }
            }
        }

        var tBytes = [UInt8](repeating: 0, count: fw * fh * 4)

        var segInfo: [(a: CGPoint, b: CGPoint, dx: CGFloat, dy: CGFloat, l2: CGFloat, ux: CGFloat, uy: CGFloat)] = []
        if let water, water.riverPoints.count >= 2 {
            for (a, b) in zip(water.riverPoints, water.riverPoints.dropFirst()) {
                let dx = b.x - a.x, dy = b.y - a.y
                let l2 = max(0.001, dx * dx + dy * dy)
                let len = sqrt(l2)
                segInfo.append((a, b, dx, dy, l2, dx / len, dy / len))
            }
        }

        for fy in 0..<fh {
            let py = bounds.minY + (CGFloat(fy) + 0.5) * 2.0
            let row = fy * fw
            for fx in 0..<fw {
                let px = bounds.minX + (CGFloat(fx) + 0.5) * 2.0
                let p = CGPoint(x: px, y: py)
                let hVal: CGFloat = water?.elevation(at: p) ?? 0.36
                let sx = min(width - 1, fx * 2), sy = min(height - 1, fy * 2)
                let waterByte = rgba[(sy * width + sx) * 4 + 2]
                let turbByte = rgba[(sy * width + sx) * 4 + 3]

                var vx: CGFloat = 0, vy: CGFloat = 0.65
                if let water, waterByte > 2 {
                    var bestDist: CGFloat = .greatestFiniteMagnitude
                    for seg in segInfo {
                        let t = max(0, min(1, ((px - seg.a.x) * seg.dx + (py - seg.a.y) * seg.dy) / seg.l2))
                        let d = hypot(px - seg.a.x - t * seg.dx, py - seg.a.y - t * seg.dy)
                        if d < bestDist {
                            bestDist = d
                            vx = seg.ux
                            vy = seg.uy
                        }
                    }
                    if let plunge = water.plungePool {
                        let pd = hypot(px - plunge.x, py - plunge.y)
                        if pd < 66 {
                            let w = max(0, 1 - pd / 66)
                            let rdx = (px - plunge.x) / max(1, pd)
                            let rdy = (py - plunge.y) / max(1, pd)
                            vx = vx * (1 - w * 0.7) + rdx * w * 0.7
                            vy = vy * (1 - w * 0.7) + (rdy * 0.45 + 0.78) * w * 0.7
                        }
                    }
                    if let lake = water.lake {
                        let ld = hypot((px - lake.center.x) / max(1, lake.rx), (py - lake.center.y) / max(1, lake.ry))
                        if ld < 1.15 && bestDist > 26 {
                            let calm: CGFloat = 0.25
                            vx *= calm
                            vy = vy * calm + 0.10
                        }
                    }
                    let vlen = hypot(vx, vy)
                    if vlen > 1.0 { vx /= vlen; vy /= vlen }
                }

                // On dry land, blend raw crisp plateau mask into the wide smoothed hillside ramp near every road!
                let aByte: UInt8
                if waterByte > 4 {
                    aByte = turbByte
                } else {
                    let rp = rawPlat[row + fx]
                    let bp = rampPlat[row + fx]
                    let rd = roadDistField[row + fx]
                    // Smooth taper over dRoad in [20..68px]: crisp 36px cliff far from roads,
                    // organically lowering its rocky wedge cheeks into a mossy grass shoulder BEFORE touching the road edge!
                    let tRoad = max(0.0, min(1.0, (rd - 20.0) / 48.0))
                    let keepCrisp = tRoad * tRoad * (3.0 - 2.0 * tRoad)
                    let finalP = bp * (1.0 - keepCrisp) + rp * keepCrisp
                    aByte = UInt8(min(255, max(0, Int(finalP * 255))))
                }

                let idx = (row + fx) * 4
                tBytes[idx] = UInt8(min(255, max(0, Int(hVal * 255))))
                tBytes[idx + 1] = UInt8(min(255, max(0, Int((vx * 0.5 + 0.5) * 255))))
                tBytes[idx + 2] = UInt8(min(255, max(0, Int((vy * 0.5 + 0.5) * 255))))
                tBytes[idx + 3] = aByte
            }
        }
        // Keep roadMask opaque (A=255) so SpriteKit fallback never premultiplies away road/water RGB.
        for i in stride(from: 3, to: rgba.count, by: 4) { rgba[i] = 255 }
        progress?(1.0)

        let roadData = Data(rgba) as CFData
        let terrData = Data(tBytes) as CFData
        guard let roadProvider = CGDataProvider(data: roadData),
              let roadImg = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: roadProvider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ),
              let terrProvider = CGDataProvider(data: terrData),
              let terrImg = CGImage(
                width: fw, height: fh, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: fw * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                provider: terrProvider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              )
        else { fatalError("Terrain mask allocation failed") }
        // Pack half-res 16-bit rgba16Unorm WaterFlowField (0.06px arc-length precision, ZERO segment jumps!)
        var waterFlowOut: WaterFlowField? = nil
        if hasWaterField {
            var wfU16 = [UInt16](repeating: 0, count: fw * fh * 4)
            for idx in 0..<(fw * fh) {
                let dClamped = max(0.0, min(1.0, wfDepth[idx]))
                let sNorm = max(0.0, min(1.0, (wfS[idx] + 128.0) / 4096.0))
                let nNorm = max(0.0, min(1.0, (wfN[idx] + 256.0) / 512.0))
                let fNorm = max(0.0, min(1.0, wfFlow[idx]))
                let o = idx * 4
                wfU16[o]     = UInt16(dClamped * 65535.0)
                wfU16[o + 1] = UInt16(sNorm * 65535.0)
                wfU16[o + 2] = UInt16(nNorm * 65535.0)
                wfU16[o + 3] = UInt16(fNorm * 65535.0)
            }
            let wfData = wfU16.withUnsafeBufferPointer { Data(buffer: $0) }
            waterFlowOut = WaterFlowField(width: fw, height: fh, data: wfData)
        }

        return TerrainTextures(roadMask: roadImg, terrainField: terrImg, waterFlowField: waterFlowOut)
    }
}
