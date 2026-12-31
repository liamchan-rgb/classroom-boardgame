import Foundation
import simd

/// High-density Iryliaworks storybook painterly micro-voxel creature factory covering all 22 monsters & bosses.
/// - All 8 large Boss-chassis species use `voxelScale = 0.3125` (exact 3.2× factor matching Mode 3/10/12 pivots).
/// - All 14 Mob-chassis species use `voxelScale = 0.25` (exact 4.0× factor matching Mode 4/7/11/12/13 pivots).
/// - Every upright biped has thighs extending solidly into an uncarved pelvis/waist/tasset/skirt (ZERO hip gaps!).
/// - Every creature uses 5–7 stop mineral/velvet/porcelain `PainterlyRamp` shading, sculpted recessed eyes,
///   smooth S-curves / layered feathered or ribbed wings, and single-pass `applyPainterlySurfaceShading()`.
enum VoxelPainterlyCreatures {
    private static let cacheLock = NSLock()
    private static var meshCache: [String: VoxelMeshData] = [:]

    static func cachedCreature(species: String, isBoss: Bool) -> VoxelMeshData {
        let key = "\(species)#\(isBoss ? 1 : 0)"
        cacheLock.lock()
        if let hit = meshCache[key] {
            cacheLock.unlock()
            return hit
        }
        cacheLock.unlock()

        let built = build(species: species, isBoss: isBoss)
        cacheLock.lock()
        meshCache[key] = built
        cacheLock.unlock()
        return built
    }

    static func clearCache() {
        cacheLock.lock()
        meshCache.removeAll()
        cacheLock.unlock()
    }

    /// Subtle sculpted storybook eye: deep recessed slate socket + soft glint voxel (NO cartoon LED blocks).
    private static func sculptEye(
        _ g: inout VoxelGrid,
        at pos: SIMD3<Float>,
        frontIsPosY: Bool,
        irisHex: UInt32,
        socketRadius: Float = 1.45,
        emissiveIris: Bool = false
    ) {
        let socket = VoxelCell(hex: 0x1D1926)
        let iris = VoxelCell(hex: irisHex, material: emissiveIris ? .emissive : .solid)
        let dy: Float = frontIsPosY ? 0.9 : -0.9
        g.carveEllipsoid(center: pos + SIMD3(0, dy * 0.4, 0), radii: SIMD3(socketRadius * 1.15, socketRadius * 0.95, socketRadius * 0.85))
        let ix = Int(pos.x.rounded()), iy = Int(pos.y.rounded()), iz = Int(pos.z.rounded())
        for oz in -1...1 {
            for ox in -1...1 {
                if abs(ox) + abs(oz) <= 1 {
                    g.set(ix + ox, iy, iz + oz, socket)
                }
            }
        }
        g.set(ix, iy + (frontIsPosY ? 1 : -1), iz, iris)
        g.set(ix, iy, iz, iris)
    }

    private static func build(species: String, isBoss: Bool) -> VoxelMeshData {
        switch species {
        case "slime": return buildDewdropSlime()
        case "hopShroom": return buildParasolHopShroom()
        case "acornBandit": return buildWoodlandAcornBandit()
        case "bubbleCrab": return buildPorcelainBubbleCrab()
        case "wolf": return buildTimberWolf(isAlpha: false)
        case "frostAlphaWolf": return buildTimberWolf(isAlpha: true)
        case "goblinArcher": return buildMossForestScout()
        case "stingWasp": return buildBrassHornet()
        case "brambleSprite": return buildRoseBriarDryad()
        case "goblinShaman": return buildHerbalistShaman()
        case "emberLizard": return buildCopperSalamander()
        case "shadowOwl": return buildVelvetBarnOwl()
        case "stoneGuardian": return buildMossTempleGuardian()
        case "runeKnight": return buildGothicRuneKnight()
        case "crystalGolem": return buildAmethystQuartzGolem()
        case "mushroomKing": return buildMyconidMonarch()
        case "caveTroll": return buildHighlandMossTroll()
        case "goblinWarlord": return buildAntiqueBronzeWarlord()
        case "thornTreant": return buildAncientWillowTreant()
        case "ruinDragon": return buildPorcelainAncientWyrm()
        case "frostPhoenix": return buildCelestialFrostPhoenix()
        case "eclipseBehemoth": return buildCelestialAstrolabeSentinel()
        default:
            return isBoss ? buildCelestialAstrolabeSentinel() : buildDewdropSlime()
        }
    }

    // MARK: - 1. 捣蛋史莱姆 -> Dewdrop Seafoam-Glass Botanical Spirit (54×54×50, 0.25, Mode 7)
    private static func buildDewdropSlime() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 54, sizeY: 54, sizeZ: 50)
        let waterRamp = PainterlyRamp([0x24628A, 0x3A89AC, 0x5EB2CB, 0x8CD3DC, 0xBFE8E9, 0xECF8F6])
        let pearlRamp = PainterlyRamp([0x90B0C8, 0xC2D9E6, 0xE8F3F7, 0xFFFBF2])
        let petalRamp = PainterlyRamp([0xD47492, 0xEF9EB4, 0xF9CFD9, 0xFDEAF0])
        let leafRamp = PainterlyRamp([0x42754A, 0x67A16B, 0x94C48C])
        let dewCore = VoxelCell(hex: 0xDDF8FF, material: .emissive)

        // Inner glowing pearl-crystal heart suspended inside hollow dome
        g.fillSpireBlade(from: SIMD3(27, 27, 13), to: SIMD3(27, 27, 32), widthVec: SIMD3(1, 0, 0), thickness: 4.2, rStart: 5.4, rEnd: 1.0) { x, y, z, t, _ in
            t > 0.45 && t < 0.72 ? dewCore : pearlRamp.sample(tone: t * 0.8 + 0.15, x: x, y: y, z: z, seed: 3, material: .crystal)
        }
        // Floating pink lotus blossom + tiny shimmering inner bubbles
        g.fillRotatedEllipsoid(center: SIMD3(22, 24, 21), radii: SIMD3(3.8, 3.4, 2.5), rotX: 0.3) { x, y, z, d in
            petalRamp.sample(tone: 1.0 - d * 0.55, x: x, y: y, z: z, seed: 7)
        }
        for (bx, by, bz, br) in [(32.5, 29.0, 22.5, 1.9), (25.0, 31.5, 25.0, 1.5), (30.5, 21.5, 17.5, 1.4)] as [(Float, Float, Float, Float)] {
            g.fillSphere(cx: bx, cy: by, cz: bz, rx: br, ry: br, rz: br) { _, _, _, _ in dewCore }
        }
        // Hollow scalloped translucent water-droplet outer dome
        g.fillRotatedEllipsoid(center: SIMD3(27, 27, 16.0), radii: SIMD3(18.5, 17.5, 14.8)) { x, y, z, d in
            let wave = sin(atan2(Float(y) - 27, Float(x) - 27) * 5.0 + Float(z) * 0.14) * 0.08
            if d > 0.96 + wave || d < 0.73 { return nil }
            let hTone = Float(z) / 31.0
            let cell = waterRamp.sample(tone: hTone * 0.82 + (1.0 - d) * 0.25, x: x, y: y, z: z, seed: 11)
            return VoxelCell(r: cell.r, g: cell.g, b: cell.b, a: 210, material: .translucent)
        }
        // Solid scalloped lower wave-ripple skirt for crisp grounded shadow
        g.fillRotatedEllipsoid(center: SIMD3(27, 27, 5.5), radii: SIMD3(19.6, 18.6, 5.6)) { x, y, z, d in
            let ripple = sin(atan2(Float(y) - 27, Float(x) - 27) * 6.0) * 0.09
            if d > 0.96 + ripple { return nil }
            return waterRamp.sample(tone: 0.22 + Float(z) * 0.06, x: x, y: y, z: z, seed: 13)
        }
        // Graceful curling water-crest tendrils rising around crown
        let tendrils: [(Float, Float, Float)] = [(-0.72, -0.28, 43), (0.82, 0.20, 45), (0.0, 0.88, 41), (-0.30, 0.65, 38)]
        for (idx, tr) in tendrils.enumerated() {
            let p0 = SIMD3<Float>(27 + tr.0 * 9.5, 27 + tr.1 * 9.5, 25)
            let p1 = SIMD3<Float>(27 + tr.0 * 15.0, 27 + tr.1 * 15.0, 34)
            let p2 = SIMD3<Float>(27 + tr.0 * 10.2, 27 + tr.1 * 10.2, tr.2)
            g.fillSweptCurve(points: [p0, p1, p2], radii: [3.9, 2.3, 0.75]) { x, y, z, t in
                waterRamp.sample(tone: 0.45 + t * 0.52, x: x, y: y, z: z, seed: 20 + idx)
            }
        }
        // Crowned lotus lily-pad & dew-blossom perched on top-left
        g.fillRotatedEllipsoid(center: SIMD3(19.5, 23.5, 31.5), radii: SIMD3(5.6, 4.8, 1.5), rotY: -0.22) { x, y, z, _ in
            leafRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 5, material: .foliage)
        }
        for i in 0..<5 {
            let a = Float(i) / 5.0 * Float.pi * 2.0
            g.fillRotatedEllipsoid(center: SIMD3(19.5 + cos(a) * 2.4, 23.5 + sin(a) * 2.2, 33.8), radii: SIMD3(2.2, 1.7, 2.2), rotX: 0.3, rotZ: a) { x, y, z, d in
                petalRamp.sample(tone: 0.88 - d * 0.45, x: x, y: y, z: z, seed: 6 + i)
            }
        }
        g.fillSphere(cx: 19.5, cy: 23.5, cz: 34.4, rx: 1.3, ry: 1.3, rz: 1.3) { _, _, _, _ in dewCore }

        sculptEye(&g, at: SIMD3(21.2, 11.4, 17.0), frontIsPosY: false, irisHex: 0xDDF4F7, socketRadius: 1.55)
        sculptEye(&g, at: SIMD3(32.8, 11.4, 17.0), frontIsPosY: false, irisHex: 0xDDF4F7, socketRadius: 1.55)

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x354B66, strength: 0.28, mottle: 0.10, seed: 101)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-27, -27, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 2. 蹦跳菇灵 -> Fairytale Porcelain Parasol-Shroom Sprite (50×50×54, 0.25, Mode 7)
    private static func buildParasolHopShroom() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 50, sizeY: 50, sizeZ: 54)
        let stemRamp = PainterlyRamp([0xA69278, 0xC8B59B, 0xE0D1B8, 0xF2E8D4, 0xFBF5EA])
        let capRamp = PainterlyRamp([0x7E3538, 0xAE534A, 0xD07866, 0xE4A08A, 0xF2CAB4, 0xF9EAE0])
        let mossRamp = PainterlyRamp([0x406845, 0x628D60, 0x88AE7E, 0xB8CE9E])
        let gillGlow = VoxelCell(hex: 0xFFE6A3, material: .emissive)

        // Braided curving porcelain root-feet with mossy ankle cuffs
        for i in 0..<6 {
            let a = Float(i) / 6.0 * Float.pi * 2.0 + 0.25
            let pts = [
                SIMD3<Float>(25 + cos(a) * 4.8, 25 + sin(a) * 4.8, 12.0),
                SIMD3<Float>(25 + cos(a) * 8.8, 25 + sin(a) * 8.8, 5.5),
                SIMD3<Float>(25 + cos(a) * 11.8, 25 + sin(a) * 11.8, 1.4)
            ]
            g.fillSweptCurve(points: pts, radii: [3.4, 2.3, 1.2]) { x, y, z, t in
                t > 0.68 ? mossRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 3, material: .foliage)
                         : stemRamp.sample(tone: 0.35 + t * 0.3, x: x, y: y, z: z, seed: 4)
            }
        }
        // Gracefully bowed fluted stem
        g.fillSweptCurve(
            points: [SIMD3(25, 25, 8), SIMD3(24.0, 25.5, 17.5), SIMD3(25.4, 24.8, 29.0), SIMD3(25.0, 25.0, 35.0)],
            radii: [8.2, 6.6, 5.8, 4.8]
        ) { x, y, z, t in
            let flute = sin(atan2(Float(y) - 25, Float(x) - 25) * 9.0) * 0.14
            return stemRamp.sample(tone: 0.55 + t * 0.25 + flute, x: x, y: y, z: z, seed: 9)
        }
        // Ruffled moss collar + tiny amber spore beads beneath cap
        g.fillRotatedEllipsoid(center: SIMD3(25, 25, 25.4), radii: SIMD3(10.0, 9.6, 2.8)) { x, y, z, d in
            let frill = sin(atan2(Float(y) - 25, Float(x) - 25) * 8.0) * 0.16
            if d > 0.90 + frill { return nil }
            return mossRamp.sample(tone: 0.55 + (1.0 - d) * 0.35, x: x, y: y, z: z, seed: 12, material: .foliage)
        }
        // Deeply pleated scalloped coral-terracotta parasol cap with translucent wavy rim
        g.fillRotatedEllipsoid(center: SIMD3(25, 25, 34.8), radii: SIMD3(21.6, 20.6, 12.8), rotX: -0.09, rotY: 0.08) { x, y, z, d in
            let ang = atan2(Float(y) - 25, Float(x) - 25)
            let pleat = sin(ang * 12.0) * 0.065
            if Float(z) < 29.2 + sin(ang * 6.0) * 1.5 { return nil }
            if d > 0.96 + pleat { return nil }
            let hTone = max(0.0, min(1.0, (Float(z) - 29.0) / 18.0))
            if d > 0.90 && hTone < 0.22 {
                let c = capRamp.sample(tone: 0.92, x: x, y: y, z: z, seed: 29)
                return VoxelCell(r: c.r, g: c.g, b: c.b, a: 215, material: .translucent)
            }
            let fleck = VoxelGrid.valueNoise3D(Float(x) * 0.34, Float(y) * 0.34, Float(z) * 0.34, seed: 31)
            if fleck > 0.77 && hTone > 0.24 {
                return stemRamp.sample(tone: 0.85, x: x, y: y, z: z, seed: 32)
            }
            return capRamp.sample(tone: 0.92 - hTone * 0.65, x: x, y: y, z: z, seed: 17)
        }
        // Miniature baby mushroom sprouts & moss tufts perched on upper rim
        for (mx, my, mz, mr) in [(14.5, 22.0, 41.0, 3.6), (17.5, 29.5, 43.2, 2.8), (35.5, 28.0, 41.5, 3.1)] as [(Float, Float, Float, Float)] {
            g.fillCapsule(from: SIMD3(mx, my, mz - 3.5), to: SIMD3(mx, my, mz + 1.2), rStart: mr * 0.35, rEnd: mr * 0.28) { x, y, z, _ in
                stemRamp.sample(tone: 0.8, x: x, y: y, z: z, seed: 33)
            }
            g.fillRotatedEllipsoid(center: SIMD3(mx, my, mz + 1.8), radii: SIMD3(mr, mr, mr * 0.65)) { x, y, z, _ in
                capRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 34)
            }
        }
        // Luminous golden pleated spore gills tucked underneath cap
        g.fillRotatedEllipsoid(center: SIMD3(25, 25, 29.5), radii: SIMD3(15.6, 14.8, 2.0)) { x, y, z, d in
            let ang = atan2(Float(y) - 25, Float(x) - 25)
            if d < 0.32 || sin(ang * 15.0) < 0.22 { return stemRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 18) }
            return d > 0.74 ? gillGlow : stemRamp.sample(tone: 0.88, x: x, y: y, z: z, seed: 18)
        }
        sculptEye(&g, at: SIMD3(21.4, 18.8, 21.0), frontIsPosY: false, irisHex: 0xF0D284, socketRadius: 1.4)
        sculptEye(&g, at: SIMD3(28.6, 18.8, 21.0), frontIsPosY: false, irisHex: 0xF0D284, socketRadius: 1.4)

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x4A435C, strength: 0.32, mottle: 0.13, seed: 102)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-25, -25, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 3. 橡果盗贼鼠 -> Storybook Woodland Fox-Mouse Rogue (54×54×66, 0.25, Mode 11, front -Y)
    private static func buildWoodlandAcornBandit() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 54, sizeY: 54, sizeZ: 66)
        let furRamp = PainterlyRamp([0x47332A, 0x6A4C3A, 0x8F6B50, 0xB48E6D, 0xD2B391])
        let creamRamp = PainterlyRamp([0xAE9982, 0xCEBBA0, 0xE5D7C0, 0xF2EAE0])
        let cloakRamp = PainterlyRamp([0x2B3636, 0x42504C, 0x5E6E65, 0x7E8F80])
        let scarfRamp = PainterlyRamp([0x662C33, 0x8C3D42, 0xB05756, 0xC97A72])
        let acornRamp = PainterlyRamp([0x493122, 0x67462E, 0x865E3D, 0xA67B52])
        let steelRamp = PainterlyRamp([0x6E7A89, 0x95A2B0, 0xBCC7D2, 0xE5ECF0])
        let brass = VoxelCell(hex: 0xCFA856, material: .metal)
        let oakLeaf = PainterlyRamp([0x7A4A28, 0xB36E38, 0xD99A4E])

        // Mode 11 at 4.0×: center (27, 27), hip z=16.8 -> thighs plant solidly up to z=23.5 inside uncarved pelvis!
        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(
                    points: [SIMD3(27 + sx * 5.8, 27.0, 23.0), SIMD3(27 + sx * 7.2, 25.4, 11.4), SIMD3(27 + sx * 6.8, 24.0, 2.2)],
                    radii: [4.2, 3.0, 2.4]
                ) { x, y, z, t in
                    t > 0.60 ? acornRamp.sample(tone: 0.44 + (t - 0.6) * 0.3, x: x, y: y, z: z, seed: 2)
                             : cloakRamp.sample(tone: 0.42 + t * 0.25, x: x, y: y, z: z, seed: 3)
                }
                g.fillCapsule(from: SIMD3(27 + sx * 6.8, 24.5, 2.2), to: SIMD3(27 + sx * 7.6, 17.8, 1.8), rStart: 2.3, rEnd: 1.4) { x, y, z, _ in
                    acornRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 4)
                }
            }
        }
        g.withBone(.torso) { g in
            // Solid uncarved belted rogue tunic + flared hip-skirt overlapping both thigh sockets!
            g.fillRotatedEllipsoid(center: SIMD3(27, 27.0, 20.0), radii: SIMD3(10.8, 8.6, 5.2)) { x, y, z, _ in
                cloakRamp.sample(tone: 0.40 + Float(z - 16) * 0.04, x: x, y: y, z: z, seed: 6)
            }
            g.fillRotatedEllipsoid(center: SIMD3(27, 27.0, 29.8), radii: SIMD3(9.6, 7.6, 10.6), rotX: 0.12) { x, y, z, _ in
                y < 22 ? creamRamp.sample(tone: 0.55 + Float(z) * 0.01, x: x, y: y, z: z, seed: 7)
                       : cloakRamp.sample(tone: 0.48 + Float(z) * 0.012, x: x, y: y, z: z, seed: 8)
            }
            // Leather hip-belt + buckle + two side rogue pouches
            g.fillCapsule(from: SIMD3(18.0, 26.8, 22.0), to: SIMD3(36.0, 26.8, 22.0), rStart: 2.1, rEnd: 2.1) { x, y, z, _ in
                acornRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 9)
            }
            g.fillBox(xRange: 25...29, yRange: 18...20, zRange: 20...23, brass)
            for sx in [-1.0 as Float, 1.0] {
                g.fillRotatedEllipsoid(center: SIMD3(27 + sx * 10.4, 24.5, 20.5), radii: SIMD3(2.8, 2.6, 3.0)) { x, y, z, _ in
                    acornRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 10)
                }
            }
            // Diagonal leather baldric + woven crimson scarf collar
            g.fillCapsule(from: SIMD3(19.0, 19.6, 35.8), to: SIMD3(34.5, 20.2, 23.2), rStart: 1.4, rEnd: 1.4) { x, y, z, _ in
                acornRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 9)
            }
            g.fillRotatedEllipsoid(center: SIMD3(27, 25.8, 37.8), radii: SIMD3(10.6, 9.0, 3.4), rotX: -0.14) { x, y, z, _ in
                scarfRamp.sample(tone: 0.55 + Float(z - 35) * 0.08, x: x, y: y, z: z, seed: 10)
            }
        }
        // Ringed fluffy fox-mouse tail!
        g.withBone(.tail) { g in
            g.fillSweptCurve(
                points: [SIMD3(27, 34.0, 20.5), SIMD3(27, 43.0, 18.0), SIMD3(27, 50.5, 25.5), SIMD3(27, 49.0, 36.5)],
                radii: [3.2, 4.4, 4.8, 2.4]
            ) { x, y, z, t in
                Int(t * 7.0) % 2 == 0 ? furRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 30)
                                      : creamRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 31)
            }
        }
        g.withBone(.cape) { g in
            g.fillTrianglePlate(a: SIMD3(22, 32, 38), b: SIMD3(32, 32, 38), c: SIMD3(25, 49, 22), thickness: 1.35) { x, y, z, _, v in
                v > 0.74 ? creamRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 12)
                         : scarfRamp.sample(tone: 0.65 - v * 0.35, x: x, y: y, z: z, seed: 11)
            }
            g.fillTrianglePlate(a: SIMD3(19, 33, 37), b: SIMD3(35, 33, 37), c: SIMD3(36, 48, 17), thickness: 1.35) { x, y, z, _, v in
                cloakRamp.sample(tone: 0.62 - v * 0.38, x: x, y: y, z: z, seed: 13)
            }
        }
        g.withBone(.leftArm) { g in
            g.fillSweptCurve(
                points: [SIMD3(18.5, 26.6, 36.8), SIMD3(11.0, 22.8, 30.8), SIMD3(8.8, 17.0, 28.4)],
                radii: [3.6, 2.7, 2.2]
            ) { x, y, z, t in
                t > 0.7 ? furRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 14)
                        : cloakRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 15)
            }
            // Offhand parrying dagger in Y-Z plane (edge facing -Y!)
            g.fillCapsule(from: SIMD3(8.8, 13.0, 27.8), to: SIMD3(8.8, 21.0, 27.8), rStart: 1.1, rEnd: 1.1) { _, _, _, _ in brass }
            g.fillSpireBlade(from: SIMD3(8.8, 16.6, 28.8), to: SIMD3(8.8, 10.6, 46.5), widthVec: SIMD3(0, -1, 0), thickness: 1.25, rStart: 2.6, rEnd: 0.45) { x, y, z, _, e in
                steelRamp.sample(tone: 0.35 + e * 0.62, x: x, y: y, z: z, seed: 16, material: .metal)
            }
        }
        g.withBone(.rightArm) { g in
            g.fillSweptCurve(
                points: [SIMD3(35.5, 26.6, 36.8), SIMD3(42.8, 22.8, 32.4), SIMD3(43.8, 17.0, 31.2)],
                radii: [3.6, 2.7, 2.2]
            ) { x, y, z, t in
                t > 0.7 ? furRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 17)
                        : cloakRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 18)
            }
            // Gleaming curved forged-silver kukri in Y-Z plane (edge facing -Y!)
            g.fillCapsule(from: SIMD3(43.8, 12.6, 30.2), to: SIMD3(43.8, 21.4, 30.2), rStart: 1.25, rEnd: 1.25) { _, _, _, _ in brass }
            g.fillSweptCurve(
                points: [SIMD3(43.8, 16.4, 31.2), SIMD3(43.8, 9.8, 43.4), SIMD3(43.8, 5.2, 58.0)],
                radii: [2.3, 2.0, 0.65]
            ) { x, y, z, t in
                steelRamp.sample(tone: 0.52 + t * 0.42, x: x, y: y, z: z, seed: 19, material: .metal)
            }
            g.fillTrianglePlate(a: SIMD3(43.8, 17.8, 31.6), b: SIMD3(43.8, 11.4, 32.6), c: SIMD3(43.8, 6.0, 55.5), thickness: 1.1) { x, y, z, u, v in
                steelRamp.sample(tone: 0.36 + (u + v) * 0.54, x: x, y: y, z: z, seed: 20, material: .metal)
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(27, 26.2, 45.4), radii: SIMD3(9.0, 8.8, 7.8)) { x, y, z, _ in
                furRamp.sample(tone: 0.58 + Float(z - 40) * 0.04, x: x, y: y, z: z, seed: 21)
            }
            g.fillCapsule(from: SIMD3(27, 19.2, 43.2), to: SIMD3(27, 10.4, 41.0), rStart: 4.9, rEnd: 1.4) { x, y, z, t in
                t > 0.85 ? VoxelCell(hex: 0x2F201D) : creamRamp.sample(tone: 0.62 + t * 0.2, x: x, y: y, z: z, seed: 22)
            }
            g.fillRotatedEllipsoid(center: SIMD3(27, 18.4, 46.2), radii: SIMD3(8.8, 3.0, 2.6)) { x, y, z, _ in
                cloakRamp.sample(tone: 0.22, x: x, y: y, z: z, seed: 23)
            }
            sculptEye(&g, at: SIMD3(22.2, 16.6, 46.0), frontIsPosY: false, irisHex: 0xEED082, socketRadius: 1.5)
            sculptEye(&g, at: SIMD3(31.8, 16.6, 46.0), frontIsPosY: false, irisHex: 0xEED082, socketRadius: 1.5)
            for sx in [-1.0 as Float, 1.0] {
                g.fillRotatedEllipsoid(center: SIMD3(27 + sx * 10.0, 27.6, 51.4), radii: SIMD3(4.3, 2.1, 5.0), rotZ: -sx * 0.35) { x, y, z, d in
                    d < 0.65 && y < 27 ? scarfRamp.sample(tone: 0.88, x: x, y: y, z: z, seed: 24)
                                       : furRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 25)
                }
            }
            // Deeply cross-hatched oak-acorn beret + curved stem + dual autumn oak leaves!
            g.fillRotatedEllipsoid(center: SIMD3(27, 26.8, 52.4), radii: SIMD3(11.0, 10.6, 5.4), rotX: -0.18, rotY: 0.14) { x, y, z, _ in
                let cross = abs(sin(Float(x + y) * 0.72)) > 0.72 || abs(sin(Float(x - y) * 0.72)) > 0.72
                return acornRamp.sample(tone: cross ? 0.26 : 0.64, x: x, y: y, z: z, seed: 26)
            }
            g.fillSweptCurve(points: [SIMD3(27, 26.8, 57.2), SIMD3(28.2, 28.0, 61.5), SIMD3(30.4, 29.2, 64.0)], radii: [1.7, 1.15, 0.6]) { x, y, z, _ in
                acornRamp.sample(tone: 0.24, x: x, y: y, z: z, seed: 27)
            }
            g.fillSpireBlade(from: SIMD3(35, 25, 54), to: SIMD3(46, 31, 63), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 2.8, rEnd: 0.4) { x, y, z, t, _ in
                oakLeaf.sample(tone: 0.35 + t * 0.62, x: x, y: y, z: z, seed: 28, material: .foliage)
            }
            g.fillSpireBlade(from: SIMD3(34, 27, 54), to: SIMD3(42, 36, 59), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 2.2, rEnd: 0.4) { x, y, z, t, _ in
                oakLeaf.sample(tone: 0.25 + t * 0.5, x: x, y: y, z: z, seed: 29, material: .foliage)
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x423E58, strength: 0.34, mottle: 0.12, seed: 103)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-27, -27, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 4. 溪畔泡泡蟹 -> Porcelain-Coral & Seafoam-Pearl Reef Crab (64×54×46, 0.25, Mode 13, front -Y)
    private static func buildPorcelainBubbleCrab() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 64, sizeY: 54, sizeZ: 46)
        let coralRamp = PainterlyRamp([0x6E3B3B, 0x99524C, 0xBF7465, 0xD99A88, 0xEAD0C1])
        let pearlRamp = PainterlyRamp([0x7BA1AD, 0xA3C4CC, 0xCEE1E3, 0xF0EDE6])
        let anemoneRamp = PainterlyRamp([0xBA7286, 0xDC9CAE, 0xF4D4DC])
        let seafoamRamp = PainterlyRamp([0x4B756D, 0x6D998D, 0x95BCA9])
        let starGold = VoxelCell(hex: 0xE6B96E)

        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(32, 28.0, 18.0), radii: SIMD3(18.6, 14.4, 10.2)) { x, y, z, d in
                let ang = atan2(Float(y) - 28, Float(x) - 32)
                let ridge = sin(ang * 10.0) * 0.065
                if d > 0.96 + ridge { return nil }
                let hTone = Float(z - 10) / 19.0
                if y < 19 && z < 16 { return pearlRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 2) }
                return coralRamp.sample(tone: 0.30 + hTone * 0.65, x: x, y: y, z: z, seed: 3)
            }
            // Sculpted coral starfish, mini sea-anemone, and pearl barnacles encrusting carapace!
            g.fillRotatedEllipsoid(center: SIMD3(39, 31, 26.8), radii: SIMD3(4.5, 4.0, 2.3)) { x, y, z, d in
                seafoamRamp.sample(tone: 0.75 - d * 0.3, x: x, y: y, z: z, seed: 4)
            }
            g.fillRotatedEllipsoid(center: SIMD3(25, 30, 26.2), radii: SIMD3(3.8, 3.4, 2.8)) { x, y, z, d in
                anemoneRamp.sample(tone: 0.85 - d * 0.4, x: x, y: y, z: z, seed: 5)
            }
            for i in 0..<5 {
                let a = Float(i) / 5.0 * Float.pi * 2.0
                g.fillSpireBlade(from: SIMD3(32, 29, 27.6), to: SIMD3(32 + cos(a) * 5.2, 29 + sin(a) * 4.8, 25.8), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.6, rEnd: 0.4) { _, _, _, _, _ in starGold }
            }
        }
        g.withBone(.head) { g in
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(32 + sx * 5.4, 17.0, 22.8), SIMD3(32 + sx * 6.8, 13.8, 28.0)], radii: [1.7, 1.55]) { x, y, z, _ in
                    coralRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 6)
                }
                g.fillSphere(cx: 32 + sx * 6.8, cy: 13.2, cz: 28.4, rx: 1.6, ry: 1.6, rz: 1.6) { _, _, _, _ in VoxelCell(hex: 0x221E2A) }
                g.set(Int((32 + sx * 6.8).rounded()), 12, 29, VoxelCell(hex: 0xF0EDE6))
            }
        }
        // Six slender articulated arched porcelain legs deeply seated inside torso
        for side in [-1.0 as Float, 1.0] {
            for (li, yo) in [-1.0 as Float, 0.0, 1.0].enumerated() {
                let bone: VoxelBone = side < 0 ? (li == 0 ? .leftLeg : .hindLeft) : (li == 0 ? .rightLeg : .hindRight)
                g.withBone(bone) { g in
                    let pts = [
                        SIMD3<Float>(32 + side * 12.2, 27.5 + yo * 5.8, 15.2),
                        SIMD3<Float>(32 + side * 24.0, 27.5 + yo * 8.8, 13.2),
                        SIMD3<Float>(32 + side * 27.8, 26.8 + yo * 11.2, 1.6)
                    ]
                    g.fillSweptCurve(points: pts, radii: [2.8, 2.2, 1.1]) { x, y, z, t in
                        t > 0.72 ? pearlRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 8 + li)
                                 : coralRamp.sample(tone: 0.55 - t * 0.25, x: x, y: y, z: z, seed: 9 + li)
                    }
                }
            }
        }
        // Asymmetric oversized sculpted serrated crusher (right) & cutter (left) pincers
        for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
            let clawScale: Float = sx > 0 ? 1.18 : 0.94
            g.withBone(ab) { g in
                g.fillSweptCurve(
                    points: [SIMD3(32 + sx * 14.0, 19.8, 16.5), SIMD3(32 + sx * 23.2, 13.0, 17.2), SIMD3(32 + sx * 22.8, 6.2, 18.8)],
                    radii: [3.6, 3.3, 4.9 * clawScale]
                ) { x, y, z, t in
                    coralRamp.sample(tone: 0.42 + t * 0.45, x: x, y: y, z: z, seed: 12)
                }
                g.fillSweptCurve(
                    points: [SIMD3(32 + sx * 22.8, 6.2, 20.6), SIMD3(32 + sx * 19.6, 1.8, 23.8), SIMD3(32 + sx * 15.2, 2.6, 21.8)],
                    radii: [3.6 * clawScale, 2.4 * clawScale, 0.95]
                ) { x, y, z, t in
                    t > 0.45 ? pearlRamp.sample(tone: 0.85, x: x, y: y, z: z, seed: 13)
                             : coralRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 14)
                }
                g.fillSweptCurve(
                    points: [SIMD3(32 + sx * 22.8, 6.2, 15.6), SIMD3(32 + sx * 19.6, 2.2, 14.2), SIMD3(32 + sx * 16.0, 3.2, 16.0)],
                    radii: [2.8 * clawScale, 1.9, 0.85]
                ) { x, y, z, _ in
                    pearlRamp.sample(tone: 0.76, x: x, y: y, z: z, seed: 15)
                }
            }
        }
        g.withBone(.crest) { g in
            for (bx, by, bz, br) in [(23.0, 24.5, 35.0, 3.4), (37.5, 23.0, 38.6, 2.8), (30.5, 29.5, 41.2, 2.2)] as [(Float, Float, Float, Float)] {
                g.fillSphere(cx: bx, cy: by, cz: bz, rx: br, ry: br, rz: br) { _, _, _, d in
                    d < 0.55 ? nil : VoxelCell(hex: 0xCCEAF0, alpha: 185, material: .translucent)
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EBDA, coolShadowHex: 0x4A4E6E, strength: 0.30, mottle: 0.12, seed: 104)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-32, -27, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 5 & 15. 森林狼 & 暗霜狼王 -> Sleek Timber Wolf / Moonlit Glacier Dire-Wolf (Mode 4, 0.25, front +Y)
    private static func buildTimberWolf(isAlpha: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: isAlpha ? 68 : 54, sizeY: isAlpha ? 108 : 86, sizeZ: isAlpha ? 80 : 54)
        let cx: Float = isAlpha ? 34.0 : 27.0
        let cy: Float = isAlpha ? 54.0 : 43.0
        let coatRamp = isAlpha
            ? PainterlyRamp([0x243454, 0x3A4F75, 0x5A749A, 0x86A0C2, 0xBCCCE2, 0xECF3F8])
            : PainterlyRamp([0x36312E, 0x544C45, 0x7A7065, 0x9E9282, 0xC2B7A3, 0xDDD4C4])
        let chestRamp = isAlpha
            ? PainterlyRamp([0x90A7C4, 0xBCCCE0, 0xDCE6F0, 0xF4F6FA])
            : PainterlyRamp([0x998C7C, 0xBDB09E, 0xDDD1BE, 0xEEE6D8])
        let iceRamp = PainterlyRamp([0x4E8BB0, 0x78B6D6, 0xB2E2F2, 0xEFFAFF])
        let silver = VoxelCell(hex: 0xDFD8C8, material: .metal)
        let fangWhite = VoxelCell(hex: 0xF5F0E6)

        // Seamless muscular limbs rooted solidly inside shoulder & haunch sockets
        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(
                    points: [SIMD3(cx + sx * 7.2, cy + 12.6, 26.5), SIMD3(cx + sx * 8.6, cy + 10.6, 13.4), SIMD3(cx + sx * 7.8, cy + 14.2, 2.2)],
                    radii: [isAlpha ? 5.0 : 4.2, 3.2, 2.5]
                ) { x, y, z, t in
                    t > 0.72 ? chestRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 2)
                             : coatRamp.sample(tone: 0.55 - t * 0.25, x: x, y: y, z: z, seed: 3)
                }
            }
        }
        for (sx, lb) in [(-1.0 as Float, VoxelBone.hindLeft), (1.0, .hindRight)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(
                    points: [SIMD3(cx + sx * 7.2, cy - 11.4, 27.0), SIMD3(cx + sx * 9.2, cy - 18.8, 14.6), SIMD3(cx + sx * 7.8, cy - 11.2, 2.2)],
                    radii: [isAlpha ? 5.4 : 4.6, 3.2, 2.4]
                ) { x, y, z, t in
                    t > 0.72 ? chestRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 4)
                             : coatRamp.sample(tone: 0.48 - t * 0.22, x: x, y: y, z: z, seed: 5)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillSweptCurve(
                points: [SIMD3(cx, cy - 16.5, 27.0), SIMD3(cx, cy - 2.0, 28.4), SIMD3(cx, cy + 12.6, 29.8)],
                radii: [isAlpha ? 8.6 : 7.4, isAlpha ? 9.6 : 8.2, isAlpha ? 11.6 : 10.0]
            ) { x, y, z, t in
                z < 25 ? chestRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 6)
                       : coatRamp.sample(tone: 0.42 + t * 0.22 + (Float(z - 28) * 0.04), x: x, y: y, z: z, seed: 7)
            }
            // Flowing layered shoulder mane ruff (dramatically huge dire ruff on Alpha!)
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy + 11.8, 30.8), radii: SIMD3(isAlpha ? 16.5 : 10.6, isAlpha ? 12.2 : 9.8, isAlpha ? 13.4 : 10.6), rotX: -0.22) { x, y, z, d in
                let tuft = sin(atan2(Float(x) - cx, Float(z) - 30.8) * 9.0) * 0.13
                if d > 0.94 + tuft { return nil }
                return z < 28 ? chestRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 8)
                              : coatRamp.sample(tone: 0.62 + Float(z - 30) * 0.05, x: x, y: y, z: z, seed: 9)
            }
            // Swept jagged dorsal spines (towering glacier crystal crest on Alpha!)
            let count = isAlpha ? 7 : 5
            for i in 0..<count {
                let sy = cy + 13.0 - Float(i) * (isAlpha ? 5.6 : 5.8)
                let h: Float = isAlpha ? (31.0 - Float(i) * 2.4) : (7.0 - Float(i) * 0.6)
                g.fillSpireBlade(from: SIMD3(cx, sy, 36.5), to: SIMD3(cx, sy - (isAlpha ? 11.0 : 7.8), min(77.0, 36.5 + h)), widthVec: SIMD3(0, 1, 0), thickness: isAlpha ? 2.6 : 1.5, rStart: isAlpha ? 4.4 : 2.4, rEnd: 0.45) { x, y, z, t, _ in
                    isAlpha ? iceRamp.sample(tone: 0.35 + t * 0.65, x: x, y: y, z: z, seed: 10 + i, material: .crystal)
                            : coatRamp.sample(tone: 0.18 + t * 0.14, x: x, y: y, z: z, seed: 11 + i)
                }
            }
        }
        g.withBone(.head) { g in
            g.fillSweptCurve(points: [SIMD3(cx, cy + 12.2, 30.5), SIMD3(cx, cy + 18.2, 36.8), SIMD3(cx, cy + 20.2, 38.8)], radii: [isAlpha ? 9.6 : 8.4, isAlpha ? 8.2 : 7.2, isAlpha ? 7.4 : 6.6]) { x, y, z, t in
                coatRamp.sample(tone: 0.55 + t * 0.2, x: x, y: y, z: z, seed: 12)
            }
            g.fillCapsule(from: SIMD3(cx, cy + 21.0, 38.2), to: SIMD3(cx, cy + (isAlpha ? 36.0 : 33.0), 35.0), rStart: isAlpha ? 5.8 : 5.2, rEnd: 2.3) { x, y, z, t in
                t > 0.88 ? VoxelCell(hex: 0x26232C)
                         : (z < 36 ? chestRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 13)
                                   : coatRamp.sample(tone: 0.65 - t * 0.2, x: x, y: y, z: z, seed: 14))
            }
            // Oversized curving white saber-fangs on Alpha, subtle canines on Timber!
            for sx in [-1.0 as Float, 1.0] {
                if isAlpha {
                    g.fillSweptCurve(points: [SIMD3(cx + sx * 2.8, cy + 31.0, 35.0), SIMD3(cx + sx * 3.1, cy + 32.5, 31.5), SIMD3(cx + sx * 2.6, cy + 30.8, 28.0)], radii: [1.3, 0.9, 0.45]) { _, _, _, _ in fangWhite }
                } else {
                    g.set(Int((cx + sx * 2.3).rounded()), Int((cy + 29.0).rounded()), 34, fangWhite)
                    g.set(Int((cx + sx * 2.3).rounded()), Int((cy + 29.0).rounded()), 33, fangWhite)
                }
                // Alert tufted ears + tall glacier crystal brow crown on Alpha
                g.fillSpireBlade(from: SIMD3(cx + sx * 6.2, cy + 18.0, 41.2), to: SIMD3(cx + sx * (isAlpha ? 12.2 : 9.6), cy + 10.6, isAlpha ? 68.0 : 51.0), widthVec: SIMD3(0, 1, 0), thickness: isAlpha ? 2.2 : 1.9, rStart: isAlpha ? 4.4 : 3.8, rEnd: 0.5) { x, y, z, t, _ in
                    isAlpha && t > 0.48 ? iceRamp.sample(tone: 0.80, x: x, y: y, z: z, seed: 15, material: .crystal)
                                        : coatRamp.sample(tone: 0.28 + t * 0.2, x: x, y: y, z: z, seed: 16)
                }
                if isAlpha {
                    g.fillSweptCurve(points: [SIMD3(cx, cy + 25.0, 43.2), SIMD3(cx + sx * 7.0, cy + 20.6, 46.5), SIMD3(cx + sx * 10.5, cy + 14.5, 61.5)], radii: [1.3, 1.0, 0.45]) { _, _, _, t in
                        t > 0.55 ? iceRamp.sample(tone: 0.85, x: 0, y: 0, z: 0, seed: 25, material: .crystal) : silver
                    }
                }
            }
            sculptEye(&g, at: SIMD3(cx - 4.0, cy + 24.4, 39.6), frontIsPosY: true, irisHex: isAlpha ? 0xC8F4FF : 0xE6C268, socketRadius: isAlpha ? 1.7 : 1.5, emissiveIris: isAlpha)
            sculptEye(&g, at: SIMD3(cx + 4.0, cy + 24.4, 39.6), frontIsPosY: true, irisHex: isAlpha ? 0xC8F4FF : 0xE6C268, socketRadius: isAlpha ? 1.7 : 1.5, emissiveIris: isAlpha)
        }
        g.withBone(.jaw) { g in
            g.fillCapsule(from: SIMD3(cx, cy + 21.0, 34.0), to: SIMD3(cx, cy + (isAlpha ? 33.4 : 30.8), 32.6), rStart: 3.6, rEnd: 1.6) { x, y, z, _ in
                chestRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 17)
            }
        }
        g.withBone(.tail) { g in
            g.fillSweptCurve(
                points: [SIMD3(cx, cy - 16.5, 27.6), SIMD3(cx, cy - (isAlpha ? 34.5 : 30.0), isAlpha ? 40.5 : 28.4), SIMD3(cx, cy - (isAlpha ? 50.5 : 37.8), isAlpha ? 59.5 : 33.2)],
                radii: [isAlpha ? 4.8 : 4.2, isAlpha ? 8.2 : 4.8, isAlpha ? 2.8 : 1.5]
            ) { x, y, z, t in
                isAlpha ? (t > 0.36 ? iceRamp.sample(tone: 0.45 + t * 0.52, x: x, y: y, z: z, seed: 18, material: .crystal)
                                    : coatRamp.sample(tone: 0.45 + t * 0.25, x: x, y: y, z: z, seed: 19))
                        : (t > 0.72 ? chestRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 20)
                                    : coatRamp.sample(tone: 0.36 + t * 0.2, x: x, y: y, z: z, seed: 21))
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: isAlpha ? 0xE8F4FA : 0xF5E7CE, coolShadowHex: 0x3A425E, strength: 0.32, mottle: 0.13, seed: isAlpha ? 105 : 106)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 6. 哥布林弓手 -> Woodland Moss-Cloaked Forest Scout (54×54×66, 0.25, Mode 11, front -Y)
    private static func buildMossForestScout() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 54, sizeY: 54, sizeZ: 66)
        let skinRamp = PainterlyRamp([0x4C5E44, 0x677D59, 0x859971, 0xA6B58B])
        let cloakRamp = PainterlyRamp([0x2A3D33, 0x425C49, 0x5E7B61, 0x809A7D])
        let leatherRamp = PainterlyRamp([0x473324, 0x684B34, 0x8A6646, 0xA9835E])
        let ashWood = PainterlyRamp([0x59422D, 0x7C5E40, 0xA17E56])
        let horn = VoxelCell(hex: 0xE2D7C0)
        let brass = VoxelCell(hex: 0xCFA856, material: .metal)
        let fletch = VoxelCell(hex: 0xC85A52)

        // Seamless hip joints anchored solidly up to z=23 inside belted tunic skirt
        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(27 + sx * 5.8, 27.0, 23.0), SIMD3(27 + sx * 6.8, 25.5, 11.2), SIMD3(27 + sx * 6.4, 24.4, 2.2)], radii: [4.0, 2.8, 2.3]) { x, y, z, t in
                    t > 0.62 ? leatherRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 2) : cloakRamp.sample(tone: 0.38, x: x, y: y, z: z, seed: 3)
                }
                g.fillCapsule(from: SIMD3(27 + sx * 6.4, 24.8, 2.0), to: SIMD3(27 + sx * 7.0, 18.6, 1.8), rStart: 2.1, rEnd: 1.3) { x, y, z, _ in
                    leatherRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 4)
                }
            }
        }
        g.withBone(.torso) { g in
            // Solid uncarved belted tunic pelvis/skirt overlapping both legs
            g.fillRotatedEllipsoid(center: SIMD3(27, 27.0, 20.2), radii: SIMD3(10.2, 8.2, 5.2)) { x, y, z, _ in
                cloakRamp.sample(tone: 0.42 + Float(z - 16) * 0.04, x: x, y: y, z: z, seed: 4, material: .foliage)
            }
            g.fillRotatedEllipsoid(center: SIMD3(27, 27.0, 29.8), radii: SIMD3(9.0, 7.2, 10.6), rotX: 0.12) { x, y, z, _ in
                leatherRamp.sample(tone: 0.45 + Float(z) * 0.012, x: x, y: y, z: z, seed: 5)
            }
            g.fillCapsule(from: SIMD3(18.5, 26.8, 22.0), to: SIMD3(35.5, 26.8, 22.0), rStart: 2.0, rEnd: 2.0) { x, y, z, _ in
                leatherRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 6)
            }
            g.fillBox(xRange: 25...29, yRange: 18...20, zRange: 20...23, brass)
            // Layered leaf-camo shoulder mantle
            g.fillRotatedEllipsoid(center: SIMD3(27, 26.5, 37.2), radii: SIMD3(11.4, 9.4, 4.0)) { x, y, z, _ in
                cloakRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 6, material: .foliage)
            }
            // Back quiver bursting with 3 feathered arrows!
            g.fillCapsule(from: SIMD3(23, 35, 25), to: SIMD3(32, 36, 44), rStart: 2.9, rEnd: 3.1) { x, y, z, _ in leatherRamp.sample(tone: 0.40, x: x, y: y, z: z, seed: 7) }
            for ai in -1...1 {
                let ax = 32.0 + Float(ai) * 1.6
                g.fillCapsule(from: SIMD3(ax, 36.2, 43.0), to: SIMD3(ax + Float(ai) * 1.1, 37.6, 51.0), rStart: 0.55, rEnd: 0.55) { _, _, _, _ in horn }
                g.fillBox(xRange: Int(ax + Float(ai))...Int(ax + Float(ai) + 1), yRange: 37...39, zRange: 49...52, fletch)
            }
        }
        g.withBone(.cape) { g in
            g.fillTrianglePlate(a: SIMD3(19, 33, 37), b: SIMD3(35, 33, 37), c: SIMD3(27, 50, 12), thickness: 1.5) { x, y, z, _, v in
                cloakRamp.sample(tone: 0.65 - v * 0.4, x: x, y: y, z: z, seed: 8, material: .foliage)
            }
        }
        g.withBone(.leftArm) { g in
            g.fillSweptCurve(points: [SIMD3(18.5, 26.5, 36.8), SIMD3(11.4, 22.0, 31.0), SIMD3(10.0, 15.6, 32.6)], radii: [3.4, 2.6, 2.1]) { x, y, z, t in
                t > 0.72 ? skinRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 9) : cloakRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 10)
            }
        }
        g.withBone(.rightArm) { g in
            g.fillSweptCurve(points: [SIMD3(35.5, 26.5, 36.8), SIMD3(42.2, 21.8, 32.6), SIMD3(42.8, 15.4, 33.4)], radii: [3.4, 2.6, 2.1]) { x, y, z, t in
                t > 0.72 ? skinRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 11) : cloakRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 12)
            }
            // Laminated horn-and-ash recurve bow in Y-Z plane (aiming -Y!)
            g.fillSweptCurve(
                points: [SIMD3(43.0, 18.0, 16.0), SIMD3(43.0, 9.8, 26.0), SIMD3(43.0, 11.4, 33.8), SIMD3(43.0, 9.8, 41.6), SIMD3(43.0, 18.0, 51.5)],
                radii: [1.05, 1.4, 1.6, 1.4, 1.05]
            ) { x, y, z, t in
                (t < 0.14 || t > 0.86) ? horn : ashWood.sample(tone: 0.55 + t * 0.25, x: x, y: y, z: z, seed: 13)
            }
            g.fillCapsule(from: SIMD3(43.0, 18.0, 16.5), to: SIMD3(43.0, 18.0, 51.0), rStart: 0.45, rEnd: 0.45) { _, _, _, _ in VoxelCell(hex: 0xDDD4C2) }
            g.fillCapsule(from: SIMD3(43.0, 18.0, 33.8), to: SIMD3(43.0, 3.0, 33.8), rStart: 0.65, rEnd: 0.55) { _, _, _, _ in horn }
            g.fillSpireBlade(from: SIMD3(43.0, 4.5, 33.8), to: SIMD3(43.0, 0.4, 33.8), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 1.6, rEnd: 0.35) { _, _, _, _, _ in VoxelCell(hex: 0xC8F0D8, material: .emissive) }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(27, 26.2, 45.2), radii: SIMD3(8.2, 7.8, 7.4)) { x, y, z, _ in
                skinRamp.sample(tone: 0.56 + Float(z - 40) * 0.04, x: x, y: y, z: z, seed: 14)
            }
            // Brass scout brow-band
            g.fillRotatedEllipsoid(center: SIMD3(27, 25.0, 48.2), radii: SIMD3(8.6, 8.2, 1.2)) { _, _, _, _ in brass }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSpireBlade(from: SIMD3(27 + sx * 7.4, 26.6, 45.6), to: SIMD3(27 + sx * 19.8, 32.8, 49.8), widthVec: SIMD3(0, 0, 1), thickness: 1.3, rStart: 2.7, rEnd: 0.4) { x, y, z, t, _ in
                    skinRamp.sample(tone: 0.48 + t * 0.3, x: x, y: y, z: z, seed: 15)
                }
            }
            g.fillSweptCurve(points: [SIMD3(27, 25.2, 50.0), SIMD3(27, 30.2, 55.4), SIMD3(27, 41.0, 50.6)], radii: [9.4, 7.4, 1.8]) { x, y, z, t in
                cloakRamp.sample(tone: 0.46 + t * 0.25, x: x, y: y, z: z, seed: 16, material: .foliage)
            }
            sculptEye(&g, at: SIMD3(23.0, 18.8, 45.6), frontIsPosY: false, irisHex: 0xDFC178, socketRadius: 1.45)
            sculptEye(&g, at: SIMD3(31.0, 18.8, 45.6), frontIsPosY: false, irisHex: 0xDFC178, socketRadius: 1.45)
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x3D474D, strength: 0.34, mottle: 0.13, seed: 107)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-27, -27, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 7. 毒刺大黄蜂 -> Antique-Brass & Velvet-Ochre Hornet (68×64×54, 0.25, Mode 12, front -Y)
    private static func buildBrassHornet() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 68, sizeY: 64, sizeZ: 54)
        let ochreRamp = PainterlyRamp([0x6E4C24, 0x996B30, 0xC29044, 0xD9B266, 0xEED498])
        let espressoRamp = PainterlyRamp([0x1F1817, 0x342622, 0x4D3B32, 0x6B5443])
        let veinRamp = PainterlyRamp([0x9DB0B8, 0xCEE0E4, 0xF2F7F5])
        let brass = VoxelCell(hex: 0xCFA856, material: .metal)
        let venomGlow = VoxelCell(hex: 0x8EF29A, material: .emissive)

        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(34, 27.2, 23.4), radii: SIMD3(8.0, 9.2, 7.2), rotX: -0.15) { x, y, z, _ in
                espressoRamp.sample(tone: 0.45 + Float(z - 18) * 0.04, x: x, y: y, z: z, seed: 2)
            }
            g.fillRotatedEllipsoid(center: SIMD3(34, 23.2, 25.0), radii: SIMD3(8.4, 2.4, 6.5)) { _, _, _, _ in brass }
            g.fillRotatedEllipsoid(center: SIMD3(34, 30.8, 24.4), radii: SIMD3(7.6, 2.0, 6.0)) { _, _, _, _ in brass }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(34, 15.0, 21.4), radii: SIMD3(6.4, 5.6, 5.8)) { x, y, z, _ in
                ochreRamp.sample(tone: 0.55 + Float(z - 18) * 0.05, x: x, y: y, z: z, seed: 3)
            }
            for sx in [-1.0 as Float, 1.0] {
                // Faceted bronze-ruby compound eyes + fierce curved mandibles!
                g.fillRotatedEllipsoid(center: SIMD3(34 + sx * 5.0, 13.0, 22.4), radii: SIMD3(2.5, 2.9, 3.3)) { x, y, z, _ in
                    espressoRamp.sample(tone: 0.14 + Float(z - 20) * 0.14, x: x, y: y, z: z, seed: 4, material: .metal)
                }
                g.fillSweptCurve(points: [SIMD3(34 + sx * 3.0, 10.6, 17.5), SIMD3(34 + sx * 4.4, 7.2, 15.2), SIMD3(34 + sx * 1.4, 5.8, 16.0)], radii: [1.1, 0.8, 0.4]) { _, _, _, _ in brass }
                g.fillSweptCurve(points: [SIMD3(34 + sx * 2.5, 11.0, 25.4), SIMD3(34 + sx * 6.4, 5.4, 32.0), SIMD3(34 + sx * 10.6, 2.6, 28.6)], radii: [0.9, 0.6, 0.45]) { _, _, _, _ in
                    espressoRamp.sample(tone: 0.25, x: 0, y: 0, z: 0, seed: 5)
                }
            }
        }
        g.withBone(.tail) { g in
            g.fillSweptCurve(
                points: [SIMD3(34, 35.8, 22.0), SIMD3(34, 44.8, 23.8), SIMD3(34, 53.2, 17.8), SIMD3(34, 57.2, 10.6)],
                radii: [5.6, 9.0, 6.4, 2.4]
            ) { x, y, z, t in
                sin(t * 20.0) > 0.0
                    ? ochreRamp.sample(tone: 0.48 + t * 0.28, x: x, y: y, z: z, seed: 6)
                    : espressoRamp.sample(tone: 0.35 + (1.0 - t) * 0.2, x: x, y: y, z: z, seed: 7)
            }
            // Glowing venomous jade-emerald stinger!
            g.fillSpireBlade(from: SIMD3(34, 56.4, 11.4), to: SIMD3(34, 60.0, 2.8), widthVec: SIMD3(1, 0, 0), thickness: 1.0, rStart: 2.0, rEnd: 0.35) { _, _, _, t, _ in
                t > 0.42 ? venomGlow : brass
            }
        }
        // Double-pair (fore + hind) iridescent veined gossamer wings!
        for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
            g.withBone(wb) { g in
                g.fillFeatheredWing(
                    root: SIMD3(34 + sx * 6.8, 26.8, 27.4),
                    elbow: SIMD3(34 + sx * 21.0, 28.6, 40.8),
                    tip: SIMD3(34 + sx * 32.5, 36.6, 49.0),
                    trailingBack: SIMD3(34 + sx * 12.0, 42.2, 29.2),
                    thickness: 1.15,
                    featherCount: 5,
                    isMembrane: true
                ) { x, y, z, u, v in
                    if v < 0.09 { return brass }
                    let c = veinRamp.sample(tone: 0.48 + u * 0.45, x: x, y: y, z: z, seed: 8)
                    return VoxelCell(r: c.r, g: c.g, b: c.b, a: 150, material: .translucent)
                }
                g.fillFeatheredWing(
                    root: SIMD3(34 + sx * 6.8, 30.2, 25.4),
                    elbow: SIMD3(34 + sx * 16.5, 35.2, 33.8),
                    tip: SIMD3(34 + sx * 24.5, 42.0, 38.2),
                    trailingBack: SIMD3(34 + sx * 10.5, 44.0, 24.8),
                    thickness: 0.95,
                    featherCount: 4,
                    isMembrane: true
                ) { x, y, z, u, v in
                    if v < 0.09 { return brass }
                    let c = veinRamp.sample(tone: 0.55 + u * 0.40, x: x, y: y, z: z, seed: 10)
                    return VoxelCell(r: c.r, g: c.g, b: c.b, a: 130, material: .translucent)
                }
            }
        }
        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                for yo in [-3.5 as Float, 0.5, 4.0] {
                    g.fillSweptCurve(points: [SIMD3(34 + sx * 5.8, 27.5 + yo, 18.6), SIMD3(34 + sx * 11.8, 26.8 + yo * 1.4, 11.0), SIMD3(34 + sx * 8.6, 25.0 + yo * 1.6, 3.0)], radii: [1.1, 0.85, 0.55]) { _, _, _, _ in
                        espressoRamp.sample(tone: 0.35, x: 0, y: 0, z: 0, seed: 9)
                    }
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EBDA, coolShadowHex: 0x3D354A, strength: 0.30, mottle: 0.11, seed: 108)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-34, -32, 0), voxelScale: 0.25)
    }

    // MARK: - 8. 荆棘藤蔓妖 -> Enchanted Rose-Briar Dryad (54×52×66, 0.25, Mode 13, front -Y)
    private static func buildRoseBriarDryad() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 54, sizeY: 52, sizeZ: 66)
        let barkRamp = PainterlyRamp([0x3A3229, 0x544839, 0x73634E, 0x918065])
        let sageRamp = PainterlyRamp([0x38543D, 0x567855, 0x769970, 0x9FB88D, 0xCBD8B4])
        let roseRamp = PainterlyRamp([0x8F4B5C, 0xB86A7B, 0xD996A2, 0xEFC2CA, 0xF7E4E1])
        let petalCream = VoxelCell(hex: 0xF4ECE0)
        let dewGold = VoxelCell(hex: 0xF2D488, material: .emissive)

        for i in 0..<8 {
            let a = Float(i) / 8.0 * Float.pi * 2.0 + 0.18
            let lb: VoxelBone = (i % 2 == 0) ? .leftLeg : .rightLeg
            g.withBone(lb) { g in
                g.fillSweptCurve(
                    points: [SIMD3(27 + cos(a) * 4.8, 26 + sin(a) * 4.2, 26.0), SIMD3(27 + cos(a) * 9.0, 26 + sin(a) * 8.2, 12.8), SIMD3(27 + cos(a) * 12.6, 26 + sin(a) * 11.4, 1.4)],
                    radii: [3.8, 3.1, 1.9]
                ) { x, y, z, t in
                    t > 0.32 ? sageRamp.sample(tone: 0.45 + (1.0 - t) * 0.35, x: x, y: y, z: z, seed: 2 + i, material: .foliage)
                             : barkRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 3 + i)
                }
            }
        }
        g.withBone(.torso) { g in
            // Full lush rose-petal & sage-leaf fairy skirt seamlessly joining vine legs and bodice
            g.fillRotatedEllipsoid(center: SIMD3(27, 25.8, 23.5), radii: SIMD3(12.8, 11.0, 6.2)) { x, y, z, d in
                let frill = sin(atan2(Float(y) - 26, Float(x) - 27) * 8.0) * 0.14
                if d > 0.94 + frill { return nil }
                return z < 23 ? roseRamp.sample(tone: 0.55 + (1.0 - d) * 0.3, x: x, y: y, z: z, seed: 6)
                              : sageRamp.sample(tone: 0.55 + (1.0 - d) * 0.35, x: x, y: y, z: z, seed: 6, material: .foliage)
            }
            g.fillSweptCurve(points: [SIMD3(27, 26, 20), SIMD3(26.2, 25.8, 31), SIMD3(27.4, 25.6, 40)], radii: [8.0, 5.8, 6.6]) { x, y, z, t in
                barkRamp.sample(tone: 0.45 + t * 0.28, x: x, y: y, z: z, seed: 5)
            }
            // Luminous golden dew-heart core wrapped in emerald ribbon
            g.fillSphere(cx: 27, cy: 20.0, cz: 32.8, rx: 2.3, ry: 1.8, rz: 2.5) { _, _, _, _ in dewGold }
            g.fillCapsule(from: SIMD3(23, 21, 30), to: SIMD3(31, 21, 35), rStart: 1.0, rEnd: 1.0) { x, y, z, _ in sageRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 11, material: .foliage) }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(27, 25.2, 44.2), radii: SIMD3(7.0, 6.6, 7.2)) { x, y, z, _ in
                y < 22 ? barkRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 7)
                       : barkRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 8)
            }
            sculptEye(&g, at: SIMD3(24.0, 18.8, 44.4), frontIsPosY: false, irisHex: 0xE6F2BC, socketRadius: 1.3, emissiveIris: true)
            sculptEye(&g, at: SIMD3(30.0, 18.8, 44.4), frontIsPosY: false, irisHex: 0xE6F2BC, socketRadius: 1.3, emissiveIris: true)
        }
        // Grand multi-layered blooming blush-peony rose crown with drooping calyx leaves
        g.withBone(.crest) { g in
            for i in 0..<10 {
                let a = Float(i) / 10.0 * Float.pi * 2.0
                let px = 27.0 + cos(a) * 7.6
                let py = 25.4 + sin(a) * 6.8
                g.fillRotatedEllipsoid(center: SIMD3(px, py, 52.0 + (i % 2 == 0 ? 1.8 : 0.0)), radii: SIMD3(4.4, 3.6, 5.2), rotX: 0.35, rotZ: a) { x, y, z, d in
                    roseRamp.sample(tone: 0.35 + (Float(z - 46) / 11.0) * 0.62 + (1.0 - d) * 0.2, x: x, y: y, z: z, seed: 9 + i)
                }
                if i % 2 == 0 {
                    g.fillSpireBlade(from: SIMD3(px, py, 49.0), to: SIMD3(px + cos(a) * 5.0, py + sin(a) * 4.5, 43.0), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 2.2, rEnd: 0.4) { x, y, z, _, _ in
                        sageRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 14 + i, material: .foliage)
                    }
                }
            }
            g.fillRotatedEllipsoid(center: SIMD3(27, 25.4, 56.2), radii: SIMD3(5.6, 5.0, 4.4)) { x, y, z, d in
                d > 0.70 ? roseRamp.sample(tone: 0.88, x: x, y: y, z: z, seed: 18) : petalCream
            }
        }
        // Flowing thorny vine-whip arms tipped with rose-thorn claws & crimson rosebuds
        for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
            g.withBone(ab) { g in
                g.fillSweptCurve(
                    points: [SIMD3(27 + sx * 6.5, 25.2, 37.2), SIMD3(27 + sx * 17.5, 19.6, 32.8), SIMD3(27 + sx * 22.8, 12.2, 23.2), SIMD3(27 + sx * 18.8, 7.2, 17.5)],
                    radii: [2.8, 2.3, 1.9, 1.0]
                ) { x, y, z, t in
                    t > 0.65 ? sageRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 19, material: .foliage)
                             : barkRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 20)
                }
                g.fillSphere(cx: 27 + sx * 22.4, cy: 12.6, cz: 24.4, rx: 2.5, ry: 2.5, rz: 2.5) { x, y, z, _ in roseRamp.sample(tone: 0.75, x: x, y: y, z: z, seed: 21) }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF7EBDE, coolShadowHex: 0x454258, strength: 0.32, mottle: 0.12, seed: 109)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-27, -26, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 9. 哥布林萨满 -> Botanical Herbalist-Druid Mystic (54×54×70, 0.25, Mode 11, front -Y)
    // MARK: - 9. 哥布林萨满 -> Elder Antlered Herbalist Shaman (62×60×82, 0.25, Mode 11, front -Y)
    private static func buildHerbalistShaman() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 62, sizeY: 60, sizeZ: 82)
        let dx: Float = 4.0, dy: Float = 2.0
        let cx: Float = 27.0 + dx, cy: Float = 27.0 + dy
        let robeRamp = PainterlyRamp([0x362C42, 0x524461, 0x736180, 0x9988A1])
        let linenRamp = PainterlyRamp([0x9B8D7A, 0xBDB09B, 0xDDD3C0, 0xEFE8DA])
        let skinRamp = PainterlyRamp([0x51614C, 0x6D7F63, 0x8C9C7E])
        let antlerRamp = PainterlyRamp([0x7E705D, 0xB0A28A, 0xDDD3BE, 0xF0EADE])
        let sage = PainterlyRamp([0x49664A, 0x6D8D69, 0x95B08B])
        let blush = PainterlyRamp([0xB87384, 0xDBA0AC, 0xF0D2D6])
        let moonLantern = VoxelCell(hex: 0xF4E29C, material: .emissive)
        let potionCyan = VoxelCell(hex: 0x9CF0E8, material: .emissive)
        let brass = VoxelCell(hex: 0xCFA856, material: .metal)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 5.8, cy, 23.0), SIMD3(cx + sx * 6.8, cy - 1.5, 11.0), SIMD3(cx + sx * 6.5, cy - 3.5, 2.2)], radii: [4.6, 5.0, 5.4]) { x, y, z, t in
                    t > 0.78 ? brass : robeRamp.sample(tone: 0.42 + t * 0.25, x: x, y: y, z: z, seed: 2)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 21.0), radii: SIMD3(11.8, 9.8, 6.2)) { x, y, z, _ in
                z <= 17 ? brass : robeRamp.sample(tone: 0.46 + Float(z - 16) * 0.03, x: x, y: y, z: z, seed: 4)
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 29.0), radii: SIMD3(10.8, 8.8, 12.6)) { x, y, z, _ in
                Float(y) < cy - 6.0 ? linenRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 3)
                                    : robeRamp.sample(tone: 0.48 + Float(z) * 0.01, x: x, y: y, z: z, seed: 4)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSphere(cx: cx + sx * 9.8, cy: cy - 5.5, cz: 25.5, rx: 2.0, ry: 2.0, rz: 2.3) { _, _, _, _ in sx < 0 ? potionCyan : moonLantern }
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 0.5, 37.8), radii: SIMD3(13.2, 10.6, 4.6)) { x, y, z, _ in
                sage.sample(tone: 0.52 + Float(z - 34) * 0.08, x: x, y: y, z: z, seed: 5, material: .foliage)
            }
            g.fillBox(xRange: Int(cx - 2)...Int(cx + 2), yRange: Int(cy - 10)...Int(cy - 8), zRange: 25...28, brass)
        }
        g.withBone(.cape) { g in
            g.fillTrianglePlate(a: SIMD3(cx - 9, cy + 7, 38), b: SIMD3(cx + 9, cy + 7, 38), c: SIMD3(cx, cy + 23, 9), thickness: 1.5) { x, y, z, _, v in
                v > 0.78 ? linenRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 6)
                         : robeRamp.sample(tone: 0.58 - v * 0.35, x: x, y: y, z: z, seed: 7)
            }
        }
        g.withBone(.leftArm) { g in
            g.fillSweptCurve(points: [SIMD3(cx - 9.5, cy - 0.5, 36.8), SIMD3(cx - 16.8, cy - 4.6, 30.8), SIMD3(cx - 18.2, cy - 10.6, 31.8)], radii: [3.6, 3.0, 2.2]) { x, y, z, t in
                t > 0.72 ? skinRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 8) : robeRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 9)
            }
            g.fillSphere(cx: cx - 18.2, cy: cy - 12.2, cz: 33.2, rx: 2.6, ry: 2.6, rz: 2.6) { x, y, z, _ in blush.sample(tone: 0.78, x: x, y: y, z: z, seed: 10) }
        }
        g.withBone(.rightArm) { g in
            g.fillSweptCurve(points: [SIMD3(cx + 9.5, cy - 0.5, 36.8), SIMD3(cx + 15.8, cy - 5.0, 32.6), SIMD3(cx + 16.2, cy - 10.4, 31.6)], radii: [3.6, 3.0, 2.2]) { x, y, z, t in
                t > 0.72 ? skinRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 11) : robeRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 12)
            }
            // Tall crooked moon-lantern shepherd totem staff soaring to z=79!
            g.fillSweptCurve(
                points: [SIMD3(cx + 16.2, cy - 10.2, 7.0), SIMD3(cx + 17.0, cy - 11.0, 32.0), SIMD3(cx + 16.0, cy - 11.8, 63.0), SIMD3(cx + 16.0, cy - 17.8, 77.5), SIMD3(cx + 16.0, cy - 22.0, 70.5)],
                radii: [1.6, 1.5, 1.4, 1.3, 1.0]
            ) { x, y, z, _ in antlerRamp.sample(tone: 0.32, x: x, y: y, z: z, seed: 13) }
            g.fillSphere(cx: cx + 16.0, cy: cy - 22.0, cz: 65.4, rx: 3.1, ry: 3.1, rz: 3.5) { _, _, _, _ in moonLantern }
            g.fillSphere(cx: cx + 16.0, cy: cy - 22.0, cz: 69.2, rx: 2.0, ry: 2.0, rz: 1.2) { _, _, _, _ in brass }
            g.fillSpireBlade(from: SIMD3(cx + 16.0, cy - 15.6, 72.5), to: SIMD3(cx + 16.0, cy - 13.8, 60.5), widthVec: SIMD3(1, 0, 0), thickness: 1.0, rStart: 1.8, rEnd: 0.4) { _, _, _, _, _ in potionCyan }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 0.8, 45.4), radii: SIMD3(7.8, 7.6, 7.0)) { x, y, z, _ in
                skinRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 14)
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 7.4, 46.6), radii: SIMD3(8.0, 2.8, 5.6)) { x, y, z, _ in
                antlerRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 15)
            }
            sculptEye(&g, at: SIMD3(cx - 3.8, cy - 9.8, 46.6), frontIsPosY: false, irisHex: 0xF4E29C, socketRadius: 1.45, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 3.8, cy - 9.8, 46.6), frontIsPosY: false, irisHex: 0xF4E29C, socketRadius: 1.45, emissiveIris: true)
            // Dramatic wide branching stag-antler crown towering to z=78 with glowing rune talismans!
            for sx in [-1.0 as Float, 1.0] {
                let a0 = SIMD3<Float>(cx + sx * 5.2, cy - 1.8, 50.0)
                let a1 = SIMD3<Float>(cx + sx * 17.5, cy + 1.4, 62.0)
                let a2 = SIMD3<Float>(cx + sx * 25.0, cy + 3.2, 77.5)
                g.fillSweptCurve(points: [a0, a1, a2], radii: [1.9, 1.4, 0.55]) { x, y, z, t in
                    antlerRamp.sample(tone: 0.55 + t * 0.4, x: x, y: y, z: z, seed: 16)
                }
                let b0 = SIMD3<Float>(cx + sx * 13.5, cy, 58.0)
                let b1 = SIMD3<Float>(cx + sx * 15.8, cy - 5.5, 72.5)
                g.fillSweptCurve(points: [b0, b1], radii: [1.2, 0.45]) { x, y, z, _ in
                    antlerRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 17)
                }
                let c0 = SIMD3<Float>(cx + sx * 19.5, cy + 1.8, 65.5)
                let c1 = SIMD3<Float>(cx + sx * 23.8, cy - 2.0, 74.0)
                g.fillSweptCurve(points: [c0, c1], radii: [1.0, 0.45]) { x, y, z, _ in
                    antlerRamp.sample(tone: 0.82, x: x, y: y, z: z, seed: 20)
                }
                g.fillSphere(cx: cx + sx * 9.5, cy: cy - 3.4, cz: 53.2, rx: 2.5, ry: 2.5, rz: 2.2) { x, y, z, _ in blush.sample(tone: 0.78, x: x, y: y, z: z, seed: 18) }
                g.fillSphere(cx: cx + sx * 19.0, cy: cy + 1.0, cz: 58.0, rx: 1.3, ry: 1.3, rz: 1.7) { _, _, _, _ in potionCyan }
            }
            g.fillSphere(cx: cx, cy: cy - 3.4, cz: 54.0, rx: 2.8, ry: 2.2, rz: 2.4) { x, y, z, _ in linenRamp.sample(tone: 0.85, x: x, y: y, z: z, seed: 19) }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x3D3954, strength: 0.34, mottle: 0.12, seed: 110)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 10. 灰烬火蜥蜴 -> Basalt-Armored Copper Salamander Drake (50×76×46, 0.25, Mode 4, front +Y)
    private static func buildCopperSalamander() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 50, sizeY: 76, sizeZ: 46)
        let scaleRamp = PainterlyRamp([0x362224, 0x64382C, 0x995838, 0xC47E4C, 0xE0A86C, 0xF2D4A0])
        let basaltRamp = PainterlyRamp([0x25222C, 0x3C3644, 0x564D5A])
        let bellyRamp = PainterlyRamp([0x7D5F49, 0xA88869, 0xCFB38E, 0xE6D5B8])
        let copper = VoxelCell(hex: 0xD28E4C, material: .metal)
        let emberGold = VoxelCell(hex: 0xFFCE6A, material: .emissive)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(25 + sx * 7.4, 47.6, 13.8), SIMD3(25 + sx * 14.0, 50.0, 8.6), SIMD3(25 + sx * 14.8, 53.0, 1.8)], radii: [3.6, 2.7, 2.0]) { x, y, z, t in
                    scaleRamp.sample(tone: 0.42 + t * 0.22, x: x, y: y, z: z, seed: 2)
                }
            }
        }
        for (sx, lb) in [(-1.0 as Float, VoxelBone.hindLeft), (1.0, .hindRight)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(25 + sx * 7.4, 28.4, 13.8), SIMD3(25 + sx * 14.0, 25.2, 8.6), SIMD3(25 + sx * 14.8, 28.6, 1.8)], radii: [3.8, 2.8, 2.0]) { x, y, z, t in
                    scaleRamp.sample(tone: 0.38 + t * 0.22, x: x, y: y, z: z, seed: 3)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillSweptCurve(points: [SIMD3(25, 24.0, 15.2), SIMD3(25, 37.6, 17.0), SIMD3(25, 50.6, 19.0)], radii: [7.2, 8.8, 8.0]) { x, y, z, t in
                if z < 14 { return bellyRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 4) }
                if z > 21 && (Int(y) % 5 == 0) { return emberGold }
                if z > 20 && abs(x - 25) <= 5 { return basaltRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 5) }
                return scaleRamp.sample(tone: 0.45 + t * 0.28 + Float(z - 16) * 0.04, x: x, y: y, z: z, seed: 5)
            }
            for i in 0..<6 {
                let sy = 48.0 - Float(i) * 4.4
                g.fillSpireBlade(from: SIMD3(25, sy, 23.6), to: SIMD3(25, sy - 4.8, 34.4 - Float(i) * 0.8), widthVec: SIMD3(0, 1, 0), thickness: 1.4, rStart: 2.5, rEnd: 0.4) { x, y, z, t, _ in
                    t > 0.72 ? emberGold : (t > 0.42 ? copper : scaleRamp.sample(tone: 0.68 + t * 0.25, x: x, y: y, z: z, seed: 6 + i))
                }
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(25, 55.4, 20.4), radii: SIMD3(7.4, 8.4, 5.0)) { x, y, z, _ in
                scaleRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 11)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(25 + sx * 5.0, 51.4, 23.8), SIMD3(25 + sx * 8.6, 42.4, 31.4)], radii: [1.8, 0.55]) { _, _, _, t in
                    t > 0.7 ? emberGold : copper
                }
            }
            sculptEye(&g, at: SIMD3(20.6, 59.0, 21.8), frontIsPosY: true, irisHex: 0xFFDC7E, socketRadius: 1.35, emissiveIris: true)
            sculptEye(&g, at: SIMD3(29.4, 59.0, 21.8), frontIsPosY: true, irisHex: 0xFFDC7E, socketRadius: 1.35, emissiveIris: true)
        }
        g.withBone(.jaw) { g in
            g.fillCapsule(from: SIMD3(25, 54.4, 17.0), to: SIMD3(25, 63.2, 16.4), rStart: 3.8, rEnd: 1.9) { x, y, z, _ in
                bellyRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 12)
            }
        }
        g.withBone(.tail) { g in
            g.fillSweptCurve(points: [SIMD3(25, 24.5, 15.2), SIMD3(25, 13.0, 16.8), SIMD3(25, 4.8, 26.0), SIMD3(25, 10.2, 36.2)], radii: [5.8, 3.8, 2.4, 1.4]) { x, y, z, t in
                t > 0.72 ? emberGold : scaleRamp.sample(tone: 0.42 + t * 0.45, x: x, y: y, z: z, seed: 13)
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF7E4C8, coolShadowHex: 0x45354A, strength: 0.32, mottle: 0.13, seed: 111)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-25, -38, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 11. 影翼夜枭 -> Crescent-Winged Moonlight Barn-Owl (88×68×64, 0.25, Mode 12, front -Y)
    private static func buildVelvetBarnOwl() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 88, sizeY: 68, sizeZ: 64)
        let cx: Float = 44.0, cy: Float = 32.0
        let indigoRamp = PainterlyRamp([0x202542, 0x343D61, 0x525D82, 0x7984A4, 0xB2B9CC])
        let creamRamp = PainterlyRamp([0x998C7C, 0xBDB09E, 0xDBD0BE, 0xF2ECE2])
        let gold = VoxelCell(hex: 0xD4B05E, material: .metal)
        let starTip = VoxelCell(hex: 0xDCE8FF, material: .crystal)

        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 25.0), radii: SIMD3(10.8, 9.8, 12.6)) { x, y, z, _ in
                if Float(y) < cy - 6.0 {
                    let bar = (z / 3) % 2 == 0
                    return bar ? creamRamp.sample(tone: 0.74, x: x, y: y, z: z, seed: 2)
                               : indigoRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 3)
                }
                return indigoRamp.sample(tone: 0.42 + Float(z - 15) * 0.025, x: x, y: y, z: z, seed: 4)
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 2.0, 38.6), radii: SIMD3(9.8, 8.8, 8.4)) { x, y, z, _ in
                indigoRamp.sample(tone: 0.46 + Float(z - 32) * 0.03, x: x, y: y, z: z, seed: 5)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillRotatedEllipsoid(center: SIMD3(cx + sx * 3.5, cy - 9.4, 38.8), radii: SIMD3(4.3, 2.3, 4.9)) { x, y, z, _ in
                    creamRamp.sample(tone: 0.80, x: x, y: y, z: z, seed: 6)
                }
                // Tall dramatic horned ear-plumes reaching z=60!
                g.fillSpireBlade(from: SIMD3(cx + sx * 6.4, cy - 3.2, 43.4), to: SIMD3(cx + sx * 16.5, cy + 3.0, 60.0), widthVec: SIMD3(0, 1, 0), thickness: 1.6, rStart: 3.2, rEnd: 0.45) { x, y, z, t, _ in
                    t > 0.68 ? gold : indigoRamp.sample(tone: 0.35 + t * 0.3, x: x, y: y, z: z, seed: 7)
                }
            }
            g.fillSpireBlade(from: SIMD3(cx, cy - 11.0, 38.6), to: SIMD3(cx, cy - 16.8, 34.6), widthVec: SIMD3(0, 0, 1), thickness: 1.4, rStart: 2.0, rEnd: 0.4) { _, _, _, _, _ in gold }
            sculptEye(&g, at: SIMD3(cx - 3.8, cy - 11.8, 39.6), frontIsPosY: false, irisHex: 0xF5D278, socketRadius: 1.5, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 3.8, cy - 11.8, 39.6), frontIsPosY: false, irisHex: 0xF5D278, socketRadius: 1.5, emissiveIris: true)
        }
        // Dramatically wider swept crescent predatory wings spanning x=2..86, soaring to z=58!
        for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
            g.withBone(wb) { g in
                g.fillSweptCurve(
                    points: [SIMD3(cx + sx * 8.6, cy + 0.2, 31.0), SIMD3(cx + sx * 25.0, cy - 1.0, 46.0), SIMD3(cx + sx * 42.0, cy + 7.5, 57.5)],
                    radii: [3.4, 2.7, 1.3]
                ) { x, y, z, t in t > 0.72 ? gold : indigoRamp.sample(tone: 0.48 + t * 0.3, x: x, y: y, z: z, seed: 8) }
                g.fillFeatheredWing(
                    root: SIMD3(cx + sx * 8.6, cy + 0.2, 31.0),
                    elbow: SIMD3(cx + sx * 25.0, cy - 0.2, 45.2),
                    tip: SIMD3(cx + sx * 41.5, cy + 7.5, 56.5),
                    trailingBack: SIMD3(cx + sx * 16.5, cy + 18.0, 19.5),
                    thickness: 2.0,
                    featherCount: 10,
                    isMembrane: false
                ) { x, y, z, u, v in
                    if u > 0.84 && v > 0.48 { return starTip }
                    if v > 0.84 && Int(u * 10) % 2 == 0 { return gold }
                    return v < 0.38 ? indigoRamp.sample(tone: 0.52 - u * 0.12, x: x, y: y, z: z, seed: 8)
                                    : creamRamp.sample(tone: 0.65 - u * 0.25, x: x, y: y, z: z, seed: 9)
                }
            }
        }
        g.withBone(.tail) { g in
            for i in -2...2 {
                g.fillSpireBlade(from: SIMD3(cx + Float(i) * 2.4, cy + 8.6, 17.8), to: SIMD3(cx + Float(i) * 5.6, cy + 31.0, 7.6), widthVec: SIMD3(1, 0, 0), thickness: 1.1, rStart: 2.1, rEnd: 0.5) { x, y, z, t, _ in
                    t > 0.78 ? gold : indigoRamp.sample(tone: 0.48 - t * 0.15, x: x, y: y, z: z, seed: 10)
                }
            }
        }
        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 4.8, cy - 2.0, 15.0), SIMD3(cx + sx * 5.2, cy - 5.6, 7.2), SIMD3(cx + sx * 5.2, cy - 8.6, 2.0)], radii: [2.1, 1.4, 1.2]) { _, _, _, _ in
                    VoxelCell(hex: 0x2F3548, material: .metal)
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF0E6D2, coolShadowHex: 0x2B304A, strength: 0.32, mottle: 0.12, seed: 112)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.25)
    }

    // MARK: - 12. 石像守卫 -> Heavy Monolith Temple Automaton (66×62×80, 0.25, Mode 11, front -Y)
    private static func buildMossTempleGuardian() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 66, sizeY: 62, sizeZ: 80)
        let cx: Float = 33.0, cy: Float = 29.0
        let stoneRamp = PainterlyRamp([0x54514D, 0x767166, 0x9B9485, 0xBFB7A4, 0xDED6C3])
        let mossRamp = PainterlyRamp([0x3A543D, 0x5B7A54, 0x7E9C6F, 0xA8BA90])
        let brass = VoxelCell(hex: 0xCFA856, material: .metal)
        let opal = VoxelCell(hex: 0x8CEBE2, material: .emissive)
        let blossom = VoxelCell(hex: 0xEAC0CA)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 7.6, cy, 23.0), SIMD3(cx + sx * 8.6, cy - 1.0, 11.4), SIMD3(cx + sx * 8.2, cy - 2.0, 2.5)], radii: [5.4, 4.8, 4.6]) { x, y, z, t in
                    (z % 6 == 0) ? brass : stoneRamp.sample(tone: 0.42 + t * 0.22, x: x, y: y, z: z, seed: 2)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 20.6), radii: SIMD3(12.2, 9.2, 5.2)) { x, y, z, _ in
                (z == 19 || z == 20) ? brass : stoneRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 3)
            }
            g.fillBox(xRange: Int(cx - 5)...Int(cx + 5), yRange: Int(cy - 10)...Int(cy - 7), zRange: 14...23, stoneRamp.sample(tone: 0.56, x: Int(cx), y: Int(cy - 9), z: 18, seed: 4))
            g.fillBox(xRange: Int(cx - 1)...Int(cx + 1), yRange: Int(cy - 10)...Int(cy - 10), zRange: 16...21, opal)
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 31.8), radii: SIMD3(14.8, 10.6, 13.0)) { x, y, z, _ in
                if z >= 38 { return mossRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 3, material: .foliage) }
                if z == 29 && abs(Float(x) - cx) > 4 { return opal }
                return stoneRamp.sample(tone: 0.48 + Float(z - 20) * 0.015, x: x, y: y, z: z, seed: 4)
            }
            g.carveEllipsoid(center: SIMD3(cx, cy - 9.0, 31.8), radii: SIMD3(5.2, 4.0, 5.8))
            g.fillSpireBlade(from: SIMD3(cx, cy - 8.4, 26.2), to: SIMD3(cx, cy - 8.4, 38.0), widthVec: SIMD3(1, 0, 0), thickness: 2.5, rStart: 3.8, rEnd: 0.6) { _, _, _, _, _ in opal }
            g.fillCapsule(from: SIMD3(cx - 10, cy - 1, 21.5), to: SIMD3(cx + 10, cy - 1, 21.5), rStart: 2.0, rEnd: 2.0) { _, _, _, _ in brass }
        }
        // Oversized heavy monolith fists & wider glowing shoulder monoliths!
        for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
            g.withBone(ab) { g in
                g.fillRotatedEllipsoid(center: SIMD3(cx + sx * 17.5, cy - 0.8, 39.2), radii: SIMD3(8.4, 8.2, 6.8), rotY: sx * 0.25) { x, y, z, _ in
                    z >= 41 ? mossRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 5, material: .foliage)
                            : stoneRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 6)
                }
                g.fillSpireBlade(from: SIMD3(cx + sx * 19.5, cy - 0.5, 43.0), to: SIMD3(cx + sx * 24.0, cy + 2.0, 55.5), widthVec: SIMD3(0, 1, 0), thickness: 1.8, rStart: 2.8, rEnd: 0.5) { _, _, _, t, _ in t > 0.45 ? opal : brass }
                if sx < 0 { g.fillSphere(cx: cx - 15.0, cy: cy - 4.0, cz: 45.2, rx: 1.9, ry: 1.9, rz: 1.6) { _, _, _, _ in blossom } }
                g.fillSweptCurve(points: [SIMD3(cx + sx * 16.5, cy - 0.8, 35.8), SIMD3(cx + sx * 21.8, cy - 4.5, 24.6), SIMD3(cx + sx * 22.0, cy - 10.0, 12.6)], radii: [4.8, 5.4, 7.4]) { x, y, z, t in
                    (t > 0.42 && t < 0.54) ? opal : (t > 0.76 ? brass : stoneRamp.sample(tone: 0.52 - t * 0.15, x: x, y: y, z: z, seed: 7))
                }
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 1.0, 48.2), radii: SIMD3(7.2, 6.2, 8.0)) { x, y, z, _ in
                stoneRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 8)
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 1.0, 54.0), radii: SIMD3(8.2, 6.6, 2.4)) { x, y, z, _ in
                mossRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 9, material: .foliage)
            }
            // Taller brass temple spire reaching z=74!
            g.fillSpireBlade(from: SIMD3(cx, cy - 0.8, 54.2), to: SIMD3(cx, cy + 0.8, 74.0), widthVec: SIMD3(1, 0, 0), thickness: 1.9, rStart: 3.1, rEnd: 0.45) { _, _, _, t, _ in t > 0.72 ? opal : brass }
            sculptEye(&g, at: SIMD3(cx - 3.2, cy - 6.6, 48.6), frontIsPosY: false, irisHex: 0x9CF5EC, socketRadius: 1.5, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 3.2, cy - 6.6, 48.6), frontIsPosY: false, irisHex: 0x9CF5EC, socketRadius: 1.5, emissiveIris: true)
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF2E6CD, coolShadowHex: 0x454959, strength: 0.36, mottle: 0.14, seed: 113)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 13. 符文铠甲兵 -> Gothic Steel & Tarnished-Gold Rune Knight (66×62×86, 0.25, Mode 11, front -Y)
    private static func buildGothicRuneKnight() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 66, sizeY: 62, sizeZ: 86)
        let cx: Float = 33.0, cy: Float = 29.0
        let armorRamp = PainterlyRamp([0x2B3347, 0x47546C, 0x6D7B94, 0x9BA6B8, 0xCDD4DC])
        let cloakRamp = PainterlyRamp([0x222C44, 0x364468, 0x4F6186])
        let brass = VoxelCell(hex: 0xD2AC58, material: .metal)
        let frostBlade = PainterlyRamp([0x7E96AB, 0xA8C4D8, 0xD6E8F2, 0xF2F9FF])
        let runeGlow = VoxelCell(hex: 0x96EEFF, material: .emissive)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 6.2, cy, 24.0), SIMD3(cx + sx * 7.2, cy - 1.6, 11.4), SIMD3(cx + sx * 6.8, cy - 2.2, 2.2)], radii: [4.5, 3.3, 3.0]) { x, y, z, t in
                    (z % 6 == 0) ? brass : armorRamp.sample(tone: 0.42 + t * 0.22, x: x, y: y, z: z, seed: 2, material: .metal)
                }
                g.fillCapsule(from: SIMD3(cx + sx * 6.8, cy - 2.2, 2.0), to: SIMD3(cx + sx * 7.4, cy - 8.4, 1.8), rStart: 2.5, rEnd: 1.6) { x, y, z, _ in
                    armorRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 3, material: .metal)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 21.2), radii: SIMD3(11.6, 8.6, 5.4)) { x, y, z, _ in
                (z == 21 || z == 22) ? brass : armorRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 3, material: .metal)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillBox(xRange: Int(cx + sx * 8 - 3)...Int(cx + sx * 8 + 3), yRange: Int(cy - 8)...Int(cy + 7), zRange: 15...22) { _, _, z in
                    z == 15 ? brass : armorRamp.sample(tone: 0.54, x: Int(cx), y: Int(cy - 1), z: z, seed: 4, material: .metal)
                }
            }
            g.fillBox(xRange: Int(cx - 4)...Int(cx + 4), yRange: Int(cy - 10)...Int(cy - 8), zRange: 13...24) { x, _, z in
                (x == Int(cx - 4) || x == Int(cx + 4) || z == 13) ? brass : cloakRamp.sample(tone: 0.62, x: x, y: Int(cy - 9), z: z, seed: 5)
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 31.4), radii: SIMD3(11.0, 8.4, 11.6)) { x, y, z, _ in
                if Float(y) < cy - 7.0 && abs(Float(x) - cx) <= 1 && z >= 24 && z <= 36 { return runeGlow }
                if Float(y) < cy - 7.0 && abs(Float(x) - cx) == 2 && z >= 24 && z <= 36 { return brass }
                return armorRamp.sample(tone: 0.52 + Float(z - 22) * 0.02, x: x, y: y, z: z, seed: 4, material: .metal)
            }
            g.fillCapsule(from: SIMD3(cx - 9.5, cy - 0.5, 21.8), to: SIMD3(cx + 9.5, cy - 0.5, 21.8), rStart: 1.7, rEnd: 1.7) { _, _, _, _ in brass }
        }
        g.withBone(.cape) { g in
            g.fillTrianglePlate(a: SIMD3(cx - 9, cy + 6, 39), b: SIMD3(cx + 9, cy + 6, 39), c: SIMD3(cx, cy + 25, 7), thickness: 1.6) { x, y, z, _, v in
                v > 0.78 ? brass : cloakRamp.sample(tone: 0.65 - v * 0.4, x: x, y: y, z: z, seed: 5)
            }
        }
        g.withBone(.leftArm) { g in
            // Bigger flanged gothic pauldrons!
            g.fillRotatedEllipsoid(center: SIMD3(cx - 15.2, cy - 0.6, 39.2), radii: SIMD3(8.0, 7.6, 6.2), rotY: -0.35) { x, y, z, _ in
                z >= 42 ? brass : armorRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 6, material: .metal)
            }
            g.fillSweptCurve(points: [SIMD3(cx - 14.4, cy - 0.6, 36.0), SIMD3(cx - 19.4, cy - 4.6, 27.2), SIMD3(cx - 18.6, cy - 10.0, 23.4)], radii: [3.6, 3.0, 2.8]) { x, y, z, _ in
                armorRamp.sample(tone: 0.46, x: x, y: y, z: z, seed: 7, material: .metal)
            }
            // Oversized runic kite tower-shield!
            g.fillTrianglePlate(a: SIMD3(cx - 22.8, cy - 15.5, 43.0), b: SIMD3(cx - 22.8, cy - 2.0, 43.0), c: SIMD3(cx - 22.8, cy - 8.8, 12.0), thickness: 1.8) { x, y, z, u, v in
                (u < 0.14 || v < 0.14 || u + v > 0.88) ? brass : cloakRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 8)
            }
            g.fillSphere(cx: cx - 24.4, cy: cy - 8.8, cz: 31.0, rx: 1.6, ry: 1.8, rz: 2.8) { _, _, _, _ in runeGlow }
        }
        g.withBone(.rightArm) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx + 15.2, cy - 0.6, 39.2), radii: SIMD3(8.0, 7.6, 6.2), rotY: 0.35) { x, y, z, _ in
                z >= 42 ? brass : armorRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 9, material: .metal)
            }
            g.fillSweptCurve(points: [SIMD3(cx + 14.4, cy - 0.6, 36.0), SIMD3(cx + 17.6, cy - 4.4, 28.4), SIMD3(cx + 17.0, cy - 9.6, 24.0)], radii: [3.6, 3.0, 2.8]) { x, y, z, _ in
                armorRamp.sample(tone: 0.46, x: x, y: y, z: z, seed: 10, material: .metal)
            }
            // Colossal runic claymore greatsword soaring to z=84 (Y-Z plane, cutting edge facing -Y!)
            g.fillCapsule(from: SIMD3(cx + 17.0, cy - 9.6, 14.0), to: SIMD3(cx + 17.0, cy - 9.6, 25.0), rStart: 1.2, rEnd: 1.2) { _, _, _, _ in brass }
            g.fillCapsule(from: SIMD3(cx + 17.0, cy - 17.5, 25.8), to: SIMD3(cx + 17.0, cy - 1.8, 25.8), rStart: 1.6, rEnd: 1.6) { _, _, _, _ in brass }
            g.fillSpireBlade(from: SIMD3(cx + 17.0, cy - 10.0, 26.8), to: SIMD3(cx + 17.0, cy - 13.6, 84.0), widthVec: SIMD3(0, -1, 0), thickness: 1.7, rStart: 4.6, rEnd: 0.55) { x, y, z, t, e in
                (e < 0.22 && t > 0.10 && t < 0.84) ? runeGlow : frostBlade.sample(tone: 0.35 + e * 0.55 + t * 0.12, x: x, y: y, z: z, seed: 11, material: .metal)
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 0.4, 48.2), radii: SIMD3(7.6, 7.8, 8.4)) { x, y, z, _ in
                armorRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 12, material: .metal)
            }
            g.fillBox(xRange: Int(cx - 5)...Int(cx + 5), yRange: Int(cy - 8)...Int(cy - 7), zRange: 46...48, VoxelCell(hex: 0x1A1F2E))
            g.fillBox(xRange: Int(cx - 4)...Int(cx - 2), yRange: Int(cy - 8)...Int(cy - 8), zRange: 47...47, runeGlow)
            g.fillBox(xRange: Int(cx + 2)...Int(cx + 4), yRange: Int(cy - 8)...Int(cy - 8), zRange: 47...47, runeGlow)
            g.fillSpireBlade(from: SIMD3(cx, cy - 0.5, 55.2), to: SIMD3(cx, cy + 9.0, 68.0), widthVec: SIMD3(0, 1, 0), thickness: 1.6, rStart: 3.4, rEnd: 0.5) { _, _, _, _, _ in cloakRamp.sample(tone: 0.65, x: Int(cx), y: Int(cy + 1), z: 58, seed: 13) }
            // Dramatically taller sweeping horned helm reaching z=80!
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(cx + sx * 6.6, cy - 0.4, 52.8), SIMD3(cx + sx * 16.5, cy - 1.2, 62.5), SIMD3(cx + sx * 12.6, cy - 7.0, 80.0)], radii: [2.5, 1.7, 0.6]) { _, _, _, _ in brass }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xEFEAE0, coolShadowHex: 0x2F3954, strength: 0.34, mottle: 0.11, seed: 114)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.25, skipBottomFaceAtZ0: true)
    }

    // MARK: - 14. 晶核魔像 -> Juggernaut Amethyst & Seafoam-Opal Quartz Colossus (96×82×102, 0.3125 = 3.2×, Mode 3, front -Y)
    private static func buildAmethystQuartzGolem() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 96, sizeY: 82, sizeZ: 102)
        let cx: Float = 48.0, cy: Float = 36.0
        let stoneRamp = PainterlyRamp([0x4C494E, 0x6E6967, 0x938C82, 0xBBB3A4, 0xDCD4C5])
        let mossRamp = PainterlyRamp([0x3A543D, 0x5C7856, 0x809D72, 0xA8BA90])
        let amethystRamp = PainterlyRamp([0x5A3A8C, 0x885CC4, 0xB88CE8, 0xE2C4FF])
        let opalRamp = PainterlyRamp([0x38949A, 0x5AC4C2, 0x98E8E2, 0xDCFAF8])
        let runeGlow = VoxelCell(hex: 0x88F4EE, material: .emissive)
        let brass = VoxelCell(hex: 0xCFA856, material: .metal)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 12.2, cy, 27.5), SIMD3(cx + sx * 14.6, cy - 1.2, 13.0), SIMD3(cx + sx * 13.6, cy - 2.2, 3.2)], radii: [8.4, 7.2, 7.0]) { x, y, z, t in
                    (z % 8 == 0) ? brass : stoneRamp.sample(tone: 0.40 + t * 0.28, x: x, y: y, z: z, seed: 2)
                }
                g.fillRotatedEllipsoid(center: SIMD3(cx + sx * 14.0, cy - 5.4, 3.6), radii: SIMD3(8.2, 9.8, 4.2)) { x, y, z, _ in
                    stoneRamp.sample(tone: 0.36, x: x, y: y, z: z, seed: 3)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 24.5), radii: SIMD3(19.0, 13.8, 7.2)) { x, y, z, _ in
                z == 23 || z == 24 ? brass : stoneRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 3)
            }
            g.fillBox(xRange: Int(cx - 7)...Int(cx + 7), yRange: Int(cy - 14)...Int(cy - 10), zRange: 17...26) { _, _, z in z == 20 ? runeGlow : stoneRamp.sample(tone: 0.54, x: Int(cx), y: Int(cy - 12), z: z, seed: 4) }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 43.4), radii: SIMD3(22.4, 15.8, 19.4), rotX: 0.14) { x, y, z, _ in
                if z >= 53 { return mossRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 4, material: .foliage) }
                if (x + z) % 13 == 0 && Float(y) < cy - 5.0 && z > 30 && z < 48 { return runeGlow }
                return stoneRamp.sample(tone: 0.45 + Float(z - 25) * 0.015, x: x, y: y, z: z, seed: 5)
            }
            g.carveEllipsoid(center: SIMD3(cx, cy - 13.6, 42.8), radii: SIMD3(9.4, 6.4, 10.6))
            // Protruding jagged chest geode core bursting outward!
            g.fillSpireBlade(from: SIMD3(cx, cy - 11.4, 31.5), to: SIMD3(cx, cy - 18.8, 54.0), widthVec: SIMD3(1, 0, 0), thickness: 4.8, rStart: 7.4, rEnd: 0.9) { x, y, z, t, _ in
                t > 0.42 && t < 0.72 ? runeGlow : opalRamp.sample(tone: 0.35 + t * 0.6, x: x, y: y, z: z, seed: 6, material: .crystal)
            }
            g.fillCapsule(from: SIMD3(cx - 15.0, cy, 26.5), to: SIMD3(cx + 15.0, cy, 26.5), rStart: 3.0, rEnd: 3.0) { _, _, _, _ in brass }
        }
        // Explosive cathedral-organ back crystal spires flaring wildly to x=5..91, z=99!
        g.withBone(.crest) { g in
            let spires: [(SIMD3<Float>, SIMD3<Float>, Float, Bool)] = [
                (SIMD3(cx, cy + 3, 54), SIMD3(cx, cy + 16, 99), 6.2, true),
                (SIMD3(cx - 10, cy + 3, 51), SIMD3(cx - 29, cy + 14, 92), 5.2, false),
                (SIMD3(cx + 10, cy + 3, 51), SIMD3(cx + 30, cy + 14, 94), 5.4, false),
                (SIMD3(cx - 18, cy, 48), SIMD3(cx - 42, cy + 8, 82), 4.2, true),
                (SIMD3(cx + 18, cy, 48), SIMD3(cx + 42, cy + 8, 84), 4.4, true),
                (SIMD3(cx - 7, cy + 7, 50), SIMD3(cx - 20, cy + 25, 86), 3.8, false),
                (SIMD3(cx + 7, cy + 7, 50), SIMD3(cx + 21, cy + 25, 87), 4.0, true),
                (SIMD3(cx - 14, cy + 8, 49), SIMD3(cx - 33, cy + 20, 74), 3.2, true),
                (SIMD3(cx + 14, cy + 8, 49), SIMD3(cx + 34, cy + 20, 76), 3.4, false)
            ]
            for (idx, sp) in spires.enumerated() {
                g.fillSpireBlade(from: sp.0, to: sp.1, widthVec: SIMD3(0, 1, 0), thickness: sp.2 * 0.72, rStart: sp.2, rEnd: 0.55) { x, y, z, t, _ in
                    sp.3 ? opalRamp.sample(tone: 0.32 + t * 0.65, x: x, y: y, z: z, seed: 10 + idx, material: .crystal)
                         : amethystRamp.sample(tone: 0.32 + t * 0.65, x: x, y: y, z: z, seed: 10 + idx, material: .crystal)
                }
            }
        }
        // Hyper-exaggerated gorilla-juggernaut boulder fists (r=11.4!) with crystal knuckle spikes!
        for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
            g.withBone(ab) { g in
                g.fillRotatedEllipsoid(center: SIMD3(cx + sx * 22.8, cy - 0.8, 50.8), radii: SIMD3(10.8, 11.0, 9.0), rotY: sx * 0.32) { x, y, z, _ in
                    z >= 54 ? mossRamp.sample(tone: 0.64, x: x, y: y, z: z, seed: 15, material: .foliage)
                            : stoneRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 16)
                }
                g.fillSpireBlade(from: SIMD3(cx + sx * 25, cy - 1, 53), to: SIMD3(cx + sx * 42, cy + 5, 84), widthVec: SIMD3(0, 1, 0), thickness: 3.2, rStart: 5.0, rEnd: 0.65) { x, y, z, t, _ in
                    sx > 0 ? amethystRamp.sample(tone: 0.38 + t * 0.6, x: x, y: y, z: z, seed: 17, material: .crystal)
                           : opalRamp.sample(tone: 0.38 + t * 0.6, x: x, y: y, z: z, seed: 17, material: .crystal)
                }
                g.fillSweptCurve(points: [SIMD3(cx + sx * 23.8, cy - 0.8, 47.0), SIMD3(cx + sx * 31.6, cy - 6.6, 30.8), SIMD3(cx + sx * 31.6, cy - 13.0, 15.0)], radii: [6.6, 8.2, 11.4]) { x, y, z, t in
                    (t > 0.72) ? brass : ((t > 0.44 && t < 0.54) ? runeGlow : stoneRamp.sample(tone: 0.48 - t * 0.14, x: x, y: y, z: z, seed: 18))
                }
                // Crystal knuckle spikes bursting off giant fists!
                for ki in -1...1 {
                    g.fillSpireBlade(
                        from: SIMD3(cx + sx * (33.0 + Float(ki) * 2.0), cy - 19.0, 15.5 + Float(ki) * 3.8),
                        to: SIMD3(cx + sx * (38.0 + Float(ki) * 2.5), cy - 28.0, 16.5 + Float(ki) * 5.2),
                        widthVec: SIMD3(0, 0, 1), thickness: 1.8, rStart: 2.8, rEnd: 0.5
                    ) { x, y, z, t, _ in
                        sx > 0 ? amethystRamp.sample(tone: 0.45 + t * 0.55, x: x, y: y, z: z, seed: 22 + ki, material: .crystal)
                               : opalRamp.sample(tone: 0.45 + t * 0.55, x: x, y: y, z: z, seed: 22 + ki, material: .crystal)
                    }
                }
            }
        }
        g.withBone(.head) { g in
            g.fillSpireBlade(from: SIMD3(cx, cy - 4.0, 53.5), to: SIMD3(cx, cy - 6.0, 70.5), widthVec: SIMD3(1, 0, 0), thickness: 6.8, rStart: 9.4, rEnd: 4.4) { x, y, z, _, _ in
                z > 66 ? mossRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 19, material: .foliage)
                       : stoneRamp.sample(tone: 0.60, x: x, y: y, z: z, seed: 19)
            }
            sculptEye(&g, at: SIMD3(cx - 3.6, cy - 11.6, 61.2), frontIsPosY: false, irisHex: 0x98FAF2, socketRadius: 2.0, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 3.6, cy - 11.6, 61.2), frontIsPosY: false, irisHex: 0x98FAF2, socketRadius: 2.0, emissiveIris: true)
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EBDA, coolShadowHex: 0x4A4763, strength: 0.34, mottle: 0.13, seed: 115)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: true)
    }

    // MARK: - 16. 巨冠菇王 -> Grand Parasol Myconid Monarch (92×84×98, 0.3125 = 3.2×, Mode 3, front -Y)
    private static func buildMyconidMonarch() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 92, sizeY: 84, sizeZ: 98)
        let cx: Float = 46.0, cy: Float = 38.0
        let stemRamp = PainterlyRamp([0x8C7E6C, 0xB0A08B, 0xCEC0AA, 0xE5DAC5, 0xF4EEE2])
        let capRamp = PainterlyRamp([0x592632, 0x823E44, 0xAA5A56, 0xC88072, 0xDEAE9A, 0xF0DFD0])
        let robeRamp = PainterlyRamp([0x302238, 0x4A3656, 0x6A5076])
        let brass = VoxelCell(hex: 0xD6AE56, material: .metal)
        let gillGlow = VoxelCell(hex: 0xFFDF8C, material: .emissive)
        let blossom = PainterlyRamp([0xC27E90, 0xE0A8B3, 0xF4D8DC])
        let ermine = VoxelCell(hex: 0xF4EFE6)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 10.2, cy, 27.5), SIMD3(cx + sx * 13.8, cy - 2.4, 12.6), SIMD3(cx + sx * 14.8, cy - 7.8, 2.5)], radii: [7.4, 5.8, 4.6]) { x, y, z, t in
                    stemRamp.sample(tone: 0.48 + t * 0.25, x: x, y: y, z: z, seed: 2)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 25.0), radii: SIMD3(19.6, 16.4, 6.2)) { x, y, z, _ in
                z <= 22 ? brass : robeRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 4)
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 38.6), radii: SIMD3(17.2, 14.6, 15.8)) { x, y, z, _ in
                let flute = sin(atan2(Float(y) - cy, Float(x) - cx) * 10.0) * 0.12
                return stemRamp.sample(tone: 0.56 + flute, x: x, y: y, z: z, seed: 3)
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 0.6, 44.6), radii: SIMD3(18.6, 15.2, 3.2)) { x, y, z, _ in
                Float(z) >= 45 ? ermine : robeRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 5)
            }
            sculptEye(&g, at: SIMD3(cx - 6.2, cy - 13.0, 41.2), frontIsPosY: false, irisHex: 0xFFE088, socketRadius: 2.1, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 6.2, cy - 13.0, 41.2), frontIsPosY: false, irisHex: 0xFFE088, socketRadius: 2.1, emissiveIris: true)
        }
        g.withBone(.cape) { g in
            g.fillTrianglePlate(a: SIMD3(cx - 16, cy + 10, 46), b: SIMD3(cx + 16, cy + 10, 46), c: SIMD3(cx, cy + 32, 7), thickness: 2.2) { x, y, z, _, v in
                v > 0.84 ? ermine : (v > 0.74 ? brass : robeRamp.sample(tone: 0.65 - v * 0.35, x: x, y: y, z: z, seed: 5))
            }
        }
        g.withBone(.leftArm) { g in
            g.fillSweptCurve(points: [SIMD3(cx - 16.4, cy - 1.0, 42.6), SIMD3(cx - 26.6, cy - 7.0, 31.8), SIMD3(cx - 28.0, cy - 14.0, 21.2)], radii: [5.4, 4.8, 4.6]) { x, y, z, t in
                stemRamp.sample(tone: 0.62 - t * 0.2, x: x, y: y, z: z, seed: 6)
            }
        }
        g.withBone(.rightArm) { g in
            g.fillSweptCurve(points: [SIMD3(cx + 16.4, cy - 1.0, 42.6), SIMD3(cx + 25.4, cy - 7.0, 34.4), SIMD3(cx + 24.4, cy - 13.6, 26.2)], radii: [5.4, 4.8, 4.6]) { x, y, z, t in
                stemRamp.sample(tone: 0.62 - t * 0.2, x: x, y: y, z: z, seed: 7)
            }
            // Tall ornate glowing spore-lantern royal scepter soaring to z=93!
            g.fillSweptCurve(points: [SIMD3(cx + 24.4, cy - 13.6, 8.0), SIMD3(cx + 28.0, cy - 15.0, 46.0), SIMD3(cx + 28.5, cy - 17.5, 84.5)], radii: [2.4, 2.0, 1.7]) { x, y, z, _ in
                stemRamp.sample(tone: 0.30, x: x, y: y, z: z, seed: 8)
            }
            g.fillSphere(cx: cx + 28.5, cy: cy - 17.5, cz: 90.0, rx: 5.8, ry: 5.8, rz: 6.2) { _, _, _, _ in gillGlow }
            g.fillRotatedEllipsoid(center: SIMD3(cx + 28.5, cy - 17.5, 84.8), radii: SIMD3(6.2, 6.2, 1.9)) { _, _, _, _ in brass }
        }
        g.withBone(.head) { g in
            // Dramatically oversized sculptural wavy royal parasol cap!
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 56.5), radii: SIMD3(39.5, 36.0, 18.0), rotX: -0.06, rotY: 0.08) { x, y, z, d in
                let ang = atan2(Float(y) - cy, Float(x) - cx)
                let wave = sin(ang * 12.0) * 0.085
                if Float(z) < 47.6 + sin(ang * 6.0) * 2.4 || d > 0.96 + wave { return nil }
                let hTone = max(0.0, min(1.0, (Float(z) - 47.0) / 26.0))
                let fleck = VoxelGrid.valueNoise3D(Float(x) * 0.22, Float(y) * 0.22, Float(z) * 0.22, seed: 41)
                if fleck > 0.76 && hTone > 0.26 { return stemRamp.sample(tone: 0.86, x: x, y: y, z: z, seed: 42) }
                return capRamp.sample(tone: 0.92 - hTone * 0.65, x: x, y: y, z: z, seed: 11)
            }
            // 5 sprouting satellite baby mushrooms around the grand wavy rim!
            let minis: [(Float, Float, Float, Float)] = [
                (cx - 26.0, cy - 7.0, 62.5, 6.2),
                (cx + 25.0, cy + 4.0, 61.5, 5.8),
                (cx - 14.0, cy + 16.0, 66.0, 4.8),
                (cx + 15.0, cy - 16.0, 64.0, 4.5),
                (cx - 3.0, cy + 22.0, 65.0, 4.2)
            ]
            for (mx, my, mz, mr) in minis {
                g.fillCapsule(from: SIMD3(mx, my, mz - 5.0), to: SIMD3(mx, my, mz + 2.0), rStart: mr * 0.36, rEnd: mr * 0.26) { x, y, z, _ in stemRamp.sample(tone: 0.8, x: x, y: y, z: z, seed: 44) }
                g.fillRotatedEllipsoid(center: SIMD3(mx, my, mz + 2.4), radii: SIMD3(mr, mr, mr * 0.68)) { x, y, z, _ in capRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 45) }
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 48.0), radii: SIMD3(29.8, 27.6, 2.4)) { x, y, z, d in
                let ang = atan2(Float(y) - cy, Float(x) - cx)
                if d < 0.28 || sin(ang * 18.0) < 0.18 { return stemRamp.sample(tone: 0.7, x: x, y: y, z: z, seed: 12) }
                return gillGlow
            }
            // Towering baroque jeweled antique-brass crown reaching z=95!
            for i in 0..<8 {
                let a = Float(i) / 8.0 * Float.pi * 2.0
                g.fillSpireBlade(from: SIMD3(cx + cos(a) * 12.2, cy + sin(a) * 11.4, 67.5), to: SIMD3(cx + cos(a) * 15.8, cy + sin(a) * 14.8, 95.0), widthVec: SIMD3(-sin(a), cos(a), 0), thickness: 1.7, rStart: 3.8, rEnd: 0.6) { _, _, _, _, _ in brass }
                if i % 2 == 0 {
                    g.fillSphere(cx: cx + cos(a) * 14.6, cy: cy + sin(a) * 13.6, cz: 73.5, rx: 2.8, ry: 2.8, rz: 2.5) { x, y, z, _ in blossom.sample(tone: 0.78, x: x, y: y, z: z, seed: 13 + i) }
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x453C54, strength: 0.34, mottle: 0.13, seed: 116)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: true)
    }

    // MARK: - 17. 洞穴巨魔 -> Hulking Moss-Stone Highland Giant (94×82×100, 0.3125 = 3.2×, Mode 3, front -Y)
    private static func buildHighlandMossTroll() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 94, sizeY: 82, sizeZ: 100)
        let cx: Float = 47.0, cy: Float = 36.0
        let hideRamp = PainterlyRamp([0x3A4538, 0x56634D, 0x748063, 0x949D7B, 0xB8BA96])
        let mossRamp = PainterlyRamp([0x3D523D, 0x567051, 0x79916A, 0xA3B58A])
        let leatherRamp = PainterlyRamp([0x473324, 0x694C36, 0x8F6B4B])
        let ivory = PainterlyRamp([0xA89C8A, 0xD2C6B2, 0xF0E8DA])
        let iron = PainterlyRamp([0x3A414E, 0x5C6470, 0x828B96])
        let oak = PainterlyRamp([0x422F21, 0x63462F, 0x876242])
        let brass = VoxelCell(hex: 0xC9A052, material: .metal)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 12.2, cy, 27.5), SIMD3(cx + sx * 15.8, cy - 1.6, 12.8), SIMD3(cx + sx * 14.4, cy - 2.8, 3.2)], radii: [8.4, 7.4, 6.8]) { x, y, z, t in
                    hideRamp.sample(tone: 0.36 + t * 0.25, x: x, y: y, z: z, seed: 2)
                }
                g.fillRotatedEllipsoid(center: SIMD3(cx + sx * 14.8, cy - 6.6, 3.2), radii: SIMD3(8.2, 10.2, 4.0)) { x, y, z, _ in
                    hideRamp.sample(tone: 0.32, x: x, y: y, z: z, seed: 3)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 25.0), radii: SIMD3(19.8, 14.8, 7.4)) { x, y, z, _ in
                z <= 22 ? leatherRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 6)
                        : hideRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 5)
            }
            g.fillBox(xRange: Int(cx - 8)...Int(cx + 8), yRange: Int(cy - 14)...Int(cy - 10), zRange: 17...26) { _, _, z in
                z == 18 ? mossRamp.sample(tone: 0.55, x: Int(cx), y: Int(cy - 13), z: z, seed: 7, material: .foliage)
                        : leatherRamp.sample(tone: 0.50, x: Int(cx), y: Int(cy - 13), z: z, seed: 6)
            }
            // Enormous forward-slouched hunchback!
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy + 1.5, 47.6), radii: SIMD3(24.2, 18.8, 21.0), rotX: 0.28) { x, y, z, _ in
                z >= 57 ? mossRamp.sample(tone: 0.62, x: x, y: y, z: z, seed: 4, material: .foliage)
                        : hideRamp.sample(tone: 0.44 + Float(z - 28) * 0.014, x: x, y: y, z: z, seed: 5)
            }
            g.fillCapsule(from: SIMD3(cx - 15, cy - 1.0, 26.0), to: SIMD3(cx + 15, cy - 1.0, 26.0), rStart: 3.0, rEnd: 3.0) { x, y, z, _ in
                leatherRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 6)
            }
            g.fillBox(xRange: Int(cx - 3)...Int(cx + 3), yRange: Int(cy - 16)...Int(cy - 14), zRange: 24...28, brass)
            // Towering jagged ivory spine boulders up to z=84!
            for i in 0..<6 {
                let sy = cy + 3.0 + Float(i) * 4.4
                g.fillSpireBlade(from: SIMD3(cx, sy, 66.5 - Float(i) * 4.5), to: SIMD3(cx, sy + 10.5, 84.0 - Float(i) * 5.0), widthVec: SIMD3(0, 1, 0), thickness: 2.3, rStart: 3.8, rEnd: 0.5) { x, y, z, _, _ in
                    ivory.sample(tone: 0.72, x: x, y: y, z: z, seed: 7 + i)
                }
            }
        }
        g.withBone(.leftArm) { g in
            // Oversized rusted-iron spiked pauldron with 3 giant brass spikes reaching x=4!
            g.fillRotatedEllipsoid(center: SIMD3(cx - 26.0, cy - 2.0, 52.8), radii: SIMD3(12.2, 11.8, 9.6), rotY: -0.38) { x, y, z, _ in
                iron.sample(tone: 0.52, x: x, y: y, z: z, seed: 12, material: .metal)
            }
            for (syOff, tx, tz) in [(-4.0 as Float, cx - 42.5, 74.0 as Float), (0.0, cx - 43.0, 68.0), (5.0, cx - 39.5, 62.0)] {
                g.fillSpireBlade(from: SIMD3(cx - 31.0, cy - 1.5 + syOff, 56.0), to: SIMD3(tx, cy + syOff * 1.4, tz), widthVec: SIMD3(0, 1, 0), thickness: 2.2, rStart: 3.8, rEnd: 0.5) { _, _, _, _, _ in brass }
            }
            g.fillSweptCurve(points: [SIMD3(cx - 25.0, cy - 2.0, 47.6), SIMD3(cx - 32.0, cy - 8.6, 29.0), SIMD3(cx - 29.5, cy - 15.0, 15.0)], radii: [7.4, 7.6, 8.8]) { x, y, z, t in
                (t > 0.65 && t < 0.78) ? leatherRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 13)
                                       : hideRamp.sample(tone: 0.44 - t * 0.14, x: x, y: y, z: z, seed: 13)
            }
        }
        g.withBone(.rightArm) { g in
            g.fillSweptCurve(points: [SIMD3(cx + 24.0, cy - 2.0, 47.6), SIMD3(cx + 29.6, cy - 7.6, 35.6), SIMD3(cx + 28.6, cy - 13.6, 26.4)], radii: [7.2, 7.2, 7.2]) { x, y, z, t in
                (t > 0.65 && t < 0.78) ? leatherRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 14)
                                       : hideRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 14)
            }
            // Monstrous oversized gnarled oak tree-trunk war club soaring to z=98!
            g.fillSweptCurve(points: [SIMD3(cx + 28.6, cy - 13.6, 12.0), SIMD3(cx + 29.0, cy - 15.8, 52.0), SIMD3(cx + 29.0, cy - 18.0, 92.5)], radii: [3.2, 4.8, 8.8]) { x, y, z, t in
                (z % 10 == 0 && t > 0.48) ? brass : oak.sample(tone: 0.48 + t * 0.25, x: x, y: y, z: z, seed: 15)
            }
            for a in [0.0 as Float, 1.047, 2.094, 3.141, 4.189, 5.236] {
                g.fillSpireBlade(from: SIMD3(cx + 29.0 + cos(a) * 6.8, cy - 17.6 + sin(a) * 6.8, 80.5), to: SIMD3(cx + 29.0 + cos(a) * 16.5, cy - 17.6 + sin(a) * 16.5, 85.0), widthVec: SIMD3(0, 0, 1), thickness: 1.9, rStart: 3.1, rEnd: 0.45) { _, _, _, _, _ in brass }
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 12.0, 56.2), radii: SIMD3(10.2, 9.8, 8.8)) { x, y, z, _ in
                z > 62 ? mossRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 16, material: .foliage)
                       : hideRamp.sample(tone: 0.54, x: x, y: y, z: z, seed: 16)
            }
            g.fillSphere(cx: cx, cy: cy - 21.8, cz: 53.8, rx: 1.8, ry: 1.1, rz: 1.8) { _, _, _, _ in brass }
            sculptEye(&g, at: SIMD3(cx - 4.6, cy - 20.8, 58.0), frontIsPosY: false, irisHex: 0xF0C968, socketRadius: 1.8, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 4.6, cy - 20.8, 58.0), frontIsPosY: false, irisHex: 0xF0C968, socketRadius: 1.8, emissiveIris: true)
            for sx in [-1.0 as Float, 1.0] {
                g.fillSpireBlade(from: SIMD3(cx + sx * 9.2, cy - 11.8, 56.6), to: SIMD3(cx + sx * 19.6, cy - 8.2, 61.0), widthVec: SIMD3(0, 0, 1), thickness: 1.5, rStart: 3.0, rEnd: 0.5) { x, y, z, _, _ in
                    hideRamp.sample(tone: 0.35, x: x, y: y, z: z, seed: 17)
                }
            }
        }
        g.withBone(.jaw) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 18.2, 50.0), radii: SIMD3(9.4, 5.4, 4.2)) { x, y, z, _ in
                hideRamp.sample(tone: 0.34, x: x, y: y, z: z, seed: 18)
            }
            // Enormous curving mammoth-like underbite tusks sweeping past eyes to z=69!
            for (ox, topZ) in [(-6.8 as Float, 69.0 as Float), (-2.8, 58.0), (2.8, 58.0), (6.8, 69.0)] {
                g.fillSweptCurve(points: [SIMD3(cx + ox, cy - 20.8, 51.0), SIMD3(cx + ox * 1.38, cy - 26.8, 57.5), SIMD3(cx + ox * 1.02, cy - 25.0, topZ)], radii: [2.2, 1.4, 0.55]) { x, y, z, t in
                    ivory.sample(tone: 0.55 + t * 0.4, x: x, y: y, z: z, seed: 19)
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x3D4154, strength: 0.36, mottle: 0.14, seed: 117)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: true)
    }

    // MARK: - 18. 哥布林战酋 -> Imperial Horned Highland Warchief (94×84×102, 0.3125 = 3.2×, Mode 3, front -Y)
    private static func buildAntiqueBronzeWarlord() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 94, sizeY: 84, sizeZ: 102)
        let cx: Float = 47.0, cy: Float = 36.0
        let skinRamp = PainterlyRamp([0x47573D, 0x627553, 0x80946C, 0x9EAD84])
        let ironRamp = PainterlyRamp([0x2E3440, 0x4A5464, 0x707B8C, 0x9EA8B6])
        let crimsonRamp = PainterlyRamp([0x59222B, 0x853238, 0xB04A4A, 0xCA7068])
        let brass = VoxelCell(hex: 0xD6AE58, material: .metal)
        let steelRamp = PainterlyRamp([0x788594, 0xA1AEBD, 0xCAD4DE, 0xF0F4F6])
        let oak = VoxelCell(hex: 0x5C432F)
        let censerGlow = VoxelCell(hex: 0xFFCC68, material: .emissive)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 11.6, cy, 27.5), SIMD3(cx + sx * 13.8, cy - 2.0, 12.8), SIMD3(cx + sx * 13.2, cy - 2.4, 3.2)], radii: [7.0, 5.6, 5.4]) { x, y, z, _ in
                    (z % 7 == 0) ? brass : ironRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 2, material: .metal)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 25.4), radii: SIMD3(19.0, 14.0, 6.8)) { x, y, z, _ in
                (z == 24 || z == 25) ? brass : ironRamp.sample(tone: 0.44, x: x, y: y, z: z, seed: 4, material: .metal)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillBox(xRange: Int(cx + sx * 11 - 4)...Int(cx + sx * 11 + 4), yRange: Int(cy - 13)...Int(cy + 11), zRange: 18...26) { _, _, z in
                    z == 18 ? brass : crimsonRamp.sample(tone: 0.58, x: Int(cx), y: Int(cy), z: z, seed: 3)
                }
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 42.8), radii: SIMD3(19.6, 14.4, 17.4), rotX: 0.14) { x, y, z, _ in
                if z >= 34 && z <= 42 { return crimsonRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 3) }
                return (z % 5 == 0) ? brass : ironRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 4, material: .metal)
            }
            g.fillCapsule(from: SIMD3(cx - 15.5, cy - 0.6, 27.0), to: SIMD3(cx + 15.5, cy - 0.6, 27.0), rStart: 3.2, rEnd: 3.2) { _, _, _, _ in brass }
        }
        g.withBone(.cape) { g in
            g.fillTrianglePlate(a: SIMD3(cx - 17, cy + 10, 54), b: SIMD3(cx + 17, cy + 10, 54), c: SIMD3(cx, cy + 31, 9), thickness: 2.2) { x, y, z, _, v in
                v > 0.80 ? brass : crimsonRamp.sample(tone: 0.65 - v * 0.35, x: x, y: y, z: z, seed: 5)
            }
            // Towering twin war-banners soaring to z=100!
            for sx in [-1.0 as Float, 1.0] {
                g.fillCapsule(from: SIMD3(cx + sx * 15.0, cy + 10.2, 48.0), to: SIMD3(cx + sx * 22.8, cy + 15.5, 100.0), rStart: 1.6, rEnd: 1.1) { _, _, _, _ in oak }
                g.fillTrianglePlate(a: SIMD3(cx + sx * 22.5, cy + 15.5, 98.0), b: SIMD3(cx + sx * 22.5, cy + 15.5, 68.0), c: SIMD3(cx + sx * 41.0, cy + 25.0, 82.0), thickness: 1.3) { x, y, z, u, _ in
                    u > 0.72 ? brass : crimsonRamp.sample(tone: 0.72 - u * 0.25, x: x, y: y, z: z, seed: 6)
                }
            }
        }
        g.withBone(.leftArm) { g in
            // Spiked bronze pauldrons!
            g.fillRotatedEllipsoid(center: SIMD3(cx - 24.4, cy - 0.8, 51.6), radii: SIMD3(10.8, 10.8, 8.2), rotY: -0.35) { x, y, z, _ in
                z >= 56 ? brass : ironRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 7, material: .metal)
            }
            g.fillSpireBlade(from: SIMD3(cx - 29.0, cy - 1.0, 56.0), to: SIMD3(cx - 39.5, cy, 69.0), widthVec: SIMD3(0, 1, 0), thickness: 2.0, rStart: 3.2, rEnd: 0.5) { _, _, _, _, _ in brass }
            g.fillSweptCurve(points: [SIMD3(cx - 24.2, cy - 0.8, 47.6), SIMD3(cx - 29.0, cy - 6.2, 36.2), SIMD3(cx - 27.6, cy - 13.0, 27.4)], radii: [6.0, 5.4, 5.2]) { x, y, z, _ in
                skinRamp.sample(tone: 0.54, x: x, y: y, z: z, seed: 8)
            }
            // Oversized gilded alchemist fire-censer bomb!
            g.fillSphere(cx: cx - 28.4, cy: cy - 16.5, cz: 27.4, rx: 9.0, ry: 9.0, rz: 8.6) { _, _, z, _ in (z >= 25 && z <= 29) ? censerGlow : brass }
        }
        g.withBone(.rightArm) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx + 24.4, cy - 0.8, 51.6), radii: SIMD3(10.8, 10.8, 8.2), rotY: 0.35) { x, y, z, _ in
                z >= 56 ? brass : ironRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 9, material: .metal)
            }
            g.fillSpireBlade(from: SIMD3(cx + 29.0, cy - 1.0, 56.0), to: SIMD3(cx + 39.5, cy, 69.0), widthVec: SIMD3(0, 1, 0), thickness: 2.0, rStart: 3.2, rEnd: 0.5) { _, _, _, _, _ in brass }
            g.fillSweptCurve(points: [SIMD3(cx + 24.2, cy - 0.8, 47.6), SIMD3(cx + 28.4, cy - 6.2, 36.2), SIMD3(cx + 27.0, cy - 12.4, 27.0)], radii: [6.0, 5.4, 5.2]) { x, y, z, _ in
                skinRamp.sample(tone: 0.54, x: x, y: y, z: z, seed: 10)
            }
            // Colossal double-headed runic executioner battle-axe soaring to z=98 (Y-Z plane, cutting edge facing -Y!)
            g.fillCapsule(from: SIMD3(cx + 27.2, cy - 13.0, 12.0), to: SIMD3(cx + 27.2, cy - 18.0, 96.0), rStart: 2.4, rEnd: 2.2) { _, _, _, _ in oak }
            g.fillTrianglePlate(a: SIMD3(cx + 27.2, cy - 17.0, 68.0), b: SIMD3(cx + 27.2, cy - 34.5, 93.5), c: SIMD3(cx + 27.2, cy - 33.5, 44.0), thickness: 2.2) { x, y, z, u, v in
                (u < 0.22) ? brass : (u > 0.78 ? censerGlow : steelRamp.sample(tone: 0.35 + (u + v) * 0.45, x: x, y: y, z: z, seed: 11, material: .metal))
            }
            g.fillTrianglePlate(a: SIMD3(cx + 27.2, cy - 17.0, 68.0), b: SIMD3(cx + 27.2, cy - 1.5, 88.5), c: SIMD3(cx + 27.2, cy - 2.0, 50.0), thickness: 2.1) { x, y, z, u, v in
                (u < 0.22) ? brass : steelRamp.sample(tone: 0.35 + (u + v) * 0.45, x: x, y: y, z: z, seed: 12, material: .metal)
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 4.8, 61.2), radii: SIMD3(9.8, 9.2, 8.4)) { x, y, z, _ in
                skinRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 13)
            }
            sculptEye(&g, at: SIMD3(cx - 4.6, cy - 13.4, 61.8), frontIsPosY: false, irisHex: 0xFFCC68, socketRadius: 1.75, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 4.6, cy - 13.4, 61.8), frontIsPosY: false, irisHex: 0xFFCC68, socketRadius: 1.75, emissiveIris: true)
            // Exaggerated long goblin ears + huge sweeping bull-horned war-helm (z=94)!
            for sx in [-1.0 as Float, 1.0] {
                g.fillSpireBlade(from: SIMD3(cx + sx * 9.4, cy - 4.4, 61.8), to: SIMD3(cx + sx * 32.0, cy + 5.0, 71.0), widthVec: SIMD3(0, 0, 1), thickness: 2.0, rStart: 3.6, rEnd: 0.55) { x, y, z, t, _ in
                    skinRamp.sample(tone: 0.52 - t * 0.16, x: x, y: y, z: z, seed: 14)
                }
                g.fillSweptCurve(points: [SIMD3(cx + sx * 8.6, cy - 4.8, 68.6), SIMD3(cx + sx * 24.5, cy - 5.6, 76.5), SIMD3(cx + sx * 19.5, cy - 14.5, 94.0)], radii: [4.0, 2.5, 0.8]) { _, _, _, _ in brass }
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 4.6, 67.4), radii: SIMD3(11.6, 10.2, 6.8)) { x, y, z, _ in
                z < 63 ? nil : ironRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 15, material: .metal)
            }
            g.fillSpireBlade(from: SIMD3(cx, cy - 5.0, 73.0), to: SIMD3(cx, cy + 12.0, 96.0), widthVec: SIMD3(0, 1, 0), thickness: 2.0, rStart: 4.4, rEnd: 0.8) { x, y, z, _, _ in
                crimsonRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 16)
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x3D3A4F, strength: 0.34, mottle: 0.12, seed: 118)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: true)
    }

    // MARK: - 19. 千年古树精 -> Monumental Ancient Stag-Willow Spirit (96×86×104, 0.3125 = 3.2×, Mode 3, front -Y)
    private static func buildAncientWillowTreant() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 96, sizeY: 86, sizeZ: 104)
        let cx: Float = 48.0, cy: Float = 38.0
        let barkRamp = PainterlyRamp([0x2E221B, 0x4A3628, 0x694D38, 0x876749, 0xA88862])
        let mossRamp = PainterlyRamp([0x3E543A, 0x5C7852, 0x7E9B6E, 0xA6B88D])
        let canopyRamp = PainterlyRamp([0x537357, 0x7BA076, 0xA6C296, 0xCBD9B3, 0xECEAD0])
        let blossomRamp = PainterlyRamp([0xD69CA8, 0xEEC4C9, 0xF8ECE2])
        let wisteriaRamp = PainterlyRamp([0x9B86C4, 0xBCA8DB, 0xDFD0F2])
        let lanternGlow = VoxelCell(hex: 0xFFE08C, material: .emissive)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 10.6, cy, 28.0), SIMD3(cx + sx * 18.6, cy - 4.2, 12.0), SIMD3(cx + sx * 21.0, cy - 13.0, 1.8)], radii: [7.6, 5.8, 3.8]) { x, y, z, t in
                    t > 0.65 ? mossRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 2, material: .foliage)
                             : barkRamp.sample(tone: 0.42 + t * 0.25, x: x, y: y, z: z, seed: 3)
                }
                g.fillSweptCurve(points: [SIMD3(cx + sx * 12.8, cy + 2.2, 20.0), SIMD3(cx + sx * 20.0, cy + 10.0, 8.8), SIMD3(cx + sx * 23.0, cy + 16.0, 1.8)], radii: [5.4, 4.0, 2.8]) { x, y, z, _ in
                    barkRamp.sample(tone: 0.36, x: x, y: y, z: z, seed: 4)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillSweptCurve(points: [SIMD3(cx, cy, 20.0), SIMD3(cx - 1.8, cy + 0.4, 36.0), SIMD3(cx + 0.4, cy - 0.6, 54.0)], radii: [15.8, 13.4, 17.8]) { x, y, z, _ in
                let ang = atan2(Float(y) - cy, Float(x) - cx)
                let flute = sin(ang * 9.0 + Float(z) * 0.14) * 0.20
                if flute < -0.10 { return mossRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 5, material: .foliage) }
                return barkRamp.sample(tone: 0.50 + flute, x: x, y: y, z: z, seed: 6)
            }
            // Deeper gnarled wooden rib-cage cradling a larger glowing amber heart-lantern!
            g.carveEllipsoid(center: SIMD3(cx, cy - 11.4, 36.5), radii: SIMD3(8.4, 6.8, 9.6))
            g.fillSphere(cx: cx, cy: cy - 10.2, cz: 36.5, rx: 5.4, ry: 4.8, rz: 6.2) { _, _, _, _ in lanternGlow }
            sculptEye(&g, at: SIMD3(cx - 6.4, cy - 14.0, 48.0), frontIsPosY: false, irisHex: 0xFFE292, socketRadius: 2.0, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 6.4, cy - 14.0, 48.0), frontIsPosY: false, irisHex: 0xFFE292, socketRadius: 2.0, emissiveIris: true)
        }
        // Long sweeping gorilla root-claw arms with 5 splayed gnarled wooden talons per hand!
        for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
            g.withBone(ab) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 16.5, cy - 0.6, 48.5), SIMD3(cx + sx * 32.0, cy - 7.5, 36.5), SIMD3(cx + sx * 35.5, cy - 16.5, 16.5)], radii: [6.8, 6.2, 5.2]) { x, y, z, t in
                    t < 0.36 ? mossRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 7, material: .foliage)
                             : barkRamp.sample(tone: 0.48 - t * 0.14, x: x, y: y, z: z, seed: 8)
                }
                for ci in -2...2 {
                    g.fillSpireBlade(
                        from: SIMD3(cx + sx * 35.5 + Float(ci) * 2.4, cy - 17.5, 16.5),
                        to: SIMD3(cx + sx * 37.5 + Float(ci) * 4.0, cy - 27.5 - abs(Float(ci)) * 1.2, 7.5),
                        widthVec: SIMD3(0, 0, 1), thickness: 1.5, rStart: 2.1, rEnd: 0.4
                    ) { x, y, z, _, _ in barkRamp.sample(tone: 0.32, x: x, y: y, z: z, seed: 9) }
                }
                g.fillSphere(cx: cx + sx * 28.0, cy: cy - 8.8, cz: 42.0, rx: 3.4, ry: 3.0, rz: 2.8) { x, y, z, _ in blossomRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 10) }
            }
        }
        // Monumental weeping canopy (x=8..88, z=54..92) + 9 wisteria curtains + towering stag-antler crown (z=102)!
        g.withBone(.head) { g in
            let puffs: [(Float, Float, Float, Float, Float, Float)] = [
                (cx, cy, 65, 29, 24, 15), (cx - 21, cy - 1, 61, 19, 16, 12), (cx + 21, cy + 1, 62, 20, 16, 13),
                (cx - 2, cy - 4, 78, 20, 16, 12), (cx + 14, cy - 4, 74, 14, 13, 10), (cx - 14, cy + 6, 72, 15, 13, 11)
            ]
            for (i, pf) in puffs.enumerated() {
                g.fillRotatedEllipsoid(center: SIMD3(pf.0, pf.1, pf.2), radii: SIMD3(pf.3, pf.4, pf.5)) { x, y, z, d in
                    if d > 0.90 + sin(Float(x + y) * 0.38) * 0.08 { return nil }
                    let n = VoxelGrid.valueNoise3D(Float(x) * 0.24, Float(y) * 0.24, Float(z) * 0.24, seed: 20 + i)
                    if n > 0.72 && Float(z) > 61.0 { return blossomRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 21, material: .foliage) }
                    return canopyRamp.sample(tone: 0.28 + (Float(z - 52) / 34.0) * 0.65, x: x, y: y, z: z, seed: 22 + i, material: .foliage)
                }
            }
            // Towering branching stag-antler wood crown reaching z=102 adorned with sakura blossoms!
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(cx + sx * 10, cy - 2, 72), SIMD3(cx + sx * 24, cy - 5, 86), SIMD3(cx + sx * 28, cy - 9, 101)], radii: [3.2, 2.0, 0.7]) { x, y, z, _ in barkRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 35) }
                g.fillSweptCurve(points: [SIMD3(cx + sx * 19, cy - 4, 81), SIMD3(cx + sx * 20, cy + 4, 96)], radii: [1.8, 0.6]) { x, y, z, _ in barkRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 36) }
                g.fillSphere(cx: cx + sx * 25, cy: cy - 6, cz: 91, rx: 3.2, ry: 3.0, rz: 2.6) { x, y, z, _ in blossomRamp.sample(tone: 0.82, x: x, y: y, z: z, seed: 37, material: .foliage) }
            }
        }
        // 9 lush cascading lavender wisteria curtains on .cape bone for organic swaying willow breeze!
        g.withBone(.cape) { g in
            let curtains: [(Float, Float, Float, Float)] = [
                (cx - 28, cy - 10, 56, 24), (cx - 21, cy + 11, 55, 22), (cx - 14, cy - 14, 57, 20),
                (cx - 7, cy + 15, 56, 21), (cx, cy + 16, 58, 19), (cx + 9, cy + 14, 56, 22),
                (cx + 17, cy - 13, 57, 21), (cx + 23, cy + 10, 55, 23), (cx + 29, cy - 9, 56, 25)
            ]
            for (vx, vy, vz, vLen) in curtains {
                g.fillSweptCurve(points: [SIMD3(vx, vy, vz), SIMD3(vx + 0.6, vy + 0.4, vz - vLen * 0.5), SIMD3(vx - 0.5, vy + 0.8, vz - vLen)], radii: [2.2, 1.6, 0.8]) { x, y, z, t in
                    t > 0.30 ? wisteriaRamp.sample(tone: 0.4 + t * 0.55, x: x, y: y, z: z, seed: 30, material: .foliage)
                             : mossRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 31, material: .foliage)
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EBD4, coolShadowHex: 0x424B5C, strength: 0.32, mottle: 0.13, seed: 119)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: true)
    }

    // MARK: - 20. 遗迹魔龙 -> Colossal Porcelain-Obsidian & Molten-Bronze Wyrm (112×102×98, 0.3125 = 3.2×, Mode 10, front -Y)
    private static func buildPorcelainAncientWyrm() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 112, sizeY: 102, sizeZ: 98)
        let cx: Float = 56.0, cy: Float = 46.0
        let scaleRamp = PainterlyRamp([0x29212D, 0x4A2E36, 0x733B3A, 0x9C5346, 0xC2785E])
        let bellyRamp = PainterlyRamp([0x998772, 0xC2AE92, 0xE0D1B8, 0xF0E8DA])
        let wingRamp = PainterlyRamp([0x3A2128, 0x6D3632, 0xA85742, 0xD68956, 0xF2C67E])
        let ivory = PainterlyRamp([0x9E9282, 0xC9BFA9, 0xE6DFCF, 0xF5F0E6])
        let brass = VoxelCell(hex: 0xD4AC56, material: .metal)
        let emberCore = VoxelCell(hex: 0xFFC95E, material: .emissive)

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 16.0, cy - 17.0, 30.0), SIMD3(cx + sx * 20.6, cy - 21.0, 15.0), SIMD3(cx + sx * 19.6, cy - 24.8, 3.0)], radii: [7.6, 5.6, 4.8]) { x, y, z, t in
                    (t > 0.72 && t < 0.84) ? brass : scaleRamp.sample(tone: 0.36 + t * 0.28, x: x, y: y, z: z, seed: 2)
                }
                for c in [-1.0 as Float, 0.0, 1.0] {
                    g.fillSpireBlade(from: SIMD3(cx + sx * 19.6 + c * 3.0, cy - 27.0, 3.0), to: SIMD3(cx + sx * 19.6 + c * 4.6, cy - 34.4, 1.4), widthVec: SIMD3(0, 0, 1), thickness: 1.4, rStart: 2.0, rEnd: 0.4) { x, y, z, _, _ in ivory.sample(tone: 0.78, x: x, y: y, z: z, seed: 3) }
                }
            }
        }
        for (sx, lb) in [(-1.0 as Float, VoxelBone.hindLeft), (1.0, .hindRight)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 16.8, cy + 12.2, 29.6), SIMD3(cx + sx * 22.2, cy + 18.0, 15.4), SIMD3(cx + sx * 20.0, cy + 11.8, 3.0)], radii: [8.2, 5.8, 4.8]) { x, y, z, t in
                    (t > 0.72 && t < 0.84) ? brass : scaleRamp.sample(tone: 0.34 + t * 0.26, x: x, y: y, z: z, seed: 4)
                }
                for c in [-1.0 as Float, 0.0, 1.0] {
                    g.fillSpireBlade(from: SIMD3(cx + sx * 20.0 + c * 3.0, cy + 9.8, 3.0), to: SIMD3(cx + sx * 20.0 + c * 4.4, cy + 3.0, 1.4), widthVec: SIMD3(0, 0, 1), thickness: 1.4, rStart: 2.0, rEnd: 0.4) { x, y, z, _, _ in ivory.sample(tone: 0.78, x: x, y: y, z: z, seed: 5) }
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillSweptCurve(points: [SIMD3(cx, cy + 15.2, 27.6), SIMD3(cx, cy, 29.6), SIMD3(cx, cy - 17.2, 34.8)], radii: [12.4, 14.8, 17.2]) { x, y, z, t in
                if Float(z) < 27.0 + t * 4.0 {
                    let seg = (Int(y) / 3) % 2 == 0
                    return seg ? bellyRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 6)
                               : bellyRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 7)
                }
                return scaleRamp.sample(tone: 0.38 + t * 0.28 + Float(z - 26) * 0.02, x: x, y: y, z: z, seed: 8)
            }
            // Broader blazing volcanic chest furnace & glowing rib cracks!
            g.fillSphere(cx: cx, cy: cy - 25.0, cz: 34.2, rx: 6.2, ry: 3.2, rz: 6.6) { _, _, _, _ in emberCore }
            for ri in 0..<3 {
                let ry = cy - 15.0 + Float(ri) * 6.4
                for sx in [-1.0 as Float, 1.0] {
                    g.fillCapsule(from: SIMD3(cx + sx * 11.4, ry, 34.0), to: SIMD3(cx + sx * 13.8, ry + 2.4, 41.0), rStart: 1.2, rEnd: 0.8) { _, _, _, _ in emberCore }
                }
            }
            // Taller jagged molten-tipped dorsal plates!
            for i in 0..<6 {
                let sy = cy - 15.0 + Float(i) * 6.2
                g.fillSpireBlade(from: SIMD3(cx, sy, 45.2 - Float(i) * 1.4), to: SIMD3(cx, sy + 8.0, 64.0 - Float(i) * 1.8), widthVec: SIMD3(0, 1, 0), thickness: 1.9, rStart: 3.4, rEnd: 0.4) { x, y, z, t, _ in
                    t > 0.68 ? emberCore : (t > 0.42 ? brass : ivory.sample(tone: 0.75, x: x, y: y, z: z, seed: 9 + i))
                }
            }
        }
        g.withBone(.head) { g in
            g.fillSweptCurve(
                points: [SIMD3(cx, cy - 17.2, 37.0), SIMD3(cx, cy - 22.8, 47.6), SIMD3(cx, cy - 29.0, 57.5), SIMD3(cx, cy - 30.2, 62.0)],
                radii: [9.8, 8.2, 7.6, 8.0]
            ) { x, y, z, t in
                Float(y) < cy - 24.5 - t * 2.0 ? bellyRamp.sample(tone: 0.68, x: x, y: y, z: z, seed: 15)
                                              : scaleRamp.sample(tone: 0.48 + t * 0.25, x: x, y: y, z: z, seed: 16)
            }
            g.fillCapsule(from: SIMD3(cx, cy - 30.8, 61.0), to: SIMD3(cx, cy - 42.5, 58.2), rStart: 6.4, rEnd: 2.9) { x, y, z, _ in
                scaleRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 17)
            }
            g.fillSpireBlade(from: SIMD3(cx, cy - 40.0, 61.0), to: SIMD3(cx, cy - 36.2, 69.5), widthVec: SIMD3(0, 1, 0), thickness: 1.5, rStart: 2.4, rEnd: 0.45) { _, _, _, _, _ in brass }
            // Sweeping imperial twin dragon horns soaring to z=95!
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(cx + sx * 5.8, cy - 28.0, 64.5), SIMD3(cx + sx * 17.5, cy - 18.0, 78.0), SIMD3(cx + sx * 22.0, cy - 8.5, 94.5)], radii: [3.6, 2.4, 0.8]) { x, y, z, t in
                    t < 0.28 ? brass : ivory.sample(tone: 0.55 + t * 0.42, x: x, y: y, z: z, seed: 18)
                }
                g.fillSweptCurve(points: [SIMD3(cx + sx * 6.8, cy - 28.6, 60.4), SIMD3(cx + sx * 17.8, cy - 20.0, 65.5)], radii: [2.2, 0.6]) { _, _, _, _ in brass }
            }
            sculptEye(&g, at: SIMD3(cx - 5.2, cy - 34.4, 62.4), frontIsPosY: false, irisHex: 0xFFDC78, socketRadius: 2.0, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 5.2, cy - 34.4, 62.4), frontIsPosY: false, irisHex: 0xFFDC78, socketRadius: 2.0, emissiveIris: true)
        }
        g.withBone(.jaw) { g in
            g.fillCapsule(from: SIMD3(cx, cy - 30.8, 55.6), to: SIMD3(cx, cy - 41.6, 53.6), rStart: 4.8, rEnd: 2.2) { x, y, z, _ in
                bellyRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 19)
            }
            g.fillSphere(cx: cx, cy: cy - 36.8, cz: 55.8, rx: 2.8, ry: 2.8, rz: 1.8) { _, _, _, _ in emberCore }
        }
        // Monumental bat-wyrm wings spanning x=3..109 soaring up to z=95!
        for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
            g.withBone(wb) { g in
                g.fillFeatheredWing(
                    root: SIMD3(cx + sx * 12.8, cy - 3.0, 39.6),
                    elbow: SIMD3(cx + sx * 33.0, cy - 1.5, 64.0),
                    tip: SIMD3(cx + sx * 53.0, cy + 9.0, 94.5),
                    trailingBack: SIMD3(cx + sx * 21.0, cy + 23.0, 32.0),
                    thickness: 2.4,
                    featherCount: 8,
                    isMembrane: true
                ) { x, y, z, u, v in
                    if v < 0.09 { return (u > 0.85) ? brass : scaleRamp.sample(tone: 0.36, x: x, y: y, z: z, seed: 20) }
                    if (v > 0.45 && u > 0.60) || (Int(u * 10) % 3 == 0 && v > 0.25 && v < 0.34) { return emberCore }
                    return wingRamp.sample(tone: 0.25 + u * 0.45 + v * 0.30, x: x, y: y, z: z, seed: 21)
                }
                g.fillSpireBlade(from: SIMD3(cx + sx * 32.6, cy - 2.0, 63.5), to: SIMD3(cx + sx * 36.5, cy - 13.5, 76.5), widthVec: SIMD3(0, 1, 0), thickness: 1.9, rStart: 3.0, rEnd: 0.5) { x, y, z, _, _ in ivory.sample(tone: 0.82, x: x, y: y, z: z, seed: 22) }
            }
        }
        // Longer scorpion-coiled whipping tail reaching y=99, arcing to z=78 with massive flaming spear-spade tip!
        g.withBone(.tail) { g in
            g.fillSweptCurve(points: [SIMD3(cx, cy + 15.2, 27.0), SIMD3(cx, cy + 36.5, 22.0), SIMD3(cx, cy + 52.5, 38.0), SIMD3(cx, cy + 44.0, 64.5)], radii: [7.6, 5.2, 3.6, 2.2]) { x, y, z, t in
                scaleRamp.sample(tone: 0.35 + t * 0.35, x: x, y: y, z: z, seed: 22)
            }
            g.fillSpireBlade(from: SIMD3(cx, cy + 45.2, 62.5), to: SIMD3(cx, cy + 38.0, 82.0), widthVec: SIMD3(1, 0, 0), thickness: 2.2, rStart: 7.4, rEnd: 0.55) { x, y, z, t, _ in
                t > 0.46 ? emberCore : brass
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xE8D2B8, coolShadowHex: 0x352D46, strength: 0.24, mottle: 0.11, seed: 120)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: true)
    }

    // MARK: - 21. 冰晶霜凰 -> Mythic Colossal Glacier-Sapphire Ice Phoenix (114×104×102, 0.3125 = 3.2×, Mode 12, front -Y)
    private static func buildCelestialFrostPhoenix() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 114, sizeY: 104, sizeZ: 102)
        let cx: Float = 57.0, cy: Float = 42.0
        let sapphireRamp = PainterlyRamp([0x183052, 0x285180, 0x427EB0, 0x72B2D6, 0xB8E4F2])
        let frostPlumeRamp = PainterlyRamp([0x326594, 0x5698C4, 0x8CE0F4, 0xD2F5FF, 0xF2FDFF])
        let iceCrystal = VoxelCell(hex: 0xB8F0FA, material: .crystal)
        let iceGlow = VoxelCell(hex: 0xE6FAFF, material: .emissive)
        let filigree = VoxelCell(hex: 0xDFC178, material: .metal)

        // Exact Mode 12 phoenix pivots preserved at 3.2× with originOffset (-57, -42, 0): dx=+9, dy=+2!
        g.withBone(.torso) { g in
            g.fillSweptCurve(
                points: [SIMD3(cx, cy + 12.0, 32.0), SIMD3(cx, cy + 1.5, 40.5), SIMD3(cx, cy - 8.2, 48.0)],
                radii: [7.8, 10.8, 11.0]
            ) { x, y, z, t in
                let keel: Float = (abs(Float(x) - cx) < 4 && Float(y) < cy - 2.0) ? 0.22 : 0.0
                return sapphireRamp.sample(tone: 0.28 + t * 0.52 + keel, x: x, y: y, z: z, seed: 2)
            }
            for ri in 0..<3 {
                let rz = 46.0 - Float(ri) * 4.0
                let ry = cy - 8.0 + Float(ri) * 2.2
                g.fillRotatedEllipsoid(center: SIMD3(cx, ry, rz), radii: SIMD3(9.0 - Float(ri) * 1.2, 3.6, 2.8)) { x, y, z, _ in
                    frostPlumeRamp.sample(tone: 0.55 + Float(ri) * 0.14, x: x, y: y, z: z, seed: 3 + ri)
                }
            }
            g.fillSpireBlade(from: SIMD3(cx, cy - 11.0, 41.0), to: SIMD3(cx, cy - 12.6, 51.8), widthVec: SIMD3(1, 0, 0), thickness: 2.2, rStart: 3.8, rEnd: 0.5) { _, _, _, _, _ in iceGlow }
            g.fillSpireBlade(from: SIMD3(cx - 4.0, cy - 10.8, 46.2), to: SIMD3(cx + 4.0, cy - 10.8, 46.2), widthVec: SIMD3(0, 0, 1), thickness: 1.6, rStart: 2.2, rEnd: 2.2) { _, _, _, _, _ in filigree }
        }

        // Longer proud S-neck + towering 3-strand regal ice-crystal crest reaching z=99!
        g.withBone(.head) { g in
            g.fillSweptCurve(
                points: [SIMD3(cx, cy - 9.2, 48.0), SIMD3(cx, cy - 16.5, 59.0), SIMD3(cx, cy - 20.5, 70.0), SIMD3(cx, cy - 22.8, 74.0)],
                radii: [7.4, 5.6, 5.0, 5.6]
            ) { x, y, z, t in
                Float(y) < cy - 16.0 ? frostPlumeRamp.sample(tone: 0.62 + t * 0.3, x: x, y: y, z: z, seed: 4)
                                     : sapphireRamp.sample(tone: 0.35 + t * 0.42, x: x, y: y, z: z, seed: 5)
            }
            // Larger fiercely hooked silver-gold raptor beak!
            g.fillSweptCurve(
                points: [SIMD3(cx, cy - 25.0, 74.0), SIMD3(cx, cy - 33.8, 72.5), SIMD3(cx, cy - 36.8, 66.2)],
                radii: [3.0, 2.0, 0.6]
            ) { _, _, _, _ in filigree }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSpireBlade(from: SIMD3(cx + sx * 4.4, cy - 21.0, 73.6), to: SIMD3(cx + sx * 12.0, cy - 11.0, 78.2), widthVec: SIMD3(0, 0, 1), thickness: 1.3, rStart: 2.5, rEnd: 0.4) { x, y, z, t, _ in
                    t > 0.72 ? iceCrystal : frostPlumeRamp.sample(tone: 0.55 + t * 0.38, x: x, y: y, z: z, seed: 6)
                }
            }
            // Gilded filigree brow diadem
            for i in -2...2 {
                let a = Float(i) * 0.48
                g.fillSpireBlade(from: SIMD3(cx + sin(a) * 3.8, cy - 23.0, 77.2), to: SIMD3(cx + sin(a) * 6.0, cy - 24.4, 84.5 - abs(Float(i)) * 1.3), widthVec: SIMD3(1, 0, 0), thickness: 1.0, rStart: 1.5, rEnd: 0.35) { _, _, _, _, _ in filigree }
            }
            // Towering 3-strand regal ice-crystal crest plumes reaching z=99!
            let crests: [(Float, Float, Float)] = [(-7.5, cy + 8.0, 92.5), (0.0, cy + 14.0, 98.5), (7.5, cy + 8.0, 92.5)]
            for (ci, cr) in crests.enumerated() {
                g.fillSweptCurve(
                    points: [SIMD3(cx + cr.0 * 0.30, cy - 20.0, 77.2), SIMD3(cx + cr.0 * 0.80, cy - 7.0, 88.0), SIMD3(cx + cr.0, cr.1, cr.2)],
                    radii: [2.2, 1.5, 0.9]
                ) { x, y, z, t in
                    t > 0.80 ? iceGlow : (t > 0.52 ? iceCrystal : sapphireRamp.sample(tone: 0.45 + t * 0.45, x: x, y: y, z: z, seed: 10 + ci))
                }
                g.fillRotatedEllipsoid(center: SIMD3(cx + cr.0, cr.1, cr.2), radii: SIMD3(2.2, 3.2, 2.2), rotX: -0.35) { _, _, _, d in
                    d > 0.72 ? filigree : iceGlow
                }
            }
            sculptEye(&g, at: SIMD3(cx - 4.0, cy - 24.8, 74.4), frontIsPosY: false, irisHex: 0xD8FAFF, socketRadius: 1.45, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 4.0, cy - 24.8, 74.4), frontIsPosY: false, irisHex: 0xD8FAFF, socketRadius: 1.45, emissiveIris: true)
        }

        // Massive angelic-raptor wingspan spanning x=3..111, soaring to z=95, with 9 razor-swept crystal primaries!
        for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
            g.withBone(wb) { g in
                g.fillSweptCurve(
                    points: [
                        SIMD3(cx + sx * 10.6, cy + 1.6, 46.4),
                        SIMD3(cx + sx * 27.5, cy - 1.5, 66.5),
                        SIMD3(cx + sx * 44.0, cy + 2.5, 84.0),
                        SIMD3(cx + sx * 53.8, cy + 7.5, 95.0)
                    ],
                    radii: [4.4, 3.8, 3.0, 1.6]
                ) { x, y, z, t in
                    t > 0.76 ? filigree : sapphireRamp.sample(tone: 0.25 + t * 0.55, x: x, y: y, z: z, seed: 14)
                }
                g.fillFeatheredWing(
                    root: SIMD3(cx + sx * 10.6, cy + 1.9, 46.4),
                    elbow: SIMD3(cx + sx * 29.0, cy - 0.5, 65.5),
                    tip: SIMD3(cx + sx * 52.5, cy + 7.0, 92.5),
                    trailingBack: SIMD3(cx + sx * 18.5, cy + 19.5, 34.0),
                    thickness: 2.4,
                    featherCount: 12,
                    isMembrane: false
                ) { x, y, z, u, v in
                    if v > 0.88 && u > 0.42 { return filigree }
                    if u > 0.78 && v > 0.32 { return iceCrystal }
                    return v < 0.40 ? sapphireRamp.sample(tone: 0.22 + u * 0.48, x: x, y: y, z: z, seed: 15)
                                    : frostPlumeRamp.sample(tone: 0.35 + u * 0.52 + v * 0.12, x: x, y: y, z: z, seed: 16)
                }
                // 9 razor-swept glowing crystal primary flight feathers!
                for fi in 0..<9 {
                    let frac = Float(fi) / 8.0
                    let base = SIMD3<Float>(
                        cx + sx * (18.0 + frac * 31.0),
                        cy + 9.5 - frac * 3.0,
                        46.0 + frac * 32.0
                    )
                    let end = SIMD3<Float>(
                        cx + sx * (25.0 + frac * 28.5),
                        cy + 23.0 - frac * 5.0,
                        28.0 + frac * 62.0
                    )
                    let clampedEnd = SIMD3<Float>(max(3.0, min(111.0, end.x)), max(3.0, min(100.0, end.y)), max(4.0, min(98.0, end.z)))
                    g.fillSpireBlade(
                        from: base,
                        to: clampedEnd,
                        widthVec: SIMD3(0, 1, 0),
                        thickness: 1.5,
                        rStart: 2.7,
                        rEnd: 0.5
                    ) { x, y, z, t, _ in
                        t > 0.82 ? filigree : (t > 0.48 ? iceGlow : (t > 0.24 ? iceCrystal : frostPlumeRamp.sample(tone: 0.55 + t, x: x, y: y, z: z, seed: 17 + fi)))
                    }
                }
            }
        }

        // Dramatic long cascading royal phoenix tail plumes reaching y=101 with large glowing frost ocelli!
        g.withBone(.tail) { g in
            let strands: [(Float, Float, Float, Float)] = [
                (-22.0, cy + 44.0, 20.5, -2.5),
                (-11.5, cy + 53.0, 12.5, -1.0),
                (0.0, cy + 58.0, 6.5, 1.5),
                (11.5, cy + 53.0, 12.5, -1.0),
                (22.0, cy + 44.0, 20.5, -2.5)
            ]
            for (si, st) in strands.enumerated() {
                let sWave = sin(Float(si) * 1.4) * 4.8
                let p0 = SIMD3<Float>(cx + st.0 * 0.20, cy + 11.0, 33.6)
                let p1 = SIMD3<Float>(cx + st.0 * 0.65 + sWave, cy + 31.0, 26.5 + st.3)
                let p2 = SIMD3<Float>(cx + st.0 - sWave * 0.5, min(99.5, st.1), max(6.5, st.2))
                g.fillSweptCurve(points: [p0, p1, p2], radii: [2.8, 2.2, 1.4]) { x, y, z, t in
                    t > 0.78 ? iceGlow : (t > 0.42 ? iceCrystal : sapphireRamp.sample(tone: 0.32 + t * 0.55, x: x, y: y, z: z, seed: 25 + si))
                }
                g.fillRotatedEllipsoid(center: p2, radii: SIMD3(4.2, 2.6, 5.4), rotX: -0.45) { _, _, _, d in
                    d > 0.80 ? filigree : (d < 0.48 ? iceGlow : iceCrystal)
                }
            }
        }

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(
                    points: [SIMD3(cx + sx * 6.4, cy + 1.6, 33.0), SIMD3(cx + sx * 7.6, cy + 2.6, 25.4), SIMD3(cx + sx * 7.0, cy - 0.4, 21.8)],
                    radii: [3.6, 2.2, 1.4]
                ) { x, y, z, t in
                    t > 0.62 ? filigree : sapphireRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 30)
                }
                for c in [-1.0 as Float, 0.0, 1.0] {
                    g.fillSpireBlade(
                        from: SIMD3(cx + sx * 7.0 + c * 1.4, cy - 0.6, 21.8),
                        to: SIMD3(cx + sx * 7.2 + c * 2.5, cy - 6.0, 17.4),
                        widthVec: SIMD3(0, 0, 1),
                        thickness: 0.9,
                        rStart: 1.1,
                        rEnd: 0.35
                    ) { _, _, _, _, _ in VoxelCell(hex: 0xD8E8F2, material: .metal) }
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xEDF6FF, coolShadowHex: 0x22365E, strength: 0.24, mottle: 0.10, seed: 121)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: false)
    }

    // MARK: - 22. 蚀星古巨像 -> Colossal Gilded Astrolabe Sentinel (96×84×104, 0.3125 = 3.2×, Mode 3, front -Y)
    private static func buildCelestialAstrolabeSentinel() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 96, sizeY: 84, sizeZ: 104)
        let cx: Float = 48.0, cy: Float = 36.0
        let velvetRamp = PainterlyRamp([0x1B1F3A, 0x2F3660, 0x4A5280, 0x6D759E])
        let slateRamp = PainterlyRamp([0x3A3652, 0x554D70, 0x776C94])
        let brassRamp = PainterlyRamp([0x8C6B32, 0xBC9448, 0xE2BF68, 0xF5E9AA])
        let starPearl = VoxelCell(hex: 0xFFF2C8, material: .emissive)
        let celadonBlade = PainterlyRamp([0x649EA2, 0x92CFCB, 0xC6ECE6, 0xEEFAF6])

        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(cx + sx * 12.2, cy, 27.5), SIMD3(cx + sx * 14.6, cy - 1.0, 12.8), SIMD3(cx + sx * 13.8, cy - 1.0, 3.2)], radii: [8.0, 6.6, 6.0]) { x, y, z, t in
                    (z % 8 == 0) ? brassRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 2, material: .metal)
                                 : velvetRamp.sample(tone: 0.38 + t * 0.25, x: x, y: y, z: z, seed: 3, material: .metal)
                }
            }
        }
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 25.0), radii: SIMD3(19.2, 13.8, 6.8)) { x, y, z, _ in
                (z == 24 || z == 25) ? brassRamp.sample(tone: 0.74, x: x, y: y, z: z, seed: 4, material: .metal)
                                     : velvetRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 5, material: .metal)
            }
            g.fillBox(xRange: Int(cx - 7)...Int(cx + 7), yRange: Int(cy - 14)...Int(cy - 11), zRange: 14...26) { x, _, z in
                (x == Int(cx - 7) || x == Int(cx + 7) || z == 14) ? brassRamp.sample(tone: 0.78, x: x, y: Int(cy - 13), z: z, seed: 6, material: .metal)
                                                                  : velvetRamp.sample(tone: 0.48, x: x, y: Int(cy - 13), z: z, seed: 5)
            }
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 44.6), radii: SIMD3(21.4, 15.0, 19.6), rotX: 0.12) { x, y, z, _ in
                if fHashSimple(x, y, z) > 0.96 { return starPearl }
                return (z % 9 == 0) ? brassRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 4, material: .metal)
                                    : velvetRamp.sample(tone: 0.42 + Float(z - 26) * 0.014, x: x, y: y, z: z, seed: 5, material: .metal)
            }
            // Deeper hollowed chest housing a bigger blazing eclipsed star core + crisp brass bezel!
            g.carveEllipsoid(center: SIMD3(cx, cy - 13.4, 44.2), radii: SIMD3(11.4, 7.0, 12.6))
            g.fillSphere(cx: cx, cy: cy - 11.4, cz: 44.2, rx: 6.2, ry: 5.4, rz: 6.4) { _, _, _, _ in starPearl }
            for i in 0..<28 {
                let a = Float(i) / 28.0 * Float.pi * 2.0
                g.fillSphere(cx: cx + cos(a) * 11.8, cy: cy - 15.0, cz: 44.2 + sin(a) * 12.8, rx: 1.7, ry: 1.6, rz: 1.7) { _, _, _, _ in brassRamp.sample(tone: 0.78, x: i, y: 1, z: 1, seed: 6, material: .metal) }
            }
            g.fillCapsule(from: SIMD3(cx - 14, cy - 0.2, 26.5), to: SIMD3(cx + 14, cy - 0.2, 26.5), rStart: 3.0, rEnd: 3.0) { _, _, _, _ in brassRamp.sample(tone: 0.68, x: 0, y: 0, z: 0, seed: 7, material: .metal) }
        }
        // Giant back astrolabe halo ring (r=34, reaching z=99, studded with 8 star-gems)!
        g.withBone(.crest) { g in
            for i in 0..<40 {
                let a = Float(i) / 40.0 * Float.pi * 2.0
                let isStar = (i % 5 == 0)
                let hx = cx + cos(a) * 34.0
                let hz = 64.0 + sin(a) * 33.0
                if hz > 99.5 { continue }
                g.fillSphere(cx: hx, cy: cy + 16.0, cz: hz, rx: isStar ? 2.8 : 1.7, ry: 1.6, rz: isStar ? 2.8 : 1.7) { _, _, _, _ in
                    isStar ? starPearl : brassRamp.sample(tone: 0.75, x: i, y: 2, z: 2, seed: 30, material: .metal)
                }
            }
        }
        g.withBone(.cape) { g in
            g.fillTrianglePlate(a: SIMD3(cx - 17, cy + 10, 54), b: SIMD3(cx + 17, cy + 10, 54), c: SIMD3(cx, cy + 34, 8), thickness: 2.2) { x, y, z, _, v in
                if v > 0.84 { return brassRamp.sample(tone: 0.76, x: x, y: y, z: z, seed: 8, material: .metal) }
                if fHashSimple(x, y, z) > 0.94 { return starPearl }
                return velvetRamp.sample(tone: 0.55 - v * 0.35, x: x, y: y, z: z, seed: 9)
            }
        }
        // Colossal V-shaped cathedral pauldrons + flaring gilded crescent fins (x=10..86)!
        for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
            g.withBone(ab) { g in
                g.fillRotatedEllipsoid(center: SIMD3(cx + sx * 25.0, cy - 0.6, 53.0), radii: SIMD3(12.8, 12.2, 10.6), rotY: sx * 0.40) { x, y, z, _ in
                    (z >= 58) ? brassRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 10, material: .metal)
                              : slateRamp.sample(tone: 0.52, x: x, y: y, z: z, seed: 11, material: .metal)
                }
                g.fillSpireBlade(from: SIMD3(cx + sx * 29.0, cy - 0.4, 57.5), to: SIMD3(cx + sx * 42.0, cy + 4.0, 82.0), widthVec: SIMD3(0, 1, 0), thickness: 2.2, rStart: 5.2, rEnd: 0.6) { _, _, _, t, _ in
                    t > 0.78 ? starPearl : brassRamp.sample(tone: 0.72, x: 0, y: 0, z: 0, seed: 19, material: .metal)
                }
                g.fillSweptCurve(points: [SIMD3(cx + sx * 25.4, cy - 0.6, 48.6), SIMD3(cx + sx * 31.0, cy - 6.4, 34.0), SIMD3(cx + sx * 29.8, cy - 13.0, 23.0)], radii: [6.8, 6.4, 6.8]) { x, y, z, t in
                    (t > 0.75) ? brassRamp.sample(tone: 0.72, x: x, y: y, z: z, seed: 12, material: .metal)
                               : velvetRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 13, material: .metal)
                }
                if sx > 0 {
                    // Gargantuan cosmic crescent claymore/halberd soaring to z=102 (Y-Z plane, edge facing -Y!)
                    g.fillCapsule(from: SIMD3(cx + 29.8, cy - 13.0, 10.0), to: SIMD3(cx + 29.8, cy - 17.5, 96.0), rStart: 2.3, rEnd: 2.1) { _, _, _, _ in brassRamp.sample(tone: 0.65, x: 0, y: 0, z: 0, seed: 14, material: .metal) }
                    g.fillSpireBlade(from: SIMD3(cx + 29.8, cy - 17.0, 34.0), to: SIMD3(cx + 29.8, cy - 23.8, 102.0), widthVec: SIMD3(0, -1, 0), thickness: 2.3, rStart: 10.5, rEnd: 0.8) { x, y, z, t, e in
                        e < 0.25 ? brassRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 15, material: .metal)
                                 : (e > 0.78 ? starPearl : celadonBlade.sample(tone: 0.35 + e * 0.55 + t * 0.1, x: x, y: y, z: z, seed: 16, material: .crystal))
                    }
                }
            }
        }
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 3.8, 60.4), radii: SIMD3(9.8, 9.2, 9.0)) { x, y, z, _ in
                velvetRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 17, material: .metal)
            }
            // Towering wide sweeping celestial crescent horns reaching z=97!
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(cx + sx * 7.6, cy - 4.2, 64.6), SIMD3(cx + sx * 24.5, cy - 7.8, 76.8), SIMD3(cx + sx * 16.5, cy - 12.8, 97.0)], radii: [3.6, 2.5, 0.85]) { x, y, z, t in
                    brassRamp.sample(tone: 0.48 + t * 0.48, x: x, y: y, z: z, seed: 18, material: .metal)
                }
            }
            sculptEye(&g, at: SIMD3(cx - 4.2, cy - 12.4, 61.6), frontIsPosY: false, irisHex: 0xFFF2C8, socketRadius: 2.0, emissiveIris: true)
            sculptEye(&g, at: SIMD3(cx + 4.2, cy - 12.4, 61.6), frontIsPosY: false, irisHex: 0xFFF2C8, socketRadius: 2.0, emissiveIris: true)
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EBD4, coolShadowHex: 0x262946, strength: 0.34, mottle: 0.12, seed: 122)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.3125, skipBottomFaceAtZ0: true)
    }

    @inline(__always)
    private static func fHashSimple(_ x: Int, _ y: Int, _ z: Int) -> Float {
        var h = UInt32(bitPattern: Int32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ z &* 2147483647))
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0xFFFF) / 65535.0
    }
}

// MARK: - Sculpted 3D Micro-Voxel Creature Elemental Particle Aura System

struct VoxelCreatureAuraParticle {
    enum Shape { case flameWisp, frostPlume, starCross, runeRing, petalLeaf, prismShard }
    let shape: Shape
    let localOffset: SIMD3<Float>
    let rotEuler: SIMD3<Float>
    let scale: SIMD3<Float>
    let tint: SIMD4<Float>
    let emissive: Float
    let translucent: Bool
}

enum VoxelCreatureAura {
    @inline(__always)
    private static func lifeEnv(_ cycle: Float) -> Float {
        let s = max(0.0, sin(max(0.0, min(1.0, cycle)) * Float.pi))
        return pow(s, 0.72)
    }

    static func particles(for species: String, isBoss: Bool, time: Float, phase: Float) -> [VoxelCreatureAuraParticle] {
        var out: [VoxelCreatureAuraParticle] = []
        let t = time + phase * 1.3

        switch species {
        case "frostPhoenix":
            // 16 particles: 1 gossamer filigree runeRing under tail + 6 swept frostPlume ice-feathers streaming off wingtips + 9 varied starCross aurora glints
            out.reserveCapacity(16)
            out.append(VoxelCreatureAuraParticle(
                shape: .runeRing,
                localOffset: SIMD3(0, 1.8, 1.2),
                rotEuler: SIMD3(0, 0, t * 0.42),
                scale: SIMD3(2.75, 2.75, 1.0),
                tint: SIMD4(0.48, 0.90, 1.0, 0.72),
                emissive: 0.92, translucent: true
            ))
            for i in 0..<6 {
                let fi = Float(i)
                let side: Float = (i % 2 == 0) ? -1.0 : 1.0
                let cycle = (t * 0.36 + fi * 0.166).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let wx = side * (16.2 + sin(fi * 2.1 + t * 1.1) * 3.8 + cycle * 2.4)
                let wy = -2.0 + cycle * 20.0
                let wz = 14.5 + cos(fi * 1.7 + t * 1.4) * 5.0 - cycle * 4.5
                out.append(VoxelCreatureAuraParticle(
                    shape: .frostPlume,
                    localOffset: SIMD3(wx, wy, wz),
                    rotEuler: SIMD3(1.18 + sin(t + fi) * 0.18, side * 0.32, side * 0.25 + t * 0.25),
                    scale: SIMD3(0.85 * env + 0.10, 0.85 * env + 0.10, 1.05 * env + 0.12),
                    tint: i % 2 == 0 ? SIMD4(0.56, 0.92, 1.0, 1.0) : SIMD4(0.76, 0.88, 1.0, 1.0),
                    emissive: 0.86, translucent: false
                ))
            }
            for i in 0..<9 {
                let fi = Float(i)
                let ang = t * (i % 2 == 0 ? 0.92 : -0.78) + fi * 2.39996
                let r: Float = 11.5 + (fi.truncatingRemainder(dividingBy: 3.0)) * 3.6
                let sz: Float = 0.45 + 0.50 * abs(sin(t * 2.4 + fi * 1.9))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r + 2.0, 7.5 + sin(t * 1.9 + fi * 1.3) * 8.0 + fi * 1.6),
                    rotEuler: SIMD3(t * 0.7 + fi, t * 0.9, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 3 == 0 ? SIMD4(1.0, 0.90, 0.58, 1.0) : SIMD4(0.62, 0.95, 1.0, 1.0),
                    emissive: 1.08, translucent: false
                ))
            }

        case "ruinDragon":
            // 16 particles: 7 curving sculpted flameWisp fire tongues rising smoothly + 9 fine starCross micro-cinders
            out.reserveCapacity(16)
            for i in 0..<7 {
                let fi = Float(i)
                let cycle = (t * 0.44 + fi * 0.1428).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = fi * (Float.pi * 2.0 / 7.0) + t * 0.55 + cycle * 0.85
                let r: Float = 15.5 + (fi.truncatingRemainder(dividingBy: 2.0)) * 3.6
                let sc = 0.40 + 0.95 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .flameWisp,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 1.8 + cycle * 19.5),
                    rotEuler: SIMD3(sin(t * 1.8 + fi) * 0.22, cos(t * 1.5 + fi) * 0.22, ang + t * 0.6),
                    scale: SIMD3(sc * 0.95, sc * 0.95, sc * 1.25),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.74, 0.30, 1.0) : SIMD4(1.0, 0.44, 0.18, 1.0),
                    emissive: 1.02, translucent: false
                ))
            }
            for i in 0..<9 {
                let fi = Float(i)
                let cycle = (t * 0.58 + fi * 0.111).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = -t * 0.72 + fi * 2.39996
                let r: Float = 13.5 + cycle * 5.8
                let sz: Float = (0.38 + 0.37 * env)
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 6.0 + cycle * 24.0),
                    rotEuler: SIMD3(t * 1.2 + fi, t * 0.8, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 3 == 0 ? SIMD4(1.0, 0.86, 0.44, 1.0) : SIMD4(1.0, 0.56, 0.24, 1.0),
                    emissive: 1.12, translucent: false
                ))
            }

        case "eclipseBehemoth":
            // 16 particles: 2 counter-rotating razor-thin filigree astrolabe halos behind shoulders + 10 golden-angle starCross constellation stars + 4 slender violet prismShard needles
            out.reserveCapacity(16)
            out.append(VoxelCreatureAuraParticle(
                shape: .runeRing,
                localOffset: SIMD3(0, 6.2, 20.0),
                rotEuler: SIMD3(1.18, 0.22, t * 0.45),
                scale: SIMD3(2.65, 2.65, 1.0),
                tint: SIMD4(1.0, 0.88, 0.56, 0.75),
                emissive: 0.94, translucent: true
            ))
            out.append(VoxelCreatureAuraParticle(
                shape: .runeRing,
                localOffset: SIMD3(0, 6.2, 20.0),
                rotEuler: SIMD3(1.18, -0.22, -t * 0.45),
                scale: SIMD3(2.15, 2.15, 1.0),
                tint: SIMD4(0.58, 0.94, 1.0, 0.65),
                emissive: 0.88, translucent: true
            ))
            for i in 0..<10 {
                let fi = Float(i)
                let ang = t * (i % 2 == 0 ? 0.65 : -0.52) + fi * 2.39996
                let tilt: Float = (i % 2 == 0) ? 0.52 : -0.44
                let r: Float = 15.8 + (fi.truncatingRemainder(dividingBy: 3.0)) * 2.2
                let sz: Float = 0.42 + 0.63 * abs(sin(t * 2.0 + fi * 1.3))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r * cos(tilt) + 1.5, 17.5 + sin(ang) * r * sin(tilt)),
                    rotEuler: SIMD3(t * 0.6 + fi, t * 0.8, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.88, 0.50, 1.0) : SIMD4(0.56, 0.94, 0.96, 1.0),
                    emissive: 1.12, translucent: false
                ))
            }
            for i in 0..<4 {
                let fi = Float(i)
                let ang = -t * 0.60 + fi * (Float.pi * 0.5)
                out.append(VoxelCreatureAuraParticle(
                    shape: .prismShard,
                    localOffset: SIMD3(cos(ang) * 16.5, sin(ang) * 14.5 + 3.0, 12.0 + sin(t * 1.6 + fi) * 4.5),
                    rotEuler: SIMD3(0.28, sin(t + fi) * 0.35, ang),
                    scale: SIMD3(0.75, 0.75, 1.25),
                    tint: SIMD4(0.76, 0.58, 1.0, 1.0),
                    emissive: 0.92, translucent: false
                ))
            }
            // 3 sliding golden-celadon glints riding upward along cosmic halberd blade!
            for i in 0..<3 {
                let fi = Float(i)
                let cycle = (t * 0.56 + fi * 0.333).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let sz: Float = 0.42 + 0.54 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(9.3 + sin(t * 2.4 + fi) * 0.35, -6.0, 11.0 + cycle * 20.5),
                    rotEuler: SIMD3(t * 1.4 + fi, t * 0.9, 0.4),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.92, 0.56, 1.0) : SIMD4(0.58, 0.98, 0.94, 1.0),
                    emissive: 1.18, translucent: false
                ))
            }

        case "crystalGolem":
            // 14 particles: 8 asymmetric hovering prismShard beveled obelisks + 6 crisp starCross spire glints
            out.reserveCapacity(14)
            for i in 0..<8 {
                let fi = Float(i)
                let ang = t * (i % 2 == 0 ? 0.62 : -0.50) + fi * (Float.pi * 2.0 / 8.0)
                let r: Float = i % 2 == 0 ? 18.2 : 15.6
                let sc: Float = 0.85 + 0.53 * abs(sin(fi * 1.7))
                out.append(VoxelCreatureAuraParticle(
                    shape: .prismShard,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 9.5 + (i % 3 == 0 ? 8.5 : Float(i % 3) * 3.5) + sin(t * 1.7 + fi) * 2.6),
                    rotEuler: SIMD3(0.22 + sin(fi) * 0.25, cos(t * 0.8 + fi) * 0.35, ang + t * 0.4),
                    scale: SIMD3(sc * 0.92, sc * 0.92, sc * 1.15),
                    tint: i % 2 == 0 ? SIMD4(0.80, 0.54, 1.0, 1.0) : SIMD4(0.38, 0.96, 0.92, 1.0),
                    emissive: 0.92, translucent: false
                ))
            }
            for i in 0..<6 {
                let fi = Float(i)
                let ang = -t * 0.85 + fi * (Float.pi * 2.0 / 6.0)
                let sz: Float = 0.44 + 0.42 * abs(sin(t * 2.6 + fi * 1.4))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 14.5, sin(ang) * 14.5, 19.0 + sin(t * 2.1 + fi) * 5.0),
                    rotEuler: SIMD3(t + fi, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 2 == 0 ? SIMD4(0.88, 0.68, 1.0, 1.0) : SIMD4(0.58, 1.0, 0.96, 1.0),
                    emissive: 1.06, translucent: false
                ))
            }

        case "thornTreant":
            // 16 particles: 8 gently tumbling cupped petalLeaf blossoms & sage leaves + 8 warm golden starCross forest fireflies
            out.reserveCapacity(16)
            for i in 0..<8 {
                let fi = Float(i)
                let cycle = (t * 0.24 + fi * 0.125).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = fi * 2.39996 + sin(t * 0.9 + fi) * 0.45
                let r: Float = 14.5 + (fi.truncatingRemainder(dividingBy: 3.0)) * 2.0
                let sc = 0.35 + 0.78 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .petalLeaf,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 29.0 - cycle * 27.0),
                    rotEuler: SIMD3(sin(t * 2.0 + fi) * 0.85, cycle * 4.2, ang + cos(t + fi) * 0.5),
                    scale: SIMD3(sc, sc, sc),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.74, 0.84, 1.0) : SIMD4(0.62, 0.90, 0.62, 1.0),
                    emissive: 0.32, translucent: false
                ))
            }
            for i in 0..<8 {
                let fi = Float(i)
                let ang = t * 0.48 + fi * (Float.pi * 2.0 / 8.0)
                let r: Float = 14.8 + sin(t * 1.1 + fi * 1.7) * 2.6
                let sz: Float = 0.42 + 0.36 * abs(sin(t * 2.2 + fi * 1.6))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 9.5 + sin(t * 1.8 + fi * 1.3) * 6.5),
                    rotEuler: SIMD3(t * 0.4, t * 0.6, fi),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.88, 0.44, 1.0),
                    emissive: 1.10, translucent: false
                ))
            }

        case "mushroomKing":
            // 14 particles: 8 glowing gold/rose starCross spores + 6 drifting petalLeaf spore-wisps beneath wide cap
            out.reserveCapacity(14)
            for i in 0..<8 {
                let fi = Float(i)
                let cycle = (t * 0.28 + fi * 0.125).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = fi * 0.785 + sin(t * 0.8 + fi) * 0.35
                let r: Float = 12.0 + cycle * 5.5
                let sz: Float = (0.38 + 0.30 * env)
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 18.0 - cycle * 15.0 + sin(t * 2.2 + fi) * 1.0),
                    rotEuler: SIMD3(t * 0.5 + fi, t * 0.4, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 3 == 0 ? SIMD4(1.0, 0.68, 0.80, 1.0) : SIMD4(1.0, 0.88, 0.46, 1.0),
                    emissive: 0.98, translucent: false
                ))
            }
            for i in 0..<6 {
                let fi = Float(i)
                let cycle = (t * 0.22 + fi * 0.166).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = fi * 1.047 - t * 0.35
                let r: Float = 13.0 + cycle * 4.5
                let sc = 0.32 + 0.62 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .petalLeaf,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 16.5 - cycle * 13.5),
                    rotEuler: SIMD3(cycle * 3.0, sin(t + fi) * 0.7, ang),
                    scale: SIMD3(sc, sc, sc),
                    tint: i % 2 == 0 ? SIMD4(0.98, 0.80, 0.68, 1.0) : SIMD4(0.94, 0.64, 0.76, 1.0),
                    emissive: 0.42, translucent: false
                ))
            }
            // 2 golden spore glints orbiting tall spore-lantern scepter tip
            for i in 0..<2 {
                let fi = Float(i)
                let ang = t * 1.9 + fi * Float.pi
                let sz: Float = 0.42 + 0.24 * abs(sin(t * 2.8 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(8.9 + cos(ang) * 2.2, -5.5 + sin(ang) * 2.2, 28.2 + sin(t * 2.2 + fi) * 1.2),
                    rotEuler: SIMD3(t * 0.9, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.90, 0.46, 1.0),
                    emissive: 1.15, translucent: false
                ))
            }

        case "frostAlphaWolf":
            // 12 particles: 6 swept frostPlume blizzard ice-feathers streaming backward + 6 crisp cyan starCross frost glints
            out.reserveCapacity(12)
            for i in 0..<6 {
                let fi = Float(i)
                let side: Float = (i % 2 == 0) ? -1.0 : 1.0
                let cycle = (t * 0.46 + fi * 0.166).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                out.append(VoxelCreatureAuraParticle(
                    shape: .frostPlume,
                    localOffset: SIMD3(side * (9.2 + sin(fi + t) * 2.0), 8.0 - cycle * 22.0, 6.0 + (fi.truncatingRemainder(dividingBy: 3.0)) * 3.2),
                    rotEuler: SIMD3(-1.15, side * 0.25, side * 0.18),
                    scale: SIMD3(0.75 * env + 0.10, 0.75 * env + 0.10, 0.90 * env + 0.12),
                    tint: SIMD4(0.54, 0.92, 1.0, 1.0),
                    emissive: 0.88, translucent: false
                ))
            }
            for i in 0..<6 {
                let fi = Float(i)
                let ang = t * 1.1 + fi * (Float.pi * 2.0 / 6.0)
                let sz: Float = 0.38 + 0.38 * abs(sin(t * 2.5 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 11.2, sin(ang) * 13.5, 6.0 + sin(t * 2.0 + fi) * 3.8),
                    rotEuler: SIMD3(t * 0.8, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(0.68, 0.96, 1.0, 1.0),
                    emissive: 1.05, translucent: false
                ))
            }

        case "goblinWarlord":
            // 12 particles: 3 outer + 3 blade/censer-anchored flameWisps + 6 crimson-gold starCross forge sparks
            out.reserveCapacity(12)
            for i in 0..<3 {
                let fi = Float(i)
                let cycle = (t * 0.50 + fi * 0.333).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = fi * 2.094 + t * 0.72
                let r: Float = 14.0
                let sc = 0.38 + 0.72 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .flameWisp,
                    localOffset: SIMD3(cos(ang) * r, sin(ang) * r, 4.5 + cycle * 17.5),
                    rotEuler: SIMD3(sin(t + fi) * 0.2, cos(t + fi) * 0.2, ang),
                    scale: SIMD3(sc * 0.80, sc * 0.80, sc * 1.02),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.72, 0.28, 1.0) : SIMD4(1.0, 0.40, 0.20, 1.0),
                    emissive: 1.0, translucent: false
                ))
            }
            // 2 flameWisps rising directly from molten executioner axe blade + 1 from fire censer!
            for i in 0..<2 {
                let fi = Float(i)
                let cycle = (t * 0.68 + fi * 0.5).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let sc = 0.34 + 0.62 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .flameWisp,
                    localOffset: SIMD3(8.5 + sin(t * 2.4 + fi) * 0.5, -9.5, 16.0 + cycle * 13.0),
                    rotEuler: SIMD3(0.18, sin(t + fi) * 0.2, fi),
                    scale: SIMD3(sc * 0.75, sc * 0.75, sc * 1.05),
                    tint: i == 0 ? SIMD4(1.0, 0.78, 0.26, 1.0) : SIMD4(1.0, 0.42, 0.16, 1.0),
                    emissive: 1.15, translucent: false
                ))
            }
            let cCycle = (t * 0.62).truncatingRemainder(dividingBy: 1.0)
            let cSc = 0.38 + 0.68 * lifeEnv(cCycle)
            out.append(VoxelCreatureAuraParticle(
                shape: .flameWisp,
                localOffset: SIMD3(-8.9, -5.2, 9.0 + cCycle * 5.2),
                rotEuler: SIMD3(0.12, cos(t * 2.0) * 0.2, t * 0.5),
                scale: SIMD3(cSc * 0.78, cSc * 0.78, cSc * 1.05),
                tint: SIMD4(1.0, 0.76, 0.24, 1.0),
                emissive: 1.16, translucent: false
            ))
            for i in 0..<6 {
                let fi = Float(i)
                let cycle = (t * 0.64 + fi * 0.166).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = -t * 0.85 + fi * 1.047
                let sz: Float = 0.34 + 0.34 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 14.5, sin(ang) * 14.5, 6.0 + cycle * 22.0),
                    rotEuler: SIMD3(t, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.84, 0.38, 1.0) : SIMD4(1.0, 0.44, 0.26, 1.0),
                    emissive: 1.10, translucent: false
                ))
            }

        case "caveTroll":
            // 10 particles: 5 drifting mossy petalLeaf cavern wisps + 5 warm amber starCross fireflies
            out.reserveCapacity(10)
            for i in 0..<5 {
                let fi = Float(i)
                let cycle = (t * 0.28 + fi * 0.20).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = t * 0.45 + fi * (Float.pi * 2.0 / 5.0)
                let sc = 0.34 + 0.68 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .petalLeaf,
                    localOffset: SIMD3(cos(ang) * 14.8, sin(ang) * 14.8, 3.0 + cycle * 16.5),
                    rotEuler: SIMD3(cycle * 3.0, t * 0.6 + fi, ang),
                    scale: SIMD3(sc, sc, sc),
                    tint: SIMD4(0.68, 0.86, 0.50, 1.0),
                    emissive: 0.35, translucent: false
                ))
            }
            for i in 0..<5 {
                let fi = Float(i)
                let ang = -t * 0.62 + fi * (Float.pi * 2.0 / 5.0)
                let sz: Float = 0.38 + 0.34 * abs(sin(t * 2.0 + fi * 1.4))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 15.2, sin(ang) * 15.2, 8.0 + sin(t * 1.6 + fi) * 5.0),
                    rotEuler: SIMD3(t * 0.4, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.84, 0.44, 1.0),
                    emissive: 1.02, translucent: false
                ))
            }
            // 2 subtle amber sparks rising near giant spiked war-club head
            for i in 0..<2 {
                let fi = Float(i)
                let cycle = (t * 0.50 + fi * 0.5).truncatingRemainder(dividingBy: 1.0)
                let sz: Float = 0.34 + 0.24 * lifeEnv(cycle)
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(9.0 + sin(t * 2.2 + fi) * 1.1, -5.5 + cos(t * 1.8 + fi) * 0.8, 25.0 + cycle * 4.5),
                    rotEuler: SIMD3(t * 0.8, fi, 0.3),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.82, 0.38, 1.0),
                    emissive: 1.06, translucent: false
                ))
            }

        case "runeKnight":
            // 8 particles: 4 hovering cyan prismShard obelisks + 4 crisp starCross rune glints
            out.reserveCapacity(8)
            for i in 0..<4 {
                let fi = Float(i)
                let ang = t * 0.95 + fi * (Float.pi * 0.5)
                out.append(VoxelCreatureAuraParticle(
                    shape: .prismShard,
                    localOffset: SIMD3(cos(ang) * 9.8, sin(ang) * 9.8, 7.5 + sin(t * 2.0 + fi) * 2.6),
                    rotEuler: SIMD3(0.24, sin(t + fi) * 0.3, ang),
                    scale: SIMD3(0.68, 0.68, 0.92),
                    tint: SIMD4(0.42, 0.92, 1.0, 1.0),
                    emissive: 0.94, translucent: false
                ))
            }
            for i in 0..<4 {
                let fi = Float(i)
                let ang = -t * 1.15 + fi * (Float.pi * 0.5) + 0.4
                let sz: Float = 0.38 + 0.32 * abs(sin(t * 2.6 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 10.6, sin(ang) * 10.6, 11.0 + sin(t * 1.9 + fi) * 3.5),
                    rotEuler: SIMD3(t * 0.8, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(0.68, 0.96, 1.0, 1.0),
                    emissive: 1.08, translucent: false
                ))
            }
            // 2 icy-cyan rune glints gliding upward along colossal claymore blade!
            for i in 0..<2 {
                let fi = Float(i)
                let cycle = (t * 0.58 + fi * 0.5).truncatingRemainder(dividingBy: 1.0)
                let sz: Float = 0.36 + 0.38 * lifeEnv(cycle)
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(4.25, -3.0, 7.0 + cycle * 14.0),
                    rotEuler: SIMD3(t * 1.2 + fi, fi, 0.2),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(0.62, 0.96, 1.0, 1.0),
                    emissive: 1.18, translucent: false
                ))
            }

        case "emberLizard":
            // 7 particles: 4 curving flameWisp tongues + 3 golden starCross cinders
            out.reserveCapacity(7)
            for i in 0..<4 {
                let fi = Float(i)
                let cycle = (t * 0.58 + fi * 0.25).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let sc = 0.30 + 0.58 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .flameWisp,
                    localOffset: SIMD3(sin(t * 2.2 + fi * 1.6) * 5.6, -5.5 + fi * 3.2, 2.5 + cycle * 9.5),
                    rotEuler: SIMD3(0.15, sin(t + fi) * 0.2, fi),
                    scale: SIMD3(sc * 0.85, sc * 0.85, sc * 1.0),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.72, 0.26, 1.0) : SIMD4(1.0, 0.42, 0.16, 1.0),
                    emissive: 1.02, translucent: false
                ))
            }
            for i in 0..<3 {
                let fi = Float(i)
                let cycle = (t * 0.72 + fi * 0.333).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let sz: Float = 0.30 + 0.26 * env
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(t * 1.8 + fi * 2.1) * 6.5, -2.0 + fi * 2.5, 5.0 + cycle * 9.0),
                    rotEuler: SIMD3(t, fi, 0),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.84, 0.38, 1.0),
                    emissive: 1.08, translucent: false
                ))
            }

        case "goblinShaman":
            // 6 particles: 4 warm moon-lantern starCross wisps + 2 cyan prismShard charms
            out.reserveCapacity(6)
            for i in 0..<4 {
                let fi = Float(i)
                let ang = t * 0.90 + fi * (Float.pi * 0.5)
                let sz: Float = 0.36 + 0.28 * abs(sin(t * 2.1 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 9.0, sin(ang) * 9.0, 10.5 + sin(t * 1.8 + fi) * 3.0),
                    rotEuler: SIMD3(t * 0.6, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.88, 0.48, 1.0) : SIMD4(0.80, 0.64, 1.0, 1.0),
                    emissive: 1.05, translucent: false
                ))
            }
            for i in 0..<2 {
                let fi = Float(i)
                let ang = -t * 0.72 + fi * Float.pi
                out.append(VoxelCreatureAuraParticle(
                    shape: .prismShard,
                    localOffset: SIMD3(cos(ang) * 8.6, sin(ang) * 8.6, 8.5 + sin(t * 1.6 + fi) * 2.4),
                    rotEuler: SIMD3(0.2, t * 0.5, ang),
                    scale: SIMD3(0.62, 0.62, 0.82),
                    tint: SIMD4(0.56, 0.96, 0.92, 1.0),
                    emissive: 0.90, translucent: false
                ))
            }
            // 2 warm moon-gold wisps orbiting shepherd staff lantern
            for i in 0..<2 {
                let fi = Float(i)
                let ang = t * 2.0 + fi * Float.pi
                let sz: Float = 0.34 + 0.22 * abs(sin(t * 2.4 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(4.0 + cos(ang) * 1.4, -5.5 + sin(ang) * 1.4, 16.4 + sin(t * 2.0 + fi) * 0.8),
                    rotEuler: SIMD3(t * 0.8, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.90, 0.52, 1.0),
                    emissive: 1.14, translucent: false
                ))
            }

        case "brambleSprite":
            // 8 particles: 5 swirling cupped sakura petalLeafs + 3 golden dew starCross glints
            out.reserveCapacity(8)
            for i in 0..<5 {
                let fi = Float(i)
                let ang = t * 0.88 + fi * (Float.pi * 2.0 / 5.0)
                out.append(VoxelCreatureAuraParticle(
                    shape: .petalLeaf,
                    localOffset: SIMD3(cos(ang) * 8.6, sin(ang) * 8.6, 8.5 + sin(t * 1.9 + fi) * 3.4),
                    rotEuler: SIMD3(sin(t + fi) * 0.7, t * 0.8, ang),
                    scale: SIMD3(0.82, 0.82, 0.82),
                    tint: i % 2 == 0 ? SIMD4(1.0, 0.70, 0.82, 1.0) : SIMD4(0.68, 0.92, 0.64, 1.0),
                    emissive: 0.34, translucent: false
                ))
            }
            for i in 0..<3 {
                let fi = Float(i)
                let ang = -t * 0.75 + fi * (Float.pi * 2.0 / 3.0)
                let sz: Float = 0.32 + 0.24 * abs(sin(t * 2.4 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 8.2, sin(ang) * 8.2, 10.5 + cos(t * 1.8 + fi) * 2.8),
                    rotEuler: SIMD3(t * 0.6, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.90, 0.48, 1.0),
                    emissive: 1.02, translucent: false
                ))
            }

        case "shadowOwl":
            // 7 particles: 4 drifting moonlight frostPlume feathers + 3 gold starlight starCross glints
            out.reserveCapacity(7)
            for i in 0..<4 {
                let fi = Float(i)
                let side: Float = (i % 2 == 0) ? -1.0 : 1.0
                let cycle = (t * 0.34 + fi * 0.25).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                out.append(VoxelCreatureAuraParticle(
                    shape: .frostPlume,
                    localOffset: SIMD3(side * (9.5 + sin(t + fi) * 2.0), -1.0 + cycle * 12.0, 9.0 - cycle * 4.5 + fi),
                    rotEuler: SIMD3(1.1, side * 0.3, ang2(t, fi)),
                    scale: SIMD3(0.58 * env + 0.10, 0.58 * env + 0.10, 0.72 * env + 0.12),
                    tint: SIMD4(0.76, 0.86, 1.0, 1.0),
                    emissive: 0.78, translucent: false
                ))
            }
            for i in 0..<3 {
                let fi = Float(i)
                let ang = -t * 0.85 + fi * (Float.pi * 2.0 / 3.0)
                let sz: Float = 0.34 + 0.26 * abs(sin(t * 2.2 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 11.2, sin(ang) * 8.6, 8.5 + sin(t * 1.9 + fi) * 2.8),
                    rotEuler: SIMD3(t * 0.7, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(1.0, 0.88, 0.48, 1.0),
                    emissive: 1.05, translucent: false
                ))
            }

        case "stoneGuardian":
            // 7 particles: 4 rising seafoam-opal prismShards + 3 tiny opal starCross glints
            out.reserveCapacity(7)
            for i in 0..<4 {
                let fi = Float(i)
                let cycle = (t * 0.36 + fi * 0.25).truncatingRemainder(dividingBy: 1.0)
                let env = lifeEnv(cycle)
                let ang = t * 0.65 + fi * (Float.pi * 0.5)
                out.append(VoxelCreatureAuraParticle(
                    shape: .prismShard,
                    localOffset: SIMD3(cos(ang) * 9.8, sin(ang) * 9.8, 3.5 + cycle * 12.5),
                    rotEuler: SIMD3(0.18, sin(t + fi) * 0.25, ang),
                    scale: SIMD3(0.62 * env + 0.14, 0.62 * env + 0.14, 0.85 * env + 0.18),
                    tint: SIMD4(0.42, 0.96, 0.90, 1.0),
                    emissive: 0.90, translucent: false
                ))
            }
            for i in 0..<3 {
                let fi = Float(i)
                let ang = -t * 0.80 + fi * (Float.pi * 2.0 / 3.0)
                let sz: Float = 0.34 + 0.24 * abs(sin(t * 2.0 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 9.4, sin(ang) * 9.4, 9.5 + sin(t * 1.8 + fi) * 2.6),
                    rotEuler: SIMD3(t * 0.5, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: SIMD4(0.58, 1.0, 0.94, 1.0),
                    emissive: 1.04, translucent: false
                ))
            }

        case "stingWasp":
            // 5 tiny buzzing amber/jade starCross pollen glints
            out.reserveCapacity(5)
            for i in 0..<5 {
                let fi = Float(i)
                let ang = t * 2.1 + fi * (Float.pi * 2.0 / 5.0)
                let sz: Float = 0.30 + 0.20 * abs(sin(t * 3.8 + fi))
                out.append(VoxelCreatureAuraParticle(
                    shape: .starCross,
                    localOffset: SIMD3(cos(ang) * 8.2, sin(ang) * 8.4, 6.2 + sin(t * 3.6 + fi) * 2.2),
                    rotEuler: SIMD3(t * 1.8, fi, ang),
                    scale: SIMD3(sz, sz, sz),
                    tint: i % 2 == 0 ? SIMD4(0.54, 0.98, 0.54, 1.0) : SIMD4(1.0, 0.86, 0.36, 1.0),
                    emissive: 0.98, translucent: false
                ))
            }

        default:
            // Regular critters have zero aura unless promoted to Boss/Champion!
            if isBoss {
                out.reserveCapacity(6)
                for i in 0..<6 {
                    let fi = Float(i)
                    let ang = t * 0.95 + fi * (Float.pi * 2.0 / 6.0)
                    let sz: Float = 0.42 + 0.28 * abs(sin(t * 2.4 + fi))
                    out.append(VoxelCreatureAuraParticle(
                        shape: .starCross,
                        localOffset: SIMD3(cos(ang) * 9.8, sin(ang) * 9.8, 6.5 + sin(t * 2.0 + fi) * 2.8),
                        rotEuler: SIMD3(t * 0.7, fi, ang),
                        scale: SIMD3(sz, sz, sz),
                        tint: SIMD4(1.0, 0.88, 0.42, 1.0),
                        emissive: 1.08, translucent: false
                    ))
                }
            }
        }
        return out
    }

    @inline(__always)
    private static func ang2(_ t: Float, _ fi: Float) -> Float {
        sin(t * 0.8 + fi) * 0.4
    }
}

// MARK: - Dynamic Hero Enchanted Weapon Aura (Tracks Mode 2 Right-Arm Pivot!)

enum VoxelHeroWeaponAura {
    @inline(__always)
    private static func lifeEnv(_ cycle: Float) -> Float {
        let s = max(0.0, sin(max(0.0, min(1.0, cycle)) * Float.pi))
        return pow(s, 0.72)
    }

    @inline(__always)
    private static func smoothstep(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
        let t = max(0.0, min(1.0, (x - e0) / max(1e-5, e1 - e0)))
        return t * t * (3.0 - 2.0 * t)
    }

    private static func rotArm(_ p: SIMD3<Float>, pivot: SIMD3<Float>, rx: Float, rz: Float) -> SIMD3<Float> {
        var d = p - pivot
        let cx = cos(rx), sx = sin(rx)
        d = SIMD3(d.x, d.y * cx - d.z * sx, d.y * sx + d.z * cx)
        let cz = cos(rz), sz = sin(rz)
        d = SIMD3(d.x * cz - d.y * sz, d.x * sz + d.y * cz, d.z)
        return pivot + d
    }

    static func particles(archetype: VoxelHeroArchetype, star: Int, time: Float, phase: Float, actionProgress: Float) -> [VoxelCreatureAuraParticle] {
        let fallback = VoxelHeroStyle.fromGeneric(archetype: archetype, sideIndex: 0, star: star)
        return particles(style: fallback, time: time, phase: phase, actionProgress: actionProgress)
    }

    static func particles(style: VoxelHeroStyle, time: Float, phase: Float, actionProgress: Float) -> [VoxelCreatureAuraParticle] {
        let archetype = style.archetype
        let star = style.star
        let hasSet = style.activeSetTheme != nil
        let hasHighGear = max(style.weaponRarity, max(style.armorRarity, style.accessoryRarity)) >= 3 || style.weaponForge >= 1
        if star <= 1 && !hasSet && !hasHighGear && (archetype == .knight || archetype == .ranger) { return [] }

        let theme = style.effectiveTheme
        let tPal = theme.palette
        let primaryCol = SIMD4<Float>(tPal.auraRGB, 1.0)
        let secondaryCol = SIMD4<Float>(tPal.secondaryRGB, 1.0)

        let t = time + phase * 1.1
        let isAtk = actionProgress > 0.01 && actionProgress <= 1.2
        let a = max(0.0, min(1.0, actionProgress))
        let wind = isAtk ? (smoothstep(0.0, 0.18, a) * (1.0 - smoothstep(0.24, 0.36, a))) : 0.0
        let strike = isAtk ? (smoothstep(0.24, 0.38, a) * (1.0 - smoothstep(0.44, 0.58, a))) : 0.0
        let follow = isAtk ? (smoothstep(0.44, 0.56, a) * (1.0 - smoothstep(0.66, 0.96, a))) : 0.0
        let atkSurge: Float = isAtk ? sin(a * Float.pi) : 0.0
        let surgeBoost: Float = 1.0 + 0.48 * atkSurge

        var rx: Float = sin(t * 2.4 + phase) * 0.07
        var rz: Float = 0.0
        if isAtk {
            switch archetype {
            case .ranger:
                rx = -0.22 * wind - 0.12 * strike + 0.10 * follow
                rz = 0.42 * (wind + strike) + 0.18 * follow
            case .mage:
                rx = -0.78 * wind + 0.92 * strike + 0.42 * follow
            case .paladin:
                rx = -0.96 * wind + 1.08 * strike + 1.28 * follow
            case .knight:
                rx = -0.82 * wind + 1.02 * strike + 1.22 * follow
                rz = 0.42 * wind - 0.58 * strike - 0.32 * follow
            }
        }
        let pivot = SIMD3<Float>(4.0, -0.5, 9.8)
        var out: [VoxelCreatureAuraParticle] = []
        let moteCount = hasSet ? 4 : (star >= 3 || style.weaponForge >= 2 ? 3 : 2)
        out.reserveCapacity(moteCount + 1)

        // Choose theme-specific floating atmospheric FX silhouette!
        let primaryShape: VoxelCreatureAuraParticle.Shape
        switch theme {
        case .wildwood, .oak: primaryShape = .petalLeaf
        case .ember, .dragon: primaryShape = .flameWisp
        case .frost, .gale: primaryShape = .frostPlume
        case .starlight, .astral, .aegis, .neutral: primaryShape = .starCross
        }

        for i in 0..<moteCount {
            let fi = Float(i)
            let cycle = (t * 0.56 + fi / Float(max(1, moteCount))).truncatingRemainder(dividingBy: 1.0)
            let env = lifeEnv(cycle)
            let baseLocal: SIMD3<Float>
            switch archetype {
            case .knight, .paladin:
                let ang = t * 1.9 + fi * 2.1
                baseLocal = SIMD3(5.15 + cos(ang) * 1.15, -2.75 + sin(ang) * 0.85, 8.2 + cycle * 9.8)
            case .mage:
                let ang = t * 1.85 + fi * (Float.pi * 2.0 / Float(max(1, moteCount)))
                baseLocal = SIMD3(5.15 + cos(ang) * 1.85, -2.85 + sin(ang) * 1.85, 17.6 + sin(t * 2.4 + fi) * 1.2)
            case .ranger:
                baseLocal = SIMD3(5.15 + sin(t * 2.1 + fi) * 0.65, -3.5 - cycle * 2.2, 8.4 + sin(fi * 2.1 + t) * 2.5)
            }
            let pos = rotArm(baseLocal, pivot: pivot, rx: rx, rz: rz)
            let usePrimary = (i % 2 == 0)
            let shape = usePrimary ? primaryShape : .starCross
            let baseSz: Float = (shape == .petalLeaf) ? 0.52 : (shape == .flameWisp ? 0.34 : (shape == .frostPlume ? 0.36 : 0.30))
            let sz = (baseSz + 0.28 * env) * surgeBoost * ((star >= 4 || hasSet) ? 1.12 : 1.0)
            let em: Float = (shape == .petalLeaf) ? 0.44 : (0.92 + 0.26 * atkSurge)
            out.append(VoxelCreatureAuraParticle(
                shape: shape,
                localOffset: pos,
                rotEuler: SIMD3(t * 1.1 + fi, t * 0.9, fi + (shape == .flameWisp ? 0.0 : sin(t + fi) * 0.4)),
                scale: SIMD3(sz, sz, sz * (shape == .flameWisp ? 1.3 : 1.0)),
                tint: usePrimary ? primaryCol : secondaryCol,
                emissive: em,
                translucent: false
            ))
        }

        // Active set bonus or high-tier hero crown piece -> miniature atmospheric rune ring / floating prism!
        if hasSet && (theme == .astral || theme == .starlight || theme == .aegis) {
            out.append(VoxelCreatureAuraParticle(
                shape: .runeRing,
                localOffset: SIMD3(0, 0, 1.35 + sin(t * 1.8 + phase) * 0.20),
                rotEuler: SIMD3(0, 0, t * 0.55 + phase),
                scale: SIMD3(0.46 * surgeBoost, 0.46 * surgeBoost, 0.42),
                tint: primaryCol,
                emissive: 0.72 + 0.22 * atkSurge,
                translucent: true
            ))
        } else if star >= 3 || style.weaponRarity >= 4 || style.weaponForge >= 2 {
            let ang = t * 1.5 + phase
            let lp: SIMD3<Float> = (archetype == .paladin)
                ? SIMD3(-6.9, -0.8, 8.6 + sin(t * 2.4) * 0.7)
                : SIMD3(5.15 + cos(ang) * 1.75, -2.8 + sin(ang) * 1.45, archetype == .mage ? 18.0 : 13.0 + sin(t * 2.0) * 1.4)
            out.append(VoxelCreatureAuraParticle(
                shape: (theme == .frost || theme == .astral || theme == .starlight) ? .prismShard : .starCross,
                localOffset: (archetype == .paladin) ? lp : rotArm(lp, pivot: pivot, rx: rx, rz: rz),
                rotEuler: SIMD3(0.20, t * 1.0, ang),
                scale: SIMD3(0.38 * surgeBoost, 0.38 * surgeBoost, 0.54 * surgeBoost),
                tint: secondaryCol,
                emissive: 0.90 + 0.24 * atkSurge,
                translucent: false
            ))
        }
        return out
    }
}
