import Foundation
import simd
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - 2× Micro-Voxel Sculpted Hero Style

enum VoxelHeroArchetype: String, Hashable {
    case knight
    case mage
    case ranger
    case paladin
}

struct VoxelHeroStyle: Hashable {
    let archetype: VoxelHeroArchetype
    let bodyHex: UInt32
    let capeHex: UInt32
    let hairHex: UInt32
    let skinHex: UInt32
    let accentHex: UInt32
    let weaponHex: UInt32
    let shieldHex: UInt32?
    let star: Int

    static func from(hero: AutoChessHero, index: Int, isTeamMode: Bool) -> VoxelHeroStyle {
        let lower = hero.classID.lowercased()
        let archetype: VoxelHeroArchetype
        if lower.contains("mage") || lower.contains("elemental") || lower.contains("acolyte") || lower.contains("druid") || lower.contains("bard") {
            archetype = .mage
        } else if lower.contains("ranger") || lower.contains("scout") || lower.contains("wind") {
            archetype = .ranger
        } else if lower.contains("paladin") || lower.contains("guardian") || lower.contains("valkyrie") {
            archetype = .paladin
        } else {
            archetype = .knight
        }

        let teamBodies: [UInt32] = [0xD44237, 0x3271C9, 0x2F9E66]
        let teamCapes: [UInt32] = [0x8A221D, 0x1D4480, 0x1C613E]
        let soloBodies: [UInt32] = [0x3A6EC4, 0xD45042, 0x7A4EC7, 0x2F9E66, 0xE08B32, 0x3CA0B8]
        let soloCapes: [UInt32] = [0x1F4382, 0x8F2B22, 0x4A2B85, 0x1B633F, 0x995617, 0x1E657A]
        let hairs: [UInt32] = [0x59361F, 0xE8C87A, 0x302930, 0xA64B2A, 0xD6DFEB, 0x6E4826]

        let bodyHex: UInt32
        let capeHex: UInt32
        if isTeamMode {
            let t = abs(hero.teamIndex) % teamBodies.count
            bodyHex = teamBodies[t]
            capeHex = teamCapes[t]
        } else {
            let s = abs(index) % soloBodies.count
            bodyHex = soloBodies[s]
            capeHex = soloCapes[s]
        }

        var hairHex = hairs[abs(index + hero.teamIndex) % hairs.count]
        if let hc = hero.appearance?.hairColor?.lowercased() {
            if hc.contains("silver") || hc.contains("white") { hairHex = 0xDCE3EB }
            else if hc.contains("gold") || hc.contains("blond") || hc.contains("amber") { hairHex = 0xECC86A }
            else if hc.contains("black") || hc.contains("dark") { hairHex = 0x2A252C }
            else if hc.contains("red") || hc.contains("auburn") { hairHex = 0xB8462A }
            else if hc.contains("blue") { hairHex = 0x447EC7 }
            else if hc.contains("chestnut") || hc.contains("brown") { hairHex = 0x6B4024 }
        }

        let accentHex: UInt32 = hero.star >= 4 ? 0xFFD95A : (archetype == .mage ? 0x7DF4FF : 0xF5C542)
        let weaponHex: UInt32
        let shieldHex: UInt32?
        switch archetype {
        case .knight:
            weaponHex = hero.star >= 3 ? 0xFFF0A6 : 0xDCE9F5
            shieldHex = bodyHex
        case .paladin:
            weaponHex = 0xFFF2B2
            shieldHex = 0xF2EFE6
        case .mage:
            weaponHex = hero.star >= 3 ? 0xA8FAFF : 0x62E6FF
            shieldHex = nil
        case .ranger:
            weaponHex = 0xB57941
            shieldHex = nil
        }

        return VoxelHeroStyle(
            archetype: archetype,
            bodyHex: bodyHex,
            capeHex: capeHex,
            hairHex: hairHex,
            skinHex: 0xFCD6B5,
            accentHex: accentHex,
            weaponHex: weaponHex,
            shieldHex: shieldHex,
            star: max(1, hero.star)
        )
    }
}

// MARK: - 2× Micro-Voxel Tree Kind

enum VoxelTreeKind: CaseIterable {
    case oak
    case autumnMaple
    case blossom
    case pine
    case skyGold
    case skySakura
}

// MARK: - Shared 2× Sculpted Asset Factory (Matching 22×18×24 Boss Craft)

enum VoxelSculptedLibrary {
    // Cohesive warm Ghibli/HD-2D Meadow palette
    private static let stoneLight = VoxelCell(hex: 0xCFC9BC)
    private static let stoneMid = VoxelCell(hex: 0xACA699)
    private static let stoneDark = VoxelCell(hex: 0x7A756A)
    private static let obsidian = VoxelCell(hex: 0x3A2449)
    private static let violet = VoxelCell(hex: 0x5C3D73)
    private static let violetLight = VoxelCell(hex: 0x74508F)
    private static let marbleLight = VoxelCell(hex: 0xF2EFE6)
    private static let marbleMid = VoxelCell(hex: 0xDBD5C7)
    private static let gold = VoxelCell(hex: 0xF5C542)
    private static let goldDark = VoxelCell(hex: 0xC28D1B)
    private static let woodLight = VoxelCell(hex: 0xBE874E)
    private static let woodMid = VoxelCell(hex: 0x946032)
    private static let woodDark = VoxelCell(hex: 0x633E20)
    private static let roofRed = VoxelCell(hex: 0xC84D3A)
    private static let roofRedLight = VoxelCell(hex: 0xDF6650)
    private static let roofRedDark = VoxelCell(hex: 0x993527)
    private static let roofGreen = VoxelCell(hex: 0x4E8E57)
    private static let roofGreenLight = VoxelCell(hex: 0x67AB6F)
    private static let roofBlue = VoxelCell(hex: 0x3F7BC0)
    private static let roofBlueLight = VoxelCell(hex: 0x5B99DB)
    private static let plaster = VoxelCell(hex: 0xEFE6CE)
    private static let plasterShade = VoxelCell(hex: 0xE0D4B7)
    private static let tentCream = VoxelCell(hex: 0xF5E9C9)
    private static let tentRed = VoxelCell(hex: 0xC94738)
    private static let glowWarm = VoxelCell(hex: 0xFFD96E, material: .emissive)
    private static let glowCyan = VoxelCell(hex: 0x6CF2FF, material: .emissive)
    private static let glowCyanBright = VoxelCell(hex: 0xC8FCFF, material: .emissive)
    private static let glowMagenta = VoxelCell(hex: 0xFF4277, material: .emissive)
    private static let glowFire = VoxelCell(hex: 0xFF8C2A, material: .emissive)
    private static let glowFireCore = VoxelCell(hex: 0xFFF099, material: .emissive)
    private static let cloudWhite = VoxelCell(hex: 0xFBFCFF)
    private static let cloudShade = VoxelCell(hex: 0xD8E6F5)

    // MARK: 1. 2× Sculpted Micro-Voxel Hero (18×14×22)

    static func buildSculptedHero(style: VoxelHeroStyle) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 14, sizeZ: 22)
        let tunic = VoxelCell(hex: style.bodyHex)
        let tunicLight = tunic.shaded(factor: 1.14)
        let tunicShade = tunic.shaded(factor: 0.78)
        let cape = VoxelCell(hex: style.capeHex)
        let capeDark = cape.shaded(factor: 0.80)
        let hair = VoxelCell(hex: style.hairHex)
        let hairLight = hair.shaded(factor: 1.18)
        let skin = VoxelCell(hex: style.skinHex)
        let skinBlush = VoxelCell(hex: 0xF2A096)
        let boot = VoxelCell(hex: 0x523420)
        let bootSole = VoxelCell(hex: 0x3A2416)
        let belt = VoxelCell(hex: 0x6E4524)
        let accent = VoxelCell(hex: style.accentHex)
        let eye = VoxelCell(hex: 0x1F2430)
        let glint = VoxelCell(hex: 0xFFFFFF)

        // Boots & greaves (z 0...4)
        for lx in [6, 10] {
            g.fillBox(xRange: lx...(lx + 1), yRange: 5...8, zRange: 0...0, bootSole)
            g.fillBox(xRange: lx...(lx + 1), yRange: 5...8, zRange: 1...2, boot)
            g.fillBox(xRange: lx...(lx + 1), yRange: 6...8, zRange: 3...4, tunicShade)
        }

        // Waist belt & ornate clasp (z 5...6)
        g.fillBox(xRange: 6...11, yRange: 5...8, zRange: 5...6, belt)
        g.fillBox(xRange: 8...9, yRange: 4...4, zRange: 5...6, accent)

        // Layered torso cuirass / tunic (z 7...11)
        g.fillBox(xRange: 6...11, yRange: 5...8, zRange: 7...11, tunic)
        g.fillBox(xRange: 7...10, yRange: 4...4, zRange: 7...10, tunicLight)
        // Collar / chest emblem
        if style.archetype == .paladin || style.archetype == .knight {
            g.set(8, 4, 9, accent)
            g.set(9, 4, 9, accent)
            g.set(8, 4, 8, gold)
            g.set(9, 4, 8, gold)
            g.fillBox(xRange: 6...11, yRange: 5...8, zRange: 11...11, marbleMid)
        } else if style.archetype == .mage {
            g.set(8, 4, 9, glowCyan)
            g.set(9, 4, 9, glowCyan)
            g.fillBox(xRange: 6...11, yRange: 4...4, zRange: 6...6, gold)
        } else {
            // Ranger diagonal leather strap
            g.set(6, 4, 10, belt); g.set(7, 4, 9, belt); g.set(8, 4, 8, belt); g.set(9, 4, 7, belt)
        }

        // Draped layered cape on back (+Y)
        g.fillBox(xRange: 6...11, yRange: 9...9, zRange: 3...11, cape)
        g.fillBox(xRange: 5...12, yRange: 10...10, zRange: 2...6, capeDark)

        // Sculpted arms + shoulder pauldrons
        for (ax, px) in [(4, 4...5), (12, 12...13)] {
            g.fillBox(xRange: ax...(ax + 1), yRange: 6...8, zRange: 6...8, skin)
            g.fillBox(xRange: px, yRange: 5...8, zRange: 9...11, style.archetype == .mage ? tunicShade : accent)
            g.fillBox(xRange: ax...(ax + 1), yRange: 5...8, zRange: 8...8, tunicShade)
        }

        // Detailed chibi head (z 12...18) — larger expressive head reads crisply at map & battle scale
        g.fillBox(xRange: 5...12, yRange: 4...9, zRange: 12...17, skin)
        g.fillBox(xRange: 6...11, yRange: 3...3, zRange: 12...17, skin)
        // Soft blush cheeks
        g.set(6, 3, 13, skinBlush)
        g.set(11, 3, 13, skinBlush)
        // Crisp 2×2 eyes with white catchlight glint facing front (-Y)
        for ex in [6, 10] {
            g.set(ex, 3, 14, eye)
            g.set(ex + 1, 3, 14, eye)
            g.set(ex, 3, 15, ex == 6 ? glint : eye)
            g.set(ex + 1, 3, 15, ex == 10 ? glint : eye)
        }

        // Hair base & layered side bangs
        g.fillBox(xRange: 4...13, yRange: 4...10, zRange: 17...18, hair)
        g.fillBox(xRange: 4...13, yRange: 8...10, zRange: 12...17, hair)
        g.fillBox(xRange: 4...5, yRange: 4...8, zRange: 13...17, hair)
        g.fillBox(xRange: 12...13, yRange: 4...8, zRange: 13...17, hair)
        g.fillBox(xRange: 6...10, yRange: 3...3, zRange: 17...17, hairLight)

        // Archetype headgear
        switch style.archetype {
        case .mage:
            // Sculpted pointed wizard hat with gold band
            g.fillBox(xRange: 2...15, yRange: 2...11, zRange: 18...18, cape)
            g.fillBox(xRange: 4...13, yRange: 4...10, zRange: 19...19, gold)
            g.fillBox(xRange: 5...12, yRange: 5...9, zRange: 20...20, cape)
            g.fillBox(xRange: 7...10, yRange: 6...9, zRange: 21...21, cape.shaded(factor: 1.15))
        case .paladin:
            // Golden winged crest / circlet
            g.fillBox(xRange: 5...12, yRange: 3...9, zRange: 18...18, gold)
            g.set(8, 2, 18, glowCyan)
            g.set(9, 2, 18, glowCyan)
            g.set(4, 5, 19, marbleLight); g.set(3, 6, 20, marbleLight)
            g.set(13, 5, 19, marbleLight); g.set(14, 6, 20, marbleLight)
        case .knight:
            // Knightly helm crest plume
            g.fillBox(xRange: 8...9, yRange: 3...10, zRange: 19...20, cape)
            g.fillBox(xRange: 8...9, yRange: 5...11, zRange: 21...21, cape.shaded(factor: 1.2))
            if style.star >= 4 {
                g.fillBox(xRange: 6...11, yRange: 3...4, zRange: 18...18, gold)
            }
        case .ranger:
            // Forest hood brim & golden feather
            g.fillBox(xRange: 4...13, yRange: 3...10, zRange: 18...19, cape)
            g.set(13, 4, 19, gold)
            g.set(14, 5, 20, gold)
            g.set(15, 6, 21, glowWarm)
        }

        // Weapons & shields
        switch style.archetype {
        case .mage:
            let staff = woodMid
            let orb = VoxelCell(hex: style.weaponHex, material: .emissive)
            g.fillBox(xRange: 14...14, yRange: 4...4, zRange: 2...16, staff)
            g.fillBox(xRange: 13...15, yRange: 3...5, zRange: 17...19, orb)
            g.set(14, 4, 20, glowCyanBright)
        case .ranger:
            let bow = VoxelCell(hex: style.weaponHex)
            let string = VoxelCell(hex: 0xECE5D3)
            g.fillBox(xRange: 14...14, yRange: 3...3, zRange: 4...13, bow)
            g.set(13, 4, 4, bow); g.set(13, 4, 13, bow)
            g.fillBox(xRange: 13...13, yRange: 5...5, zRange: 5...12, string)
            // Quiver on back
            g.fillBox(xRange: 10...11, yRange: 10...11, zRange: 8...13, belt)
            g.set(10, 11, 14, marbleLight); g.set(11, 10, 14, roofRed)
        case .knight, .paladin:
            let blade = VoxelCell(hex: style.weaponHex)
            let bladeGlow = style.star >= 4 ? VoxelCell(hex: 0xFFF3B0, material: .emissive) : blade.shaded(factor: 1.08)
            // Crossguard & hilt
            g.fillBox(xRange: 14...14, yRange: 4...4, zRange: 5...7, belt)
            g.fillBox(xRange: 13...15, yRange: 3...5, zRange: 7...7, gold)
            // Tapered greatsword blade
            g.fillBox(xRange: 14...14, yRange: 3...4, zRange: 8...16, blade)
            g.set(14, 3, 17, bladeGlow)
            if let sHex = style.shieldHex {
                let sMain = VoxelCell(hex: sHex)
                let sBorder = gold
                g.fillBox(xRange: 2...3, yRange: 4...6, zRange: 5...10, sMain)
                g.fillBox(xRange: 2...2, yRange: 4...6, zRange: 10...10, sBorder)
                g.fillBox(xRange: 2...2, yRange: 4...6, zRange: 5...5, sBorder)
                g.set(2, 5, 8, accent)
                g.set(2, 5, 7, accent)
            }
        }

        // High-star golden crown halo
        if style.star >= 4 {
            for x in [7, 10] { g.set(x, 3, 21, glowWarm) }
        }

        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -7, 0), voxelScale: 1.0)
    }

    // MARK: 2. 2× Sculpted Slime (14×14×12)

    static func buildSculptedSlime(hex: UInt32) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 14, sizeZ: 12)
        let body = VoxelCell(hex: hex)
        let crown = body.shaded(factor: 1.24)
        let base = body.shaded(factor: 0.72)
        let glint = VoxelCell(hex: 0xFFFFFF)
        let eye = VoxelCell(hex: 0x1A2130)
        let cheek = VoxelCell(hex: 0xFF9EB0)

        g.fillSphere(cx: 7.0, cy: 7.0, cz: 4.5, rx: 6.2, ry: 6.0, rz: 5.0) { x, y, z, d in
            if z < 0 { return nil }
            if z == 0 { return base }
            if z >= 8 && d < 0.78 { return crown }
            if x <= 4 && y <= 5 && z >= 6 && z <= 8 { return glint }
            return body
        }
        // Little bouncy top droplet tuft
        g.fillBox(xRange: 6...7, yRange: 6...7, zRange: 9...10, crown)
        g.set(6, 6, 11, glint)
        // Expressive eyes + blush facing front (-Y)
        for ex in [4, 8] {
            g.fillBox(xRange: ex...(ex + 1), yRange: 1...1, zRange: 4...5, eye)
            g.set(ex, 1, 5, glint)
        }
        g.set(3, 2, 3, cheek)
        g.set(10, 2, 3, cheek)

        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -7, 0), voxelScale: 1.0)
    }

    // MARK: 3. 2× Sculpted Trees & Natural Props

    static func buildTree(kind: VoxelTreeKind) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 22)

        func noise(_ x: Int, _ y: Int, _ z: Int) -> Float {
            var h = UInt32(bitPattern: Int32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ z &* 2147483647))
            h = (h ^ (h >> 13)) &* 1274126177
            h = h ^ (h >> 16)
            return Float(h & 0xFFFF) / 65535.0
        }

        let leaves: [UInt32]
        let isPine: Bool
        switch kind {
        case .oak:
            leaves = [0x78BE4A, 0x5EA33A, 0x457E2B, 0x356421]
            isPine = false
        case .autumnMaple:
            leaves = [0xF7B23B, 0xE27926, 0xC44A23, 0x993419]
            isPine = false
        case .blossom:
            leaves = [0xFFD0E0, 0xF5A4C2, 0xE47DA6, 0xCC5E89]
            isPine = false
        case .pine:
            leaves = [0x5B9F6E, 0x3F7A53, 0x2B5B3E, 0x1E422C]
            isPine = true
        case .skyGold:
            leaves = [0xFFE066, 0xF2B538, 0xD68F1E, 0xB57012]
            isPine = false
        case .skySakura:
            leaves = [0xFFD9E6, 0xF7B0CA, 0xE688AD, 0xCF658E]
            isPine = false
        }

        // Flared textured trunk
        g.fillBox(xRange: 6...9, yRange: 6...9, zRange: 0...1, woodDark)
        g.fillBox(xRange: 7...8, yRange: 5...10, zRange: 0...0, woodDark)
        g.fillBox(xRange: 5...10, yRange: 7...8, zRange: 0...0, woodDark)
        g.fillBox(xRange: 7...8, yRange: 7...8, zRange: 1...8, woodMid)
        g.set(7, 6, 4, woodLight)
        g.set(8, 8, 6, woodDark)

        if isPine {
            var z = 5
            let tiers: [(Float, Float, Int)] = [(6.2, 3.8, 5), (5.0, 2.6, 5), (3.8, 1.4, 4), (2.4, 0.3, 4)]
            for (tierIdx, spec) in tiers.enumerated() {
                g.fillCone(cx: 8.0, cy: 8.0, zBase: z, height: spec.2, baseRadius: spec.0, topRadius: spec.1) { x, y, zz, t in
                    if t < 0.25 && noise(x, y, zz) > 0.72 { return nil }
                    let ci = min(leaves.count - 1, max(0, (t > 0.62 ? 0 : 1) + (tierIdx == 0 ? 1 : 0)))
                    return VoxelCell(hex: leaves[ci], material: .foliage)
                }
                z += 4
            }
            g.set(7, 7, z, VoxelCell(hex: leaves[0], material: .foliage))
            g.set(8, 8, z, VoxelCell(hex: leaves[0], material: .foliage))
        } else {
            // Multi-lobed organic rounded canopy
            let lobes: [(Float, Float, Float, Float, Float)] = [
                (8.0, 8.0, 13.0, 5.8, 4.6),
                (5.2, 7.2, 11.2, 4.0, 3.4),
                (10.8, 7.8, 11.6, 4.0, 3.4),
                (8.0, 10.6, 12.2, 3.8, 3.2),
                (8.0, 6.2, 15.2, 3.8, 3.0),
            ]
            for (cx, cy, cz, rx, rz) in lobes {
                g.fillSphere(cx: cx, cy: cy, cz: cz, rx: rx, ry: rx, rz: rz) { x, y, z, d in
                    if d > 0.88 && noise(x, y, z) > 0.58 { return nil }
                    let ci: Int
                    if z >= 15 { ci = 0 }
                    else if z >= 12 { ci = noise(x, y, z) > 0.45 ? 0 : 1 }
                    else if z >= 10 { ci = noise(x, y, z) > 0.45 ? 1 : 2 }
                    else { ci = 3 }
                    return VoxelCell(hex: leaves[ci], material: .foliage)
                }
            }
        }

        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildRockCluster() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 8)
        g.fillSphere(cx: 4.5, cy: 5.0, cz: 2.0, rx: 3.4, ry: 3.0, rz: 2.8) { _, _, z, _ in
            z >= 4 ? stoneLight : (z >= 2 ? stoneMid : stoneDark)
        }
        g.fillSphere(cx: 7.2, cy: 3.8, cz: 1.2, rx: 2.2, ry: 2.0, rz: 1.8) { _, _, z, _ in
            z >= 2 ? stoneLight : stoneMid
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildLanternPost(cyan: Bool = false) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 5, sizeY: 5, sizeZ: 12)
        g.fillBox(xRange: 1...3, yRange: 1...3, zRange: 0...1, stoneDark)
        g.set(2, 2, 2, stoneMid)
        g.fillBox(xRange: 2...2, yRange: 2...2, zRange: 3...7, woodDark)
        g.fillBox(xRange: 1...3, yRange: 1...3, zRange: 8...9, cyan ? glowCyan : glowWarm)
        g.fillBox(xRange: 1...3, yRange: 1...3, zRange: 10...10, woodDark)
        g.set(2, 2, 11, gold)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-2.5, -2.5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildSkyCrystalCluster() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 18)
        g.fillBox(xRange: 3...8, yRange: 3...8, zRange: 0...1, marbleMid)
        g.fillBox(xRange: 5...6, yRange: 5...6, zRange: 2...14, glowCyan)
        g.set(5, 5, 15, glowCyanBright); g.set(6, 6, 15, glowCyanBright)
        g.set(5, 5, 16, glowCyanBright)
        g.fillBox(xRange: 3...4, yRange: 4...5, zRange: 2...9, glowCyan)
        g.set(3, 4, 10, glowCyanBright)
        g.fillBox(xRange: 7...8, yRange: 6...7, zRange: 2...11, VoxelCell(hex: 0x4ED7F5, material: .emissive))
        g.set(8, 7, 12, glowCyanBright)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCloudCluster() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 12, sizeZ: 7)
        g.fillSphere(cx: 9, cy: 6, cz: 3, rx: 6.5, ry: 4.5, rz: 2.6) { _, _, z, _ in z <= 2 ? cloudShade : cloudWhite }
        g.fillSphere(cx: 4.5, cy: 6.5, cz: 2.4, rx: 3.8, ry: 3.2, rz: 2.0) { _, _, z, _ in z <= 1 ? cloudShade : cloudWhite }
        g.fillSphere(cx: 13.5, cy: 5.5, cz: 2.5, rx: 3.6, ry: 3.0, rz: 2.0) { _, _, z, _ in z <= 1 ? cloudShade : cloudWhite }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -6, -3), voxelScale: 1.0)
    }

    // MARK: 4. 2× Sculpted Landmarks (Matching 22×18×24 Boss Craft)

    static func buildLandmark(asset: String, role: AutoChessWorldNode.Role, theme: MeadowMapTheme) -> VoxelMeshData {
        if theme == .skyIsland {
            switch role {
            case .camp: return buildSkyCampDock()
            case .finalBoss, .showdown: return buildSkyBossSanctum()
            case .combat, .elite: return buildSkyBastion()
            case .wonder:
                if asset.contains("Gazebo") || asset.contains("Pavilion") { return buildSkyGazebo() }
                if asset.contains("Waystone") { return buildSkyWaystone() }
                return buildSkyRewardCache()
            }
        }
        switch role {
        case .camp: return buildCampTentLandmark()
        case .finalBoss, .showdown: return buildBossSanctumLandmark(altarStyle: asset.contains("Altar"))
        case .combat, .elite: return buildWatchtowerLandmark()
        case .wonder:
            if asset.contains("Waystone") { return buildWaystoneLandmark() }
            if asset.contains("Shrine") || asset.contains("Pavilion") { return buildShrineLandmark() }
            if asset.contains("Wagon") { return buildMerchantWagonLandmark() }
            return buildRewardCottageLandmark()
        }
    }

    private static func buildCampTentLandmark() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 18)
        // Carved stone campfire ring beside royal pavilion tent
        g.fillCylinder(cx: 11, cy: 9, z0: 0, z1: 0, radius: 9.0) { _, _, _, d in d > 0.85 ? stoneMid : stoneLight }
        // Striped royal pavilion tent (x 3...15, y 4...14)
        for dz in 0...9 {
            let inset = max(0, (dz - 2) / 1)
            let loX = 3 + inset / 2
            let hiX = 15 - inset / 2
            guard loX <= hiX else { break }
            for y in 4...13 {
                let openDoor = (y == 4 && dz <= 4 && loX <= 9 && hiX >= 9 && abs(9 - 9) <= 2)
                for x in loX...hiX {
                    if openDoor && x >= 7 && x <= 11 {
                        if dz == 0 { g.set(x, y, dz + 1, woodDark) }
                        continue
                    }
                    let isOuter = (x == loX || x == hiX || y == 4 || y == 13 || dz >= 8)
                    guard isOuter else { continue }
                    let stripe = ((x + y) / 2) % 2 == 0
                    g.set(x, y, dz + 1, stripe ? tentRed : tentCream)
                }
            }
        }
        g.fillBox(xRange: 9...9, yRange: 3...14, zRange: 10...11, woodMid)
        g.fillBox(xRange: 9...9, yRange: 3...3, zRange: 12...14, woodDark)
        g.set(9, 3, 15, gold)
        g.fillBox(xRange: 10...13, yRange: 3...3, zRange: 13...14, tentRed)
        g.set(13, 3, 14, gold)

        // Glowing campfire & lantern post
        for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] { g.set(17 + dx, 7 + dy, 1, stoneDark) }
        g.set(17, 7, 1, glowFire)
        g.set(17, 7, 2, glowFireCore)
        g.set(17, 7, 3, glowFire)
        g.fillBox(xRange: 16...17, yRange: 11...12, zRange: 1...3, woodLight)
        g.set(16, 11, 4, gold)
        g.fillBox(xRange: 3...3, yRange: 3...3, zRange: 1...4, woodDark)
        g.set(3, 3, 5, glowWarm)
        g.set(3, 3, 6, woodDark)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildWatchtowerLandmark() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 18, sizeZ: 28)
        // Stepped stone bastion base
        g.fillBox(xRange: 2...15, yRange: 2...15, zRange: 0...1, stoneDark)
        for z in 2...14 {
            for y in 3...14 {
                for x in 3...14 {
                    let edge = x == 3 || x == 14 || y == 3 || y == 14
                    guard edge else { continue }
                    let corner = (x <= 4 || x >= 13) && (y <= 4 || y >= 13)
                    let isDoor = y == 3 && x >= 7 && x <= 10 && z <= 6
                    let isWindow = (z == 10 || z == 11) && ((x == 8 || x == 9) && (y == 3 || y == 14) || (y == 8 || y == 9) && (x == 3 || x == 14))
                    if isDoor {
                        g.set(x, y, z, z == 6 ? goldDark : woodDark)
                    } else if isWindow {
                        g.set(x, y, z, glowWarm)
                    } else if z == 8 {
                        g.set(x, y, z, woodDark)
                    } else if z > 8 {
                        g.set(x, y, z, corner ? woodDark : ((z % 2 == 0) ? plaster : plasterShade))
                    } else {
                        g.set(x, y, z, corner ? stoneDark : (((x + y + z) % 2 == 0) ? stoneMid : stoneLight))
                    }
                }
            }
        }
        // Timber balcony & crenellations
        g.fillBox(xRange: 1...16, yRange: 1...16, zRange: 14...15) { x, y, z in
            let outer = x == 1 || x == 16 || y == 1 || y == 16
            guard outer else { return nil }
            if z == 15 && (x + y) % 2 == 0 { return nil }
            return woodDark
        }
        // Stepped terracotta roof
        for step in 0...6 {
            let lo = 1 + step
            let hi = 16 - step
            let z = 16 + step
            for y in lo...hi {
                for x in lo...hi {
                    if x == lo || x == hi || y == lo || y == hi || step == 6 {
                        g.set(x, y, z, step == 0 ? roofRedDark : ((x + y) % 3 == 0 ? roofRedLight : roofRed))
                    }
                }
            }
        }
        // Pennant pole
        g.fillBox(xRange: 8...8, yRange: 8...8, zRange: 22...26, woodDark)
        g.set(8, 8, 27, gold)
        g.fillBox(xRange: 9...14, yRange: 8...8, zRange: 24...26, roofRed)
        g.set(14, 8, 25, gold)
        g.set(11, 8, 25, gold)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildBossSanctumLandmark(altarStyle: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 24, sizeY: 22, sizeZ: 28)
        // Obsidian stepped temple pyramid plinth
        g.fillBox(xRange: 1...22, yRange: 1...20, zRange: 0...1, stoneDark)
        g.fillBox(xRange: 2...21, yRange: 2...19, zRange: 2...3, obsidian)
        g.fillBox(xRange: 3...20, yRange: 3...18, zRange: 4...4, goldDark)
        // Four corner flaming braziers
        for (bx, by) in [(2, 2), (21, 2), (2, 19), (21, 19)] {
            g.fillBox(xRange: bx...bx, yRange: by...by, zRange: 4...6, stoneDark)
            g.set(bx, by, 7, glowFire)
            g.set(bx, by, 8, glowFireCore)
        }
        // Carved pillars
        for (px, py) in [(4, 5), (19, 5), (4, 16), (19, 16)] {
            g.fillBox(xRange: px...(px + 1), yRange: py...(py + 1), zRange: 5...16, violet)
            g.fillBox(xRange: px...(px + 1), yRange: py...(py + 1), zRange: 15...16, gold)
        }
        if altarStyle {
            // Open glowing boss altar monolith
            g.fillBox(xRange: 7...16, yRange: 7...14, zRange: 5...7, obsidian)
            g.fillBox(xRange: 9...14, yRange: 9...12, zRange: 8...10, violetLight)
            g.fillBox(xRange: 10...13, yRange: 10...11, zRange: 11...18, glowMagenta)
            g.fillBox(xRange: 11...12, yRange: 10...11, zRange: 19...21, glowCyanBright)
        } else {
            // Grand dark Sanctum sanctum roof + glowing magenta portal core
            g.fillBox(xRange: 5...18, yRange: 6...16, zRange: 5...15) { x, y, z in
                let outer = x == 5 || x == 18 || y == 6 || y == 16
                if y == 6 && x >= 9 && x <= 14 && z <= 12 {
                    return (z == 12 || x == 9 || x == 14) ? gold : glowMagenta
                }
                guard outer else { return nil }
                return (z % 3 == 0) ? obsidian : violet
            }
            for step in 0...6 {
                let loX = 4 + step
                let hiX = 19 - step
                let loY = 5 + step
                let hiY = 17 - step
                let z = 16 + step
                for y in loY...hiY {
                    for x in loX...hiX {
                        if x == loX || x == hiX || y == loY || y == hiY || step == 6 {
                            g.set(x, y, z, (step % 2 == 0) ? obsidian : violetLight)
                        }
                    }
                }
            }
            g.fillBox(xRange: 11...12, yRange: 10...11, zRange: 23...25, glowMagenta)
            g.set(11, 10, 26, gold)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-12, -11, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildRewardCottageLandmark() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 16, sizeZ: 18)
        g.fillBox(xRange: 2...15, yRange: 2...13, zRange: 0...1, stoneMid)
        // Warm cream cottage walls with oak beams
        g.fillBox(xRange: 3...14, yRange: 3...12, zRange: 2...9) { x, y, z in
            let edge = x == 3 || x == 14 || y == 3 || y == 12
            guard edge else { return nil }
            let corner = (x == 3 || x == 14) && (y == 3 || y == 12)
            if y == 3 && x >= 7 && x <= 10 && z <= 6 { return woodDark }
            if (z == 5 || z == 6) && ((x == 5 || x == 12) && y == 3 || (y == 7 || y == 8) && (x == 3 || x == 14)) { return glowWarm }
            return corner ? woodMid : plaster
        }
        // Gabled emerald roof
        for step in 0...6 {
            let z = 10 + step
            let loY = 1 + step
            let hiY = 14 - step
            guard loY <= hiY else { break }
            for x in 2...15 {
                for y in loY...hiY {
                    if y == loY || y == hiY || step == 6 {
                        g.set(x, y, z, (x + y) % 3 == 0 ? roofGreenLight : roofGreen)
                    } else if x == 2 || x == 15 {
                        g.set(x, y, z, plasterShade)
                    }
                }
            }
        }
        // Little stone chimney & golden chest outside
        g.fillBox(xRange: 12...13, yRange: 9...10, zRange: 11...17, stoneDark)
        g.fillBox(xRange: 4...6, yRange: 1...2, zRange: 2...3, gold)
        g.set(5, 1, 3, glowWarm)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildMerchantWagonLandmark() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 14, sizeZ: 14)
        // Wheels
        for (wx, wy) in [(4, 3), (13, 3), (4, 10), (13, 10)] {
            g.fillBox(xRange: (wx - 1)...(wx + 1), yRange: wy...wy, zRange: 0...2, woodDark)
            g.set(wx, wy, 1, gold)
        }
        // Timber cart bed
        g.fillBox(xRange: 3...14, yRange: 4...9, zRange: 2...4, woodMid)
        g.fillBox(xRange: 3...14, yRange: 3...10, zRange: 4...4, goldDark)
        // Arched cream canvas canopy with gold ribs
        for dz in 0...6 {
            let inset = dz >= 4 ? dz - 3 : 0
            let loY = 4 + inset
            let hiY = 9 - inset
            guard loY <= hiY else { break }
            for x in 3...14 {
                let rib = x == 3 || x == 7 || x == 10 || x == 14
                for y in loY...hiY {
                    if y == loY || y == hiY || dz >= 5 {
                        g.set(x, y, 5 + dz, rib ? gold : tentCream)
                    }
                }
            }
        }
        // Glowing lantern hanging at front
        g.set(2, 6, 6, glowWarm)
        g.set(2, 6, 7, woodDark)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -7, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildWaystoneLandmark() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 14, sizeZ: 22)
        g.fillCylinder(cx: 7, cy: 7, z0: 0, z1: 1, radius: 5.5) { _, _, z, _ in z == 0 ? stoneDark : stoneLight }
        g.fillCylinder(cx: 7, cy: 7, z0: 2, z1: 3, radius: 3.8) { _, _, _, _ in stoneMid }
        g.fillBox(xRange: 5...8, yRange: 5...8, zRange: 4...12, stoneDark)
        g.fillBox(xRange: 6...7, yRange: 4...4, zRange: 6...10, glowCyan)
        g.fillBox(xRange: 6...7, yRange: 5...8, zRange: 13...19, glowCyan)
        g.set(6, 6, 20, glowCyanBright); g.set(7, 7, 20, glowCyanBright)
        g.set(6, 6, 21, glowCyanBright)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -7, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildShrineLandmark() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 16, sizeZ: 20)
        g.fillBox(xRange: 2...15, yRange: 2...13, zRange: 0...1, stoneLight)
        for (px, py) in [(4, 4), (13, 4), (4, 11), (13, 11)] {
            g.fillBox(xRange: px...px, yRange: py...py, zRange: 2...10, marbleLight)
            g.set(px, py, 2, gold)
            g.set(px, py, 10, gold)
        }
        // Blue-domed gazebo roof
        g.fillSphere(cx: 9, cy: 8, cz: 11, rx: 6.8, ry: 5.6, rz: 5.2) { _, _, z, d in
            guard z >= 11 else { return nil }
            if z == 11 { return gold }
            return d > 0.78 ? roofBlue : roofBlueLight
        }
        g.set(8, 7, 17, gold); g.set(9, 7, 17, gold)
        g.set(8, 7, 18, glowWarm)
        // Floating shrine orb
        g.fillBox(xRange: 8...9, yRange: 7...8, zRange: 5...7, glowCyan)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    // MARK: Sky Island Sculpted Landmarks

    private static func buildSkyCampDock() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 20, sizeY: 16, sizeZ: 18)
        g.fillBox(xRange: 2...17, yRange: 2...13, zRange: 0...1, marbleLight)
        g.fillBox(xRange: 2...17, yRange: 2...13, zRange: 1...1) { x, y, _ in
            (x == 2 || x == 17 || y == 2 || y == 13) ? gold : marbleLight
        }
        g.fillBox(xRange: 5...6, yRange: 6...9, zRange: 2...12, marbleLight)
        g.fillBox(xRange: 13...14, yRange: 6...9, zRange: 2...12, marbleLight)
        g.fillBox(xRange: 4...15, yRange: 6...9, zRange: 12...14, gold)
        g.fillBox(xRange: 9...10, yRange: 7...8, zRange: 5...9, glowCyan)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-10, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildSkyBastion() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 18, sizeZ: 28)
        g.fillBox(xRange: 2...15, yRange: 2...15, zRange: 0...2, marbleMid)
        g.fillBox(xRange: 3...14, yRange: 3...14, zRange: 3...16) { x, y, z in
            let edge = x == 3 || x == 14 || y == 3 || y == 14
            guard edge else { return nil }
            if y == 3 && x >= 7 && x <= 10 && z <= 7 { return goldDark }
            if z == 11 && (x == 8 || x == 9) && (y == 3 || y == 14) { return glowCyan }
            return (z % 4 == 0) ? gold : marbleLight
        }
        for step in 0...5 {
            let lo = 2 + step
            let hi = 15 - step
            for y in lo...hi {
                for x in lo...hi {
                    if x == lo || x == hi || y == lo || y == hi || step == 5 {
                        g.set(x, y, 17 + step, step == 0 ? gold : roofBlueLight)
                    }
                }
            }
        }
        g.fillBox(xRange: 8...9, yRange: 8...9, zRange: 23...26, glowCyan)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildSkyBossSanctum() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 24, sizeY: 22, sizeZ: 28)
        g.fillBox(xRange: 1...22, yRange: 1...20, zRange: 0...2, marbleLight)
        g.fillBox(xRange: 2...21, yRange: 2...19, zRange: 3...3, gold)
        for (px, py) in [(4, 5), (19, 5), (4, 16), (19, 16)] {
            g.fillBox(xRange: px...(px + 1), yRange: py...(py + 1), zRange: 4...18, marbleLight)
            g.fillBox(xRange: px...(px + 1), yRange: py...(py + 1), zRange: 16...18, gold)
        }
        g.fillSphere(cx: 12, cy: 11, cz: 19, rx: 9.0, ry: 7.5, rz: 6.2) { _, _, z, _ in
            guard z >= 18 else { return nil }
            return z == 18 ? gold : roofBlueLight
        }
        g.fillBox(xRange: 10...13, yRange: 9...12, zRange: 5...15, glowCyan)
        g.set(11, 10, 26, gold); g.set(12, 11, 26, glowCyanBright)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-12, -11, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildSkyGazebo() -> VoxelMeshData {
        buildShrineLandmark()
    }

    private static func buildSkyWaystone() -> VoxelMeshData {
        buildSkyCrystalCluster()
    }

    private static func buildSkyRewardCache() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 14, sizeZ: 16)
        g.fillBox(xRange: 2...13, yRange: 2...11, zRange: 0...1, marbleLight)
        g.fillBox(xRange: 3...12, yRange: 3...10, zRange: 2...8) { x, y, z in
            let edge = x == 3 || x == 12 || y == 3 || y == 10
            guard edge else { return nil }
            return (z == 2 || z == 8) ? gold : marbleMid
        }
        g.fillBox(xRange: 6...9, yRange: 5...8, zRange: 3...6, glowWarm)
        g.fillSphere(cx: 8, cy: 7, cz: 9, rx: 5.8, ry: 4.6, rz: 3.6) { _, _, z, _ in
            guard z >= 9 else { return nil }
            return z == 9 ? gold : VoxelCell(hex: 0x8EF8FF, material: .emissive)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -7, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }
}
