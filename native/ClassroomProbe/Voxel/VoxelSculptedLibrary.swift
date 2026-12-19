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

    /// Generic constructor shared by Classic Meadow, 7 Classroom Mini-Games & Trial Tower.
    static func fromGeneric(
        archetype: VoxelHeroArchetype,
        sideIndex: Int,
        hairColor: String? = nil,
        star: Int = 2
    ) -> VoxelHeroStyle {
        let bodies: [UInt32] = [0x3A6EC4, 0xD45042, 0x7A4EC7, 0x2F9E66, 0xE08B32, 0x3CA0B8]
        let capes: [UInt32] = [0x1F4382, 0x8F2B22, 0x4A2B85, 0x1B633F, 0x995617, 0x1E657A]
        let hairs: [UInt32] = [0x59361F, 0xE8C87A, 0x302930, 0xA64B2A, 0xD6DFEB, 0x6E4826]
        let idx = abs(sideIndex) % bodies.count
        let bodyHex = bodies[idx]
        let capeHex = capes[idx]
        var hairHex = hairs[idx]
        if let hc = hairColor?.lowercased() {
            if hc.contains("silver") || hc.contains("white") { hairHex = 0xDCE3EB }
            else if hc.contains("gold") || hc.contains("blond") || hc.contains("amber") { hairHex = 0xECC86A }
            else if hc.contains("black") || hc.contains("dark") { hairHex = 0x2A252C }
            else if hc.contains("red") || hc.contains("auburn") { hairHex = 0xB8462A }
            else if hc.contains("blue") { hairHex = 0x447EC7 }
            else if hc.contains("chestnut") || hc.contains("brown") { hairHex = 0x6B4024 }
        }
        let accentHex: UInt32 = star >= 4 ? 0xFFD95A : (archetype == .mage ? 0x7DF4FF : 0xF5C542)
        let weaponHex: UInt32 = archetype == .mage ? 0x62E6FF : (archetype == .ranger ? 0xB57941 : (archetype == .paladin ? 0xFFF2B2 : 0xDCE9F5))
        let shieldHex: UInt32? = (archetype == .knight) ? bodyHex : (archetype == .paladin ? 0xF2EFE6 : nil)
        return VoxelHeroStyle(
            archetype: archetype, bodyHex: bodyHex, capeHex: capeHex,
            hairHex: hairHex, skinHex: 0xFCD6B5, accentHex: accentHex,
            weaponHex: weaponHex, shieldHex: shieldHex, star: max(1, star)
        )
    }
}

// MARK: - 2× Micro-Voxel Tree & Biome Flora Kinds

enum VoxelTreeKind: CaseIterable {
    case ancientOak
    case oak
    case birch
    case willow
    case autumnOak
    case autumnMaple
    case blossom
    case alpinePine
    case cypress
    case skyGold
    case skySakura
}

enum VoxelFloraKind: CaseIterable {
    case floweringShrub
    case autumnShrub
    case berryBush
    case fernCluster
    case cattailReeds
    case wildflowerBed
    case mossyLogMushroom
    case lilyPadLotus
    case riverBoulders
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

    // MARK: 3. 2× Sculpted Trees (11 Biome Species) & Rich Undergrowth Flora (9 Species)

    private static func fHash(_ x: Int, _ y: Int, _ z: Int) -> Float {
        var h = UInt32(bitPattern: Int32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ z &* 2147483647))
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0xFFFF) / 65535.0
    }

    static func buildTree(kind: VoxelTreeKind) -> VoxelMeshData {
        switch kind {
        case .ancientOak: return buildAncientOak()
        case .birch: return buildBirch()
        case .willow: return buildWillow()
        case .cypress: return buildCypress()
        case .alpinePine: return buildAlpinePine()
        default: return buildBroadleafTree(kind: kind)
        }
    }

    private static func buildAncientOak() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 20, sizeY: 20, sizeZ: 24)
        let leaves: [UInt32] = [0x6FA83E, 0x528B32, 0x3A6B24, 0x29501B]
        // Sprawling gnarled roots & thick ancient trunk
        g.fillBox(xRange: 8...11, yRange: 8...11, zRange: 0...10, woodDark)
        g.fillBox(xRange: 7...12, yRange: 9...10, zRange: 0...2, woodDark)
        g.fillBox(xRange: 9...10, yRange: 6...13, zRange: 0...2, woodDark)
        g.fillBox(xRange: 6...6, yRange: 9...10, zRange: 0...0, woodMid)
        g.fillBox(xRange: 13...13, yRange: 9...10, zRange: 0...0, woodMid)
        g.fillBox(xRange: 9...10, yRange: 8...8, zRange: 3...9, woodMid)
        // Mossy collar near roots
        g.set(7, 8, 1, VoxelCell(hex: 0x5C8F34))
        g.set(12, 11, 1, VoxelCell(hex: 0x5C8F34))
        // Broad towering multi-tier canopy
        let lobes: [(Float, Float, Float, Float, Float)] = [
            (10, 10, 15, 7.6, 5.2),
            (5.8, 9.0, 13.0, 4.8, 3.6),
            (14.2, 10.5, 13.5, 4.8, 3.6),
            (10.0, 6.2, 13.5, 4.6, 3.5),
            (10.0, 13.8, 14.0, 4.6, 3.5),
            (10.0, 9.5, 18.5, 5.2, 3.8),
        ]
        for (cx, cy, cz, rx, rz) in lobes {
            g.fillSphere(cx: cx, cy: cy, cz: cz, rx: rx, ry: rx, rz: rz) { x, y, z, d in
                if d > 0.87 && fHash(x, y, z) > 0.56 { return nil }
                let ci = z >= 18 ? 0 : (z >= 15 ? (fHash(x, y, z) > 0.45 ? 0 : 1) : (z >= 12 ? (fHash(x, y, z) > 0.45 ? 1 : 2) : 3))
                return VoxelCell(hex: leaves[ci], material: .foliage)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-10, -10, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildBirch() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 14, sizeZ: 24)
        let bark = VoxelCell(hex: 0xE6E0D3)
        let barkDark = VoxelCell(hex: 0x56524B)
        let leaves: [UInt32] = [0xBCE058, 0x97C441, 0x76A12E, 0x5C8024]
        for z in 0...13 {
            let speck = (z == 2 || z == 5 || z == 8 || z == 11)
            g.fillBox(xRange: 6...7, yRange: 6...7, zRange: z...z, speck ? barkDark : bark)
        }
        let lobes: [(Float, Float, Float, Float, Float)] = [
            (7.0, 7.0, 16.5, 4.8, 4.4),
            (5.0, 6.5, 14.2, 3.0, 2.8),
            (9.2, 7.5, 15.0, 3.0, 2.8),
            (7.0, 7.0, 19.6, 3.2, 2.6),
        ]
        for (cx, cy, cz, rx, rz) in lobes {
            g.fillSphere(cx: cx, cy: cy, cz: cz, rx: rx, ry: rx, rz: rz) { x, y, z, d in
                if d > 0.86 && fHash(x, y, z) > 0.50 { return nil }
                let ci = z >= 18 ? 0 : (z >= 15 ? 1 : (fHash(x, y, z) > 0.45 ? 2 : 3))
                return VoxelCell(hex: leaves[ci], material: .foliage)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -7, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildWillow() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 18, sizeZ: 22)
        let frondColors: [UInt32] = [0x8EC462, 0x6EA850, 0x528840]
        // Slightly curved lakeside trunk
        g.fillBox(xRange: 7...9, yRange: 8...10, zRange: 0...4, woodDark)
        g.fillBox(xRange: 8...10, yRange: 8...10, zRange: 5...10, woodMid)
        g.fillBox(xRange: 8...10, yRange: 7...9, zRange: 10...13, woodDark)
        // Broad weeping dome crown
        g.fillSphere(cx: 9, cy: 9, cz: 15.5, rx: 6.8, ry: 6.6, rz: 4.5) { x, y, z, d in
            if z < 13 || (d > 0.90 && fHash(x, y, z) > 0.6) { return nil }
            let ci = z >= 17 ? 0 : (fHash(x, y, z) > 0.45 ? 1 : 2)
            return VoxelCell(hex: frondColors[ci], material: .foliage)
        }
        // Gracefully draping weeping willow curtains hanging down around perimeter!
        for angIdx in 0..<20 {
            let ang = Float(angIdx) / 20.0 * Float.pi * 2.0
            let rad = Float(5.2 + fHash(angIdx, 3, 7) * 1.4)
            let fx = Int((9.0 + cos(ang) * rad).rounded())
            let fy = Int((9.0 + sin(ang) * rad).rounded())
            let drop = 5 + Int(fHash(angIdx, 11, 2) * 5.0)
            for dz in 0..<drop {
                let z = 14 - dz
                if z >= 3 {
                    let c = frondColors[min(2, dz / 3)]
                    g.set(fx, fy, z, VoxelCell(hex: c, material: .foliage))
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildCypress() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 26)
        let cols: [UInt32] = [0x3D755C, 0x2C5B47, 0x1E4234]
        g.fillBox(xRange: 4...5, yRange: 4...5, zRange: 0...4, woodDark)
        for z in 4...24 {
            let t = Float(z - 4) / 20.0
            let r: Float = t < 0.25 ? (2.2 + t * 2.8) : max(0.6, 2.9 * (1.0 - (t - 0.25) / 0.80))
            g.fillCylinder(cx: 5.0, cy: 5.0, z0: z, z1: z, radius: r) { x, y, zz, d in
                if d > 0.82 && fHash(x, y, zz) > 0.65 { return nil }
                let ci = t > 0.7 ? 0 : (fHash(x, y, zz) > 0.5 ? 1 : 2)
                return VoxelCell(hex: cols[ci], material: .foliage)
            }
        }
        g.set(4, 4, 25, VoxelCell(hex: cols[0], material: .foliage))
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildAlpinePine() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 14, sizeZ: 26)
        let cols: [UInt32] = [0x4E8D63, 0x35694B, 0x234A36, 0x183426]
        g.fillBox(xRange: 6...7, yRange: 6...7, zRange: 0...5, woodDark)
        let tiers: [(Float, Float, Int, Int)] = [(6.0, 3.2, 4, 5), (5.2, 2.4, 8, 5), (4.2, 1.4, 12, 5), (3.0, 0.5, 16, 5), (1.8, 0.2, 20, 4)]
        for (idx, sp) in tiers.enumerated() {
            g.fillCone(cx: 7.0, cy: 7.0, zBase: sp.2, height: sp.3, baseRadius: sp.0, topRadius: sp.1) { x, y, z, t in
                if t < 0.25 && fHash(x, y, z) > 0.70 { return nil }
                let ci = min(3, max(0, (t > 0.65 ? 0 : 1) + (idx < 2 ? 1 : 0)))
                return VoxelCell(hex: cols[ci], material: .foliage)
            }
        }
        g.set(6, 6, 24, VoxelCell(hex: cols[0], material: .foliage))
        g.set(7, 7, 25, VoxelCell(hex: cols[0], material: .foliage))
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -7, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildBroadleafTree(kind: VoxelTreeKind) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 22)
        let leaves: [UInt32]
        let trunkCol: VoxelCell
        switch kind {
        case .autumnOak:
            leaves = [0xF5B63B, 0xDF8624, 0xB8591C, 0x8F3F14]
            trunkCol = woodMid
        case .autumnMaple:
            leaves = [0xFF7B33, 0xE64B24, 0xBD2B1E, 0x8C1E17]
            trunkCol = woodDark
        case .blossom:
            leaves = [0xFFD6E5, 0xF7A8C6, 0xE47DA6, 0xC95A88]
            trunkCol = VoxelCell(hex: 0x52372F)
        case .skyGold:
            leaves = [0xFFE36B, 0xF5B836, 0xD6911C, 0xB07010]
            trunkCol = VoxelCell(hex: 0x9C784E)
        case .skySakura:
            leaves = [0xFFE0EC, 0xF7B2CD, 0xE88BB0, 0xCC648F]
            trunkCol = VoxelCell(hex: 0x6E514A)
        default:
            leaves = [0x78BE4A, 0x5EA33A, 0x457E2B, 0x356421]
            trunkCol = woodMid
        }

        g.fillBox(xRange: 6...9, yRange: 6...9, zRange: 0...1, trunkCol.shaded(factor: 0.85))
        g.fillBox(xRange: 7...8, yRange: 5...10, zRange: 0...0, trunkCol.shaded(factor: 0.80))
        g.fillBox(xRange: 5...10, yRange: 7...8, zRange: 0...0, trunkCol.shaded(factor: 0.80))
        g.fillBox(xRange: 7...8, yRange: 7...8, zRange: 1...8, trunkCol)
        g.set(7, 6, 4, trunkCol.shaded(factor: 1.15))

        let lobes: [(Float, Float, Float, Float, Float)] = [
            (8.0, 8.0, 13.0, 5.8, 4.6),
            (5.2, 7.2, 11.2, 4.0, 3.4),
            (10.8, 7.8, 11.6, 4.0, 3.4),
            (8.0, 10.6, 12.2, 3.8, 3.2),
            (8.0, 6.2, 15.2, 3.8, 3.0),
        ]
        for (cx, cy, cz, rx, rz) in lobes {
            g.fillSphere(cx: cx, cy: cy, cz: cz, rx: rx, ry: rx, rz: rz) { x, y, z, d in
                if d > 0.88 && fHash(x, y, z) > 0.58 { return nil }
                let ci = z >= 15 ? 0 : (z >= 12 ? (fHash(x, y, z) > 0.45 ? 0 : 1) : (z >= 10 ? (fHash(x, y, z) > 0.45 ? 1 : 2) : 3))
                return VoxelCell(hex: leaves[ci], material: .foliage)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildFlora(kind: VoxelFloraKind) -> VoxelMeshData {
        switch kind {
        case .floweringShrub:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 8)
            g.fillSphere(cx: 5, cy: 5, cz: 3, rx: 4.3, ry: 4.0, rz: 3.2) { x, y, z, d in
                if z < 0 || (d > 0.88 && fHash(x, y, z) > 0.6) { return nil }
                let n = fHash(x + 3, y, z + 5)
                if d > 0.72 && n > 0.74 {
                    return VoxelCell(hex: n > 0.89 ? 0xFFA6C9 : (n > 0.81 ? 0x99CEFF : 0xFFF5FA), material: .foliage)
                }
                return VoxelCell(hex: z >= 4 ? 0x62A642 : 0x427A2C, material: .foliage)
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .autumnShrub:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 8)
            g.fillSphere(cx: 5, cy: 5, cz: 3, rx: 4.2, ry: 3.9, rz: 3.0) { x, y, z, d in
                if z < 0 || (d > 0.86 && fHash(x, y, z) > 0.58) { return nil }
                let n = fHash(x, y + 7, z)
                return VoxelCell(hex: z >= 4 ? (n > 0.5 ? 0xF29F2E : 0xD96126) : 0x963B1B, material: .foliage)
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .berryBush:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 8)
            g.fillSphere(cx: 5, cy: 5, cz: 3, rx: 4.0, ry: 3.8, rz: 3.0) { x, y, z, d in
                if z < 0 || (d > 0.88 && fHash(x, y, z) > 0.6) { return nil }
                if d > 0.74 && fHash(x + 19, y, z) > 0.80 {
                    return VoxelCell(hex: 0xE8354C, material: .foliage)
                }
                return VoxelCell(hex: z >= 4 ? 0x4C8F38 : 0x316626, material: .foliage)
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .fernCluster:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 6)
            let cols: [UInt32] = [0x74BD48, 0x4F9133, 0x356B24]
            for i in 0..<6 {
                let ang = Float(i) / 6.0 * Float.pi * 2.0
                for step in 0...3 {
                    let r = Float(step) * 1.15
                    let x = max(0, min(9, Int((5.0 + cos(ang) * r).rounded())))
                    let y = max(0, min(9, Int((5.0 + sin(ang) * r).rounded())))
                    let z = step <= 2 ? step + 1 : 2
                    g.set(x, y, z, VoxelCell(hex: cols[min(2, step / 2)], material: .foliage))
                }
            }
            g.set(5, 5, 1, VoxelCell(hex: cols[2], material: .foliage))
            return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .cattailReeds:
            var g = VoxelGrid(sizeX: 8, sizeY: 8, sizeZ: 13)
            let stalk = VoxelCell(hex: 0x629642, material: .foliage)
            let reed = VoxelCell(hex: 0x6E3E22)
            let positions: [(Int, Int, Int)] = [(2, 3, 10), (5, 4, 12), (4, 2, 9), (3, 5, 11), (6, 2, 8)]
            for (rx, ry, h) in positions {
                g.fillBox(xRange: rx...rx, yRange: ry...ry, zRange: 0...h, stalk)
                if h >= 10 {
                    g.fillBox(xRange: rx...rx, yRange: ry...ry, zRange: (h - 2)...(h - 1), reed)
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-4, -4, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .wildflowerBed:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 5)
            let grass = VoxelCell(hex: 0x5B9C38, material: .foliage)
            let blooms: [UInt32] = [0xFFE05C, 0xFF84A8, 0x89C6FF, 0xFFFFFF, 0xCFA6FF]
            let spots: [(Int, Int, Int)] = [(2, 2, 2), (4, 6, 3), (7, 3, 2), (6, 7, 3), (3, 4, 1), (8, 5, 2), (5, 2, 2)]
            for (i, sp) in spots.enumerated() {
                g.fillBox(xRange: sp.0...sp.0, yRange: sp.1...sp.1, zRange: 0...max(0, sp.2 - 1), grass)
                g.set(sp.0, sp.1, sp.2, VoxelCell(hex: blooms[i % blooms.count], material: .foliage))
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .mossyLogMushroom:
            var g = VoxelGrid(sizeX: 12, sizeY: 8, sizeZ: 7)
            g.fillBox(xRange: 1...10, yRange: 3...5, zRange: 0...2, woodDark)
            g.fillBox(xRange: 2...9, yRange: 3...5, zRange: 2...2, woodMid)
            g.fillBox(xRange: 3...6, yRange: 3...5, zRange: 3...3, VoxelCell(hex: 0x5EA33A))
            // Red-spotted toadstools
            g.set(8, 2, 0, VoxelCell(hex: 0xF2EBD9)); g.set(8, 2, 1, VoxelCell(hex: 0xE53935))
            g.set(5, 4, 4, VoxelCell(hex: 0xF2EBD9)); g.fillBox(xRange: 4...6, yRange: 3...5, zRange: 5...5, VoxelCell(hex: 0xE53935))
            g.set(5, 4, 6, VoxelCell(hex: 0xFFFFFF))
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -4, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .lilyPadLotus:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 3)
            let pad = VoxelCell(hex: 0x42994A)
            let padLight = VoxelCell(hex: 0x5BB85E)
            g.fillCylinder(cx: 3.5, cy: 4.0, z0: 0, z1: 0, radius: 2.8) { x, y, _, _ in (x == 3 && y == 1) ? nil : pad }
            g.fillCylinder(cx: 7.0, cy: 6.5, z0: 0, z1: 0, radius: 2.1) { _, _, _, _ in padLight }
            // Pink lotus blossom
            g.fillBox(xRange: 3...4, yRange: 3...4, zRange: 1...1, VoxelCell(hex: 0xFFA6C9))
            g.set(3, 3, 2, VoxelCell(hex: 0xFFE3F0))
            return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .riverBoulders:
            return buildRockCluster()
        }
    }

    // MARK: 3b. Sculpted 3D Bridges, Alpine Massif, Waterfall Gorge & Sky Island Undersides

    static func buildWoodArchBridge() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 20, sizeY: 12, sizeZ: 10)
        for x in 0...19 {
            let t = (Float(x) - 9.5) / 9.5
            let archZ = Int((max(0, 1.0 - t * t) * 3.2).rounded())
            for y in 1...10 {
                let isEdge = (y == 1 || y == 10)
                if isEdge {
                    g.set(x, y, archZ + 1, woodDark)
                    if x % 4 == 0 || x == 19 {
                        g.fillBox(xRange: x...x, yRange: y...y, zRange: (archZ + 1)...(archZ + 4), woodDark)
                        g.set(x, y, archZ + 5, woodLight)
                    } else {
                        g.set(x, y, archZ + 3, woodMid)
                    }
                } else {
                    g.set(x, y, archZ, (x % 2 == 0) ? woodLight : woodMid)
                    if x == 0 || x == 19 { g.set(x, y, max(0, archZ - 1), stoneDark) }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-10, -6, 0), voxelScale: 1.0)
    }

    static func buildSkyMarbleBridge() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 20, sizeY: 12, sizeZ: 10)
        for x in 0...19 {
            let t = (Float(x) - 9.5) / 9.5
            let archZ = Int((max(0, 1.0 - t * t) * 2.2).rounded())
            for y in 1...10 {
                let isEdge = (y == 1 || y == 10)
                if isEdge {
                    g.set(x, y, archZ, gold)
                    if x == 0 || x == 19 {
                        // Solid stone abutment pillars seat cleanly into floating island rims
                        g.fillBox(xRange: x...x, yRange: y...y, zRange: 0...(archZ + 4), marbleMid)
                        g.set(x, y, archZ + 5, glowCyan)
                    } else if x % 5 == 0 {
                        g.fillBox(xRange: x...x, yRange: y...y, zRange: (archZ + 1)...(archZ + 4), marbleLight)
                        g.set(x, y, archZ + 5, glowCyan)
                    } else {
                        g.set(x, y, archZ + 2, marbleMid)
                    }
                } else {
                    g.set(x, y, archZ, (x % 3 == 0) ? marbleMid : marbleLight)
                    if x == 0 || x == 19 {
                        g.set(x, y, max(0, archZ - 1), marbleMid)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-10, -6, 0), voxelScale: 1.0)
    }

    static func buildMountainPeak() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 26, sizeY: 22, sizeZ: 28)
        g.fillCone(cx: 13, cy: 11, zBase: 0, height: 26, baseRadius: 12.0, topRadius: 1.6) { x, y, z, t in
            let jitter = (fHash(x, y, z) - 0.5) * 1.4
            let ht = t + jitter * 0.08
            if ht > 0.78 { return VoxelCell(hex: 0xEFF5FA) } // sunlit snow ridge tip
            if ht > 0.62 { return VoxelCell(hex: 0x99A4AE) }
            if ht > 0.25 { return (x + z) % 3 == 0 ? stoneMid : stoneDark }
            return (y < 10 && fHash(x, y, z) > 0.45) ? VoxelCell(hex: 0x4A7E3B) : stoneDark
        }
        g.fillCone(cx: 6.5, cy: 13, zBase: 0, height: 15, baseRadius: 6.0, topRadius: 1.0) { x, y, z, t in
            t > 0.78 ? VoxelCell(hex: 0xDCE5EE) : (fHash(x, y, z) > 0.4 ? stoneMid : stoneDark)
        }
        g.fillCone(cx: 19.5, cy: 12, zBase: 0, height: 18, baseRadius: 6.8, topRadius: 1.2) { x, y, z, t in
            t > 0.75 ? VoxelCell(hex: 0xE6EEF5) : (fHash(x, y, z) > 0.4 ? stoneDark : stoneMid)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-13, -11, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildWaterfallGorge() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
        let wfCyan = VoxelCell(hex: 0x62DFF2, material: .emissive)
        let wfFoam = VoxelCell(hex: 0xE8FCFF, material: .emissive)
        // Left & right craggy wet granite gorge shoulders
        g.fillCone(cx: 5.5, cy: 10, zBase: 0, height: 22, baseRadius: 6.5, topRadius: 2.0) { x, y, z, t in
            t > 0.75 ? VoxelCell(hex: 0x528A42) : ((x + z) % 2 == 0 ? stoneDark : stoneMid)
        }
        g.fillCone(cx: 16.5, cy: 10, zBase: 0, height: 22, baseRadius: 6.5, topRadius: 2.0) { x, y, z, t in
            t > 0.75 ? VoxelCell(hex: 0x528A42) : ((x + z) % 2 == 0 ? stoneMid : stoneDark)
        }
        // Central gorge back wall
        g.fillBox(xRange: 8...13, yRange: 10...15, zRange: 0...17, stoneDark)
        // Cascading glowing cyan & white waterfall chute pouring down!
        for z in 0...18 {
            for x in 9...12 {
                let foam = (z <= 3 || z >= 16 || ((x + z) % 3 == 0))
                g.set(x, 8, z, foam ? wfFoam : wfCyan)
                g.set(x, 9, z, wfCyan)
            }
        }
        // Foaming plunge pool cushion at base
        g.fillCylinder(cx: 11, cy: 6, z0: 0, z1: 1, radius: 4.5) { _, _, z, d in
            (z == 1 && d < 0.72) ? wfFoam : wfCyan
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildFloatingIslandBase() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 24, sizeY: 24, sizeZ: 16)
        let lime = VoxelCell(hex: 0xC8BEA7)
        let limeDark = VoxelCell(hex: 0x998C75)
        for z in 0...15 {
            let t = Float(z) / 15.0
            let r = 1.6 + pow(t, 0.72) * 10.2
            g.fillCylinder(cx: 12, cy: 12, z0: z, z1: z, radius: r) { x, y, zz, d in
                if d > 0.85 && fHash(x, y, zz) > 0.55 { return nil }
                return (zz >= 13) ? VoxelCell(hex: 0xB8B09D) : ((x + y + zz) % 2 == 0 ? lime : limeDark)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-12, -12, -16), voxelScale: 1.0)
    }

    static func buildSkyWaterfallRibbon() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 6, sizeY: 4, sizeZ: 20)
        let wf = VoxelCell(hex: 0x7DEAFF, alpha: 205, material: .translucent)
        let foam = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        for z in 0...19 {
            for x in 1...4 {
                g.set(x, 2, z, (z <= 2 || z >= 18) ? foam : wf)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-3, -2, -20), voxelScale: 1.0)
    }

    /// Razor-sharp beveled 3D voxel retaining plinth supporting elevated plateaus cleanly into sloping hillsides.
    static func buildPlateauRetainingPlinth(isSky: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 28, sizeY: 28, sizeZ: 10)
        let moss = VoxelCell(hex: 0x4C8038)
        let mossDark = VoxelCell(hex: 0x3A642B)
        let capMain = isSky ? marbleLight : stoneLight
        let capAlt = isSky ? gold : stoneMid
        let wallLight = isSky ? marbleLight : stoneMid
        let wallDark = isSky ? marbleMid : stoneDark
        let trim = isSky ? gold : VoxelCell(hex: 0x676258)

        let cx = 13.5, cy = 13.5
        for z in 0...9 {
            // Subtle stepped outward corbel rim at the top (z = 8...9)
            let radius: Float = z >= 9 ? 13.2 : (z >= 8 ? 12.8 : 12.4)
            for y in 0...27 {
                for x in 0...27 {
                    let dx = abs(Float(x) - Float(cx))
                    let dy = abs(Float(y) - Float(cy))
                    // Chamfered octagon silhouette reads crisp & architectural from any angle
                    let oct = max(max(dx, dy), (dx + dy) * 0.72)
                    if oct > radius { continue }
                    // Hollow interior below z == 8 keeps triangle count tiny
                    if z < 8 && oct < radius - 2.2 { continue }
                    let onEdge = oct > radius - 1.3
                    if z == 9 {
                        if onEdge {
                            let corner = (dx > 8.5 && dy > 8.5)
                            g.set(x, y, z, corner ? capAlt : capMain)
                        } else {
                            g.set(x, y, z, isSky ? marbleMid : ((x + y) % 3 == 0 ? stoneMid : stoneLight))
                        }
                    } else if z == 8 {
                        let mossBit = !isSky && fHash(x, y, z) > 0.72
                        g.set(x, y, z, mossBit ? moss : (onEdge ? trim : wallLight))
                    } else {
                        // Pilaster ribs around corners and cardinals give rich architectural relief
                        let isRib = (dx > 8.5 && dy > 8.5) || (min(dx, dy) < 1.2 && oct > radius - 1.4)
                        if isRib {
                            g.set(x, y, z, z % 3 == 0 ? trim : wallLight)
                        } else if !isSky && z >= 6 && fHash(x, y, z) > 0.78 {
                            g.set(x, y, z, mossDark)
                        } else {
                            g.set(x, y, z, ((x + y + z) % 3 == 0 || z <= 1) ? wallDark : wallLight)
                        }
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-14, -14, -9), voxelScale: 1.0)
    }

    /// Stepped layered voxel cliff bluff with a lush mossy cap for valley ridges & gorge shoulders.
    static func buildVoxelCliffBluff(isSky: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 22, sizeY: 16, sizeZ: 16)
        let grassTop = isSky ? VoxelCell(hex: 0x73B84F) : VoxelCell(hex: 0x528C3C)
        let grassEdge = isSky ? VoxelCell(hex: 0xA8BE54) : VoxelCell(hex: 0x417430)
        let rockA = isSky ? VoxelCell(hex: 0xDFD9C8) : stoneMid
        let rockB = isSky ? VoxelCell(hex: 0xBFB7A2) : stoneDark
        let rockC = isSky ? VoxelCell(hex: 0xEEEBE2) : stoneLight

        for z in 0...15 {
            let t = Float(z) / 15.0
            let stepT = floor(t * 4.0) / 4.0
            let rx = 10.2 - stepT * 2.2
            let ry = 7.0 - stepT * 1.4
            for y in 0...15 {
                for x in 0...21 {
                    let dx = (Float(x) - 10.5) / max(1.0, rx)
                    let dy = (Float(y) - 7.5) / max(1.0, ry)
                    let wobble = (fHash(x / 2, y / 2, z / 3) - 0.5) * 0.16
                    if dx * dx + dy * dy > 1.0 + wobble { continue }
                    if z >= 14 {
                        g.set(x, y, z, (dx * dx + dy * dy > 0.72) ? grassEdge : grassTop)
                    } else if z == 13 && fHash(x, y, z) > 0.45 {
                        g.set(x, y, z, grassEdge)
                    } else {
                        let strata = (z / 3 + (x + y) / 7) % 3
                        g.set(x, y, z, strata == 0 ? rockA : (strata == 1 ? rockB : rockC))
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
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

    // MARK: - 5. Ambient 3D Voxel Wildlife (Butterflies, Birds, Bunnies, Sheep, Ducks & Fireflies)

    static func buildAmbientButterfly(hex: UInt32) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 7, sizeY: 5, sizeZ: 4)
        let wing = VoxelCell(hex: hex, material: .foliage)
        let wingTip = VoxelCell(hex: 0xFFFDF5, material: .foliage)
        let body = VoxelCell(hex: 0x2B2420)
        // Thorax
        g.fillBox(xRange: 3...3, yRange: 1...3, zRange: 1...1, body)
        // Outstretched swept wings
        g.fillBox(xRange: 0...2, yRange: 1...3, zRange: 2...2, wing)
        g.fillBox(xRange: 4...6, yRange: 1...3, zRange: 2...2, wing)
        g.set(0, 3, 3, wingTip); g.set(1, 3, 3, wing)
        g.set(6, 3, 3, wingTip); g.set(5, 3, 3, wing)
        g.set(1, 0, 2, wing); g.set(5, 0, 2, wing)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-3.5, -2.5, -1.5), voxelScale: 1.0)
    }

    static func buildAmbientBird(isSky: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 11, sizeY: 9, sizeZ: 5)
        let body = isSky ? VoxelCell(hex: 0xF5F8FC) : VoxelCell(hex: 0x5A7498)
        let belly = isSky ? VoxelCell(hex: 0xDCE6F2) : VoxelCell(hex: 0xEAE0CF)
        let wingTip = isSky ? VoxelCell(hex: 0x7689A0) : VoxelCell(hex: 0x364963)
        let beak = VoxelCell(hex: 0xF2A93B)
        // Body facing +Y
        g.fillBox(xRange: 4...6, yRange: 2...6, zRange: 1...2, body)
        g.fillBox(xRange: 5...5, yRange: 3...5, zRange: 0...0, belly)
        // Head + beak
        g.fillBox(xRange: 5...5, yRange: 7...7, zRange: 2...3, body)
        g.set(5, 8, 2, beak)
        // Tail feathers
        g.fillBox(xRange: 4...6, yRange: 0...1, zRange: 1...1, wingTip)
        // Swept wings
        g.fillBox(xRange: 1...3, yRange: 3...5, zRange: 2...2, body)
        g.set(0, 3, 3, wingTip); g.set(0, 4, 3, wingTip); g.set(1, 2, 2, wingTip)
        g.fillBox(xRange: 7...9, yRange: 3...5, zRange: 2...2, body)
        g.set(10, 3, 3, wingTip); g.set(10, 4, 3, wingTip); g.set(9, 2, 2, wingTip)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5.5, -4.5, -1.5), voxelScale: 1.0)
    }

    static func buildAmbientBunny() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 7, sizeY: 9, sizeZ: 9)
        let fur = VoxelCell(hex: 0xF6F0E4)
        let furShade = VoxelCell(hex: 0xDFD5C3)
        let earPink = VoxelCell(hex: 0xF0A8B4)
        let eye = VoxelCell(hex: 0x262022)
        // Fluffy plump body facing +Y
        g.fillBox(xRange: 1...5, yRange: 1...5, zRange: 1...3, fur)
        g.fillBox(xRange: 2...4, yRange: 1...5, zRange: 0...0, furShade)
        // Cotton tail
        g.fillBox(xRange: 2...4, yRange: 0...0, zRange: 2...3, VoxelCell(hex: 0xFFFFFF))
        // Head
        g.fillBox(xRange: 2...4, yRange: 5...7, zRange: 2...5, fur)
        g.set(2, 7, 4, eye); g.set(4, 7, 4, eye)
        g.set(3, 8, 3, earPink) // tiny nose
        // Tall upright ears
        g.fillBox(xRange: 2...2, yRange: 5...6, zRange: 6...8, fur)
        g.fillBox(xRange: 4...4, yRange: 5...6, zRange: 6...8, fur)
        g.set(2, 6, 7, earPink); g.set(4, 6, 7, earPink)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-3.5, -4.5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildAmbientSheep() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 9, sizeY: 12, sizeZ: 9)
        let wool = VoxelCell(hex: 0xF7F3E9)
        let woolShade = VoxelCell(hex: 0xDDD6C6)
        let dark = VoxelCell(hex: 0x453C38)
        let snout = VoxelCell(hex: 0x625650)
        // Four sturdy dark legs
        for (lx, ly) in [(2, 2), (6, 2), (2, 7), (6, 7)] {
            g.fillBox(xRange: lx...lx, yRange: ly...ly, zRange: 0...2, dark)
        }
        // Fluffy wool torso
        g.fillSphere(cx: 4.5, cy: 4.8, cz: 4.8, rx: 3.6, ry: 4.0, rz: 2.8) { x, y, z, _ in
            (z <= 3 || (x + y + z) % 5 == 0) ? woolShade : wool
        }
        // Cute dark head facing +Y
        g.fillBox(xRange: 3...5, yRange: 8...10, zRange: 4...6, dark)
        g.fillBox(xRange: 3...5, yRange: 11...11, zRange: 4...5, snout)
        g.set(3, 10, 6, VoxelCell(hex: 0xFFFFFF)); g.set(5, 10, 6, VoxelCell(hex: 0xFFFFFF))
        g.set(2, 9, 6, dark); g.set(6, 9, 6, dark)
        // Tuft of wool on forehead
        g.fillBox(xRange: 3...5, yRange: 8...9, zRange: 7...7, wool)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-4.5, -5.5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildAmbientDuck() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 7, sizeY: 10, sizeZ: 8)
        let body = VoxelCell(hex: 0x8F7252)
        let wing = VoxelCell(hex: 0xC8B496)
        let head = VoxelCell(hex: 0x267B48) // classic mallard emerald head
        let beak = VoxelCell(hex: 0xF5A623)
        let ring = VoxelCell(hex: 0xF4F2EC)
        // Floating body facing +Y
        g.fillBox(xRange: 1...5, yRange: 1...6, zRange: 0...2, body)
        g.fillBox(xRange: 1...1, yRange: 2...5, zRange: 1...2, wing)
        g.fillBox(xRange: 5...5, yRange: 2...5, zRange: 1...2, wing)
        // Upturned tail
        g.fillBox(xRange: 2...4, yRange: 0...1, zRange: 2...3, wing)
        // White collar + emerald head + orange bill
        g.fillBox(xRange: 2...4, yRange: 5...7, zRange: 3...3, ring)
        g.fillBox(xRange: 2...4, yRange: 5...7, zRange: 4...6, head)
        g.fillBox(xRange: 2...4, yRange: 8...9, zRange: 4...4, beak)
        g.set(2, 7, 5, VoxelCell(hex: 0x1A1A1A)); g.set(4, 7, 5, VoxelCell(hex: 0x1A1A1A))
        return VoxelMesher.mesh(g, originOffset: SIMD3(-3.5, -4.5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildAmbientFirefly(hex: UInt32) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 3, sizeY: 3, sizeZ: 3)
        g.set(1, 1, 1, VoxelCell(hex: hex, material: .emissive))
        return VoxelMesher.mesh(g, originOffset: SIMD3(-1.5, -1.5, -1.5), voxelScale: 1.0)
    }

    // MARK: - 6. Combat Bosses, Monsters (All 22 Species Dedicated Sculpts!), Spherical Shields & Arena Props

    struct VoxelCreatureProfile {
        let animMode: Float
        let animSpeed: Float
        let animMoveOrWing: Float
        let frontIsPosY: Bool
        let isLargeMesh: Bool
        let heightVoxels: Float

        /// Scale adjustment when a large boss-chassis mesh spawns as a minion/mob, or a mob-chassis mesh spawns as a boss.
        func scaleMultiplier(forIsBoss isBoss: Bool) -> Float {
            if isLargeMesh && !isBoss { return 0.64 }
            if !isLargeMesh && isBoss { return 1.48 }
            return 1.0
        }
    }

    static func creatureProfile(for species: String, isBoss: Bool = false) -> VoxelCreatureProfile {
        switch species {
        // Large Boss-chassis species (22×18×24 unless noted)
        case "thornTreant":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.3, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        case "crystalGolem":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        case "mushroomKing":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.4, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        case "caveTroll":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        case "goblinWarlord":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.7, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        case "eclipseBehemoth":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.1, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        case "ruinDragon":
            return VoxelCreatureProfile(animMode: 10, animSpeed: 3.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        case "frostPhoenix":
            return VoxelCreatureProfile(animMode: 10, animSpeed: 3.6, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
        // Mob/Minion-chassis species (12..16)
        case "frostAlphaWolf":
            return VoxelCreatureProfile(animMode: 4, animSpeed: 9.8, animMoveOrWing: 0.7, frontIsPosY: true, isLargeMesh: false, heightVoxels: 13)
        case "wolf":
            return VoxelCreatureProfile(animMode: 4, animSpeed: 10.5, animMoveOrWing: 0.7, frontIsPosY: true, isLargeMesh: false, heightVoxels: 11)
        case "emberLizard":
            return VoxelCreatureProfile(animMode: 4, animSpeed: 10.2, animMoveOrWing: 0.7, frontIsPosY: true, isLargeMesh: false, heightVoxels: 11)
        case "stingWasp":
            return VoxelCreatureProfile(animMode: 1, animSpeed: 16.0, animMoveOrWing: 2.6, frontIsPosY: false, isLargeMesh: false, heightVoxels: 12)
        case "shadowOwl":
            return VoxelCreatureProfile(animMode: 1, animSpeed: 9.5, animMoveOrWing: 2.9, frontIsPosY: false, isLargeMesh: false, heightVoxels: 13)
        case "acornBandit":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 10.5, animMoveOrWing: 0.6, frontIsPosY: false, isLargeMesh: false, heightVoxels: 14)
        case "goblinArcher":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 9.5, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 14)
        case "goblinShaman":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 8.6, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 15)
        case "stoneGuardian":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 7.8, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 15)
        case "runeKnight":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 8.8, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 16)
        case "bubbleCrab":
            return VoxelCreatureProfile(animMode: 7, animSpeed: 4.8, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 11)
        case "brambleSprite":
            return VoxelCreatureProfile(animMode: 7, animSpeed: 5.0, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 14)
        case "hopShroom":
            return VoxelCreatureProfile(animMode: 7, animSpeed: 5.6, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 12)
        case "slime":
            return VoxelCreatureProfile(animMode: 7, animSpeed: 5.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 10)
        default:
            let low = species.lowercased()
            if low.contains("wolf") || low.contains("hound") || low.contains("boar") || low.contains("lizard") {
                return VoxelCreatureProfile(animMode: 4, animSpeed: 10.5, animMoveOrWing: 0.7, frontIsPosY: true, isLargeMesh: false, heightVoxels: 11)
            }
            if low.contains("dragon") || low.contains("phoenix") || low.contains("drake") {
                return VoxelCreatureProfile(animMode: 10, animSpeed: 3.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
            }
            if isBoss {
                return VoxelCreatureProfile(animMode: 3, animSpeed: 2.3, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 24)
            }
            return VoxelCreatureProfile(animMode: 7, animSpeed: 5.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 11)
        }
    }

    static func buildSculptedBoss(species: String) -> VoxelMeshData {
        buildSculptedCreature(species: species, isBoss: true)
    }

    static func buildSculptedMonster(species: String) -> VoxelMeshData {
        buildSculptedCreature(species: species, isBoss: false)
    }

    static func buildSculptedCreature(species: String, isBoss: Bool) -> VoxelMeshData {
        switch species {
        // ===== 1. 捣蛋史莱姆 (slime) =====
        case "slime":
            return buildSculptedSlime(hex: 0x3FD0F5)

        // ===== 2. 蹦跳菇灵 (hopShroom) =====
        case "hopShroom":
            var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 12)
            let stem = VoxelCell(hex: 0xF2E7CE)
            let stemShade = VoxelCell(hex: 0xD4C5A3)
            let cap = VoxelCell(hex: 0xD64236)
            let capDark = VoxelCell(hex: 0xA82822)
            let spot = VoxelCell(hex: 0xFFF8E8)
            g.fillBox(xRange: 4...7, yRange: 4...7, zRange: 0...5) { _, y, z in (z == 0 || y >= 7) ? stemShade : stem }
            g.set(4, 3, 4, VoxelCell(hex: 0x241F22)); g.set(7, 3, 4, VoxelCell(hex: 0x241F22))
            g.set(4, 3, 3, VoxelCell(hex: 0xFF9EB0)); g.set(7, 3, 3, VoxelCell(hex: 0xFF9EB0))
            g.fillSphere(cx: 6, cy: 6, cz: 6.5, rx: 5.2, ry: 5.2, rz: 4.1) { x, y, z, _ in
                guard z >= 6 else { return nil }
                if z == 6 { return capDark }
                return (fHash(x, y, z) > 0.78 && z >= 8) ? spot : cap
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 3. 橡果盗贼鼠 (acornBandit) =====
        case "acornBandit":
            var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 14)
            let fur = VoxelCell(hex: 0x9E6B47)
            let furDark = VoxelCell(hex: 0x6E452B)
            let belly = VoxelCell(hex: 0xDFBE9B)
            let pink = VoxelCell(hex: 0xEFA4B0)
            let mask = VoxelCell(hex: 0x2D262B)
            let tunic = VoxelCell(hex: 0x523B2D)
            let acornCap = VoxelCell(hex: 0x664024)
            let acornRim = VoxelCell(hex: 0x4E3019)
            let steel = VoxelCell(hex: 0xDDE6F0)
            let eye = VoxelCell(hex: 0xFFD94A, material: .emissive)
            // Feet & leather boots
            g.fillBox(xRange: 3...4, yRange: 4...6, zRange: 0...2, furDark)
            g.fillBox(xRange: 7...8, yRange: 4...6, zRange: 0...2, furDark)
            // Body & thief tunic
            g.fillBox(xRange: 3...8, yRange: 4...7, zRange: 3...7, tunic)
            g.fillBox(xRange: 5...6, yRange: 3...3, zRange: 3...6, belly)
            g.fillBox(xRange: 4...7, yRange: 3...3, zRange: 4...4, goldDark)
            // Arms
            g.fillBox(xRange: 1...2, yRange: 4...6, zRange: 4...7, fur)
            g.fillBox(xRange: 9...10, yRange: 4...6, zRange: 4...7, fur)
            // Gleaming bandit dagger in right paw
            g.fillBox(xRange: 10...10, yRange: 2...3, zRange: 5...10, steel)
            g.set(10, 3, 4, goldDark)
            // Mouse head with eye mask & little snout facing -Y
            g.fillBox(xRange: 3...8, yRange: 4...8, zRange: 8...11, fur)
            g.fillBox(xRange: 3...8, yRange: 3...3, zRange: 9...10, mask)
            g.set(4, 3, 9, eye); g.set(7, 3, 9, eye)
            g.fillBox(xRange: 5...6, yRange: 2...2, zRange: 8...8, pink)
            // Round pink-lined mouse ears poking out of acorn cap
            g.fillBox(xRange: 1...2, yRange: 5...6, zRange: 10...12, fur)
            g.set(2, 4, 11, pink)
            g.fillBox(xRange: 9...10, yRange: 5...6, zRange: 10...12, fur)
            g.set(9, 4, 11, pink)
            // Textured Acorn-cap helmet with stem!
            g.fillBox(xRange: 2...9, yRange: 3...9, zRange: 11...11, acornRim)
            g.fillBox(xRange: 3...8, yRange: 4...8, zRange: 12...12, acornCap)
            g.fillBox(xRange: 5...6, yRange: 6...7, zRange: 13...13, acornRim)
            // Curved fluffy squirrel/mouse tail at +Y
            g.fillBox(xRange: 5...6, yRange: 8...10, zRange: 3...5, furDark)
            g.fillBox(xRange: 5...6, yRange: 10...11, zRange: 5...9, fur)
            g.fillBox(xRange: 5...6, yRange: 9...10, zRange: 9...10, belly)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 4. 溪畔泡泡蟹 (bubbleCrab) =====
        case "bubbleCrab":
            var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 11)
            let shell = VoxelCell(hex: 0xEB6547)
            let shellDark = VoxelCell(hex: 0xBD3E2A)
            let teal = VoxelCell(hex: 0x3FA5BF)
            let cream = VoxelCell(hex: 0xF7DFC4)
            let bubble = VoxelCell(hex: 0x7FE4FF, alpha: 190, material: .translucent)
            let glint = VoxelCell(hex: 0xFFFFFF, material: .emissive)
            // 6 splayed crab legs
            for ly in [4, 6, 8] {
                g.fillBox(xRange: 0...2, yRange: ly...ly, zRange: 0...2, shellDark)
                g.set(0, ly, 0, teal)
                g.fillBox(xRange: 11...13, yRange: ly...ly, zRange: 0...2, shellDark)
                g.set(13, ly, 0, teal)
            }
            // Wide domed carapace
            g.fillSphere(cx: 6.5, cy: 6.0, cz: 3.5, rx: 4.8, ry: 3.6, rz: 2.6) { x, y, z, _ in
                if z < 2 { return cream }
                return (x + y + z) % 4 == 0 ? shellDark : ((x >= 5 && x <= 8 && z >= 5) ? teal : shell)
            }
            // Twin chunky forward pincer claws (-Y)
            g.fillBox(xRange: 1...3, yRange: 1...3, zRange: 2...5, shell)
            g.fillBox(xRange: 2...3, yRange: 0...0, zRange: 3...5, shellDark)
            g.set(1, 1, 5, cream)
            g.fillBox(xRange: 10...12, yRange: 1...3, zRange: 2...5, shell)
            g.fillBox(xRange: 10...11, yRange: 0...0, zRange: 3...5, shellDark)
            g.set(12, 1, 5, cream)
            // Upright eye stalks
            g.fillBox(xRange: 4...4, yRange: 3...3, zRange: 6...7, shellDark)
            g.set(4, 2, 7, VoxelCell(hex: 0x1A1820)); g.set(4, 3, 7, cream)
            g.fillBox(xRange: 9...9, yRange: 3...3, zRange: 6...7, shellDark)
            g.set(9, 2, 7, VoxelCell(hex: 0x1A1820)); g.set(9, 3, 7, cream)
            // Floating translucent soap bubbles hovering above shell!
            g.fillBox(xRange: 6...7, yRange: 5...6, zRange: 8...9, bubble)
            g.set(6, 5, 9, glint)
            g.fillBox(xRange: 10...11, yRange: 6...7, zRange: 9...10, bubble)
            g.set(10, 6, 10, glint)
            g.set(3, 7, 8, bubble)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 5. 森林狼 (wolf) =====
        case "wolf":
            var g = VoxelGrid(sizeX: 12, sizeY: 14, sizeZ: 11)
            let fur = VoxelCell(hex: 0x6A727E)
            let furDark = VoxelCell(hex: 0x434954)
            let belly = VoxelCell(hex: 0xD2D8DF)
            let eye = VoxelCell(hex: 0xFFD24D, material: .emissive)
            for (lx, ly) in [(3, 2), (8, 2), (3, 9), (8, 9)] {
                g.fillBox(xRange: lx...(lx + 1), yRange: ly...(ly + 1), zRange: 0...3, fur)
            }
            g.fillBox(xRange: 3...8, yRange: 2...10, zRange: 3...7) { x, _, z in
                (z == 7 && (x == 5 || x == 6)) ? furDark : fur
            }
            g.fillBox(xRange: 4...7, yRange: 3...9, zRange: 3...3, belly)
            // Head facing +Y
            g.fillBox(xRange: 4...7, yRange: 9...12, zRange: 6...9, fur)
            g.fillBox(xRange: 5...6, yRange: 13...13, zRange: 6...7, VoxelCell(hex: 0x262428))
            g.set(5, 12, 6, belly); g.set(6, 12, 6, belly)
            g.set(4, 12, 8, eye); g.set(7, 12, 8, eye)
            // Pointed wolf ears
            g.fillBox(xRange: 3...4, yRange: 10...10, zRange: 10...10, furDark)
            g.fillBox(xRange: 7...8, yRange: 10...10, zRange: 10...10, furDark)
            // Bushy tail at -Y
            g.fillBox(xRange: 5...6, yRange: 0...1, zRange: 5...8, furDark)
            g.set(5, 0, 8, belly)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -7, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 6. 哥布林弓手 (goblinArcher) =====
        case "goblinArcher":
            var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 14)
            let skin = VoxelCell(hex: 0x5EA844)
            let skinDark = VoxelCell(hex: 0x417A2F)
            let cloak = VoxelCell(hex: 0x5E4430)
            let hood = VoxelCell(hex: 0x356134)
            let eye = VoxelCell(hex: 0xFFD94A, material: .emissive)
            g.fillBox(xRange: 3...4, yRange: 5...7, zRange: 0...2, cloak)
            g.fillBox(xRange: 7...8, yRange: 5...7, zRange: 0...2, cloak)
            g.fillBox(xRange: 3...8, yRange: 4...7, zRange: 3...7, cloak)
            g.fillBox(xRange: 4...7, yRange: 3...3, zRange: 5...5, goldDark)
            // Quiver + arrow fletchings on back (+Y)
            g.fillBox(xRange: 4...6, yRange: 8...9, zRange: 5...10, woodDark)
            g.set(4, 9, 11, VoxelCell(hex: 0xEDE8DA)); g.set(6, 9, 11, VoxelCell(hex: 0xD44237))
            // Goblin head + pointed ears sticking sideways!
            g.fillBox(xRange: 3...8, yRange: 4...8, zRange: 8...11, skin)
            g.fillBox(xRange: 1...2, yRange: 5...6, zRange: 9...10, skinDark)
            g.fillBox(xRange: 9...10, yRange: 5...6, zRange: 9...10, skinDark)
            g.fillBox(xRange: 2...9, yRange: 4...9, zRange: 11...13, hood)
            g.set(4, 3, 9, eye); g.set(7, 3, 9, eye)
            // Curved wooden bow & nocked arrow on right side
            g.fillBox(xRange: 10...10, yRange: 2...3, zRange: 3...11, woodLight)
            g.set(9, 2, 11, woodLight); g.set(9, 2, 3, woodLight)
            g.fillBox(xRange: 9...9, yRange: 3...3, zRange: 4...10, VoxelCell(hex: 0xEFECE4))
            g.fillBox(xRange: 10...11, yRange: 0...2, zRange: 7...7, VoxelCell(hex: 0xDFE6EE))
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 7. 毒刺大黄蜂 (stingWasp) =====
        case "stingWasp":
            var g = VoxelGrid(sizeX: 16, sizeY: 12, sizeZ: 12)
            let yellow = VoxelCell(hex: 0xF5BE28)
            let black = VoxelCell(hex: 0x241E22)
            let wing = VoxelCell(hex: 0xD8F2FF, alpha: 185, material: .translucent)
            let eye = VoxelCell(hex: 0xFF3E3E, material: .emissive)
            let venom = VoxelCell(hex: 0x7CFF48, material: .emissive)
            // Striped thorax & abdomen
            g.fillSphere(cx: 8, cy: 5.5, cz: 6, rx: 3.0, ry: 3.2, rz: 3.0) { _, y, z, _ in
                (y + z) % 2 == 0 ? black : yellow
            }
            // Tail abdomen + sharp glowing toxic stinger at +Y
            g.fillBox(xRange: 7...8, yRange: 8...10, zRange: 4...6) { _, y, _ in y % 2 == 0 ? black : yellow }
            g.fillBox(xRange: 7...8, yRange: 11...11, zRange: 3...4, venom)
            // Translucent buzzing wings (abs(x) > 2.6 from center 8)
            g.fillBox(xRange: 0...4, yRange: 3...7, zRange: 7...9, wing)
            g.fillBox(xRange: 11...15, yRange: 3...7, zRange: 7...9, wing)
            // Crimson compound eyes + antennae
            g.set(6, 2, 7, eye); g.set(9, 2, 7, eye)
            g.fillBox(xRange: 6...6, yRange: 1...2, zRange: 9...10, black)
            g.fillBox(xRange: 9...9, yRange: 1...2, zRange: 9...10, black)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -5, -2), voxelScale: 1.0)

        // ===== 8. 荆棘藤蔓妖 (brambleSprite) =====
        case "brambleSprite":
            var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 14)
            let vineDark = VoxelCell(hex: 0x26562D, material: .foliage)
            let vineMid = VoxelCell(hex: 0x458A3C, material: .foliage)
            let bark = VoxelCell(hex: 0x5E3E26)
            let lime = VoxelCell(hex: 0x8BFF4A, material: .emissive)
            let rose = VoxelCell(hex: 0xEB425D, material: .emissive)
            // Twisted root feet
            g.fillBox(xRange: 4...5, yRange: 5...7, zRange: 0...2, bark)
            g.fillBox(xRange: 8...9, yRange: 5...7, zRange: 0...2, bark)
            // Leafy core body wrapped in dark bramble coils
            g.fillSphere(cx: 6.5, cy: 6.0, cz: 6.0, rx: 3.8, ry: 3.4, rz: 4.0) { x, y, z, _ in
                if (x + z) % 3 == 0 { return bark }
                return fHash(x, y, z) > 0.5 ? vineMid : vineDark
            }
            // Vine tendril arms reaching outward
            g.fillBox(xRange: 0...2, yRange: 4...6, zRange: 5...8, vineMid)
            g.set(0, 3, 8, lime)
            g.fillBox(xRange: 11...13, yRange: 4...6, zRange: 5...8, vineMid)
            g.set(13, 3, 8, lime)
            // Glowing lime eyes (-Y)
            g.set(5, 2, 7, lime); g.set(8, 2, 7, lime)
            // Jagged thorn crown + glowing crimson rosebud on top!
            for tx in [4, 6, 8, 10] {
                g.fillBox(xRange: tx...tx, yRange: 5...7, zRange: 10...12, vineDark)
            }
            g.fillBox(xRange: 6...7, yRange: 5...6, zRange: 12...13, rose)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 9. 哥布林萨满 (goblinShaman) =====
        case "goblinShaman":
            var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 15)
            let skin = VoxelCell(hex: 0x56A142)
            let robe = VoxelCell(hex: 0x4E2C73)
            let robeTrim = VoxelCell(hex: 0x8F4DD4)
            let bone = VoxelCell(hex: 0xEDE5CF)
            let teal = VoxelCell(hex: 0x58F2E8, material: .emissive)
            let orb = VoxelCell(hex: 0xD26BFF, material: .emissive)
            // Shaman robe
            g.fillBox(xRange: 3...8, yRange: 4...8, zRange: 0...7) { _, _, z in z == 0 ? robeTrim : robe }
            g.fillBox(xRange: 5...6, yRange: 3...3, zRange: 1...6, robeTrim)
            // Goblin face + sideways green ears
            g.fillBox(xRange: 3...8, yRange: 4...8, zRange: 8...11, skin)
            g.fillBox(xRange: 1...2, yRange: 5...6, zRange: 9...10, skin)
            g.fillBox(xRange: 9...10, yRange: 5...6, zRange: 9...10, skin)
            g.set(4, 3, 9, teal); g.set(7, 3, 9, teal)
            // Bone skull / feather tribal headdress!
            g.fillBox(xRange: 3...8, yRange: 3...8, zRange: 11...12, bone)
            g.fillBox(xRange: 4...4, yRange: 7...8, zRange: 13...14, robeTrim)
            g.fillBox(xRange: 7...7, yRange: 7...8, zRange: 13...14, VoxelCell(hex: 0xF05248))
            // Tall crooked shaman totem staff with glowing violet orb!
            g.fillBox(xRange: 10...10, yRange: 3...4, zRange: 1...11, woodDark)
            g.fillBox(xRange: 9...11, yRange: 2...4, zRange: 12...14, orb)
            g.set(10, 2, 13, VoxelCell(hex: 0xFFFFFF, material: .emissive))
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 10. 灰烬火蜥蜴 (emberLizard) =====
        case "emberLizard":
            var g = VoxelGrid(sizeX: 12, sizeY: 16, sizeZ: 11)
            let scaleDark = VoxelCell(hex: 0x3D2528)
            let scaleRed = VoxelCell(hex: 0xA83226)
            let belly = VoxelCell(hex: 0xE68A39)
            let magma = VoxelCell(hex: 0xFF6B1A, material: .emissive)
            let flame = VoxelCell(hex: 0xFFE14D, material: .emissive)
            // 4 clawed legs
            for (lx, ly) in [(2, 4), (8, 4), (2, 10), (8, 10)] {
                g.fillBox(xRange: lx...(lx + 1), yRange: ly...(ly + 1), zRange: 0...3, scaleDark)
            }
            // Low volcanic lizard body
            g.fillBox(xRange: 3...8, yRange: 4...11, zRange: 2...6) { _, _, z in z >= 5 ? scaleRed : scaleDark }
            g.fillBox(xRange: 4...7, yRange: 5...10, zRange: 2...2, belly)
            // Glowing molten dorsal spine spikes!
            for sy in [5, 7, 9, 11] {
                g.fillBox(xRange: 5...6, yRange: sy...sy, zRange: 7...8, sy % 4 == 1 ? flame : magma)
            }
            // Lizard head facing +Y with fiery eyes
            g.fillBox(xRange: 4...7, yRange: 11...15, zRange: 3...6, scaleRed)
            g.fillBox(xRange: 5...6, yRange: 14...15, zRange: 3...4, scaleDark)
            g.set(4, 13, 6, flame); g.set(7, 13, 6, flame)
            // Curling tail with blazing flame tip at -Y
            g.fillBox(xRange: 5...6, yRange: 1...3, zRange: 3...5, scaleDark)
            g.fillBox(xRange: 4...7, yRange: 0...1, zRange: 5...7, magma)
            g.fillBox(xRange: 5...6, yRange: 0...1, zRange: 8...9, flame)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 11. 影翼夜枭 (shadowOwl) =====
        case "shadowOwl":
            var g = VoxelGrid(sizeX: 16, sizeY: 10, sizeZ: 13)
            let plume = VoxelCell(hex: 0x3D315C)
            let chest = VoxelCell(hex: 0x67568C)
            let wingDark = VoxelCell(hex: 0x261D3D)
            let wingTip = VoxelCell(hex: 0x6C82C9)
            let eye = VoxelCell(hex: 0xFFE454, material: .emissive)
            g.fillSphere(cx: 8, cy: 5, cz: 6, rx: 3.3, ry: 3.0, rz: 4.0) { _, y, z, _ in
                (y < 4 && z <= 6) ? chest : plume
            }
            // Wide shadowy wings with indigo-cyan tips
            g.fillBox(xRange: 0...4, yRange: 4...6, zRange: 5...10) { x, _, _ in x <= 1 ? wingTip : wingDark }
            g.fillBox(xRange: 11...15, yRange: 4...6, zRange: 5...10) { x, _, _ in x >= 14 ? wingTip : wingDark }
            // Ear tufts
            g.fillBox(xRange: 5...6, yRange: 4...5, zRange: 10...12, wingDark)
            g.fillBox(xRange: 9...10, yRange: 4...5, zRange: 10...12, wingDark)
            // Piercing golden owl eyes & hooked golden beak
            g.set(6, 2, 7, eye); g.set(9, 2, 7, eye)
            g.fillBox(xRange: 7...8, yRange: 1...2, zRange: 6...6, gold)
            g.set(7, 1, 5, goldDark)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -5, -2), voxelScale: 1.0)

        // ===== 12. 石像守卫 (stoneGuardian) =====
        case "stoneGuardian":
            var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 15)
            let moss = VoxelCell(hex: 0x4E8E43, material: .foliage)
            g.fillBox(xRange: 3...5, yRange: 4...8, zRange: 0...3, stoneDark)
            g.fillBox(xRange: 8...10, yRange: 4...8, zRange: 0...3, stoneDark)
            g.fillBox(xRange: 2...11, yRange: 3...9, zRange: 4...10) { x, y, z in
                (z == 10 && fHash(x, y, z) > 0.72) ? moss : stoneMid
            }
            g.fillBox(xRange: 5...8, yRange: 2...3, zRange: 6...8, glowCyan)
            g.fillBox(xRange: 0...2, yRange: 4...8, zRange: 4...11, stoneDark)
            g.fillBox(xRange: 11...13, yRange: 4...8, zRange: 4...11, stoneDark)
            g.fillBox(xRange: 4...9, yRange: 4...8, zRange: 11...14, stoneLight)
            g.set(5, 3, 12, glowCyanBright); g.set(8, 3, 12, glowCyanBright)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 13. 符文铠甲兵 (runeKnight) =====
        case "runeKnight":
            var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 16)
            let plate = VoxelCell(hex: 0x4A566B)
            let plateDark = VoxelCell(hex: 0x2F3747)
            let trim = VoxelCell(hex: 0x99B2CC)
            let rune = VoxelCell(hex: 0x5CEEFF, material: .emissive)
            // Armored greaves
            g.fillBox(xRange: 4...5, yRange: 4...7, zRange: 0...3, plateDark)
            g.fillBox(xRange: 8...9, yRange: 4...7, zRange: 0...3, plateDark)
            // Cuirass with glowing cyan rune lines
            g.fillBox(xRange: 3...10, yRange: 4...8, zRange: 4...10, plate)
            g.fillBox(xRange: 6...7, yRange: 3...3, zRange: 5...9, rune)
            g.set(4, 3, 8, rune); g.set(9, 3, 8, rune)
            // Crested knight great-helm + glowing visor slit
            g.fillBox(xRange: 4...9, yRange: 4...8, zRange: 11...14, plate)
            g.fillBox(xRange: 5...8, yRange: 3...3, zRange: 12...12, rune)
            g.fillBox(xRange: 6...7, yRange: 4...9, zRange: 15...15, trim)
            // Heater shield with rune emblem on left arm
            g.fillBox(xRange: 0...2, yRange: 2...6, zRange: 4...10, plateDark)
            g.set(1, 1, 7, rune); g.set(1, 1, 6, rune); g.set(1, 1, 8, rune)
            // Runic broadsword in right hand
            g.fillBox(xRange: 11...12, yRange: 4...6, zRange: 6...10, plate)
            g.fillBox(xRange: 12...12, yRange: 2...3, zRange: 6...15, trim)
            g.set(12, 1, 10, rune); g.set(12, 1, 12, rune); g.set(12, 1, 14, rune)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 14. 晶核魔像 (crystalGolem) =====
        case "crystalGolem":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let basalt = VoxelCell(hex: 0x3A3F54)
            let basaltDark = VoxelCell(hex: 0x252838)
            let amethyst = VoxelCell(hex: 0x9C5CFF)
            let crystal = VoxelCell(hex: 0x5CEEFF, material: .emissive)
            let iceLight = VoxelCell(hex: 0xC8F7FF)
            // Heavy stone legs
            g.fillBox(xRange: 5...8, yRange: 6...11, zRange: 0...5, basaltDark)
            g.fillBox(xRange: 13...16, yRange: 6...11, zRange: 0...5, basaltDark)
            // Basalt torso + giant glowing cyan chest core
            g.fillBox(xRange: 4...17, yRange: 5...12, zRange: 6...16) { x, y, z in
                (x + y + z) % 4 == 0 ? basaltDark : basalt
            }
            g.fillBox(xRange: 9...12, yRange: 4...4, zRange: 9...13, crystal)
            g.fillBox(xRange: 10...11, yRange: 3...3, zRange: 10...12, iceLight)
            // Massive crystal-studded fists
            g.fillBox(xRange: 0...3, yRange: 5...11, zRange: 5...15, basalt)
            g.fillBox(xRange: 18...21, yRange: 5...11, zRange: 5...15, basalt)
            // Jagged cyan & violet crystal clusters erupting from shoulders & back!
            g.fillBox(xRange: 1...3, yRange: 7...10, zRange: 16...22, crystal)
            g.fillBox(xRange: 3...5, yRange: 10...13, zRange: 16...20, amethyst)
            g.fillBox(xRange: 18...20, yRange: 7...10, zRange: 16...22, crystal)
            g.fillBox(xRange: 16...18, yRange: 10...13, zRange: 16...20, amethyst)
            g.fillBox(xRange: 9...12, yRange: 12...15, zRange: 14...21, amethyst)
            // Head + crystal crest
            g.fillBox(xRange: 7...14, yRange: 5...11, zRange: 16...20, basalt)
            g.fillBox(xRange: 8...9, yRange: 4...4, zRange: 18...18, crystal)
            g.fillBox(xRange: 12...13, yRange: 4...4, zRange: 18...18, crystal)
            g.fillBox(xRange: 9...12, yRange: 7...9, zRange: 21...23, crystal)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 15. 暗霜狼王 (frostAlphaWolf) =====
        case "frostAlphaWolf":
            var g = VoxelGrid(sizeX: 12, sizeY: 16, sizeZ: 13)
            let fur = VoxelCell(hex: 0x354266)
            let furDark = VoxelCell(hex: 0x212945)
            let frost = VoxelCell(hex: 0xDDF4FF)
            let ice = VoxelCell(hex: 0x62E6FF, material: .emissive)
            // Sturdy alpha legs
            for (lx, ly) in [(2, 3), (8, 3), (2, 10), (8, 10)] {
                g.fillBox(xRange: lx...(lx + 1), yRange: ly...(ly + 1), zRange: 0...3, furDark)
            }
            // Broad dire wolf torso
            g.fillBox(xRange: 2...9, yRange: 3...11, zRange: 3...8, fur)
            g.fillBox(xRange: 4...7, yRange: 4...10, zRange: 3...3, frost)
            // Jagged frosted ice-crystal mane & dorsal spikes!
            g.fillBox(xRange: 1...10, yRange: 8...11, zRange: 6...10, frost)
            for sy in [5, 7, 9] {
                g.fillBox(xRange: 5...6, yRange: sy...sy, zRange: 9...11, sy == 9 ? ice : frost)
            }
            // Wolf king head facing +Y with glowing ice-blue eyes & bared fangs
            g.fillBox(xRange: 3...8, yRange: 11...14, zRange: 6...10, fur)
            g.fillBox(xRange: 4...7, yRange: 15...15, zRange: 6...8, furDark)
            g.set(4, 15, 6, frost); g.set(7, 15, 6, frost) // fangs
            g.set(4, 14, 9, ice); g.set(7, 14, 9, ice)
            g.fillBox(xRange: 3...3, yRange: 12...12, zRange: 11...12, furDark)
            g.fillBox(xRange: 8...8, yRange: 12...12, zRange: 11...12, furDark)
            // Frost-tipped sweeping dire tail at -Y
            g.fillBox(xRange: 5...6, yRange: 0...2, zRange: 5...9, furDark)
            g.fillBox(xRange: 4...7, yRange: 0...1, zRange: 8...10, frost)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 16. 巨冠菇王 (mushroomKing) =====
        case "mushroomKing":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let stalk = VoxelCell(hex: 0xEDE0C4)
            let stalkShade = VoxelCell(hex: 0xC9B491)
            let capRed = VoxelCell(hex: 0xD6382E)
            let capDark = VoxelCell(hex: 0x99201C)
            let spot = VoxelCell(hex: 0xFFF3D4)
            let cape = VoxelCell(hex: 0x7A1E3B)
            let eye = VoxelCell(hex: 0xFFD84A, material: .emissive)
            // Thick stubby fungal legs
            g.fillBox(xRange: 5...8, yRange: 6...11, zRange: 0...4, stalkShade)
            g.fillBox(xRange: 13...16, yRange: 6...11, zRange: 0...4, stalkShade)
            // Stout cream trunk torso + royal burgundy cape on back (+Y)
            g.fillBox(xRange: 5...16, yRange: 5...12, zRange: 4...14) { _, y, _ in y >= 11 ? stalkShade : stalk }
            g.fillBox(xRange: 5...16, yRange: 13...14, zRange: 2...13, cape)
            // Chunky spore-encrusted arms
            g.fillBox(xRange: 1...4, yRange: 6...11, zRange: 5...12, stalkShade)
            g.fillBox(xRange: 17...20, yRange: 6...11, zRange: 5...12, stalkShade)
            g.set(1, 5, 11, capRed); g.set(20, 5, 11, capRed)
            // Grumpy amber eyes & mossy mustache/beard
            g.fillBox(xRange: 7...9, yRange: 4...4, zRange: 11...12, eye)
            g.fillBox(xRange: 12...14, yRange: 4...4, zRange: 11...12, eye)
            g.fillBox(xRange: 7...14, yRange: 4...4, zRange: 8...9, stalkShade)
            // Colossal crimson umbrella mushroom cap with golden-cream spots!
            g.fillSphere(cx: 11, cy: 9, cz: 15, rx: 10.2, ry: 8.2, rz: 6.2) { x, y, z, _ in
                guard z >= 13 else { return nil }
                if z == 13 { return capDark }
                return (fHash(x, y, z) > 0.78 && z >= 16) ? spot : capRed
            }
            // Royal gold crown perched right on top of the mushroom cap!
            g.fillBox(xRange: 8...13, yRange: 7...11, zRange: 21...22, gold)
            g.set(8, 7, 23, gold); g.set(10, 7, 23, glowCyan); g.set(11, 7, 23, glowCyan); g.set(13, 7, 23, gold)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 17. 洞穴巨魔 (caveTroll) =====
        case "caveTroll":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let hide = VoxelCell(hex: 0x5E7A56)
            let hideDark = VoxelCell(hex: 0x3F5439)
            let belly = VoxelCell(hex: 0x8CA179)
            let leather = VoxelCell(hex: 0x5C3B24)
            let moss = VoxelCell(hex: 0x4E8E43, material: .foliage)
            let tusk = VoxelCell(hex: 0xF5EFE0)
            let eye = VoxelCell(hex: 0xFFE145, material: .emissive)
            let iron = VoxelCell(hex: 0x4A525E)
            // Huge thick legs
            g.fillBox(xRange: 5...8, yRange: 6...11, zRange: 0...5, hideDark)
            g.fillBox(xRange: 13...16, yRange: 6...11, zRange: 0...5, hideDark)
            // Tattered leather loincloth & belt
            g.fillBox(xRange: 4...17, yRange: 5...12, zRange: 5...7, leather)
            // Hunched broad olive-green muscular torso + mossy back patches
            g.fillBox(xRange: 4...17, yRange: 5...12, zRange: 8...16) { x, y, z in
                (y >= 11 && fHash(x, y, z) > 0.72) ? moss : hide
            }
            g.fillBox(xRange: 7...14, yRange: 4...4, zRange: 8...13, belly)
            // Massive broad troll forearms
            g.fillBox(xRange: 0...3, yRange: 5...11, zRange: 5...16, hideDark)
            g.fillBox(xRange: 18...21, yRange: 5...11, zRange: 5...16, hideDark)
            // Giant iron-spiked wooden cave club gripped in right hand!
            g.fillBox(xRange: 19...20, yRange: 1...5, zRange: 7...18, woodDark)
            g.fillBox(xRange: 18...21, yRange: 0...4, zRange: 14...20, woodMid)
            g.set(17, 2, 16, iron); g.set(21, 1, 18, iron); g.set(19, 0, 19, iron)
            // Hunched brow, fierce yellow eyes & protruding ivory underbite tusks!
            g.fillBox(xRange: 7...14, yRange: 4...11, zRange: 16...20, hide)
            g.fillBox(xRange: 7...14, yRange: 3...4, zRange: 19...20, hideDark) // heavy brow ridge
            g.fillBox(xRange: 8...9, yRange: 3...3, zRange: 18...18, eye)
            g.fillBox(xRange: 12...13, yRange: 3...3, zRange: 18...18, eye)
            g.fillBox(xRange: 8...13, yRange: 3...3, zRange: 16...16, hideDark)
            g.fillBox(xRange: 8...8, yRange: 2...3, zRange: 16...18, tusk) // left tusk
            g.fillBox(xRange: 13...13, yRange: 2...3, zRange: 16...18, tusk) // right tusk
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 18. 哥布林战酋 (goblinWarlord) =====
        case "goblinWarlord":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let skin = VoxelCell(hex: 0x52993D)
            let armor = VoxelCell(hex: 0x3D434F)
            let crimson = VoxelCell(hex: 0xBF2C2C)
            let eye = VoxelCell(hex: 0xFFD94A, material: .emissive)
            let steel = VoxelCell(hex: 0xD6E0EB)
            let fuse = VoxelCell(hex: 0xFF9428, material: .emissive)
            // Boots & greaves
            g.fillBox(xRange: 5...8, yRange: 6...11, zRange: 0...4, armor)
            g.fillBox(xRange: 13...16, yRange: 6...11, zRange: 0...4, armor)
            // Broad spiked warplate torso & crimson war-sash + cape
            g.fillBox(xRange: 5...16, yRange: 5...12, zRange: 5...15, armor)
            g.fillBox(xRange: 6...15, yRange: 4...4, zRange: 8...12, crimson)
            g.fillBox(xRange: 5...16, yRange: 13...14, zRange: 3...15, crimson)
            // Left arm holding round fuse bomb!
            g.fillBox(xRange: 1...4, yRange: 5...10, zRange: 6...15, skin)
            g.fillSphere(cx: 2.5, cy: 3.5, cz: 7.5, rx: 2.4, ry: 2.4, rz: 2.4) { _, _, _, _ in armor }
            g.set(2, 3, 10, fuse); g.set(3, 3, 11, fuse)
            // Right arm swinging massive notched battle-axe!
            g.fillBox(xRange: 17...20, yRange: 5...10, zRange: 6...15, skin)
            g.fillBox(xRange: 19...19, yRange: 2...4, zRange: 5...21, woodDark)
            g.fillBox(xRange: 16...21, yRange: 1...3, zRange: 15...21, steel)
            // Head, horned iron war-helm & long pointed green goblin ears!
            g.fillBox(xRange: 7...14, yRange: 5...11, zRange: 15...19, skin)
            g.fillBox(xRange: 4...6, yRange: 7...9, zRange: 16...18, skin) // left ear
            g.fillBox(xRange: 15...17, yRange: 7...9, zRange: 16...18, skin) // right ear
            g.fillBox(xRange: 7...14, yRange: 4...11, zRange: 19...21, armor)
            g.fillBox(xRange: 6...7, yRange: 6...8, zRange: 21...23, gold)
            g.fillBox(xRange: 14...15, yRange: 6...8, zRange: 21...23, gold)
            g.fillBox(xRange: 8...9, yRange: 4...4, zRange: 17...17, eye)
            g.fillBox(xRange: 12...13, yRange: 4...4, zRange: 17...17, eye)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 19. 千年古树精 (thornTreant) =====
        case "thornTreant":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let barkDark = VoxelCell(hex: 0x4A321F)
            let barkMid = VoxelCell(hex: 0x6B482B)
            let leafDark = VoxelCell(hex: 0x2F6E32, material: .foliage)
            let leafBright = VoxelCell(hex: 0x58A646, material: .foliage)
            let core = VoxelCell(hex: 0x66FF99, material: .emissive)
            let amber = VoxelCell(hex: 0xFFCE45, material: .emissive)
            g.fillBox(xRange: 4...7, yRange: 6...11, zRange: 0...5, barkDark)
            g.fillBox(xRange: 14...17, yRange: 6...11, zRange: 0...5, barkDark)
            g.fillBox(xRange: 4...17, yRange: 5...12, zRange: 6...16) { x, y, z in
                (x + y + z) % 3 == 0 ? barkDark : barkMid
            }
            g.fillBox(xRange: 9...12, yRange: 4...5, zRange: 10...12, core)
            g.fillBox(xRange: 0...3, yRange: 6...11, zRange: 5...15, barkDark)
            g.fillBox(xRange: 18...21, yRange: 6...11, zRange: 5...15, barkDark)
            g.fillBox(xRange: 7...14, yRange: 4...4, zRange: 14...16, barkDark)
            g.fillBox(xRange: 8...9, yRange: 4...4, zRange: 15...15, amber)
            g.fillBox(xRange: 12...13, yRange: 4...4, zRange: 15...15, amber)
            g.fillSphere(cx: 11, cy: 9, cz: 19, rx: 8.5, ry: 6.5, rz: 4.5) { x, y, z, _ in
                (z >= 20 || fHash(x, y, z) > 0.55) ? leafBright : leafDark
            }
            g.fillBox(xRange: 10...11, yRange: 8...9, zRange: 23...23, gold)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 20. 遗迹魔龙 / 灭世古龙 (ruinDragon) =====
        case "ruinDragon":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let scaleDark = VoxelCell(hex: 0x7A1C1C)
            let scaleBright = VoxelCell(hex: 0xC93628)
            let belly = VoxelCell(hex: 0xE8B448)
            let eye = VoxelCell(hex: 0xFFE466, material: .emissive)
            g.fillBox(xRange: 5...8, yRange: 6...11, zRange: 0...4, scaleDark)
            g.fillBox(xRange: 13...16, yRange: 6...11, zRange: 0...4, scaleDark)
            g.fillBox(xRange: 5...16, yRange: 5...12, zRange: 5...15, scaleBright)
            g.fillBox(xRange: 8...13, yRange: 4...5, zRange: 6...13, belly)
            // Swept dragon wings (abs(x) > 5, y > 1, z > 8 for Mode 10 flap!)
            g.fillBox(xRange: 0...4, yRange: 11...15, zRange: 10...21) { x, _, z in (x + z) % 2 == 0 ? scaleDark : scaleBright }
            g.fillBox(xRange: 17...21, yRange: 11...15, zRange: 10...21) { x, _, z in (x + z) % 2 == 0 ? scaleDark : scaleBright }
            // Head + snout + golden horns
            g.fillBox(xRange: 7...14, yRange: 3...11, zRange: 16...20, scaleBright)
            g.fillBox(xRange: 8...13, yRange: 1...3, zRange: 16...18, scaleDark)
            g.fillBox(xRange: 8...9, yRange: 3...3, zRange: 19...19, eye)
            g.fillBox(xRange: 12...13, yRange: 3...3, zRange: 19...19, eye)
            g.fillBox(xRange: 6...7, yRange: 8...10, zRange: 21...23, gold)
            g.fillBox(xRange: 14...15, yRange: 8...10, zRange: 21...23, gold)
            // Spiked dragon tail at +Y
            g.fillBox(xRange: 9...12, yRange: 13...17, zRange: 3...6, scaleDark)
            g.set(10, 16, 7, gold); g.set(11, 14, 7, gold)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 21. 冰晶霜凰 (frostPhoenix) =====
        case "frostPhoenix":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let pearl = VoxelCell(hex: 0xECF8FF)
            let iceMid = VoxelCell(hex: 0x6EC8F5)
            let iceDeep = VoxelCell(hex: 0x2F79B5)
            let crystal = VoxelCell(hex: 0x7FF8FF, material: .emissive)
            let beak = VoxelCell(hex: 0xFFD96B)
            // Slender golden-ice talons
            g.fillBox(xRange: 7...8, yRange: 7...10, zRange: 0...4, beak)
            g.fillBox(xRange: 13...14, yRange: 7...10, zRange: 0...4, beak)
            // Sleek avian body + glowing cyan chest star
            g.fillSphere(cx: 10.5, cy: 8.5, cz: 10.0, rx: 4.5, ry: 4.2, rz: 5.5) { _, y, z, _ in
                y < 6 ? pearl : (z > 11 ? iceMid : iceDeep)
            }
            g.fillBox(xRange: 9...12, yRange: 4...5, zRange: 10...12, crystal)
            // Massive layered frost-feather wings (abs(x) > 5, y > 0.8, z > 8 for Mode 10 majestic flap!)
            g.fillBox(xRange: 0...5, yRange: 10...14, zRange: 9...20) { x, _, z in
                (z >= 18 || x <= 1) ? crystal : ((x + z) % 2 == 0 ? pearl : iceMid)
            }
            g.fillBox(xRange: 16...21, yRange: 10...14, zRange: 9...20) { x, _, z in
                (z >= 18 || x >= 20) ? crystal : ((x + z) % 2 == 0 ? pearl : iceMid)
            }
            // Proud avian head, sharp golden beak & swept crystalline crest feathers!
            g.fillBox(xRange: 8...13, yRange: 5...10, zRange: 16...20, pearl)
            g.fillBox(xRange: 9...12, yRange: 2...4, zRange: 17...18, beak)
            g.set(10, 1, 17, beak); g.set(11, 1, 17, beak)
            g.set(8, 5, 19, crystal); g.set(13, 5, 19, crystal)
            g.fillBox(xRange: 9...12, yRange: 9...13, zRange: 20...23, crystal)
            // Cascading ice-crystal phoenix tail plumes (+Y)
            g.fillBox(xRange: 8...13, yRange: 13...17, zRange: 4...8) { x, y, _ in
                (x + y) % 2 == 0 ? crystal : iceMid
            }
            g.fillBox(xRange: 9...12, yRange: 15...17, zRange: 2...4, pearl)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        // ===== 22. 蚀星古巨像 / 星蚀巨兽 (eclipseBehemoth) =====
        case "eclipseBehemoth":
            var g = VoxelGrid(sizeX: 22, sizeY: 18, sizeZ: 24)
            let ruby = VoxelCell(hex: 0xE6396B, material: .emissive)
            let eyeMag = VoxelCell(hex: 0xFF3DA6, material: .emissive)
            g.fillBox(xRange: 5...8, yRange: 6...11, zRange: 0...4, obsidian)
            g.fillBox(xRange: 13...16, yRange: 6...11, zRange: 0...4, obsidian)
            g.fillBox(xRange: 4...17, yRange: 5...12, zRange: 5...15) { x, _, z in
                z == 5 ? goldDark : ((x == 4 || x == 17) ? obsidian : violet)
            }
            g.fillBox(xRange: 9...12, yRange: 4...4, zRange: 9...12, glowCyan)
            g.set(10, 4, 10, glowCyanBright); g.set(11, 4, 11, glowCyanBright)
            g.fillBox(xRange: 9...12, yRange: 4...4, zRange: 6...7, gold)
            g.fillBox(xRange: 10...11, yRange: 4...4, zRange: 6...7, ruby)
            g.fillBox(xRange: 0...4, yRange: 5...12, zRange: 13...16, goldDark)
            g.fillBox(xRange: 1...3, yRange: 6...11, zRange: 17...17, gold)
            g.fillBox(xRange: 17...21, yRange: 5...12, zRange: 13...16, goldDark)
            g.fillBox(xRange: 18...20, yRange: 6...11, zRange: 17...17, gold)
            g.fillBox(xRange: 1...3, yRange: 6...11, zRange: 5...12, obsidian)
            g.fillBox(xRange: 18...20, yRange: 6...11, zRange: 5...12, obsidian)
            g.fillBox(xRange: 6...15, yRange: 5...12, zRange: 16...20, obsidian)
            g.fillBox(xRange: 7...14, yRange: 4...4, zRange: 16...20, violet)
            g.fillBox(xRange: 8...9, yRange: 4...4, zRange: 18...18, eyeMag)
            g.fillBox(xRange: 12...13, yRange: 4...4, zRange: 18...18, eyeMag)
            g.fillBox(xRange: 7...14, yRange: 6...10, zRange: 21...21, gold)
            g.set(10, 5, 22, ruby); g.set(11, 5, 22, ruby)
            g.fillBox(xRange: 4...5, yRange: 7...9, zRange: 20...23, gold)
            g.fillBox(xRange: 16...17, yRange: 7...9, zRange: 20...23, gold)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        default:
            // Graceful fallback only for unknown future custom species IDs
            if isBoss {
                return buildSculptedCreature(species: "eclipseBehemoth", isBoss: true)
            }
            let palette: [UInt32] = [0x45C4F2, 0xE86452, 0x67C957, 0xA86CE8, 0xF5B63B]
            let idx = abs(species.unicodeScalars.reduce(0) { $0 + Int($1.value) }) % palette.count
            return buildSculptedSlime(hex: palette[idx])
        }
    }

    static func buildCombatShieldShell() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 33, sizeY: 33, sizeZ: 33)
        let shell = VoxelCell(hex: 0x72ECFF, alpha: 205, material: .translucent)
        let glint = VoxelCell(hex: 0xC8FAFF, alpha: 215, material: .translucent)
        let c: Float = 16.0
        for z in 0...32 {
            for y in 0...32 {
                for x in 0...32 {
                    let dx = Float(x) - c, dy = Float(y) - c, dz = Float(z) - c
                    let d = sqrt(dx * dx + dy * dy + dz * dz)
                    if d >= 14.8 && d <= 15.95 {
                        g.set(x, y, z, fHash(x, y, z) > 0.88 ? glint : shell)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-16.5, -16.5, -16.5), voxelScale: 1.0)
    }

    static func buildCombatShieldRing() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 37, sizeY: 37, sizeZ: 3)
        let runeCyan = VoxelCell(hex: 0x6CF2FF, material: .emissive)
        let runeGold = VoxelCell(hex: 0xFFF2AE, material: .emissive)
        let c: Float = 18.0
        for y in 0...36 {
            for x in 0...36 {
                let dx = Float(x) - c, dy = Float(y) - c
                let d = sqrt(dx * dx + dy * dy)
                if d >= 16.6 && d <= 17.85 {
                    let ang = atan2(dy, dx)
                    let seg = Int(((ang + Float.pi) / (Float.pi * 2.0)) * 24.0)
                    if seg % 3 != 0 {
                        let isNode = seg % 6 == 1
                        g.set(x, y, 1, isNode ? runeGold : runeCyan)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-18.5, -18.5, -1.5), voxelScale: 1.0)
    }

    static func buildCombatDividerPillar(isSky: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 6, sizeY: 6, sizeZ: 14)
        let base = isSky ? marbleMid : stoneDark
        let body = isSky ? marbleLight : stoneMid
        let trim = isSky ? gold : stoneLight
        let rune = isSky ? glowCyan : glowWarm
        g.fillBox(xRange: 0...5, yRange: 0...5, zRange: 0...2, base)
        g.fillBox(xRange: 1...4, yRange: 1...4, zRange: 3...9, body)
        g.fillBox(xRange: 0...5, yRange: 0...5, zRange: 10...11, trim)
        g.fillBox(xRange: 2...3, yRange: 2...3, zRange: 12...13, rune)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-3, -3, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatBrazier() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 8, sizeY: 8, sizeZ: 10)
        g.fillBox(xRange: 1...6, yRange: 1...6, zRange: 0...2, stoneDark)
        g.fillBox(xRange: 2...5, yRange: 2...5, zRange: 3...4, stoneMid)
        g.fillBox(xRange: 1...6, yRange: 1...6, zRange: 5...6, stoneDark)
        g.fillBox(xRange: 2...5, yRange: 2...5, zRange: 6...7, VoxelCell(hex: 0xFF8A2B, material: .emissive))
        g.fillBox(xRange: 3...4, yRange: 3...4, zRange: 8...9, glowWarm)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-4, -4, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatCrate() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 12)
        g.fillBox(xRange: 1...12, yRange: 1...10, zRange: 0...10) { x, y, z in
            let isRim = x == 1 || x == 12 || y == 1 || y == 10 || z == 0 || z == 6 || z == 10
            return isRim ? gold : ((x + z) % 2 == 0 ? woodMid : woodLight)
        }
        g.fillBox(xRange: 6...7, yRange: 0...0, zRange: 5...7, glowWarm)
        g.fillBox(xRange: 2...11, yRange: 2...9, zRange: 11...11, goldDark)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildSelectionHalo() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 1)
        let ring = VoxelCell(hex: 0xFFD94A, material: .emissive)
        let c: Float = 7.5
        for y in 0...15 {
            for x in 0...15 {
                let d = hypot(Float(x) - c, Float(y) - c)
                if d >= 5.8 && d <= 7.4 {
                    g.set(x, y, 0, ring)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -8, 0), voxelScale: 1.0)
    }

    // MARK: - 7. Handcrafted Combat Colosseum Architecture & Camp Props

    static func buildCombatParapetWall(isSky: Bool, finalBoss: Bool = false) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 6, sizeZ: 10)
        let base = finalBoss ? obsidian : (isSky ? marbleMid : stoneDark)
        let body = finalBoss ? violet : (isSky ? marbleLight : stoneMid)
        let cap = finalBoss ? VoxelCell(hex: 0x3D234A) : (isSky ? gold : stoneLight)
        let moss = VoxelCell(hex: 0x4E8E43, material: .foliage)
        let glow = finalBoss ? VoxelCell(hex: 0xFF5A2A, material: .emissive) : (isSky ? glowCyan : glowWarm)

        // Stepped base plinth
        g.fillBox(xRange: 0...15, yRange: 0...5, zRange: 0...1, base)
        // Carved stone/marble main wall body
        g.fillBox(xRange: 0...15, yRange: 1...4, zRange: 2...5) { x, y, z in
            if finalBoss && z == 3 && (x == 5 || x == 10) && (y == 1 || y == 4) { return glow }
            if !isSky && !finalBoss && fHash(x, y, z) > 0.80 && z >= 4 { return moss }
            return (x + z) % 3 == 0 ? base : body
        }
        // Ornamental trim molding
        g.fillBox(xRange: 0...15, yRange: 1...4, zRange: 6...6, cap)
        // Crenellations along top
        for cx in stride(from: 0, through: 13, by: 4) {
            g.fillBox(xRange: cx...(cx + 2), yRange: 1...4, zRange: 7...8, body)
            g.fillBox(xRange: cx...(cx + 2), yRange: 1...4, zRange: 9...9, cap)
        }
        if isSky {
            g.set(7, 1, 5, glow); g.set(8, 1, 5, glow)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -3, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatRuinedArch(isSky: Bool, finalBoss: Bool = false) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 8, sizeZ: 22)
        let base = finalBoss ? obsidian : (isSky ? marbleMid : stoneDark)
        let body = finalBoss ? violet : (isSky ? marbleLight : stoneMid)
        let trim = finalBoss ? VoxelCell(hex: 0xFF5A2A, material: .emissive) : (isSky ? gold : stoneLight)
        let vine = VoxelCell(hex: 0x3D803A, material: .foliage)
        let vineLight = VoxelCell(hex: 0x62AB50, material: .foliage)
        let lantern = finalBoss ? glowMagenta : (isSky ? glowCyan : glowWarm)

        // Heavy plinth footings
        g.fillBox(xRange: 1...5, yRange: 1...6, zRange: 0...2, base)
        g.fillBox(xRange: 12...16, yRange: 1...6, zRange: 0...2, base)
        // Fluted twin columns
        g.fillBox(xRange: 2...4, yRange: 2...5, zRange: 3...13) { x, y, z in
            (z == 7 || z == 12) ? (isSky ? gold : base) : ((x + z) % 2 == 0 ? body : base)
        }
        g.fillBox(xRange: 13...15, yRange: 2...5, zRange: 3...13) { x, y, z in
            (z == 7 || z == 12) ? (isSky ? gold : base) : ((x + z) % 2 == 0 ? body : base)
        }
        // Capitals
        g.fillBox(xRange: 1...5, yRange: 1...6, zRange: 13...14, isSky ? gold : base)
        g.fillBox(xRange: 12...16, yRange: 1...6, zRange: 13...14, isSky ? gold : base)
        // Sculpted arch ring
        for x in 2...15 {
            let dx = Float(x) - 8.5
            let archZ = 13.0 + sqrt(max(0.0, 42.25 - dx * dx)) * 0.92
            let zLo = Int(archZ.rounded())
            let zHi = min(20, zLo + 2)
            for z in zLo...zHi {
                g.fillBox(xRange: x...x, yRange: 2...5, zRange: z...z, (z == zHi && isSky) ? gold : ((x % 2 == 0) ? body : base))
            }
        }
        // Keystone crown & accent
        g.fillBox(xRange: 7...10, yRange: 1...6, zRange: 19...21, finalBoss ? obsidian : (isSky ? gold : trim))
        if finalBoss {
            // Sharp volcanic altar horns + glowing magenta core
            g.fillBox(xRange: 2...3, yRange: 3...4, zRange: 15...20, obsidian)
            g.fillBox(xRange: 14...15, yRange: 3...4, zRange: 15...20, obsidian)
            g.fillBox(xRange: 8...9, yRange: 2...5, zRange: 16...18, trim)
            g.fillBox(xRange: 8...9, yRange: 3...4, zRange: 21...21, lantern)
        } else if isSky {
            // Celestial glowing crystal crest
            g.fillBox(xRange: 8...9, yRange: 3...4, zRange: 20...21, glowCyanBright)
            g.set(8, 2, 17, lantern); g.set(9, 2, 17, lantern)
        } else {
            // Overgrown mossy vines & hanging warm lantern under the arch!
            for (vx, vzTop, len) in [(3, 17, 6), (5, 18, 4), (12, 18, 5), (14, 16, 5)] {
                for i in 0..<len {
                    g.set(vx, 1, vzTop - i, i % 2 == 0 ? vine : vineLight)
                }
            }
            g.fillBox(xRange: 8...9, yRange: 3...4, zRange: 16...17, woodDark)
            g.fillBox(xRange: 8...9, yRange: 3...4, zRange: 14...15, lantern)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9, -4, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatBattleBanner(hex: UInt32, isSky: Bool = false) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 11, sizeY: 3, sizeZ: 20)
        let pole = isSky ? marbleLight : woodDark
        let cloth = VoxelCell(hex: hex)
        let clothShade = cloth.shaded(factor: 0.78)
        let trim = gold
        // Stone footing & vertical spear flagpole centered at x = 1
        g.fillBox(xRange: 0...2, yRange: 0...2, zRange: 0...1, isSky ? marbleMid : stoneDark)
        g.fillBox(xRange: 1...1, yRange: 1...1, zRange: 2...18, pole)
        g.set(1, 1, 19, trim)
        // Crossbar
        g.fillBox(xRange: 1...2, yRange: 1...1, zRange: 16...16, trim)
        // Waving swallowtail pennant cloth extending toward +X (pivot x > 0.4 triggers Mode 9 wave!)
        for x in 2...9 {
            for z in 9...16 {
                let isTailCut = (x >= 8 && (z >= 11 && z <= 14))
                let isOuterEdge = (z == 9 || z == 16 || x == 2)
                if isTailCut { continue }
                if isOuterEdge {
                    g.set(x, 1, z, trim)
                } else if (x == 4 || x == 5) && (z == 12 || z == 13) {
                    g.set(x, 1, z, VoxelCell(hex: 0xFFF3C4))
                } else {
                    g.set(x, 1, z, ((x + z) % 3 == 0) ? clothShade : cloth)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-1.5, -1.5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatWeaponRack() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 6, sizeZ: 11)
        let steel = VoxelCell(hex: 0xD2DEE8)
        // A-frame wooden legs & rails
        g.fillBox(xRange: 1...2, yRange: 1...4, zRange: 0...1, woodDark)
        g.fillBox(xRange: 11...12, yRange: 1...4, zRange: 0...1, woodDark)
        g.fillBox(xRange: 1...2, yRange: 2...3, zRange: 2...9, woodMid)
        g.fillBox(xRange: 11...12, yRange: 2...3, zRange: 2...9, woodMid)
        g.fillBox(xRange: 1...12, yRange: 2...3, zRange: 2...2, woodLight)
        g.fillBox(xRange: 1...12, yRange: 2...3, zRange: 7...7, woodLight)
        // Three resting swords & one painted shield
        for sx in [4, 7, 10] {
            g.fillBox(xRange: sx...sx, yRange: 1...1, zRange: 2...8, steel)
            g.fillBox(xRange: (sx - 1)...(sx + 1), yRange: 1...1, zRange: 8...8, gold)
            g.set(sx, 1, 9, woodDark); g.set(sx, 1, 10, gold)
        }
        g.fillBox(xRange: 2...5, yRange: 4...4, zRange: 1...5, tentRed)
        g.fillBox(xRange: 3...4, yRange: 4...4, zRange: 2...4, gold)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -3, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatCampfire() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 9, sizeY: 9, sizeZ: 9)
        // Riverstone ring
        for (sx, sy) in [(1, 3), (1, 5), (2, 2), (2, 6), (4, 1), (4, 7), (6, 2), (6, 6), (7, 3), (7, 5), (3, 1), (5, 7)] {
            g.fillBox(xRange: sx...sx, yRange: sy...sy, zRange: 0...1, (sx + sy) % 2 == 0 ? stoneDark : stoneMid)
        }
        // Crossed firewood logs
        g.fillBox(xRange: 2...6, yRange: 4...4, zRange: 0...1, woodDark)
        g.fillBox(xRange: 4...4, yRange: 2...6, zRange: 0...1, woodMid)
        // Layered glowing flame
        g.fillBox(xRange: 3...5, yRange: 3...5, zRange: 1...3, glowFire)
        g.fillBox(xRange: 3...5, yRange: 3...5, zRange: 4...4, VoxelCell(hex: 0xFFB83D, material: .emissive))
        g.fillBox(xRange: 4...4, yRange: 4...4, zRange: 2...6, glowFireCore)
        g.set(4, 3, 5, glowFire); g.set(3, 4, 5, glowFire)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-4.5, -4.5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatDividerWallSegment(isSky: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 5, sizeY: 12, sizeZ: 7)
        let base = isSky ? marbleMid : stoneDark
        let body = isSky ? marbleLight : stoneMid
        let trim = isSky ? gold : stoneLight
        let rune = isSky ? glowCyan : VoxelCell(hex: 0xFFCE54, material: .emissive)
        g.fillBox(xRange: 0...4, yRange: 0...11, zRange: 0...1, base)
        g.fillBox(xRange: 1...3, yRange: 0...11, zRange: 2...4) { _, y, z in
            (y + z) % 3 == 0 ? base : body
        }
        g.fillBox(xRange: 0...4, yRange: 0...11, zRange: 5...5, trim)
        // Glowing central energy crystal rail
        g.fillBox(xRange: 2...2, yRange: 1...10, zRange: 6...6, rune)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-2.5, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    // MARK: - 8. Pure-Metal 3D Combat Gadgets, Impact Craters, Open Crate & FX Primitives

    static func buildCombatGadgetBomb() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 11, sizeY: 11, sizeZ: 13)
        let iron = VoxelCell(hex: 0x2F323A)
        let ironHi = VoxelCell(hex: 0x4E5361)
        let fuse = VoxelCell(hex: 0xC9A874)
        g.fillSphere(cx: 5, cy: 5, cz: 4.6, rx: 4.4, ry: 4.4, rz: 4.2) { x, y, z, _ in
            (z >= 7 && x <= 5 && y <= 5) ? ironHi : iron
        }
        // Brass collar + curved fuse + glowing spark tip
        g.fillBox(xRange: 4...6, yRange: 4...6, zRange: 8...9, gold)
        g.set(5, 5, 10, fuse)
        g.set(6, 5, 11, fuse)
        g.fillBox(xRange: 7...8, yRange: 5...5, zRange: 11...12, glowFire)
        g.set(7, 5, 12, glowFireCore)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5.5, -5.5, -5.0), voxelScale: 1.0)
    }

    static func buildCombatGadgetFrostCrystal() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 11, sizeY: 11, sizeZ: 14)
        let iceDark = VoxelCell(hex: 0x3D94D4)
        let iceMid = VoxelCell(hex: 0x7FE4FF, material: .emissive)
        let iceBright = VoxelCell(hex: 0xE6FAFF, material: .emissive)
        g.fillBox(xRange: 4...6, yRange: 4...6, zRange: 2...10, iceMid)
        g.fillBox(xRange: 5...5, yRange: 5...5, zRange: 1...12, iceBright)
        g.set(5, 5, 13, iceBright)
        g.fillBox(xRange: 2...3, yRange: 4...6, zRange: 3...7, iceDark)
        g.set(2, 5, 8, iceMid)
        g.fillBox(xRange: 7...8, yRange: 5...6, zRange: 4...9, iceDark)
        g.set(8, 5, 10, iceMid)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5.5, -5.5, -6.5), voxelScale: 1.0)
    }

    static func buildCombatGadgetGiantPotion() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 13)
        let cork = VoxelCell(hex: 0xA87643)
        let glass = VoxelCell(hex: 0xE8F6FF, alpha: 185, material: .translucent)
        let liquid = VoxelCell(hex: 0xFF5D2A, material: .emissive)
        let liquidHi = VoxelCell(hex: 0xFFD95A, material: .emissive)
        g.fillSphere(cx: 4.5, cy: 4.5, cz: 4.2, rx: 3.9, ry: 3.9, rz: 3.6) { _, _, z, d in
            if z <= 5 && d <= 0.85 { return z == 5 ? liquidHi : liquid }
            return glass
        }
        g.fillBox(xRange: 3...6, yRange: 3...6, zRange: 8...9, glass)
        g.fillBox(xRange: 4...5, yRange: 4...5, zRange: 10...11, cork)
        g.fillBox(xRange: 3...6, yRange: 3...6, zRange: 8...8, gold)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5.0, -5.0, -5.5), voxelScale: 1.0)
    }

    static func buildCombatGadgetTailwindDrum() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 12, sizeY: 10, sizeZ: 10)
        let drumRed = VoxelCell(hex: 0xCC3C2F)
        let skin = VoxelCell(hex: 0xFAF0D7)
        let ribbon = VoxelCell(hex: 0x62F0FF, material: .emissive)
        g.fillCylinder(cx: 5.5, cy: 4.5, z0: 2, z1: 7, radius: 4.2) { _, _, z, d in
            if z == 2 || z == 7 { return d > 0.72 ? gold : skin }
            return (z == 4 || z == 5) ? gold : drumRed
        }
        g.fillBox(xRange: 9...11, yRange: 4...5, zRange: 4...5, ribbon)
        g.set(11, 4, 6, ribbon)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6.0, -5.0, -4.5), voxelScale: 1.0)
    }

    static func buildCombatGadgetCandy() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 13, sizeY: 7, sizeZ: 7)
        let pink = VoxelCell(hex: 0xFF72B6)
        let cream = VoxelCell(hex: 0xFFF4D6)
        let wrap = VoxelCell(hex: 0xFFD94A)
        g.fillSphere(cx: 6, cy: 3, cz: 3, rx: 3.2, ry: 2.6, rz: 2.6) { x, _, _, _ in
            x % 2 == 0 ? pink : cream
        }
        g.fillBox(xRange: 0...2, yRange: 2...4, zRange: 2...4, wrap)
        g.fillBox(xRange: 10...12, yRange: 2...4, zRange: 2...4, wrap)
        g.set(0, 3, 3, pink); g.set(12, 3, 3, pink)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6.5, -3.5, -3.5), voxelScale: 1.0)
    }

    static func buildCombatImpactCrater() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 3)
        let charDark = VoxelCell(hex: 0x2E2824)
        let charMid = VoxelCell(hex: 0x4E443B)
        let scorchRim = VoxelCell(hex: 0x736456)
        let core = VoxelCell(hex: 0xFFF0D4, material: .emissive)
        let c: Float = 7.5
        for y in 0...15 {
            for x in 0...15 {
                let dx = Float(x) - c, dy = Float(y) - c
                let d = sqrt(dx * dx + dy * dy) + (fHash(x, y, 3) - 0.5) * 1.4
                if d >= 5.2 && d <= 7.2 {
                    g.set(x, y, 0, charMid)
                    if fHash(x, y, 9) > 0.45 { g.set(x, y, 1, scorchRim) }
                } else if d >= 2.6 && d < 5.2 {
                    g.set(x, y, 0, charDark)
                } else if d < 2.6 && (x + y) % 2 == 0 {
                    g.set(x, y, 0, core)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCombatCrateOpen() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 14)
        // Base chest box with open golden glow interior
        g.fillBox(xRange: 1...12, yRange: 1...10, zRange: 0...6) { x, y, z in
            let isWall = x == 1 || x == 12 || y == 1 || y == 10 || z == 0
            if !isWall { return nil }
            let isRim = x == 1 || x == 12 || y == 1 || y == 10 || z == 0 || z == 6
            return isRim ? gold : ((x + z) % 2 == 0 ? woodMid : woodLight)
        }
        // Dazzling golden treasure core overflowing inside
        g.fillBox(xRange: 3...10, yRange: 3...8, zRange: 2...7, glowWarm)
        g.fillBox(xRange: 5...8, yRange: 4...7, zRange: 8...9, glowFireCore)
        // Flipped-open lid at back (+Y)
        g.fillBox(xRange: 1...12, yRange: 10...11, zRange: 7...12) { x, _, z in
            (x == 1 || x == 12 || z == 12) ? gold : woodMid
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildVoxelFXBolt() -> VoxelMeshData {
        // Streamlined glowing arrow/bolt pointing along +Y
        var g = VoxelGrid(sizeX: 3, sizeY: 10, sizeZ: 3)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let body = VoxelCell(hex: 0xFFE6A0, material: .emissive)
        g.fillBox(xRange: 1...1, yRange: 0...6, zRange: 1...1, body)
        g.fillBox(xRange: 1...1, yRange: 7...9, zRange: 1...1, core)
        g.set(0, 6, 1, body); g.set(2, 6, 1, body)
        g.set(1, 6, 0, body); g.set(1, 6, 2, body)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-1.5, -5.0, -1.5), voxelScale: 1.0)
    }

    static func buildVoxelFXOrb() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 5, sizeY: 5, sizeZ: 5)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        g.fillSphere(cx: 2, cy: 2, cz: 2, rx: 2.1, ry: 2.1, rz: 2.1) { _, _, _, _ in core }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-2.5, -2.5, -2.5), voxelScale: 1.0)
    }

    static func buildVoxelFXSparkCube() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 2, sizeY: 2, sizeZ: 2)
        let c = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        g.fillBox(xRange: 0...1, yRange: 0...1, zRange: 0...1, c)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-1.0, -1.0, -1.0), voxelScale: 1.0)
    }

    static func buildVoxelFXShockRing() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 18, sizeZ: 2)
        let bright = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let outer = VoxelCell(hex: 0xFFE9C0, alpha: 210, material: .translucent)
        let c: Float = 8.5
        for y in 0...17 {
            for x in 0...17 {
                let d = hypot(Float(x) - c, Float(y) - c)
                if d >= 6.8 && d <= 8.4 {
                    g.set(x, y, 0, bright)
                } else if d >= 5.2 && d < 6.8 {
                    g.set(x, y, 0, outer)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9.0, -9.0, 0), voxelScale: 1.0)
    }

    static func buildVoxelFXPillar() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 18)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let veil = VoxelCell(hex: 0xE6F4FF, alpha: 185, material: .translucent)
        let c: Float = 4.5
        for z in 0...17 {
            for y in 0...9 {
                for x in 0...9 {
                    let d = hypot(Float(x) - c, Float(y) - c)
                    if d >= 1.2 && d <= 2.3 && z % 2 == 0 {
                        g.set(x, y, z, core)
                    } else if d >= 2.8 && d <= 4.1 {
                        g.set(x, y, z, veil)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5.0, -5.0, 0), voxelScale: 1.0)
    }

    static func buildVoxelFXBarrierRing() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 18, sizeY: 18, sizeZ: 3)
        let shell = VoxelCell(hex: 0xD8FAFF, alpha: 180, material: .translucent)
        let rune = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let c: Float = 8.5
        for y in 0...17 {
            for x in 0...17 {
                let d = hypot(Float(x) - c, Float(y) - c)
                if d >= 7.0 && d <= 8.3 {
                    let ang = atan2(Float(y) - c, Float(x) - c)
                    let seg = Int(((ang + Float.pi) / (Float.pi * 2.0)) * 12.0)
                    if seg % 3 == 0 {
                        g.set(x, y, 1, rune)
                    } else {
                        g.set(x, y, 0, shell)
                        g.set(x, y, 2, shell)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-9.0, -9.0, -1.5), voxelScale: 1.0)
    }

    // MARK: - 3D Voxel Item & Equipment Icons (Shared across Auto-Chess, Classic Mode & Mini-Games)

    enum VoxelItemIconShape: String {
        case sword, greatsword, bow, staff, spear, axe, instrument
        case plateArmor, robeArmor, shield
        case ring, amulet, boots
        case potion, revivalStone
    }

    static func buildItemIcon(
        shape: VoxelItemIconShape,
        primaryHex: UInt32,
        accentHex: UInt32,
        gemHex: UInt32
    ) -> VoxelMeshData {
        let pri = VoxelCell(hex: primaryHex)
        let priHi = pri.shaded(factor: 1.18)
        let priLo = pri.shaded(factor: 0.78)
        let acc = VoxelCell(hex: accentHex)
        let gem = VoxelCell(hex: gemHex, material: .emissive)
        let leather = VoxelCell(hex: 0x6F4A2D)
        let wood = VoxelCell(hex: 0x8F6238)
        let steel = VoxelCell(hex: 0xD8E1EC)

        switch shape {
        case .sword, .greatsword:
            let wide = shape == .greatsword
            var g = VoxelGrid(sizeX: 16, sizeY: 6, sizeZ: 18)
            // Pommel & grip
            g.fillBox(xRange: 7...8, yRange: 2...3, zRange: 1...2, acc)
            g.fillBox(xRange: 7...8, yRange: 2...3, zRange: 3...5, leather)
            // Ornate crossguard
            g.fillBox(xRange: 4...11, yRange: 2...3, zRange: 6...6, acc)
            g.set(7, 2, 6, gem); g.set(8, 2, 6, gem)
            g.set(3, 2, 7, acc); g.set(12, 2, 7, acc)
            // Sculpted blade with bright fuller ridge
            let bx0 = wide ? 5 : 6
            let bx1 = wide ? 10 : 9
            for z in 7...15 {
                let isTip = z >= 14
                let lx = isTip ? bx0 + (z - 13) : bx0
                let rx = isTip ? bx1 - (z - 13) : bx1
                if lx <= rx {
                    for x in lx...rx {
                        let edge = (x == lx || x == rx)
                        g.set(x, 2, z, edge ? priHi : (x == 7 || x == 8 ? (z % 2 == 0 ? steel : pri) : priLo))
                        if !edge || wide { g.set(x, 3, z, edge ? pri : priLo) }
                    }
                }
            }
            g.set(7, 2, 16, priHi); g.set(8, 2, 16, priHi)
            g.set(7, 2, 17, gem)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -3, -9), voxelScale: 1.0)

        case .bow:
            var g = VoxelGrid(sizeX: 14, sizeY: 6, sizeZ: 18)
            let string = VoxelCell(hex: 0xF5F0E1)
            for z in 2...15 {
                let norm = (Float(z) - 8.5) / 6.5
                let curveX = Int(round(9.5 - norm * norm * 5.2))
                let isTip = z == 2 || z == 15
                g.fillBox(xRange: curveX...min(12, curveX + 1), yRange: 2...3, zRange: z...z, isTip ? acc : (z >= 7 && z <= 10 ? leather : wood))
                if abs(z - 8) == 4 { g.set(curveX, 2, z, priHi) }
                g.set(4, 2, z, string)
            }
            // Glowing nocked arrow
            g.fillBox(xRange: 4...11, yRange: 2...2, zRange: 8...8, priHi)
            g.set(12, 2, 8, gem); g.set(11, 2, 7, gem); g.set(11, 2, 9, gem)
            g.set(3, 2, 7, acc); g.set(3, 2, 9, acc)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -3, -9), voxelScale: 1.0)

        case .staff:
            var g = VoxelGrid(sizeX: 12, sizeY: 8, sizeZ: 18)
            g.fillBox(xRange: 5...6, yRange: 3...4, zRange: 1...11, wood)
            g.fillBox(xRange: 5...6, yRange: 3...4, zRange: 10...11, acc)
            g.fillBox(xRange: 5...6, yRange: 3...4, zRange: 1...1, acc)
            // Crown cradle
            g.fillBox(xRange: 3...8, yRange: 3...4, zRange: 12...12, acc)
            g.fillBox(xRange: 3...3, yRange: 3...4, zRange: 13...16, pri)
            g.fillBox(xRange: 8...8, yRange: 3...4, zRange: 13...16, pri)
            // Levitating crystal orb
            g.fillSphere(cx: 5.5, cy: 3.5, cz: 14.5, rx: 1.9, ry: 1.9, rz: 2.1) { _, _, _, _ in gem }
            g.set(5, 3, 17, priHi); g.set(6, 3, 17, priHi)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -4, -9), voxelScale: 1.0)

        case .spear:
            var g = VoxelGrid(sizeX: 10, sizeY: 6, sizeZ: 18)
            g.fillBox(xRange: 4...5, yRange: 2...3, zRange: 1...11, wood)
            g.fillBox(xRange: 4...5, yRange: 2...3, zRange: 10...11, acc)
            g.fillBox(xRange: 3...6, yRange: 2...3, zRange: 12...13, pri)
            g.fillBox(xRange: 4...5, yRange: 2...3, zRange: 14...16, priHi)
            g.set(4, 2, 17, gem); g.set(5, 2, 17, gem)
            g.set(2, 2, 11, acc); g.set(7, 2, 11, acc)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -3, -9), voxelScale: 1.0)

        case .axe:
            var g = VoxelGrid(sizeX: 16, sizeY: 6, sizeZ: 18)
            g.fillBox(xRange: 7...8, yRange: 2...3, zRange: 1...15, wood)
            g.fillBox(xRange: 7...8, yRange: 2...3, zRange: 1...2, acc)
            g.fillBox(xRange: 6...9, yRange: 2...3, zRange: 12...14, acc)
            // Twin crescent blades
            for z in 9...16 {
                let flare = (z == 12 || z == 13) ? 4 : (z == 11 || z == 14 ? 3 : 2)
                for dx in 0...flare {
                    let isEdge = dx == flare
                    g.set(max(1, 6 - dx), 2, z, isEdge ? steel : pri)
                    g.set(min(14, 9 + dx), 2, z, isEdge ? steel : pri)
                    g.set(max(1, 6 - dx), 3, z, isEdge ? priHi : priLo)
                    g.set(min(14, 9 + dx), 3, z, isEdge ? priHi : priLo)
                }
            }
            g.set(7, 1, 13, gem); g.set(8, 1, 13, gem)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -3, -9), voxelScale: 1.0)

        case .instrument:
            var g = VoxelGrid(sizeX: 12, sizeY: 6, sizeZ: 16)
            g.fillBox(xRange: 3...8, yRange: 2...3, zRange: 2...4, acc)
            g.fillBox(xRange: 2...2, yRange: 2...3, zRange: 4...12, wood)
            g.fillBox(xRange: 9...9, yRange: 2...3, zRange: 4...12, wood)
            g.fillBox(xRange: 2...9, yRange: 2...3, zRange: 12...13, acc)
            for x in [4, 5, 6, 7] { g.fillBox(xRange: x...x, yRange: 2...2, zRange: 5...11, gem) }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -3, -8), voxelScale: 1.0)

        case .plateArmor:
            var g = VoxelGrid(sizeX: 16, sizeY: 9, sizeZ: 16)
            g.fillBox(xRange: 4...11, yRange: 2...6, zRange: 3...12) { x, y, z in
                let trim = z == 3 || z == 12 || x == 4 || x == 11
                return trim ? acc : (y == 2 && z >= 8 && z <= 10 ? priHi : pri)
            }
            // Broad pauldrons
            g.fillBox(xRange: 1...4, yRange: 2...6, zRange: 9...13) { _, _, z in z == 13 ? acc : priHi }
            g.fillBox(xRange: 11...14, yRange: 2...6, zRange: 9...13) { _, _, z in z == 13 ? acc : priHi }
            for z in 12...13 { for y in 3...5 { for x in 6...9 { g.set(x, y, z, .empty) } } } // Neck cutout
            g.fillBox(xRange: 7...8, yRange: 2...2, zRange: 8...10, gem)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -4.5, -8), voxelScale: 1.0)

        case .robeArmor:
            var g = VoxelGrid(sizeX: 16, sizeY: 9, sizeZ: 16)
            for z in 1...12 {
                let half = z < 6 ? 5 : 4
                g.fillBox(xRange: (8 - half)...(7 + half), yRange: 2...6, zRange: z...z) { x, y, _ in
                    (z == 1 || x == 7 || x == 8 || z == 6) ? acc : (y == 2 ? priHi : pri)
                }
            }
            g.fillBox(xRange: 1...4, yRange: 2...6, zRange: 8...12, priLo)
            g.fillBox(xRange: 11...14, yRange: 2...6, zRange: 8...12, priLo)
            g.fillBox(xRange: 6...9, yRange: 2...6, zRange: 12...14, priHi)
            g.set(7, 2, 11, gem); g.set(8, 2, 11, gem)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -4.5, -8), voxelScale: 1.0)

        case .shield:
            var g = VoxelGrid(sizeX: 14, sizeY: 6, sizeZ: 16)
            for z in 2...14 {
                let half = z >= 6 ? 5 : max(1, z - 1)
                for x in (7 - half)...(6 + half) {
                    let isRim = x == 7 - half || x == 6 + half || z == 14 || z == 2
                    g.set(x, 2, z, isRim ? acc : pri)
                    g.set(x, 3, z, isRim ? acc : priLo)
                }
            }
            g.fillBox(xRange: 6...7, yRange: 1...2, zRange: 8...10, gem)
            g.fillBox(xRange: 5...8, yRange: 1...2, zRange: 9...9, acc)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -3, -8), voxelScale: 1.0)

        case .ring:
            var g = VoxelGrid(sizeX: 14, sizeY: 8, sizeZ: 14)
            let c: Float = 6.5
            for z in 1...11 {
                for x in 1...12 {
                    let d = hypot(Float(x) - c, Float(z) - 5.5)
                    if d >= 3.2 && d <= 5.0 {
                        g.fillBox(xRange: x...x, yRange: 2...4, zRange: z...z, (x + z) % 3 == 0 ? priHi : acc)
                    }
                }
            }
            g.fillSphere(cx: 6.5, cy: 3.0, cz: 11.2, rx: 2.3, ry: 2.0, rz: 2.2) { _, _, _, _ in gem }
            g.fillBox(xRange: 5...8, yRange: 2...4, zRange: 9...9, pri)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -4, -7), voxelScale: 1.0)

        case .amulet:
            var g = VoxelGrid(sizeX: 14, sizeY: 6, sizeZ: 16)
            for z in 8...14 {
                let dx = max(1, Int(round(Float(14 - z) * 0.6)))
                g.set(7 - dx, 2, z, acc); g.set(6 + dx, 2, z, acc)
            }
            g.fillBox(xRange: 4...9, yRange: 2...3, zRange: 2...8) { x, _, z in
                let isRim = x == 4 || x == 9 || z == 2 || z == 8
                return isRim ? acc : pri
            }
            g.fillBox(xRange: 5...8, yRange: 1...2, zRange: 3...7, gem)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -3, -8), voxelScale: 1.0)

        case .boots:
            var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 14)
            // Stylized pair of armored boots
            g.fillBox(xRange: 3...6, yRange: 4...8, zRange: 2...11) { _, _, z in z >= 10 ? acc : (z <= 3 ? priLo : pri) }
            g.fillBox(xRange: 3...6, yRange: 1...4, zRange: 2...5) { _, _, z in z == 2 ? leather : priHi }
            g.fillBox(xRange: 8...11, yRange: 4...8, zRange: 2...11) { _, _, z in z >= 10 ? acc : (z <= 3 ? priLo : pri) }
            g.fillBox(xRange: 8...11, yRange: 1...4, zRange: 2...5) { _, _, z in z == 2 ? leather : priHi }
            g.set(4, 3, 10, gem); g.set(9, 3, 10, gem)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, -7), voxelScale: 1.0)

        case .potion:
            var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 15)
            let glass = VoxelCell(hex: 0xEEF9FF, alpha: 185, material: .translucent)
            let liquid = VoxelCell(hex: primaryHex, material: .emissive)
            let liquidHi = VoxelCell(hex: gemHex, material: .emissive)
            g.fillSphere(cx: 5.5, cy: 5.5, cz: 5.2, rx: 4.5, ry: 4.5, rz: 4.2) { _, _, z, d in
                if z <= 6 && d <= 0.86 { return z == 6 ? liquidHi : liquid }
                return glass
            }
            g.fillBox(xRange: 4...7, yRange: 4...7, zRange: 9...11, glass)
            g.fillBox(xRange: 4...7, yRange: 4...7, zRange: 9...9, acc)
            g.fillBox(xRange: 4...7, yRange: 4...7, zRange: 12...13, leather)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, -7.5), voxelScale: 1.0)

        case .revivalStone:
            var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 16)
            for z in 1...14 {
                let norm = abs(Float(z) - 7.5) / 6.5
                let r = max(1, Int(round((1.0 - norm) * 4.2)))
                g.fillBox(xRange: (6 - r)...(5 + r), yRange: (6 - r)...(5 + r), zRange: z...z) { x, y, _ in
                    (abs(x - 5) == r && abs(y - 5) == r) ? acc : (z % 3 == 0 ? gem : priHi)
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, -8), voxelScale: 1.0)
        }
    }

    // MARK: - 3D Voxel UI & Reward Wheel Emblems

    static func buildIconCrown() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 10)
        let goldHi = VoxelCell(hex: 0xFFE866)
        let ruby = VoxelCell(hex: 0xFF3F5E, material: .emissive)
        let sapph = VoxelCell(hex: 0x4ED8FF, material: .emissive)
        let em = VoxelCell(hex: 0x4CFF9B, material: .emissive)
        // Royal circular velvet + gold base rim
        let cx: Float = 6.5, cy: Float = 5.5
        for z in 1...4 {
            for y in 1...10 {
                for x in 1...12 {
                    let d = hypot(Float(x) - cx, Float(y) - cy)
                    if d >= 3.6 && d <= 5.2 {
                        g.set(x, y, z, z == 1 ? goldDark : (z == 4 ? goldHi : gold))
                    }
                }
            }
        }
        // Tall sculpted spikes
        let peaks: [(Int, Int, VoxelCell)] = [(6, 1, ruby), (6, 10, ruby), (1, 5, sapph), (12, 5, sapph), (2, 2, em), (11, 2, em), (2, 9, em), (11, 9, em)]
        for (px, py, gem) in peaks {
            g.fillBox(xRange: px...px, yRange: py...py, zRange: 5...7, goldHi)
            g.set(px, py, 8, gem)
        }
        // Front crown jewels
        g.set(6, 1, 2, ruby); g.set(7, 1, 2, ruby)
        g.set(3, 2, 2, sapph); g.set(10, 2, 2, sapph)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 1.0)
    }

    static func buildIconStar() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 6, sizeZ: 16)
        let core = VoxelCell(hex: 0xFFF280, material: .emissive)
        let face = VoxelCell(hex: 0xFFCC28)
        let rim = VoxelCell(hex: 0xD98614)
        let c: Float = 7.5
        for z in 0...15 {
            for x in 0...15 {
                let dx = Float(x) - c
                let dz = Float(z) - c
                let ang = atan2(dz, dx) - Float.pi * 0.5
                let sector = cos(5.0 * ang)
                let maxR = 4.2 + 3.2 * (sector * 0.5 + 0.5)
                let d = hypot(dx, dz)
                if d <= maxR {
                    let mat = d < 2.6 ? core : (d > maxR - 1.2 ? rim : face)
                    g.set(x, 2, z, mat)
                    g.set(x, 3, z, mat)
                    if d < maxR - 1.5 { g.set(x, 1, z, d < 2.4 ? core : face); g.set(x, 4, z, face) }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -3, -8), voxelScale: 1.0)
    }

    static func buildIconForgeHammer() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 8, sizeZ: 16)
        let handle = VoxelCell(hex: 0x8F5E34)
        let steel = VoxelCell(hex: 0x6F7D8C)
        let steelHi = VoxelCell(hex: 0xBCC7D6)
        let ember = VoxelCell(hex: 0xFF7B24, material: .emissive)
        g.fillBox(xRange: 7...8, yRange: 3...4, zRange: 1...11, handle)
        g.fillBox(xRange: 7...8, yRange: 3...4, zRange: 1...2, gold)
        g.fillBox(xRange: 2...13, yRange: 1...6, zRange: 10...14) { x, _, z in
            if x == 2 || x == 13 { return ember }
            if z == 14 { return steelHi }
            if x == 7 || x == 8 { return gold }
            return steel
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -4, -8), voxelScale: 1.0)
    }

    static func buildIconBattery() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 16)
        let cap = VoxelCell(hex: 0x4E5A68)
        let cyan = VoxelCell(hex: 0x4AF2FF, material: .emissive)
        let bolt = VoxelCell(hex: 0xFFE95C, material: .emissive)
        g.fillBox(xRange: 2...7, yRange: 2...7, zRange: 1...2, cap)
        g.fillBox(xRange: 2...7, yRange: 2...7, zRange: 12...13, cap)
        g.fillBox(xRange: 4...5, yRange: 4...5, zRange: 14...15, gold)
        g.fillBox(xRange: 2...7, yRange: 2...7, zRange: 3...11) { x, y, z in
            if (x == 2 || x == 7) && (y == 2 || y == 7) { return goldDark }
            if z >= 5 && z <= 9 && (x == 4 || x == 5) { return bolt }
            return cyan
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, -8), voxelScale: 1.0)
    }

    static func buildIconBlessingCrystal() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 12, sizeY: 12, sizeZ: 16)
        let violet = VoxelCell(hex: 0xB86BFF, material: .emissive)
        let pale = VoxelCell(hex: 0xF0D8FF, material: .emissive)
        for z in 1...14 {
            let norm = abs(Float(z) - 7.5) / 6.5
            let r = max(1, Int(round((1.0 - norm) * 4.0)))
            g.fillBox(xRange: (6 - r)...(5 + r), yRange: (6 - r)...(5 + r), zRange: z...z) { x, y, _ in
                (x == 5 || x == 6) && (y == 5 || y == 6) ? pale : violet
            }
        }
        // Floating golden halo ring
        for a in 0..<12 {
            let ang = Float(a) * Float.pi / 6.0
            g.set(Int(round(5.5 + cos(ang) * 4.8)), Int(round(5.5 + sin(ang) * 4.8)), 7, gold)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, -8), voxelScale: 1.0)
    }

    // MARK: - Mini-Game Bespoke 3D Architecture & Monster Brawl Assets

    static func buildCampTimberPalisade() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 28, sizeY: 10, sizeZ: 20)
        // Row of sharpened log stakes with cross-beam braces
        for x in 1...26 {
            let logH = 12 + (x % 3 == 0 ? 3 : (x % 2 == 0 ? 1 : 0))
            let shade = (x % 2 == 0) ? woodMid : woodDark
            g.fillBox(xRange: x...x, yRange: 3...5, zRange: 0...logH, shade)
            g.set(x, 4, logH + 1, woodLight)
            if x % 6 == 0 {
                g.fillBox(xRange: x...x, yRange: 2...6, zRange: 0...(logH + 2), stoneDark)
            }
        }
        g.fillBox(xRange: 1...26, yRange: 2...2, zRange: 4...5, woodDark)
        g.fillBox(xRange: 1...26, yRange: 2...2, zRange: 9...10, woodDark)
        g.fillBox(xRange: 1...26, yRange: 6...6, zRange: 4...5, woodDark)
        // Iron rivets
        let rivet = VoxelCell(hex: 0x3F464F)
        for x in stride(from: 2, through: 25, by: 4) {
            g.set(x, 1, 4, rivet); g.set(x, 1, 9, rivet)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-14, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCampSteppingPlinth() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 14, sizeZ: 4)
        let rune = VoxelCell(hex: 0xFFE388, material: .emissive)
        g.fillCylinder(cx: 7.5, cy: 6.5, z0: 0, z1: 1, radius: 6.6) { x, y, z, d in
            if z == 0 { return stoneDark }
            if d > 0.85 { return rune }
            return (x + y) % 3 == 0 ? stoneMid : stoneLight
        }
        g.fillCylinder(cx: 7.5, cy: 6.5, z0: 2, z1: 2, radius: 5.5) { x, y, _, _ in
            (x % 2 == 0) ? stoneLight : stoneMid
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -7, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildRaceFinishArch() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 28, sizeY: 10, sizeZ: 24)
        // Sturdy twin wooden posts with stone plinths
        g.fillBox(xRange: 2...5, yRange: 3...6, zRange: 0...2, stoneMid)
        g.fillBox(xRange: 22...25, yRange: 3...6, zRange: 0...2, stoneMid)
        g.fillBox(xRange: 3...4, yRange: 4...5, zRange: 3...20, woodMid)
        g.fillBox(xRange: 23...24, yRange: 4...5, zRange: 3...20, woodMid)
        // Gold finials
        g.fillBox(xRange: 2...5, yRange: 3...6, zRange: 21...22, gold)
        g.fillBox(xRange: 22...25, yRange: 3...6, zRange: 21...22, gold)
        // Overhead beam + crisp checkered festival banner
        g.fillBox(xRange: 2...25, yRange: 3...6, zRange: 17...18, woodDark)
        let white = VoxelCell(hex: 0xFAF7EE)
        let dark = VoxelCell(hex: 0x202630)
        for x in 5...22 {
            for z in 13...16 {
                let checker = ((x / 2) + z) % 2 == 0
                g.set(x, 3, z, checker ? white : dark)
                g.set(x, 6, z, checker ? white : dark)
            }
        }
        // Festive pennant flags along top
        let flagCols: [VoxelCell] = [VoxelCell(hex: 0xE64238), VoxelCell(hex: 0xFFD23E), VoxelCell(hex: 0x3D95EB)]
        for x in stride(from: 6, through: 21, by: 3) {
            let fc = flagCols[(x / 3) % flagCols.count]
            g.fillBox(xRange: x...(x + 1), yRange: 4...5, zRange: 19...21, fc)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-14, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildTournamentArenaDais() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 40, sizeY: 40, sizeZ: 6)
        let marbleHi = VoxelCell(hex: 0xF5F1E6)
        let marbleMid = VoxelCell(hex: 0xDCD5C6)
        let marbleLo = VoxelCell(hex: 0xB8AF9F)
        let runeCyan = VoxelCell(hex: 0xFFE388, material: .emissive)
        let c: Float = 19.5
        for y in 0...39 {
            for x in 0...39 {
                let d = hypot(Float(x) - c, Float(y) - c)
                if d <= 19.4 {
                    g.set(x, y, 0, d > 18.0 ? goldDark : marbleLo)
                }
                if d <= 18.0 {
                    g.set(x, y, 1, d > 16.8 ? gold : marbleMid)
                }
                if d <= 16.8 {
                    let isOuterRim = d > 15.6
                    let isInnerRing = abs(d - 8.2) < 0.8
                    let isCenter = d < 2.2
                    let isCross = (abs(Float(x) - c) < 0.7 || abs(Float(y) - c) < 0.7) && d < 15.5
                    let cell: VoxelCell
                    if isOuterRim { cell = gold }
                    else if isInnerRing || isCenter { cell = runeCyan }
                    else if isCross { cell = goldDark }
                    else { cell = ((x / 2 + y / 2) % 2 == 0) ? marbleHi : marbleMid }
                    g.set(x, y, 2, cell)
                }
            }
        }
        // Subtle 4 cardinal brazier pedestals
        for (px, py) in [(19, 1), (19, 37), (1, 19), (37, 19)] {
            g.fillBox(xRange: px...(px + 1), yRange: py...(py + 1), zRange: 1...4, gold)
            g.set(px, py, 5, glowWarm)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-20, -20, -2.5), voxelScale: 1.0)
    }

    static func buildBrawlColosseumIsland() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 44, sizeY: 44, sizeZ: 20)
        let sandHi = VoxelCell(hex: 0xE6C68C)
        let sandMid = VoxelCell(hex: 0xC9A36B)
        let cliffDark = VoxelCell(hex: 0x4E3F39)
        let cliffMid = VoxelCell(hex: 0x705A4D)
        let magma = VoxelCell(hex: 0xFF6B22, material: .emissive)
        let c: Float = 21.5
        for z in 0...19 {
            let t = Float(z) / 16.0 // z=16..18 is flat fighting arena deck
            for y in 0...43 {
                for x in 0...43 {
                    let dx = Float(x) - c, dy = Float(y) - c
                    let d = hypot(dx, dy)
                    let wobble = (fHash(x, y, z * 3 + 7) - 0.5) * 2.2
                    if z >= 16 && z <= 17 {
                        let rDeck: Float = z == 17 ? 20.6 : 21.2
                        if d <= rDeck {
                            if z == 17 && d > 19.3 {
                                g.set(x, y, z, ((x + y) % 3 == 0) ? goldDark : gold)
                            } else if z == 17 && abs(d - 10.0) < 0.7 {
                                g.set(x, y, z, magma)
                            } else {
                                let tile = ((x / 2 + y / 2) % 2 == 0) ? sandHi : sandMid
                                g.set(x, y, z, tile)
                            }
                        }
                    } else if z < 16 {
                        let coneR = pow(max(0.0, t), 0.72) * 21.0 + wobble
                        if d <= coneR {
                            let isCrack = d > coneR - 1.8 && fHash(x, y, z) > 0.80 && z < 12
                            g.set(x, y, z, isCrack ? magma : (z % 3 == 0 ? cliffDark : cliffMid))
                        }
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-22, -22, -17.5), voxelScale: 1.0)
    }

    static func buildBrawlFlamingMeteor() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 14, sizeZ: 18)
        let rock = VoxelCell(hex: 0x3A2D2A)
        let rockHi = VoxelCell(hex: 0x624A40)
        let magma = VoxelCell(hex: 0xFF5D1F, material: .emissive)
        let flame = VoxelCell(hex: 0xFFD94A, material: .emissive)
        g.fillSphere(cx: 6.5, cy: 6.5, cz: 5.5, rx: 5.0, ry: 5.0, rz: 4.8) { x, y, z, d in
            if d > 0.82 && fHash(x, y, z) > 0.62 { return magma }
            return (x + y + z) % 3 == 0 ? rockHi : rock
        }
        // Fiery trailing comet plume above (+Z)
        for z in 9...17 {
            let r = max(0.8, 3.8 * (1.0 - Float(z - 9) / 9.5))
            g.fillCylinder(cx: 6.5, cy: 6.5, z0: z, z1: z, radius: r) { x, y, _, _ in
                (x + y + z) % 2 == 0 ? flame : magma
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -7, -5.5), voxelScale: 1.0)
    }

    static func buildBrawlPowerItem(kind: String) -> VoxelMeshData {
        switch kind {
        case "power":
            return buildItemIcon(shape: .greatsword, primaryHex: 0xFF5A36, accentHex: 0xFFD24D, gemHex: 0xFFE97D)
        case "shield":
            return buildItemIcon(shape: .shield, primaryHex: 0x2F9CFF, accentHex: 0xE6F4FF, gemHex: 0x6FF2FF)
        case "heal":
            var g = VoxelGrid(sizeX: 12, sizeY: 8, sizeZ: 12)
            let em = VoxelCell(hex: 0x38D96B, material: .emissive)
            let hi = VoxelCell(hex: 0xC9FFD8, material: .emissive)
            g.fillBox(xRange: 4...7, yRange: 2...5, zRange: 1...10, em)
            g.fillBox(xRange: 1...10, yRange: 2...5, zRange: 4...7, em)
            g.fillBox(xRange: 5...6, yRange: 1...6, zRange: 5...6, hi)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -4, -6), voxelScale: 1.0)
        case "giant":
            return buildIconCrown()
        case "haste":
            var g = VoxelGrid(sizeX: 14, sizeY: 8, sizeZ: 12)
            let cyan = VoxelCell(hex: 0x38E8FF, material: .emissive)
            let white = VoxelCell(hex: 0xE8FCFF, material: .emissive)
            g.fillSphere(cx: 6.5, cy: 3.5, cz: 5.5, rx: 3.0, ry: 3.0, rz: 3.0) { _, _, _, _ in cyan }
            g.fillBox(xRange: 0...3, yRange: 3...4, zRange: 6...9, white)
            g.fillBox(xRange: 10...13, yRange: 3...4, zRange: 6...9, white)
            return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -4, -6), voxelScale: 1.0)
        default:
            return buildCombatGadgetBomb()
        }
    }

    // MARK: - Additional 3D Combat VFX Meshes

    static func buildVoxelFXSlashArc() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 14, sizeZ: 5)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let outer = VoxelCell(hex: 0xFFE9B0, alpha: 215, material: .translucent)
        for y in 0...13 {
            for x in 0...15 {
                let dx = Float(x) - 5.0
                let dy = Float(y) - 6.5
                let d = hypot(dx, dy)
                if dx >= 0.0 && d >= 5.8 && d <= 8.8 {
                    let isCore = d >= 7.0 && d <= 8.2
                    let zMid = Int(round(2.0 + sin(Float(y) * 0.25) * 0.8))
                    g.set(x, y, zMid, isCore ? core : outer)
                    if isCore { g.set(x, y, max(0, zMid - 1), outer) }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -7, -2.5), voxelScale: 1.0)
    }

    static func buildVoxelFXShieldWall() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 6, sizeY: 20, sizeZ: 16)
        let glass = VoxelCell(hex: 0x7CEEFF, alpha: 165, material: .translucent)
        let rim = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        for z in 0...15 {
            for y in 0...19 {
                let ny = (Float(y) - 9.5) / 9.5
                let curveX = Int(round(3.5 - ny * ny * 2.2))
                let isRim = z == 0 || z == 15 || y == 0 || y == 19 || (z % 4 == 0 && (y + z) % 3 == 0)
                g.set(curveX, y, z, isRim ? rim : glass)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-3, -10, 0), voxelScale: 1.0)
    }

    static func buildVoxelFXVineErupt() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 14, sizeZ: 18)
        let vine = VoxelCell(hex: 0x2F7D3B)
        let thorn = VoxelCell(hex: 0x7AD948, material: .emissive)
        let bark = VoxelCell(hex: 0x5C402A)
        for strand in 0..<3 {
            let phase = Float(strand) * (Float.pi * 2.0 / 3.0)
            for z in 0...17 {
                let ang = phase + Float(z) * 0.34
                let r = 2.2 + sin(Float(z) * 0.2) * 1.4
                let x = max(1, min(12, Int(round(6.5 + cos(ang) * r))))
                let y = max(1, min(12, Int(round(6.5 + sin(ang) * r))))
                g.fillBox(xRange: x...min(12, x + 1), yRange: y...min(12, y + 1), zRange: z...z, z % 3 == 0 ? bark : vine)
                if z % 4 == 2 { g.set(max(0, x - 1), y, z, thorn) }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -7, 0), voxelScale: 1.0)
    }
}
