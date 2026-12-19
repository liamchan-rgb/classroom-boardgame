import Foundation
import simd

// MARK: - Demo Preset & Scene Description

enum VoxelDemoPreset: String, CaseIterable, Identifiable {
    case meadow
    case skyIsland
    case battleArena

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meadow: return "林地秘境"
        case .skyIsland: return "天空浮岛"
        case .battleArena: return "3D 演武场"
        }
    }

    var icon: String {
        switch self {
        case .meadow: return "tree.fill"
        case .skyIsland: return "cloud.sun.fill"
        case .battleArena: return "shield.lefthalf.filled"
        }
    }
}

enum VoxelAnimationKind {
    case none
    case orbitWalk(center: SIMD3<Float>, radiusX: Float, radiusY: Float, speed: Float, phase: Float, bob: Float)
    case limbSwing(parentIndex: Int, pivot: SIMD3<Float>, speed: Float, phase: Float, angle: Float, sign: Float)
    case idleBounce(amplitude: Float, speed: Float, phase: Float)
    case rotateZ(speed: Float, bobAmp: Float, bobSpeed: Float)
    case orbitRing(tiltX: Float, tiltY: Float, speed: Float, phase: Float, bobAmp: Float, bobSpeed: Float)
    case floatCloud(amplitude: Float, speed: Float, phase: Float)
    case bannerWave(speed: Float, phase: Float)
    case campfireFlicker
    case waterDrop(baseZ: Float, span: Float, speed: Float, phase: Float)
    case weaponBob(parentIndex: Int, speed: Float, phase: Float)
}

struct VoxelPartMesh {
    let name: String
    let opaqueVertices: [VoxelVertex]
    let translucentVertices: [VoxelVertex]
    let basePosition: SIMD3<Float>
    let scale: Float
    let tint: SIMD4<Float>
    let emissiveBoost: Float
    let animation: VoxelAnimationKind
    /// Optional explicit parent attachment index in `dynamicParts` (used for hero limbs).
    let isHeroBody: Bool

    init(
        name: String,
        mesh: VoxelMeshData,
        basePosition: SIMD3<Float>,
        scale: Float = 1.0,
        tint: SIMD4<Float> = SIMD4(1, 1, 1, 1),
        emissiveBoost: Float = 0.0,
        animation: VoxelAnimationKind = .none,
        isHeroBody: Bool = false
    ) {
        self.name = name
        self.opaqueVertices = mesh.opaqueVertices
        self.translucentVertices = mesh.translucentVertices
        self.basePosition = basePosition
        self.scale = scale
        self.tint = tint
        self.emissiveBoost = emissiveBoost
        self.animation = animation
        self.isHeroBody = isHeroBody
    }
}

struct VoxelSceneAsset {
    let preset: VoxelDemoPreset
    let staticOpaque: [VoxelVertex]
    let staticTranslucent: [VoxelVertex]
    let dynamicParts: [VoxelPartMesh]
    let pedestalCenter: SIMD3<Float>
    let pedestalTargetWidth: Float
    let voxelCount: Int
    let cameraTarget: SIMD3<Float>
    let defaultDistance: Float
    let defaultYaw: Float
    let defaultPitch: Float
    let defaultSunAngle: Float
    let skyTop: SIMD3<Float>
    let skyHorizon: SIMD3<Float>
    let hazeColor: SIMD4<Float>
    let fogDensity: Float
}

// MARK: - Cohesive Palette Helpers

private enum VoxelPalette {
    // Meadow sunlit greens & earth
    static let grassTop: [UInt32] = [0x6CA843, 0x76B249, 0x629D3C, 0x7EB952]
    static let grassLush: [UInt32] = [0x589639, 0x4E8934, 0x66A442]
    static let meadowTrim = VoxelCell(hex: 0x4F8330)
    static let dirtWarm = VoxelCell(hex: 0x9C724A)
    static let dirtDark = VoxelCell(hex: 0x7A5536)
    static let stoneLight = VoxelCell(hex: 0xC6C2B5)
    static let stoneMid = VoxelCell(hex: 0xA8A498)
    static let stoneDark = VoxelCell(hex: 0x7D7A70)
    static let roadCobble: [UInt32] = [0xDECBA2, 0xD3BD90, 0xE6D6B0, 0xC8B084]
    static let waterDeep = VoxelCell(hex: 0x2F9EB8, alpha: 215, material: .water)
    static let waterMid = VoxelCell(hex: 0x47BBD1, alpha: 205, material: .water)
    static let waterFoam = VoxelCell(hex: 0xD9F6FB, alpha: 235, material: .water)
    static let woodLight = VoxelCell(hex: 0xB8824B)
    static let woodMid = VoxelCell(hex: 0x966335)
    static let woodDark = VoxelCell(hex: 0x6B4423)
    static let roofTerracotta = VoxelCell(hex: 0xC85A3F)
    static let roofTerracottaLight = VoxelCell(hex: 0xDC6D4D)
    static let roofTerracottaDark = VoxelCell(hex: 0x9E422C)
    static let tentCream = VoxelCell(hex: 0xF3E6C4)
    static let tentStripe = VoxelCell(hex: 0xC95240)
    static let lanternGlow = VoxelCell(hex: 0xFFD970, material: .emissive)
    static let crystalCyan = VoxelCell(hex: 0x6CF2FF, material: .emissive)
    static let fireCore = VoxelCell(hex: 0xFFF099, material: .emissive)
    static let fireMid = VoxelCell(hex: 0xFF8C2A, material: .emissive)
    static let goldBright = VoxelCell(hex: 0xF6C744)
    static let goldDark = VoxelCell(hex: 0xC99322)

    // Sky Island marble & pastel foliage
    static let skyGrass: [UInt32] = [0x7BC25C, 0x88CC66, 0x70B552]
    static let marbleLight = VoxelCell(hex: 0xF2EFE6)
    static let marbleMid = VoxelCell(hex: 0xDCD7CA)
    static let marbleTrim = VoxelCell(hex: 0xE6C66A)
    static let limestone = VoxelCell(hex: 0xC8BEA7)
    static let limestoneDark = VoxelCell(hex: 0x9D917B)
    static let cloudWhite = VoxelCell(hex: 0xFAFBFF)
    static let cloudShade = VoxelCell(hex: 0xDAE7F5)

    static func pick(_ grid: VoxelGrid, _ list: [UInt32], _ x: Int, _ y: Int, _ z: Int, mat: VoxelMaterial = .solid) -> VoxelCell {
        let idx = min(list.count - 1, Int(grid.hashNoise(x, y, z) * Float(list.count)))
        return VoxelCell(hex: list[idx], material: mat)
    }
}

// MARK: - Procedural Asset Factory

enum VoxelProceduralAssets {
    static func build(preset: VoxelDemoPreset) -> VoxelSceneAsset {
        switch preset {
        case .meadow: return buildMeadowScene()
        case .skyIsland: return buildSkyIslandScene()
        case .battleArena: return buildBattleArenaScene()
        }
    }

    // MARK: Sample Exportable .vox Treasure Chest (16×14×14)

    static func buildSampleTreasureChestVox() -> VoxelGrid {
        var g = VoxelGrid(sizeX: 16, sizeY: 14, sizeZ: 14)
        let woodA = VoxelCell(hex: 0x9E5E2E)
        let woodB = VoxelCell(hex: 0xB8733B)
        let woodDark = VoxelCell(hex: 0x6E3E1C)
        let gold = VoxelCell(hex: 0xF5C542)
        let goldShade = VoxelCell(hex: 0xC7911C)
        let ruby = VoxelCell(hex: 0xE5394D)
        let rubyGlow = VoxelCell(hex: 0xFF6B7B)
        let coin = VoxelCell(hex: 0xFFE266)
        let iron = VoxelCell(hex: 0x565D66)

        // Base plinth feet
        g.fillBox(xRange: 2...13, yRange: 2...11, zRange: 0...0, woodDark)
        // Main chest body (hollowed interior slightly open feel)
        g.fillBox(xRange: 2...13, yRange: 2...11, zRange: 1...6) { x, y, z in
            let isBorderX = x == 2 || x == 13
            let isBorderY = y == 2 || y == 11
            if !isBorderX && !isBorderY && z >= 5 { return coin }
            if (isBorderX && isBorderY) || z == 1 { return goldShade }
            if (x == 5 || x == 10) && (isBorderY) { return gold }
            if z == 6 && (isBorderX || isBorderY) { return gold }
            return ((x + z) % 2 == 0) ? woodA : woodB
        }
        // Dark seam shadow
        g.fillBox(xRange: 2...13, yRange: 2...11, zRange: 6...6) { x, y, _ in
            (x == 2 || x == 13 || y == 2 || y == 11) ? iron : coin
        }
        // Rounded arched lid
        g.fillBox(xRange: 2...13, yRange: 2...11, zRange: 7...11) { x, y, z in
            let distY = abs(Float(y) - 6.5)
            let archZ: Float
            if distY > 4.1 { archZ = 8 }
            else if distY > 2.8 { archZ = 9.5 }
            else if distY > 1.3 { archZ = 10.6 }
            else { archZ = 11.2 }
            guard Float(z) <= archZ else { return nil }
            if x == 2 || x == 13 || x == 5 || x == 10 { return gold }
            if y == 2 || y == 11 { return (z == 7) ? goldShade : woodA }
            if z >= 10 { return (x == 7 || x == 8) ? gold : woodB }
            return ((x + y) % 2 == 0) ? woodB : woodA
        }
        // Ornate front gold lockplate + ruby gem clasp
        g.fillBox(xRange: 6...9, yRange: 1...1, zRange: 4...7, gold)
        g.set(7, 1, 5, ruby)
        g.set(8, 1, 5, ruby)
        g.set(7, 1, 6, rubyGlow)
        g.set(8, 1, 6, ruby)
        g.set(6, 1, 7, goldShade)
        g.set(9, 1, 7, goldShade)
        // Side brass carrying handles
        for sx in [1, 14] {
            g.set(sx, 5, 4, gold)
            g.set(sx, 8, 4, gold)
            g.fillBox(xRange: sx...sx, yRange: 5...8, zRange: 3...3, goldShade)
        }
        // Decorative spilling gold coins in front corner
        g.set(4, 1, 0, coin)
        g.set(5, 0, 0, coin)
        g.set(11, 1, 0, gold)
        g.set(12, 0, 0, coin)
        g.set(3, 0, 0, goldShade)
        // Tiny glowing sparkle on lid
        g.set(7, 5, 12, coin)
        g.set(8, 6, 12, gold)
        return g
    }

    // MARK: Reusable Voxel Tree / Building Builders

    private static func addOakTree(_ g: inout VoxelGrid, cx: Int, cy: Int, zBase: Int, scale: Float = 1.0, colors: [UInt32]) {
        let trunkH = max(3, Int((4.0 * scale).rounded()))
        for dz in 0..<trunkH {
            g.set(cx, cy, zBase + dz, dz == 0 ? VoxelPalette.woodDark : VoxelPalette.woodMid)
            if scale >= 1.15 {
                g.set(cx + 1, cy, zBase + dz, VoxelPalette.woodMid)
                if dz == 0 {
                    g.set(cx, cy - 1, zBase, VoxelPalette.woodDark)
                    g.set(cx - 1, cy, zBase, VoxelPalette.woodDark)
                }
            }
        }
        let r = 2.6 * scale
        let cz = Float(zBase + trunkH) + 1.2 * scale
        let centerX = Float(cx) + (scale >= 1.15 ? 0.9 : 0.5)
        let centerY = Float(cy) + 0.5
        let noise: (Int, Int, Int) -> Float = { x, y, z in
            var h = UInt32(bitPattern: Int32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ z &* 2147483647))
            h = (h ^ (h >> 13)) &* 1274126177
            h = h ^ (h >> 16)
            return Float(h & 0xFFFF) / 65535.0
        }
        g.fillSphere(cx: centerX, cy: centerY, cz: cz, rx: r, ry: r, rz: r * 0.85) { x, y, z, d in
            if d > 0.92 && noise(x, y, z) > 0.55 { return nil }
            let idx = (z >= Int(cz) + 1) ? 0 : (d > 0.7 ? min(colors.count - 1, 2) : 1)
            let picked = colors[min(colors.count - 1, idx + Int(noise(x + 11, y, z) * 1.4))]
            return VoxelCell(hex: picked, material: .foliage)
        }
    }

    private static func addPineTree(_ g: inout VoxelGrid, cx: Int, cy: Int, zBase: Int, height: Int, palette: [UInt32]) {
        for dz in 0...2 {
            g.set(cx, cy, zBase + dz, VoxelPalette.woodDark)
        }
        let layers = 3
        var z = zBase + 2
        for layer in 0..<layers {
            let baseR = Float(max(1, 3 - layer)) + (height > 8 ? 0.35 : 0.0)
            let h = layer == layers - 1 ? 3 : 2
            g.fillCone(cx: Float(cx) + 0.5, cy: Float(cy) + 0.5, zBase: z, height: h, baseRadius: baseR, topRadius: max(0.35, baseR - 1.4)) { x, y, zz, t in
                let col = palette[(layer + (t > 0.5 ? 0 : 1)) % palette.count]
                return VoxelCell(hex: col, material: .foliage)
            }
            z += 2
        }
        g.set(cx, cy, z, VoxelCell(hex: palette[0], material: .foliage))
    }

    private static func addWatchtower(_ g: inout VoxelGrid, x0: Int, y0: Int, zBase: Int) {
        // Stone plinth & base walls (7×7)
        for z in zBase...(zBase + 7) {
            for y in y0...(y0 + 6) {
                for x in x0...(x0 + 6) {
                    let bx = x == x0 || x == x0 + 6
                    let by = y == y0 || y == y0 + 6
                    guard bx || by else { continue }
                    if z == zBase {
                        g.set(x, y, z, VoxelPalette.stoneDark)
                    } else if z <= zBase + 2 {
                        // Corner quoins + entrance door facing south (-Y)
                        if y == y0 && (x == x0 + 2 || x == x0 + 3) && z <= zBase + 2 {
                            g.set(x, y, z, VoxelPalette.woodDark)
                        } else {
                            g.set(x, y, z, (bx && by) ? VoxelPalette.stoneDark : ((x + y + z) % 2 == 0 ? VoxelPalette.stoneMid : VoxelPalette.stoneLight))
                        }
                    } else if z == zBase + 3 {
                        g.set(x, y, z, VoxelPalette.woodDark)
                    } else if z <= zBase + 6 {
                        let isWindow = (z == zBase + 5) && ((x == x0 + 3 && by) || (y == y0 + 3 && bx))
                        if isWindow {
                            g.set(x, y, z, VoxelPalette.lanternGlow)
                        } else if bx && by {
                            g.set(x, y, z, VoxelPalette.woodDark)
                        } else {
                            g.set(x, y, z, (z % 2 == 0) ? VoxelCell(hex: 0xEFE6CE) : VoxelCell(hex: 0xE5D9BD))
                        }
                    } else {
                        g.set(x, y, z, VoxelPalette.woodMid)
                    }
                }
            }
        }
        // Timber balcony overhang
        for y in (y0 - 1)...(y0 + 7) {
            for x in (x0 - 1)...(x0 + 7) {
                let edge = x == x0 - 1 || x == x0 + 7 || y == y0 - 1 || y == y0 + 7
                if edge {
                    g.set(x, y, zBase + 7, VoxelPalette.woodDark)
                    if (x + y) % 2 == 0 {
                        g.set(x, y, zBase + 8, VoxelPalette.woodMid)
                    }
                }
            }
        }
        // Terracotta stepped pyramid roof
        for step in 0...4 {
            let loX = x0 - 1 + step
            let hiX = x0 + 7 - step
            let loY = y0 - 1 + step
            let hiY = y0 + 7 - step
            let z = zBase + 8 + step
            for y in loY...hiY {
                for x in loX...hiX {
                    let edge = x == loX || x == hiX || y == loY || y == hiY
                    if edge || step == 4 {
                        let shade = (x + y) % 3 == 0 ? VoxelPalette.roofTerracottaLight : ((step == 0) ? VoxelPalette.roofTerracottaDark : VoxelPalette.roofTerracotta)
                        g.set(x, y, z, shade)
                    }
                }
            }
        }
        // Flagpole base finial
        g.set(x0 + 3, y0 + 3, zBase + 13, VoxelPalette.goldBright)
        g.set(x0 + 3, y0 + 3, zBase + 14, VoxelPalette.woodDark)
        g.set(x0 + 3, y0 + 3, zBase + 15, VoxelPalette.woodDark)
        g.set(x0 + 3, y0 + 3, zBase + 16, VoxelPalette.goldBright)
    }

    private static func addCampTent(_ g: inout VoxelGrid, x0: Int, y0: Int, zBase: Int) {
        for dz in 0...3 {
            let loX = x0 + dz
            let hiX = x0 + 6 - dz
            for y in y0...(y0 + 4) {
                if dz == 0 || y == y0 || y == y0 + 4 {
                    for x in loX...hiX {
                        if y == y0 && x >= x0 + 2 && x <= x0 + 4 && dz <= 1 {
                            if x == x0 + 3 && dz == 0 { g.set(x, y, zBase + dz, VoxelPalette.woodDark) }
                            continue
                        }
                        let stripe = (x - x0) % 2 == 0
                        g.set(x, y, zBase + dz, stripe ? VoxelPalette.tentStripe : VoxelPalette.tentCream)
                    }
                } else {
                    g.set(loX, y, zBase + dz, ((y - y0) % 2 == 0) ? VoxelPalette.tentStripe : VoxelPalette.tentCream)
                    g.set(hiX, y, zBase + dz, ((y - y0) % 2 == 0) ? VoxelPalette.tentStripe : VoxelPalette.tentCream)
                }
            }
        }
        g.fillBox(xRange: (x0 + 3)...(x0 + 3), yRange: y0...(y0 + 4), zRange: (zBase + 4)...(zBase + 4), VoxelPalette.woodMid)
        g.set(x0 + 3, y0, zBase + 5, VoxelPalette.goldBright)
    }

    private static func addLanternPost(_ g: inout VoxelGrid, x: Int, y: Int, zBase: Int, tint: VoxelCell = VoxelPalette.lanternGlow) {
        g.set(x, y, zBase, VoxelPalette.stoneDark)
        g.set(x, y, zBase + 1, VoxelPalette.woodDark)
        g.set(x, y, zBase + 2, VoxelPalette.woodDark)
        g.set(x, y, zBase + 3, tint)
        g.set(x, y, zBase + 4, VoxelPalette.woodDark)
    }

    // MARK: Articulated 3D Voxel Hero Builder

    private static func buildHeroParts(
        name: String,
        bodyColor: UInt32,
        capeColor: UInt32,
        hairColor: UInt32,
        skinColor: UInt32 = 0xFAD3B2,
        weaponColor: UInt32 = 0xE2ECF5,
        shieldColor: UInt32? = 0x4A7EC7,
        isMage: Bool = false,
        basePosition: SIMD3<Float>,
        scale: Float,
        animation: VoxelAnimationKind
    ) -> [VoxelPartMesh] {
        var g = VoxelGrid(sizeX: 10, sizeY: 8, sizeZ: 13)
        let tunic = VoxelCell(hex: bodyColor)
        let tunicShade = tunic.shaded(factor: 0.80)
        let cape = VoxelCell(hex: capeColor)
        let hair = VoxelCell(hex: hairColor)
        let skin = VoxelCell(hex: skinColor)
        let boot = VoxelCell(hex: 0x5C3B24)
        let belt = VoxelCell(hex: 0x7A4F2B)
        let buckle = VoxelPalette.goldBright
        let eye = VoxelCell(hex: 0x262933)

        // Boots / legs (z 0...2)
        g.fillBox(xRange: 3...4, yRange: 3...4, zRange: 0...0, boot)
        g.fillBox(xRange: 5...6, yRange: 3...4, zRange: 0...0, boot)
        g.fillBox(xRange: 3...4, yRange: 3...4, zRange: 1...2, tunicShade)
        g.fillBox(xRange: 5...6, yRange: 3...4, zRange: 1...2, tunicShade)

        // Torso + belt + cape (z 3...6)
        g.fillBox(xRange: 3...6, yRange: 3...4, zRange: 3...6, tunic)
        g.fillBox(xRange: 3...6, yRange: 2...2, zRange: 3...3, belt)
        g.set(4, 2, 3, buckle)
        g.set(5, 2, 3, buckle)
        // Cape drifting gently on +Y back
        g.fillBox(xRange: 3...6, yRange: 5...5, zRange: 2...6, cape)
        g.fillBox(xRange: 2...7, yRange: 5...5, zRange: 1...2, cape.shaded(factor: 0.86))

        // Arms (z 3...6)
        g.fillBox(xRange: 2...2, yRange: 3...4, zRange: 3...5, skin)
        g.set(2, 3, 6, tunic)
        g.set(2, 4, 6, tunic)
        g.fillBox(xRange: 7...7, yRange: 3...4, zRange: 3...5, skin)
        g.set(7, 3, 6, tunic)
        g.set(7, 4, 6, tunic)

        // Chibi Hero Head (z 7...11, larger proportion for crisp classroom readability!)
        g.fillBox(xRange: 3...6, yRange: 2...5, zRange: 7...10, skin)
        // Eyes on front face (-Y)
        g.set(3, 2, 8, eye)
        g.set(6, 2, 8, eye)
        // Hair cap & side bangs
        g.fillBox(xRange: 2...7, yRange: 2...6, zRange: 10...11, hair)
        g.fillBox(xRange: 2...7, yRange: 5...6, zRange: 7...10, hair)
        g.fillBox(xRange: 2...2, yRange: 3...5, zRange: 8...10, hair)
        g.fillBox(xRange: 7...7, yRange: 3...5, zRange: 8...10, hair)
        g.set(4, 2, 10, hair.shaded(factor: 1.15))

        // Weapon / Staff on right hand
        if isMage {
            g.fillBox(xRange: 8...8, yRange: 2...2, zRange: 1...9, VoxelPalette.woodMid)
            g.set(8, 2, 10, VoxelCell(hex: weaponColor, material: .emissive))
            g.set(8, 1, 10, VoxelCell(hex: weaponColor, material: .emissive))
            g.set(8, 3, 10, VoxelCell(hex: weaponColor, material: .emissive))
            // Pointed wizard hat brim & tip
            g.fillBox(xRange: 1...8, yRange: 1...6, zRange: 11...11, cape)
            g.fillBox(xRange: 3...6, yRange: 3...5, zRange: 12...12, cape.shaded(factor: 1.12))
        } else {
            // Sword held forward
            g.set(8, 2, 4, VoxelPalette.goldBright)
            g.fillBox(xRange: 8...8, yRange: 1...1, zRange: 4...4, VoxelPalette.goldBright)
            g.fillBox(xRange: 8...8, yRange: 2...2, zRange: 5...9, VoxelCell(hex: weaponColor))
            if let sHex = shieldColor {
                let sCol = VoxelCell(hex: sHex)
                g.fillBox(xRange: 1...1, yRange: 2...3, zRange: 3...5, sCol)
                g.set(1, 2, 4, VoxelPalette.goldBright)
            }
        }

        let mesh = VoxelMesher.mesh(g, originOffset: SIMD3(-5, -4, 0), voxelScale: 1.0)
        return [
            VoxelPartMesh(
                name: name,
                mesh: mesh,
                basePosition: basePosition,
                scale: scale,
                animation: animation,
                isHeroBody: true
            )
        ]
    }

    private static func buildSlimePart(name: String, hex: UInt32, basePosition: SIMD3<Float>, scale: Float, phase: Float) -> VoxelPartMesh {
        var g = VoxelGrid(sizeX: 6, sizeY: 6, sizeZ: 5)
        let body = VoxelCell(hex: hex)
        let shine = body.shaded(factor: 1.25)
        let dark = body.shaded(factor: 0.78)
        let eye = VoxelCell(hex: 0x1E2530)

        g.fillBox(xRange: 1...4, yRange: 1...4, zRange: 0...0, dark)
        g.fillBox(xRange: 0...5, yRange: 1...4, zRange: 1...2, body)
        g.fillBox(xRange: 1...4, yRange: 0...5, zRange: 1...2, body)
        g.fillBox(xRange: 1...4, yRange: 1...4, zRange: 3...3, body)
        g.fillBox(xRange: 2...3, yRange: 2...3, zRange: 4...4, shine)
        g.set(1, 3, 3, shine)
        // Cute eyes facing front (-Y)
        g.set(1, 0, 2, eye)
        g.set(4, 0, 2, eye)
        let mesh = VoxelMesher.mesh(g, originOffset: SIMD3(-3, -3, 0), voxelScale: 1.0)
        return VoxelPartMesh(name: name, mesh: mesh, basePosition: basePosition, scale: scale, animation: .idleBounce(amplitude: 0.55, speed: 3.1, phase: phase))
    }

    private static func buildBannerPart(position: SIMD3<Float>, colorHex: UInt32, scale: Float = 0.65) -> VoxelPartMesh {
        var g = VoxelGrid(sizeX: 6, sizeY: 1, sizeZ: 4)
        let c = VoxelCell(hex: colorHex)
        let trim = VoxelPalette.goldBright
        g.fillBox(xRange: 0...4, yRange: 0...0, zRange: 1...3, c)
        g.set(5, 0, 2, trim)
        g.set(0, 0, 3, trim)
        g.set(0, 0, 1, trim)
        g.set(2, 0, 2, trim)
        let mesh = VoxelMesher.mesh(g, originOffset: SIMD3(0, -0.5, -2), voxelScale: 1.0)
        return VoxelPartMesh(name: "banner", mesh: mesh, basePosition: position, scale: scale, animation: .bannerWave(speed: 2.8, phase: 0.4))
    }

    private static func buildCampfireFlamePart(position: SIMD3<Float>) -> VoxelPartMesh {
        var g = VoxelGrid(sizeX: 3, sizeY: 3, sizeZ: 4)
        g.set(1, 1, 0, VoxelPalette.fireMid)
        g.set(0, 1, 0, VoxelPalette.fireMid)
        g.set(2, 1, 0, VoxelPalette.fireMid)
        g.set(1, 0, 0, VoxelPalette.fireMid)
        g.set(1, 2, 0, VoxelPalette.fireMid)
        g.set(1, 1, 1, VoxelPalette.fireCore)
        g.set(1, 1, 2, VoxelPalette.fireMid)
        g.set(1, 1, 3, VoxelPalette.fireCore)
        let mesh = VoxelMesher.mesh(g, originOffset: SIMD3(-1.5, -1.5, 0), voxelScale: 0.55)
        return VoxelPartMesh(name: "flame", mesh: mesh, basePosition: position, scale: 1.0, emissiveBoost: 0.9, animation: .campfireFlicker)
    }

    // MARK: - Preset 1: Sunlit Meadow Diorama (林地秘境)

    private static func buildMeadowScene() -> VoxelSceneAsset {
        let sx = 52, sy = 42, sz = 30
        let baseZ = 6 // Ground surface sits at Z = 6; cliff skirt goes down to Z = 0
        var g = VoxelGrid(sizeX: sx, sizeY: sy, sizeZ: sz)

        // 1. Diorama island base with beveled stone & dirt strata
        for y in 1..<(sy - 1) {
            for x in 1..<(sx - 1) {
                // Softly rounded corners for miniature tabletop silhouette
                let dx = max(0, max(5 - x, x - (sx - 6)))
                let dy = max(0, max(5 - y, y - (sy - 6)))
                if dx * dx + dy * dy > 16 { continue }

                // Stream meandering across lower-center / east
                let streamCenter = 13.5 + sin(Float(x) * 0.14) * 3.8
                let distStream = abs(Float(y) - streamCenter)
                let pondDist = hypot((Float(x) - 38.0) / 7.5, (Float(y) - 16.0) / 5.5)
                let inWater = (distStream < 2.2 && x >= 3 && x <= 48) || pondDist < 1.0

                for z in 0...baseZ {
                    if z <= 1 {
                        if g.hashNoise(x, y, z) > 0.2 { g.set(x, y, z, VoxelPalette.stoneDark) }
                    } else if z <= 3 {
                        g.set(x, y, z, ((x + z) % 3 == 0) ? VoxelPalette.stoneMid : VoxelPalette.stoneDark)
                    } else if z <= 4 {
                        g.set(x, y, z, (g.hashNoise(x, y, z) > 0.35) ? VoxelPalette.dirtDark : VoxelPalette.dirtWarm)
                    } else if z == 5 {
                        if inWater {
                            g.set(x, y, z, VoxelPalette.waterDeep)
                        } else {
                            g.set(x, y, z, VoxelPalette.dirtWarm)
                        }
                    } else {
                        if inWater {
                            // Pond / stream bed submerged look -> fill top cell with water
                            let isFoam = (pondDist > 0.78 && pondDist < 1.0) || (distStream > 1.65 && distStream < 2.2 && g.hashNoise(x, y, z) > 0.55)
                            g.set(x, y, z, isFoam ? VoxelPalette.waterFoam : VoxelPalette.waterMid)
                        } else {
                            let nearBank = (distStream < 3.0) || (pondDist < 1.25)
                            g.set(x, y, z, nearBank ? VoxelPalette.pick(g, VoxelPalette.grassLush, x, y, z) : VoxelPalette.pick(g, VoxelPalette.grassTop, x, y, z))
                        }
                    }
                }
            }
        }

        // 2. Northern terraced cliff + sparkling waterfall feeding the pond
        for y in 27...39 {
            for x in 10...44 {
                let edgeNoise = g.hashNoise(x, y, 9) * 1.4
                let inPlateau = y >= 31 || (x >= 18 && x <= 38 && Float(y) + edgeNoise >= 29.0)
                if !inPlateau { continue }
                let cliffH = (x >= 24 && x <= 34 && y >= 34) ? baseZ + 6 : baseZ + 4
                for z in (baseZ + 1)...cliffH {
                    let isWaterCol = (x >= 28 && x <= 30 && y <= 34 && y >= 30)
                    if z == cliffH {
                        if isWaterCol && y >= 31 {
                            g.set(x, y, z, VoxelPalette.waterMid)
                        } else {
                            g.set(x, y, z, VoxelPalette.pick(g, VoxelPalette.grassTop, x, y, z))
                        }
                    } else if isWaterCol && y == 30 {
                        g.set(x, y, z, z == baseZ + 1 ? VoxelPalette.waterFoam : VoxelPalette.waterMid)
                    } else if z == cliffH - 1 {
                        g.set(x, y, z, VoxelPalette.dirtWarm)
                    } else {
                        g.set(x, y, z, ((x + z) % 2 == 0) ? VoxelPalette.stoneMid : VoxelPalette.stoneLight)
                    }
                }
            }
        }
        // Waterfall channel down into main pond
        for y in 18...30 {
            for x in 28...30 {
                g.set(x, y, baseZ, (y >= 28 || y <= 20) ? VoxelPalette.waterFoam : VoxelPalette.waterMid)
            }
        }

        // 3. Curved cobblestone path + central stone plaza (pedestal for imported .vox!)
        for x in 7...43 {
            let roadY = Int((21.0 + sin(Float(x - 10) * 0.14) * 3.0).rounded())
            for dy in -1...1 {
                let y = roadY + dy
                if y > 2 && y < sy - 2 && !g.get(x, y, baseZ).material.isTranslucent {
                    g.set(x, y, baseZ, VoxelPalette.pick(g, VoxelPalette.roadCobble, x, y, baseZ))
                }
            }
        }
        // Path crossing bridge vertically around x=22
        for y in 7...25 {
            for x in 21...23 {
                if !g.get(x, y, baseZ).material.isTranslucent {
                    g.set(x, y, baseZ, VoxelPalette.pick(g, VoxelPalette.roadCobble, x, y, baseZ))
                }
            }
        }
        // Central carved stone plaza (x 19...27, y 19...26)
        for y in 19...26 {
            for x in 19...27 {
                let border = x == 19 || x == 27 || y == 19 || y == 26
                let center = x >= 22 && x <= 24 && y >= 21 && y <= 23
                let cell = border ? VoxelPalette.stoneMid : (center ? VoxelCell(hex: 0xEDE4CD) : VoxelPalette.stoneLight)
                g.set(x, y, baseZ, cell)
            }
        }

        // 4. Wooden arch bridge spanning the stream at x = 20...24
        for y in 11...18 {
            let dy = abs(Float(y) - 14.5)
            let archZ = dy < 1.8 ? baseZ + 2 : (dy < 3.1 ? baseZ + 1 : baseZ)
            for x in 20...24 {
                if x == 20 || x == 24 {
                    g.set(x, y, archZ + 1, VoxelPalette.woodDark)
                }
                g.set(x, y, archZ, ((y % 2) == 0) ? VoxelPalette.woodLight : VoxelPalette.woodMid)
            }
        }

        // 5. Camp Tent + Campfire (West)
        addCampTent(&g, x0: 6, y0: 21, zBase: baseZ + 1)
        // Ring of campfire stones
        for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            g.set(14 + dx, 19 + dy, baseZ + 1, VoxelPalette.stoneDark)
        }
        g.set(14, 19, baseZ + 1, VoxelPalette.woodDark)

        // 6. Watchtower (Northeast)
        addWatchtower(&g, x0: 35, y0: 25, zBase: baseZ + 1)

        // 7. Waystone Shrine with glowing cyan crystal (East)
        g.fillBox(xRange: 40...44, yRange: 20...24, zRange: (baseZ + 1)...(baseZ + 1), VoxelPalette.stoneLight)
        g.fillBox(xRange: 41...43, yRange: 21...23, zRange: (baseZ + 2)...(baseZ + 2), VoxelPalette.stoneMid)
        g.fillBox(xRange: 42...42, yRange: 22...22, zRange: (baseZ + 3)...(baseZ + 6), VoxelPalette.crystalCyan)
        g.set(42, 22, baseZ + 7, VoxelCell(hex: 0xB8FBFF, material: .emissive))

        // 8. Roadside warm glowing lanterns
        addLanternPost(&g, x: 18, y: 18, zBase: baseZ + 1)
        addLanternPost(&g, x: 28, y: 18, zBase: baseZ + 1)
        addLanternPost(&g, x: 33, y: 24, zBase: baseZ + 1)
        addLanternPost(&g, x: 18, y: 26, zBase: baseZ + 1)

        // 9. Rich seasonal trees (Oak, Autumn Maple, Blossom, Pine) — all wind-swaying foliage!
        let oakGreen: [UInt32] = [0x6BB045, 0x529335, 0x3F7629]
        let autumnGold: [UInt32] = [0xF0A030, 0xD96D26, 0xB84624]
        let blossomPink: [UInt32] = [0xF8B4CC, 0xEC8EB2, 0xDC6E98]
        let pineTeal: [UInt32] = [0x4D8F62, 0x366B4C, 0x264D38]

        addOakTree(&g, cx: 8, cy: 31, zBase: baseZ + 1, scale: 1.15, colors: oakGreen)
        addOakTree(&g, cx: 14, cy: 35, zBase: baseZ + 5, scale: 1.0, colors: autumnGold)
        addOakTree(&g, cx: 43, cy: 33, zBase: baseZ + 5, scale: 1.1, colors: blossomPink)
        addPineTree(&g, cx: 21, cy: 35, zBase: baseZ + 5, height: 10, palette: pineTeal)
        addPineTree(&g, cx: 36, cy: 35, zBase: baseZ + 7, height: 10, palette: pineTeal)
        addOakTree(&g, cx: 9, cy: 7, zBase: baseZ + 1, scale: 0.95, colors: autumnGold)
        addOakTree(&g, cx: 32, cy: 7, zBase: baseZ + 1, scale: 0.95, colors: oakGreen)
        addOakTree(&g, cx: 44, cy: 10, zBase: baseZ + 1, scale: 0.85, colors: blossomPink)
        addPineTree(&g, cx: 4, cy: 14, zBase: baseZ + 1, height: 8, palette: pineTeal)
        addPineTree(&g, cx: 46, cy: 25, zBase: baseZ + 1, height: 9, palette: pineTeal)

        // 10. Wildflowers & rocks
        let flowerColors: [UInt32] = [0xFFDF5C, 0xFF7B9C, 0x89C4FF, 0xFFFFFF]
        for (fx, fy) in [(12, 27), (13, 28), (16, 15), (27, 11), (31, 12), (35, 19), (15, 9), (26, 28), (33, 30), (39, 10)] {
            if !g.get(fx, fy, baseZ).material.isTranslucent && g.get(fx, fy, baseZ + 1).isEmpty {
                g.set(fx, fy, baseZ + 1, VoxelCell(hex: flowerColors[(fx + fy) % flowerColors.count]))
            }
        }
        // Small river boulders
        g.set(34, 15, baseZ + 1, VoxelPalette.stoneMid)
        g.set(35, 15, baseZ + 1, VoxelPalette.stoneLight)
        g.set(27, 29, baseZ + 1, VoxelPalette.stoneMid)
        g.set(31, 29, baseZ + 1, VoxelPalette.stoneDark)

        // Mesh static world centered at X=0, Y=0, ground surface at Z=0
        let scale: Float = 0.72
        let offset = SIMD3<Float>(-Float(sx) * 0.5, -Float(sy) * 0.5, -Float(baseZ + 1))
        let staticMesh = VoxelMesher.mesh(g, originOffset: offset, voxelScale: scale, skipBottomFaceAtZ0: true)

        // Dynamic animated actors & effects
        var dynamic: [VoxelPartMesh] = []
        // 1. Waving Watchtower banner
        let bannerPos = SIMD3<Float>(
            (Float(35 + 3) + 0.5 + offset.x) * scale,
            (Float(25 + 3) + 0.5 + offset.y) * scale,
            (Float(baseZ + 1) + 14.5 + offset.z) * scale
        )
        dynamic.append(buildBannerPart(position: bannerPos, colorHex: 0xD9453A, scale: 0.65))

        // 2. Flickering Campfire flames
        let firePos = SIMD3<Float>(
            (14.5 + offset.x) * scale,
            (19.5 + offset.y) * scale,
            (Float(baseZ + 1) + offset.z) * scale
        )
        dynamic.append(buildCampfireFlamePart(position: firePos))

        // 3. Two animated Voxel Heroes patrolling near the plaza / bridge
        let hero1Center = SIMD3<Float>((23.5 + offset.x) * scale, (22.5 + offset.y) * scale, 0.02)
        dynamic.append(contentsOf: buildHeroParts(
            name: "heroKnight",
            bodyColor: 0x3A6EC4, capeColor: 0xC9443A, hairColor: 0x6E4528,
            basePosition: hero1Center, scale: 0.34,
            animation: .orbitWalk(center: hero1Center, radiusX: 2.3, radiusY: 1.6, speed: 0.55, phase: 2.8, bob: 0.14)
        ))
        let hero2Center = SIMD3<Float>((16.5 + offset.x) * scale, (21.0 + offset.y) * scale, 0.02)
        dynamic.append(contentsOf: buildHeroParts(
            name: "heroMage",
            bodyColor: 0x7A4EC7, capeColor: 0x4A2E80, hairColor: 0xE8C87A,
            weaponColor: 0x6CF2FF, shieldColor: nil, isMage: true,
            basePosition: hero2Center, scale: 0.33,
            animation: .idleBounce(amplitude: 0.12, speed: 2.4, phase: 1.1)
        ))

        // 4. Bouncing cute mint slime by the pond
        let slimePos = SIMD3<Float>((31.5 + offset.x) * scale, (16.5 + offset.y) * scale, 0.02)
        dynamic.append(buildSlimePart(name: "meadowSlime", hex: 0x4FD99E, basePosition: slimePos, scale: 0.32, phase: 0.7))

        // 5. Waterfall cascading spray cubes
        for i in 0..<4 {
            var dropGrid = VoxelGrid(sizeX: 2, sizeY: 1, sizeZ: 2)
            dropGrid.fillBox(xRange: 0...1, yRange: 0...0, zRange: 0...1, VoxelPalette.waterFoam)
            let dMesh = VoxelMesher.mesh(dropGrid, originOffset: SIMD3(-1, -0.5, 0), voxelScale: 0.55)
            let xDrop = (29.0 + Float(i % 2) * 0.9 - 0.45 + offset.x) * scale
            let yDrop = (30.1 + offset.y) * scale
            dynamic.append(VoxelPartMesh(
                name: "waterfallDrop\(i)",
                mesh: dMesh,
                basePosition: SIMD3(xDrop, yDrop, 0.4),
                scale: 0.8,
                animation: .waterDrop(baseZ: 0.15, span: 2.7, speed: 2.2, phase: Float(i) * 0.8)
            ))
        }

        let pedestalCenter = SIMD3<Float>((23.5 + offset.x) * scale, (22.5 + offset.y) * scale, 0.02)

        return VoxelSceneAsset(
            preset: .meadow,
            staticOpaque: staticMesh.opaqueVertices,
            staticTranslucent: staticMesh.translucentVertices,
            dynamicParts: dynamic,
            pedestalCenter: pedestalCenter,
            pedestalTargetWidth: 4.8,
            voxelCount: g.voxelCount,
            cameraTarget: SIMD3(0, 0.5, 1.5),
            defaultDistance: 50,
            defaultYaw: 0.22,
            defaultPitch: 0.74,
            defaultSunAngle: -0.68,
            skyTop: SIMD3(0.32, 0.62, 0.88),
            skyHorizon: SIMD3(0.86, 0.91, 0.82),
            hazeColor: SIMD4(0.86, 0.80, 0.68, 0.10),
            fogDensity: 0.0085
        )
    }

    // MARK: - Preset 2: Sky Island Archipelago (天空浮岛)

    private static func buildSkyIslandScene() -> VoxelSceneAsset {
        let sx = 48, sy = 38, sz = 32
        let baseZ = 10
        var g = VoxelGrid(sizeX: sx, sizeY: sy, sizeZ: sz)

        // Sculpt floating main island + smaller eastern crystal islet
        for y in 0..<sy {
            for x in 0..<sx {
                let dMain = hypot((Float(x) - 18.0) / 14.5, (Float(y) - 19.0) / 13.0)
                let dEast = hypot((Float(x) - 38.0) / 8.0, (Float(y) - 21.0) / 9.0)
                let edge = min(dMain, dEast)
                guard edge <= 1.0 else { continue }

                let wobble = g.hashNoise(x, y, 3) * 1.8
                let maxDepth = Int(((1.0 - edge) * 9.5 + wobble).rounded())
                let bottomZ = max(1, baseZ - maxDepth)

                for z in bottomZ...baseZ {
                    if z == baseZ {
                        g.set(x, y, z, VoxelPalette.pick(g, VoxelPalette.skyGrass, x, y, z))
                    } else if z == baseZ - 1 {
                        g.set(x, y, z, VoxelPalette.dirtWarm)
                    } else if z >= baseZ - 3 {
                        g.set(x, y, z, VoxelPalette.limestone)
                    } else {
                        g.set(x, y, z, ((x + y + z) % 2 == 0) ? VoxelPalette.limestoneDark : VoxelPalette.limestone)
                    }
                }
            }
        }

        // White marble plaza with gold inlay on main island
        for y in 14...24 {
            for x in 13...23 {
                let border = x == 13 || x == 23 || y == 14 || y == 24
                let ring = (abs(x - 18) == 2 && abs(y - 19) <= 2) || (abs(y - 19) == 2 && abs(x - 18) <= 2)
                g.set(x, y, baseZ, ring ? VoxelPalette.marbleTrim : (border ? VoxelPalette.marbleMid : VoxelPalette.marbleLight))
            }
        }

        // Marble sky-bridge connecting main island to crystal islet
        for x in 24...33 {
            let yMid = 20
            g.set(x, yMid - 1, baseZ, VoxelPalette.marbleLight)
            g.set(x, yMid, baseZ, VoxelPalette.marbleTrim)
            g.set(x, yMid + 1, baseZ, VoxelPalette.marbleLight)
            if x % 3 == 0 {
                g.set(x, yMid - 2, baseZ + 1, VoxelPalette.marbleMid)
                g.set(x, yMid - 2, baseZ + 2, VoxelPalette.marbleLight)
                g.set(x, yMid + 2, baseZ + 1, VoxelPalette.marbleMid)
                g.set(x, yMid + 2, baseZ + 2, VoxelPalette.marbleLight)
            }
        }

        // Domed Marble Gazebo / Sanctuary (North-West)
        for (px, py) in [(14, 24), (22, 24), (14, 30), (22, 30)] {
            g.fillBox(xRange: px...px, yRange: py...py, zRange: (baseZ + 1)...(baseZ + 5), VoxelPalette.marbleLight)
            g.set(px, py, baseZ + 1, VoxelPalette.marbleTrim)
            g.set(px, py, baseZ + 5, VoxelPalette.marbleTrim)
        }
        g.fillSphere(cx: 18.5, cy: 27.5, cz: Float(baseZ + 6), rx: 5.0, ry: 4.0, rz: 3.5) { x, y, z, d in
            guard z >= baseZ + 6 else { return nil }
            if z == baseZ + 6 { return VoxelPalette.marbleTrim }
            return (d > 0.8) ? VoxelCell(hex: 0x3F82C4) : VoxelCell(hex: 0x5CA4E0)
        }
        g.set(18, 27, baseZ + 10, VoxelPalette.goldBright)

        // Glowing Azure Sky Crystal Cluster on East Islet
        g.fillBox(xRange: 36...40, yRange: 19...23, zRange: baseZ...baseZ, VoxelPalette.marbleMid)
        g.fillBox(xRange: 38...38, yRange: 21...21, zRange: (baseZ + 1)...(baseZ + 7), VoxelPalette.crystalCyan)
        g.fillBox(xRange: 37...37, yRange: 20...20, zRange: (baseZ + 1)...(baseZ + 4), VoxelCell(hex: 0x8EF8FF, material: .emissive))
        g.fillBox(xRange: 39...39, yRange: 22...22, zRange: (baseZ + 1)...(baseZ + 5), VoxelCell(hex: 0x4ED7F5, material: .emissive))
        g.set(38, 21, baseZ + 8, VoxelCell(hex: 0xD8FFFF, material: .emissive))

        // Golden & Blossom floating-island trees
        let goldenLeaf: [UInt32] = [0xF6C64A, 0xE5A32E, 0xC9831C]
        let sakuraLeaf: [UInt32] = [0xFBC2D6, 0xF09BB9, 0xDE7AA0]
        addOakTree(&g, cx: 8, cy: 19, zBase: baseZ + 1, scale: 1.05, colors: goldenLeaf)
        addOakTree(&g, cx: 25, cy: 12, zBase: baseZ + 1, scale: 0.9, colors: sakuraLeaf)
        addOakTree(&g, cx: 41, cy: 25, zBase: baseZ + 1, scale: 0.85, colors: goldenLeaf)
        addOakTree(&g, cx: 11, cy: 11, zBase: baseZ + 1, scale: 0.8, colors: sakuraLeaf)

        // Marble lantern pillars around bridge
        addLanternPost(&g, x: 24, y: 17, zBase: baseZ + 1, tint: VoxelPalette.crystalCyan)
        addLanternPost(&g, x: 33, y: 17, zBase: baseZ + 1, tint: VoxelPalette.crystalCyan)

        let scale: Float = 0.72
        let offset = SIMD3<Float>(-Float(sx) * 0.5, -Float(sy) * 0.5, -Float(baseZ + 1))
        let staticMesh = VoxelMesher.mesh(g, originOffset: offset, voxelScale: scale)

        // Dynamic drifting voxel cumulus clouds below island
        var dynamic: [VoxelPartMesh] = []
        let cloudPositions: [(SIMD3<Float>, Float, Float)] = [
            (SIMD3(-12, -8, -5.5), 1.0, 0.0),
            (SIMD3(10, -7, -6.2), 1.2, 1.8),
            (SIMD3(0, 12, -4.8), 1.35, 3.1),
            (SIMD3(-15, 8, -3.5), 0.9, 4.4),
            (SIMD3(16, 6, -5.0), 0.95, 2.5),
        ]
        for (i, spec) in cloudPositions.enumerated() {
            var cg = VoxelGrid(sizeX: 10, sizeY: 7, sizeZ: 4)
            cg.fillSphere(cx: 5, cy: 3.5, cz: 2, rx: 4.5, ry: 3.0, rz: 1.7) { _, _, z, _ in
                z <= 1 ? VoxelPalette.cloudShade : VoxelPalette.cloudWhite
            }
            let cMesh = VoxelMesher.mesh(cg, originOffset: SIMD3(-5, -3.5, -2), voxelScale: 0.78)
            dynamic.append(VoxelPartMesh(name: "cloud\(i)", mesh: cMesh, basePosition: spec.0, scale: spec.1, animation: .floatCloud(amplitude: 1.2, speed: 0.45, phase: spec.2)))
        }

        // Voxel heroes on the marble plaza
        let heroPos = SIMD3<Float>((18.5 + offset.x) * scale, (19.0 + offset.y) * scale, 0.02)
        dynamic.append(contentsOf: buildHeroParts(
            name: "skyPaladin",
            bodyColor: 0x3D80D6, capeColor: 0xF5C542, hairColor: 0xE6C275,
            weaponColor: 0xFFFFFF, shieldColor: 0x4EA3E8,
            basePosition: heroPos, scale: 0.35,
            animation: .orbitWalk(center: heroPos, radiusX: 2.2, radiusY: 1.7, speed: 0.50, phase: 1.2, bob: 0.14)
        ))
        // Floating sky crystal core slime / spirit hovering over bridge
        let spiritPos = SIMD3<Float>((29.0 + offset.x) * scale, (20.5 + offset.y) * scale, 1.3)
        dynamic.append(buildSlimePart(name: "skySpirit", hex: 0x62E6FF, basePosition: spiritPos, scale: 0.36, phase: 0.3))

        let pedestalCenter = SIMD3<Float>((18.5 + offset.x) * scale, (19.0 + offset.y) * scale, 0.02)

        return VoxelSceneAsset(
            preset: .skyIsland,
            staticOpaque: staticMesh.opaqueVertices,
            staticTranslucent: staticMesh.translucentVertices,
            dynamicParts: dynamic,
            pedestalCenter: pedestalCenter,
            pedestalTargetWidth: 4.8,
            voxelCount: g.voxelCount,
            cameraTarget: SIMD3(0.5, 0.5, 0.8),
            defaultDistance: 52,
            defaultYaw: -0.25,
            defaultPitch: 0.68,
            defaultSunAngle: -0.58,
            skyTop: SIMD3(0.20, 0.52, 0.88),
            skyHorizon: SIMD3(0.74, 0.90, 0.99),
            hazeColor: SIMD4(0.76, 0.89, 0.98, 0.12),
            fogDensity: 0.0072
        )
    }

    // MARK: - Preset 3: 3D Voxel Battle Arena (3D 演武场)

    private static func buildBattleArenaScene() -> VoxelSceneAsset {
        let sx = 50, sy = 34, sz = 24
        let baseZ = 4
        var g = VoxelGrid(sizeX: sx, sizeY: sy, sizeZ: sz)

        // Stepped carved stone arena slab
        for y in 2..<(sy - 2) {
            for x in 2..<(sx - 2) {
                let isRim = x == 2 || x == sx - 3 || y == 2 || y == sy - 3
                let isDivider = (x == sx / 2 - 1 || x == sx / 2) && y >= 5 && y <= sy - 6
                let isRedSide = x < sx / 2 - 1
                for z in 0...baseZ {
                    if z <= 1 {
                        g.set(x, y, z, VoxelPalette.stoneDark)
                    } else if z <= 3 {
                        g.set(x, y, z, ((x + y) % 2 == 0) ? VoxelPalette.stoneMid : VoxelPalette.stoneDark)
                    } else {
                        if isRim {
                            g.set(x, y, z, VoxelPalette.stoneDark)
                        } else if isDivider {
                            g.set(x, y, z, (y % 4 == 0) ? VoxelPalette.crystalCyan : VoxelPalette.stoneDark)
                        } else {
                            let checker = (x + y) % 2 == 0
                            let redFloor = checker ? VoxelCell(hex: 0xC89F88) : VoxelCell(hex: 0xB88E78)
                            let blueFloor = checker ? VoxelCell(hex: 0x99B4C4) : VoxelCell(hex: 0x89A5B7)
                            g.set(x, y, z, isRedSide ? redFloor : blueFloor)
                        }
                    }
                }
            }
        }

        // Rear terraced spectator battlement & team banners
        for x in 4...(sx - 5) {
            let isRed = x < sx / 2
            let wallColor = isRed ? VoxelCell(hex: 0x9E473D) : VoxelCell(hex: 0x3D6299)
            g.fillBox(xRange: x...x, yRange: (sy - 4)...(sy - 3), zRange: (baseZ + 1)...(baseZ + 3), (x % 3 == 0) ? wallColor : VoxelPalette.stoneMid)
            if x % 6 == 0 {
                g.set(x, sy - 4, baseZ + 4, VoxelPalette.stoneLight)
            }
        }

        // Central 3D low rune divider wall + glowing altar pedestal
        for y in 6...(sy - 7) {
            if y >= 15 && y <= 18 { continue }
            let h = (y % 5 == 0) ? 2 : 1
            for dz in 1...h {
                g.set(sx / 2 - 1, y, baseZ + dz, VoxelPalette.stoneLight)
                g.set(sx / 2, y, baseZ + dz, (dz == 2) ? VoxelPalette.crystalCyan : VoxelPalette.stoneMid)
            }
        }
        // Corner flaming braziers (emissive!) — central brazier moved south to y=11 for unobstructed Boss & Shield view
        for (bx, by) in [(4, 4), (sx - 5, 4), (4, sy - 6), (sx - 5, sy - 6), (sx / 2 - 1, 11), (sx / 2, 11)] {
            g.set(bx, by, baseZ + 1, VoxelPalette.stoneDark)
            g.set(bx, by, baseZ + 2, VoxelPalette.fireMid)
            g.set(bx, by, baseZ + 3, VoxelPalette.fireCore)
        }

        let scale: Float = 0.72
        let offset = SIMD3<Float>(-Float(sx) * 0.5, -Float(sy) * 0.5, -Float(baseZ + 1))
        let staticMesh = VoxelMesher.mesh(g, originOffset: offset, voxelScale: scale, skipBottomFaceAtZ0: true)

        var dynamic: [VoxelPartMesh] = []

        // Red Team Squad (West lane)
        let r1 = SIMD3<Float>((13.0 + offset.x) * scale, (14.0 + offset.y) * scale, 0.02)
        dynamic.append(contentsOf: buildHeroParts(
            name: "redKnight", bodyColor: 0xD9453A, capeColor: 0x8E2520, hairColor: 0x4A2E1A,
            weaponColor: 0xF2E5A6, shieldColor: 0xD9453A,
            basePosition: r1, scale: 0.36, animation: .idleBounce(amplitude: 0.14, speed: 3.0, phase: 0.0)
        ))
        let r2 = SIMD3<Float>((9.0 + offset.x) * scale, (21.0 + offset.y) * scale, 0.02)
        dynamic.append(contentsOf: buildHeroParts(
            name: "redMage", bodyColor: 0xE07436, capeColor: 0x9C3E1A, hairColor: 0xF0D284,
            weaponColor: 0xFF9E44, shieldColor: nil, isMage: true,
            basePosition: r2, scale: 0.34, animation: .idleBounce(amplitude: 0.12, speed: 2.6, phase: 1.2)
        ))
        dynamic.append(buildSlimePart(name: "redSlime", hex: 0xF26D5B, basePosition: SIMD3((18.0 + offset.x) * scale, (11.0 + offset.y) * scale, 0.02), scale: 0.34, phase: 0.4))

        // Blue Team Squad (East lane)
        let b1 = SIMD3<Float>((37.0 + offset.x) * scale, (14.0 + offset.y) * scale, 0.02)
        dynamic.append(contentsOf: buildHeroParts(
            name: "blueKnight", bodyColor: 0x3A74C9, capeColor: 0x1F4482, hairColor: 0x383238,
            weaponColor: 0xA8F0FF, shieldColor: 0x3A74C9,
            basePosition: b1, scale: 0.36, animation: .idleBounce(amplitude: 0.14, speed: 3.0, phase: 0.8)
        ))
        let b2 = SIMD3<Float>((41.0 + offset.x) * scale, (21.0 + offset.y) * scale, 0.02)
        dynamic.append(contentsOf: buildHeroParts(
            name: "blueMage", bodyColor: 0x4EA6D9, capeColor: 0x26658F, hairColor: 0xD8E4F0,
            weaponColor: 0x6CF2FF, shieldColor: nil, isMage: true,
            basePosition: b2, scale: 0.34, animation: .idleBounce(amplitude: 0.12, speed: 2.6, phase: 2.0)
        ))
        dynamic.append(buildSlimePart(name: "blueSlime", hex: 0x4FB8F2, basePosition: SIMD3((32.0 + offset.x) * scale, (11.0 + offset.y) * scale, 0.02), scale: 0.34, phase: 1.5))

        // Sculpted 2x Finer Micro-Voxel Boss (22×18×24, North Center)
        var bossGrid = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
        let bObsidian = VoxelCell(hex: 0x3B254A)
        let bViolet = VoxelCell(hex: 0x5D3E75)
        let bVioletLight = VoxelCell(hex: 0x73508E)
        let bCape = VoxelCell(hex: 0x5E1F3A)
        let bCapeDark = VoxelCell(hex: 0x44162B)
        let bVisor = VoxelCell(hex: 0x261633)
        let bGold = VoxelPalette.goldBright
        let bGoldDark = VoxelPalette.goldDark
        let bEye = VoxelCell(hex: 0xFF3E6C, material: .emissive)
        let bEyeGlint = VoxelCell(hex: 0xFFBDD0, material: .emissive)
        let bRuneCyan = VoxelCell(hex: 0x6CF2FF, material: .emissive)
        let bRuby = VoxelCell(hex: 0xFF3355, material: .emissive)

        // Heavy armored boots & greaves (z 0...5)
        bossGrid.fillBox(xRange: 6...9, yRange: 6...11, zRange: 0...1, bObsidian)
        bossGrid.fillBox(xRange: 12...15, yRange: 6...11, zRange: 0...1, bObsidian)
        bossGrid.fillBox(xRange: 6...9, yRange: 5...6, zRange: 0...1, bGoldDark)
        bossGrid.fillBox(xRange: 12...15, yRange: 5...6, zRange: 0...1, bGoldDark)
        bossGrid.fillBox(xRange: 6...9, yRange: 6...10, zRange: 2...5, bViolet)
        bossGrid.fillBox(xRange: 12...15, yRange: 6...10, zRange: 2...5, bViolet)

        // Waist & golden belt buckle (z 6...8)
        bossGrid.fillBox(xRange: 6...15, yRange: 5...11, zRange: 6...7, bObsidian)
        bossGrid.fillBox(xRange: 9...12, yRange: 4...4, zRange: 6...7, bGold)
        bossGrid.set(10, 4, 6, bRuby)
        bossGrid.set(11, 4, 6, bRuby)

        // Layered royal-violet chest plate (z 8...15)
        bossGrid.fillBox(xRange: 5...16, yRange: 5...11, zRange: 8...15, bViolet)
        bossGrid.fillBox(xRange: 6...15, yRange: 4...4, zRange: 9...14, bVioletLight)
        bossGrid.fillBox(xRange: 6...15, yRange: 4...4, zRange: 14...15, bGoldDark)
        // Glowing cyan diamond chest rune
        bossGrid.set(10, 3, 12, bRuneCyan)
        bossGrid.set(11, 3, 12, bRuneCyan)
        bossGrid.set(10, 3, 11, bRuneCyan)
        bossGrid.set(11, 3, 11, bRuneCyan)
        bossGrid.set(9, 4, 11, bGold)
        bossGrid.set(12, 4, 11, bGold)
        bossGrid.set(10, 3, 13, bGold)
        bossGrid.set(11, 3, 13, bGold)
        bossGrid.set(10, 3, 10, bGold)
        bossGrid.set(11, 3, 10, bGold)

        // Draped crimson-violet cape behind (+Y)
        bossGrid.fillBox(xRange: 5...16, yRange: 12...13, zRange: 3...15, bCape)
        bossGrid.fillBox(xRange: 4...17, yRange: 13...14, zRange: 1...6, bCapeDark)

        // Head helm & recessed dark visor with glowing magenta-crimson eyes (z 16...20)
        bossGrid.fillBox(xRange: 6...15, yRange: 5...11, zRange: 16...20, bObsidian)
        bossGrid.fillBox(xRange: 7...14, yRange: 4...4, zRange: 16...19, bVisor)
        bossGrid.fillBox(xRange: 6...15, yRange: 4...4, zRange: 20...20, bGoldDark)
        // Glowing eyes + bright pink-white inner glints facing south (-Y)
        bossGrid.set(8, 3, 18, bEye)
        bossGrid.set(9, 3, 18, bEyeGlint)
        bossGrid.set(8, 3, 17, bEye)
        bossGrid.set(9, 3, 17, bEye)
        bossGrid.set(12, 3, 18, bEyeGlint)
        bossGrid.set(13, 3, 18, bEye)
        bossGrid.set(12, 3, 17, bEye)
        bossGrid.set(13, 3, 17, bEye)

        // Sculpted golden royal crown + center ruby + curved horns (z 21...23)
        bossGrid.fillBox(xRange: 6...15, yRange: 5...10, zRange: 21...21, bGold)
        bossGrid.set(10, 4, 21, bRuby)
        bossGrid.set(11, 4, 21, bRuby)
        bossGrid.set(10, 4, 22, bGold)
        bossGrid.set(11, 4, 22, bGold)
        // Left & right curved horns
        bossGrid.fillBox(xRange: 4...5, yRange: 7...9, zRange: 19...21, bGoldDark)
        bossGrid.fillBox(xRange: 3...4, yRange: 6...8, zRange: 21...22, bGold)
        bossGrid.set(4, 6, 23, bGold)
        bossGrid.fillBox(xRange: 16...17, yRange: 7...9, zRange: 19...21, bGoldDark)
        bossGrid.fillBox(xRange: 17...18, yRange: 6...8, zRange: 21...22, bGold)
        bossGrid.set(17, 6, 23, bGold)

        // Multi-tiered gold-trimmed shoulder pauldrons & armored gauntlets
        bossGrid.fillBox(xRange: 1...4, yRange: 5...11, zRange: 13...16, bGold)
        bossGrid.fillBox(xRange: 2...4, yRange: 6...10, zRange: 16...17, bVioletLight)
        bossGrid.fillBox(xRange: 0...3, yRange: 6...10, zRange: 11...13, bGoldDark)
        bossGrid.fillBox(xRange: 1...4, yRange: 5...10, zRange: 5...10, bObsidian)
        bossGrid.fillBox(xRange: 1...4, yRange: 4...6, zRange: 5...7, bGoldDark)

        bossGrid.fillBox(xRange: 17...20, yRange: 5...11, zRange: 13...16, bGold)
        bossGrid.fillBox(xRange: 17...19, yRange: 6...10, zRange: 16...17, bVioletLight)
        bossGrid.fillBox(xRange: 18...21, yRange: 6...10, zRange: 11...13, bGoldDark)
        bossGrid.fillBox(xRange: 17...20, yRange: 5...10, zRange: 5...10, bObsidian)
        bossGrid.fillBox(xRange: 17...20, yRange: 4...6, zRange: 5...7, bGoldDark)

        let bossMesh = VoxelMesher.mesh(bossGrid, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0)
        let bossPos = SIMD3<Float>(0.0, (24.0 + offset.y) * scale, 0.02)
        dynamic.append(VoxelPartMesh(
            name: "voxelBoss",
            mesh: bossMesh,
            basePosition: bossPos,
            scale: 0.255,
            animation: .idleBounce(amplitude: 0.14, speed: 1.8, phase: 0.0)
        ))

        // Layer 1: High-resolution spherical micro-voxel energy shell (33×33×33)
        var shieldShellGrid = VoxelGrid(sizeX: 33, sizeY: 33, sizeZ: 33)
        let sShellCell = VoxelCell(hex: 0x68F0FF, alpha: 185, material: .translucent)
        for z in 4...32 {
            for y in 0...32 {
                for x in 0...32 {
                    let dx = Float(x) - 16.0
                    let dy = Float(y) - 16.0
                    let dz = Float(z) - 16.0
                    let d = sqrt(dx * dx + dy * dy + dz * dz)
                    if abs(d - 14.6) <= 0.58 {
                        shieldShellGrid.set(x, y, z, sShellCell)
                    }
                }
            }
        }
        let shieldShellMesh = VoxelMesher.mesh(shieldShellGrid, originOffset: SIMD3(-16.5, -16.5, -16.5), voxelScale: 1.0)
        dynamic.append(VoxelPartMesh(
            name: "bossShieldShell",
            mesh: shieldShellMesh,
            basePosition: SIMD3(bossPos.x, bossPos.y, 3.25),
            scale: 0.275,
            animation: .rotateZ(speed: 0.35, bobAmp: 0.14, bobSpeed: 1.8)
        ))

        // Layer 2: Two fine counter-rotating micro-voxel orbital rune rings (37×37×3)
        func makeRuneRingGrid(phaseDeg: Float) -> VoxelGrid {
            var rg = VoxelGrid(sizeX: 37, sizeY: 37, sizeZ: 3)
            let runeCyan = VoxelCell(hex: 0x8AF7FF, material: .emissive)
            let nodeGold = VoxelCell(hex: 0xFFE8A3, material: .emissive)
            for y in 0...36 {
                for x in 0...36 {
                    let dx = Float(x) - 18.0
                    let dy = Float(y) - 18.0
                    let r = sqrt(dx * dx + dy * dy)
                    guard r >= 16.0 && r <= 17.1 else { continue }
                    var deg = (atan2(dy, dx) * 180.0 / Float.pi) + 180.0 + phaseDeg
                    deg = deg.truncatingRemainder(dividingBy: 360.0)
                    let seg = deg.truncatingRemainder(dividingBy: 45.0)
                    if seg <= 4.8 || seg >= 40.2 {
                        rg.set(x, y, 1, nodeGold)
                    } else if seg >= 11.0 && seg <= 34.0 {
                        rg.set(x, y, 1, runeCyan)
                    }
                }
            }
            return rg
        }
        let ringMeshA = VoxelMesher.mesh(makeRuneRingGrid(phaseDeg: 0), originOffset: SIMD3(-18.5, -18.5, -1.5), voxelScale: 1.0)
        dynamic.append(VoxelPartMesh(
            name: "bossShieldRingA",
            mesh: ringMeshA,
            basePosition: SIMD3(bossPos.x, bossPos.y, 3.25),
            scale: 0.265,
            emissiveBoost: 0.35,
            animation: .orbitRing(tiltX: 0.40, tiltY: 0.18, speed: 0.85, phase: 0.0, bobAmp: 0.14, bobSpeed: 1.8)
        ))
        let ringMeshB = VoxelMesher.mesh(makeRuneRingGrid(phaseDeg: 22.5), originOffset: SIMD3(-18.5, -18.5, -1.5), voxelScale: 1.0)
        dynamic.append(VoxelPartMesh(
            name: "bossShieldRingB",
            mesh: ringMeshB,
            basePosition: SIMD3(bossPos.x, bossPos.y, 3.25),
            scale: 0.265,
            emissiveBoost: 0.35,
            animation: .orbitRing(tiltX: -0.36, tiltY: 0.24, speed: -0.68, phase: 1.5, bobAmp: 0.14, bobSpeed: 1.8)
        ))

        let pedestalCenter = SIMD3<Float>(0.0, (12.0 + offset.y) * scale, 0.02)

        return VoxelSceneAsset(
            preset: .battleArena,
            staticOpaque: staticMesh.opaqueVertices,
            staticTranslucent: staticMesh.translucentVertices,
            dynamicParts: dynamic,
            pedestalCenter: pedestalCenter,
            pedestalTargetWidth: 4.5,
            voxelCount: g.voxelCount,
            cameraTarget: SIMD3(0, 1.0, 1.5),
            defaultDistance: 46,
            defaultYaw: 0.0,
            defaultPitch: 0.66,
            defaultSunAngle: -0.52,
            skyTop: SIMD3(0.24, 0.44, 0.72),
            skyHorizon: SIMD3(0.86, 0.79, 0.70),
            hazeColor: SIMD4(0.88, 0.76, 0.64, 0.11),
            fogDensity: 0.0080
        )
    }
}
