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

enum VoxelGearTheme: Int, Hashable, CaseIterable {
    case neutral = 0
    case wildwood
    case gale
    case oak
    case starlight
    case ember
    case dragon
    case aegis
    case astral
    case frost

    /// Storybook harmonized palette: (primary pigment, antique trim/accent, luminous crystal/gem, aura tint RGB)
    var palette: (primary: UInt32, accent: UInt32, gem: UInt32, auraRGB: SIMD3<Float>, secondaryRGB: SIMD3<Float>) {
        switch self {
        case .neutral:   return (0xBCC7D4, 0xCFA856, 0x7CE6FF, SIMD3(0.76, 0.90, 1.0), SIMD3(1.0, 0.90, 0.62))
        case .wildwood:  return (0x5AA36A, 0x9C6E42, 0x9EF5B4, SIMD3(0.54, 0.96, 0.68), SIMD3(0.95, 0.88, 0.56))
        case .gale:      return (0x4FB6CF, 0xDCE5EE, 0x9CF7FF, SIMD3(0.56, 0.95, 1.0), SIMD3(0.84, 1.0, 0.92))
        case .oak:       return (0x7E964C, 0xA07040, 0xF5DA7A, SIMD3(0.88, 0.92, 0.52), SIMD3(0.56, 0.88, 0.52))
        case .starlight: return (0x568EE0, 0xE5C163, 0xB8EFFF, SIMD3(0.62, 0.88, 1.0), SIMD3(0.98, 0.90, 0.62))
        case .ember:     return (0xD46238, 0xE0AE46, 0xFFDC78, SIMD3(1.0, 0.58, 0.28), SIMD3(1.0, 0.86, 0.44))
        case .dragon:    return (0xC9453B, 0xEBC254, 0xFF9C4B, SIMD3(1.0, 0.46, 0.24), SIMD3(1.0, 0.84, 0.40))
        case .aegis:     return (0xE6C96E, 0xEFEAE0, 0xFFF3B8, SIMD3(1.0, 0.90, 0.52), SIMD3(0.82, 0.95, 1.0))
        case .astral:    return (0x7F54CC, 0xEBC968, 0xDFB8FF, SIMD3(0.80, 0.62, 1.0), SIMD3(0.62, 0.94, 1.0))
        case .frost:     return (0x6FAFD6, 0xDFEBF5, 0xB5F6FF, SIMD3(0.62, 0.92, 1.0), SIMD3(0.86, 0.96, 1.0))
        }
    }

    static func from(itemID: String, setID: String? = nil) -> VoxelGearTheme {
        let low = itemID.lowercased()
        let key = setID
            ?? (low.hasPrefix("starlight") ? "starlight"
                : low.hasPrefix("dragon") ? "dragonMark"
                : low.hasPrefix("wildwood") ? "wildwood"
                : low.hasPrefix("gale") ? "galeHunter"
                : low.hasPrefix("oak") ? "oakBastion"
                : low.hasPrefix("ember") ? "emberArcana"
                : low.hasPrefix("aegis") ? "aegisSeraph"
                : low.hasPrefix("astral") ? "astralSovereign" : nil)
        switch key {
        case "wildwood": return .wildwood
        case "galeHunter": return .gale
        case "oakBastion": return .oak
        case "starlight": return .starlight
        case "emberArcana": return .ember
        case "dragonMark": return .dragon
        case "aegisSeraph": return .aegis
        case "astralSovereign": return .astral
        default:
            if low.contains("frost") || low.contains("ice") { return .frost }
            if low.contains("flame") || low.contains("phoenix") || low.contains("ember") || low.contains("ruby") || low.contains("sunbreaker") { return .ember }
            if low.contains("emerald") || low.contains("clover") || low.contains("wood") { return .wildwood }
            if low.contains("wind") || low.contains("swift") || low.contains("thunder") { return .gale }
            if low.contains("astral") || low.contains("infinity") || low.contains("arcane") || low.contains("shadow") { return .astral }
            if low.contains("valor") || low.contains("mithril") || low.contains("titan") || low.contains("chrono") { return .aegis }
            return .neutral
        }
    }
}

enum VoxelHeroWeaponVisual: Int, Hashable {
    case defaultForClass = 0
    case sword, greatsword, axe, hammer, spear, dagger, bow, crossbow, staff, codex
}

enum VoxelHeroArmorVisual: Int, Hashable {
    case defaultForClass = 0
    case plate, robe, cloak, dragonPlate, seraphPlate, wildwoodLeaf
}

enum VoxelHeroAccessoryVisual: Int, Hashable {
    case none = 0
    case ring, amulet, crown, boots, hourglass, starHalo
}

enum VoxelGearClassifier {
    static func weaponVisual(for itemID: String?) -> VoxelHeroWeaponVisual {
        guard let low = itemID?.lowercased(), !low.isEmpty else { return .defaultForClass }
        if low.contains("codex") || low.contains("tome") || low.contains("grimoire") { return .codex }
        if low.contains("crossbow") { return .crossbow }
        if low.contains("bow") || low.contains("slingshot") { return .bow }
        if low.contains("staff") || low.contains("wand") || low.contains("scepter") { return .staff }
        if low.contains("hammer") || low.contains("mace") { return .hammer }
        if low.contains("axe") { return .axe }
        if low.contains("spear") || low.contains("lance") || low.contains("halberd") { return .spear }
        if low.contains("dagger") || low.contains("twinblade") { return .dagger }
        if low.contains("great") || low.contains("dragonfang") || low.contains("sunbreaker") { return .greatsword }
        return .sword
    }

    static func armorVisual(for itemID: String?) -> VoxelHeroArmorVisual {
        guard let low = itemID?.lowercased(), !low.isEmpty else { return .defaultForClass }
        if low.contains("dragon") { return .dragonPlate }
        if low.contains("aegis") || low.contains("titan") || low.contains("mithril") { return .seraphPlate }
        if low.contains("wildwood") || low.contains("oak") { return .wildwoodLeaf }
        if low.contains("robe") || low.contains("mantle") || low.contains("feather") || low.contains("garb") && low.contains("astral") { return .robe }
        if low.contains("cloak") || low.contains("windrunner") || low.contains("leather") { return .cloak }
        return .plate
    }

    static func accessoryVisual(for itemID: String?) -> VoxelHeroAccessoryVisual {
        guard let low = itemID?.lowercased(), !low.isEmpty else { return .none }
        if low.contains("crown") { return .crown }
        if low.contains("hourglass") || low.contains("watch") { return .hourglass }
        if low.contains("astral") || low.contains("starlight") { return .starHalo }
        if low.contains("boot") || low.contains("swift") { return .boots }
        if low.contains("ring") { return .ring }
        return .amulet
    }

    static func rarityRank(for itemID: String?) -> Int {
        guard let low = itemID?.lowercased(), !low.isEmpty else { return 0 }
        if low.hasPrefix("astral") || low.contains("infinity") || low.contains("crown") || low.contains("phoenix") || low.contains("sunbreaker") || low.contains("legendary") { return 5 }
        if low.hasPrefix("dragon") || low.hasPrefix("aegis") || low.contains("titan") || low.contains("chrono") || low.contains("shadow") { return 4 }
        if low.hasPrefix("starlight") || low.hasPrefix("ember") || low.contains("mithril") || low.contains("arcane") || low.contains("ruby") || low.contains("great") || low.contains("emerald") || low.contains("thunder") { return 3 }
        if low.hasPrefix("wildwood") || low.hasPrefix("gale") || low.hasPrefix("oak") || low.contains("frost") || low.contains("flame") || low.contains("rune") || low.contains("knight") || low.contains("chain") || low.contains("windrunner") || low.contains("eagle") { return 2 }
        return 1
    }

    static func rawSetKey(for itemID: String?) -> String? {
        guard let low = itemID?.lowercased(), !low.isEmpty else { return nil }
        if low.hasPrefix("starlight") { return "starlight" }
        if low.hasPrefix("dragon") { return "dragonMark" }
        if low.hasPrefix("wildwood") { return "wildwood" }
        if low.hasPrefix("gale") { return "galeHunter" }
        if low.hasPrefix("oak") { return "oakBastion" }
        if low.hasPrefix("ember") { return "emberArcana" }
        if low.hasPrefix("aegis") { return "aegisSeraph" }
        if low.hasPrefix("astral") { return "astralSovereign" }
        return nil
    }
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
    let weaponShape: VoxelHeroWeaponVisual
    let weaponTheme: VoxelGearTheme
    let weaponRarity: Int
    let weaponForge: Int
    let armorStyle: VoxelHeroArmorVisual
    let armorTheme: VoxelGearTheme
    let armorRarity: Int
    let accessoryStyle: VoxelHeroAccessoryVisual
    let accessoryTheme: VoxelGearTheme
    let accessoryRarity: Int
    let activeSetTheme: VoxelGearTheme?

    var effectiveTheme: VoxelGearTheme {
        if let set = activeSetTheme { return set }
        if weaponTheme != .neutral { return weaponTheme }
        if armorTheme != .neutral { return armorTheme }
        if accessoryTheme != .neutral { return accessoryTheme }
        switch archetype {
        case .mage: return .starlight
        case .ranger: return .wildwood
        case .paladin: return .aegis
        case .knight: return .neutral
        }
    }

    init(
        archetype: VoxelHeroArchetype,
        bodyHex: UInt32,
        capeHex: UInt32,
        hairHex: UInt32,
        skinHex: UInt32,
        accentHex: UInt32,
        weaponHex: UInt32,
        shieldHex: UInt32?,
        star: Int,
        weaponShape: VoxelHeroWeaponVisual = .defaultForClass,
        weaponTheme: VoxelGearTheme = .neutral,
        weaponRarity: Int = 0,
        weaponForge: Int = 0,
        armorStyle: VoxelHeroArmorVisual = .defaultForClass,
        armorTheme: VoxelGearTheme = .neutral,
        armorRarity: Int = 0,
        accessoryStyle: VoxelHeroAccessoryVisual = .none,
        accessoryTheme: VoxelGearTheme = .neutral,
        accessoryRarity: Int = 0,
        activeSetTheme: VoxelGearTheme? = nil
    ) {
        self.archetype = archetype
        self.bodyHex = bodyHex
        self.capeHex = capeHex
        self.hairHex = hairHex
        self.skinHex = skinHex
        self.accentHex = accentHex
        self.weaponHex = weaponHex
        self.shieldHex = shieldHex
        self.star = star
        self.weaponShape = weaponShape
        self.weaponTheme = weaponTheme
        self.weaponRarity = min(5, max(0, weaponRarity))
        self.weaponForge = min(5, max(0, weaponForge))
        self.armorStyle = armorStyle
        self.armorTheme = armorTheme
        self.armorRarity = min(5, max(0, armorRarity))
        self.accessoryStyle = accessoryStyle
        self.accessoryTheme = accessoryTheme
        self.accessoryRarity = min(5, max(0, accessoryRarity))
        self.activeSetTheme = activeSetTheme
    }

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

        let eqW = hero.equipped[.weapon]
        let eqA = hero.equipped[.armor]
        let eqC = hero.equipped[.accessory]
        let wTheme = eqW.map { VoxelGearTheme.from(itemID: $0) } ?? .neutral
        let aTheme = eqA.map { VoxelGearTheme.from(itemID: $0) } ?? .neutral
        let cTheme = eqC.map { VoxelGearTheme.from(itemID: $0) } ?? .neutral

        var setCounts: [String: Int] = [:]
        for itemID in [eqW, eqA, eqC] {
            if let k = VoxelGearClassifier.rawSetKey(for: itemID) {
                setCounts[k, default: 0] += 1
            }
        }
        let activeSetKey = setCounts.first(where: { $0.value >= 2 })?.key
        let activeSetTheme = activeSetKey.map { VoxelGearTheme.from(itemID: "", setID: $0) }

        let accentHex: UInt32 = (activeSetTheme ?? (hero.star >= 4 ? .aegis : .neutral)).palette.accent
        let weaponHex: UInt32
        if eqW != nil {
            weaponHex = wTheme.palette.gem
        } else {
            switch archetype {
            case .knight: weaponHex = hero.star >= 3 ? 0xFFF0A6 : 0xDCE9F5
            case .paladin: weaponHex = 0xFFF2B2
            case .mage: weaponHex = hero.star >= 3 ? 0xA8FAFF : 0x62E6FF
            case .ranger: weaponHex = 0xB57941
            }
        }
        let shieldHex: UInt32?
        switch archetype {
        case .knight: shieldHex = (aTheme != .neutral) ? aTheme.palette.primary : bodyHex
        case .paladin: shieldHex = (aTheme != .neutral) ? aTheme.palette.accent : 0xF2EFE6
        default: shieldHex = nil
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
            star: max(1, hero.star),
            weaponShape: VoxelGearClassifier.weaponVisual(for: eqW),
            weaponTheme: wTheme,
            weaponRarity: VoxelGearClassifier.rarityRank(for: eqW),
            weaponForge: min(5, hero.forgeLevels[.weapon, default: 0]),
            armorStyle: VoxelGearClassifier.armorVisual(for: eqA),
            armorTheme: aTheme,
            armorRarity: VoxelGearClassifier.rarityRank(for: eqA),
            accessoryStyle: VoxelGearClassifier.accessoryVisual(for: eqC),
            accessoryTheme: cTheme,
            accessoryRarity: VoxelGearClassifier.rarityRank(for: eqC),
            activeSetTheme: activeSetTheme
        )
    }

    /// Generic constructor shared by Classic Meadow, 7 Classroom Mini-Games & Trial Tower.
    static func fromGeneric(
        archetype: VoxelHeroArchetype,
        sideIndex: Int,
        hairColor: String? = nil,
        star: Int = 2,
        weaponID: String? = nil,
        armorID: String? = nil,
        accessoryID: String? = nil,
        weaponForge: Int = 0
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
        let wTheme = weaponID.map { VoxelGearTheme.from(itemID: $0) } ?? .neutral
        let aTheme = armorID.map { VoxelGearTheme.from(itemID: $0) } ?? .neutral
        let cTheme = accessoryID.map { VoxelGearTheme.from(itemID: $0) } ?? .neutral
        var setCounts: [String: Int] = [:]
        for itemID in [weaponID, armorID, accessoryID] {
            if let k = VoxelGearClassifier.rawSetKey(for: itemID) { setCounts[k, default: 0] += 1 }
        }
        let activeSetTheme: VoxelGearTheme? = setCounts.first(where: { $0.value >= 2 }).map { VoxelGearTheme.from(itemID: "", setID: $0.key) }
        let accentHex: UInt32 = (activeSetTheme != nil ? activeSetTheme!.palette.accent : (star >= 4 ? 0xFFD95A : (archetype == .mage ? 0x7DF4FF : 0xF5C542)))
        let weaponHex: UInt32 = weaponID != nil ? wTheme.palette.gem : (archetype == .mage ? 0x62E6FF : (archetype == .ranger ? 0xB57941 : (archetype == .paladin ? 0xFFF2B2 : 0xDCE9F5)))
        let shieldHex: UInt32? = (archetype == .knight) ? (aTheme != .neutral ? aTheme.palette.primary : bodyHex) : (archetype == .paladin ? 0xF2EFE6 : nil)
        return VoxelHeroStyle(
            archetype: archetype, bodyHex: bodyHex, capeHex: capeHex,
            hairHex: hairHex, skinHex: 0xFCD6B5, accentHex: accentHex,
            weaponHex: weaponHex, shieldHex: shieldHex, star: max(1, star),
            weaponShape: VoxelGearClassifier.weaponVisual(for: weaponID),
            weaponTheme: wTheme,
            weaponRarity: VoxelGearClassifier.rarityRank(for: weaponID),
            weaponForge: min(5, max(0, weaponForge)),
            armorStyle: VoxelGearClassifier.armorVisual(for: armorID),
            armorTheme: aTheme,
            armorRarity: VoxelGearClassifier.rarityRank(for: armorID),
            accessoryStyle: VoxelGearClassifier.accessoryVisual(for: accessoryID),
            accessoryTheme: cTheme,
            accessoryRarity: VoxelGearClassifier.rarityRank(for: accessoryID),
            activeSetTheme: activeSetTheme
        )
    }
}

// MARK: - 2× Micro-Voxel Tree & Biome Flora Kinds

enum VoxelTreeKind: CaseIterable {
    case ancientOak
    case oak
    case birch
    case willow
    case wisteria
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
    case lupineSpires
    case hedgerowMound
    case hangingVines
    case mossyLogMushroom
    case lilyPadLotus
    case riverBoulders
}

// MARK: - Shared 2× Sculpted Asset Factory (Matching 22×18×24 Boss Craft)

enum VoxelSculptedLibrary {
    // Sunlit Iryliaworks storybook sandstone, peacock-teal, royal crimson, antique gold & warm lantern palette
    private static let stoneLight = VoxelCell(hex: 0xDFC79C)
    private static let stoneMid = VoxelCell(hex: 0xC2A272)
    private static let stoneDark = VoxelCell(hex: 0x8F714B)
    private static let obsidian = VoxelCell(hex: 0x2F2740)
    private static let violet = VoxelCell(hex: 0x584478)
    private static let violetLight = VoxelCell(hex: 0x786299)
    private static let marbleLight = VoxelCell(hex: 0xF7F1E2)
    private static let marbleMid = VoxelCell(hex: 0xDFD5C0)
    private static let gold = VoxelCell(hex: 0xE8BC52, material: .metal)
    private static let goldDark = VoxelCell(hex: 0xB88B30, material: .metal)
    private static let woodLight = VoxelCell(hex: 0xB98D59)
    private static let woodMid = VoxelCell(hex: 0x8D643C)
    private static let woodDark = VoxelCell(hex: 0x5C3F28)
    private static let roofRed = VoxelCell(hex: 0xB32A36)
    private static let roofRedLight = VoxelCell(hex: 0xD2444E)
    private static let roofRedDark = VoxelCell(hex: 0x821B25)
    private static let roofGreen = VoxelCell(hex: 0x4E8266)
    private static let roofGreenLight = VoxelCell(hex: 0x6CA482)
    private static let roofBlue = VoxelCell(hex: 0x355F72)
    private static let roofBlueLight = VoxelCell(hex: 0x4F8299)
    private static let plaster = VoxelCell(hex: 0xF7EDD7)
    private static let plasterShade = VoxelCell(hex: 0xE6D7BC)
    private static let tentCream = VoxelCell(hex: 0xFBF3E2)
    private static let tentRed = VoxelCell(hex: 0xBA323E)
    private static let glowWarm = VoxelCell(hex: 0xFFE598, material: .emissive)
    private static let glowCyan = VoxelCell(hex: 0x9AE4EC, material: .emissive)
    private static let glowCyanBright = VoxelCell(hex: 0xDCFAFC, material: .emissive)
    private static let glowMagenta = VoxelCell(hex: 0xEC8EB0, material: .emissive)
    private static let glowFire = VoxelCell(hex: 0xFFAE4C, material: .emissive)
    private static let glowFireCore = VoxelCell(hex: 0xFFF3C8, material: .emissive)
    private static let cloudWhite = VoxelCell(hex: 0xFBF6EB)
    private static let cloudShade = VoxelCell(hex: 0xD8E1EB)

    private static let staticCacheLock = NSLock()
    private static var heroMeshCache: [String: VoxelMeshData] = [:]
    private static var treeMeshCache: [VoxelTreeKind: VoxelMeshData] = [:]
    private static var floraMeshCache: [VoxelFloraKind: VoxelMeshData] = [:]
    private static var tuftMeshCache: [Int: VoxelMeshData] = [:]

    // MARK: 1. 3× Storybook Micro-Voxel Hero Figurine (54×42×66, voxelScale 1/3, 100% RIGGED — ZERO cube flattening!)

    static func buildSculptedHero(style: VoxelHeroStyle) -> VoxelMeshData {
        let cKey = "\(style.archetype.rawValue)|\(style.bodyHex)|\(style.capeHex)|\(style.hairHex)|\(style.skinHex)|\(style.accentHex)|\(style.weaponHex)|\(style.shieldHex ?? 0)|\(style.star)|w\(style.weaponShape.rawValue)-\(style.weaponTheme.rawValue)-\(style.weaponRarity)-\(style.weaponForge)|a\(style.armorStyle.rawValue)-\(style.armorTheme.rawValue)-\(style.armorRarity)|c\(style.accessoryStyle.rawValue)-\(style.accessoryTheme.rawValue)-\(style.accessoryRarity)|s\(style.activeSetTheme?.rawValue ?? -1)"
        staticCacheLock.lock()
        if let hit = heroMeshCache[cKey] {
            staticCacheLock.unlock()
            return hit
        }
        staticCacheLock.unlock()

        var g = VoxelGrid(sizeX: 54, sizeY: 42, sizeZ: 66)
        // Luminous sunlit storybook velvet oil pigments (keeps Red/Blue/Green/Yellow rich & vibrant!)
        let hasArmorTheme = style.armorTheme != .neutral
        let aPal = style.armorTheme.palette
        let wPal = style.weaponTheme.palette
        let cPal = style.accessoryTheme.palette
        let setPal = (style.activeSetTheme ?? style.effectiveTheme).palette

        let hBody = PainterlyRamp.harmonizeStorybookHex(style.bodyHex, warmShift: 0.08, desaturate: 0.08)
        let hCape = hasArmorTheme
            ? PainterlyRamp.harmonizeStorybookHex(aPal.primary, warmShift: 0.08, desaturate: 0.14)
            : PainterlyRamp.harmonizeStorybookHex(style.capeHex, warmShift: 0.08, desaturate: 0.10)
        let hAccent = PainterlyRamp.harmonizeStorybookHex(style.accentHex, warmShift: 0.10, desaturate: 0.08)
        let hHair = PainterlyRamp.harmonizeStorybookHex(style.hairHex, warmShift: 0.08, desaturate: 0.10)
        let tunic = VoxelCell(hex: hBody)
        let tunicRamp = PainterlyRamp([tunic.shaded(factor: 0.72).hexValue, hBody, tunic.shaded(factor: 1.18).hexValue])
        let cape = VoxelCell(hex: hCape)
        let capeRamp = PainterlyRamp([cape.shaded(factor: 0.68).hexValue, hCape, cape.shaded(factor: 1.16).hexValue])
        let hair = VoxelCell(hex: hHair)
        let hairRamp = PainterlyRamp([hair.shaded(factor: 0.74).hexValue, hHair, hair.shaded(factor: 1.20).hexValue])
        let skin = VoxelCell(hex: PainterlyRamp.harmonizeStorybookHex(style.skinHex, warmShift: 0.10, desaturate: 0.16))
        let skinBlush = VoxelCell(hex: 0xDFABA0)
        let bootRamp = PainterlyRamp([0x3A2A20, 0x523B2B, 0x6E513A])
        let belt = VoxelCell(hex: 0x63452C)
        let accent = VoxelCell(hex: hAccent, material: (style.archetype == .knight || style.archetype == .paladin || style.armorRarity >= 3) ? .metal : .solid)
        let eye = VoxelCell(hex: 0x262330)
        let glint = VoxelCell(hex: 0xF5EFE6)
        let brass = VoxelCell(hex: hasArmorTheme ? aPal.accent : 0xD4AF5A, material: .metal)
        let armorTrim = VoxelCell(hex: hasArmorTheme ? aPal.primary : hBody, material: (style.armorStyle == .dragonPlate || style.armorStyle == .seraphPlate || style.armorRarity >= 3) ? .metal : .solid)
        let armorGem = VoxelCell(hex: hasArmorTheme ? aPal.gem : setPal.gem, material: .emissive)
        let wMetalBase = VoxelCell(hex: style.weaponTheme != .neutral ? wPal.primary : 0xAAB7C4)
        let steelRamp = style.weaponTheme != .neutral
            ? PainterlyRamp([wMetalBase.shaded(factor: 0.68).hexValue, wMetalBase.hexValue, wMetalBase.shaded(factor: 1.22).hexValue, 0xECEFE8])
            : PainterlyRamp([0x7F8D9C, 0xAAB7C4, 0xD2DBE0, 0xECEFE8])
        let wTrim = VoxelCell(hex: style.weaponTheme != .neutral ? wPal.accent : 0xD4AF5A, material: .metal)
        let wGem = VoxelCell(hex: style.weaponTheme != .neutral ? wPal.gem : style.weaponHex, material: .emissive)
        let wCrystal = VoxelCell(hex: style.weaponTheme != .neutral ? wPal.gem : style.weaponHex, material: .crystal)
        let cGem = VoxelCell(hex: style.accessoryTheme != .neutral ? cPal.gem : setPal.gem, material: .emissive)
        let cMetal = VoxelCell(hex: style.accessoryTheme != .neutral ? cPal.accent : 0xE6C364, material: .metal)
        let showRune = (style.star >= 2 || style.weaponForge >= 1 || style.weaponRarity >= 3)

        // Exact 3.0× Mode 2 pivots: hip (27±6, 21, 15), waist (27, 21, 15.6), shoulder (27±12, 19.5, 29.4), head (27, 21, 36), cape (27, 27.6, 33)
        // Tapered boots & greaves (z 0...14) + optional winged boots accessory!
        for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
            g.withBone(lb) { g in
                g.fillSweptCurve(points: [SIMD3(27 + sx * 6.0, 21.0, 15.5), SIMD3(27 + sx * 6.2, 20.6, 8.0), SIMD3(27 + sx * 6.0, 20.2, 1.8)], radii: [3.2, 3.0, 2.8]) { x, y, z, t in
                    t > 0.42 ? bootRamp.sample(tone: 0.35 + t * 0.4, x: x, y: y, z: z, seed: 2)
                             : tunicRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 3)
                }
                g.fillRotatedEllipsoid(center: SIMD3(27 + sx * 6.0, 18.0, 1.8), radii: SIMD3(2.8, 3.8, 1.8)) { x, y, z, _ in
                    bootRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 4)
                }
                if style.accessoryStyle == .boots {
                    // Winged swift-boot ankle crests!
                    g.fillSpireBlade(from: SIMD3(27 + sx * 8.4, 21.0, 4.2), to: SIMD3(27 + sx * 12.2, 24.4, 8.0), widthVec: SIMD3(0, 1, 0), thickness: 0.75, rStart: 1.5, rEnd: 0.35) { _, _, _, t, _ in
                        t > 0.65 ? cGem : cMetal
                    }
                }
                if style.armorStyle == .dragonPlate || style.armorStyle == .seraphPlate {
                    g.fillBox(xRange: Int(27 + sx * 6.0 - 2)...Int(27 + sx * 6.0 + 2), yRange: 17...19, zRange: 6...10, armorTrim)
                }
            }
        }

        // Sculpted cuirass/tunic with equipped armor overlay, set chest gem, antique-brass brocade trim & quiver
        g.withBone(.torso) { g in
            g.fillRotatedEllipsoid(center: SIMD3(27, 21.0, 24.8), radii: SIMD3(8.6, 6.2, 9.6)) { x, y, z, _ in
                if z >= 15 && z <= 18 { return belt }
                if z >= 31 { return VoxelCell(hex: 0xDDD6C6) }
                if hasArmorTheme && style.armorStyle != .defaultForClass && z >= 21 && z <= 30 {
                    return (z == 21 || z == 30) ? brass : armorTrim
                }
                return tunicRamp.sample(tone: 0.45 + Float(z - 16) * 0.025, x: x, y: y, z: z, seed: 5)
            }
            g.fillBox(xRange: 25...29, yRange: 14...15, zRange: 15...18, brass)
            if style.armorStyle == .dragonPlate || style.armorStyle == .seraphPlate || style.archetype == .paladin || style.archetype == .knight {
                g.fillSpireBlade(from: SIMD3(27, 14.5, 20), to: SIMD3(27, 14.5, 31), widthVec: SIMD3(1, 0, 0), thickness: 1.0, rStart: 3.0, rEnd: 1.2) { _, _, _, _, _ in brass }
                g.fillRotatedEllipsoid(center: SIMD3(27, 14.2, 26.5), radii: SIMD3(2.2, 1.0, 2.2)) { _, _, _, _ in hasArmorTheme ? armorGem : accent }
            } else if style.archetype == .mage || style.armorStyle == .robe {
                g.fillSphere(cx: 27, cy: 14.4, cz: 27.0, rx: 2.0, ry: 1.2, rz: 2.2) { _, _, _, _ in hasArmorTheme ? armorGem : glowCyan }
                g.fillCapsule(from: SIMD3(19, 15.6, 18.0), to: SIMD3(35, 15.6, 18.0), rStart: 1.0, rEnd: 1.0) { _, _, _, _ in brass }
            } else {
                g.fillCapsule(from: SIMD3(20, 15.2, 30.0), to: SIMD3(34, 15.2, 19.0), rStart: 1.2, rEnd: 1.2) { _, _, _, _ in belt }
                g.fillCapsule(from: SIMD3(32, 30, 22), to: SIMD3(36, 32, 41), rStart: 2.6, rEnd: 2.6) { _, _, _, _ in belt }
                g.fillSphere(cx: 35, cy: 32, cz: 42.5, rx: 1.4, ry: 1.4, rz: 2.0) { _, _, _, _ in marbleLight }
                g.fillSphere(cx: 37, cy: 31, cz: 42.0, rx: 1.4, ry: 1.4, rz: 2.0) { _, _, _, _ in roofRed }
            }
            if style.accessoryStyle == .amulet {
                // Gleaming chest amulet medallion on braided chain
                g.fillCapsule(from: SIMD3(22.5, 14.6, 31.2), to: SIMD3(27, 13.7, 25.0), rStart: 0.45, rEnd: 0.45) { _, _, _, _ in cMetal }
                g.fillCapsule(from: SIMD3(31.5, 14.6, 31.2), to: SIMD3(27, 13.7, 25.0), rStart: 0.45, rEnd: 0.45) { _, _, _, _ in cMetal }
                g.fillSphere(cx: 27, cy: 13.2, cz: 24.4, rx: 1.9, ry: 1.1, rz: 2.1) { _, _, _, _ in cGem }
            }
            if style.armorStyle == .wildwoodLeaf {
                for sx in [-1.0 as Float, 1.0] {
                    g.fillSpireBlade(from: SIMD3(27 + sx * 4.5, 14.5, 29.0), to: SIMD3(27 + sx * 9.5, 15.8, 25.5), widthVec: SIMD3(0, 1, 0), thickness: 0.75, rStart: 2.0, rEnd: 0.4) { _, _, _, _, _ in
                        VoxelCell(hex: aPal.primary, material: .foliage)
                    }
                }
            }
            if style.star >= 4 || style.activeSetTheme != nil {
                // Compact gilded dorsal star-mantle / mini-wing crest behind shoulders (tight to back y=26..31)
                let starGem: VoxelCell = style.activeSetTheme != nil ? VoxelCell(hex: setPal.gem, material: .emissive)
                    : ((style.archetype == .mage) ? glowCyanBright : (style.archetype == .ranger ? VoxelCell(hex: 0x9CF8C8, material: .emissive) : glowWarm))
                let crestMat = style.armorStyle == .dragonPlate ? armorTrim : brass
                for sx in [-1.0 as Float, 1.0] {
                    g.fillSpireBlade(from: SIMD3(27 + sx * 4.2, 27.6, 30.5), to: SIMD3(27 + sx * 13.4, 30.8, 38.2), widthVec: SIMD3(0, 1, 0), thickness: 0.9, rStart: 2.5, rEnd: 0.45) { _, _, _, t, _ in
                        t > 0.70 ? starGem : crestMat
                    }
                    g.fillSpireBlade(from: SIMD3(27 + sx * 4.8, 28.0, 27.8), to: SIMD3(27 + sx * 11.2, 30.6, 32.4), widthVec: SIMD3(0, 1, 0), thickness: 0.8, rStart: 1.8, rEnd: 0.4) { _, _, _, _, _ in crestMat }
                }
                g.fillSphere(cx: 27, cy: 27.8, cz: 31.5, rx: 1.6, ry: 1.2, rz: 1.6) { _, _, _, _ in starGem }
            }
        }

        // Flowing curved storybook cape with equipped armor theme trim (.cape)
        g.withBone(.cape) { g in
            let capeTrimGlow: VoxelCell = hasArmorTheme ? armorGem
                : ((style.archetype == .mage) ? glowCyanBright : (style.archetype == .ranger ? VoxelCell(hex: 0x9CF8C8, material: .emissive) : glowWarm))
            let flareW: Float = style.armorStyle == .cloak ? 10.5 : 9.0
            g.fillTrianglePlate(a: SIMD3(27 - flareW, 27.5, 33), b: SIMD3(27 + flareW, 27.5, 33), c: SIMD3(27, 36.5, 5), thickness: 1.5) { x, y, z, _, v in
                if (style.star >= 3 || style.armorRarity >= 3) && v > 0.76 && v <= 0.85 && abs(x - 27) <= 3 { return capeTrimGlow }
                return v > 0.84 ? brass : capeRamp.sample(tone: 0.72 - v * 0.42, x: x, y: y, z: z, seed: 6)
            }
            if style.star >= 3 || style.armorRarity >= 3 {
                g.fillSphere(cx: 27, cy: 33.4, cz: 15.0, rx: 1.6, ry: 0.9, rz: 1.6) { _, _, _, _ in brass }
                g.fillSphere(cx: 27, cy: 34.0, cz: 15.0, rx: 0.9, ry: 0.8, rz: 0.9) { _, _, _, _ in capeTrimGlow }
            }
            g.fillTrianglePlate(a: SIMD3(16, 28, 30), b: SIMD3(24, 28, 30), c: SIMD3(13, 36, 9), thickness: 1.2) { x, y, z, _, v in
                ((style.star >= 3 || hasArmorTheme) && v > 0.82) ? brass : capeRamp.sample(tone: 0.58 - v * 0.35, x: x, y: y, z: z, seed: 7)
            }
            g.fillTrianglePlate(a: SIMD3(30, 28, 30), b: SIMD3(38, 28, 30), c: SIMD3(41, 36, 9), thickness: 1.2) { x, y, z, _, v in
                ((style.star >= 3 || hasArmorTheme) && v > 0.82) ? brass : capeRamp.sample(tone: 0.58 - v * 0.35, x: x, y: y, z: z, seed: 8)
            }
        }

        // Left arm + themed pauldron + sculpted heraldic shield / offhand dagger (.leftArm)
        g.withBone(.leftArm) { g in
            let pRad: SIMD3<Float> = (style.armorStyle == .dragonPlate || style.armorStyle == .seraphPlate)
                ? SIMD3(4.9, 5.0, 4.4)
                : SIMD3(4.2, 4.4, 3.8)
            g.fillRotatedEllipsoid(center: SIMD3(14.6, 20.5, 29.8), radii: pRad, rotY: -0.25) { _, _, _, _ in
                style.armorStyle == .wildwoodLeaf ? VoxelCell(hex: aPal.primary, material: .foliage)
                    : (style.archetype == .mage && style.armorStyle != .plate ? cape : brass)
            }
            if style.star >= 3 || style.armorStyle == .dragonPlate || style.armorStyle == .seraphPlate {
                let pGlow: VoxelCell = hasArmorTheme ? armorGem
                    : ((style.archetype == .mage) ? glowCyanBright : (style.archetype == .ranger ? VoxelCell(hex: 0x9CF8C8, material: .emissive) : glowWarm))
                g.fillSpireBlade(from: SIMD3(12.2, 20.5, 32.0), to: SIMD3(6.8, 21.8, 37.8), widthVec: SIMD3(0, 1, 0), thickness: 0.88, rStart: 2.0, rEnd: 0.35) { _, _, _, t, _ in
                    t > 0.70 ? pGlow : (style.armorStyle == .dragonPlate ? armorTrim : brass)
                }
            }
            g.fillSweptCurve(points: [SIMD3(14.8, 20.2, 28.0), SIMD3(12.8, 19.6, 22.0), SIMD3(13.2, 18.8, 18.5)], radii: [2.8, 2.5, 2.2]) { x, y, z, t in
                t > 0.75 ? skin : tunicRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 9)
            }
            if style.weaponShape == .dagger {
                // Off-hand twinblade dagger matching main hand!
                g.fillCapsule(from: SIMD3(12.6, 15.0, 17.0), to: SIMD3(12.6, 15.0, 21.0), rStart: 0.8, rEnd: 0.8) { _, _, _, _ in belt }
                g.fillSpireBlade(from: SIMD3(12.6, 14.8, 21.5), to: SIMD3(12.0, 9.2, 34.5), widthVec: SIMD3(0, -1, 0), thickness: 0.95, rStart: 1.9, rEnd: 0.35) { x, y, z, t, e in
                    (showRune && e < 0.25 && t > 0.18 && t < 0.82) ? wGem : steelRamp.sample(tone: 0.40 + e * 0.50, x: x, y: y, z: z, seed: 29, material: .metal)
                }
            } else if (style.archetype == .knight || style.archetype == .paladin), let sHex = style.shieldHex {
                let hs = PainterlyRamp.harmonizeStorybookHex(sHex, warmShift: 0.12, desaturate: 0.22)
                let sMain = VoxelCell(hex: hs, material: style.armorRarity >= 3 ? .metal : .solid)
                let zLow: Float = style.archetype == .paladin ? 12.0 : 15.0
                g.fillBox(xRange: 7...9, yRange: 13...24, zRange: Int(zLow + 6)...32) { _, y, z in
                    (y == 13 || y == 24 || z == 32) ? brass : sMain
                }
                g.fillTrianglePlate(a: SIMD3(8.0, 13.0, zLow + 6.5), b: SIMD3(8.0, 24.0, zLow + 6.5), c: SIMD3(8.0, 18.5, zLow), thickness: 1.55) { _, _, _, u, v in
                    (u < 0.14 || v < 0.14 || u + v > 0.86) ? brass : sMain
                }
                g.fillSphere(cx: 6.4, cy: 18.5, cz: 25.5, rx: 1.0, ry: 2.2, rz: 2.4) { _, _, _, _ in (style.archetype == .paladin || style.star >= 3 || hasArmorTheme) ? armorGem : brass }
            }
        }

        // Right arm + themed pauldron + actual EQUIPPED weapon sculpture (.rightArm, blade edge along -Y!)
        g.withBone(.rightArm) { g in
            let pRad: SIMD3<Float> = (style.armorStyle == .dragonPlate || style.armorStyle == .seraphPlate)
                ? SIMD3(4.9, 5.0, 4.4)
                : SIMD3(4.2, 4.4, 3.8)
            g.fillRotatedEllipsoid(center: SIMD3(39.4, 20.5, 29.8), radii: pRad, rotY: 0.25) { _, _, _, _ in
                style.armorStyle == .wildwoodLeaf ? VoxelCell(hex: aPal.primary, material: .foliage)
                    : (style.archetype == .mage && style.armorStyle != .plate ? cape : brass)
            }
            if style.star >= 3 || style.armorStyle == .dragonPlate || style.armorStyle == .seraphPlate {
                let pGlow: VoxelCell = hasArmorTheme ? armorGem
                    : ((style.archetype == .mage) ? glowCyanBright : (style.archetype == .ranger ? VoxelCell(hex: 0x9CF8C8, material: .emissive) : glowWarm))
                g.fillSpireBlade(from: SIMD3(41.8, 20.5, 32.0), to: SIMD3(47.2, 21.8, 37.8), widthVec: SIMD3(0, 1, 0), thickness: 0.88, rStart: 2.0, rEnd: 0.35) { _, _, _, t, _ in
                    t > 0.70 ? pGlow : (style.armorStyle == .dragonPlate ? armorTrim : brass)
                }
            }
            g.fillSweptCurve(points: [SIMD3(39.2, 20.2, 28.0), SIMD3(41.2, 19.6, 22.0), SIMD3(41.0, 18.0, 19.5)], radii: [2.8, 2.5, 2.2]) { x, y, z, t in
                t > 0.75 ? skin : tunicRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 10)
            }
            if style.accessoryStyle == .ring {
                // Glowing enchanted signet ring wrapping the weapon gauntlet!
                g.fillRotatedEllipsoid(center: SIMD3(41.2, 18.0, 19.4), radii: SIMD3(2.8, 2.8, 0.9)) { _, _, _, _ in cMetal }
                g.fillSphere(cx: 43.2, cy: 16.0, cz: 19.4, rx: 1.15, ry: 1.15, rz: 1.15) { _, _, _, _ in cGem }
            }

            let resolvedWeapon: VoxelHeroWeaponVisual = {
                if style.weaponShape != .defaultForClass { return style.weaponShape }
                switch style.archetype {
                case .mage: return .staff
                case .ranger: return .bow
                case .paladin: return .greatsword
                case .knight: return .sword
                }
            }()

            switch resolvedWeapon {
            case .staff:
                g.fillSweptCurve(points: [SIMD3(42.5, 13.0, 6.0), SIMD3(42.8, 12.8, 30.0), SIMD3(42.5, 12.5, 49.0)], radii: [1.3, 1.2, 1.05]) { _, _, _, t in
                    t > 0.78 ? wTrim : woodMid
                }
                g.fillRotatedEllipsoid(center: SIMD3(42.5, 12.5, 50.2), radii: SIMD3(3.6, 3.6, 1.2)) { _, _, _, _ in wTrim }
                g.fillSphere(cx: 42.5, cy: 12.5, cz: 54.4, rx: 3.4, ry: 3.4, rz: 3.8) { _, _, _, d in d > 0.72 ? wCrystal : wGem }
                if style.star >= 2 || style.weaponForge >= 1 || style.weaponRarity >= 3 {
                    g.fillSphere(cx: 38.8, cy: 12.5, cz: 52.0, rx: 1.15, ry: 1.15, rz: 1.35) { _, _, _, _ in wGem }
                    g.fillSphere(cx: 46.2, cy: 12.5, cz: 52.0, rx: 1.15, ry: 1.15, rz: 1.35) { _, _, _, _ in wGem }
                }
            case .codex:
                // Floating grimoire codex hovering off the right hand!
                g.fillBox(xRange: 39...46, yRange: 10...15, zRange: 25...36) { x, y, z in
                    if x == 39 || x == 46 || z == 25 || z == 36 { return wTrim }
                    return y <= 11 ? VoxelCell(hex: 0xF4ECDC) : VoxelCell(hex: style.weaponTheme != .neutral ? wPal.primary : 0x5A3F8C)
                }
                g.fillSphere(cx: 42.5, cy: 9.6, cz: 30.5, rx: 1.9, ry: 0.9, rz: 2.2) { _, _, _, _ in wGem }
                g.fillRotatedEllipsoid(center: SIMD3(42.5, 12.5, 39.2), radii: SIMD3(4.5, 3.2, 0.75)) { _, _, _, _ in wGem }
            case .bow:
                let bowWood = VoxelCell(hex: style.weaponTheme != .neutral ? wPal.primary : 0x9C6838)
                g.fillSweptCurve(points: [SIMD3(42.5, 14.0, 12.0), SIMD3(42.5, 8.0, 20.0), SIMD3(42.5, 9.5, 26.0), SIMD3(42.5, 8.0, 32.0), SIMD3(42.5, 14.0, 40.0)], radii: [0.95, 1.3, 1.4, 1.3, 0.95]) { _, _, _, t in
                    if showRune && (t < 0.14 || t > 0.86) { return wGem }
                    return (t < 0.16 || t > 0.84) ? wTrim : bowWood
                }
                g.fillCapsule(from: SIMD3(42.5, 14.0, 12.5), to: SIMD3(42.5, 14.0, 39.5), rStart: 0.4, rEnd: 0.4) { _, _, _, _ in marbleLight }
                g.fillCapsule(from: SIMD3(42.5, 14.0, 26.0), to: SIMD3(42.5, 2.0, 26.0), rStart: 0.55, rEnd: 0.5) { _, _, _, _ in marbleLight }
                g.fillSpireBlade(from: SIMD3(42.5, 3.2, 26.0), to: SIMD3(42.5, 0.4, 26.0), widthVec: SIMD3(0, 0, 1), thickness: 0.65, rStart: 1.5, rEnd: 0.35) { _, _, _, _, _ in
                    showRune ? wGem : steelRamp.sample(tone: 0.8, x: 0, y: 0, z: 0, seed: 11, material: .metal)
                }
            case .crossbow:
                g.fillBox(xRange: 41...44, yRange: 6...17, zRange: 19...22) { _, y, _ in y <= 8 ? wTrim : woodMid }
                g.fillCapsule(from: SIMD3(35.0, 8.0, 20.5), to: SIMD3(50.0, 8.0, 20.5), rStart: 0.95, rEnd: 0.95) { x, _, _, _ in
                    (x <= 36 || x >= 49) ? wGem : wTrim
                }
                g.fillCapsule(from: SIMD3(42.5, 16.0, 22.0), to: SIMD3(42.5, 2.0, 22.0), rStart: 0.5, rEnd: 0.45) { _, _, _, _ in wGem }
            case .axe:
                g.fillCapsule(from: SIMD3(42.5, 13.0, 10.0), to: SIMD3(42.5, 12.2, 50.0), rStart: 1.15, rEnd: 1.05) { _, _, _, t in
                    (t < 0.14 || t > 0.84) ? wTrim : woodMid
                }
                // Heavy forward-curving crescent axe blade (-Y edge!)
                g.fillSpireBlade(from: SIMD3(42.5, 12.0, 44.5), to: SIMD3(42.5, 2.2, 46.5), widthVec: SIMD3(0, 0, 1), thickness: 1.35, rStart: 4.5, rEnd: 7.4) { x, y, z, t, e in
                    if showRune && t > 0.35 && t < 0.65 && e < 0.32 { return wGem }
                    return t > 0.78 ? VoxelCell(hex: 0xECEFE8, material: .metal) : steelRamp.sample(tone: 0.42 + t * 0.42, x: x, y: y, z: z, seed: 31, material: .metal)
                }
                g.fillSphere(cx: 42.5, cy: 12.0, cz: 45.0, rx: 2.0, ry: 2.0, rz: 2.0) { _, _, _, _ in wGem }
            case .hammer:
                g.fillCapsule(from: SIMD3(42.5, 13.0, 9.0), to: SIMD3(42.5, 12.4, 46.0), rStart: 1.2, rEnd: 1.1) { _, _, _, t in
                    t < 0.18 ? wTrim : woodMid
                }
                g.fillBox(xRange: 39...46, yRange: 4...19, zRange: 42...50) { x, y, z in
                    if y == 4 || y == 19 || z == 42 || z == 50 { return wTrim }
                    if (x == 39 || x == 46) && y >= 10 && y <= 13 && z >= 45 && z <= 47 { return wGem }
                    return steelRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 32, material: .metal)
                }
            case .spear:
                g.fillCapsule(from: SIMD3(42.5, 13.2, 4.0), to: SIMD3(42.5, 12.0, 48.0), rStart: 0.95, rEnd: 0.9) { _, _, _, t in
                    t > 0.85 ? wTrim : woodMid
                }
                g.fillRotatedEllipsoid(center: SIMD3(42.5, 12.0, 47.0), radii: SIMD3(2.2, 2.2, 1.2)) { _, _, _, _ in wTrim }
                g.fillSpireBlade(from: SIMD3(42.5, 12.0, 48.2), to: SIMD3(42.5, 11.4, 62.5), widthVec: SIMD3(0, -1, 0), thickness: 1.05, rStart: 2.6, rEnd: 0.35) { x, y, z, t, e in
                    if showRune && e < 0.25 && t > 0.15 && t < 0.78 { return wGem }
                    return steelRamp.sample(tone: 0.45 + e * 0.45 + t * 0.10, x: x, y: y, z: z, seed: 33, material: .metal)
                }
            case .dagger:
                g.fillCapsule(from: SIMD3(42.5, 13.0, 16.0), to: SIMD3(42.5, 13.0, 21.0), rStart: 0.85, rEnd: 0.85) { _, _, _, _ in belt }
                g.fillCapsule(from: SIMD3(42.5, 9.5, 21.5), to: SIMD3(42.5, 16.5, 21.5), rStart: 1.0, rEnd: 1.0) { _, _, _, _ in wTrim }
                g.fillSpireBlade(from: SIMD3(42.5, 12.8, 22.0), to: SIMD3(42.5, 9.0, 39.5), widthVec: SIMD3(0, -1, 0), thickness: 1.05, rStart: 2.3, rEnd: 0.35) { x, y, z, t, e in
                    if showRune && e < 0.25 && t > 0.16 && t < 0.82 { return wGem }
                    return steelRamp.sample(tone: 0.40 + e * 0.50, x: x, y: y, z: z, seed: 34, material: .metal)
                }
            case .sword, .greatsword, .defaultForClass:
                let isGreat = (resolvedWeapon == .greatsword)
                g.fillCapsule(from: SIMD3(42.5, 13.0, 14.0), to: SIMD3(42.5, 13.0, 21.5), rStart: isGreat ? 1.05 : 0.9, rEnd: isGreat ? 1.05 : 0.9) { _, _, _, _ in belt }
                g.fillCapsule(from: SIMD3(42.5, isGreat ? 6.0 : 8.0, 22.2), to: SIMD3(42.5, isGreat ? 20.0 : 18.0, 22.2), rStart: isGreat ? 1.4 : 1.15, rEnd: isGreat ? 1.4 : 1.15) { _, _, _, _ in wTrim }
                if showRune || isGreat {
                    g.fillSphere(cx: 42.5, cy: 13.0, cz: 22.2, rx: 1.35, ry: 1.35, rz: 1.35) { _, _, _, _ in wGem }
                }
                g.fillSpireBlade(from: SIMD3(42.5, 12.8, 23.0), to: SIMD3(42.5, isGreat ? 10.4 : 11.2, isGreat ? 58.0 : 53.0), widthVec: SIMD3(0, -1, 0), thickness: isGreat ? 1.45 : 1.25, rStart: isGreat ? 3.8 : 2.9, rEnd: 0.45) { x, y, z, t, e in
                    if showRune && e < 0.25 && t > 0.12 && t < 0.84 { return wGem }
                    if (style.weaponForge >= 2 || style.weaponRarity >= 4 || style.star >= 3) && e > 0.72 { return wCrystal }
                    return steelRamp.sample(tone: 0.36 + e * 0.54 + t * 0.12, x: x, y: y, z: z, seed: 12, material: .metal)
                }
            }
            // Forge-level glowing runic studs floating softly near the weapon hilt when forged +1..+5
            if style.weaponForge >= 1 {
                let studCount = min(3, max(1, (style.weaponForge + 1) / 2))
                for sIdx in 0..<studCount {
                    g.fillSphere(cx: 42.5, cy: 13.0, cz: 25.0 + Float(sIdx) * 4.2, rx: 0.8, ry: 0.8, rz: 0.8) { _, _, _, _ in wGem }
                }
            }
        }

        // Sculpted porcelain-warm storybook miniature head, layered hair curls, headgear & crown/halo accessories (.head)
        g.withBone(.head) { g in
            g.fillRotatedEllipsoid(center: SIMD3(27, 20.5, 44.0), radii: SIMD3(10.8, 9.6, 9.4)) { _, _, _, _ in skin }
            g.fillSphere(cx: 19.8, cy: 12.2, cz: 40.5, rx: 1.6, ry: 0.9, rz: 1.2) { _, _, _, _ in skinBlush }
            g.fillSphere(cx: 34.2, cy: 12.2, cz: 40.5, rx: 1.6, ry: 0.9, rz: 1.2) { _, _, _, _ in skinBlush }
            for ex in [22.0 as Float, 32.0] {
                g.fillBox(xRange: Int(ex - 1)...Int(ex + 1), yRange: 11...12, zRange: 42...45, eye)
                g.set(Int(ex - 1), 11, 45, glint)
            }
            g.fillRotatedEllipsoid(center: SIMD3(27, 22.8, 46.8), radii: SIMD3(12.2, 10.6, 8.6)) { x, y, z, _ in
                if y < 14 && z < 49 { return nil }
                return hairRamp.sample(tone: 0.45 + Float(z - 40) * 0.035, x: x, y: y, z: z, seed: 14)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(27 + sx * 10.5, 19.5, 49.0), SIMD3(27 + sx * 11.8, 18.8, 41.0), SIMD3(27 + sx * 11.2, 20.0, 35.0)], radii: [2.8, 2.4, 1.6]) { x, y, z, t in
                    hairRamp.sample(tone: 0.55 - t * 0.2, x: x, y: y, z: z, seed: 15)
                }
            }
            switch style.archetype {
            case .mage:
                g.fillRotatedEllipsoid(center: SIMD3(27, 21.5, 51.8), radii: SIMD3(18.5, 16.5, 2.2), rotX: -0.10) { x, y, z, _ in
                    if (style.star >= 3 || style.armorRarity >= 3) && (x <= 12 || x >= 42) && z >= 52 { return brass }
                    return capeRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 16)
                }
                g.fillRotatedEllipsoid(center: SIMD3(27, 21.5, 53.8), radii: SIMD3(11.0, 10.5, 2.2)) { _, _, _, _ in brass }
                if style.star >= 3 || hasArmorTheme {
                    g.fillSphere(cx: 27, cy: 11.4, cz: 54.0, rx: 1.8, ry: 1.1, rz: 1.8) { _, _, _, _ in hasArmorTheme ? armorGem : glowCyanBright }
                }
                g.fillSweptCurve(points: [SIMD3(27, 21.5, 53.8), SIMD3(27, 23.0, 60.0), SIMD3(29, 27.5, 64.0)], radii: [9.8, 5.4, 1.4]) { x, y, z, t in
                    capeRamp.sample(tone: 0.45 + t * 0.4, x: x, y: y, z: z, seed: 17)
                }
            case .paladin:
                g.fillRotatedEllipsoid(center: SIMD3(27, 19.8, 52.0), radii: SIMD3(11.6, 10.2, 2.6)) { _, _, _, _ in brass }
                g.fillSphere(cx: 27, cy: 10.5, cz: 52.5, rx: 1.8, ry: 1.2, rz: 1.8) { _, _, _, _ in hasArmorTheme ? armorGem : glowCyanBright }
                let wingTipZ: Float = style.star >= 3 ? 64.0 : 61.5
                let wingTipX: Float = style.star >= 3 ? 18.2 : 16.8
                for sx in [-1.0 as Float, 1.0] {
                    g.fillSpireBlade(from: SIMD3(27 + sx * 10.8, 22.0, 52.5), to: SIMD3(27 + sx * wingTipX, 27.0, wingTipZ), widthVec: SIMD3(0, 1, 0), thickness: 1.2, rStart: 2.6, rEnd: 0.45) { _, _, _, t, _ in
                        (style.star >= 3 && t > 0.72) ? glowWarm : marbleLight
                    }
                }
            case .knight:
                let plumeR: Float = style.star >= 3 ? 3.8 : 3.2
                g.fillSweptCurve(points: [SIMD3(27, 15.0, 54.0), SIMD3(27, 22.0, style.star >= 3 ? 63.0 : 61.0), SIMD3(27, 32.5, 58.5)], radii: [3.0, plumeR, 1.5]) { x, y, z, t in
                    if style.star >= 3 && t > 0.75 { return glowWarm }
                    return capeRamp.sample(tone: 0.65 - t * 0.3, x: x, y: y, z: z, seed: 18)
                }
                g.fillRotatedEllipsoid(center: SIMD3(27, 20.0, 52.0), radii: SIMD3(11.4, 10.0, 2.2)) { _, _, _, _ in (style.star >= 3 || style.armorRarity >= 3) ? brass : steelRamp.sample(tone: 0.72, x: 0, y: 0, z: 0, seed: 19, material: .metal) }
            case .ranger:
                g.fillRotatedEllipsoid(center: SIMD3(27, 21.5, 52.2), radii: SIMD3(12.6, 11.4, 4.4), rotX: -0.14) { x, y, z, _ in
                    capeRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 20)
                }
                g.fillSpireBlade(from: SIMD3(37, 18, 53), to: SIMD3(44, 24, 62), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 2.4, rEnd: 0.4) { _, _, _, t, _ in t > 0.6 ? glowWarm : brass }
                if style.star >= 3 {
                    g.fillSpireBlade(from: SIMD3(17, 18, 53), to: SIMD3(10, 24, 62), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 2.2, rEnd: 0.4) { _, _, _, t, _ in t > 0.6 ? VoxelCell(hex: 0x9CF8C8, material: .emissive) : brass }
                }
            }

            if style.accessoryStyle == .crown || style.star >= 4 {
                let crownCol = style.accessoryStyle == .crown ? cMetal : brass
                let crownGem = style.accessoryStyle == .crown ? cGem : glowWarm
                g.fillRotatedEllipsoid(center: SIMD3(27, 20.2, 54.8), radii: SIMD3(11.4, 9.8, 1.35)) { x, _, _, _ in
                    (x % 4 == 0) ? crownGem : crownCol
                }
                g.fillSphere(cx: 27, cy: 10.6, cz: 57.0, rx: 1.6, ry: 1.2, rz: 1.8) { _, _, _, _ in crownGem }
                if style.star >= 4 {
                    g.fillSphere(cx: 20.5, cy: 13.0, cz: 61.5, rx: 1.5, ry: 1.5, rz: 1.5) { _, _, _, _ in crownGem }
                    g.fillSphere(cx: 33.5, cy: 13.0, cz: 61.5, rx: 1.5, ry: 1.5, rz: 1.5) { _, _, _, _ in crownGem }
                }
            }
            if style.accessoryStyle == .starHalo || style.accessoryStyle == .hourglass {
                // Floating celestial ring or miniature hourglass behind crown!
                for k in 0..<12 {
                    let ang = Float(k) / 12.0 * Float.pi * 2.0
                    let hx = 27.0 + cos(ang) * 10.5
                    let hz = 60.5 + sin(ang) * 3.2
                    g.fillSphere(cx: hx, cy: 25.5, cz: hz, rx: 0.9, ry: 0.9, rz: 0.9) { _, _, _, _ in k % 3 == 0 ? cGem : cMetal }
                }
                if style.accessoryStyle == .hourglass {
                    g.fillSphere(cx: 38.5, cy: 22.0, cz: 57.5, rx: 1.5, ry: 1.5, rz: 1.5) { _, _, _, _ in cGem }
                }
            }
        }

        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EBD8, coolShadowHex: 0x454563, strength: 0.28, mottle: 0.10, seed: 77)
        let built = VoxelMesher.mesh(g, originOffset: SIMD3(-27, -21, 0), voxelScale: 1.0 / 3.0)
        staticCacheLock.lock()
        heroMeshCache[cKey] = built
        staticCacheLock.unlock()
        return built
    }

    // MARK: 2. High-Detail Micro-Voxel Organic Battle Slime (34×34×30, voxelScale 0.40)

    static func buildSculptedSlime(hex: UInt32) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 34, sizeY: 34, sizeZ: 30)
        let body = VoxelCell(hex: hex).shaded(factor: 0.72)
        let deep = body.shaded(factor: 0.48)
        let rim = body.shaded(factor: 1.18)
        let coreGlow = VoxelCell(hex: 0xB0FBFF, material: .emissive)
        let crystalDark = VoxelCell(hex: 0x2B95CC, material: .crystal)
        let crystalHi = VoxelCell(hex: 0x62E6FF, material: .crystal)
        let jellyOuter = VoxelCell(hex: hex, alpha: 165, material: .translucent)
        let slitEye = VoxelCell(hex: 0xFFE642, material: .emissive)
        let eyeSocket = VoxelCell(hex: 0x0B1320)

        // Asymmetric splashing tidal wave crest body grounded cleanly at z=0
        g.fillRotatedEllipsoid(center: SIMD3(17.0, 17.5, 8.2), radii: SIMD3(12.2, 11.4, 9.6), rotX: -0.18) { x, y, z, d in
            if z < 0 { return nil }
            let waveShift = (Float(y) - 17.0) * 0.25
            let taper = 1.0 - max(0.0, (Float(z) - 6.0) / 16.0) * 0.40
            let rxy = hypot(Float(x) + 0.5 - 17.0, Float(y) + 0.5 - 17.5)
            if z > 6 && rxy > (12.4 + waveShift * 0.25) * taper { return nil }
            if z <= 1 { return deep }
            if d > 0.78 { return jellyOuter }
            return (z >= 11) ? rim : body
        }
        // Creeping dark gelatin tendrils radiating irregularly
        for i in 0..<7 {
            let a = Float(i) * (Float.pi * 2.0 / 7.0) + 0.15
            let len: Float = (i % 2 == 0) ? 14.8 : 13.0
            g.fillBezierTube(
                p0: SIMD3(17.0 + cos(a) * 7.2, 17.2 + sin(a) * 7.2, 4.2),
                p1: SIMD3(17.0 + cos(a + 0.18) * 11.8, 17.2 + sin(a + 0.18) * 11.6, 2.4),
                p2: SIMD3(17.0 + cos(a + 0.28) * len, 17.2 + sin(a + 0.28) * len, 0.9),
                r0: 2.5, r1: 0.95, steps: 9
            ) { _, _, _, t in t > 0.65 ? jellyOuter : deep }
        }
        // Floating faceted arcane crystal nucleus suspended inside translucent jelly
        g.fillSpireBlade(from: SIMD3(17.0, 17.0, 5.2), to: SIMD3(17.0, 17.0, 15.0), widthVec: SIMD3(1, 0, 0), thickness: 2.2, rStart: 2.6, rEnd: 0.5) { _, _, _, t, e in
            (t > 0.4 && t < 0.7 && e < 0.5) ? VoxelCell(hex: 0xFFFFFF, material: .emissive) : coreGlow
        }
        // Asymmetric erupting sharp crystalline dorsal arcane shards (swept back +Y!)
        g.fillSpireBlade(from: SIMD3(17.0, 18.2, 13.5), to: SIMD3(17.6, 25.0, 28.4), widthVec: SIMD3(1, 0, 0), thickness: 2.2, rStart: 3.4, rEnd: 0.4) { _, _, _, t, _ in t > 0.68 ? coreGlow : crystalHi }
        g.fillSpireBlade(from: SIMD3(11.4, 19.0, 12.2), to: SIMD3(5.4, 25.6, 23.6), widthVec: SIMD3(0.4, 1, 0), thickness: 1.8, rStart: 2.6, rEnd: 0.4) { _, _, _, t, _ in t > 0.72 ? crystalHi : crystalDark }
        g.fillSpireBlade(from: SIMD3(22.6, 18.8, 12.0), to: SIMD3(28.4, 24.8, 22.8), widthVec: SIMD3(-0.4, 1, 0), thickness: 1.7, rStart: 2.5, rEnd: 0.4) { _, _, _, t, _ in t > 0.72 ? crystalHi : crystalDark }
        g.fillSpireBlade(from: SIMD3(14.0, 20.8, 10.5), to: SIMD3(11.2, 27.6, 18.4), widthVec: SIMD3(1, 0, 0), thickness: 1.5, rStart: 2.0, rEnd: 0.4) { _, _, _, _, _ in crystalDark }
        g.fillSpireBlade(from: SIMD3(20.4, 20.8, 10.8), to: SIMD3(23.8, 27.4, 19.2), widthVec: SIMD3(1, 0, 0), thickness: 1.5, rStart: 2.0, rEnd: 0.4) { _, _, _, _, _ in crystalHi }
        // Recessed angular dark sockets + fierce glowing predator eyes (-Y)
        g.carveEllipsoid(center: SIMD3(17.0, 7.2, 9.5), radii: SIMD3(6.8, 2.2, 2.4))
        for sx in [-1.0 as Float, 1.0 as Float] {
            g.fillCapsule(from: SIMD3(17.0 + sx * 2.2, 7.0, 8.6), to: SIMD3(17.0 + sx * 6.8, 7.8, 10.8), rStart: 1.7, rEnd: 1.4) { _, _, _, _ in eyeSocket }
            g.fillSpireBlade(from: SIMD3(17.0 + sx * 2.4, 6.0, 8.8), to: SIMD3(17.0 + sx * 6.6, 6.8, 10.6), widthVec: SIMD3(0, 0, 1), thickness: 0.85, rStart: 0.85, rEnd: 0.35) { _, _, _, _, _ in slitEye }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-17, -17, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)
    }

    // MARK: 3. 2× Sculpted Trees (11 Biome Species) & Rich Undergrowth Flora (9 Species)

    private static func fHash(_ x: Int, _ y: Int, _ z: Int) -> Float {
        var h = UInt32(bitPattern: Int32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ z &* 2147483647))
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0xFFFF) / 65535.0
    }

    static func buildTree(kind: VoxelTreeKind) -> VoxelMeshData {
        staticCacheLock.lock()
        if let hit = treeMeshCache[kind] {
            staticCacheLock.unlock()
            return hit
        }
        staticCacheLock.unlock()

        let built: VoxelMeshData
        switch kind {
        case .ancientOak: built = buildAncientOak()
        case .birch: built = buildBirch()
        case .willow: built = buildWillow()
        case .wisteria: built = buildWisteria()
        case .cypress: built = buildCypress()
        case .alpinePine: built = buildAlpinePine()
        default: built = buildBroadleafTree(kind: kind)
        }
        staticCacheLock.lock()
        treeMeshCache[kind] = built
        staticCacheLock.unlock()
        return built
    }

    private static func buildAncientOak() -> VoxelMeshData {
        // 2× higher-res Iryliaworks ancient mossy oak: gnarled dark-umber trunk mottled with olive moss & sage/mint/cream clouds!
        var g = VoxelGrid(sizeX: 40, sizeY: 40, sizeZ: 48)
        let barkRamp = PainterlyRamp([0x2F231C, 0x483528, 0x664C37, 0x85664A, 0xA18260])
        let mossRamp = PainterlyRamp([0x40543B, 0x5C7552, 0x7E966C, 0xA6B58D])
        let leafRamp = PainterlyRamp([0x465E47, 0x62805F, 0x87A67E, 0xB3C79E, 0xDDE0C3])
        let blossom = PainterlyRamp([0xD49EA8, 0xEBC4C9, 0xF5EBE1])

        // Sprawling gnarled buttress roots
        for i in 0..<5 {
            let a = Float(i) / 5.0 * Float.pi * 2.0 + 0.25
            g.fillSweptCurve(
                points: [SIMD3(20 + cos(a) * 3.5, 20 + sin(a) * 3.5, 11), SIMD3(20 + cos(a) * 8.2, 20 + sin(a) * 8.2, 4.2), SIMD3(20 + cos(a) * 11.8, 20 + sin(a) * 11.8, 1.2)],
                radii: [3.2, 2.3, 1.2]
            ) { x, y, z, t in
                t > 0.62 ? mossRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 2, material: .foliage)
                         : barkRamp.sample(tone: 0.38 + t * 0.2, x: x, y: y, z: z, seed: 3)
            }
        }
        // Deeply fluted leaning ancient trunk
        g.fillSweptCurve(
            points: [SIMD3(20, 20, 0), SIMD3(19.2, 20.4, 10), SIMD3(20.6, 19.6, 22)],
            radii: [4.6, 3.8, 3.4]
        ) { x, y, z, _ in
            let flute = sin(atan2(Float(y) - 20, Float(x) - 20) * 7.0 + Float(z) * 0.14)
            return flute > 0.65 ? mossRamp.sample(tone: 0.55, x: x, y: y, z: z, seed: 4, material: .foliage)
                                : barkRamp.sample(tone: 0.44 + flute * 0.25, x: x, y: y, z: z, seed: 5)
        }
        // Spreading secondary boughs
        let boughs: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(20, 20, 18), SIMD3(12, 17, 25), SIMD3(8, 16, 28)),
            (SIMD3(20, 20, 19), SIMD3(28, 22, 26), SIMD3(32, 23, 29)),
            (SIMD3(20, 20, 21), SIMD3(19, 12, 28), SIMD3(19, 9, 31)),
            (SIMD3(20, 20, 21), SIMD3(21, 29, 28), SIMD3(21, 32, 31))
        ]
        for (p0, p1, p2) in boughs {
            g.fillSweptCurve(points: [p0, p1, p2], radii: [2.4, 1.8, 1.2]) { x, y, z, _ in
                barkRamp.sample(tone: 0.42, x: x, y: y, z: z, seed: 6)
            }
        }
        // Wide cloud-like layered pastel sage/mint/cream canopy
        let lobes: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(20, 20, 31), SIMD3(15.2, 14.4, 9.6)),
            (SIMD3(10, 17, 27), SIMD3(9.4, 9.2, 6.8)),
            (SIMD3(30, 22, 28), SIMD3(9.6, 9.4, 7.0)),
            (SIMD3(20, 11, 29), SIMD3(8.8, 8.2, 6.4)),
            (SIMD3(20, 29, 30), SIMD3(8.8, 8.4, 6.4)),
            (SIMD3(19, 19, 39), SIMD3(10.6, 9.8, 7.0))
        ]
        for (idx, lb) in lobes.enumerated() {
            g.fillRotatedEllipsoid(center: lb.0, radii: lb.1) { x, y, z, d in
                if d > 0.85 && fHash(x, y, z) > 0.56 { return nil }
                let h = max(0.0, min(1.0, (Float(z) - 22.0) / 24.0))
                if h > 0.55 && VoxelGrid.valueNoise3D(Float(x) * 0.25, Float(y) * 0.25, Float(z) * 0.25, seed: 20 + idx) > 0.78 {
                    return blossom.sample(tone: 0.82, x: x, y: y, z: z, seed: 21, material: .foliage)
                }
                return leafRamp.sample(tone: h * 0.85 + 0.1, x: x, y: y, z: z, seed: 10 + idx, material: .foliage)
            }
        }
        // Graceful hanging flowering vine curtains
        for (vx, vy, len) in [(9, 15, 10), (31, 18, 12), (16, 9, 8), (24, 28, 10), (7, 22, 9), (32, 24, 8)] {
            for dz in 0..<len {
                let c = (dz == len - 1 && (vx + vy) % 2 == 0)
                    ? blossom.sample(tone: 0.88, x: vx, y: vy, z: 24 - dz, seed: 30, material: .foliage)
                    : leafRamp.sample(tone: 0.55 + Float(dz) * 0.03, x: vx, y: vy, z: 24 - dz, seed: 31, material: .foliage)
                g.set(vx, vy, max(2, 24 - dz), c)
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x454E63, strength: 0.30, mottle: 0.12, seed: 201)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-20, -20, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    private static func buildBirch() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 28, sizeY: 28, sizeZ: 48)
        let barkRamp = PainterlyRamp([0xCFC9BC, 0xE6DFCF, 0xF2EEE6])
        let barkMark = VoxelCell(hex: 0x57524C)
        let leafRamp = PainterlyRamp([0x6D8A5A, 0x91AD72, 0xB8C98F, 0xDCE0B8])
        g.fillSweptCurve(points: [SIMD3(14, 14, 0), SIMD3(13.4, 14.2, 14), SIMD3(14.6, 13.8, 28)], radii: [2.2, 1.8, 1.2]) { x, y, z, _ in
            (z % 6 == 0 && (x + y) % 2 == 0) ? barkMark : barkRamp.sample(tone: 0.65, x: x, y: y, z: z, seed: 2)
        }
        let lobes: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(14, 14, 33), SIMD3(9.6, 9.2, 8.6)),
            (SIMD3(9, 13, 29), SIMD3(6.2, 5.8, 5.4)),
            (SIMD3(19, 15, 30), SIMD3(6.2, 5.8, 5.6)),
            (SIMD3(14, 14, 41), SIMD3(6.6, 6.2, 5.2))
        ]
        for (idx, lb) in lobes.enumerated() {
            g.fillRotatedEllipsoid(center: lb.0, radii: lb.1) { x, y, z, d in
                if d > 0.85 && fHash(x, y, z) > 0.50 { return nil }
                let h = max(0.0, min(1.0, (Float(z) - 24.0) / 22.0))
                return leafRamp.sample(tone: h * 0.85 + 0.1, x: x, y: y, z: z, seed: 4 + idx, material: .foliage)
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x4E576E, strength: 0.28, mottle: 0.11, seed: 202)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-14, -14, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    private static func buildWillow() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 36, sizeY: 36, sizeZ: 44)
        let barkRamp = PainterlyRamp([0x362B22, 0x524032, 0x735943])
        let frondRamp = PainterlyRamp([0x4C6B52, 0x6D8F6B, 0x94B084, 0xC2D1A6, 0xE6E8CE])
        g.fillSweptCurve(points: [SIMD3(15, 18, 0), SIMD3(17, 18, 12), SIMD3(19, 17, 26)], radii: [3.2, 2.6, 2.0]) { x, y, z, _ in
            barkRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 2)
        }
        g.fillRotatedEllipsoid(center: SIMD3(18, 18, 31), radii: SIMD3(13.6, 13.0, 8.8)) { x, y, z, d in
            if z < 26 || (d > 0.88 && fHash(x, y, z) > 0.58) { return nil }
            let h = max(0.0, min(1.0, (Float(z) - 26.0) / 14.0))
            return frondRamp.sample(tone: h * 0.82 + 0.12, x: x, y: y, z: z, seed: 3, material: .foliage)
        }
        for angIdx in 0..<36 {
            let ang = Float(angIdx) / 36.0 * Float.pi * 2.0
            let rad = Float(9.6 + fHash(angIdx, 3, 7) * 3.4)
            let fx = Int((18.0 + cos(ang) * rad).rounded())
            let fy = Int((18.0 + sin(ang) * rad).rounded())
            let drop = 11 + Int(fHash(angIdx, 11, 2) * 11.0)
            for dz in 0..<drop {
                let z = 28 - dz
                if z >= 5 {
                    let t = Float(dz) / Float(max(1, drop - 1))
                    g.set(fx, fy, z, frondRamp.sample(tone: 0.72 - t * 0.35 + (angIdx % 5 == 0 ? 0.25 : 0), x: fx, y: fy, z: z, seed: 5, material: .foliage))
                }
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x454E63, strength: 0.28, mottle: 0.12, seed: 203)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-18, -18, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    private static func buildWisteria() -> VoxelMeshData {
        // 2× micro-voxel cascading wisteria arch tree with trailing lavender/lilac/ivory blossom curtains (ref2 FERMATA mood!)
        var g = VoxelGrid(sizeX: 30, sizeY: 30, sizeZ: 38)
        let barkRamp = PainterlyRamp([0x3E2C22, 0x5C4233, 0x7E5D47, 0x9C785E])
        let leafRamp = PainterlyRamp([0x4C7352, 0x6D996E, 0x96BD8E, 0xC4DBAE])
        let wisteriaDeep = PainterlyRamp([0x9668CE, 0xB980E8, 0xD8A8F2])
        let wisteriaLight = PainterlyRamp([0xD8A8F2, 0xF3DBFF, 0xFFF5FA])

        // Gnarled buttress roots
        for i in 0..<4 {
            let a = Float(i) * Float.pi * 0.5 + 0.45
            g.fillSweptCurve(
                points: [SIMD3(15 + cos(a) * 2.0, 15 + sin(a) * 2.0, 7), SIMD3(15 + cos(a) * 6.5, 15 + sin(a) * 6.5, 1.5)],
                radii: [2.2, 1.2]
            ) { x, y, z, _ in barkRamp.sample(tone: 0.40, x: x, y: y, z: z, seed: 2) }
        }
        // Gracefully leaning gnarled warm-bark trunk
        g.fillSweptCurve(
            points: [SIMD3(15, 15, 0), SIMD3(13.6, 15.8, 10), SIMD3(16.2, 14.4, 21)],
            radii: [3.2, 2.5, 1.8]
        ) { x, y, z, _ in barkRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 3) }
        // Arching boughs
        let boughs: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(15.5, 15, 18), SIMD3(7.5, 13.5, 24)),
            (SIMD3(15.8, 14.6, 19), SIMD3(22.5, 16.5, 24)),
            (SIMD3(15.2, 14.8, 19), SIMD3(15, 8.0, 24)),
            (SIMD3(15.5, 15.2, 19), SIMD3(14.8, 22.0, 24))
        ]
        for (p0, p1) in boughs {
            g.fillSweptCurve(points: [p0, p1], radii: [1.6, 1.0]) { x, y, z, _ in
                barkRamp.sample(tone: 0.44, x: x, y: y, z: z, seed: 4)
            }
        }
        // Lush layered mint-sage & sakura-lavender canopy crown
        let lobes: [(SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(15, 15, 27), SIMD3(11.6, 11.0, 6.2)),
            (SIMD3(8.5, 14, 25), SIMD3(6.8, 6.6, 4.6)),
            (SIMD3(21.5, 16, 25), SIMD3(6.8, 6.6, 4.8)),
            (SIMD3(15, 8.8, 25.5), SIMD3(6.4, 5.8, 4.4)),
            (SIMD3(15, 21.4, 25.5), SIMD3(6.4, 5.8, 4.4)),
            (SIMD3(14.6, 15.0, 32.5), SIMD3(7.6, 7.2, 4.2))
        ]
        for (idx, lb) in lobes.enumerated() {
            g.fillRotatedEllipsoid(center: lb.0, radii: lb.1) { x, y, z, d in
                if z < 21 || (d > 0.86 && fHash(x, y, z) > 0.56) { return nil }
                let h = max(0.0, min(1.0, (Float(z) - 21.0) / 15.0))
                let bl = VoxelGrid.valueNoise3D(Float(x) * 0.28, Float(y) * 0.28, Float(z) * 0.28, seed: 30 + idx)
                if bl > 0.62 {
                    return wisteriaLight.sample(tone: h * 0.7 + 0.25, x: x, y: y, z: z, seed: 32, material: .foliage)
                }
                return leafRamp.sample(tone: h * 0.80 + 0.14, x: x, y: y, z: z, seed: 34 + idx, material: .foliage)
            }
        }
        // 22 cascading vertical lavender/lilac/ivory wisteria blossom curtains!
        for i in 0..<22 {
            let ang = Float(i) / 22.0 * Float.pi * 2.0 + (fHash(i, 7, 1) - 0.5) * 0.18
            let rad: Float = 7.4 + fHash(i, 13, 3) * 5.2
            let fx = max(1, min(28, Int((15.0 + cos(ang) * rad).rounded())))
            let fy = max(1, min(28, Int((15.0 + sin(ang) * rad).rounded())))
            let drop = 8 + Int(fHash(i, 19, 5) * 9.0)
            for dz in 0..<drop {
                let z = 23 - dz
                if z < 5 { break }
                let t = Float(dz) / Float(max(1, drop - 1))
                let cell = t < 0.45
                    ? wisteriaDeep.sample(tone: 0.35 + t, x: fx, y: fy, z: z, seed: 41, material: .foliage)
                    : wisteriaLight.sample(tone: 0.25 + t * 0.75, x: fx, y: fy, z: z, seed: 43, material: .foliage)
                g.set(fx, fy, z, cell)
                // Add lush tapered top cluster thickness on alternate strands
                if dz < drop / 2 && i % 2 == 0 {
                    let ox = fx + (cos(ang) >= 0 ? -1 : 1)
                    if ox >= 0 && ox < 30 {
                        g.set(ox, fy, z, cell)
                    }
                }
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xFFF7EE, coolShadowHex: 0x52466B, strength: 0.18, mottle: 0.08, seed: 207)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-15, -15, 0), voxelScale: 0.52, skipBottomFaceAtZ0: true)
    }

    private static func buildCypress() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 20, sizeY: 20, sizeZ: 52)
        let leafRamp = PainterlyRamp([0x283D38, 0x3A574D, 0x527565, 0x73947E])
        g.fillSweptCurve(points: [SIMD3(10, 10, 0), SIMD3(10, 10, 10)], radii: [1.8, 1.4]) { _, _, _, _ in woodDark }
        for z in 8...48 {
            let t = Float(z - 8) / 40.0
            let r: Float = t < 0.25 ? (4.4 + t * 5.2) : max(1.0, 5.8 * (1.0 - (t - 0.25) / 0.80))
            g.fillCylinder(cx: 10.0, cy: 10.0, z0: z, z1: z, radius: r) { x, y, zz, d in
                if d > 0.82 && fHash(x, y, zz) > 0.65 { return nil }
                return leafRamp.sample(tone: t * 0.82 + 0.12, x: x, y: y, z: zz, seed: 3, material: .foliage)
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xEDE8DA, coolShadowHex: 0x354252, strength: 0.28, mottle: 0.11, seed: 204)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-10, -10, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    private static func buildAlpinePine() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 28, sizeY: 28, sizeZ: 52)
        let leafRamp = PainterlyRamp([0x263B34, 0x3A574C, 0x557564, 0x7A9984, 0xA8C0AD])
        g.fillSweptCurve(points: [SIMD3(14, 14, 0), SIMD3(14, 14, 14)], radii: [2.2, 1.6]) { _, _, _, _ in woodDark }
        let tiers: [(Float, Float, Int, Int)] = [(12.0, 6.2, 8, 10), (10.4, 4.6, 16, 10), (8.4, 2.8, 24, 10), (6.0, 1.0, 32, 10), (3.6, 0.4, 40, 8)]
        for (idx, sp) in tiers.enumerated() {
            g.fillCone(cx: 14.0, cy: 14.0, zBase: sp.2, height: sp.3, baseRadius: sp.0, topRadius: sp.1) { x, y, z, t in
                if t < 0.22 && fHash(x, y, z) > 0.68 { return nil }
                return leafRamp.sample(tone: t * 0.55 + Float(idx) * 0.10, x: x, y: y, z: z, seed: 4 + idx, material: .foliage)
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xEDEBE0, coolShadowHex: 0x324052, strength: 0.30, mottle: 0.12, seed: 205)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-14, -14, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    private static func buildBroadleafTree(kind: VoxelTreeKind) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 40, sizeY: 36, sizeZ: 48)
        let leafRamp: PainterlyRamp
        let trunkRamp: PainterlyRamp
        switch kind {
        case .autumnOak:
            leafRamp = PainterlyRamp([0x8F4C28, 0xBE7038, 0xDE964A, 0xF0BE66, 0xFAE4A8])
            trunkRamp = PainterlyRamp([0x453124, 0x6A4C36, 0x8F6A4A])
        case .autumnMaple:
            leafRamp = PainterlyRamp([0x8A2F32, 0xBA4940, 0xDC6D50, 0xF09B72, 0xFAD2A4])
            trunkRamp = PainterlyRamp([0x3F2C22, 0x5E4332, 0x805C44])
        case .blossom:
            leafRamp = PainterlyRamp([0xBC6B84, 0xDC90A4, 0xF2BAC8, 0xFCDCE4, 0xFFF4F6])
            trunkRamp = PainterlyRamp([0x47332C, 0x684D42, 0x8B6A5A])
        case .skyGold:
            leafRamp = PainterlyRamp([0xB2822C, 0xD8A842, 0xF0CB64, 0xF8E496, 0xFFF6D6])
            trunkRamp = PainterlyRamp([0x6E563B, 0x947550, 0xB89668])
        case .skySakura:
            leafRamp = PainterlyRamp([0xBC708C, 0xDE98B2, 0xF4C2D4, 0xFCE0EA, 0xFFF6F8])
            trunkRamp = PainterlyRamp([0x5A453E, 0x7E6256, 0xA28274])
        default:
            leafRamp = PainterlyRamp([0x3B6648, 0x558A60, 0x79AE7A, 0xA9CE95, 0xDCE8BE])
            trunkRamp = PainterlyRamp([0x443225, 0x664B37, 0x8A684C])
        }

        if kind == .autumnMaple {
            g.fillSweptCurve(points: [SIMD3(19, 18, 0), SIMD3(16, 17, 11), SIMD3(22, 16, 23)], radii: [4.2, 2.8, 1.8]) { x, y, z, _ in trunkRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 2) }
            g.fillSweptCurve(points: [SIMD3(17, 17, 12), SIMD3(11, 16, 18), SIMD3(8, 15, 22)], radii: [2.2, 1.5, 1.0]) { x, y, z, _ in trunkRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 3) }
            g.fillSweptCurve(points: [SIMD3(20, 17, 17), SIMD3(27, 18, 21), SIMD3(31, 19, 25)], radii: [2.0, 1.4, 1.0]) { x, y, z, _ in trunkRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 4) }
            for (idx, lb) in [(SIMD3<Float>(9.5, 15, 24.5), SIMD3<Float>(8.8, 7.6, 4.0)), (SIMD3(29.5, 19, 27.5), SIMD3(9.2, 8.0, 4.2)), (SIMD3(19.5, 17, 31.5), SIMD3(11.6, 9.6, 4.6)), (SIMD3(23, 20, 37.5), SIMD3(8.8, 7.2, 4.0))].enumerated() {
                g.fillRotatedEllipsoid(center: lb.0, radii: lb.1, rotY: -0.14) { x, y, z, d in
                    if d > 0.85 && fHash(x, y, z) > 0.56 { return nil }
                    let h = max(0.0, min(1.0, (Float(z) - 21.0) / 20.0))
                    return leafRamp.sample(tone: h * 0.88 + 0.08, x: x, y: y, z: z, seed: 5 + idx, material: .foliage)
                }
            }
        } else if kind == .blossom || kind == .skySakura {
            g.fillSweptCurve(points: [SIMD3(20, 18, 0), SIMD3(22, 18, 10), SIMD3(19, 17, 22)], radii: [4.2, 3.0, 2.0]) { x, y, z, _ in trunkRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 2) }
            let boughs: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Float)] = [
                (SIMD3(19, 17, 18), SIMD3(12, 15, 25), SIMD3(7, 13, 28), 7.6),
                (SIMD3(20, 17, 19), SIMD3(28, 19, 24), SIMD3(32, 20, 28), 8.0),
                (SIMD3(19, 17, 21), SIMD3(19, 12, 29), SIMD3(20, 10, 33), 8.4),
                (SIMD3(19, 18, 20), SIMD3(20, 25, 27), SIMD3(18, 28, 30), 7.6)
            ]
            for (idx, b) in boughs.enumerated() {
                g.fillSweptCurve(points: [b.0, b.1, b.2], radii: [2.2, 1.5, 1.0]) { x, y, z, _ in trunkRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 3) }
                g.fillRotatedEllipsoid(center: b.2 + SIMD3(0, 0, 2.8), radii: SIMD3(b.3, b.3 * 0.92, b.3 * 0.62)) { x, y, z, d in
                    if d > 0.85 && fHash(x, y, z) > 0.56 { return nil }
                    let h = max(0.0, min(1.0, (Float(z) - 24.0) / 18.0))
                    return leafRamp.sample(tone: h * 0.85 + 0.1, x: x, y: y, z: z, seed: 10 + idx, material: .foliage)
                }
            }
            g.fillRotatedEllipsoid(center: SIMD3(20, 18, 36), radii: SIMD3(9.2, 8.4, 5.6)) { x, y, z, d in
                if d > 0.85 && fHash(x, y, z) > 0.56 { return nil }
                return leafRamp.sample(tone: 0.72 + (Float(z - 32) * 0.04), x: x, y: y, z: z, seed: 16, material: .foliage)
            }
        } else if kind == .skyGold {
            g.fillSweptCurve(points: [SIMD3(20, 18, 0), SIMD3(19, 18, 14), SIMD3(20, 17, 33)], radii: [3.8, 2.5, 1.3]) { x, y, z, _ in trunkRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 2) }
            for (idx, t) in [(23.0 as Float, 12.4 as Float, 4.4 as Float), (30.4, 10.4, 4.2), (37.2, 7.6, 3.8), (42.4, 4.6, 3.0)].enumerated() {
                let ox: Float = idx % 2 == 0 ? 19.2 : 21.2
                g.fillRotatedEllipsoid(center: SIMD3(ox, 18, t.0), radii: SIMD3(t.1, t.1 * 0.9, t.2)) { x, y, z, d in
                    if d > 0.85 && fHash(x, y, z) > 0.54 { return nil }
                    let h = max(0.0, min(1.0, (Float(z) - 20.0) / 24.0))
                    return leafRamp.sample(tone: h * 0.85 + 0.1, x: x, y: y, z: z, seed: 10 + idx, material: .foliage)
                }
            }
        } else {
            for i in 0..<4 {
                let a = Float(i) * Float.pi * 0.5 + 0.35
                g.fillCapsule(from: SIMD3(20 + cos(a) * 2.8, 18 + sin(a) * 2.8, 6.4), to: SIMD3(20 + cos(a) * 7.6, 18 + sin(a) * 7.2, 1.2), rStart: 2.8, rEnd: 1.5) { x, y, z, _ in trunkRamp.sample(tone: 0.35, x: x, y: y, z: z, seed: 2) }
            }
            g.fillSweptCurve(points: [SIMD3(20, 18, 0), SIMD3(19, 18, 11), SIMD3(20, 17, 22)], radii: [4.2, 3.2, 2.4]) { x, y, z, _ in trunkRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 3) }
            let lobes: [(SIMD3<Float>, SIMD3<Float>)] = [
                (SIMD3(20, 18, 29), SIMD3(12.4, 11.2, 8.8)),
                (SIMD3(11.6, 16, 25), SIMD3(8.4, 7.6, 6.0)),
                (SIMD3(28, 19, 26), SIMD3(8.8, 8.0, 6.4)),
                (SIMD3(21, 24.4, 27), SIMD3(7.6, 7.0, 6.0)),
                (SIMD3(18.4, 13.6, 35.2), SIMD3(8.4, 7.6, 5.6))
            ]
            for (idx, lb) in lobes.enumerated() {
                g.fillRotatedEllipsoid(center: lb.0, radii: lb.1) { x, y, z, d in
                    if d > 0.86 && fHash(x, y, z) > 0.56 { return nil }
                    let h = max(0.0, min(1.0, (Float(z) - 20.0) / 22.0))
                    return leafRamp.sample(tone: h * 0.85 + 0.1, x: x, y: y, z: z, seed: 8 + idx, material: .foliage)
                }
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x454E63, strength: 0.28, mottle: 0.11, seed: 206)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-20, -18, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    static func buildFlora(kind: VoxelFloraKind) -> VoxelMeshData {
        staticCacheLock.lock()
        if let hit = floraMeshCache[kind] {
            staticCacheLock.unlock()
            return hit
        }
        staticCacheLock.unlock()

        let built: VoxelMeshData
        switch kind {
        case .floweringShrub:
            var g = VoxelGrid(sizeX: 20, sizeY: 20, sizeZ: 14)
            let leafRamp = PainterlyRamp([0x3F5C42, 0x5E8059, 0x82A176, 0xB2C49A])
            let roseRamp = PainterlyRamp([0xCF91A0, 0xE6BBC2, 0xF5E8E1])
            let lavRamp = PainterlyRamp([0x9D94BA, 0xC6BFE0, 0xECE8F2])
            for (ox, oy, oz, r) in [(10.0 as Float, 10.0 as Float, 5.4 as Float, 6.2 as Float), (6.0, 9.0, 4.2, 4.4), (14.2, 11.0, 4.4, 4.2)] {
                g.fillRotatedEllipsoid(center: SIMD3(ox, oy, oz), radii: SIMD3(r, r * 0.92, r * 0.72)) { x, y, z, d in
                    if z < 0 || (d > 0.85 && fHash(x, y, z) > 0.56) { return nil }
                    let n = VoxelGrid.valueNoise3D(Float(x) * 0.34, Float(y) * 0.34, Float(z) * 0.34, seed: 3)
                    if d > 0.70 && n > 0.72 {
                        return n > 0.84 ? roseRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 4, material: .foliage)
                                        : lavRamp.sample(tone: 0.78, x: x, y: y, z: z, seed: 5, material: .foliage)
                    }
                    return leafRamp.sample(tone: Float(z) / 11.0, x: x, y: y, z: z, seed: 6, material: .foliage)
                }
            }
            g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x454E63, strength: 0.25, mottle: 0.10, seed: 221)
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-10, -10, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)

        case .autumnShrub:
            var g = VoxelGrid(sizeX: 20, sizeY: 20, sizeZ: 14)
            let ramp = PainterlyRamp([0x6E3B2E, 0x995A3A, 0xC4844F, 0xE6B97A])
            for (ox, oy, oz, r) in [(10.0 as Float, 10.0 as Float, 5.2 as Float, 6.0 as Float), (6.4, 9.2, 4.0, 4.2), (13.8, 10.6, 4.2, 4.0)] {
                g.fillRotatedEllipsoid(center: SIMD3(ox, oy, oz), radii: SIMD3(r, r * 0.92, r * 0.70)) { x, y, z, d in
                    if z < 0 || (d > 0.85 && fHash(x, y, z) > 0.56) { return nil }
                    return ramp.sample(tone: Float(z) / 11.0, x: x, y: y, z: z, seed: 7, material: .foliage)
                }
            }
            g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x4A3F52, strength: 0.26, mottle: 0.10, seed: 222)
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-10, -10, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)

        case .berryBush:
            var g = VoxelGrid(sizeX: 20, sizeY: 20, sizeZ: 14)
            let leafRamp = PainterlyRamp([0x36523E, 0x527556, 0x769973, 0xA4BA94])
            let berry = PainterlyRamp([0x8C3D42, 0xB85C5E, 0xD4837E])
            g.fillRotatedEllipsoid(center: SIMD3(10, 10, 5.2), radii: SIMD3(6.4, 6.0, 4.8)) { x, y, z, d in
                if z < 0 || (d > 0.86 && fHash(x, y, z) > 0.56) { return nil }
                if d > 0.74 && fHash(x + 19, y, z) > 0.80 {
                    return berry.sample(tone: 0.65, x: x, y: y, z: z, seed: 8, material: .foliage)
                }
                return leafRamp.sample(tone: Float(z) / 11.0, x: x, y: y, z: z, seed: 9, material: .foliage)
            }
            g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x404B59, strength: 0.25, mottle: 0.10, seed: 223)
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-10, -10, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)

        case .fernCluster:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 6)
            let ramp = PainterlyRamp([0x39543E, 0x557554, 0x799971, 0xA6BA94])
            for i in 0..<6 {
                let ang = Float(i) / 6.0 * Float.pi * 2.0
                for step in 0...3 {
                    let r = Float(step) * 1.15
                    let x = max(0, min(9, Int((5.0 + cos(ang) * r).rounded())))
                    let y = max(0, min(9, Int((5.0 + sin(ang) * r).rounded())))
                    let z = step <= 2 ? step + 1 : 2
                    g.set(x, y, z, ramp.sample(tone: Float(step) / 3.0, x: x, y: y, z: z, seed: 11, material: .foliage))
                }
            }
            g.set(5, 5, 1, ramp.sample(tone: 0.15, x: 5, y: 5, z: 1, seed: 11, material: .foliage))
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .cattailReeds:
            var g = VoxelGrid(sizeX: 8, sizeY: 8, sizeZ: 13)
            let stalk = VoxelCell(hex: 0x5D7A58, material: .foliage)
            let reed = VoxelCell(hex: 0x6B4B34)
            let positions: [(Int, Int, Int)] = [(2, 3, 10), (5, 4, 12), (4, 2, 9), (3, 5, 11), (6, 2, 8)]
            for (rx, ry, h) in positions {
                g.fillBox(xRange: rx...rx, yRange: ry...ry, zRange: 0...h, stalk)
                if h >= 10 {
                    g.fillBox(xRange: rx...rx, yRange: ry...ry, zRange: (h - 2)...(h - 1), reed)
                }
            }
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-4, -4, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .wildflowerBed:
            var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 10)
            let grass = PainterlyRamp([0x476342, 0x68855A, 0x91AB7C])
            let blooms: [UInt32] = [0xF2EBD8, 0xE6BBC2, 0xC6BFE0, 0xE8D49E, 0xB8CDD9]
            let spots: [(Int, Int, Int)] = [(3, 3, 5), (6, 10, 7), (12, 5, 6), (10, 12, 8), (5, 7, 4), (13, 9, 6), (8, 3, 5), (9, 8, 7)]
            for (i, sp) in spots.enumerated() {
                g.fillBox(xRange: sp.0...sp.0, yRange: sp.1...sp.1, zRange: 0...max(0, sp.2 - 1), grass.sample(tone: 0.55, x: sp.0, y: sp.1, z: sp.2, seed: 12, material: .foliage))
                g.set(sp.0, sp.1, sp.2, VoxelCell(hex: blooms[i % blooms.count], material: .foliage))
                if sp.2 >= 6 {
                    g.set(max(0, sp.0 - 1), sp.1, sp.2 - 1, VoxelCell(hex: blooms[i % blooms.count], material: .foliage))
                    g.set(min(15, sp.0 + 1), sp.1, sp.2 - 1, VoxelCell(hex: blooms[i % blooms.count], material: .foliage))
                }
            }
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-8, -8, 0), voxelScale: 0.62, skipBottomFaceAtZ0: true)

        case .lupineSpires:
            // Iconic Iryliaworks pink/coral/lavender/cream vertical lupine & foxglove spires!
            var g = VoxelGrid(sizeX: 20, sizeY: 20, sizeZ: 24)
            let rosetteRamp = PainterlyRamp([0x2F5238, 0x49764E, 0x6DA068, 0x99C488])
            g.fillRotatedEllipsoid(center: SIMD3(10, 10, 2.2), radii: SIMD3(8.2, 7.8, 3.0)) { x, y, z, d in
                if z < 0 || (d > 0.84 && fHash(x, y, z) > 0.54) { return nil }
                return rosetteRamp.sample(tone: Float(z) / 5.0 + 0.15, x: x, y: y, z: z, seed: 51, material: .foliage)
            }
            let spires: [(Float, Float, Int, UInt32, UInt32)] = [
                (9.8, 10.2, 22, 0xF29BB8, 0xFFF2D6),  // Tall hero rose-pink -> cream tip
                (5.2, 7.4, 17, 0xBCA0EC, 0xF3E6FF),   // Lavender spire
                (14.5, 7.8, 18, 0xEA7C96, 0xFFD8DF),  // Warm coral spire
                (6.8, 14.2, 16, 0xFFF2D6, 0xFFFFFF),  // Butter cream spire
                (13.8, 14.0, 15, 0xF29BB8, 0xFFF5FA)  // Soft blush spire
            ]
            for (idx, sp) in spires.enumerated() {
                let cx = Int(sp.0.rounded()), cy = Int(sp.1.rounded())
                let stemH = sp.2
                // Sturdy leafy stem at base
                for z in 0...min(5, stemH) {
                    g.set(cx, cy, z, rosetteRamp.sample(tone: 0.45 + Float(z) * 0.08, x: cx, y: cy, z: z, seed: 52 + idx, material: .foliage))
                }
                // Tapered overlapping floret tiers
                for z in 4...stemH {
                    let t = Float(z - 4) / Float(max(1, stemH - 4))
                    let r: Float = t > 0.84 ? 0.55 : (t > 0.62 ? 1.35 : (t > 0.30 ? 2.15 : 2.35))
                    let cHex = t > 0.72 ? sp.4 : sp.3
                    g.fillCylinder(cx: sp.0, cy: sp.1, z0: z, z1: z, radius: r) { x, y, zz, d in
                        if d > 0.78 && fHash(x, y, zz + idx * 7) > 0.62 { return nil }
                        return VoxelCell(hex: (t > 0.48 && fHash(x + 3, y, zz) > 0.72) ? sp.4 : cHex, material: .foliage)
                    }
                }
                g.set(cx, cy, min(23, stemH + 1), VoxelCell(hex: sp.4, material: .foliage))
            }
            g.applyPainterlySurfaceShading(warmLightHex: 0xFFF8EE, coolShadowHex: 0x524A68, strength: 0.18, mottle: 0.08, seed: 224)
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-10, -10, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)

        case .hedgerowMound:
            // Plush multi-lobe garden hedgerow bursting with hydrangea, rose, buttercup & cream blossoms
            var g = VoxelGrid(sizeX: 24, sizeY: 18, sizeZ: 14)
            let mossRamp = PainterlyRamp([0x2F5237, 0x4C7D4C, 0x73A864, 0xA8CE82])
            let blooms: [UInt32] = [0x7EC0E8, 0xF29AB5, 0xF7D35C, 0xFFF6E2]
            let lobes: [(SIMD3<Float>, SIMD3<Float>)] = [
                (SIMD3(12, 9, 5.2), SIMD3(8.4, 6.2, 5.2)),
                (SIMD3(6.2, 8.6, 4.4), SIMD3(5.6, 5.2, 4.4)),
                (SIMD3(17.8, 9.4, 4.6), SIMD3(5.8, 5.4, 4.6)),
                (SIMD3(12, 9, 8.6), SIMD3(5.4, 4.2, 3.6))
            ]
            for (idx, lb) in lobes.enumerated() {
                g.fillRotatedEllipsoid(center: lb.0, radii: lb.1) { x, y, z, d in
                    if z < 0 || (d > 0.85 && fHash(x, y, z) > 0.58) { return nil }
                    let n = VoxelGrid.valueNoise3D(Float(x) * 0.34, Float(y) * 0.34, Float(z) * 0.34, seed: 61 + idx)
                    if d > 0.68 && z >= 2 && n > 0.62 {
                        let pick = Int(fHash(x / 2, y / 2, z / 2) * 4.0) % blooms.count
                        return VoxelCell(hex: blooms[pick], material: .foliage)
                    }
                    return mossRamp.sample(tone: max(0, min(1, Float(z) / 10.5)), x: x, y: y, z: z, seed: 65 + idx, material: .foliage)
                }
            }
            g.applyPainterlySurfaceShading(warmLightHex: 0xFFF8EE, coolShadowHex: 0x3D4C5E, strength: 0.18, mottle: 0.08, seed: 225)
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-12, -9, 0), voxelScale: 0.54, skipBottomFaceAtZ0: true)

        case .hangingVines:
            // Cascading mossy ivy & blossom curtain anchored at top z=0 (originOffset.z=-24) to drape over terrace & sky-island edges!
            var g = VoxelGrid(sizeX: 16, sizeY: 8, sizeZ: 26)
            let ivyRamp = PainterlyRamp([0x2F593A, 0x4C8050, 0x73AA68, 0x9FD086])
            let vineBlooms: [UInt32] = [0xF5A8C0, 0xD8A8F2, 0xFFF5FA]
            // Dense mossy overhanging crown lip at top edge (z = 22...25)
            for x in 0...15 {
                let depthLip = (x == 0 || x == 15) ? 2 : 3
                for y in 2...(2 + depthLip) {
                    for z in 22...25 {
                        if z == 25 && fHash(x, y, z) > 0.72 { continue }
                        if y == 2 + depthLip && z == 22 && fHash(x, y, z) > 0.55 { continue }
                        g.set(x, y, z, ivyRamp.sample(tone: 0.45 + Float(z - 22) * 0.16, x: x, y: y, z: z, seed: 71, material: .foliage))
                    }
                }
            }
            // 9 uneven cascading emerald/sage ivy tendrils dotted with blossoms
            let strandXs = [1, 3, 4, 6, 8, 10, 11, 13, 14]
            for (i, sx) in strandXs.enumerated() {
                let len = 10 + Int(fHash(i, 17, 7) * 14.0)
                let baseY = (i % 2 == 0) ? 2 : 3
                for dz in 0..<len {
                    let z = 23 - dz
                    if z < 0 { break }
                    let swayX = max(0, min(15, sx + (dz > 8 && i % 3 == 0 ? 1 : (dz > 12 && i % 3 == 1 ? -1 : 0))))
                    let t = Float(dz) / Float(max(1, len - 1))
                    if dz >= 3 && (fHash(sx, dz, i + 5) > 0.78 || dz == len - 1) {
                        g.set(swayX, baseY, z, VoxelCell(hex: vineBlooms[(i + dz) % vineBlooms.count], material: .foliage))
                    } else {
                        g.set(swayX, baseY, z, ivyRamp.sample(tone: 0.78 - t * 0.45, x: swayX, y: baseY, z: z, seed: 75, material: .foliage))
                    }
                    if dz < 5 && i % 2 == 1 {
                        g.set(swayX, baseY + 1, z, ivyRamp.sample(tone: 0.40, x: swayX, y: baseY + 1, z: z, seed: 76, material: .foliage))
                    }
                }
            }
            g.applyPainterlySurfaceShading(warmLightHex: 0xFFF7EE, coolShadowHex: 0x3A4A5A, strength: 0.16, mottle: 0.08, seed: 226)
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-8, -4, -24), voxelScale: 0.55)

        case .mossyLogMushroom:
            var g = VoxelGrid(sizeX: 12, sizeY: 8, sizeZ: 7)
            g.fillBox(xRange: 1...10, yRange: 3...5, zRange: 0...2, woodDark)
            g.fillBox(xRange: 2...9, yRange: 3...5, zRange: 2...2, woodMid)
            g.fillBox(xRange: 3...6, yRange: 3...5, zRange: 3...3, VoxelCell(hex: 0x5E7A55))
            g.set(8, 2, 0, VoxelCell(hex: 0xE6DCCB)); g.set(8, 2, 1, VoxelCell(hex: 0xA85E58))
            g.set(5, 4, 4, VoxelCell(hex: 0xE6DCCB)); g.fillBox(xRange: 4...6, yRange: 3...5, zRange: 5...5, VoxelCell(hex: 0xA85E58))
            g.set(5, 4, 6, VoxelCell(hex: 0xF0E8DA))
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-6, -4, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .lilyPadLotus:
            var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 3)
            let pad = VoxelCell(hex: 0x4E7D58)
            let padLight = VoxelCell(hex: 0x6F9B73)
            g.fillCylinder(cx: 3.5, cy: 4.0, z0: 0, z1: 0, radius: 2.8) { x, y, _, _ in (x == 3 && y == 1) ? nil : pad }
            g.fillCylinder(cx: 7.0, cy: 6.5, z0: 0, z1: 0, radius: 2.1) { _, _, _, _ in padLight }
            g.fillBox(xRange: 3...4, yRange: 3...4, zRange: 1...1, VoxelCell(hex: 0xE0A8B8))
            g.set(3, 3, 2, VoxelCell(hex: 0xF5E3E8))
            built = VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)

        case .riverBoulders:
            built = buildRockCluster()
        }
        staticCacheLock.lock()
        floraMeshCache[kind] = built
        staticCacheLock.unlock()
        return built
    }

    // MARK: 3b. Sculpted 3D Bridges, Alpine Massif, Waterfall Gorge & Sky Island Undersides

    static func buildWoodArchBridge() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 40, sizeY: 24, sizeZ: 20)
        for x in 0...39 {
            let t = (Float(x) - 19.5) / 19.5
            let archZ = Int((max(0, 1.0 - t * t) * 6.4).rounded())
            for y in 2...21 {
                let isEdge = (y <= 3 || y >= 20)
                if isEdge {
                    g.fillBox(xRange: x...x, yRange: y...y, zRange: archZ...(archZ + 2), woodDark)
                    if x % 8 == 0 || x == 39 {
                        g.fillBox(xRange: x...x, yRange: y...y, zRange: (archZ + 2)...(archZ + 9), woodDark)
                        g.set(x, y, archZ + 10, gold)
                        if x == 0 || x == 39 || x == 20 { g.set(x, y, archZ + 11, glowWarm) }
                    } else if x % 2 == 0 {
                        g.fillBox(xRange: x...x, yRange: y...y, zRange: (archZ + 3)...(archZ + 5), woodMid)
                    }
                    g.set(x, y, archZ + 6, (x % 4 == 0) ? goldDark : woodLight)
                } else {
                    g.set(x, y, archZ, ((x / 2) % 2 == 0) ? woodLight : woodMid)
                    g.set(x, y, max(0, archZ - 1), woodDark)
                    if x <= 2 || x >= 37 { g.set(x, y, max(0, archZ - 2), stoneDark) }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-20, -12, 0), voxelScale: 0.50)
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
        // Fine-voxel 40×32×44 craggy granite waterfall gorge with moss/blooms, translucent crystal chute & foaming plunge pool!
        var g = VoxelGrid(sizeX: 40, sizeY: 32, sizeZ: 44)
        let rockRamp = PainterlyRamp([0x3C414A, 0x565E68, 0x737B84, 0x91979C])
        let mossRamp = PainterlyRamp([0x3F6A3C, 0x5E9052, 0x86B46A])
        let bloomPink = VoxelCell(hex: 0xF09BB6, material: .foliage)
        let bloomGold = VoxelCell(hex: 0xF5D25E, material: .foliage)
        let wfDeep = VoxelCell(hex: 0x3CBBD9, alpha: 205, material: .water)
        let wfMid = VoxelCell(hex: 0x6FE6F8, alpha: 185, material: .translucent)
        let wfFoam = VoxelCell(hex: 0xE6FCFF, alpha: 215, material: .translucent)
        let wfGlint = VoxelCell(hex: 0xFFFFFF, material: .emissive)

        g.fillCone(cx: 9.5, cy: 18.0, zBase: 0, height: 42, baseRadius: 11.8, topRadius: 4.2) { x, y, z, t in
            if t > 0.80 {
                if fHash(x, y, z + 3) > 0.88 { return bloomGold }
                return mossRamp.sample(tone: 0.4 + (t - 0.8) * 2.5, x: x, y: y, z: z, seed: 2, material: .foliage)
            }
            return rockRamp.sample(tone: 0.25 + t * 0.55, x: x, y: y, z: z, seed: 3)
        }
        g.fillCone(cx: 30.5, cy: 18.0, zBase: 0, height: 42, baseRadius: 11.8, topRadius: 4.2) { x, y, z, t in
            if t > 0.80 {
                if fHash(x, y, z + 9) > 0.88 { return bloomPink }
                return mossRamp.sample(tone: 0.4 + (t - 0.8) * 2.5, x: x, y: y, z: z, seed: 4, material: .foliage)
            }
            return rockRamp.sample(tone: 0.25 + t * 0.55, x: x, y: y, z: z, seed: 5)
        }
        // Recessed wet rocky back wall behind chute
        g.fillBox(xRange: 14...25, yRange: 17...28, zRange: 0...35) { x, y, z in
            rockRamp.sample(tone: 0.22 + Float(z) / 55.0, x: x, y: y, z: z, seed: 6)
        }
        // Layered translucent cascade chute with fine vertical bright foam streaks!
        for z in 1...36 {
            for x in 15...24 {
                let nearEdge = (x == 15 || x == 24)
                let streak = ((x * 5 + z) % 7 == 0) || z >= 34 || z <= 5
                if z >= 35 && (x == 15 || x == 24) { continue }
                g.set(x, 16, z, wfDeep)
                if streak && !nearEdge && ((x + z) % 4 == 0) {
                    g.set(x, 15, z, wfGlint)
                } else {
                    g.set(x, 15, z, streak ? wfFoam : wfMid)
                }
                if (x >= 16 && x <= 23) && ((x + z * 2) % 5 == 0) {
                    g.set(x, 14, z, z <= 6 ? wfFoam : VoxelCell(hex: 0xD8F8FF, alpha: 145, material: .translucent))
                }
            }
        }
        // Multi-ring foaming stepped plunge pool cushion at base
        g.fillCylinder(cx: 20.0, cy: 11.5, z0: 0, z1: 2, radius: 9.2) { x, y, z, d in
            if z == 2 {
                if d < 0.58 && fHash(x, y, z) > 0.35 { return wfFoam }
                return nil
            }
            if d > 0.84 && fHash(x, y, z) > 0.52 { return wfFoam }
            return d < 0.52 ? wfMid : wfDeep
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x354252, strength: 0.26, mottle: 0.10, seed: 261)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-20, -16, 0), voxelScale: 0.52, skipBottomFaceAtZ0: true)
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
        // Fine-voxel 12×8×38 feathered sky waterfall ribbon with bright foam streaks & wispy falling mist droplets!
        var g = VoxelGrid(sizeX: 12, sizeY: 8, sizeZ: 38)
        let wf = VoxelCell(hex: 0x76E4FC, alpha: 185, material: .translucent)
        let wfLight = VoxelCell(hex: 0xC6F6FF, alpha: 155, material: .translucent)
        let wfMist = VoxelCell(hex: 0xE6FAFF, alpha: 92, material: .translucent)
        let foam = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        for z in 0...37 {
            for x in 2...9 {
                let isEdge = (x == 2 || x == 9)
                if z >= 34 {
                    if isEdge && z == 37 { continue }
                    g.set(x, 4, z, z >= 36 ? foam : wfLight)
                    g.set(x, 3, z, wfLight)
                } else if z <= 7 {
                    // Staggered wispy droplets dissolving softly into clouds
                    let h = fHash(x, z, 19)
                    let dropThresh: Float = 0.25 + (1.0 - Float(z) / 8.0) * 0.55
                    if isEdge && z < 4 { continue }
                    if h > dropThresh {
                        g.set(x, 4, z, z <= 3 ? wfMist : wfLight)
                    }
                } else {
                    if isEdge && ((z + x) % 3 == 0) { continue }
                    let streak = ((x * 3 + z) % 8 == 0)
                    g.set(x, 4, z, streak ? wfLight : wf)
                    if !isEdge && ((x + z) % 5 == 0) {
                        g.set(x, 3, z, wfMist)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -4, -38), voxelScale: 0.52)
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

    /// Sculpted 2× carved stone terrace stairway uniting staggered plateau levels.
    static func buildStoneTerraceStairs(isSky: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 18, sizeZ: 14)
        let tread = isSky ? marbleLight : stoneLight
        let treadAlt = isSky ? marbleMid : stoneMid
        let riser = isSky ? marbleMid : stoneDark
        let rail = isSky ? gold : stoneMid
        let railCap = isSky ? glowCyan : VoxelCell(hex: 0x5C8C48, material: .foliage)
        let steps = 6
        for s in 0..<steps {
            let y0 = s * 3
            let y1 = min(17, y0 + 2)
            let zTop = s * 2 + 1
            for y in y0...y1 {
                for x in 2...11 {
                    g.fillBox(xRange: x...x, yRange: y...y, zRange: 0...max(0, zTop - 1), riser)
                    g.set(x, y, zTop, ((x + s) % 3 == 0) ? treadAlt : tread)
                }
                // Low beveled stone balustrades framing the stairway
                for bx in [1, 12] {
                    g.fillBox(xRange: bx...bx, yRange: y...y, zRange: 0...min(13, zTop + 2), riser)
                    let topRailZ = min(13, zTop + 2)
                    g.set(bx, y, topRailZ, (s == 0 || s == steps - 1) && y == y1 ? railCap : rail)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -9, 0), voxelScale: 0.52, skipBottomFaceAtZ0: true)
    }

    /// Stepped layered voxel cliff bluff with natural sculpted mossy hill top & subtle wildflower flecks.
    static func buildVoxelCliffBluff(isSky: Bool) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 22, sizeY: 16, sizeZ: 16)
        let mossRamp = isSky
            ? PainterlyRamp([0xC8C2AE, 0xDFD9C4, 0x78A866, 0xA8C882])
            : PainterlyRamp([0x3F6A3B, 0x58864C, 0x79A662, 0xA6C47E])
        let wildBlooms: [UInt32] = [0xF5D050, 0xF092B0, 0xFFF4DC, 0x9CBAD1]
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
                    let dist2 = dx * dx + dy * dy
                    let wobble = (fHash(x / 2, y / 2, z / 3) - 0.5) * 0.16
                    if dist2 > 1.0 + wobble { continue }
                    if z >= 13 {
                        // Uneven sculpted mossy hill contour instead of a flat bright-green pancake!
                        let n = VoxelGrid.valueNoise3D(Float(x) * 0.28, Float(y) * 0.28, 1.3, seed: 237)
                        let hillCap = 13 + (dist2 < 0.48 && n > 0.36 ? 2 : (dist2 < 0.78 && n > 0.44 ? 1 : 0))
                        if z > hillCap { continue }
                        if !isSky && z == hillCap && fHash(x, y, z + 19) > 0.90 {
                            g.set(x, y, z, VoxelCell(hex: wildBlooms[(x + y) % wildBlooms.count], material: .foliage))
                        } else {
                            let tone = max(0, min(1, (Float(z - 13) * 0.35 + n * 0.55 + (1.0 - dist2) * 0.25)))
                            g.set(x, y, z, mossRamp.sample(tone: tone, x: x, y: y, z: z, seed: 238, material: .foliage))
                        }
                    } else if z == 12 && fHash(x, y, z) > 0.48 {
                        g.set(x, y, z, mossRamp.sample(tone: 0.22, x: x, y: y, z: z, seed: 238, material: .foliage))
                    } else {
                        let strata = (z / 3 + (x + y) / 7) % 3
                        g.set(x, y, z, strata == 0 ? rockA : (strata == 1 ? rockB : rockC))
                    }
                }
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xFFF6E6, coolShadowHex: 0x3D495C, strength: 0.20, mottle: 0.08, seed: 239)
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
        g.fillSpireBlade(from: SIMD3(6, 6, 1.5), to: SIMD3(6.2, 5.8, 17.0), widthVec: SIMD3(1, 0.3, 0), thickness: 1.6, rStart: 1.8, rEnd: 0.3) { _, _, z, _, _ in z > 13 ? glowCyanBright : VoxelCell(hex: 0x52D8FF, material: .crystal) }
        g.fillSpireBlade(from: SIMD3(4, 5, 1.5), to: SIMD3(2.2, 3.8, 11.4), widthVec: SIMD3(0, 1, 0), thickness: 1.3, rStart: 1.4, rEnd: 0.3) { _, _, _, _, _ in VoxelCell(hex: 0x4ED7F5, material: .crystal) }
        g.fillSpireBlade(from: SIMD3(8, 7, 1.5), to: SIMD3(10.0, 8.2, 13.0), widthVec: SIMD3(1, -0.4, 0), thickness: 1.4, rStart: 1.5, rEnd: 0.3) { _, _, _, _, _ in glowCyanBright }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6, -6, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildObsidianSpireCluster() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 24)
        let obs = VoxelCell(hex: 0x1D1A28, material: .metal)
        let obsHi = VoxelCell(hex: 0x38314A, material: .metal)
        let crystal = VoxelCell(hex: 0x8F4CFF, material: .crystal)
        let magma = VoxelCell(hex: 0xFF6B22, material: .emissive)
        g.fillCylinder(cx: 8, cy: 8, z0: 0, z1: 2, radius: 6.2) { x, y, z, _ in (x + y + z) % 3 == 0 ? obsHi : obs }
        g.fillSpireBlade(from: SIMD3(8, 8, 1.5), to: SIMD3(7.0, 9.2, 22.8), widthVec: SIMD3(1, 0.2, 0), thickness: 2.3, rStart: 3.1, rEnd: 0.4) { _, _, z, t, e in
            (e > 0.72 && z % 3 == 0) ? magma : (t > 0.65 ? obsHi : obs)
        }
        g.fillSpireBlade(from: SIMD3(4.5, 6.0, 1.0), to: SIMD3(1.8, 3.8, 13.5), widthVec: SIMD3(0.4, 1, 0), thickness: 1.6, rStart: 2.0, rEnd: 0.35) { _, _, _, t, _ in t > 0.6 ? crystal : obs }
        g.fillSpireBlade(from: SIMD3(11.5, 10.0, 1.0), to: SIMD3(14.2, 12.6, 15.8), widthVec: SIMD3(1, -0.3, 0), thickness: 1.7, rStart: 2.2, rEnd: 0.35) { _, _, _, t, _ in t > 0.55 ? magma : obsHi }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x3D3A52, strength: 0.28, mottle: 0.12, seed: 240)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildRuinedStonePillar() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 20)
        let moss = VoxelCell(hex: 0x5E7A55)
        g.fillBox(xRange: 1...8, yRange: 1...8, zRange: 0...2, stoneDark)
        g.fillBox(xRange: 2...7, yRange: 2...7, zRange: 3...3, stoneLight)
        g.fillCylinder(cx: 5.0, cy: 5.0, z0: 4, z1: 18, radius: 2.6) { x, y, z, d in
            let cut = 13 + Int(fHash(x, y, 7) * 5.0)
            if z > cut { return nil }
            if z == cut && fHash(x, y, z) > 0.45 { return moss }
            if d > 0.72 && (x == 5 || y == 5) && z % 2 == 0 { return stoneDark }
            return z < 7 && fHash(x, y, z) > 0.72 ? moss : (z % 4 == 0 ? stoneLight : stoneMid)
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF2E8D5, coolShadowHex: 0x454959, strength: 0.30, mottle: 0.12, seed: 241)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5, -5, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    static func buildCloudCluster() -> VoxelMeshData {
        // Soft layered storybook 34×24×14 cumulus puff (7 overlapping domes, sunlit cream crown, lavender-periwinkle belly!)
        var g = VoxelGrid(sizeX: 34, sizeY: 24, sizeZ: 14)
        let crown = VoxelCell(hex: 0xFFFBF0)
        let body = VoxelCell(hex: 0xF2F5FA)
        let midShade = VoxelCell(hex: 0xDCE5F2)
        let belly = VoxelCell(hex: 0xC6D4E8)
        let lobes: [(Float, Float, Float, Float, Float, Float)] = [
            (17.0, 12.0, 6.2, 9.6, 6.8, 4.8),
            (10.5, 13.0, 5.2, 6.8, 5.2, 3.8),
            (23.5, 11.4, 5.4, 7.2, 5.4, 4.0),
            (13.8, 8.8, 7.6, 5.4, 4.6, 3.8),
            (20.6, 14.4, 7.4, 5.6, 4.6, 3.6),
            (6.2, 11.0, 4.2, 4.4, 3.8, 2.8),
            (27.8, 12.4, 4.4, 4.4, 3.8, 2.8)
        ]
        for (cx, cy, cz, rx, ry, rz) in lobes {
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, cz), radii: SIMD3(rx, ry, rz)) { x, y, z, d in
                if d > 0.88 && fHash(x, y, z + 5) > 0.58 { return nil }
                if z >= 9 { return crown }
                if z >= 6 { return body }
                if z >= 4 { return midShade }
                return belly
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xFFF7E4, coolShadowHex: 0x9BB0CE, strength: 0.14, mottle: 0.05, seed: 263)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-17, -12, -6), voxelScale: 0.54)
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
        var g = VoxelGrid(sizeX: 44, sizeY: 36, sizeZ: 36)
        // Carved sandstone courtyard plinth with gilded border inlay
        g.fillCylinder(cx: 22, cy: 18, z0: 0, z1: 1, radius: 18.0) { _, _, z, d in
            d > 0.90 ? gold : (z == 0 ? stoneDark : stoneLight)
        }
        // Royal crimson & ivory striped storybook pavilion tent (2× scale!)
        for dz in 0...19 {
            let t = Float(dz) / 19.0
            let r = 13.0 * (1.0 - t * 0.90)
            g.fillCylinder(cx: 18, cy: 18, z0: 2 + dz, z1: 2 + dz, radius: r) { x, y, _, _ in
                let dx = Float(x) - 18.0, dy = Float(y) - 18.0
                if dz < 9 && dy < -3.0 && abs(dx) <= 4.5 { return nil }
                let ang = atan2(dy, dx)
                let stripe = Int(floor((ang + Float.pi) / (Float.pi / 6.0))) % 2 == 0
                if dz == 0 || dz == 8 || dz == 18 { return gold }
                return stripe ? tentRed : tentCream
            }
        }
        // Interior warm lantern glow visible inside open tent flaps
        g.fillBox(xRange: 16...20, yRange: 15...19, zRange: 2...5, glowWarm)
        // Tall gilded finial flagpole & crimson swallowtail pennant
        g.fillBox(xRange: 18...18, yRange: 18...18, zRange: 22...31, gold)
        g.fillBox(xRange: 19...27, yRange: 18...18, zRange: 26...30, tentRed)
        g.fillBox(xRange: 25...27, yRange: 18...18, zRange: 28...29, gold)
        // Glowing campfire ring & stacked supply crates beside tent
        g.fillCylinder(cx: 34, cy: 14, z0: 2, z1: 3, radius: 4.5) { _, _, _, d in d > 0.65 ? stoneDark : nil }
        g.fillSphere(cx: 34, cy: 14, cz: 4.8, rx: 2.3, ry: 2.3, rz: 3.4) { _, _, z, _ in z >= 6 ? glowFireCore : glowFire }
        g.fillBox(xRange: 31...36, yRange: 22...27, zRange: 2...7, woodMid)
        g.fillBox(xRange: 31...36, yRange: 22...27, zRange: 7...7, goldDark)
        g.fillBox(xRange: 6...7, yRange: 7...8, zRange: 2...11, woodDark)
        g.fillBox(xRange: 5...8, yRange: 6...9, zRange: 11...14, glowWarm)
        g.fillBox(xRange: 5...8, yRange: 6...9, zRange: 15...15, gold)
        g.applyPainterlySurfaceShading(warmLightHex: 0xFCEFD6, coolShadowHex: 0x5B648A, strength: 0.16, mottle: 0.08, seed: 301)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-22, -18, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    private static func buildWatchtowerLandmark() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 36, sizeY: 36, sizeZ: 56)
        // Stepped warm sandstone bastion base with corner quoins
        g.fillBox(xRange: 4...31, yRange: 4...31, zRange: 0...4, stoneDark)
        g.fillBox(xRange: 5...30, yRange: 5...30, zRange: 5...6, gold)
        for z in 7...27 {
            for y in 6...29 {
                for x in 6...29 {
                    let edge = x == 6 || x == 29 || y == 6 || y == 29
                    guard edge else { continue }
                    let corner = (x <= 8 || x >= 27) && (y <= 8 || y >= 27)
                    let isDoor = y == 6 && x >= 14 && x <= 21 && z <= 14
                    let isWin = (z >= 19 && z <= 24) && ((x >= 15 && x <= 20) && (y == 6 || y == 29) || (y >= 15 && y <= 20) && (x == 6 || x == 29))
                    if isDoor {
                        g.set(x, y, z, (z == 14 || x == 14 || x == 21) ? goldDark : woodDark)
                    } else if isWin {
                        g.set(x, y, z, (z == 24 && (x == 15 || x == 20 || y == 15 || y == 20)) ? woodDark : glowWarm)
                    } else if z == 16 || z == 17 {
                        g.set(x, y, z, woodDark)
                    } else if z > 17 {
                        g.set(x, y, z, corner ? woodDark : (((x + z) % 7 == 0 && (y == 6 || y == 29)) ? woodMid : (z % 2 == 0 ? plaster : plasterShade)))
                    } else {
                        g.set(x, y, z, corner ? stoneDark : (((x + y + z) % 3 == 0) ? stoneMid : stoneLight))
                    }
                }
            }
        }
        // Flower window boxes under upper glowing stained-glass windows!
        for sy in [5, 30] {
            g.fillBox(xRange: 14...21, yRange: sy...sy, zRange: 18...18, woodMid)
            for fx in 15...20 {
                g.set(fx, sy, 19, fx % 2 == 0 ? VoxelCell(hex: 0xF29BB2, material: .foliage) : VoxelCell(hex: 0x6F9A7F, material: .foliage))
            }
        }
        // Overhanging timber balcony with gilded balustrade
        g.fillBox(xRange: 2...33, yRange: 2...33, zRange: 28...29) { x, y, _ in
            (x == 2 || x == 33 || y == 2 || y == 33) ? gold : woodDark
        }
        g.fillBox(xRange: 2...33, yRange: 2...33, zRange: 30...31) { x, y, _ in
            let outer = x == 2 || x == 33 || y == 2 || y == 33
            guard outer else { return nil }
            return (x + y) % 3 == 0 ? gold : woodDark
        }
        // Grand crimson-terracotta pitched tiled roof with gilded ribs
        for step in 0...14 {
            let lo = 2 + step, hi = 33 - step, z = 32 + step
            for y in lo...hi {
                for x in lo...hi {
                    if x == lo || x == hi || y == lo || y == hi || step == 14 {
                        let isRib = (abs(x - lo) <= 1 && abs(y - lo) <= 1) || (abs(x - hi) <= 1 && abs(y - hi) <= 1)
                            || (abs(x - lo) <= 1 && abs(y - hi) <= 1) || (abs(x - hi) <= 1 && abs(y - lo) <= 1)
                        g.set(x, y, z, (step == 0 || isRib) ? gold : (((x + y + step) % 2 == 0) ? roofRedLight : roofRed))
                    }
                }
            }
        }
        // Tall gilded spire finial & fluttering royal crimson pennant
        g.fillBox(xRange: 17...18, yRange: 17...18, zRange: 47...53, gold)
        g.set(17, 17, 54, glowWarm)
        g.fillBox(xRange: 19...28, yRange: 17...18, zRange: 49...53, roofRedLight)
        g.fillBox(xRange: 25...28, yRange: 17...18, zRange: 51...52, gold)
        // Creeping emerald & sakura ivy along front corner walls
        g.fillRotatedEllipsoid(center: SIMD3(7, 5.5, 16), radii: SIMD3(3.6, 2.2, 7.5)) { x, y, z, d in
            d > 0.72 && fHash(x, y, z) > 0.5 ? nil : VoxelCell(hex: z > 18 ? 0x91B898 : 0x567F68, material: .foliage)
        }
        g.fillRotatedEllipsoid(center: SIMD3(28, 5.5, 10), radii: SIMD3(3.2, 2.0, 4.0)) { x, y, z, d in
            d > 0.72 && fHash(x, y, z) > 0.5 ? nil : VoxelCell(hex: 0xF5B5C8, material: .foliage)
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xFCEFD6, coolShadowHex: 0x5B648A, strength: 0.16, mottle: 0.08, seed: 302)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-18, -18, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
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
        // 2x Micro-voxel Reward Cottage with cream plaster, oak beams, flower boxes & emerald tile roof
        var g = VoxelGrid(sizeX: 36, sizeY: 32, sizeZ: 36)
        g.fillBox(xRange: 4...31, yRange: 4...27, zRange: 0...3, stoneMid)
        g.fillBox(xRange: 5...30, yRange: 5...26, zRange: 4...4, gold)
        g.fillBox(xRange: 6...29, yRange: 6...25, zRange: 5...19) { x, y, z in
            let edge = x == 6 || x == 29 || y == 6 || y == 25
            guard edge else { return nil }
            let corner = (x <= 7 || x >= 28) && (y <= 7 || y >= 24)
            if y == 6 && x >= 14 && x <= 21 && z <= 13 { return (z == 13 || x == 14 || x == 21) ? goldDark : woodDark }
            if (z >= 10 && z <= 14) && (((x >= 9 && x <= 12) || (x >= 23 && x <= 26)) && y == 6 || (y >= 14 && y <= 17) && (x == 6 || x == 29)) { return glowWarm }
            if z == 12 && ((x % 6 == 0) || (y % 6 == 0)) { return woodMid }
            return corner ? woodMid : (z % 2 == 0 ? plaster : plasterShade)
        }
        // Flower boxes under front windows
        for bx in [9, 23] {
            g.fillBox(xRange: bx...(bx + 3), yRange: 5...5, zRange: 9...9, woodMid)
            for fx in bx...(bx + 3) { g.set(fx, 5, 10, fx % 2 == 0 ? VoxelCell(hex: 0xF29BB2, material: .foliage) : VoxelCell(hex: 0x6F9A7F, material: .foliage)) }
        }
        // Gabled emerald roof with gilded ridge beam
        for step in 0...12 {
            let z = 20 + step, loY = 2 + step, hiY = 29 - step
            guard loY <= hiY else { break }
            for x in 4...31 {
                for y in loY...hiY {
                    if y == loY || y == hiY || step == 12 {
                        let trim = step == 0 || step == 12 || x == 4 || x == 31
                        g.set(x, y, z, trim ? gold : (((x + y + step) % 2 == 0) ? roofGreenLight : roofGreen))
                    } else if x == 5 || x == 30 {
                        g.set(x, y, z, plasterShade)
                    }
                }
            }
        }
        g.fillBox(xRange: 24...27, yRange: 19...22, zRange: 24...34, stoneDark)
        g.fillBox(xRange: 23...28, yRange: 18...23, zRange: 34...35, stoneLight)
        g.fillBox(xRange: 8...13, yRange: 2...4, zRange: 4...7, gold)
        g.set(10, 2, 6, glowWarm); g.set(11, 2, 6, glowWarm)
        g.applyPainterlySurfaceShading(warmLightHex: 0xFCEFD6, coolShadowHex: 0x5B648A, strength: 0.16, mottle: 0.08, seed: 304)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-18, -16, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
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
        var g = VoxelGrid(sizeX: 36, sizeY: 32, sizeZ: 40)
        // Stepped ivory marble dais with antique-gold border inlay
        g.fillCylinder(cx: 18, cy: 16, z0: 0, z1: 2, radius: 14.8) { _, _, z, d in d > 0.90 ? gold : (z == 0 ? stoneMid : marbleLight) }
        g.fillCylinder(cx: 18, cy: 16, z0: 3, z1: 4, radius: 12.6) { _, _, z, d in d > 0.88 && z == 4 ? gold : marbleMid }
        // 6 graceful fluted marble pillars with gilded capitals
        for i in 0..<6 {
            let a = Float(i) * (Float.pi * 2.0 / 6.0)
            let px = 18.0 + cos(a) * 9.8, py = 16.0 + sin(a) * 9.8
            g.fillCylinder(cx: px, cy: py, z0: 5, z1: 20, radius: 1.35) { _, _, z, _ in (z <= 6 || z == 13 || z >= 19) ? gold : marbleLight }
        }
        // Ornate peacock-teal scalloped dome with antique-gold ribs & sakura eaves
        g.fillCylinder(cx: 18, cy: 16, z0: 21, z1: 22, radius: 13.0) { _, _, _, d in d > 0.82 ? gold : marbleLight }
        g.fillSphere(cx: 18, cy: 16, cz: 22.5, rx: 12.2, ry: 11.4, rz: 10.6) { x, y, z, _ in
            guard z >= 23 else { return nil }
            let ang = atan2(Float(y) - 16.0, Float(x) - 18.0)
            return abs(sin(ang * 3.0)) < 0.16 ? gold : ((z % 3 == 0) ? roofBlue : roofBlueLight)
        }
        g.fillBox(xRange: 17...19, yRange: 15...17, zRange: 33...36, gold)
        g.set(18, 16, 37, glowWarm)
        // Floating luminous rose-crystal shrine lantern inside open colonnade
        g.fillSphere(cx: 18, cy: 16, cz: 11.5, rx: 2.8, ry: 2.8, rz: 3.4) { _, _, z, _ in z > 12 ? glowWarm : glowCyanBright }
        for i in 0..<6 {
            let a = Float(i) * (Float.pi * 2.0 / 6.0) + 0.52
            g.fillRotatedEllipsoid(center: SIMD3(18 + cos(a) * 11.8, 16 + sin(a) * 11.8, 22.5), radii: SIMD3(3.2, 2.8, 2.4)) { x, y, z, d in
                d > 0.72 && fHash(x, y, z) > 0.52 ? nil : VoxelCell(hex: z > 22 ? 0xFAD4DF : 0xE68FA8, material: .foliage)
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xFCEFD6, coolShadowHex: 0x5B648A, strength: 0.16, mottle: 0.08, seed: 303)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-18, -16, 0), voxelScale: 0.50, skipBottomFaceAtZ0: true)
    }

    // MARK: Sky Island Sculpted Landmarks

    private static func buildSkyCampDock() -> VoxelMeshData {
        // Winged golden-marble celestial gate (replaces boxy arch block!)
        var g = VoxelGrid(sizeX: 24, sizeY: 18, sizeZ: 22)
        let goldM = VoxelCell(hex: 0xF0C24A, material: .metal)
        let cyanC = VoxelCell(hex: 0x62E6FF, material: .crystal)
        // Stepped octagonal marble plinth
        for z in 0...2 {
            let r: Float = 9.5 - Float(z) * 0.9
            g.fillCylinder(cx: 12, cy: 9, z0: z, z1: z, radius: r) { x, y, zz, d in
                d > 0.85 ? (zz == 2 ? goldM : marbleMid) : marbleLight
            }
        }
        // Tapered fluted twin pillars
        for sx in [-1.0 as Float, 1.0 as Float] {
            g.fillCapsule(from: SIMD3(12 + sx * 5.2, 9, 3), to: SIMD3(12 + sx * 4.8, 9, 15.5), rStart: 1.8, rEnd: 1.25) { _, _, z, _ in z % 4 == 0 ? goldM : marbleLight }
            // Soaring swept celestial wing cornices
            g.fillSpireBlade(from: SIMD3(12 + sx * 3.8, 9, 15.6), to: SIMD3(12 + sx * 11.2, 9, 20.6), widthVec: SIMD3(0, 0, 1), thickness: 1.2, rStart: 1.8, rEnd: 0.4) { _, _, _, t, _ in t > 0.5 ? goldM : marbleLight }
        }
        // Curved golden arch lintel & floating crystal beacon
        g.fillBezierTube(p0: SIMD3(7.0, 9, 15.2), p1: SIMD3(12.0, 9, 18.8), p2: SIMD3(17.0, 9, 15.2), r0: 1.3, r1: 1.3, steps: 14) { _, _, _, _ in goldM }
        g.fillSpireBlade(from: SIMD3(12, 9, 6.0), to: SIMD3(12, 9, 12.6), widthVec: SIMD3(1, 0, 0), thickness: 1.3, rStart: 1.6, rEnd: 0.4) { _, _, _, _, _ in cyanC }
        g.fillSphere(cx: 12, cy: 9, cz: 9.2, rx: 1.1, ry: 1.1, rz: 1.6) { _, _, _, _ in glowCyanBright }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-12, -9, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildSkyBastion() -> VoxelMeshData {
        // Tapered buttressed white-marble & sapphire-spire citadel (replaces boxy tower!)
        var g = VoxelGrid(sizeX: 22, sizeY: 22, sizeZ: 34)
        let goldM = VoxelCell(hex: 0xF0C24A, material: .metal)
        let cyanC = VoxelCell(hex: 0x5CE6FF, material: .crystal)
        // Stepped octagonal foundation
        g.fillCylinder(cx: 11, cy: 11, z0: 0, z1: 3, radius: 9.4) { _, _, z, d in
            d > 0.86 ? (z == 3 ? goldM : marbleMid) : marbleLight
        }
        // Flying corner buttresses
        for (sx, sy) in [(-1.0 as Float, -1.0 as Float), (1, -1), (-1, 1), (1, 1)] {
            g.fillCapsule(from: SIMD3(11 + sx * 7.8, 11 + sy * 7.8, 3.0), to: SIMD3(11 + sx * 5.0, 11 + sy * 5.0, 16.5), rStart: 1.6, rEnd: 1.0) { _, _, z, _ in z >= 15 ? goldM : marbleLight }
        }
        // Tapered octagonal keep body with recessed glowing lancet windows
        for z in 4...18 {
            let t = Float(z - 4) / 14.0
            let r: Float = 6.8 - t * 1.4
            g.fillCylinder(cx: 11, cy: 11, z0: z, z1: z, radius: r) { x, y, zz, d in
                let dx = Float(x) - 10.5, dy = Float(y) - 10.5
                if d < 0.72 { return nil }
                if zz >= 8 && zz <= 14 && (abs(dx) < 1.1 || abs(dy) < 1.1) { return glowCyan }
                if y < 6 && abs(dx) < 1.8 && zz <= 8 { return goldDark }
                return (zz == 10 || zz == 17) ? goldM : marbleLight
            }
        }
        // Cantilevered golden balcony ring
        g.fillCylinder(cx: 11, cy: 11, z0: 17, z1: 18, radius: 6.4) { _, _, _, d in d > 0.76 ? goldM : marbleLight }
        // Soaring sapphire-blue ribbed conical spire + crystal finial
        g.fillCone(cx: 11, cy: 11, zBase: 19, height: 11, baseRadius: 6.0, topRadius: 0.9) { x, y, z, t in
            let rib = abs(Float(x) - 10.5) < 0.8 || abs(Float(y) - 10.5) < 0.8
            return rib ? goldM : (t > 0.55 ? roofBlueLight : VoxelCell(hex: 0x2665A8))
        }
        g.fillSpireBlade(from: SIMD3(11, 11, 29.0), to: SIMD3(11, 11, 33.8), widthVec: SIMD3(1, 0, 0), thickness: 1.0, rStart: 1.2, rEnd: 0.25) { _, _, _, _, _ in cyanC }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-11, -11, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildSkyBossSanctum() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 24, sizeY: 22, sizeZ: 30)
        let goldM = VoxelCell(hex: 0xF0C24A, material: .metal)
        let cyanC = VoxelCell(hex: 0x62ECFF, material: .crystal)
        g.fillCylinder(cx: 12, cy: 11, z0: 0, z1: 2, radius: 10.6) { _, _, z, d in d > 0.88 ? goldM : marbleLight }
        for (px, py) in [(4.5 as Float, 5.5 as Float), (19.5, 5.5), (4.5, 16.5), (19.5, 16.5)] {
            g.fillCapsule(from: SIMD3(px, py, 2.5), to: SIMD3(px + (12 - px) * 0.14, py + (11 - py) * 0.14, 18.0), rStart: 1.6, rEnd: 1.1) { _, _, z, _ in (z == 3 || z >= 16) ? goldM : marbleLight }
        }
        g.fillSphere(cx: 12, cy: 11, cz: 19, rx: 9.2, ry: 7.8, rz: 6.4) { _, _, z, _ in
            guard z >= 18 else { return nil }
            return z == 18 ? goldM : roofBlueLight
        }
        g.fillSpireBlade(from: SIMD3(12, 11, 5.0), to: SIMD3(12, 11, 16.5), widthVec: SIMD3(1, 0, 0), thickness: 1.8, rStart: 2.3, rEnd: 0.5) { _, _, _, _, _ in cyanC }
        g.fillSpireBlade(from: SIMD3(12, 11, 25.0), to: SIMD3(12, 11, 29.8), widthVec: SIMD3(1, 0, 0), thickness: 1.0, rStart: 1.2, rEnd: 0.25) { _, _, _, _, _ in glowCyanBright }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-12, -11, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
    }

    private static func buildSkyGazebo() -> VoxelMeshData {
        buildShrineLandmark()
    }

    private static func buildSkyWaystone() -> VoxelMeshData {
        buildSkyCrystalCluster()
    }

    private static func buildSkyRewardCache() -> VoxelMeshData {
        // Open-arch celestial pedestal shrine with floating crystal reliquary (replaces solid cube!)
        var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 20)
        let goldM = VoxelCell(hex: 0xF0C24A, material: .metal)
        let cyanC = VoxelCell(hex: 0x76F2FF, material: .crystal)
        g.fillCylinder(cx: 8, cy: 8, z0: 0, z1: 2, radius: 6.8) { _, _, z, d in d > 0.82 ? (z == 2 ? goldM : marbleMid) : marbleLight }
        for (sx, sy) in [(-1.0 as Float, -1.0 as Float), (1, -1), (-1, 1), (1, 1)] {
            g.fillCapsule(from: SIMD3(8 + sx * 4.4, 8 + sy * 4.4, 2.5), to: SIMD3(8 + sx * 4.0, 8 + sy * 4.0, 11.2), rStart: 1.0, rEnd: 0.8) { _, _, z, _ in (z == 3 || z >= 10) ? goldM : marbleLight }
        }
        g.fillCylinder(cx: 8, cy: 8, z0: 11, z1: 11, radius: 5.8) { _, _, _, d in d > 0.72 ? goldM : marbleLight }
        g.fillSphere(cx: 8, cy: 8, cz: 11.5, rx: 5.2, ry: 5.2, rz: 4.5) { _, _, z, _ in
            guard z >= 12 else { return nil }
            return z == 12 ? goldM : roofBlueLight
        }
        g.set(8, 8, 17, goldM); g.set(8, 8, 18, glowWarm)
        // Floating radiant diamond reliquary inside open arches
        g.fillSpireBlade(from: SIMD3(8, 8, 4.4), to: SIMD3(8, 8, 9.6), widthVec: SIMD3(1, 0, 0), thickness: 1.5, rStart: 1.8, rEnd: 0.35) { _, _, _, t, _ in t > 0.4 && t < 0.7 ? glowWarm : cyanC }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -8, 0), voxelScale: 1.0, skipBottomFaceAtZ0: true)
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
        var bossShieldMultiplier: Float = 1.06

        /// Scale adjustment when a large boss-chassis mesh spawns as a minion/mob, or a mob-chassis mesh spawns as a boss.
        func scaleMultiplier(forIsBoss isBoss: Bool) -> Float {
            if isLargeMesh && !isBoss { return 0.64 }
            if !isLargeMesh && isBoss { return 1.48 }
            return 1.0
        }
    }

    static func creatureProfile(for species: String, isBoss: Bool = false) -> VoxelCreatureProfile {
        switch species {
        // Large Boss-chassis species — animSpeed encodes Boss weapon style in Mode 3!
        case "thornTreant":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 1.8, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 29, bossShieldMultiplier: 1.22)
        case "crystalGolem":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 1.9, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 28, bossShieldMultiplier: 1.22)
        case "mushroomKing":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 3.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 27, bossShieldMultiplier: 1.22)
        case "caveTroll":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.3, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 28, bossShieldMultiplier: 1.22)
        case "goblinWarlord":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.8, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 28, bossShieldMultiplier: 1.22)
        case "eclipseBehemoth":
            return VoxelCreatureProfile(animMode: 3, animSpeed: 2.1, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 29, bossShieldMultiplier: 1.22)
        case "ruinDragon":
            return VoxelCreatureProfile(animMode: 10, animSpeed: 3.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 29, bossShieldMultiplier: 1.34)
        case "frostPhoenix":
            return VoxelCreatureProfile(animMode: 12, animSpeed: 3.8, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: true, heightVoxels: 30, bossShieldMultiplier: 1.34)
        // Mob/Minion-chassis species (12..20) — animSpeed encodes Humanoid weapon style in Mode 11!
        case "frostAlphaWolf":
            return VoxelCreatureProfile(animMode: 4, animSpeed: 9.8, animMoveOrWing: 0.7, frontIsPosY: true, isLargeMesh: false, heightVoxels: 18)
        case "wolf":
            return VoxelCreatureProfile(animMode: 4, animSpeed: 10.6, animMoveOrWing: 0.7, frontIsPosY: true, isLargeMesh: false, heightVoxels: 12)
        case "emberLizard":
            return VoxelCreatureProfile(animMode: 4, animSpeed: 10.2, animMoveOrWing: 0.7, frontIsPosY: true, isLargeMesh: false, heightVoxels: 11)
        case "stingWasp":
            return VoxelCreatureProfile(animMode: 12, animSpeed: 15.5, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 13)
        case "shadowOwl":
            return VoxelCreatureProfile(animMode: 12, animSpeed: 8.8, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 16)
        case "acornBandit":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 11.2, animMoveOrWing: 0.6, frontIsPosY: false, isLargeMesh: false, heightVoxels: 14)
        case "goblinArcher":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 12.2, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 14)
        case "goblinShaman":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 7.4, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 18)
        case "stoneGuardian":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 6.2, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 17)
        case "runeKnight":
            return VoxelCreatureProfile(animMode: 11, animSpeed: 9.0, animMoveOrWing: 0.5, frontIsPosY: false, isLargeMesh: false, heightVoxels: 20)
        case "bubbleCrab":
            return VoxelCreatureProfile(animMode: 13, animSpeed: 5.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 11)
        case "brambleSprite":
            return VoxelCreatureProfile(animMode: 13, animSpeed: 4.8, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 14)
        case "hopShroom":
            return VoxelCreatureProfile(animMode: 7, animSpeed: 5.6, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 12)
        case "slime":
            return VoxelCreatureProfile(animMode: 7, animSpeed: 5.2, animMoveOrWing: 1.0, frontIsPosY: false, isLargeMesh: false, heightVoxels: 11)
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
        return VoxelPainterlyCreatures.cachedCreature(species: species, isBoss: isBoss)
    }

    private static func _legacyUnusedSculptedCreature(species: String, isBoss: Bool) -> VoxelMeshData {
        switch species {
        // ===== 1. 捣蛋史莱姆 (slime) =====
        case "slime":
            return buildSculptedSlime(hex: 0x3FD0F5)

        // ===== 2. 蹦跳菇灵 (hopShroom — 30×30×30, voxelScale 0.40, front -Y, Mode 7) =====
        case "hopShroom":
            var g = VoxelGrid(sizeX: 30, sizeY: 30, sizeZ: 30)
            let stem = VoxelCell(hex: 0xDCD0B8)
            let stemShade = VoxelCell(hex: 0x8F7E68)
            let gill = VoxelCell(hex: 0x4CFF88, material: .emissive)
            let cap = VoxelCell(hex: 0x9E1E28)
            let capDark = VoxelCell(hex: 0x4A101B)
            let capHi = VoxelCell(hex: 0xDB3834)
            let spot = VoxelCell(hex: 0xFFC845, material: .emissive)
            let rootDark = VoxelCell(hex: 0x42352C)

            // Splayed gnarled root-claws (negative space underneath!)
            for i in 0..<5 {
                let a = Float(i) * (Float.pi * 2.0 / 5.0) + 0.3
                g.fillBezierTube(
                    p0: SIMD3(15.0 + cos(a) * 3.0, 15.0 + sin(a) * 3.0, 5.5),
                    p1: SIMD3(15.0 + cos(a) * 7.8, 15.0 + sin(a) * 7.8, 4.2),
                    p2: SIMD3(15.0 + cos(a) * 10.6, 15.0 + sin(a) * 10.6, 1.0),
                    r0: 2.0, r1: 0.85, steps: 10
                ) { _, _, z, _ in z <= 1 ? rootDark : stemShade }
            }
            // Crooked tapering fungal torso
            g.fillBezierTube(p0: SIMD3(15.0, 15.0, 4.0), p1: SIMD3(13.8, 16.0, 11.2), p2: SIMD3(15.4, 14.8, 18.8), r0: 4.8, r1: 3.6, steps: 14) { x, y, _, _ in
                (x + y) % 3 == 0 ? stemShade : stem
            }
            // Recessed dark brow shadow & glowing emerald predator eyes (-Y)
            g.carveEllipsoid(center: SIMD3(15.0, 10.5, 13.0), radii: SIMD3(4.5, 1.6, 2.0))
            for sx in [-1.0 as Float, 1.0 as Float] {
                g.fillSpireBlade(from: SIMD3(15.0 + sx * 1.4, 10.2, 12.2), to: SIMD3(15.0 + sx * 3.9, 10.8, 13.8), widthVec: SIMD3(0, 0, 1), thickness: 0.85, rStart: 0.9, rEnd: 0.35) { _, _, _, _, _ in gill }
            }
            // Asymmetrically tilted wavy-brimmed toadstool cap with fluted gills
            g.fillRotatedEllipsoid(center: SIMD3(15.2, 15.0, 18.8), radii: SIMD3(11.8, 11.4, 7.6), rotX: -0.18, rotY: 0.14) { x, y, z, d in
                if z < 16 { return nil }
                let dx = Float(x) - 15.2, dy = Float(y) - 15.0
                let ang = atan2(dy, dx)
                let wave = sin(ang * 7.0) * 0.9
                if Float(z) < 16.5 + wave { return nil }
                if z <= 17 { return (Int((ang * 6.0).rounded()) % 2 == 0) ? gill : capDark }
                if d > 0.86 && fHash(x / 2, y / 2, z / 2) > 0.82 { return spot }
                return z >= 23 ? capHi : (d > 0.88 ? capDark : cap)
            }
            // Sharp curling crest horns erupting from cap rim
            g.fillSpireBlade(from: SIMD3(18.0, 14.0, 23.0), to: SIMD3(22.2, 17.5, 29.0), widthVec: SIMD3(0, 1, 0), thickness: 1.2, rStart: 1.6, rEnd: 0.3) { _, _, _, t, _ in t > 0.7 ? spot : capDark }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-15, -15, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 3. 橡果盗贼鼠 (acornBandit — 32×34×42, voxelScale 0.40, front -Y, Mode 11, RIGGED) =====
        case "acornBandit":
            var g = VoxelGrid(sizeX: 32, sizeY: 34, sizeZ: 42)
            let fur = VoxelCell(hex: 0x6E492D)
            let furDark = VoxelCell(hex: 0x362216)
            let belly = VoxelCell(hex: 0xC9A880)
            let tunic = VoxelCell(hex: 0x2A2336)
            let cloak = VoxelCell(hex: 0x1D1E2C)
            let scarf = VoxelCell(hex: 0xD43342)
            let acornCap = VoxelCell(hex: 0x784920)
            let acornRim = VoxelCell(hex: 0xA46E3A)
            let leafPlume = VoxelCell(hex: 0x4DB852, material: .foliage)
            let steel = VoxelCell(hex: 0xBACBE0, material: .metal)
            let steelEdge = VoxelCell(hex: 0xE2EEFA, material: .metal)
            let goldM = VoxelCell(hex: 0xE6B845, material: .metal)
            let eye = VoxelCell(hex: 0xFFE642, material: .emissive)
            // Mode 11 pivots at 2.5x: center (16, 17), hip (16±4, 17, 10.5), shoulder (16±9.5, 16.5, 23), head (16, 17, 27.5), tail (16, 22.5, 22)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(16 + sx * 4.0, 17.5, 12.2), p1: SIMD3(16 + sx * 5.2, 15.6, 6.6), p2: SIMD3(16 + sx * 4.6, 14.8, 1.5), r0: 2.1, r1: 1.5, steps: 10) { _, _, z, _ in z < 4 ? furDark : tunic }
                    g.fillCapsule(from: SIMD3(16 + sx * 4.6, 15.2, 1.4), to: SIMD3(16 + sx * 5.2, 11.4, 1.2), rStart: 1.4, rEnd: 0.9) { _, _, _, _ in furDark }
                }
            }
            g.withBone(.torso) { g in
                // Lean crouched agile rogue torso (NOT a cylinder!)
                g.fillRotatedEllipsoid(center: SIMD3(16, 17.0, 17.8), radii: SIMD3(5.8, 4.6, 6.8), rotX: 0.16) { _, y, z, _ in
                    if z < 14 { return furDark }
                    return y < 14 ? belly : tunic
                }
                g.carveEllipsoid(center: SIMD3(16, 17.0, 12.2), radii: SIMD3(6.8, 5.4, 1.8))
                // Cross-belt + buckle + flowing crimson scarf collar
                g.fillCapsule(from: SIMD3(11.6, 12.2, 22.0), to: SIMD3(20.4, 12.6, 14.6), rStart: 0.95, rEnd: 0.95) { _, _, _, _ in acornRim }
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.0, 23.2), radii: SIMD3(6.4, 5.4, 2.0), rotX: -0.14) { _, _, _, _ in scarf }
                g.fillBox(xRange: 15...17, yRange: 11...12, zRange: 14...15, goldM)
            }
            g.withBone(.cape) { g in
                // Billowing asymmetric scarf tail trailing back (+Y)
                g.fillTrianglePlate(a: SIMD3(13.5, 20.5, 23.6), b: SIMD3(18.5, 20.5, 23.6), c: SIMD3(15.2, 31.0, 12.6), thickness: 0.9) { _, _, _, u, v in v > 0.6 ? furDark : scarf }
                g.fillTrianglePlate(a: SIMD3(15.5, 21.0, 23.0), b: SIMD3(20.0, 20.5, 22.6), c: SIMD3(21.4, 29.8, 14.2), thickness: 0.85) { _, _, _, _, _ in cloak }
            }
            g.withBone(.leftArm) { g in
                g.fillBezierTube(p0: SIMD3(10.0, 16.6, 22.8), p1: SIMD3(5.8, 14.0, 18.8), p2: SIMD3(4.8, 10.6, 17.6), r0: 2.0, r1: 1.5, steps: 10) { _, _, _, t in t > 0.7 ? fur : tunic }
                // Offhand serrated parrying dagger in Y-Z plane (edge facing -Y!)
                g.fillCapsule(from: SIMD3(4.8, 8.2, 17.4), to: SIMD3(4.8, 13.0, 17.4), rStart: 0.75, rEnd: 0.75) { _, _, _, _ in goldM }
                g.fillSpireBlade(from: SIMD3(4.8, 10.2, 18.0), to: SIMD3(4.8, 6.2, 28.8), widthVec: SIMD3(0, -1, 0), thickness: 0.85, rStart: 1.8, rEnd: 0.35) { _, y, _, _, e in (y <= 8 || e > 0.72) ? steelEdge : steel }
            }
            g.withBone(.rightArm) { g in
                g.fillBezierTube(p0: SIMD3(22.0, 16.6, 22.8), p1: SIMD3(25.8, 14.2, 20.6), p2: SIMD3(26.6, 10.4, 19.8), r0: 2.0, r1: 1.55, steps: 10) { _, _, _, t in t > 0.7 ? fur : tunic }
                // Gleaming curved assassin kukri aligned in Y-Z plane (razor edge facing -Y!)
                g.fillCapsule(from: SIMD3(26.6, 7.6, 19.2), to: SIMD3(26.6, 13.0, 19.2), rStart: 0.85, rEnd: 0.85) { _, _, _, _ in goldM }
                g.fillBezierTube(p0: SIMD3(26.6, 9.8, 19.8), p1: SIMD3(26.6, 5.2, 27.6), p2: SIMD3(26.6, 3.0, 35.8), r0: 1.5, r1: 0.45, steps: 12) { _, y, _, _ in y < 6 ? steelEdge : steel }
                g.fillTrianglePlate(a: SIMD3(26.6, 10.8, 20.0), b: SIMD3(26.6, 6.8, 20.4), c: SIMD3(26.6, 3.4, 34.4), thickness: 0.8) { _, _, _, u, v in u + v > 0.78 ? steelEdge : steel }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.2, 27.8), radii: SIMD3(5.8, 5.6, 4.8)) { _, _, _, _ in fur }
                // Pointed bandit snout & dark mask
                g.fillCapsule(from: SIMD3(16, 11.8, 26.8), to: SIMD3(16, 6.4, 25.4), rStart: 3.1, rEnd: 1.0) { _, y, _, _ in y < 8 ? furDark : belly }
                g.fillRotatedEllipsoid(center: SIMD3(16, 11.2, 28.6), radii: SIMD3(5.8, 2.2, 1.9)) { _, _, _, _ in cloak }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(16 + sx * 1.4, 9.8, 28.0), to: SIMD3(16 + sx * 4.4, 10.4, 29.2), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 0.7, rEnd: 0.3) { _, _, _, _, _ in eye }
                    g.fillRotatedEllipsoid(center: SIMD3(16 + sx * 6.4, 16.8, 31.8), radii: SIMD3(2.8, 1.3, 3.2), rotZ: -sx * 0.36) { _, _, _, _ in furDark }
                }
                // Iconic tilted notched acorn-cap hood + curved stem + vibrant leaf plume!
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.6, 32.0), radii: SIMD3(8.0, 7.6, 4.6), rotX: -0.24, rotY: 0.14) { x, y, z, _ in
                    if z < 30 { return nil }
                    if z == 30 { return acornRim }
                    return (x + y + z) % 3 == 0 ? acornRim : acornCap
                }
                g.fillBezierTube(p0: SIMD3(16, 17.2, 35.8), p1: SIMD3(17.0, 18.8, 38.6), p2: SIMD3(19.0, 20.6, 39.8), r0: 1.2, r1: 0.55, steps: 8) { _, _, _, _ in acornRim }
                g.fillSpireBlade(from: SIMD3(19.2, 19.2, 34.4), to: SIMD3(25.2, 24.4, 38.8), widthVec: SIMD3(0, 0, 1), thickness: 0.85, rStart: 2.0, rEnd: 0.35) { _, _, _, _, _ in leafPlume }
            }
            g.withBone(.tail) { g in
                // Sweeping fluffy arched S-curve tail
                g.fillBezierTube(p0: SIMD3(16, 21.0, 14.2), p1: SIMD3(17.5, 31.0, 18.6), p2: SIMD3(14.5, 29.8, 30.8), r0: 2.2, r1: 3.1, steps: 18) { _, y, z, t in
                    t > 0.78 ? belly : ((y + z) % 3 == 0 ? fur : furDark)
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-16, -17, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 4. 溪畔泡泡蟹 (bubbleCrab — 40×34×28, voxelScale 0.40, front -Y, Mode 13, RIGGED) =====
        case "bubbleCrab":
            var g = VoxelGrid(sizeX: 40, sizeY: 34, sizeZ: 28)
            let shell = VoxelCell(hex: 0xBA2F2A)
            let shellHi = VoxelCell(hex: 0xEA523E)
            let shellDark = VoxelCell(hex: 0x3A1920)
            let steel = VoxelCell(hex: 0xD2DDE8, material: .metal)
            let barnacle = VoxelCell(hex: 0x45DCF2, material: .crystal)
            let cream = VoxelCell(hex: 0xD8C5AD)
            let bubble = VoxelCell(hex: 0x62E6FF, alpha: 180, material: .translucent)
            let glint = VoxelCell(hex: 0xFFFFFF, material: .emissive)
            let eye = VoxelCell(hex: 0xFFE654, material: .emissive)
            // Mode 13 pivots: arms (20±9.5, 12.5, 9.5), legs (20±8, 17±3.5, 7.5), head (20, 12, 13.75)
            for sx in [-1.0 as Float, 1.0 as Float] {
                for (i, ly) in [13.5 as Float, 18.2, 22.8].enumerated() {
                    let legBone: VoxelBone = (sx < 0) ? (i == 0 ? .leftLeg : .hindLeft) : (i == 0 ? .rightLeg : .hindRight)
                    let spread = Float(i) * 1.8
                    g.withBone(legBone) { g in
                        g.fillBezierTube(
                            p0: SIMD3(20 + sx * 6.8, ly, 7.6),
                            p1: SIMD3(20 + sx * (13.4 + spread * 0.4), ly + Float(i) * 0.6, 10.6),
                            p2: SIMD3(20 + sx * (16.4 + spread * 0.6), ly + Float(i) * 1.4, 1.2),
                            r0: 1.8, r1: 0.75, steps: 12
                        ) { _, _, z, _ in z <= 2 ? shellDark : shell }
                        g.fillSpireBlade(from: SIMD3(20 + sx * (16.4 + spread * 0.6), ly + Float(i) * 1.4, 2.2), to: SIMD3(20 + sx * (17.8 + spread * 0.6), ly + Float(i) * 1.4, 0.4), widthVec: SIMD3(0, 1, 0), thickness: 0.7, rStart: 0.7, rEnd: 0.25) { _, _, _, _, _ in steel }
                    }
                }
            }
            g.withBone(.torso) { g in
                // Wide ridged armored crab carapace with jagged spines & turquoise crystal barnacles
                g.fillRotatedEllipsoid(center: SIMD3(20, 18.2, 8.8), radii: SIMD3(10.6, 8.4, 5.2)) { x, y, z, d in
                    if z < 5 { return cream }
                    if z >= 12 { return (x + y) % 3 == 0 ? shellHi : shell }
                    return d > 0.85 ? shellDark : shell
                }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(20 + sx * 8.6, 18.2, 10.4), to: SIMD3(20 + sx * 13.8, 19.6, 14.2), widthVec: SIMD3(0, 1, 0), thickness: 1.2, rStart: 1.8, rEnd: 0.35) { _, _, _, t, _ in t > 0.65 ? steel : shellDark }
                    g.fillSpireBlade(from: SIMD3(20 + sx * 5.2, 22.8, 11.4), to: SIMD3(20 + sx * 7.6, 26.8, 16.0), widthVec: SIMD3(1, 0, 0), thickness: 1.2, rStart: 1.5, rEnd: 0.35) { _, _, _, t, _ in t > 0.55 ? barnacle : shellDark }
                }
                // Turquoise coral-reef crystal barnacles clustered on shell top
                g.fillSpireBlade(from: SIMD3(17.2, 18.6, 12.6), to: SIMD3(14.8, 19.8, 18.8), widthVec: SIMD3(1, 0, 0), thickness: 1.3, rStart: 1.6, rEnd: 0.35) { _, _, _, _, _ in barnacle }
                g.fillSpireBlade(from: SIMD3(22.8, 20.0, 12.2), to: SIMD3(25.2, 21.8, 17.2), widthVec: SIMD3(0, 1, 0), thickness: 1.1, rStart: 1.4, rEnd: 0.3) { _, _, _, _, _ in barnacle }
            }
            // ASYMMETRIC fierce claws: LEFT giant serrated crusher + RIGHT sharp blade-snapper!
            g.withBone(.leftArm) { g in
                g.fillBezierTube(p0: SIMD3(11.6, 13.4, 8.8), p1: SIMD3(6.6, 9.6, 10.4), p2: SIMD3(6.2, 5.2, 9.2), r0: 2.3, r1: 3.1, steps: 10) { _, _, _, _ in shell }
                g.fillRotatedEllipsoid(center: SIMD3(5.8, 4.4, 9.8), radii: SIMD3(3.8, 4.6, 3.4), rotZ: 0.25) { _, _, z, _ in z > 11 ? shellHi : shell }
                g.fillSpireBlade(from: SIMD3(7.4, 3.6, 11.4), to: SIMD3(10.8, 0.8, 14.0), widthVec: SIMD3(0, 0, 1), thickness: 1.2, rStart: 1.8, rEnd: 0.35) { _, _, _, t, _ in t > 0.65 ? steel : shellHi }
                g.fillSpireBlade(from: SIMD3(4.2, 3.4, 8.2), to: SIMD3(7.4, 0.6, 7.6), widthVec: SIMD3(0, 0, 1), thickness: 1.1, rStart: 1.6, rEnd: 0.35) { _, _, _, t, _ in t > 0.65 ? steel : shellDark }
            }
            g.withBone(.rightArm) { g in
                g.fillBezierTube(p0: SIMD3(28.4, 13.4, 8.8), p1: SIMD3(32.8, 9.8, 10.6), p2: SIMD3(33.2, 5.6, 9.6), r0: 2.1, r1: 2.2, steps: 10) { _, _, _, _ in shell }
                g.fillSpireBlade(from: SIMD3(33.0, 6.2, 10.4), to: SIMD3(30.4, 0.8, 13.2), widthVec: SIMD3(0, 0, 1), thickness: 1.1, rStart: 1.7, rEnd: 0.3) { _, _, _, t, _ in t > 0.55 ? steel : shellHi }
                g.fillSpireBlade(from: SIMD3(33.4, 6.0, 8.6), to: SIMD3(30.6, 0.6, 7.8), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.5, rEnd: 0.3) { _, _, _, t, _ in t > 0.55 ? steel : shellDark }
            }
            g.withBone(.head) { g in
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillCapsule(from: SIMD3(20 + sx * 3.4, 12.6, 11.4), to: SIMD3(20 + sx * 4.4, 10.8, 16.4), rStart: 1.0, rEnd: 0.85) { _, _, _, _ in shellDark }
                    g.fillSphere(cx: 20 + sx * 4.4, cy: 10.2, cz: 16.6, rx: 1.4, ry: 1.3, rz: 1.3) { _, _, _, _ in eye }
                }
            }
            g.withBone(.crest) { g in
                g.fillSphere(cx: 15.2, cy: 18.0, cz: 22.8, rx: 2.4, ry: 2.4, rz: 2.4) { x, y, z, d in d > 0.65 ? ((x == 14 && z >= 24 && y < 18) ? glint : bubble) : nil }
                g.fillSphere(cx: 25.0, cy: 20.6, cz: 24.4, rx: 2.0, ry: 2.0, rz: 2.0) { x, _, z, d in d > 0.62 ? ((x == 24 && z >= 25) ? glint : bubble) : nil }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-20, -17, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 5. 森林狼 (wolf — 34×52×36, voxelScale 0.40, CRITICAL: front +Y, tail -Y, Mode 4, RIGGED) =====
        // ===== 15. 暗霜狼王 (frostAlphaWolf — 36×56×42, voxelScale 0.40, front +Y, Mode 4, RIGGED) =====
        case "wolf", "frostAlphaWolf":
            let isAlpha = species == "frostAlphaWolf"
            var g = VoxelGrid(sizeX: isAlpha ? 36 : 34, sizeY: isAlpha ? 56 : 52, sizeZ: isAlpha ? 42 : 36)
            let cx: Float = isAlpha ? 18.0 : 17.0
            let cy: Float = isAlpha ? 28.0 : 26.0
            let fur = isAlpha ? VoxelCell(hex: 0x2E3F66) : VoxelCell(hex: 0x4D5668)
            let furDark = isAlpha ? VoxelCell(hex: 0x1A2540) : VoxelCell(hex: 0x292E3A)
            let belly = isAlpha ? VoxelCell(hex: 0xA8D4FF) : VoxelCell(hex: 0x8F98A8)
            let ice = VoxelCell(hex: 0x4FE0FF, material: .crystal)
            let iceBright = VoxelCell(hex: 0xC4F9FF, material: .emissive)
            let fang = VoxelCell(hex: 0xF5F2EA)
            let eye = isAlpha ? VoxelCell(hex: 0x5CEEFF, material: .emissive) : VoxelCell(hex: 0xFFCE3B, material: .emissive)
            // Mode 4 pivots (2.5x): front y = cy+8, z = 13.5; hind y = cy-7, z = 13.5; head y = cy+9.5, z = 19; jaw y = cy+13, z = 20.5; tail y = cy-10.5, z = 15.5
            for (sx, fb, hb) in [(-1.0 as Float, VoxelBone.leftLeg, VoxelBone.hindLeft), (1.0, .rightLeg, .hindRight)] {
                g.withBone(fb) { g in
                    // Sleek long articulated muscular digitigrade forelegs
                    g.fillBezierTube(p0: SIMD3(cx + sx * 4.8, cy + 8.0, 15.5), p1: SIMD3(cx + sx * 5.6, cy + 6.4, 8.2), p2: SIMD3(cx + sx * 5.0, cy + 8.6, 1.5), r0: isAlpha ? 2.5 : 2.2, r1: 1.4, steps: 12) { _, _, z, _ in z < 4 ? belly : furDark }
                    g.fillCapsule(from: SIMD3(cx + sx * 5.0, cy + 8.6, 1.4), to: SIMD3(cx + sx * 5.0, cy + 12.2, 1.1), rStart: 1.3, rEnd: 0.75) { _, _, _, _ in belly }
                }
                g.withBone(hb) { g in
                    // Swept angular predatory hind legs
                    g.fillBezierTube(p0: SIMD3(cx + sx * 4.8, cy - 7.0, 16.0), p1: SIMD3(cx + sx * 5.8, cy - 11.4, 9.0), p2: SIMD3(cx + sx * 5.0, cy - 6.8, 1.5), r0: isAlpha ? 2.7 : 2.4, r1: 1.35, steps: 14) { _, _, z, _ in z < 4 ? belly : furDark }
                    g.fillCapsule(from: SIMD3(cx + sx * 5.0, cy - 6.8, 1.4), to: SIMD3(cx + sx * 5.0, cy - 3.0, 1.1), rStart: 1.3, rEnd: 0.75) { _, _, _, _ in belly }
                }
            }
            g.withBone(.torso) { g in
                // Long predatory dire-wolf silhouette (length ≈ 1.8× height!) — deep ribcage tapering to lean flank!
                g.fillRotatedEllipsoid(center: SIMD3(cx, cy + 5.0, 17.5), radii: SIMD3(isAlpha ? 7.2 : 6.2, 8.8, isAlpha ? 6.4 : 5.4), rotX: -0.14) { _, _, z, _ in z < 14 ? belly : fur }
                g.fillRotatedEllipsoid(center: SIMD3(cx, cy - 5.2, 17.2), radii: SIMD3(isAlpha ? 5.6 : 4.8, 7.6, isAlpha ? 4.8 : 4.2), rotX: 0.10) { _, _, z, _ in z < 14 ? belly : furDark }
                // Lean arched belly tuck-up!
                g.carveEllipsoid(center: SIMD3(cx, cy - 5.0, 11.4), radii: SIMD3(6.5, 6.4, 2.8))
                // Swept dorsal fur/frost ridge spines
                let spineCount = isAlpha ? 5 : 4
                for i in 0..<spineCount {
                    let sy = cy + 6.5 - Float(i) * 4.4
                    let h: Float = isAlpha ? (8.2 - Float(i) * 0.6) : (4.2 - Float(i) * 0.3)
                    g.fillSpireBlade(from: SIMD3(cx, sy, 21.6), to: SIMD3(cx, sy - 4.4, 21.6 + h), widthVec: SIMD3(0, 1, 0), thickness: isAlpha ? 1.4 : 1.0, rStart: isAlpha ? 2.1 : 1.4, rEnd: 0.35) { _, _, _, t, _ in
                        isAlpha ? (t > 0.65 ? iceBright : ice) : furDark
                    }
                }
                if isAlpha {
                    // Dramatic sweeping frost-crystal collar mane
                    for sx in [-1.0 as Float, 1.0 as Float] {
                        for k in 0..<4 {
                            let ang = Float(k) * 0.42 - 0.15
                            g.fillSpireBlade(from: SIMD3(cx + sx * 4.8, cy + 8.0, 18.8 + Float(k) * 1.6), to: SIMD3(cx + sx * (12.8 + Float(k) * 0.8), cy + 1.8 - Float(k) * 1.8, 22.8 + Float(k) * 3.0), widthVec: SIMD3(0, 0, 1), thickness: 1.3, rStart: 2.0, rEnd: 0.35) { _, _, _, t, _ in t > 0.6 ? iceBright : ice }
                        }
                    }
                }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(cx, cy + 11.4, 22.0), radii: SIMD3(isAlpha ? 5.6 : 4.8, 6.2, isAlpha ? 5.0 : 4.4)) { _, _, _, _ in fur }
                // Sleek snarling pointed snout (+Y)
                g.fillCapsule(from: SIMD3(cx, cy + 14.0, 21.8), to: SIMD3(cx, cy + 23.4, 20.6), rStart: 3.4, rEnd: 1.25) { _, y, _, _ in y > Int(cy + 21) ? furDark : fur }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    // Sharp alert swept ears
                    g.fillSpireBlade(from: SIMD3(cx + sx * 3.6, cy + 10.6, 25.0), to: SIMD3(cx + sx * 5.8, cy + 6.6, isAlpha ? 36.2 : 32.0), widthVec: SIMD3(0, 1, 0), thickness: 1.2, rStart: 2.2, rEnd: 0.35) { _, _, _, t, _ in (isAlpha && t > 0.65) ? ice : furDark }
                    // Piercing slit predator eyes
                    g.fillSpireBlade(from: SIMD3(cx + sx * 1.8, cy + 16.0, 23.4), to: SIMD3(cx + sx * 4.4, cy + 15.2, 24.4), widthVec: SIMD3(0, 0, 1), thickness: 0.75, rStart: 0.85, rEnd: 0.35) { _, _, _, _, _ in eye }
                    // Upper fangs
                    g.fillSpireBlade(from: SIMD3(cx + sx * 1.8, cy + 20.8, 20.0), to: SIMD3(cx + sx * 1.8, cy + 21.2, 17.6), widthVec: SIMD3(0, 1, 0), thickness: 0.6, rStart: 0.65, rEnd: 0.25) { _, _, _, _, _ in fang }
                }
            }
            g.withBone(.jaw) { g in
                g.fillCapsule(from: SIMD3(cx, cy + 13.6, 19.6), to: SIMD3(cx, cy + 22.0, 18.6), rStart: 2.2, rEnd: 1.0) { _, _, _, _ in belly }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillCapsule(from: SIMD3(cx + sx * 1.5, cy + 20.2, 19.2), to: SIMD3(cx + sx * 1.5, cy + 20.8, 20.8), rStart: 0.5, rEnd: 0.28) { _, _, _, _ in fang }
                }
            }
            g.withBone(.tail) { g in
                // Long sweeping plumed brush tail (-Y)
                g.fillBezierTube(p0: SIMD3(cx, cy - 10.6, 18.0), p1: SIMD3(cx, cy - 19.2, isAlpha ? 24.6 : 19.2), p2: SIMD3(cx, cy - (isAlpha ? 26.8 : 24.4), isAlpha ? 33.4 : 23.0), r0: 2.4, r1: isAlpha ? 3.2 : 1.6, steps: 18) { _, _, _, t in
                    isAlpha ? (t > 0.68 ? iceBright : (t > 0.35 ? ice : furDark)) : (t > 0.72 ? belly : furDark)
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-cx, -cy, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 6. 哥布林弓手 (goblinArcher — 32×34×42, voxelScale 0.40, front -Y, Mode 11, RIGGED) =====
        case "goblinArcher":
            var g = VoxelGrid(sizeX: 32, sizeY: 34, sizeZ: 42)
            let skin = VoxelCell(hex: 0x528F36)
            let skinDark = VoxelCell(hex: 0x2F5620)
            let hood = VoxelCell(hex: 0x274F30)
            let hoodHi = VoxelCell(hex: 0x3E7548)
            let cloak = VoxelCell(hex: 0x2C261F)
            let woodMid = VoxelCell(hex: 0x8F5E34)
            let horn = VoxelCell(hex: 0xC9BEA8)
            let stringCol = VoxelCell(hex: 0xECE5D3)
            let poison = VoxelCell(hex: 0x7CFF3B, material: .emissive)
            let eye = VoxelCell(hex: 0xFFDC3B, material: .emissive)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(16 + sx * 4.0, 17.5, 11.8), p1: SIMD3(16 + sx * 4.8, 15.8, 6.2), p2: SIMD3(16 + sx * 4.2, 16.0, 1.5), r0: 1.9, r1: 1.4, steps: 10) { _, _, z, _ in z < 4 ? cloak : skinDark }
                    g.fillCapsule(from: SIMD3(16 + sx * 4.2, 16.0, 1.4), to: SIMD3(16 + sx * 4.6, 12.2, 1.1), rStart: 1.3, rEnd: 0.85) { _, _, _, _ in cloak }
                }
            }
            g.withBone(.torso) { g in
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.8, 17.6), radii: SIMD3(5.6, 4.4, 6.4), rotX: 0.14) { _, _, z, _ in z < 15 ? cloak : hood }
                g.carveEllipsoid(center: SIMD3(16, 17.0, 12.2), radii: SIMD3(6.6, 5.4, 1.6))
                g.fillCapsule(from: SIMD3(11.4, 12.4, 22.0), to: SIMD3(20.6, 12.8, 14.4), rStart: 0.9, rEnd: 0.9) { _, _, _, _ in woodMid }
            }
            g.withBone(.cape) { g in
                // Ragged asymmetric scout cloak + leather quiver with feathered arrows
                g.fillTrianglePlate(a: SIMD3(12.2, 20.6, 22.6), b: SIMD3(20.0, 20.6, 22.6), c: SIMD3(14.0, 29.0, 10.6), thickness: 0.95) { _, _, _, _, _ in cloak }
                g.fillCapsule(from: SIMD3(19.0, 21.0, 15.0), to: SIMD3(22.4, 22.2, 25.0), rStart: 2.0, rEnd: 1.8) { _, _, _, _ in woodMid }
                g.fillSpireBlade(from: SIMD3(21.8, 22.0, 25.0), to: SIMD3(23.4, 23.0, 29.4), widthVec: SIMD3(1, 0, 0), thickness: 0.7, rStart: 1.1, rEnd: 0.3) { _, _, _, _, _ in poison }
            }
            g.withBone(.leftArm) { g in
                g.fillBezierTube(p0: SIMD3(10.0, 16.6, 22.8), p1: SIMD3(6.0, 13.8, 18.8), p2: SIMD3(5.6, 10.4, 18.4), r0: 1.9, r1: 1.4, steps: 10) { _, _, _, t in t > 0.65 ? skin : cloak }
            }
            g.withBone(.rightArm) { g in
                g.fillBezierTube(p0: SIMD3(22.0, 16.6, 22.8), p1: SIMD3(25.6, 13.4, 20.6), p2: SIMD3(26.2, 9.0, 20.4), r0: 1.9, r1: 1.4, steps: 10) { _, _, _, t in t > 0.65 ? skin : cloak }
                // Tall dramatic horn-tipped composite recurve bow pointing straight -Y!
                g.fillBezierTube(p0: SIMD3(26.2, 11.4, 8.2), p1: SIMD3(27.6, 3.0, 20.4), p2: SIMD3(26.2, 11.4, 32.8), r0: 1.15, r1: 1.15, steps: 18) { _, _, _, t in (t < 0.16 || t > 0.84) ? horn : woodMid }
                g.fillCapsule(from: SIMD3(26.2, 11.8, 8.8), to: SIMD3(26.2, 11.8, 32.2), rStart: 0.55, rEnd: 0.55) { _, _, _, _ in stringCol }
                // Glowing emerald poison-tipped arrow pointing straight forward (-Y)!
                g.fillCapsule(from: SIMD3(26.2, 11.8, 20.4), to: SIMD3(26.2, 1.4, 20.4), rStart: 0.55, rEnd: 0.55) { _, _, _, _ in woodMid }
                g.fillSpireBlade(from: SIMD3(26.2, 3.8, 20.4), to: SIMD3(26.2, 0.2, 20.4), widthVec: SIMD3(0, 0, 1), thickness: 0.65, rStart: 1.3, rEnd: 0.25) { _, _, _, _, _ in poison }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.0, 27.6), radii: SIMD3(5.6, 5.4, 4.8)) { _, _, _, _ in skin }
                g.fillSpireBlade(from: SIMD3(16, 11.4, 27.2), to: SIMD3(16, 5.6, 25.2), widthVec: SIMD3(0, 0, 1), thickness: 1.2, rStart: 2.0, rEnd: 0.45) { _, _, _, _, _ in skinDark }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    // Huge jagged swept-back goblin ears
                    g.fillSpireBlade(from: SIMD3(16 + sx * 4.8, 16.4, 28.0), to: SIMD3(16 + sx * 14.8, 21.8, 32.8), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 2.2, rEnd: 0.35) { _, _, _, t, _ in t > 0.6 ? skinDark : skin }
                    g.fillSpireBlade(from: SIMD3(16 + sx * 1.4, 10.6, 27.8), to: SIMD3(16 + sx * 4.2, 11.2, 29.0), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 0.85, rEnd: 0.3) { _, _, _, _, _ in eye }
                }
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.8, 30.8), radii: SIMD3(7.0, 6.6, 4.8), rotX: -0.22) { _, _, z, _ in z < 28 ? nil : (z >= 33 ? hoodHi : hood) }
                g.fillBezierTube(p0: SIMD3(16, 18.8, 33.4), p1: SIMD3(16, 24.4, 38.2), p2: SIMD3(16, 30.0, 32.4), r0: 3.6, r1: 0.85, steps: 14) { _, _, _, _ in hood }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-16, -17, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 7. 毒刺大黄蜂 (stingWasp — 42×40×34, voxelScale 0.40, front -Y, Mode 12, RIGGED) =====
        case "stingWasp":
            var g = VoxelGrid(sizeX: 42, sizeY: 40, sizeZ: 34)
            let yellow = VoxelCell(hex: 0xEDA61A)
            let goldWarm = VoxelCell(hex: 0xB36D12)
            let black = VoxelCell(hex: 0x16121A, material: .metal)
            let wing = VoxelCell(hex: 0xC8F0FF, alpha: 155, material: .translucent)
            let wingVein = VoxelCell(hex: 0xFFFFFF, alpha: 220, material: .translucent)
            let eye = VoxelCell(hex: 0xFF2B2B, material: .emissive)
            let venom = VoxelCell(hex: 0x7CFF3B, material: .emissive)
            // Mode 12 wasp pivots (2.5x): wPivot (21±5.5, 17, 17), head (21, 12.5, 13), tail (21, 23.5, 12), legs (21±3.5, 18.5, 10.5)
            g.withBone(.torso) { g in
                g.fillRotatedEllipsoid(center: SIMD3(21, 16.5, 16.6), radii: SIMD3(4.8, 5.6, 4.6), rotX: -0.20) { _, y, z, _ in (y + z) % 3 == 0 ? black : goldWarm }
                g.fillSpireBlade(from: SIMD3(21, 15.8, 19.8), to: SIMD3(21, 21.0, 23.6), widthVec: SIMD3(1, 0, 0), thickness: 0.9, rStart: 1.8, rEnd: 0.35) { _, _, _, _, _ in black }
            }
            g.withBone(.tail) { g in
                // Tapered armored hornet wasp-waist -> sweeping curved abdomen -> massive neon-acid stinger!
                g.fillCapsule(from: SIMD3(21, 21.2, 15.2), to: SIMD3(21, 24.4, 14.2), rStart: 1.9, rEnd: 1.3) { _, _, _, _ in black }
                g.fillBezierTube(p0: SIMD3(21, 23.8, 14.4), p1: SIMD3(21, 32.8, 14.0), p2: SIMD3(21, 34.4, 5.2), r0: 4.0, r1: 2.6, steps: 18) { _, _, _, t in Int(t * 8.0) % 2 == 0 ? yellow : black }
                g.fillSpireBlade(from: SIMD3(21, 34.2, 5.6), to: SIMD3(21, 28.0, 0.6), widthVec: SIMD3(1, 0, 0), thickness: 1.2, rStart: 2.0, rEnd: 0.3) { _, _, _, t, _ in t > 0.25 ? venom : black }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(21, 10.6, 15.2), radii: SIMD3(4.2, 3.6, 4.0), rotX: 0.28) { _, _, _, _ in black }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillRotatedEllipsoid(center: SIMD3(21 + sx * 3.4, 9.0, 15.8), radii: SIMD3(1.8, 2.2, 2.6)) { _, _, _, _ in eye }
                    g.fillSpireBlade(from: SIMD3(21 + sx * 1.4, 8.6, 12.6), to: SIMD3(21 + sx * 3.2, 4.2, 9.8), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 1.1, rEnd: 0.25) { _, _, _, _, _ in black }
                    g.fillBezierTube(p0: SIMD3(21 + sx * 1.6, 9.2, 18.4), p1: SIMD3(21 + sx * 5.2, 4.6, 23.8), p2: SIMD3(21 + sx * 8.0, 2.0, 21.0), r0: 0.85, r1: 0.45, steps: 10) { _, _, _, _ in black }
                }
            }
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    for dy in [-1.2 as Float, 1.8] {
                        g.fillBezierTube(p0: SIMD3(21 + sx * 3.6, 17.5 + dy, 12.8), p1: SIMD3(21 + sx * 7.8, 16.2 + dy, 8.4), p2: SIMD3(21 + sx * 8.4, 15.2 + dy, 2.4), r0: 0.85, r1: 0.45, steps: 8) { _, _, _, _ in black }
                    }
                }
            }
            for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
                g.withBone(wb) { g in
                    // Wide sweeping razor blade-wings!
                    g.fillTrianglePlate(a: SIMD3(21 + sx * 3.2, 16.2, 19.8), b: SIMD3(21 + sx * 20.4, 24.4, 33.4), c: SIMD3(21 + sx * 16.4, 28.4, 23.0), thickness: 0.65) { _, _, _, u, v in (u > 0.72 || v < 0.14) ? wingVein : wing }
                    g.fillTrianglePlate(a: SIMD3(21 + sx * 3.4, 18.2, 18.8), b: SIMD3(21 + sx * 14.0, 26.8, 26.0), c: SIMD3(21 + sx * 10.2, 28.8, 19.0), thickness: 0.55) { _, _, _, u, _ in u > 0.65 ? wingVein : wing }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-21, -20, 0), voxelScale: 0.40)

        // ===== 8. 荆棘藤蔓妖 (brambleSprite — 34×32×42, voxelScale 0.40, front -Y, Mode 13, RIGGED) =====
        case "brambleSprite":
            var g = VoxelGrid(sizeX: 34, sizeY: 32, sizeZ: 42)
            let vine = VoxelCell(hex: 0x1F5C2A)
            let vineHi = VoxelCell(hex: 0x3D9440)
            let barkDark = VoxelCell(hex: 0x2B1E18)
            let thorn = VoxelCell(hex: 0x7CFF5C, material: .emissive)
            let petal = VoxelCell(hex: 0xB8183E)
            let petalHi = VoxelCell(hex: 0xFF3E6C)
            let core = VoxelCell(hex: 0x7CFF66, material: .emissive)
            let eye = VoxelCell(hex: 0xFFE84D, material: .emissive)
            // Mode 13 pivots: arms (17±9.5, 11.5, 9.5), legs (17±8, 16±3.5, 7.5), head (17, 11, 13.75)
            for i in 0..<4 {
                let a = Float(i) * Float.pi * 0.5 + 0.45
                let sx = cos(a) < 0 ? -1 : 1
                let sy = sin(a) < 0 ? -1 : 1
                let lb: VoxelBone = (sx < 0) ? (sy < 0 ? .leftLeg : .hindLeft) : (sy < 0 ? .rightLeg : .hindRight)
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(17 + cos(a) * 3.0, 16 + sin(a) * 3.0, 12.2), p1: SIMD3(17 + cos(a) * 9.8, 16 + sin(a) * 8.6, 6.2), p2: SIMD3(17 + cos(a) * 11.6, 16 + sin(a) * 10.6, 1.0), r0: 2.3, r1: 1.0, steps: 14) { _, _, z, _ in z < 3 ? barkDark : vine }
                }
            }
            g.withBone(.torso) { g in
                // Twisted hollow vine ribcage framing a blazing emerald soul-core!
                g.fillBezierTube(p0: SIMD3(17, 16, 10.0), p1: SIMD3(15.2, 16.8, 18.0), p2: SIMD3(17.8, 15.6, 25.0), r0: 4.8, r1: 4.2, steps: 16) { x, y, z, _ in (x + y + z) % 3 == 0 ? vineHi : vine }
                g.carveEllipsoid(center: SIMD3(17, 12.8, 18.2), radii: SIMD3(3.2, 2.8, 3.8))
                g.fillSpireBlade(from: SIMD3(17, 13.6, 14.8), to: SIMD3(17, 13.6, 21.8), widthVec: SIMD3(1, 0, 0), thickness: 1.4, rStart: 2.0, rEnd: 0.4) { _, _, _, _, _ in core }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(17 + sx * 4.4, 15.6, 22.8), to: SIMD3(17 + sx * 10.4, 17.6, 28.0), widthVec: SIMD3(0, 1, 0), thickness: 1.1, rStart: 1.6, rEnd: 0.3) { _, _, _, t, _ in t > 0.68 ? thorn : barkDark }
                }
            }
            for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
                g.withBone(ab) { g in
                    // Long wicked lash-vine claws arcing menacingly forward (-Y)!
                    g.fillBezierTube(p0: SIMD3(17 + sx * 4.6, 15.6, 20.6), p1: SIMD3(17 + sx * 12.2, 11.4, 18.0), p2: SIMD3(17 + sx * 13.8, 4.4, 16.0), r0: 1.8, r1: 0.9, steps: 14) { _, _, _, t in t > 0.72 ? thorn : vineHi }
                    g.fillSpireBlade(from: SIMD3(17 + sx * 13.4, 5.4, 16.2), to: SIMD3(17 + sx * 11.4, 0.8, 18.6), widthVec: SIMD3(0, 0, 1), thickness: 0.8, rStart: 1.2, rEnd: 0.25) { _, _, _, _, _ in thorn }
                }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(17, 15.2, 27.6), radii: SIMD3(4.8, 4.6, 4.4)) { _, _, _, _ in barkDark }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(17 + sx * 1.4, 10.6, 27.6), to: SIMD3(17 + sx * 3.8, 11.2, 28.8), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 0.85, rEnd: 0.3) { _, _, _, _, _ in eye }
                }
            }
            g.withBone(.crest) { g in
                // Wide blooming obsidian-crimson thorny rose crown!
                for i in 0..<7 {
                    let a = Float(i) * (Float.pi * 2.0 / 7.0)
                    g.fillSpireBlade(
                        from: SIMD3(17 + cos(a) * 2.4, 15.8 + sin(a) * 2.4, 30.8),
                        to: SIMD3(17 + cos(a) * 9.8, 15.8 + sin(a) * 9.8, 39.2),
                        widthVec: SIMD3(-sin(a), cos(a), 0), thickness: 1.15, rStart: 2.6, rEnd: 0.55
                    ) { _, _, _, t, _ in t > 0.62 ? petalHi : petal }
                }
                g.fillSpireBlade(from: SIMD3(17, 15.8, 31.2), to: SIMD3(17, 15.8, 40.4), widthVec: SIMD3(1, 0, 0), thickness: 1.6, rStart: 2.6, rEnd: 0.4) { _, _, _, t, _ in t > 0.4 ? core : petalHi }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-17, -16, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 9. 哥布林萨满 (goblinShaman — 32×34×44, voxelScale 0.40, front -Y, Mode 11, RIGGED) =====
        case "goblinShaman":
            var g = VoxelGrid(sizeX: 32, sizeY: 34, sizeZ: 44)
            let skin = VoxelCell(hex: 0x4A8C3C)
            let skinDark = VoxelCell(hex: 0x2B5422)
            let robe = VoxelCell(hex: 0x3E1A66)
            let robeHi = VoxelCell(hex: 0x6A30A6)
            let robeTrim = VoxelCell(hex: 0xE6A832, material: .metal)
            let woodDark = VoxelCell(hex: 0x4A301D)
            let bone = VoxelCell(hex: 0xDDD2BA)
            let orb = VoxelCell(hex: 0xFF5CFF, material: .emissive)
            let orbCrystal = VoxelCell(hex: 0xD85CFF, material: .crystal)
            let featherRed = VoxelCell(hex: 0xE63946)
            let teal = VoxelCell(hex: 0x3EF2FF, material: .emissive)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillCapsule(from: SIMD3(16 + sx * 3.6, 17.0, 9.0), to: SIMD3(16 + sx * 3.6, 17.0, 1.4), rStart: 1.9, rEnd: 1.6) { _, _, _, _ in robe }
                }
            }
            g.withBone(.torso) { g in
                g.fillCone(cx: 16, cy: 17, zBase: 4, height: 19, baseRadius: 7.4, topRadius: 4.4) { x, y, z, _ in
                    if z <= 6 { return robeTrim }
                    return (x + y + z) % 5 == 0 ? robeHi : robe
                }
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.5, 22.8), radii: SIMD3(7.4, 5.8, 2.2)) { _, _, _, _ in bone }
                g.fillSpireBlade(from: SIMD3(16, 11.4, 21.8), to: SIMD3(16, 10.6, 15.6), widthVec: SIMD3(1, 0, 0), thickness: 0.7, rStart: 1.6, rEnd: 0.4) { _, _, _, _, _ in robeTrim }
            }
            g.withBone(.leftArm) { g in
                g.fillBezierTube(p0: SIMD3(9.8, 16.6, 22.8), p1: SIMD3(5.6, 13.8, 18.8), p2: SIMD3(5.2, 10.4, 17.6), r0: 2.0, r1: 1.4, steps: 10) { _, _, _, t in t > 0.7 ? skin : robe }
                g.fillSphere(cx: 5.0, cy: 9.8, cz: 18.4, rx: 1.4, ry: 1.4, rz: 1.4) { _, _, _, _ in teal }
            }
            g.withBone(.rightArm) { g in
                g.fillBezierTube(p0: SIMD3(22.2, 16.6, 22.8), p1: SIMD3(25.8, 13.6, 20.6), p2: SIMD3(26.4, 10.2, 20.0), r0: 2.0, r1: 1.45, steps: 10) { _, _, _, t in t > 0.7 ? skin : robe }
                // Twisted gnarled bone totem-staff topped with floating arcane crystal orb!
                g.fillBezierTube(p0: SIMD3(26.4, 10.6, 3.0), p1: SIMD3(27.8, 8.2, 18.8), p2: SIMD3(26.0, 9.6, 33.4), r0: 1.1, r1: 0.95, steps: 18) { _, _, _, t in t > 0.7 ? bone : woodDark }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillBezierTube(p0: SIMD3(26.0, 9.6, 31.8), p1: SIMD3(26.0 + sx * 4.4, 9.0, 35.0), p2: SIMD3(26.0 + sx * 2.6, 9.0, 40.6), r0: 0.9, r1: 0.45, steps: 10) { _, _, _, _ in bone }
                }
                g.fillSpireBlade(from: SIMD3(26.0, 9.2, 33.4), to: SIMD3(26.0, 9.2, 41.2), widthVec: SIMD3(1, 0, 0), thickness: 1.8, rStart: 2.3, rEnd: 0.4) { _, _, _, t, _ in t > 0.35 && t < 0.72 ? orb : orbCrystal }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(16, 16.0, 27.6), radii: SIMD3(5.6, 5.4, 4.8)) { _, _, _, _ in skin }
                // Wide horned bone ceremonial skull-mask (-Y)
                g.fillRotatedEllipsoid(center: SIMD3(16, 11.4, 27.8), radii: SIMD3(5.0, 2.0, 4.6)) { _, _, _, _ in bone }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillBezierTube(p0: SIMD3(16 + sx * 4.4, 16.2, 28.0), p1: SIMD3(16 + sx * 10.6, 18.0, 29.0), p2: SIMD3(16 + sx * 14.0, 20.0, 32.0), r0: 1.8, r1: 0.5, steps: 10) { _, _, _, t in t > 0.6 ? skinDark : skin }
                    g.fillSphere(cx: 16 + sx * 2.4, cy: 10.0, cz: 28.2, rx: 1.15, ry: 1.0, rz: 1.1) { _, _, _, _ in teal }
                    g.fillSpireBlade(from: SIMD3(16 + sx * 4.2, 13.0, 30.8), to: SIMD3(16 + sx * 9.8, 12.2, 37.8), widthVec: SIMD3(0, 1, 0), thickness: 1.0, rStart: 1.5, rEnd: 0.3) { _, _, _, _, _ in bone }
                }
                // Tall vibrant ritual feather crown
                g.fillSpireBlade(from: SIMD3(12.2, 18.0, 31.0), to: SIMD3(7.0, 24.4, 41.2), widthVec: SIMD3(0, 1, 0), thickness: 0.9, rStart: 2.0, rEnd: 0.35) { _, _, _, _, _ in robeTrim }
                g.fillSpireBlade(from: SIMD3(16.0, 18.6, 31.6), to: SIMD3(16.0, 25.4, 42.8), widthVec: SIMD3(1, 0, 0), thickness: 0.95, rStart: 2.2, rEnd: 0.35) { _, _, _, _, _ in featherRed }
                g.fillSpireBlade(from: SIMD3(19.8, 18.0, 31.0), to: SIMD3(25.0, 24.4, 41.2), widthVec: SIMD3(0, 1, 0), thickness: 0.9, rStart: 2.0, rEnd: 0.35) { _, _, _, _, _ in teal }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-16, -17, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 10. 灰烬火蜥蜴 (emberLizard — 32×46×28, voxelScale 0.40, CRITICAL: front +Y, tail -Y, Mode 4, RIGGED) =====
        case "emberLizard":
            var g = VoxelGrid(sizeX: 32, sizeY: 46, sizeZ: 28)
            let scaleDark = VoxelCell(hex: 0x26151B, material: .metal)
            let scaleRed = VoxelCell(hex: 0xA8241C)
            let scaleHi = VoxelCell(hex: 0xD94524)
            let belly = VoxelCell(hex: 0xE68832)
            let magma = VoxelCell(hex: 0xFF6B1A, material: .emissive)
            let flame = VoxelCell(hex: 0xFFE84F, material: .emissive)
            // Mode 4 lizard pivots (2.5x): front y = 29, z = 7; hind y = 17.5, z = 7; head y = 31.5, z = 11.5; jaw y = 34, z = 11; tail y = 15.5, z = 9.5
            for (sx, fb, hb) in [(-1.0 as Float, VoxelBone.leftLeg, VoxelBone.hindLeft), (1.0, .rightLeg, .hindRight)] {
                g.withBone(fb) { g in
                    g.fillBezierTube(p0: SIMD3(16 + sx * 5.4, 29.0, 8.2), p1: SIMD3(16 + sx * 11.6, 31.2, 7.0), p2: SIMD3(16 + sx * 12.2, 32.8, 1.4), r0: 2.4, r1: 1.4, steps: 12) { _, _, z, _ in z <= 2 ? scaleRed : scaleDark }
                    g.fillSpireBlade(from: SIMD3(16 + sx * 12.2, 32.8, 1.4), to: SIMD3(16 + sx * 14.8, 35.6, 0.8), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 1.0, rEnd: 0.25) { _, _, _, _, _ in belly }
                }
                g.withBone(hb) { g in
                    g.fillBezierTube(p0: SIMD3(16 + sx * 5.4, 17.5, 8.2), p1: SIMD3(16 + sx * 11.8, 15.4, 7.0), p2: SIMD3(16 + sx * 12.2, 16.2, 1.4), r0: 2.5, r1: 1.45, steps: 12) { _, _, z, _ in z <= 2 ? scaleRed : scaleDark }
                    g.fillSpireBlade(from: SIMD3(16 + sx * 12.2, 16.2, 1.4), to: SIMD3(16 + sx * 14.8, 18.8, 0.8), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 1.0, rEnd: 0.25) { _, _, _, _, _ in belly }
                }
            }
            g.withBone(.torso) { g in
                g.fillRotatedEllipsoid(center: SIMD3(16, 23.4, 9.8), radii: SIMD3(6.8, 10.6, 5.0)) { x, y, z, _ in
                    if z <= 7 { return belly }
                    return ((x + y) % 4 == 0 && z >= 10) ? magma : (z >= 12 ? scaleHi : scaleRed)
                }
                // Tall jagged blazing obsidian dorsal fin-crest!
                for i in 0..<5 {
                    let sy = 16.0 + Float(i) * 3.8
                    let h: Float = 9.0 - abs(Float(i) - 2.0) * 1.4
                    g.fillSpireBlade(from: SIMD3(16, sy, 13.6), to: SIMD3(16, sy - 3.6, 13.6 + h), widthVec: SIMD3(0, 1, 0), thickness: 1.1, rStart: 2.0, rEnd: 0.35) { _, _, _, t, _ in t > 0.55 ? magma : scaleDark }
                }
            }
            g.withBone(.head) { g in
                // Flaring lava drake neck-frill!
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillTrianglePlate(a: SIMD3(16 + sx * 3.8, 30.8, 11.4), b: SIMD3(16 + sx * 11.8, 28.0, 17.8), c: SIMD3(16 + sx * 9.8, 27.2, 8.8), thickness: 0.9) { _, _, _, u, _ in u > 0.6 ? magma : scaleHi }
                }
                g.fillRotatedEllipsoid(center: SIMD3(16, 33.8, 12.2), radii: SIMD3(5.0, 5.8, 3.8), rotX: 0.16) { _, _, z, _ in z < 11 ? belly : scaleRed }
                g.fillCapsule(from: SIMD3(16, 36.2, 12.4), to: SIMD3(16, 42.6, 11.2), rStart: 2.8, rEnd: 1.1) { _, _, _, _ in scaleHi }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSphere(cx: 16 + sx * 3.0, cy: 36.4, cz: 13.6, rx: 1.2, ry: 1.1, rz: 1.0) { _, _, _, _ in flame }
                    g.fillSpireBlade(from: SIMD3(16 + sx * 2.8, 32.0, 14.8), to: SIMD3(16 + sx * 6.0, 26.8, 19.6), widthVec: SIMD3(0, 1, 0), thickness: 0.9, rStart: 1.4, rEnd: 0.3) { _, _, _, _, _ in scaleDark }
                }
            }
            g.withBone(.jaw) { g in
                g.fillCapsule(from: SIMD3(16, 34.4, 10.6), to: SIMD3(16, 41.6, 9.8), rStart: 2.0, rEnd: 0.9) { _, _, _, _ in belly }
            }
            g.withBone(.tail) { g in
                g.fillBezierTube(p0: SIMD3(16, 15.2, 9.6), p1: SIMD3(18.6, 6.2, 11.8), p2: SIMD3(13.2, 2.2, 21.8), r0: 3.4, r1: 0.9, steps: 20) { _, _, _, t in
                    t > 0.72 ? flame : (t > 0.50 ? magma : (Int(t * 9.0) % 2 == 0 ? scaleDark : scaleRed))
                }
                g.fillSpireBlade(from: SIMD3(13.2, 2.2, 21.8), to: SIMD3(12.2, 1.2, 27.6), widthVec: SIMD3(1, 0, 0), thickness: 1.6, rStart: 2.8, rEnd: 0.35) { _, _, _, t, _ in t > 0.45 ? flame : magma }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-16, -23, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 11. 影翼夜枭 (shadowOwl — 46×34×34, voxelScale 0.40, front -Y, Mode 12, RIGGED) =====
        case "shadowOwl":
            var g = VoxelGrid(sizeX: 46, sizeY: 34, sizeZ: 34)
            let dark = VoxelCell(hex: 0x201936)
            let mid = VoxelCell(hex: 0x3E2F66)
            let belly = VoxelCell(hex: 0x8F84B8)
            let tuft = VoxelCell(hex: 0x62E6FF, material: .crystal)
            let beak = VoxelCell(hex: 0xE6A428, material: .metal)
            let eye = VoxelCell(hex: 0xFFE642, material: .emissive)
            // Mode 12 owl pivots (2.5x): wPivot (23±6.5, 17.5, 19), head (23, 16, 22), tail (23, 22.5, 10.5), legs (23±3, 16, 8.5)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillCapsule(from: SIMD3(23 + sx * 3.0, 16.0, 8.5), to: SIMD3(23 + sx * 3.4, 15.2, 2.2), rStart: 1.4, rEnd: 1.1) { _, _, _, _ in beak }
                    for dy in [-1.0 as Float, 0.2] {
                        g.fillSpireBlade(from: SIMD3(23 + sx * 3.4, 14.8 + dy, 2.0), to: SIMD3(23 + sx * (3.4 + dy * 1.4), 10.2, 0.6), widthVec: SIMD3(0, 0, 1), thickness: 0.7, rStart: 0.9, rEnd: 0.25) { _, _, _, _, _ in beak }
                    }
                }
            }
            g.withBone(.torso) { g in
                g.fillRotatedEllipsoid(center: SIMD3(23, 17.5, 15.4), radii: SIMD3(6.4, 6.2, 8.6), rotX: -0.18) { _, y, z, _ in (y < 14 && z < 21) ? belly : (z % 3 == 0 ? mid : dark) }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(23, 16.2, 24.4), radii: SIMD3(6.4, 5.4, 5.2)) { _, y, _, _ in y < 12 ? mid : dark }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    // Fierce horned ear-tufts
                    g.fillSpireBlade(from: SIMD3(23 + sx * 4.0, 16.4, 27.6), to: SIMD3(23 + sx * 9.0, 20.6, 33.4), widthVec: SIMD3(0, 1, 0), thickness: 1.1, rStart: 2.0, rEnd: 0.35) { _, _, _, t, _ in t > 0.62 ? tuft : mid }
                    g.fillRotatedEllipsoid(center: SIMD3(23 + sx * 2.8, 10.8, 24.8), radii: SIMD3(1.8, 1.0, 1.5), rotZ: -sx * 0.22) { _, _, _, _ in eye }
                }
                g.fillSpireBlade(from: SIMD3(23, 11.4, 23.6), to: SIMD3(23, 7.2, 20.8), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.8, rEnd: 0.35) { _, _, _, _, _ in beak }
            }
            g.withBone(.tail) { g in
                for i in -1...1 {
                    g.fillSpireBlade(from: SIMD3(23 + Float(i) * 2.0, 21.8, 11.4), to: SIMD3(23 + Float(i) * 4.8, 30.8, 4.4), widthVec: SIMD3(1, 0, 0), thickness: 0.85, rStart: 1.8, rEnd: 0.4) { _, _, _, t, _ in t > 0.65 ? tuft : dark }
                }
            }
            for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
                g.withBone(wb) { g in
                    // Wide crescent-tipped phantom owl wings!
                    g.fillTrianglePlate(a: SIMD3(23 + sx * 5.2, 16.8, 20.4), b: SIMD3(23 + sx * 22.0, 22.8, 28.0), c: SIMD3(23 + sx * 19.2, 26.8, 10.6), thickness: 1.0) { _, _, _, u, v in (u > 0.72 || v > 0.68) ? tuft : (u > 0.4 ? mid : dark) }
                    for f in 0..<4 {
                        let ft = Float(f) / 3.0
                        g.fillSpireBlade(from: SIMD3(23 + sx * (13.0 + ft * 6.0), 21.0 + ft * 2.0, 19.0 + ft * 3.0), to: SIMD3(23 + sx * (18.6 + ft * 3.8), 26.8 + ft * 2.8, 12.6 + ft * 2.0), widthVec: SIMD3(0, 1, 0), thickness: 0.7, rStart: 1.6, rEnd: 0.35) { _, _, _, t, _ in t > 0.6 ? tuft : dark }
                    }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-23, -17, 0), voxelScale: 0.40)

        // ===== 12. 石像守卫 (stoneGuardian — 38×34×48, voxelScale 0.40, front -Y, Mode 11, RIGGED) =====
        case "stoneGuardian":
            var g = VoxelGrid(sizeX: 38, sizeY: 34, sizeZ: 48)
            let stone = VoxelCell(hex: 0x626A6E)
            let stoneHi = VoxelCell(hex: 0x8F989C)
            let stoneDark = VoxelCell(hex: 0x353B40)
            let bronze = VoxelCell(hex: 0x9C7846, material: .metal)
            let moss = VoxelCell(hex: 0x457536, material: .foliage)
            let rune = VoxelCell(hex: 0x4CF5FF, material: .crystal)
            let runeCore = VoxelCell(hex: 0xB8FDFF, material: .emissive)
            // Mode 11 pivots (2.5x): center (19, 17), hip (19±4, 17, 10.5), shoulder (19±9.5, 16.5, 23), head (19, 17, 27.5)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillCapsule(from: SIMD3(19 + sx * 4.8, 17.0, 13.0), to: SIMD3(19 + sx * 5.6, 16.6, 2.2), rStart: 3.1, rEnd: 3.6) { x, y, z, _ in z % 4 == 0 ? bronze : ((x + y) % 3 == 0 ? stoneDark : stone) }
                    g.fillRotatedEllipsoid(center: SIMD3(19 + sx * 5.8, 15.0, 2.2), radii: SIMD3(3.8, 4.6, 2.2)) { _, _, _, _ in stoneDark }
                }
            }
            g.withBone(.torso) { g in
                // Tapered inverted-trapezoid carved rune-monolith torso (NOT a LEGO rectangle!)
                g.fillRotatedEllipsoid(center: SIMD3(19, 17.0, 21.8), radii: SIMD3(9.4, 6.8, 8.6), rotX: 0.12) { x, y, z, _ in
                    if z >= 26 && fHash(x, y, z) > 0.62 { return moss }
                    return z % 5 == 0 ? bronze : (fHash(x, y, z) > 0.68 ? stoneDark : stone)
                }
                g.carveEllipsoid(center: SIMD3(19, 17.0, 13.2), radii: SIMD3(10.0, 7.6, 3.0))
                // Carved chest hollow housing levitating turquoise rune-diamond!
                g.carveEllipsoid(center: SIMD3(19, 11.2, 22.0), radii: SIMD3(4.2, 3.0, 4.4))
                g.fillSpireBlade(from: SIMD3(19, 11.8, 18.0), to: SIMD3(19, 11.8, 26.2), widthVec: SIMD3(1, 0, 0), thickness: 2.0, rStart: 2.9, rEnd: 0.5) { _, _, _, t, _ in t > 0.35 && t < 0.7 ? runeCore : rune }
                g.fillCapsule(from: SIMD3(12.2, 17.0, 13.8), to: SIMD3(25.8, 17.0, 13.8), rStart: 1.6, rEnd: 1.6) { _, _, _, _ in bronze }
            }
            for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
                g.withBone(ab) { g in
                    // Sloped moss-draped monolith pauldrons + colossal faceted stone-gauntlet fists
                    g.fillRotatedEllipsoid(center: SIMD3(19 + sx * 10.6, 16.8, 26.2), radii: SIMD3(4.8, 5.2, 4.2), rotY: sx * 0.32) { x, y, z, _ in (z >= 28 && fHash(x, y, z) > 0.55) ? moss : stoneHi }
                    g.fillSpireBlade(from: SIMD3(19 + sx * 12.6, 17.0, 27.6), to: SIMD3(19 + sx * 16.2, 17.4, 34.4), widthVec: SIMD3(0, 1, 0), thickness: 1.3, rStart: 2.0, rEnd: 0.4) { _, _, _, t, _ in t > 0.6 ? rune : bronze }
                    g.fillBezierTube(p0: SIMD3(19 + sx * 11.4, 16.8, 25.2), p1: SIMD3(19 + sx * 14.0, 15.2, 16.6), p2: SIMD3(19 + sx * 13.4, 13.4, 10.2), r0: 2.6, r1: 3.9, steps: 12) { _, _, z, _ in z < 13 ? rune : stone }
                    g.fillRotatedEllipsoid(center: SIMD3(19 + sx * 13.6, 12.8, 9.8), radii: SIMD3(4.2, 4.4, 4.0)) { _, _, z, _ in z <= 9 ? bronze : stoneHi }
                }
            }
            g.withBone(.head) { g in
                // Floating angular horned temple-mask monolith head!
                g.fillSpireBlade(from: SIMD3(19, 16.6, 28.4), to: SIMD3(19, 16.6, 38.6), widthVec: SIMD3(1, 0, 0), thickness: 3.8, rStart: 5.2, rEnd: 2.4) { _, y, z, _, _ in (y < 14 && z >= 31 && z <= 33) ? runeCore : stoneHi }
                g.fillSpireBlade(from: SIMD3(19, 17.0, 35.8), to: SIMD3(19, 17.4, 44.6), widthVec: SIMD3(1, 0, 0), thickness: 1.5, rStart: 2.4, rEnd: 0.4) { _, _, _, t, _ in t > 0.5 ? rune : bronze }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(19 + sx * 3.8, 16.8, 35.0), to: SIMD3(19 + sx * 7.8, 17.6, 41.2), widthVec: SIMD3(0, 1, 0), thickness: 1.1, rStart: 1.6, rEnd: 0.35) { _, _, _, _, _ in bronze }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-19, -17, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 13. 符文铠甲兵 / 死亡骑士 (runeKnight — 38×34×48, voxelScale 0.40, front -Y, Mode 11, RIGGED) =====
        case "runeKnight":
            var g = VoxelGrid(sizeX: 38, sizeY: 34, sizeZ: 48)
            let plate = VoxelCell(hex: 0x222938, material: .metal)
            let plateHi = VoxelCell(hex: 0x526178, material: .metal)
            let plateDark = VoxelCell(hex: 0x10131C, material: .metal)
            let cloak = VoxelCell(hex: 0x141826)
            let rune = VoxelCell(hex: 0x3CE0FF, material: .crystal)
            let runeBright = VoxelCell(hex: 0xC4FBFF, material: .emissive)
            let blade = VoxelCell(hex: 0xC8DCEB, material: .metal)
            // Mode 11 pivots (2.5x): center (19, 17), hip (19±4, 17, 10.5), shoulder (19±9.5, 16.5, 23), head (19, 17, 27.5), cape (19, 22.5, 22)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(19 + sx * 4.2, 17.0, 12.6), p1: SIMD3(19 + sx * 4.8, 16.4, 7.0), p2: SIMD3(19 + sx * 4.6, 17.0, 1.5), r0: 2.6, r1: 2.2, steps: 12) { _, _, z, _ in z == 7 ? rune : (z % 4 == 0 ? plateHi : plateDark) }
                    g.fillCapsule(from: SIMD3(19 + sx * 4.6, 17.0, 1.5), to: SIMD3(19 + sx * 5.0, 12.2, 1.2), rStart: 2.0, rEnd: 1.1) { _, _, _, _ in plate }
                }
            }
            g.withBone(.torso) { g in
                // Lean V-tapered gothic Death Knight breastplate!
                g.fillRotatedEllipsoid(center: SIMD3(19, 16.8, 22.0), radii: SIMD3(7.4, 5.4, 7.2), rotX: 0.12) { _, _, z, _ in z % 4 == 0 ? plateHi : plate }
                g.carveEllipsoid(center: SIMD3(19, 17.0, 12.8), radii: SIMD3(8.5, 6.2, 2.8))
                // Glowing cyan runic chest sigil
                g.fillCapsule(from: SIMD3(19, 11.4, 17.4), to: SIMD3(19, 11.4, 24.4), rStart: 0.9, rEnd: 0.9) { _, _, _, _ in runeBright }
                g.fillCapsule(from: SIMD3(15.6, 11.6, 21.8), to: SIMD3(22.4, 11.6, 21.8), rStart: 0.8, rEnd: 0.8) { _, _, _, _ in rune }
                g.fillCapsule(from: SIMD3(13.8, 17.0, 13.6), to: SIMD3(24.2, 17.0, 13.6), rStart: 1.2, rEnd: 1.2) { _, _, _, _ in plateHi }
            }
            g.withBone(.cape) { g in
                g.fillTrianglePlate(a: SIMD3(12.8, 21.4, 27.6), b: SIMD3(25.2, 21.4, 27.6), c: SIMD3(19.0, 31.4, 4.4), thickness: 1.1) { x, _, z, u, v in
                    (z < 8 && x % 2 == 0) ? rune : ((u > 0.7 || v > 0.8) ? plateDark : cloak)
                }
            }
            g.withBone(.leftArm) { g in
                g.fillRotatedEllipsoid(center: SIMD3(9.4, 16.6, 26.0), radii: SIMD3(4.2, 4.6, 3.6), rotY: -0.34) { _, _, z, _ in z >= 27 ? plateHi : plate }
                g.fillSpireBlade(from: SIMD3(7.4, 16.6, 27.8), to: SIMD3(2.8, 17.4, 34.4), widthVec: SIMD3(0, 1, 0), thickness: 1.2, rStart: 1.8, rEnd: 0.35) { _, _, _, t, _ in t > 0.65 ? rune : plateHi }
                g.fillBezierTube(p0: SIMD3(8.8, 16.6, 25.0), p1: SIMD3(6.6, 14.0, 19.2), p2: SIMD3(6.2, 11.4, 15.6), r0: 2.3, r1: 1.9, steps: 10) { _, _, _, _ in plateDark }
                // Pointed gothic kite shield (-Y face)
                g.fillTrianglePlate(a: SIMD3(4.8, 9.8, 7.6), b: SIMD3(1.4, 11.8, 28.0), c: SIMD3(8.4, 6.8, 28.0), thickness: 1.65) { _, _, _, u, v in
                    (u < 0.14 || v < 0.14) ? plateHi : ((u > 0.34 && u < 0.66 && v > 0.25 && v < 0.68) ? rune : plateDark)
                }
                g.fillSpireBlade(from: SIMD3(4.8, 9.4, 18.0), to: SIMD3(4.8, 5.2, 18.0), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 1.5, rEnd: 0.35) { _, _, _, _, _ in runeBright }
            }
            g.withBone(.rightArm) { g in
                g.fillRotatedEllipsoid(center: SIMD3(28.6, 16.6, 26.0), radii: SIMD3(4.2, 4.6, 3.6), rotY: 0.34) { _, _, z, _ in z >= 27 ? plateHi : plate }
                g.fillSpireBlade(from: SIMD3(30.6, 16.6, 27.8), to: SIMD3(35.2, 17.4, 34.4), widthVec: SIMD3(0, 1, 0), thickness: 1.2, rStart: 1.8, rEnd: 0.35) { _, _, _, t, _ in t > 0.65 ? rune : plateHi }
                g.fillBezierTube(p0: SIMD3(29.2, 16.6, 25.0), p1: SIMD3(31.4, 14.0, 19.2), p2: SIMD3(31.8, 10.6, 16.0), r0: 2.3, r1: 1.9, steps: 10) { _, _, _, _ in plateDark }
                // Y-Z plane notched Frostmourne-style runeblade (razor glowing edge facing -Y!)
                g.fillCapsule(from: SIMD3(31.8, 6.2, 16.4), to: SIMD3(31.8, 14.2, 16.4), rStart: 1.15, rEnd: 1.15) { _, _, _, _ in plateHi }
                g.fillCapsule(from: SIMD3(31.8, 10.4, 10.8), to: SIMD3(31.8, 10.4, 16.2), rStart: 1.0, rEnd: 0.95) { _, _, _, _ in plateDark }
                g.fillSpireBlade(from: SIMD3(31.8, 10.6, 16.8), to: SIMD3(31.8, 8.6, 46.8), widthVec: SIMD3(0, -1, 0), thickness: 1.35, rStart: 3.4, rEnd: 0.5) { _, y, z, _, e in
                    (y <= 8 || e > 0.72) ? runeBright : ((z % 6 == 0 && y <= 10) ? rune : blade)
                }
            }
            g.withBone(.head) { g in
                g.fillSpireBlade(from: SIMD3(19, 16.6, 27.6), to: SIMD3(19, 16.6, 39.2), widthVec: SIMD3(1, 0, 0), thickness: 5.0, rStart: 5.2, rEnd: 3.4) { _, _, _, _, _ in plateDark }
                g.fillCapsule(from: SIMD3(15.2, 11.4, 33.4), to: SIMD3(22.8, 11.4, 33.4), rStart: 0.95, rEnd: 0.95) { _, _, _, _ in runeBright }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillBezierTube(p0: SIMD3(19 + sx * 4.0, 16.8, 36.6), p1: SIMD3(19 + sx * 9.8, 18.6, 41.2), p2: SIMD3(19 + sx * 7.6, 16.8, 46.6), r0: 1.8, r1: 0.45, steps: 12) { _, _, _, t in t > 0.65 ? rune : plateHi }
                }
                g.fillBezierTube(p0: SIMD3(19, 17.6, 38.6), p1: SIMD3(19, 24.4, 44.0), p2: SIMD3(19, 31.6, 35.0), r0: 1.8, r1: 0.65, steps: 14) { _, _, _, t in t < 0.35 ? plateHi : rune }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-19, -17, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 14. 晶核魔像 (crystalGolem — 56×50×62, voxelScale 0.40, front -Y, Mode 3, RIGGED) =====
        case "crystalGolem":
            var g = VoxelGrid(sizeX: 56, sizeY: 50, sizeZ: 62)
            let basalt = VoxelCell(hex: 0x424E6B)
            let basaltHi = VoxelCell(hex: 0x7384AD)
            let basaltDark = VoxelCell(hex: 0x262D42, material: .metal)
            let amethyst = VoxelCell(hex: 0xAE70FF, material: .crystal)
            let amethystHi = VoxelCell(hex: 0xE5C2FF, material: .emissive)
            let crystal = VoxelCell(hex: 0x4FE8FF, material: .crystal)
            let crystalHi = VoxelCell(hex: 0xD9FAFF, material: .emissive)
            // Mode 3 pivots (2.5x): center (28, 25), hip (28±9.5, 25, 15.5), shoulder (28±17, 24.5, 37), head (28, 22.5, 42.5)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(28 + sx * 9.8, 25.0, 17.5), p1: SIMD3(28 + sx * 11.4, 24.0, 9.6), p2: SIMD3(28 + sx * 10.6, 23.4, 2.8), r0: 6.2, r1: 5.4, steps: 14) { x, y, z, _ in fHash(x, y, z) > 0.72 ? basalt : basaltDark }
                    g.fillRotatedEllipsoid(center: SIMD3(28 + sx * 11.0, 21.0, 2.8), radii: SIMD3(6.4, 7.6, 3.2)) { _, _, _, _ in basaltDark }
                }
            }
            g.withBone(.torso) { g in
                // Tectonic inverted-V colossus torso (narrow waist carved out!)
                g.fillRotatedEllipsoid(center: SIMD3(28, 25.0, 32.8), radii: SIMD3(16.0, 11.4, 15.0), rotX: 0.14) { x, y, z, _ in
                    if z >= 40 { return basaltHi }
                    return fHash(x, y, z) > 0.74 ? basaltDark : basalt
                }
                g.carveEllipsoid(center: SIMD3(28, 25.0, 18.0), radii: SIMD3(17.5, 13.0, 5.2))
                // Dramatic carved chest hollow revealing floating blazing crystal heart!
                g.carveEllipsoid(center: SIMD3(28, 15.0, 32.2), radii: SIMD3(6.8, 4.6, 7.2))
                g.fillSpireBlade(from: SIMD3(28, 15.8, 25.6), to: SIMD3(28, 15.8, 39.2), widthVec: SIMD3(1, 0, 0), thickness: 3.0, rStart: 4.4, rEnd: 0.65) { _, _, _, t, _ in t > 0.35 && t < 0.7 ? crystalHi : crystal }
                g.fillCapsule(from: SIMD3(18.6, 25.0, 19.6), to: SIMD3(37.4, 25.0, 19.6), rStart: 2.2, rEnd: 2.2) { _, _, _, _ in basaltHi }
            }
            g.withBone(.crest) { g in
                // Towering jagged dorsal amethyst & cyan crystal spires erupting asymmetrically!
                let spires: [(SIMD3<Float>, SIMD3<Float>, Float, Bool)] = [
                    (SIMD3(28, 27, 42), SIMD3(28, 35, 60.5), 3.6, true),
                    (SIMD3(21, 27, 40), SIMD3(12, 34, 57.5), 3.0, false),
                    (SIMD3(35, 27, 40), SIMD3(44, 34, 58.5), 3.2, false),
                    (SIMD3(16, 25, 36), SIMD3(5.5, 29, 52.0), 2.5, true),
                    (SIMD3(40, 25, 36), SIMD3(50.5, 29, 53.5), 2.8, true)
                ]
                for (a, b, r, isCyan) in spires {
                    g.fillSpireBlade(from: a, to: b, widthVec: SIMD3(0, 1, 0), thickness: r * 0.72, rStart: r, rEnd: 0.45) { _, _, _, t, _ in
                        isCyan ? (t > 0.72 ? crystalHi : crystal) : (t > 0.72 ? amethystHi : amethyst)
                    }
                }
            }
            for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
                g.withBone(ab) { g in
                    // Asymmetric: massive amethyst crystal-crusted right shoulder, tiered basalt left shoulder!
                    g.fillRotatedEllipsoid(center: SIMD3(28 + sx * 17.8, 24.4, 38.6), radii: SIMD3(7.2, 7.6, 6.2), rotY: sx * 0.34) { x, y, z, _ in fHash(x, y, z) > 0.65 ? basaltHi : basaltDark }
                    if sx > 0 {
                        g.fillSpireBlade(from: SIMD3(45.5, 24.5, 41.0), to: SIMD3(54.8, 26.5, 57.5), widthVec: SIMD3(0, 1, 0), thickness: 2.2, rStart: 3.4, rEnd: 0.5) { _, _, _, t, _ in t > 0.6 ? amethystHi : amethyst }
                    }
                    g.fillBezierTube(p0: SIMD3(28 + sx * 18.8, 24.4, 36.2), p1: SIMD3(28 + sx * 22.8, 20.4, 24.2), p2: SIMD3(28 + sx * 21.6, 16.0, 12.6), r0: 4.8, r1: 6.4, steps: 14) { _, _, z, _ in z < 16 ? basaltHi : basalt }
                    for cl in [-1.0 as Float, 0.0, 1.0] {
                        g.fillSpireBlade(from: SIMD3(28 + sx * 21.6 + cl * 3.0, 13.8, 12.0), to: SIMD3(28 + sx * 21.6 + cl * 3.8, 7.6, 6.4), widthVec: SIMD3(0, 0, 1), thickness: 1.4, rStart: 1.8, rEnd: 0.4) { _, _, _, t, _ in t > 0.4 ? crystal : amethyst }
                    }
                }
            }
            g.withBone(.head) { g in
                g.fillSpireBlade(from: SIMD3(28, 22.0, 41.0), to: SIMD3(28, 20.4, 52.8), widthVec: SIMD3(1, 0, 0), thickness: 5.0, rStart: 7.0, rEnd: 3.2) { _, _, _, _, _ in basaltDark }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(28 + sx * 1.8, 16.0, 46.8), to: SIMD3(28 + sx * 5.2, 16.6, 48.2), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.2, rEnd: 0.35) { _, _, _, _, _ in crystalHi }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-28, -25, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 16. 巨冠菇王 (mushroomKing — 56×50×62, voxelScale 0.40, front -Y, Mode 3, RIGGED) =====
        case "mushroomKing":
            var g = VoxelGrid(sizeX: 56, sizeY: 50, sizeZ: 62)
            let stem = VoxelCell(hex: 0xD4C5AA)
            let stemShade = VoxelCell(hex: 0x8F7C64)
            let cap = VoxelCell(hex: 0x8E192E)
            let capHi = VoxelCell(hex: 0xCE2E38)
            let capDark = VoxelCell(hex: 0x420D1C)
            let gill = VoxelCell(hex: 0xFFCE45, material: .emissive)
            let spore = VoxelCell(hex: 0x5EFF8C, material: .emissive)
            let goldM = VoxelCell(hex: 0xF0C24A, material: .metal)
            let cape = VoxelCell(hex: 0x2F1B38)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(28 + sx * 7.8, 25.0, 17.5), p1: SIMD3(28 + sx * 10.6, 23.4, 9.6), p2: SIMD3(28 + sx * 11.4, 19.6, 2.0), r0: 5.2, r1: 3.4, steps: 14) { x, y, z, _ in (x + z) % 3 == 0 ? stemShade : stem }
                }
            }
            g.withBone(.torso) { g in
                g.fillRotatedEllipsoid(center: SIMD3(28, 25.0, 29.0), radii: SIMD3(13.0, 11.0, 12.6)) { x, y, z, _ in (x + y + z) % 4 == 0 ? stemShade : stem }
                g.carveEllipsoid(center: SIMD3(28, 25.0, 17.0), radii: SIMD3(14.0, 12.0, 4.2))
                g.carveEllipsoid(center: SIMD3(28, 16.0, 32.0), radii: SIMD3(8.5, 3.2, 4.2))
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(28 + sx * 2.8, 15.0, 30.8), to: SIMD3(28 + sx * 7.8, 15.8, 33.2), widthVec: SIMD3(0, 0, 1), thickness: 1.2, rStart: 1.6, rEnd: 0.4) { _, _, _, _, _ in gill }
                }
                g.fillRotatedEllipsoid(center: SIMD3(28, 25.0, 20.6), radii: SIMD3(14.2, 12.0, 3.0)) { _, _, _, _ in cape }
            }
            g.withBone(.cape) { g in
                g.fillTrianglePlate(a: SIMD3(17, 34, 34), b: SIMD3(39, 34, 34), c: SIMD3(28, 46, 6.0), thickness: 1.5) { _, _, z, _, _ in z < 10 ? goldM : cape }
            }
            g.withBone(.leftArm) { g in
                g.fillBezierTube(p0: SIMD3(15.6, 24.4, 32.0), p1: SIMD3(8.4, 20.0, 24.0), p2: SIMD3(7.6, 15.0, 16.0), r0: 4.0, r1: 3.4, steps: 14) { _, _, _, t in t > 0.65 ? stemShade : stem }
                g.fillSphere(cx: 7.4, cy: 13.8, cz: 17.5, rx: 2.8, ry: 2.8, rz: 2.8) { _, _, _, _ in spore }
            }
            g.withBone(.rightArm) { g in
                g.fillBezierTube(p0: SIMD3(40.4, 24.4, 32.0), p1: SIMD3(47.4, 20.0, 26.0), p2: SIMD3(48.0, 15.2, 22.0), r0: 4.0, r1: 3.4, steps: 14) { _, _, _, t in t > 0.65 ? stemShade : stem }
                // Royal gnarled spore-scepter (upright +Z!)
                g.fillBezierTube(p0: SIMD3(48.0, 15.2, 9.0), p1: SIMD3(49.2, 13.0, 32.0), p2: SIMD3(47.6, 14.0, 52.0), r0: 1.6, r1: 1.3, steps: 18) { _, _, _, t in t > 0.72 ? goldM : stemShade }
                g.fillSpireBlade(from: SIMD3(47.6, 14.0, 50.0), to: SIMD3(47.6, 14.0, 60.5), widthVec: SIMD3(1, 0, 0), thickness: 2.6, rStart: 3.6, rEnd: 0.5) { _, _, _, t, _ in t > 0.4 ? spore : gill }
            }
            g.withBone(.head) { g in
                // Wide tilted undulating crimson-violet mushroom king umbrella cap!
                g.fillRotatedEllipsoid(center: SIMD3(28, 25.0, 40.6), radii: SIMD3(22.0, 20.6, 12.6), rotX: -0.14, rotY: 0.12) { x, y, z, d in
                    if z < 35 { return nil }
                    let dx = Float(x) - 28.0, dy = Float(y) - 25.0
                    let ang = atan2(dy, dx)
                    let wave = sin(ang * 9.0) * 1.6
                    if Float(z) < 36.4 + wave { return nil }
                    if z <= 37 { return (Int((ang * 9.0).rounded()) % 2 == 0) ? gill : capDark }
                    if d > 0.85 && fHash(x / 2, y / 2, z / 2) > 0.76 { return spore }
                    return z >= 48 ? capHi : (d > 0.88 ? capDark : cap)
                }
            }
            g.withBone(.crest) { g in
                // Tall crooked jagged gilded royal crown piercing the cap!
                for i in 0..<8 {
                    let a = Float(i) * (Float.pi * 2.0 / 8.0)
                    let px = 28.0 + cos(a) * 8.6, py = 25.0 + sin(a) * 8.2
                    g.fillSpireBlade(from: SIMD3(px, py, 48.0), to: SIMD3(px + cos(a) * 3.0, py + sin(a) * 3.0, 59.8 + (i % 2 == 0 ? 1.5 : -2.5)), widthVec: SIMD3(-sin(a), cos(a), 0), thickness: 1.5, rStart: 2.2, rEnd: 0.4) { _, _, _, t, _ in t > 0.78 ? spore : goldM }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-28, -25, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 17. 洞穴巨魔 (caveTroll — 56×50×62, voxelScale 0.40, front -Y, Mode 3, RIGGED) =====
        case "caveTroll":
            var g = VoxelGrid(sizeX: 56, sizeY: 50, sizeZ: 62)
            let skin = VoxelCell(hex: 0x4A7342)
            let skinDark = VoxelCell(hex: 0x2A4528)
            let skinHi = VoxelCell(hex: 0x6E9F55)
            let iron = VoxelCell(hex: 0x5A6370, material: .metal)
            let leather = VoxelCell(hex: 0x4A311D)
            let bone = VoxelCell(hex: 0xDED3BC)
            let club = VoxelCell(hex: 0x5E3E22)
            let eye = VoxelCell(hex: 0xFFE63B, material: .emissive)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(28 + sx * 9.8, 25.0, 17.0), p1: SIMD3(28 + sx * 12.2, 23.8, 9.6), p2: SIMD3(28 + sx * 11.2, 23.0, 2.5), r0: 6.0, r1: 5.0, steps: 14) { _, _, z, _ in z < 6 ? skinDark : skin }
                    g.fillRotatedEllipsoid(center: SIMD3(28 + sx * 11.4, 20.0, 2.4), radii: SIMD3(6.0, 7.8, 3.0)) { _, _, _, _ in skinDark }
                }
            }
            g.withBone(.torso) { g in
                // Feral hunched muscular berserker silhouette!
                g.fillRotatedEllipsoid(center: SIMD3(28, 25.0, 34.4), radii: SIMD3(16.6, 12.4, 13.8), rotX: 0.28) { x, y, z, _ in z >= 41 ? skinHi : (fHash(x, y, z) > 0.72 ? skinDark : skin) }
                g.carveEllipsoid(center: SIMD3(28, 25.0, 18.2), radii: SIMD3(18.0, 13.0, 4.8))
                // Ragged leather loincloth & iron-buckled skull trophy belt
                g.fillCapsule(from: SIMD3(18.0, 24.4, 19.2), to: SIMD3(38.0, 24.4, 19.2), rStart: 2.2, rEnd: 2.2) { _, _, _, _ in leather }
                g.fillSphere(cx: 28, cy: 13.0, cz: 19.6, rx: 3.4, ry: 2.4, rz: 3.4) { _, _, _, _ in bone }
                // Jagged bone dorsal spine ridge!
                for i in 0..<5 {
                    let sy = 28.0 + Float(i) * 3.0
                    g.fillSpireBlade(from: SIMD3(28, sy, 46.0 - Float(i) * 3.8), to: SIMD3(28, sy + 5.2, 53.0 - Float(i) * 4.2), widthVec: SIMD3(0, 1, 0), thickness: 1.4, rStart: 2.2, rEnd: 0.35) { _, _, _, _, _ in bone }
                }
            }
            g.withBone(.leftArm) { g in
                // Asymmetric chained iron shoulder-guard!
                g.fillRotatedEllipsoid(center: SIMD3(10.2, 23.6, 38.6), radii: SIMD3(7.4, 7.6, 5.8), rotY: -0.35) { _, _, _, _ in iron }
                g.fillSpireBlade(from: SIMD3(6.8, 23.6, 42.0), to: SIMD3(1.4, 24.6, 50.8), widthVec: SIMD3(0, 1, 0), thickness: 1.5, rStart: 2.4, rEnd: 0.4) { _, _, _, _, _ in iron }
                g.fillBezierTube(p0: SIMD3(9.4, 23.4, 35.8), p1: SIMD3(5.6, 18.8, 22.8), p2: SIMD3(7.6, 14.0, 12.2), r0: 5.0, r1: 5.8, steps: 14) { _, _, z, _ in z < 15 ? skinDark : skin }
            }
            g.withBone(.rightArm) { g in
                g.fillBezierTube(p0: SIMD3(46.6, 23.4, 35.8), p1: SIMD3(50.2, 19.6, 26.8), p2: SIMD3(49.2, 15.0, 20.0), r0: 5.0, r1: 5.2, steps: 14) { _, _, _, _ in skin }
                // Colossal iron-banded spiked war-maul (upright +Z!)
                g.fillCapsule(from: SIMD3(49.2, 15.0, 12.0), to: SIMD3(49.2, 12.6, 55.0), rStart: 2.0, rEnd: 4.8) { _, _, z, _ in (z > 38 && z % 5 == 0) ? iron : club }
                for a in [0.0 as Float, 1.57, 3.14, 4.71] {
                    g.fillSpireBlade(from: SIMD3(49.2 + cos(a) * 3.8, 12.8 + sin(a) * 3.8, 49.0), to: SIMD3(49.2 + cos(a) * 9.0, 12.8 + sin(a) * 9.0, 51.0), widthVec: SIMD3(0, 0, 1), thickness: 1.3, rStart: 2.0, rEnd: 0.35) { _, _, _, _, _ in iron }
                }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(28, 16.0, 41.8), radii: SIMD3(7.4, 7.2, 6.4)) { _, _, _, _ in skin }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSphere(cx: 28 + sx * 3.4, cy: 9.6, cz: 43.2, rx: 1.4, ry: 1.2, rz: 1.2) { _, _, _, _ in eye }
                    g.fillSpireBlade(from: SIMD3(28 + sx * 6.8, 16.2, 42.2), to: SIMD3(28 + sx * 13.0, 18.8, 44.6), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 2.0, rEnd: 0.4) { _, _, _, _, _ in skinDark }
                }
            }
            g.withBone(.jaw) { g in
                g.fillRotatedEllipsoid(center: SIMD3(28, 11.4, 37.6), radii: SIMD3(6.6, 3.8, 3.0)) { _, _, _, _ in skinDark }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillBezierTube(p0: SIMD3(28 + sx * 4.4, 9.6, 38.6), p1: SIMD3(28 + sx * 5.6, 6.4, 41.6), p2: SIMD3(28 + sx * 4.2, 6.8, 45.6), r0: 1.5, r1: 0.45, steps: 10) { _, _, _, _ in bone }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-28, -25, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 18. 哥布林战酋 (goblinWarlord — 56×50×66, voxelScale 0.40, front -Y, Mode 3, RIGGED) =====
        case "goblinWarlord":
            var g = VoxelGrid(sizeX: 56, sizeY: 50, sizeZ: 66)
            let skin = VoxelCell(hex: 0x3D6E2E)
            let skinDark = VoxelCell(hex: 0x22401A)
            let armor = VoxelCell(hex: 0x363E4D, material: .metal)
            let armorHi = VoxelCell(hex: 0x6C7A8E, material: .metal)
            let crimson = VoxelCell(hex: 0xC82828)
            let goldM = VoxelCell(hex: 0xF0BE42, material: .metal)
            let steel = VoxelCell(hex: 0x9CB2C9, material: .metal)
            let steelEdge = VoxelCell(hex: 0xD2E6FA, material: .metal)
            let woodDark = VoxelCell(hex: 0x4A301D)
            let bone = VoxelCell(hex: 0xE6DAC0)
            let fuse = VoxelCell(hex: 0xFF7B24, material: .emissive)
            let eye = VoxelCell(hex: 0xFFE63B, material: .emissive)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillBezierTube(p0: SIMD3(28 + sx * 9.0, 25.0, 17.5), p1: SIMD3(28 + sx * 10.6, 23.8, 9.6), p2: SIMD3(28 + sx * 10.2, 23.6, 2.5), r0: 5.0, r1: 4.0, steps: 12) { _, _, z, _ in z < 6 ? armorHi : armor }
                    g.fillRotatedEllipsoid(center: SIMD3(28 + sx * 10.4, 21.0, 2.4), radii: SIMD3(5.2, 6.4, 2.6)) { _, _, _, _ in armorHi }
                }
            }
            g.withBone(.torso) { g in
                // Lean muscular V-tapered warchief frame!
                g.fillRotatedEllipsoid(center: SIMD3(28, 25.0, 32.0), radii: SIMD3(14.0, 10.4, 13.0), rotX: 0.14) { _, _, z, _ in (z >= 25 && z <= 31) ? crimson : (z % 4 == 0 ? armorHi : armor) }
                g.carveEllipsoid(center: SIMD3(28, 25.0, 18.0), radii: SIMD3(15.5, 11.4, 4.4))
                g.fillCapsule(from: SIMD3(17.6, 24.6, 20.4), to: SIMD3(38.4, 24.6, 20.4), rStart: 2.4, rEnd: 2.4) { _, _, _, _ in goldM }
                g.fillSphere(cx: 28, cy: 14.0, cz: 20.8, rx: 3.4, ry: 2.2, rz: 3.2) { _, _, _, _ in bone }
            }
            g.withBone(.cape) { g in
                // Tattered warlord crimson mantle + TWIN spiked war-banner poles rising behind shoulders!
                g.fillTrianglePlate(a: SIMD3(16, 33, 41), b: SIMD3(40, 33, 41), c: SIMD3(28, 46, 8), thickness: 1.6) { _, _, z, _, _ in z < 12 ? goldM : crimson }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillCapsule(from: SIMD3(28 + sx * 11.2, 33.0, 36.0), to: SIMD3(28 + sx * 14.8, 36.0, 62.5), rStart: 1.1, rEnd: 0.8) { _, _, _, _ in woodDark }
                    g.fillTrianglePlate(a: SIMD3(28 + sx * 14.6, 35.8, 61.0), b: SIMD3(28 + sx * 14.6, 35.8, 47.0), c: SIMD3(28 + sx * 22.0, 40.5, 53.0), thickness: 0.9) { _, _, _, u, _ in u > 0.72 ? goldM : crimson }
                }
            }
            g.withBone(.leftArm) { g in
                g.fillRotatedEllipsoid(center: SIMD3(10.8, 24.4, 38.6), radii: SIMD3(6.8, 7.2, 5.4), rotY: -0.3) { _, _, _, _ in armor }
                g.fillSpireBlade(from: SIMD3(7.4, 24.4, 41.8), to: SIMD3(2.0, 25.0, 50.0), widthVec: SIMD3(0, 1, 0), thickness: 1.4, rStart: 2.2, rEnd: 0.4) { _, _, _, _, _ in steel }
                g.fillBezierTube(p0: SIMD3(10.2, 24.4, 36.2), p1: SIMD3(6.6, 20.6, 27.6), p2: SIMD3(7.8, 15.6, 21.0), r0: 4.4, r1: 4.0, steps: 12) { _, _, _, _ in skin }
                // Sizzling spiked iron bomb!
                g.fillSphere(cx: 7.4, cy: 13.4, cz: 20.8, rx: 5.8, ry: 5.8, rz: 5.6) { _, _, z, _ in z >= 25 ? armorHi : armor }
                g.fillBezierTube(p0: SIMD3(7.4, 13.4, 26.2), p1: SIMD3(6.8, 11.4, 30.8), p2: SIMD3(9.4, 10.2, 31.8), r0: 1.0, r1: 0.75, steps: 8) { _, _, _, t in t > 0.6 ? fuse : goldM }
                g.fillSphere(cx: 9.8, cy: 10.2, cz: 32.0, rx: 2.0, ry: 2.0, rz: 2.0) { _, _, _, _ in VoxelCell(hex: 0xFFE854, material: .emissive) }
            }
            g.withBone(.rightArm) { g in
                g.fillRotatedEllipsoid(center: SIMD3(45.2, 24.4, 38.6), radii: SIMD3(6.8, 7.2, 5.4), rotY: 0.3) { _, _, _, _ in armor }
                g.fillSpireBlade(from: SIMD3(48.6, 24.4, 41.8), to: SIMD3(54.0, 25.0, 50.0), widthVec: SIMD3(0, 1, 0), thickness: 1.4, rStart: 2.2, rEnd: 0.4) { _, _, _, _, _ in steel }
                g.fillBezierTube(p0: SIMD3(45.8, 24.4, 36.2), p1: SIMD3(49.4, 20.6, 27.6), p2: SIMD3(48.4, 16.0, 20.6), r0: 4.4, r1: 4.0, steps: 12) { _, _, _, _ in skin }
                // Wicked notched double-bladed executioner battle-axe in Y-Z plane (front -Y & back +Y razor edges!)
                g.fillCapsule(from: SIMD3(48.6, 15.6, 12.0), to: SIMD3(48.6, 12.0, 58.0), rStart: 1.7, rEnd: 1.5) { _, _, _, _ in woodDark }
                g.fillTrianglePlate(a: SIMD3(48.6, 12.4, 44.6), b: SIMD3(48.6, 1.8, 57.6), c: SIMD3(48.6, 2.2, 31.8), thickness: 1.55) { _, y, _, u, v in (y <= 4 || u + v > 0.78) ? steelEdge : (u < 0.25 ? armorHi : steel) }
                g.fillTrianglePlate(a: SIMD3(48.6, 12.4, 44.6), b: SIMD3(48.6, 21.8, 54.6), c: SIMD3(48.6, 21.4, 34.8), thickness: 1.5) { _, y, _, u, v in (y >= 19 || u + v > 0.78) ? steelEdge : (u < 0.25 ? armorHi : steel) }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(28, 21.6, 46.2), radii: SIMD3(7.6, 7.0, 6.4)) { _, _, _, _ in skin }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(28 + sx * 7.2, 22.0, 46.8), to: SIMD3(28 + sx * 19.2, 27.6, 51.4), widthVec: SIMD3(0, 0, 1), thickness: 1.4, rStart: 2.6, rEnd: 0.45) { _, _, _, t, _ in t > 0.6 ? skinDark : skin }
                    g.fillSphere(cx: 28 + sx * 3.4, cy: 15.0, cz: 46.8, rx: 1.5, ry: 1.2, rz: 1.2) { _, _, _, _ in eye }
                    g.fillBezierTube(p0: SIMD3(28 + sx * 3.2, 15.2, 42.6), p1: SIMD3(28 + sx * 4.4, 11.4, 43.2), p2: SIMD3(28 + sx * 4.0, 11.2, 46.4), r0: 1.1, r1: 0.5, steps: 8) { _, _, _, t in t > 0.65 ? goldM : bone }
                    g.fillBezierTube(p0: SIMD3(28 + sx * 6.4, 21.6, 51.8), p1: SIMD3(28 + sx * 13.8, 21.2, 55.2), p2: SIMD3(28 + sx * 11.4, 16.0, 61.6), r0: 2.5, r1: 0.7, steps: 12) { _, _, _, _ in goldM }
                }
                g.fillRotatedEllipsoid(center: SIMD3(28, 21.8, 50.8), radii: SIMD3(8.6, 7.6, 5.0)) { _, _, z, _ in z < 48 ? nil : armor }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-28, -25, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 19. 千年古树精 (thornTreant — 56×50×64, voxelScale 0.40, front -Y, Mode 3, RIGGED) =====
        case "thornTreant":
            var g = VoxelGrid(sizeX: 56, sizeY: 50, sizeZ: 64)
            let barkDark = VoxelCell(hex: 0x3D2719)
            let barkMid = VoxelCell(hex: 0x694528)
            let barkHi = VoxelCell(hex: 0x91623B)
            let leafDark = VoxelCell(hex: 0x1B4D21, material: .foliage)
            let leafMid = VoxelCell(hex: 0x357A2E, material: .foliage)
            let leafBright = VoxelCell(hex: 0x5EA83E, material: .foliage)
            let core = VoxelCell(hex: 0x5EFF92, material: .emissive)
            let amber = VoxelCell(hex: 0xFFD045, material: .emissive)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    // Sprawling arched gnarled root-legs!
                    g.fillBezierTube(p0: SIMD3(28 + sx * 8.2, 25.0, 19.0), p1: SIMD3(28 + sx * 14.0, 22.0, 8.8), p2: SIMD3(28 + sx * 14.2, 16.0, 1.4), r0: 5.4, r1: 3.0, steps: 14) { x, y, z, _ in fHash(x, y, z) > 0.65 ? barkDark : barkMid }
                    g.fillBezierTube(p0: SIMD3(28 + sx * 9.8, 26.8, 13.8), p1: SIMD3(28 + sx * 14.0, 32.0, 6.4), p2: SIMD3(28 + sx * 16.2, 35.6, 1.4), r0: 4.0, r1: 2.2, steps: 12) { _, _, _, _ in barkDark }
                }
            }
            g.withBone(.torso) { g in
                g.fillBezierTube(p0: SIMD3(28, 25.0, 14.0), p1: SIMD3(26.6, 25.6, 28.0), p2: SIMD3(28.6, 24.4, 42.0), r0: 11.4, r1: 9.8, steps: 18) { x, y, z, _ in (x + z / 2) % 3 == 0 ? barkDark : (fHash(x, y, z) > 0.65 ? barkHi : barkMid) }
                // Hollow bark ribcage framing blazing emerald soul-heart!
                g.carveEllipsoid(center: SIMD3(28, 16.2, 28.4), radii: SIMD3(6.4, 5.2, 7.6))
                g.fillSpireBlade(from: SIMD3(28, 17.6, 22.0), to: SIMD3(28, 17.6, 35.2), widthVec: SIMD3(1, 0, 0), thickness: 2.6, rStart: 4.0, rEnd: 0.6) { _, _, _, t, _ in t > 0.35 && t < 0.7 ? VoxelCell(hex: 0xDCFFE8, material: .emissive) : core }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(28 + sx * 2.4, 15.6, 38.6), to: SIMD3(28 + sx * 7.6, 16.4, 40.8), widthVec: SIMD3(0, 0, 1), thickness: 1.2, rStart: 1.4, rEnd: 0.4) { _, _, _, _, _ in amber }
                }
            }
            for (sx, ab) in [(-1.0 as Float, VoxelBone.leftArm), (1.0, .rightArm)] {
                g.withBone(ab) { g in
                    g.fillBezierTube(p0: SIMD3(28 + sx * 10.6, 24.6, 36.8), p1: SIMD3(28 + sx * 21.8, 22.0, 26.0), p2: SIMD3(28 + sx * 22.4, 14.0, 11.2), r0: 4.8, r1: 4.0, steps: 16) { _, _, _, _ in barkMid }
                    for cl in [-1.0 as Float, 0.0, 1.0] {
                        g.fillSpireBlade(from: SIMD3(28 + sx * 22.4 + cl * 2.2, 13.4, 11.4), to: SIMD3(28 + sx * 22.4 + cl * 4.4, 7.0, 5.4), widthVec: SIMD3(0, 0, 1), thickness: 1.2, rStart: 1.6, rEnd: 0.35) { _, _, _, t, _ in t > 0.7 ? core : barkDark }
                    }
                    // Asymmetric moss/leaf shoulder bough
                    g.fillRotatedEllipsoid(center: SIMD3(28 + sx * 18.6, 23.0, 33.6), radii: SIMD3(6.8, 5.8, 4.2)) { x, y, z, d in
                        if d > 0.85 && fHash(x, y, z) > 0.55 { return nil }
                        return z >= 35 ? leafBright : leafMid
                    }
                }
            }
            g.withBone(.head) { g in
                // Dramatic jagged antler-like deadwood crown draped with asymmetric layered canopy!
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillBezierTube(p0: SIMD3(28 + sx * 5.2, 24.0, 41.0), p1: SIMD3(28 + sx * 15.8, 26.4, 52.0), p2: SIMD3(28 + sx * 20.6, 28.0, 62.0), r0: 2.8, r1: 0.7, steps: 14) { _, _, _, _ in barkDark }
                }
                let lobes: [(Float, Float, Float, Float, Float)] = [(28, 25, 49.5, 16.5, 7.6), (17, 24, 46.5, 9.5, 5.8), (39, 25, 47.0, 10.2, 6.0), (26, 23, 56.5, 10.0, 5.0)]
                for (cx, cy, cz, rx, rz) in lobes {
                    g.fillRotatedEllipsoid(center: SIMD3(cx, cy, cz), radii: SIMD3(rx, rx * 0.82, rz)) { x, y, z, d in
                        if d > 0.86 && fHash(x, y, z) > 0.54 { return nil }
                        return z >= 53 ? leafBright : (z >= 46 ? leafMid : leafDark)
                    }
                }
                // Hanging bioluminescent vine strands
                for (vx, vy) in [(16, 17), (39, 18), (22, 14), (33, 14)] {
                    for dz in 0..<8 {
                        g.set(vx, vy, 44 - dz, dz >= 6 ? core : leafDark)
                    }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-28, -25, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 20. 4 足双翼遗迹魔龙 (ruinDragon — 68×64×62, voxelScale 0.40, front -Y, Mode 10, RIGGED) =====
        case "ruinDragon":
            var g = VoxelGrid(sizeX: 68, sizeY: 64, sizeZ: 62)
            let obsidian = VoxelCell(hex: 0x1E131B, material: .metal)
            let scaleDark = VoxelCell(hex: 0x45121A)
            let scaleRed = VoxelCell(hex: 0xAD261F)
            let scaleHi = VoxelCell(hex: 0xDF4D28)
            let belly = VoxelCell(hex: 0xC98D36, material: .metal)
            let horn = VoxelCell(hex: 0xDED3B8, material: .metal)
            let lava = VoxelCell(hex: 0xFF6B1A, material: .emissive)
            let lavaCore = VoxelCell(hex: 0xFFE854, material: .emissive)
            // Mode 10 pivots (2.5x): origin (-34, -32, 0)
            //   front legs: (34±13, 19, 19), hind legs: (34±13.5, 41.5, 18.5), wings: (34±11, 30, 30), neck: (34, 19.5, 30.5), jaw: (34, 9, 40.5), tail: (34, 47, 19)
            for (sx, fb, hb) in [(-1.0 as Float, VoxelBone.leftLeg, VoxelBone.hindLeft), (1.0, .rightLeg, .hindRight)] {
                g.withBone(fb) { g in
                    // Muscular clawed digitigrade forelegs!
                    g.fillBezierTube(p0: SIMD3(34 + sx * 12.6, 19.0, 21.0), p1: SIMD3(34 + sx * 14.8, 16.0, 10.6), p2: SIMD3(34 + sx * 13.4, 18.6, 2.2), r0: 4.8, r1: 3.1, steps: 14) { _, _, z, _ in z < 5 ? obsidian : scaleDark }
                    for cl in [-1.0 as Float, 0.0, 1.0] {
                        g.fillSpireBlade(from: SIMD3(34 + sx * 13.4 + cl * 2.2, 17.6, 2.2), to: SIMD3(34 + sx * 13.4 + cl * 3.4, 10.8, 0.9), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.3, rEnd: 0.3) { _, _, _, _, _ in horn }
                    }
                }
                g.withBone(hb) { g in
                    // Powerful angled dragon hind haunches!
                    g.fillBezierTube(p0: SIMD3(34 + sx * 13.2, 40.5, 22.0), p1: SIMD3(34 + sx * 15.8, 46.8, 11.4), p2: SIMD3(34 + sx * 13.6, 42.0, 2.2), r0: 5.2, r1: 3.2, steps: 14) { _, _, z, _ in z < 5 ? obsidian : scaleDark }
                    for cl in [-1.0 as Float, 0.0, 1.0] {
                        g.fillSpireBlade(from: SIMD3(34 + sx * 13.6 + cl * 2.2, 41.0, 2.2), to: SIMD3(34 + sx * 13.6 + cl * 3.4, 34.4, 0.9), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.3, rEnd: 0.3) { _, _, _, _, _ in horn }
                    }
                }
            }
            g.withBone(.torso) { g in
                g.fillRotatedEllipsoid(center: SIMD3(34, 30.0, 22.4), radii: SIMD3(10.8, 16.0, 8.2), rotX: -0.14) { x, y, z, _ in
                    if z <= 17 { return belly }
                    return ((x + y) % 5 == 0 && z >= 25) ? scaleHi : (fHash(x, y, z) > 0.7 ? obsidian : scaleRed)
                }
                // Fiery magma dorsal spine blades!
                for i in 0..<7 {
                    let sy = 19.0 + Float(i) * 4.0
                    let h: Float = 8.4 - abs(Float(i) - 2.5) * 1.1
                    g.fillSpireBlade(from: SIMD3(34, sy, 29.0), to: SIMD3(34, sy + 4.4, 29.0 + h), widthVec: SIMD3(0, 1, 0), thickness: 1.3, rStart: 2.2, rEnd: 0.35) { _, _, _, t, _ in t > 0.6 ? lava : obsidian }
                }
            }
            g.withBone(.head) { g in
                // Long sinuous S-curved dragon neck!
                g.fillBezierTube(p0: SIMD3(34, 18.8, 25.0), p1: SIMD3(34, 14.0, 34.4), p2: SIMD3(34, 11.4, 44.4), r0: 6.2, r1: 4.4, steps: 16) { _, y, _, _ in y < 12 ? belly : scaleRed }
                // Fierce angular ridged dragon skull!
                g.fillRotatedEllipsoid(center: SIMD3(34, 10.6, 44.6), radii: SIMD3(5.6, 6.2, 4.4), rotX: 0.14) { _, _, z, _ in z < 43 ? scaleDark : scaleRed }
                g.fillCapsule(from: SIMD3(34, 7.6, 44.6), to: SIMD3(34, 1.0, 42.8), rStart: 3.4, rEnd: 1.4) { _, y, _, _ in y <= 2 ? obsidian : scaleHi }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSphere(cx: 34 + sx * 3.6, cy: 5.8, cz: 46.2, rx: 1.3, ry: 1.2, rz: 1.1) { _, _, _, _ in lavaCore }
                    // Massive swept curved obsidian horns + cheek spines!
                    g.fillBezierTube(p0: SIMD3(34 + sx * 4.2, 12.2, 47.2), p1: SIMD3(34 + sx * 12.6, 17.6, 54.6), p2: SIMD3(34 + sx * 9.8, 24.4, 60.8), r0: 2.2, r1: 0.5, steps: 14) { _, _, _, t in t > 0.72 ? horn : obsidian }
                    g.fillSpireBlade(from: SIMD3(34 + sx * 4.8, 11.6, 44.0), to: SIMD3(34 + sx * 10.6, 15.8, 45.6), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 1.4, rEnd: 0.3) { _, _, _, _, _ in obsidian }
                    g.fillSpireBlade(from: SIMD3(34 + sx * 1.9, 3.6, 42.2), to: SIMD3(34 + sx * 1.9, 3.4, 39.2), widthVec: SIMD3(0, 1, 0), thickness: 0.6, rStart: 0.7, rEnd: 0.25) { _, _, _, _, _ in horn }
                }
            }
            g.withBone(.jaw) { g in
                g.fillCapsule(from: SIMD3(34, 8.8, 40.8), to: SIMD3(34, 2.2, 39.0), rStart: 2.5, rEnd: 1.0) { _, _, _, _ in scaleDark }
                // Roaring molten breath glow inside throat!
                g.fillSphere(cx: 34, cy: 5.2, cz: 41.2, rx: 1.8, ry: 2.0, rz: 1.4) { _, _, _, _ in lavaCore }
            }
            for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
                g.withBone(wb) { g in
                    // MASSIVE dramatic 2x-span swept bat wings with 4 bone finger-spars & lava-veined membranes!
                    let root = SIMD3<Float>(34 + sx * 10.0, 29.0, 29.6)
                    let wrist = SIMD3<Float>(34 + sx * 21.0, 24.4, 49.0)
                    let tipA = SIMD3<Float>(34 + sx * 32.8, 30.8, 60.4)
                    let tipB = SIMD3<Float>(34 + sx * 31.8, 39.6, 43.0)
                    let tipC = SIMD3<Float>(34 + sx * 24.0, 44.0, 32.0)
                    g.fillBezierTube(p0: root, p1: SIMD3(34 + sx * 14.0, 26.0, 42.0), p2: wrist, r0: 2.8, r1: 1.9, steps: 14) { _, _, _, _ in obsidian }
                    // Wing-thumb claw!
                    g.fillSpireBlade(from: wrist, to: wrist + SIMD3(sx * 2.2, -5.8, 4.4), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 1.3, rEnd: 0.3) { _, _, _, _, _ in horn }
                    for spTip in [tipA, tipB, tipC] {
                        g.fillCapsule(from: wrist, to: spTip, rStart: 1.3, rEnd: 0.55) { _, _, _, _ in obsidian }
                    }
                    g.fillTrianglePlate(a: root, b: wrist, c: tipB, thickness: 0.95) { x, y, z, u, v in (u + v > 0.72 || (x + y + z) % 7 == 0) ? lava : scaleDark }
                    g.fillTrianglePlate(a: wrist, b: tipA, c: tipB, thickness: 0.85) { x, y, z, u, v in (u > 0.68 || v > 0.68) ? lavaCore : (u + v > 0.6 ? lava : scaleRed) }
                    g.fillTrianglePlate(a: root, b: tipB, c: tipC, thickness: 0.85) { _, _, _, u, v in (u > 0.65 || v > 0.7) ? lava : scaleDark }
                }
            }
            g.withBone(.tail) { g in
                // Long sinuous S-curved barbed tail with blazing spear-tip!
                g.fillBezierTube(p0: SIMD3(34, 44.0, 20.6), p1: SIMD3(42.0, 56.0, 17.6), p2: SIMD3(28.0, 61.6, 28.0), r0: 4.8, r1: 1.2, steps: 22) { _, _, _, t in Int(t * 9.0) % 3 == 0 ? obsidian : scaleRed }
                g.fillSpireBlade(from: SIMD3(28.6, 61.0, 26.8), to: SIMD3(22.0, 63.2, 34.4), widthVec: SIMD3(0, 0, 1), thickness: 1.6, rStart: 4.2, rEnd: 0.4) { _, _, _, t, _ in t > 0.4 ? lavaCore : lava }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-34, -32, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 21. 冰晶霜凰 (frostPhoenix — 70×56×54, voxelScale 0.40, front -Y, Mode 12, RIGGED) =====
        case "frostPhoenix":
            var g = VoxelGrid(sizeX: 70, sizeY: 56, sizeZ: 54)
            let body = VoxelCell(hex: 0x245685)
            let chest = VoxelCell(hex: 0x5CC8F0, material: .crystal)
            let ice = VoxelCell(hex: 0x8AF0FF, material: .crystal)
            let iceBright = VoxelCell(hex: 0xE8FDFF, material: .emissive)
            let goldM = VoxelCell(hex: 0xF0C24A, material: .metal)
            // Mode 12 phoenix pivots (2.5x): origin (-35, -28, 0)
            //   wing: (35±11.5, 30, 31.5), head: (35, 21.5, 37.5), tail: (35, 36.5, 19.5), legs: (35±5.5, 28, 15.5)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    g.fillCapsule(from: SIMD3(35 + sx * 5.4, 28.0, 15.5), to: SIMD3(35 + sx * 6.0, 27.6, 2.2), rStart: 1.9, rEnd: 1.3) { _, _, _, _ in goldM }
                    for dy in [-1.2 as Float, 0.2] {
                        g.fillSpireBlade(from: SIMD3(35 + sx * 6.0, 27.0 + dy, 2.2), to: SIMD3(35 + sx * (6.0 + dy * 2.0), 19.8, 0.8), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 1.1, rEnd: 0.3) { _, _, _, _, _ in goldM }
                    }
                }
            }
            g.withBone(.torso) { g in
                g.fillRotatedEllipsoid(center: SIMD3(35, 28.0, 26.2), radii: SIMD3(8.2, 8.6, 11.2), rotX: -0.26) { _, y, _, _ in y < 25 ? chest : body }
                g.fillSpireBlade(from: SIMD3(35, 21.0, 24.0), to: SIMD3(35, 21.0, 34.0), widthVec: SIMD3(1, 0, 0), thickness: 1.8, rStart: 2.8, rEnd: 0.45) { _, _, _, _, _ in iceBright }
            }
            g.withBone(.head) { g in
                g.fillBezierTube(p0: SIMD3(35, 24.4, 33.4), p1: SIMD3(35, 19.6, 40.4), p2: SIMD3(35, 20.4, 46.8), r0: 4.4, r1: 3.4, steps: 14) { _, _, _, _ in chest }
                g.fillSpireBlade(from: SIMD3(35, 17.6, 45.6), to: SIMD3(35, 10.6, 41.2), widthVec: SIMD3(0, 0, 1), thickness: 1.1, rStart: 2.2, rEnd: 0.35) { _, _, _, _, _ in goldM }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSphere(cx: 35 + sx * 2.8, cy: 17.6, cz: 46.8, rx: 1.2, ry: 1.1, rz: 1.0) { _, _, _, _ in iceBright }
                    g.fillSpireBlade(from: SIMD3(35 + sx * 2.2, 22.0, 48.0), to: SIMD3(35 + sx * 8.4, 28.0, 53.6), widthVec: SIMD3(0, 1, 0), thickness: 1.0, rStart: 2.2, rEnd: 0.35) { _, _, _, t, _ in t > 0.5 ? iceBright : ice }
                }
                g.fillSpireBlade(from: SIMD3(35, 21.6, 48.6), to: SIMD3(35, 29.0, 53.8), widthVec: SIMD3(1, 0, 0), thickness: 1.2, rStart: 2.6, rEnd: 0.4) { _, _, _, t, _ in t > 0.55 ? iceBright : ice }
            }
            for (sx, wb) in [(-1.0 as Float, VoxelBone.leftWing), (1.0, .rightWing)] {
                g.withBone(wb) { g in
                    // HUGE soaring 2x-span multi-tiered crystal wings with sharp icicle flight feathers!
                    g.fillTrianglePlate(a: SIMD3(35 + sx * 8.8, 28.8, 32.0), b: SIMD3(35 + sx * 34.0, 34.0, 48.0), c: SIMD3(35 + sx * 27.6, 42.0, 22.0), thickness: 1.2) { _, _, _, u, v in u > 0.65 ? iceBright : (v > 0.45 ? body : ice) }
                    for i in 0..<5 {
                        let ft = Float(i) / 4.0
                        g.fillSpireBlade(
                            from: SIMD3(35 + sx * (13.0 + ft * 16.0), 31.0 + ft * 4.0, 30.0 + ft * 12.0),
                            to: SIMD3(35 + sx * (19.0 + ft * 15.8), 44.0 + ft * 6.0, 17.0 + ft * 14.0),
                            widthVec: SIMD3(0, 1, 0), thickness: 0.9, rStart: 2.4, rEnd: 0.35
                        ) { _, _, _, t, _ in t > 0.55 ? iceBright : ice }
                    }
                }
            }
            g.withBone(.tail) { g in
                // Long arching triple-ribbon glacial tail plumes!
                for i in -1...1 {
                    let s = Float(i)
                    g.fillBezierTube(p0: SIMD3(35 + s * 3.0, 35.6, 20.6), p1: SIMD3(35 + s * 10.6, 47.0, 13.0), p2: SIMD3(35 + s * 14.4, 54.4, 24.0 - abs(s) * 4.0), r0: 2.2, r1: 0.65, steps: 16) { _, _, _, t in t > 0.65 ? iceBright : ice }
                }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-35, -28, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        // ===== 22. 蚀星古巨像 (eclipseBehemoth — 56×50×66, voxelScale 0.40, front -Y, Mode 3, RIGGED) =====
        case "eclipseBehemoth":
            var g = VoxelGrid(sizeX: 56, sizeY: 50, sizeZ: 66)
            let obsidian = VoxelCell(hex: 0x2A203B, material: .metal)
            let violet = VoxelCell(hex: 0x522A7D)
            let goldM = VoxelCell(hex: 0xF0BC3E, material: .metal)
            let goldDark = VoxelCell(hex: 0x8F6518, material: .metal)
            let ruby = VoxelCell(hex: 0xFF2E63, material: .emissive)
            let voidSteel = VoxelCell(hex: 0x4A3A70, material: .metal)
            let riftEdge = VoxelCell(hex: 0x5EFAFF, material: .emissive)
            let riftCrystal = VoxelCell(hex: 0x48D8F5, material: .crystal)
            let eyeMag = VoxelCell(hex: 0xFF4FD8, material: .emissive)
            for (sx, lb) in [(-1.0 as Float, VoxelBone.leftLeg), (1.0, .rightLeg)] {
                g.withBone(lb) { g in
                    // Tall imposing armored void-titan greaves!
                    g.fillBezierTube(p0: SIMD3(28 + sx * 9.8, 25.0, 18.0), p1: SIMD3(28 + sx * 11.4, 24.4, 9.6), p2: SIMD3(28 + sx * 10.6, 24.4, 2.5), r0: 5.8, r1: 4.8, steps: 14) { _, _, z, _ in z % 5 == 0 ? goldM : obsidian }
                    g.fillRotatedEllipsoid(center: SIMD3(28 + sx * 11.0, 21.6, 2.4), radii: SIMD3(6.0, 7.6, 2.8)) { _, _, _, _ in goldDark }
                }
            }
            g.withBone(.torso) { g in
                // Tall inverted-V Void Titan torso (NOT a fat block!)
                g.fillRotatedEllipsoid(center: SIMD3(28, 25.0, 35.0), radii: SIMD3(16.6, 11.4, 15.0), rotX: 0.14) { x, y, z, _ in
                    if z % 5 == 0 && z >= 26 { return goldDark }
                    return fHash(x, y, z) > 0.7 ? obsidian : violet
                }
                g.carveEllipsoid(center: SIMD3(28, 25.0, 19.0), radii: SIMD3(18.0, 13.0, 5.2))
                // Dramatic hollow ribcage framing blazing black-hole eclipse core!
                g.carveEllipsoid(center: SIMD3(28, 15.2, 34.4), radii: SIMD3(7.4, 4.8, 7.6))
                g.fillSphere(cx: 28, cy: 16.4, cz: 34.4, rx: 4.2, ry: 3.4, rz: 4.2) { _, _, _, d in d < 0.55 ? ruby : eyeMag }
                g.fillSpireBlade(from: SIMD3(28, 15.4, 27.6), to: SIMD3(28, 15.4, 41.2), widthVec: SIMD3(1, 0, 0), thickness: 1.4, rStart: 5.2, rEnd: 0.5) { _, _, _, _, e in e > 0.65 ? goldM : riftEdge }
            }
            g.withBone(.cape) { g in
                g.fillTrianglePlate(a: SIMD3(14, 34, 45), b: SIMD3(42, 34, 45), c: SIMD3(28, 48, 5), thickness: 1.8) { _, _, z, _, _ in z < 11 ? ruby : (z < 14 ? goldM : obsidian) }
            }
            g.withBone(.leftArm) { g in
                // Massive crescent-horned gilded pauldrons!
                g.fillRotatedEllipsoid(center: SIMD3(10.0, 24.4, 40.0), radii: SIMD3(7.8, 8.2, 6.4), rotY: -0.32) { _, _, z, _ in z >= 42 ? goldM : goldDark }
                g.fillSpireBlade(from: SIMD3(6.0, 24.4, 43.0), to: SIMD3(0.8, 25.0, 55.6), widthVec: SIMD3(0, 1, 0), thickness: 1.5, rStart: 2.6, rEnd: 0.4) { _, _, _, t, _ in t > 0.72 ? ruby : goldM }
                g.fillBezierTube(p0: SIMD3(9.6, 24.4, 37.6), p1: SIMD3(5.6, 20.6, 25.4), p2: SIMD3(7.0, 16.0, 13.4), r0: 4.8, r1: 5.8, steps: 14) { _, _, _, t in t > 0.8 ? goldDark : obsidian }
                for c in [-1.0 as Float, 0.0, 1.0] {
                    g.fillSpireBlade(from: SIMD3(7.0 + c * 2.4, 15.6, 13.0), to: SIMD3(7.0 + c * 3.4, 9.6, 7.6), widthVec: SIMD3(0, 0, 1), thickness: 1.1, rStart: 1.4, rEnd: 0.3) { _, _, _, _, _ in ruby }
                }
            }
            g.withBone(.rightArm) { g in
                g.fillRotatedEllipsoid(center: SIMD3(46.0, 24.4, 40.0), radii: SIMD3(7.8, 8.2, 6.4), rotY: 0.32) { _, _, z, _ in z >= 42 ? goldM : goldDark }
                g.fillSpireBlade(from: SIMD3(50.0, 24.4, 43.0), to: SIMD3(55.2, 25.0, 55.6), widthVec: SIMD3(0, 1, 0), thickness: 1.5, rStart: 2.6, rEnd: 0.4) { _, _, _, t, _ in t > 0.72 ? ruby : goldM }
                g.fillBezierTube(p0: SIMD3(46.4, 24.4, 37.6), p1: SIMD3(50.4, 20.6, 25.4), p2: SIMD3(49.0, 16.0, 13.4), r0: 4.8, r1: 5.8, steps: 14) { _, _, _, t in t > 0.8 ? goldDark : obsidian }
                // Colossal curved Void Rift Halberd-Cleaver aligned strictly in Y-Z plane (glowing edge facing -Y!)
                g.fillCapsule(from: SIMD3(49.2, 15.2, 9.0), to: SIMD3(49.2, 12.6, 56.0), rStart: 1.8, rEnd: 1.6) { _, _, _, _ in goldDark }
                g.fillTrianglePlate(a: SIMD3(49.2, 13.0, 44.0), b: SIMD3(49.2, 1.4, 62.6), c: SIMD3(49.2, 2.4, 29.0), thickness: 1.85) { _, y, _, u, v in
                    (y <= 5 || u + v > 0.78) ? riftEdge : ((u > 0.55) ? riftCrystal : (u < 0.25 ? goldM : voidSteel))
                }
                g.fillSpireBlade(from: SIMD3(49.2, 12.6, 52.0), to: SIMD3(49.2, 11.4, 65.0), widthVec: SIMD3(0, -1, 0), thickness: 1.3, rStart: 2.4, rEnd: 0.35) { _, _, _, _, _ in riftEdge }
                g.fillSphere(cx: 49.2, cy: 12.2, cz: 44.0, rx: 2.6, ry: 2.4, rz: 2.6) { _, _, _, _ in ruby }
            }
            g.withBone(.head) { g in
                g.fillRotatedEllipsoid(center: SIMD3(28, 22.4, 47.0), radii: SIMD3(7.6, 7.2, 6.2)) { _, y, _, _ in y < 17 ? violet : obsidian }
                for sx in [-1.0 as Float, 1.0 as Float] {
                    g.fillSpireBlade(from: SIMD3(28 + sx * 2.2, 15.0, 47.4), to: SIMD3(28 + sx * 6.0, 15.4, 48.8), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.2, rEnd: 0.35) { _, _, _, _, _ in eyeMag }
                    // Sweeping colossal eclipse-crown horns!
                    g.fillBezierTube(p0: SIMD3(28 + sx * 6.4, 23.4, 50.0), p1: SIMD3(28 + sx * 17.8, 25.0, 54.0), p2: SIMD3(28 + sx * 13.8, 19.0, 64.4), r0: 2.6, r1: 0.65, steps: 16) { _, _, _, t in t > 0.78 ? ruby : goldM }
                }
                g.fillSpireBlade(from: SIMD3(28, 20.0, 52.0), to: SIMD3(28, 18.8, 64.8), widthVec: SIMD3(1, 0, 0), thickness: 1.5, rStart: 2.8, rEnd: 0.4) { _, _, _, t, _ in t > 0.65 ? ruby : goldM }
            }
            return VoxelMesher.mesh(g, originOffset: SIMD3(-28, -25, 0), voxelScale: 0.40, skipBottomFaceAtZ0: true)

        default:
            if isBoss {
                return buildSculptedCreature(species: "eclipseBehemoth", isBoss: true)
            }
            let palette: [UInt32] = [0x45C4F2, 0xE86452, 0x67C957, 0xA86CE8, 0xF5B63B]
            let idx = abs(species.unicodeScalars.reduce(0) { $0 + Int($1.value) }) % palette.count
            return buildSculptedSlime(hex: palette[idx])
        }
    }

    static func buildCombatShieldShell() -> VoxelMeshData {
        // Fine-voxel 56×56×56 gossamer glass energy dome with sparse meridian diamond filigree pips!
        var g = VoxelGrid(sizeX: 56, sizeY: 56, sizeZ: 56)
        let shell = VoxelCell(hex: 0x76ECFF, alpha: 150, material: .translucent)
        let glint = VoxelCell(hex: 0xE2FCFF, alpha: 195, material: .translucent)
        let c: Float = 27.5
        for z in 0...55 {
            let dz = Float(z) - c
            for y in 0...55 {
                let dy = Float(y) - c
                for x in 0...55 {
                    let dx = Float(x) - c
                    let d = sqrt(dx * dx + dy * dy + dz * dz)
                    if d >= 26.6 && d <= 27.55 {
                        let lat = abs(sin(dz * 0.28))
                        let mer = abs(sin(atan2(dy, dx) * 4.0))
                        let isGlint = (lat > 0.96 && mer > 0.92) || fHash(x, y, z) > 0.95
                        g.set(x, y, z, isGlint ? glint : shell)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-28.0, -28.0, -28.0), voxelScale: 0.59)
    }

    static func buildCombatShieldRing() -> VoxelMeshData {
        // Ultra-fine 72×72×5 filigree orbital rune ring (translucent double hairlines + 12 tiny 3D emissive star studs!)
        var g = VoxelGrid(sizeX: 72, sizeY: 72, sizeZ: 5)
        let outerHalo = VoxelCell(hex: 0x7DF2FF, alpha: 155, material: .translucent)
        let innerDash = VoxelCell(hex: 0xB8F8FF, alpha: 115, material: .translucent)
        let studGold = VoxelCell(hex: 0xFFF2AE, material: .emissive)
        let studCyan = VoxelCell(hex: 0x9CF8FF, material: .emissive)
        let c: Float = 35.5
        for y in 0...71 {
            let dy = Float(y) - c
            for x in 0...71 {
                let dx = Float(x) - c
                let r = hypot(dx, dy)
                if r >= 34.2 && r <= 35.1 {
                    g.set(x, y, 2, outerHalo)
                } else if r >= 31.5 && r <= 32.3 {
                    let ang = atan2(dy, dx) + Float.pi
                    let seg = Int((ang / (Float.pi * 2.0)) * 24.0)
                    if seg % 2 == 0 {
                        g.set(x, y, 2, innerDash)
                    }
                }
            }
        }
        for i in 0..<12 {
            let ang = Float(i) * (Float.pi * 2.0 / 12.0)
            let px = Int((c + cos(ang) * 34.65).rounded())
            let py = Int((c + sin(ang) * 34.65).rounded())
            let stud = (i % 2 == 0) ? studGold : studCyan
            g.set(px, py, 2, stud)
            g.set(px, py, 1, stud)
            g.set(px, py, 3, stud)
            g.set(max(0, px - 1), py, 2, stud)
            g.set(min(71, px + 1), py, 2, stud)
            g.set(px, max(0, py - 1), 2, stud)
            g.set(px, min(71, py + 1), 2, stud)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-36.0, -36.0, -2.5), voxelScale: 0.52)
    }

    static func buildContactShadowDisc() -> VoxelMeshData {
        // Feathered 24×24×1 concentric dark navy-slate ground contact shadow (rendered with params.y = -1.0!)
        var g = VoxelGrid(sizeX: 24, sizeY: 24, sizeZ: 1)
        let inner = VoxelCell(hex: 0x161B2B, alpha: 108, material: .translucent)
        let mid = VoxelCell(hex: 0x161B2B, alpha: 66, material: .translucent)
        let outer = VoxelCell(hex: 0x161B2B, alpha: 28, material: .translucent)
        let c: Float = 11.5
        for y in 0...23 {
            let dy = Float(y) - c
            for x in 0...23 {
                let dx = Float(x) - c
                let r = hypot(dx, dy)
                if r <= 5.5 {
                    g.set(x, y, 0, inner)
                } else if r <= 8.8 {
                    g.set(x, y, 0, mid)
                } else if r <= 11.2 {
                    g.set(x, y, 0, outer)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-12.0, -12.0, 0.0), voxelScale: 0.28)
    }

    /// Feathery multi-height 3D grass blades & tall pastel foxglove/delphinium/rosebud tufts (Iryliaworks botanical carpet!)
    /// variant: 0=meadow cream/lavender/buttercup, 1=sakura blush/ivory, 2=autumn ochre/apricot, 3=highland heather/sage, 4=sky periwinkle/cream, 5=deep eucalyptus moss
    static func buildLushGrassFlowerTuft(variant: Int) -> VoxelMeshData {
        staticCacheLock.lock()
        if let hit = tuftMeshCache[variant] {
            staticCacheLock.unlock()
            return hit
        }
        staticCacheLock.unlock()

        var g = VoxelGrid(sizeX: 20, sizeY: 20, sizeZ: 12)
        let bladeRamp: PainterlyRamp
        let blooms: [UInt32]
        switch variant {
        case 1:
            // Blossom / Sakura
            bladeRamp = PainterlyRamp([0x436E48, 0x67945E, 0x91BD7D, 0xBDD89B])
            blooms = [0xF5A8C0, 0xF7BE98, 0xC8A8EE, 0xFFF5EC]
        case 2:
            // Autumn
            bladeRamp = PainterlyRamp([0x646236, 0x8C8244, 0xB3A058, 0xD4C076])
            blooms = [0xF2A640, 0xD86C4A, 0xF5DC84, 0xC25A3C]
        case 3:
            // Highland
            bladeRamp = PainterlyRamp([0x365942, 0x527B58, 0x779F74, 0xA2BE93])
            blooms = [0xB092DC, 0x8CB8D8, 0xECD268, 0xF4EFE0]
        case 4:
            // Sky Island
            bladeRamp = PainterlyRamp([0x437452, 0x689C6D, 0x91C089, 0xBEDC9E])
            blooms = [0x7AD0F8, 0xFFF6E6, 0xF5DF88, 0xF2B2CA]
        case 5:
            // Deep Woods
            bladeRamp = PainterlyRamp([0x2B523A, 0x41744F, 0x5F9668, 0x87B882])
            blooms = [0x5E9E68, 0xE8F5C8, 0x8AB0E8, 0xA4D4A0]
        default:
            // Sunlit Meadow
            bladeRamp = PainterlyRamp([0x3F6A3E, 0x5E9154, 0x84B56C, 0xB0D488])
            blooms = [0xF5D050, 0xF092B0, 0x7CC0EC, 0xFFF4DC]
        }

        // Dense velvety clover & moss cushion base (overlapping ellipsoids greedy-merge into clean low-poly quads!)
        g.fillRotatedEllipsoid(center: SIMD3(10, 10, 1.3), radii: SIMD3(7.4, 7.2, 2.2)) { x, y, z, d in
            if z < 0 || (d > 0.80 && fHash(x, y, z + variant * 5) > 0.62) { return nil }
            return bladeRamp.sample(tone: 0.25 + Float(z) * 0.20, x: x, y: y, z: z, seed: variant + 1, material: .foliage)
        }
        g.fillRotatedEllipsoid(center: SIMD3(6.8, 8.6, 1.4), radii: SIMD3(4.2, 4.0, 2.0)) { x, y, z, _ in
            if z < 0 { return nil }
            return bladeRamp.sample(tone: 0.35 + Float(z) * 0.20, x: x, y: y, z: z, seed: variant + 2, material: .foliage)
        }
        g.fillRotatedEllipsoid(center: SIMD3(13.2, 11.4, 1.5), radii: SIMD3(4.4, 4.0, 2.1)) { x, y, z, _ in
            if z < 0 { return nil }
            return bladeRamp.sample(tone: 0.42 + Float(z) * 0.20, x: x, y: y, z: z, seed: variant + 3, material: .foliage)
        }
        // 18 clustered grass tufts & colorful wildflower blooms (~3.5× fewer triangles than 52 isolated needles!)
        for i in 0..<18 {
            let s1 = fHash(i, variant * 13 + 7, 1)
            let s2 = fHash(i, variant * 19 + 3, 2)
            let s3 = fHash(i, variant * 29 + 11, 3)
            let bx = max(2, min(17, Int(2.5 + s1 * 15.0)))
            let by = max(2, min(17, Int(2.5 + s2 * 15.0)))
            let isFlowerStalk = (i == 2 || i == 8 || i == 14)
            let h = isFlowerStalk ? (6 + Int(s3 * 3.5)) : (3 + Int(s3 * 3.0))
            let bHex = blooms[i % blooms.count]
            for dz in 1..<h {
                if isFlowerStalk && dz >= h - 2 {
                    g.set(bx, by, dz, VoxelCell(hex: bHex, material: .foliage))
                    if dz == h - 2 {
                        g.set(bx - 1, by, dz, VoxelCell(hex: bHex, material: .foliage))
                        g.set(bx + 1, by, dz, VoxelCell(hex: bHex, material: .foliage))
                    }
                } else {
                    let tone = Float(dz) / Float(max(1, h - 1))
                    let leafCell = bladeRamp.sample(tone: tone, x: bx, y: by, z: dz, seed: variant + 3, material: .foliage)
                    g.set(bx, by, dz, leafCell)
                    if dz <= 3 && i % 2 == 0 {
                        g.set(bx + 1, by, dz, leafCell)
                    }
                }
            }
            if !isFlowerStalk && i % 2 == 0 {
                let fz = min(8, h)
                g.set(bx, by, fz, VoxelCell(hex: bHex, material: .foliage))
                g.set(bx + 1, by, max(1, fz - 1), VoxelCell(hex: blooms[(i + 1) % blooms.count], material: .foliage))
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xFFF7E8, coolShadowHex: 0x3E4D5A, strength: 0.16, mottle: 0.08, seed: 300 + variant)
        let built = VoxelMesher.mesh(g, originOffset: SIMD3(-10, -10, 0), voxelScale: 0.36, skipBottomFaceAtZ0: true)
        staticCacheLock.lock()
        tuftMeshCache[variant] = built
        staticCacheLock.unlock()
        return built
    }

    /// Organic cluster of beveled 3D stepping flagstones breaking up flat terrain/road seams!
    /// style: 0=meadow cream/moss, 1=highland slate, 2=obsidian/ember, 3=sky alabaster/gold
    static func buildSteppingPaverCluster(style: Int) -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 12, sizeZ: 3)
        let sLight: VoxelCell
        let sDark: VoxelCell
        let accent: VoxelCell
        switch style {
        case 1:
            sLight = VoxelCell(hex: 0x7A848F)
            sDark = VoxelCell(hex: 0x4E5761)
            accent = VoxelCell(hex: 0x4B7542, material: .foliage)
        case 2:
            sLight = VoxelCell(hex: 0x352F42, material: .metal)
            sDark = VoxelCell(hex: 0x1D1926, material: .metal)
            accent = VoxelCell(hex: 0xFF6B22, material: .emissive)
        case 3:
            sLight = VoxelCell(hex: 0xEDEFF2)
            sDark = VoxelCell(hex: 0xCDD4DC)
            accent = VoxelCell(hex: 0xF0C24A, material: .metal)
        default:
            sLight = VoxelCell(hex: 0xD4CBB8)
            sDark = VoxelCell(hex: 0xA89E8B)
            accent = VoxelCell(hex: 0x5A8C42, material: .foliage)
        }
        let slabs: [(Float, Float, Float, Float)] = [(4.2, 4.2, 2.8, 2.2), (9.8, 5.2, 2.4, 2.6), (6.5, 9.0, 2.5, 1.9)]
        for (cx, cy, rx, ry) in slabs {
            g.fillRotatedEllipsoid(center: SIMD3(cx, cy, 0.6), radii: SIMD3(rx, ry, 1.1), rotZ: cx * 0.25) { x, y, z, d in
                guard z >= 0 && z <= 1 else { return nil }
                if d > 0.85 && fHash(x, y, style + 3) > 0.72 { return accent }
                return z == 1 ? sLight : sDark
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -6, 0), voxelScale: 0.55, skipBottomFaceAtZ0: true)
    }

    static func buildCombatDividerPillar(isSky: Bool) -> VoxelMeshData {
        // Fluted carved garden column with ivy/gold filigree & glowing lantern finial (same world footprint!)
        var g = VoxelGrid(sizeX: 8, sizeY: 8, sizeZ: 18)
        let base = isSky ? marbleMid : stoneDark
        let body = isSky ? marbleLight : stoneMid
        let trim = isSky ? VoxelCell(hex: 0xF0C24A, material: .metal) : stoneLight
        let vine = VoxelCell(hex: 0x4E8F43, material: .foliage)
        let vineHi = VoxelCell(hex: 0x76B856, material: .foliage)
        let rune = isSky ? glowCyanBright : glowWarm
        g.fillBox(xRange: 0...7, yRange: 0...7, zRange: 0...2, base)
        g.fillBox(xRange: 1...6, yRange: 1...6, zRange: 3...3, trim)
        g.fillBox(xRange: 2...5, yRange: 2...5, zRange: 4...12) { x, y, z in
            if !isSky && ((x == 2 && y == 2 && z <= 9 && z % 2 == 0) || (x == 5 && y == 2 && z >= 6 && z <= 11)) { return z % 3 == 0 ? vineHi : vine }
            return (z % 4 == 0) ? trim : body
        }
        g.fillBox(xRange: 1...6, yRange: 1...6, zRange: 13...14, trim)
        g.fillBox(xRange: 2...5, yRange: 2...5, zRange: 15...16, rune)
        g.fillBox(xRange: 3...4, yRange: 3...4, zRange: 17...17, trim)
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x45495C, strength: 0.26, mottle: 0.10, seed: 251)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-4, -4, 0), voxelScale: 0.78, skipBottomFaceAtZ0: true)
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
        // Artisanal carved fantasy archway with fluted gilded columns, stained-glass rose medallion & trailing flowering ivy!
        var g = VoxelGrid(sizeX: 26, sizeY: 10, sizeZ: 28)
        let base = finalBoss ? obsidian : (isSky ? marbleMid : stoneDark)
        let body = finalBoss ? violet : (isSky ? marbleLight : VoxelCell(hex: 0xC9C2B2))
        let trim = finalBoss ? VoxelCell(hex: 0xFF5A2A, material: .emissive) : VoxelCell(hex: 0xE8BA46, material: .metal)
        let vine = VoxelCell(hex: 0x527354, material: .foliage)
        let vineHi = VoxelCell(hex: 0x86A17B, material: .foliage)
        let blossom = VoxelCell(hex: 0xE6BBC2, material: .foliage)
        let roseOuter = finalBoss ? VoxelCell(hex: 0x8B70A8, material: .crystal) : (isSky ? VoxelCell(hex: 0x94C4D4, material: .crystal) : VoxelCell(hex: 0xE3B688, material: .crystal))
        let roseCore = finalBoss ? VoxelCell(hex: 0xD98A9E, material: .emissive) : (isSky ? glowCyanBright : VoxelCell(hex: 0xDF9BA8, material: .emissive))
        let lantern = finalBoss ? glowMagenta : (isSky ? glowCyanBright : glowWarm)

        // Stepped plinth footings
        g.fillBox(xRange: 1...6, yRange: 1...8, zRange: 0...2, base)
        g.fillBox(xRange: 19...24, yRange: 1...8, zRange: 0...2, base)
        // Fluted twin columns with gilded bands
        for x0 in [2, 20] {
            g.fillBox(xRange: x0...(x0 + 3), yRange: 2...7, zRange: 3...15) { x, _, z in
                (z == 7 || z == 12 || z == 15) ? trim : ((x == x0 || x == x0 + 3) ? base : body)
            }
            // Capitals
            g.fillBox(xRange: (x0 - 1)...(x0 + 4), yRange: 1...8, zRange: 15...16, trim)
        }
        // Graceful stepped voussoir arch spanning x 3...22
        for x in 3...22 {
            let dx = Float(x) - 12.5
            let archZ = 15.0 + sqrt(max(0.0, 90.25 - dx * dx)) * 0.88
            let zLo = Int(archZ.rounded())
            let zHi = min(26, zLo + 2)
            for z in zLo...zHi {
                g.fillBox(xRange: x...x, yRange: 2...7, zRange: z...z, (z == zHi) ? trim : ((x % 2 == 0) ? body : base))
            }
        }
        // Ornate stained-glass rose medallion crowning the keystone (Iryliaworks signature!)
        let rx: Float = 12.5, rz: Float = 22.8
        for z in 19...26 {
            for x in 9...16 {
                let d = hypot(Float(x) - rx, Float(z) - rz)
                if d <= 3.9 && d >= 2.8 {
                    g.fillBox(xRange: x...x, yRange: 2...7, zRange: z...z, trim)
                } else if d < 2.8 {
                    let petal = abs(sin(atan2(Float(z) - rz, Float(x) - rx) * 4.0)) > 0.45
                    let cell = d < 1.3 ? roseCore : (petal ? roseOuter : trim)
                    g.fillBox(xRange: x...x, yRange: 4...5, zRange: z...z, cell)
                }
            }
        }
        if finalBoss {
            // Sharp volcanic altar horns flanking medallion
            g.fillSpireBlade(from: SIMD3(4, 5, 16), to: SIMD3(1, 5, 26), widthVec: SIMD3(0, 1, 0), thickness: 1.4, rStart: 2.2, rEnd: 0.4) { _, _, _, t, _ in t > 0.65 ? trim : obsidian }
            g.fillSpireBlade(from: SIMD3(22, 5, 16), to: SIMD3(25, 5, 26), widthVec: SIMD3(0, 1, 0), thickness: 1.4, rStart: 2.2, rEnd: 0.4) { _, _, _, t, _ in t > 0.65 ? trim : obsidian }
            g.fillBox(xRange: 12...13, yRange: 3...6, zRange: 27...27, lantern)
        } else if isSky {
            // Gilded angel-wing finials flanking rose window
            g.fillSpireBlade(from: SIMD3(7, 5, 23), to: SIMD3(2, 5, 27), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.5, rEnd: 0.35) { _, _, _, _, _ in trim }
            g.fillSpireBlade(from: SIMD3(18, 5, 23), to: SIMD3(23, 5, 27), widthVec: SIMD3(0, 0, 1), thickness: 1.0, rStart: 1.5, rEnd: 0.35) { _, _, _, _, _ in trim }
            g.fillBox(xRange: 12...13, yRange: 4...5, zRange: 27...27, lantern)
        } else {
            // Lush asymmetric creeping flowering ivy draping down the carved stonework!
            let drapes: [(Int, Int, Int)] = [(4, 19, 8), (6, 21, 6), (8, 22, 5), (17, 22, 7), (19, 20, 6), (21, 18, 9), (3, 14, 5)]
            for (vx, vzTop, len) in drapes {
                for i in 0..<len {
                    let isFl = (i == len - 1 || i == len / 2) && (vx % 2 == 0)
                    g.set(vx, 1, max(1, vzTop - i), VoxelCell(hex: isFl ? 0xFF9EBC : (i % 2 == 0 ? 0x3F823B : 0x6DB854), material: .foliage))
                    if i % 3 == 0 { g.set(vx, 2, max(1, vzTop - i), i % 2 == 0 ? vine : vineHi) }
                }
            }
            // Extra floral cluster on upper right corner
            g.fillRotatedEllipsoid(center: SIMD3(20.5, 2.5, 21.5), radii: SIMD3(2.8, 1.5, 2.0)) { x, y, z, _ in fHash(x, y, z) > 0.72 ? blossom : vineHi }
            g.fillBox(xRange: 12...13, yRange: 4...5, zRange: 16...18, woodDark)
            g.fillBox(xRange: 12...13, yRange: 4...5, zRange: 14...15, lantern)
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5EFE0, coolShadowHex: 0x45495C, strength: 0.28, mottle: 0.10, seed: 250)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-13, -5, 0), voxelScale: 0.78, skipBottomFaceAtZ0: true)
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
        // Fine-voxel 12×28×12 faceted crystal arrow/bolt pointing along +Y with swept translucent fletching!
        var g = VoxelGrid(sizeX: 12, sizeY: 28, sizeZ: 12)
        let tip = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let bevel = VoxelCell(hex: 0xDCEEF8, material: .crystal)
        let core = VoxelCell(hex: 0xFFF0C2, material: .emissive)
        let fin = VoxelCell(hex: 0xFFE6A8, alpha: 185, material: .translucent)
        // Sleek core shaft
        g.fillBox(xRange: 5...6, yRange: 2...20, zRange: 5...6, core)
        // Faceted crystal arrowhead (+Y = 18..27)
        for y in 18...27 {
            let t = Float(y - 18) / 9.0
            let w = max(0, Int(((1.0 - t) * 4.2).rounded()))
            for x in (5 - w)...(6 + w) {
                for z in (5 - w)...(6 + w) {
                    if abs(Float(x) - 5.5) + abs(Float(z) - 5.5) <= Float(w) + 0.6 {
                        let isCenter = (x == 5 || x == 6) && (z == 5 || z == 6)
                        g.set(x, y, z, (isCenter || y >= 25) ? tip : bevel)
                    }
                }
            }
        }
        // Swept translucent tail fins
        for y in 0...9 {
            let span = max(0, (10 - y) / 2)
            for s in 1...max(1, span) {
                let fy = y
                g.set(max(0, 5 - s), fy, 5, fin)
                g.set(min(11, 6 + s), fy, 6, fin)
                if s <= 3 {
                    g.set(5, fy, max(0, 5 - s), fin)
                    g.set(6, fy, min(11, 6 + s), fin)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6.0, -14.0, -6.0), voxelScale: 0.38)
    }

    static func buildVoxelFXOrb() -> VoxelMeshData {
        // Fine-voxel 16×16×16 blazing star-core + translucent outer aura + thin tilted crystal equatorial ring!
        var g = VoxelGrid(sizeX: 16, sizeY: 16, sizeZ: 16)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let aura = VoxelCell(hex: 0xE8F6FF, alpha: 120, material: .translucent)
        let ring = VoxelCell(hex: 0xFFF4D4, alpha: 160, material: .translucent)
        let c: Float = 7.5
        for z in 0...15 {
            let dz = Float(z) - c
            for y in 0...15 {
                let dy = Float(y) - c
                for x in 0...15 {
                    let dx = Float(x) - c
                    let d = sqrt(dx * dx + dy * dy + dz * dz)
                    if d <= 3.6 {
                        g.set(x, y, z, core)
                    } else if d >= 4.8 && d <= 6.2 {
                        let man = abs(dx) + abs(dy) + abs(dz)
                        if man <= 9.2 || ((x + y + z) % 2 == 0) {
                            g.set(x, y, z, aura)
                        }
                    }
                    // Thin tilted equatorial crystal ring
                    let tiltZ = dz * 0.90 + dx * 0.42
                    let radXY = hypot(dx * 0.90 - dz * 0.42, dy)
                    if abs(tiltZ) <= 0.65 && radXY >= 6.6 && radXY <= 7.3 {
                        g.set(x, y, z, ring)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8.0, -8.0, -8.0), voxelScale: 0.34)
    }

    static func buildVoxelFXSparkCube() -> VoxelMeshData {
        // Fine-voxel 8×8×8 crisp octahedral star-spark diamond (replaces blocky 2×2×2 spark cube!)
        var g = VoxelGrid(sizeX: 8, sizeY: 8, sizeZ: 8)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let tip = VoxelCell(hex: 0xFFF2CC, alpha: 175, material: .translucent)
        let c: Float = 3.5
        for z in 0...7 {
            let dz = abs(Float(z) - c)
            for y in 0...7 {
                let dy = abs(Float(y) - c)
                for x in 0...7 {
                    let dx = abs(Float(x) - c)
                    let man = dx + dy + dz
                    if man <= 2.3 {
                        g.set(x, y, z, core)
                    } else if man <= 4.1 && max(dx, max(dy, dz)) >= 2.2 {
                        let offAxes = (dx > 1.2 ? 1 : 0) + (dy > 1.2 ? 1 : 0) + (dz > 1.2 ? 1 : 0)
                        if offAxes <= 1 { g.set(x, y, z, tip) }
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-4.0, -4.0, -4.0), voxelScale: 0.28)
    }

    static func buildFXCrystalShard() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 6, sizeY: 6, sizeZ: 12)
        let core = VoxelCell(hex: 0xF5F8FA, material: .emissive)
        let facet = VoxelCell(hex: 0xEBF3FA, material: .crystal)
        let cx: Float = 2.5, cy: Float = 2.5, cz: Float = 5.5
        for z in 0...11 {
            let dz = abs(Float(z) - cz) / 6.0
            let maxR = max(0.35, (1.0 - dz) * 2.2)
            for y in 0...5 {
                for x in 0...5 {
                    let manhattan = abs(Float(x) - cx) + abs(Float(y) - cy)
                    if manhattan <= maxR {
                        let isCore = dz > 0.62 || manhattan <= maxR * 0.45
                        g.set(x, y, z, isCore ? core : facet)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-3.0, -3.0, -6.0), voxelScale: 0.25)
    }

    /// 10×10×22 S-curved licking flame tongue with luminous core and warm outer shell.
    static func buildFXFlameWisp() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 10, sizeY: 10, sizeZ: 22)
        let core = VoxelCell(hex: 0xFFF8E8, material: .emissive)
        let midGlow = VoxelCell(hex: 0xFFF2D6, material: .emissive)
        let shell = VoxelCell(hex: 0xF2D4B0, material: .solid)
        let tip = VoxelCell(hex: 0xD4B096, material: .solid)
        for z in 2...21 {
            let t = Float(z - 2) / 19.0
            let cx: Float = 4.5 + sin(t * 4.4) * (1.2 + t * 0.9)
            let cy: Float = 4.5 + cos(t * 3.6 + 0.5) * (0.4 + t * 0.9)
            let r: Float = t < 0.28 ? (2.1 + sin(t / 0.28 * Float.pi * 0.5) * 1.15)
                : max(0.55, 3.25 * pow(1.0 - (t - 0.28) / 0.72, 1.25))
            for y in 0...9 {
                for x in 0...9 {
                    let dx = (Float(x) - cx)
                    let dy = (Float(y) - cy) * 1.18
                    let d = hypot(dx, dy)
                    if d <= r {
                        if z <= 7 && d <= r * 0.62 {
                            g.set(x, y, z, core)
                        } else if z <= 15 {
                            g.set(x, y, z, d <= r * 0.45 ? midGlow : shell)
                        } else {
                            g.set(x, y, z, d <= r * 0.42 ? midGlow : tip)
                        }
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-5.0, -5.0, -4.0), voxelScale: 0.14)
    }

    /// 14×6×24 delicate crystalline ice-feather / frost plume with swept barbs.
    static func buildFXFrostPlume() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 6, sizeZ: 24)
        let spine = VoxelCell(hex: 0xF4FDFF, material: .emissive)
        let inner = VoxelCell(hex: 0xD8EEFA, material: .crystal)
        let outer = VoxelCell(hex: 0xB8D8EE, material: .crystal)
        for z in 1...22 {
            g.set(6, 2, z, spine)
            g.set(7, 3, z, spine)
            if z >= 3 && z <= 19 {
                g.set(6, 3, z, inner)
                g.set(7, 2, z, inner)
            }
        }
        let barbRoots = [4, 8, 12, 16]
        let barbSpans = [4, 5, 5, 3]
        for (bi, rz) in barbRoots.enumerated() {
            let span = barbSpans[bi]
            for s in 1...span {
                let bz = min(23, rz + s)
                let cell = s >= span - 1 ? outer : inner
                let lx = max(0, 6 - s)
                let rx = min(13, 7 + s)
                g.set(lx, 2, bz, cell)
                g.set(rx, 3, bz, cell)
                if s <= 2 && bz + 1 <= 22 {
                    g.set(lx, 3, bz + 1, inner)
                    g.set(rx, 2, bz + 1, inner)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7.0, -3.0, -12.0), voxelScale: 0.13)
    }

    /// 13×13×13 crisp 3D 6-ray celestial star sparkle (zero boxy cube feel).
    static func buildFXStarCross() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 13, sizeY: 13, sizeZ: 13)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let arm = VoxelCell(hex: 0xDCE8F5, material: .crystal)
        let c: Float = 6.0
        for z in 0...12 {
            for y in 0...12 {
                for x in 0...12 {
                    let dx = abs(Float(x) - c)
                    let dy = abs(Float(y) - c)
                    let dz = abs(Float(z) - c)
                    let dist = sqrt(dx * dx + dy * dy + dz * dz)
                    if dist <= 1.65 {
                        g.set(x, y, z, core)
                        continue
                    }
                    let ax = max(dy, dz)
                    let ay = max(dx, dz)
                    let az = max(dx, dy)
                    let wX = max(0.35, 1.4 - (dx / 5.8) * 1.0)
                    let wY = max(0.35, 1.4 - (dy / 5.8) * 1.0)
                    let wZ = max(0.35, 1.4 - (dz / 5.8) * 1.0)
                    if (dx <= 5.8 && ax <= wX && dy + dz <= wX * 1.35) {
                        g.set(x, y, z, dx <= 2.9 ? core : arm)
                    } else if (dy <= 5.8 && ay <= wY && dx + dz <= wY * 1.35) {
                        g.set(x, y, z, dy <= 2.9 ? core : arm)
                    } else if (dz <= 5.8 && az <= wZ && dx + dy <= wZ * 1.35) {
                        g.set(x, y, z, dz <= 2.9 ? core : arm)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6.5, -6.5, -6.5), voxelScale: 0.12)
    }

    /// 48×48×3 ultra-delicate filigree magic circle: translucent hairline + dashed inner arc + emissive cardinal star studs.
    static func buildFXRuneRing() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 48, sizeY: 48, sizeZ: 3)
        let outerLine = VoxelCell(hex: 0xE8F4FF, alpha: 145, material: .translucent)
        let innerDash = VoxelCell(hex: 0xE8F4FF, alpha: 105, material: .translucent)
        let pip = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let c: Float = 23.5
        for y in 0...47 {
            for x in 0...47 {
                let dx = Float(x) - c
                let dy = Float(y) - c
                let r = hypot(dx, dy)
                if r >= 20.7 && r <= 21.8 {
                    g.set(x, y, 1, outerLine)
                } else if r >= 18.4 && r <= 19.2 {
                    var deg = atan2(dy, dx) * 180.0 / Float.pi
                    if deg < 0 { deg += 360.0 }
                    if Int(deg / 15.0) % 2 == 0 {
                        g.set(x, y, 1, innerDash)
                    }
                }
            }
        }
        for i in 0..<8 {
            let ang = Float(i) * (Float.pi * 2.0 / 8.0)
            let px = Int((c + cos(ang) * 21.3).rounded())
            let py = Int((c + sin(ang) * 21.3).rounded())
            g.set(px, py, 1, pip)
            if i % 2 == 0 {
                // Slightly larger cardinal 3D micro-star studs (z=0..2)
                g.set(px, py, 0, pip)
                g.set(px, py, 2, pip)
                g.set(max(0, px - 1), py, 1, pip)
                g.set(min(47, px + 1), py, 1, pip)
                g.set(px, max(0, py - 1), 1, pip)
                g.set(px, min(47, py + 1), 1, pip)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-24.0, -24.0, -1.5), voxelScale: 0.28)
    }

    /// 12×8×6 gently cupped organic sakura petal / curled leaf shell (neutral shaded, non-emissive blowout).
    static func buildFXPetalLeaf() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 12, sizeY: 8, sizeZ: 6)
        let baseCol = VoxelCell(hex: 0xF8F4F0, material: .solid)
        let midCol = VoxelCell(hex: 0xEAE4E8, material: .solid)
        let edgeCol = VoxelCell(hex: 0xD8D0D8, material: .solid)
        let cx: Float = 5.5, cy: Float = 3.5
        for y in 0...7 {
            for x in 0...11 {
                let dx = Float(x) - cx
                let dy = Float(y) - cy
                let oval = (dx / 5.2) * (dx / 5.2) + (dy / 3.2) * (dy / 3.2)
                if oval <= 1.0 {
                    let zf = 2.0 + 0.08 * dx * dx + 0.06 * dy * dy
                    let z = max(0, min(5, Int(zf.rounded())))
                    let cell = dx < -1.5 ? baseCol : (oval > 0.65 ? edgeCol : midCol)
                    g.set(x, y, z, cell)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6.0, -4.0, -3.0), voxelScale: 0.14)
    }

    /// 8×8×22 sleek asymmetric hexagonal crystal obelisk with inner emissive energy vein.
    static func buildFXPrismShard() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 8, sizeY: 8, sizeZ: 22)
        let lowerFacet = VoxelCell(hex: 0xCBDDF0, material: .crystal)
        let upperFacet = VoxelCell(hex: 0xEAF4FF, material: .crystal)
        let vein = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let cx: Float = 3.5, cy: Float = 3.5
        for z in 1...20 {
            let t = Float(z - 1) / 19.0
            let maxR: Float = t < 0.25 ? (1.0 + t * 8.0) : (t > 0.68 ? max(0.55, 3.0 * (1.0 - (t - 0.68) / 0.32)) : 3.0)
            let biasX = (t - 0.4) * 0.45
            for y in 0...7 {
                for x in 0...7 {
                    let dx = abs(Float(x) - (cx + biasX))
                    let dy = abs(Float(y) - cy)
                    let hexD = max(dx + dy * 0.58, dy * 1.15)
                    if hexD <= maxR {
                        if z >= 5 && z <= 17 && dx <= 0.7 && dy <= 0.7 {
                            g.set(x, y, z, vein)
                        } else {
                            g.set(x, y, z, t >= 0.5 ? upperFacet : lowerFacet)
                        }
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-4.0, -4.0, -11.0), voxelScale: 0.15)
    }

    static func buildVoxelFXShockRing() -> VoxelMeshData {
        // Thin filigree shockwave ring (razor emissive leading rim + delicate narrow skirt + 8 crest notches)
        var g = VoxelGrid(sizeX: 48, sizeY: 48, sizeZ: 4)
        let rim = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let skirt = VoxelCell(hex: 0xFFECC8, alpha: 85, material: .translucent)
        let c: Float = 23.5
        for y in 0...47 {
            let dy = Float(y) - c
            for x in 0...47 {
                let dx = Float(x) - c
                let r = hypot(dx, dy)
                if r >= 21.7 && r <= 22.6 {
                    g.set(x, y, 1, rim)
                } else if r >= 20.3 && r < 21.7 {
                    g.set(x, y, 0, skirt)
                }
            }
        }
        for i in 0..<8 {
            let ang = Float(i) * (Float.pi * 0.25)
            let px = Int((c + cos(ang) * 22.4).rounded())
            let py = Int((c + sin(ang) * 22.4).rounded())
            g.set(px, py, 2, rim)
            g.set(px, py, 3, rim)
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-24.0, -24.0, 0), voxelScale: 0.38)
    }

    static func buildVoxelFXPillar() -> VoxelMeshData {
        // Fine-voxel 24×24×40 twin spiralling emissive rune ribbons inside a fluted translucent light veil!
        var g = VoxelGrid(sizeX: 24, sizeY: 24, sizeZ: 40)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let veil = VoxelCell(hex: 0xE6F4FF, alpha: 135, material: .translucent)
        let c: Float = 11.5
        for z in 0...39 {
            let twist = Float(z) * 0.30
            for y in 0...23 {
                let dy = Float(y) - c
                for x in 0...23 {
                    let dx = Float(x) - c
                    let d = hypot(dx, dy)
                    if d >= 6.5 && d <= 9.2 {
                        let ang = atan2(dy, dx)
                        if abs(sin(ang * 4.0)) > 0.40 {
                            g.set(x, y, z, veil)
                        }
                    }
                }
            }
            for s in 0..<2 {
                let ang = twist + Float(s) * Float.pi
                let rx = Int((c + cos(ang) * 4.4).rounded())
                let ry = Int((c + sin(ang) * 4.4).rounded())
                g.set(rx, ry, z, core)
                g.set(min(23, rx + 1), ry, z, core)
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-12.0, -12.0, 0), voxelScale: 0.44)
    }

    static func buildVoxelFXBarrierRing() -> VoxelMeshData {
        // Delicate 48×48×6 double-layer hex-ward rune band!
        var g = VoxelGrid(sizeX: 48, sizeY: 48, sizeZ: 6)
        let shell = VoxelCell(hex: 0xD8FAFF, alpha: 145, material: .translucent)
        let rune = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let c: Float = 23.5
        for y in 0...47 {
            let dy = Float(y) - c
            for x in 0...47 {
                let dx = Float(x) - c
                let d = hypot(dx, dy)
                if d >= 21.8 && d <= 22.9 {
                    let ang = atan2(dy, dx) + Float.pi
                    let seg = Int((ang / (Float.pi * 2.0)) * 24.0)
                    if seg % 4 == 0 {
                        g.set(x, y, 2, rune)
                        g.set(x, y, 3, rune)
                    } else {
                        g.set(x, y, 1, shell)
                        g.set(x, y, 4, shell)
                    }
                } else if d >= 19.6 && d <= 20.4 {
                    let ang = atan2(dy, dx) + Float.pi
                    let seg = Int((ang / (Float.pi * 2.0)) * 36.0)
                    if seg % 2 == 0 {
                        g.set(x, y, 2, shell)
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-24.0, -24.0, -3.0), voxelScale: 0.38)
    }

    // MARK: - Sculpted Micro-Voxel Item & Equipment Icons (22 Distinct Shapes, Storybook Painterly Ramps!)

    enum VoxelItemIconShape: String, CaseIterable {
        case sword, greatsword, bow, staff, spear, axe, instrument
        case plateArmor, robeArmor, shield
        case ring, amulet, boots
        case potion, revivalStone
        case dagger, hammer, crossbow, codex, crown, hourglass, cloak
    }

    static func buildItemIcon(
        shape: VoxelItemIconShape,
        primaryHex: UInt32,
        accentHex: UInt32,
        gemHex: UInt32,
        rarityTier: Int = 2,
        setTheme: VoxelGearTheme = .neutral
    ) -> VoxelMeshData {
        let pHarm = PainterlyRamp.harmonizeStorybookHex(primaryHex, warmShift: 0.08, desaturate: 0.14)
        let aHarm = PainterlyRamp.harmonizeStorybookHex(accentHex, warmShift: 0.08, desaturate: 0.10)
        let priCell = VoxelCell(hex: pHarm, material: .solid)
        let priRamp = PainterlyRamp([priCell.shaded(factor: 0.64).hexValue, pHarm, priCell.shaded(factor: 1.22).hexValue, 0xF4F2EA])
        let priMetalRamp = PainterlyRamp([priCell.shaded(factor: 0.66).hexValue, pHarm, priCell.shaded(factor: 1.24).hexValue, 0xF2F5F8])
        let acc = VoxelCell(hex: aHarm, material: .metal)
        let accHi = VoxelCell(hex: PainterlyRamp.harmonizeStorybookHex(aHarm, warmShift: 0.10, desaturate: 0.05), material: .metal).shaded(factor: 1.15)
        let gem = VoxelCell(hex: gemHex, material: .emissive)
        let crystal = VoxelCell(hex: gemHex, material: .crystal)
        let leatherRamp = PainterlyRamp([0x472F1E, 0x6B472D, 0x8D603D])
        let woodRamp = PainterlyRamp([0x593B22, 0x875B34, 0xAD7B48])
        let steelRamp = PainterlyRamp([0x7A8796, 0xA8B6C4, 0xD4DCE4, 0xF0F4F8])
        let clothWhite = VoxelCell(hex: 0xECE6D8)
        let ornate = rarityTier >= 4 || setTheme != .neutral

        func finalize(_ g: inout VoxelGrid, ox: Float, oy: Float, oz: Float, scale: Float = 0.44, seed: Int = 91) -> VoxelMeshData {
            g.applyPainterlySurfaceShading(warmLightHex: 0xF5EBD8, coolShadowHex: 0x454563, strength: 0.24, mottle: 0.09, seed: seed)
            return VoxelMesher.mesh(g, originOffset: SIMD3(ox, oy, oz), voxelScale: scale)
        }

        switch shape {
        case .sword, .greatsword:
            let wide = shape == .greatsword
            var g = VoxelGrid(sizeX: 30, sizeY: 12, sizeZ: 42)
            g.fillSphere(cx: 15, cy: 6, cz: 3.5, rx: 2.8, ry: 2.4, rz: 2.6) { _, _, _, d in d > 0.7 ? accHi : acc }
            g.fillSphere(cx: 15, cy: 6, cz: 3.2, rx: 1.4, ry: 2.5, rz: 1.4) { _, _, _, _ in gem }
            g.fillCapsule(from: SIMD3(15, 6, 5.5), to: SIMD3(15, 6, 12.2), rStart: 1.7, rEnd: 1.65) { x, y, z, _ in
                z % 2 == 0 ? leatherRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 1) : leatherRamp.sample(tone: 0.28, x: x, y: y, z: z, seed: 2)
            }
            // Swept ornate crossguard + dragon/star wings on high-tier swords
            g.fillSweptCurve(points: [SIMD3(4.5, 6, 14.5), SIMD3(10.0, 6, 12.6), SIMD3(15, 6, 12.8), SIMD3(20.0, 6, 12.6), SIMD3(25.5, 6, 14.5)], radii: [1.1, 1.85, 2.2, 1.85, 1.1]) { _, _, _, t in
                (t > 0.42 && t < 0.58) ? accHi : acc
            }
            if ornate {
                for sx in [-1.0 as Float, 1.0] {
                    g.fillSpireBlade(from: SIMD3(15 + sx * 8.5, 6, 14.2), to: SIMD3(15 + sx * 12.5, 6, 18.8), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 1.5, rEnd: 0.35) { _, _, _, t, _ in t > 0.7 ? gem : accHi }
                }
            }
            g.fillSphere(cx: 15, cy: 4.5, cz: 13.0, rx: 1.8, ry: 1.6, rz: 1.8) { _, _, _, _ in gem }
            g.fillSpireBlade(from: SIMD3(15, 6, 14.2), to: SIMD3(15, 6, wide ? 39.5 : 38.0), widthVec: SIMD3(1, 0, 0), thickness: wide ? 2.4 : 1.9, rStart: wide ? 5.6 : 3.9, rEnd: 0.45) { x, y, z, t, e in
                if ornate && e < 0.24 && t > 0.12 && t < 0.80 { return (z % 3 == 0) ? gem : crystal }
                if e < 0.22 && t < 0.72 { return steelRamp.sample(tone: 0.30, x: x, y: y, z: z, seed: 3, material: .metal) }
                if e > 0.72 { return steelRamp.sample(tone: 0.92, x: x, y: y, z: z, seed: 4, material: .metal) }
                return priMetalRamp.sample(tone: 0.35 + e * 0.52 + t * 0.12, x: x, y: y, z: z, seed: 5, material: .metal)
            }
            return finalize(&g, ox: -15, oy: -6, oz: -21, scale: 0.42, seed: 10)

        case .dagger:
            var g = VoxelGrid(sizeX: 28, sizeY: 10, sizeZ: 36)
            for (ox, tilt, zShift) in [(10.5 as Float, -0.22 as Float, 0.0 as Float), (17.5, 0.22, 3.0)] {
                let p0 = SIMD3<Float>(ox, 5, 5 + zShift)
                let p1 = SIMD3<Float>(ox + sin(tilt) * 8, 5, 13 + zShift)
                let p2 = SIMD3<Float>(ox + sin(tilt) * 20, 5, 31 + zShift)
                g.fillCapsule(from: p0, to: p1, rStart: 1.25, rEnd: 1.2) { x, y, z, _ in leatherRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 11) }
                g.fillRotatedEllipsoid(center: p1, radii: SIMD3(3.8, 1.8, 1.1), rotY: tilt) { _, _, _, _ in acc }
                g.fillSpireBlade(from: p1, to: p2, widthVec: SIMD3(cos(tilt), 0, -sin(tilt)), thickness: 1.25, rStart: 3.1, rEnd: 0.35) { x, y, z, t, e in
                    if e < 0.28 && t > 0.15 && t < 0.78 { return gem }
                    return priMetalRamp.sample(tone: 0.32 + e * 0.62, x: x, y: y, z: z, seed: 12, material: .metal)
                }
            }
            return finalize(&g, ox: -14, oy: -5, oz: -18, scale: 0.45, seed: 13)

        case .bow:
            var g = VoxelGrid(sizeX: 26, sizeY: 10, sizeZ: 40)
            g.fillSweptCurve(points: [SIMD3(6, 5, 4), SIMD3(14, 5, 10), SIMD3(18, 5, 16), SIMD3(16.5, 5, 20), SIMD3(18, 5, 24), SIMD3(14, 5, 30), SIMD3(6, 5, 36)], radii: [1.1, 1.8, 2.0, 2.2, 2.0, 1.8, 1.1]) { x, y, z, t in
                if t < 0.12 || t > 0.88 { return ornate ? gem : accHi }
                if t > 0.42 && t < 0.58 { return leatherRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 14) }
                return setTheme != .neutral ? priRamp.sample(tone: 0.42 + abs(t - 0.5) * 0.5, x: x, y: y, z: z, seed: 15) : woodRamp.sample(tone: 0.42 + abs(t - 0.5) * 0.5, x: x, y: y, z: z, seed: 16)
            }
            g.fillCapsule(from: SIMD3(6, 5, 4.5), to: SIMD3(6, 5, 35.5), rStart: 0.45, rEnd: 0.45) { _, _, _, _ in clothWhite }
            // Nocked radiant arrow
            g.fillCapsule(from: SIMD3(5.5, 5, 20), to: SIMD3(22.5, 5, 20), rStart: 0.7, rEnd: 0.7) { _, _, _, _ in woodRamp.sample(tone: 0.7, x: 0, y: 0, z: 0, seed: 17) }
            g.fillSpireBlade(from: SIMD3(20.5, 5, 20), to: SIMD3(25.0, 5, 20), widthVec: SIMD3(0, 0, 1), thickness: 0.9, rStart: 2.3, rEnd: 0.3) { _, _, _, _, _ in gem }
            g.fillTrianglePlate(a: SIMD3(5.5, 5, 20), b: SIMD3(2.2, 5, 22.8), c: SIMD3(8.0, 5, 20), thickness: 0.7) { _, _, _, _, _ in accHi }
            g.fillTrianglePlate(a: SIMD3(5.5, 5, 20), b: SIMD3(2.2, 5, 17.2), c: SIMD3(8.0, 5, 20), thickness: 0.7) { _, _, _, _, _ in accHi }
            return finalize(&g, ox: -13, oy: -5, oz: -20, scale: 0.43, seed: 18)

        case .crossbow:
            var g = VoxelGrid(sizeX: 32, sizeY: 16, sizeZ: 28)
            g.fillSweptCurve(points: [SIMD3(4, 8, 12), SIMD3(16, 8, 17), SIMD3(28, 8, 12)], radii: [1.3, 2.0, 1.3]) { _, _, _, t in
                (t < 0.14 || t > 0.86) ? accHi : priMetalRamp.sample(tone: 0.55, x: 0, y: 0, z: 0, seed: 19, material: .metal)
            }
            g.fillCapsule(from: SIMD3(4.5, 8, 12), to: SIMD3(16, 8, 9), rStart: 0.45, rEnd: 0.45) { _, _, _, _ in clothWhite }
            g.fillCapsule(from: SIMD3(27.5, 8, 12), to: SIMD3(16, 8, 9), rStart: 0.45, rEnd: 0.45) { _, _, _, _ in clothWhite }
            g.fillBox(xRange: 14...18, yRange: 6...10, zRange: 5...21) { x, y, z in
                z >= 19 ? acc : woodRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 20)
            }
            g.fillSpireBlade(from: SIMD3(16, 8, 21), to: SIMD3(16, 8, 26), widthVec: SIMD3(1, 0, 0), thickness: 1.0, rStart: 2.2, rEnd: 0.35) { _, _, _, _, _ in gem }
            return finalize(&g, ox: -16, oy: -8, oz: -14, scale: 0.46, seed: 21)

        case .staff:
            var g = VoxelGrid(sizeX: 24, sizeY: 16, sizeZ: 42)
            g.fillSweptCurve(points: [SIMD3(12, 8, 2), SIMD3(12.6, 8, 14), SIMD3(11.6, 8, 24), SIMD3(12, 8, 29)], radii: [1.5, 1.8, 1.65, 2.0]) { x, y, z, t in
                (t < 0.12 || t > 0.85) ? acc : woodRamp.sample(tone: 0.38 + t * 0.35, x: x, y: y, z: z, seed: 22)
            }
            // Sculpted crescent cradle clutching a faceted crystal sphere
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(12, 8, 28), SIMD3(12 + sx * 6.5, 8, 31.5), SIMD3(12 + sx * 5.2, 8, 38.5)], radii: [1.5, 1.35, 0.7]) { _, _, _, t in
                    t > 0.7 ? accHi : acc
                }
            }
            g.fillSphere(cx: 12, cy: 8, cz: 34.0, rx: 4.1, ry: 4.1, rz: 4.5) { _, _, _, d in d > 0.62 ? crystal : gem }
            if ornate {
                for k in 0..<8 {
                    let a = Float(k) / 8.0 * Float.pi * 2.0
                    g.fillSphere(cx: 12 + cos(a) * 6.8, cy: 8 + sin(a) * 6.8, cz: 34.0, rx: 0.75, ry: 0.75, rz: 0.75) { _, _, _, _ in accHi }
                }
            }
            return finalize(&g, ox: -12, oy: -8, oz: -21, scale: 0.42, seed: 23)

        case .codex:
            var g = VoxelGrid(sizeX: 28, sizeY: 16, sizeZ: 34)
            g.fillBox(xRange: 4...23, yRange: 4...12, zRange: 4...29) { x, y, z in
                let cover = (y <= 5 || y >= 11 || x == 4)
                if cover {
                    if x <= 6 || z == 4 || z == 29 || x == 23 { return acc }
                    return priRamp.sample(tone: 0.46, x: x, y: y, z: z, seed: 24)
                }
                return z % 2 == 0 ? clothWhite : VoxelCell(hex: 0xDDD3BE)
            }
            g.fillSphere(cx: 14, cy: 3.8, cz: 16.5, rx: 4.2, ry: 1.5, rz: 4.8) { _, _, _, d in d > 0.65 ? accHi : gem }
            if ornate {
                for (cx, cz) in [(6, 6), (21, 6), (6, 27), (21, 27)] {
                    g.fillBox(xRange: (cx - 1)...(cx + 1), yRange: 3...5, zRange: (cz - 1)...(cz + 1), accHi)
                }
            }
            return finalize(&g, ox: -14, oy: -8, oz: -17, scale: 0.45, seed: 25)

        case .spear:
            var g = VoxelGrid(sizeX: 20, sizeY: 12, sizeZ: 42)
            g.fillCapsule(from: SIMD3(10, 6, 2), to: SIMD3(10, 6, 26), rStart: 1.4, rEnd: 1.35) { x, y, z, t in
                (t < 0.12 || t > 0.86) ? acc : woodRamp.sample(tone: 0.45, x: x, y: y, z: z, seed: 26)
            }
            g.fillSweptCurve(points: [SIMD3(4.5, 6, 26.5), SIMD3(10, 6, 24.8), SIMD3(15.5, 6, 26.5)], radii: [0.9, 1.8, 0.9]) { _, _, _, _ in accHi }
            g.fillSpireBlade(from: SIMD3(10, 6, 26.0), to: SIMD3(10, 6, 40.5), widthVec: SIMD3(1, 0, 0), thickness: 1.8, rStart: 3.8, rEnd: 0.4) { x, y, z, t, e in
                if e < 0.25 && t > 0.16 && t < 0.80 { return gem }
                return priMetalRamp.sample(tone: 0.40 + e * 0.55, x: x, y: y, z: z, seed: 27, material: .metal)
            }
            return finalize(&g, ox: -10, oy: -6, oz: -21, scale: 0.42, seed: 28)

        case .axe:
            var g = VoxelGrid(sizeX: 32, sizeY: 12, sizeZ: 40)
            g.fillCapsule(from: SIMD3(16, 6, 2), to: SIMD3(16, 6, 36), rStart: 1.6, rEnd: 1.45) { x, y, z, t in
                (t < 0.12 || t > 0.78) ? acc : woodRamp.sample(tone: 0.46, x: x, y: y, z: z, seed: 29)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSpireBlade(from: SIMD3(16 + sx * 1.8, 6, 27.5), to: SIMD3(16 + sx * 13.8, 6, 28.0), widthVec: SIMD3(0, 0, 1), thickness: 2.0, rStart: 4.8, rEnd: 8.8) { x, y, z, t, e in
                    if t > 0.76 { return steelRamp.sample(tone: 0.90, x: x, y: y, z: z, seed: 30, material: .metal) }
                    if ornate && t > 0.32 && t < 0.60 && e < 0.25 { return gem }
                    return priMetalRamp.sample(tone: 0.34 + t * 0.46, x: x, y: y, z: z, seed: 31, material: .metal)
                }
            }
            g.fillSphere(cx: 16, cy: 4.5, cz: 27.5, rx: 2.0, ry: 1.8, rz: 2.2) { _, _, _, _ in gem }
            return finalize(&g, ox: -16, oy: -6, oz: -20, scale: 0.42, seed: 32)

        case .hammer:
            var g = VoxelGrid(sizeX: 30, sizeY: 16, sizeZ: 40)
            g.fillCapsule(from: SIMD3(15, 8, 2), to: SIMD3(15, 8, 28), rStart: 1.7, rEnd: 1.6) { x, y, z, t in
                t < 0.22 ? acc : woodRamp.sample(tone: 0.44, x: x, y: y, z: z, seed: 33)
            }
            g.fillBox(xRange: 3...27, yRange: 3...13, zRange: 24...36) { x, y, z in
                let trim = (x <= 5 || x >= 25 || y == 3 || y == 13 || z == 24 || z == 36)
                if trim { return acc }
                if (x == 14 || x == 15 || x == 16) && z >= 28 && z <= 32 { return gem }
                return priMetalRamp.sample(tone: 0.48, x: x, y: y, z: z, seed: 34, material: .metal)
            }
            g.fillSpireBlade(from: SIMD3(15, 8, 36), to: SIMD3(15, 8, 39), widthVec: SIMD3(1, 0, 0), thickness: 1.8, rStart: 2.4, rEnd: 0.4) { _, _, _, _, _ in accHi }
            return finalize(&g, ox: -15, oy: -8, oz: -20, scale: 0.42, seed: 35)

        case .instrument:
            var g = VoxelGrid(sizeX: 24, sizeY: 12, sizeZ: 34)
            g.fillSweptCurve(points: [SIMD3(6, 6, 6), SIMD3(12, 6, 3.5), SIMD3(18, 6, 6), SIMD3(19, 6, 18), SIMD3(16, 6, 28), SIMD3(10, 6, 30), SIMD3(5, 6, 24), SIMD3(6, 6, 6)], radii: [1.6, 2.0, 1.6, 1.5, 1.6, 1.8, 1.5, 1.6]) { x, y, z, t in
                (t < 0.25 || t > 0.72) ? acc : woodRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 36)
            }
            for sx in [8, 11, 14, 16] {
                g.fillCapsule(from: SIMD3(Float(sx), 6, 6), to: SIMD3(Float(sx), 6, 27), rStart: 0.4, rEnd: 0.4) { _, _, _, _ in gem }
            }
            return finalize(&g, ox: -12, oy: -6, oz: -17, scale: 0.45, seed: 37)

        case .plateArmor:
            var g = VoxelGrid(sizeX: 34, sizeY: 18, sizeZ: 34)
            g.fillRotatedEllipsoid(center: SIMD3(17, 9, 15), radii: SIMD3(8.5, 6.2, 10.5)) { x, y, z, _ in
                if z <= 7 || z >= 23 { return acc }
                return priMetalRamp.sample(tone: 0.42 + Float(z - 8) * 0.03, x: x, y: y, z: z, seed: 38, material: .metal)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillRotatedEllipsoid(center: SIMD3(17 + sx * 10.5, 9, 22.5), radii: SIMD3(5.4, 5.8, 5.2), rotY: sx * 0.35) { x, y, z, _ in
                    z >= 25 ? accHi : priMetalRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 39, material: .metal)
                }
                if ornate {
                    g.fillSpireBlade(from: SIMD3(17 + sx * 12.5, 9, 24.5), to: SIMD3(17 + sx * 16.0, 9, 30.0), widthVec: SIMD3(0, 1, 0), thickness: 1.2, rStart: 2.2, rEnd: 0.4) { _, _, _, t, _ in t > 0.7 ? gem : accHi }
                }
            }
            g.fillSphere(cx: 17, cy: 3.0, cz: 18.0, rx: 2.8, ry: 1.5, rz: 3.2) { _, _, _, _ in gem }
            g.fillBox(xRange: 13...21, yRange: 3...15, zRange: 24...30, .empty)
            return finalize(&g, ox: -17, oy: -9, oz: -17, scale: 0.43, seed: 40)

        case .robeArmor:
            var g = VoxelGrid(sizeX: 32, sizeY: 16, sizeZ: 34)
            g.fillSpireBlade(from: SIMD3(16, 8, 2), to: SIMD3(16, 8, 25), widthVec: SIMD3(1, 0, 0), thickness: 4.8, rStart: 10.5, rEnd: 6.2) { x, y, z, t, e in
                if t < 0.14 || t > 0.88 || e < 0.16 { return acc }
                return priRamp.sample(tone: 0.40 + t * 0.35, x: x, y: y, z: z, seed: 41)
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(16 + sx * 5.8, 8, 22), SIMD3(16 + sx * 12.5, 8, 18), SIMD3(16 + sx * 13.5, 8, 13)], radii: [3.2, 2.8, 2.4]) { x, y, z, t in
                    t > 0.82 ? acc : priRamp.sample(tone: 0.50, x: x, y: y, z: z, seed: 42)
                }
            }
            g.fillRotatedEllipsoid(center: SIMD3(16, 8, 25.5), radii: SIMD3(6.8, 5.2, 3.4)) { _, _, _, _ in accHi }
            g.fillSphere(cx: 16, cy: 3.5, cz: 21.0, rx: 2.3, ry: 1.4, rz: 2.6) { _, _, _, _ in gem }
            return finalize(&g, ox: -16, oy: -8, oz: -17, scale: 0.43, seed: 43)

        case .cloak:
            var g = VoxelGrid(sizeX: 30, sizeY: 16, sizeZ: 36)
            g.fillTrianglePlate(a: SIMD3(8, 7, 25), b: SIMD3(22, 7, 25), c: SIMD3(15, 13, 3), thickness: 2.4) { x, y, z, _, v in
                v > 0.84 ? acc : priRamp.sample(tone: 0.68 - v * 0.38, x: x, y: y, z: z, seed: 44)
            }
            g.fillRotatedEllipsoid(center: SIMD3(15, 8, 27.5), radii: SIMD3(8.2, 5.8, 5.6)) { x, y, z, _ in
                if y < 5 && z < 28 { return nil }
                return priRamp.sample(tone: 0.58, x: x, y: y, z: z, seed: 45)
            }
            g.fillSphere(cx: 15, cy: 4.5, cz: 23.0, rx: 2.0, ry: 1.3, rz: 2.0) { _, _, _, _ in gem }
            return finalize(&g, ox: -15, oy: -8, oz: -18, scale: 0.43, seed: 46)

        case .shield:
            var g = VoxelGrid(sizeX: 28, sizeY: 12, sizeZ: 34)
            g.fillTrianglePlate(a: SIMD3(4, 6, 20), b: SIMD3(24, 6, 20), c: SIMD3(14, 6, 3), thickness: 2.8) { _, _, _, u, v in
                (u < 0.12 || v < 0.12 || u + v > 0.88) ? acc : priMetalRamp.sample(tone: 0.50, x: 0, y: 0, z: 0, seed: 47, material: .metal)
            }
            g.fillBox(xRange: 4...24, yRange: 5...7, zRange: 19...30) { x, _, z in
                (x == 4 || x == 24 || z == 30) ? accHi : priMetalRamp.sample(tone: 0.56, x: x, y: 6, z: z, seed: 48, material: .metal)
            }
            g.fillSphere(cx: 14, cy: 4.2, cz: 19.5, rx: 3.4, ry: 1.6, rz: 4.0) { _, _, _, d in d > 0.65 ? crystal : gem }
            return finalize(&g, ox: -14, oy: -6, oz: -17, scale: 0.44, seed: 49)

        case .ring:
            var g = VoxelGrid(sizeX: 26, sizeY: 14, sizeZ: 28)
            for k in 0..<24 {
                let a = Float(k) / 24.0 * Float.pi * 2.0
                g.fillSphere(cx: 13 + cos(a) * 8.2, cy: 7, cz: 11.5 + sin(a) * 8.0, rx: 1.9, ry: 2.6, rz: 1.9) { _, _, _, _ in k % 4 == 0 ? accHi : acc }
            }
            g.fillRotatedEllipsoid(center: SIMD3(13, 7, 20.8), radii: SIMD3(4.5, 4.0, 4.2)) { _, _, _, d in d > 0.68 ? crystal : gem }
            g.fillRotatedEllipsoid(center: SIMD3(13, 7, 17.8), radii: SIMD3(3.8, 3.6, 1.5)) { _, _, _, _ in accHi }
            return finalize(&g, ox: -13, oy: -7, oz: -14, scale: 0.48, seed: 50)

        case .amulet:
            var g = VoxelGrid(sizeX: 26, sizeY: 12, sizeZ: 34)
            g.fillSweptCurve(points: [SIMD3(13, 6, 31), SIMD3(8, 6, 26), SIMD3(11, 6, 19)], radii: [0.65, 0.65, 0.7]) { _, _, _, _ in accHi }
            g.fillSweptCurve(points: [SIMD3(13, 6, 31), SIMD3(18, 6, 26), SIMD3(15, 6, 19)], radii: [0.65, 0.65, 0.7]) { _, _, _, _ in accHi }
            g.fillRotatedEllipsoid(center: SIMD3(13, 6, 12.5), radii: SIMD3(6.8, 2.8, 8.0)) { _, _, _, d in d > 0.72 ? acc : priMetalRamp.sample(tone: 0.56, x: 0, y: 0, z: 0, seed: 51, material: .metal) }
            g.fillRotatedEllipsoid(center: SIMD3(13, 4.2, 12.5), radii: SIMD3(4.2, 2.2, 5.2)) { _, _, _, d in d > 0.62 ? crystal : gem }
            return finalize(&g, ox: -13, oy: -6, oz: -17, scale: 0.45, seed: 52)

        case .crown:
            var g = VoxelGrid(sizeX: 28, sizeY: 26, sizeZ: 22)
            for k in 0..<24 {
                let a = Float(k) / 24.0 * Float.pi * 2.0
                g.fillSphere(cx: 14 + cos(a) * 9.5, cy: 13 + sin(a) * 9.0, cz: 5.5, rx: 2.0, ry: 2.0, rz: 2.8) { _, _, _, _ in k % 4 == 0 ? accHi : acc }
            }
            for k in 0..<6 {
                let a = Float(k) / 6.0 * Float.pi * 2.0
                let bx = 14 + cos(a) * 9.5, by = 13 + sin(a) * 9.0
                g.fillSpireBlade(from: SIMD3(bx, by, 7.5), to: SIMD3(bx + cos(a) * 1.4, by + sin(a) * 1.4, 17.5), widthVec: SIMD3(-sin(a), cos(a), 0), thickness: 1.5, rStart: 2.6, rEnd: 0.5) { _, _, _, t, _ in t > 0.72 ? gem : accHi }
                g.fillSphere(cx: bx + cos(a) * 1.2, cy: by + sin(a) * 1.2, cz: 18.2, rx: 1.2, ry: 1.2, rz: 1.2) { _, _, _, _ in gem }
            }
            g.fillRotatedEllipsoid(center: SIMD3(14, 13, 6.2), radii: SIMD3(7.5, 7.0, 4.0)) { _, _, _, _ in VoxelCell(hex: 0xA82632) }
            return finalize(&g, ox: -14, oy: -13, oz: -11, scale: 0.46, seed: 53)

        case .hourglass:
            var g = VoxelGrid(sizeX: 22, sizeY: 22, sizeZ: 34)
            let glass = VoxelCell(hex: 0xE6F6FF, alpha: 180, material: .translucent)
            g.fillRotatedEllipsoid(center: SIMD3(11, 11, 4.0), radii: SIMD3(7.5, 7.5, 1.5)) { _, _, _, _ in acc }
            g.fillRotatedEllipsoid(center: SIMD3(11, 11, 30.0), radii: SIMD3(7.5, 7.5, 1.5)) { _, _, _, _ in acc }
            for aIdx in 0..<3 {
                let a = Float(aIdx) * Float.pi * 2.0 / 3.0
                g.fillCapsule(from: SIMD3(11 + cos(a) * 6.2, 11 + sin(a) * 6.2, 4.5), to: SIMD3(11 + cos(a) * 6.2, 11 + sin(a) * 6.2, 29.5), rStart: 0.85, rEnd: 0.85) { _, _, _, _ in accHi }
            }
            g.fillRotatedEllipsoid(center: SIMD3(11, 11, 10.5), radii: SIMD3(4.8, 4.8, 5.5)) { _, _, z, d in d < 0.78 && z <= 12 ? gem : glass }
            g.fillRotatedEllipsoid(center: SIMD3(11, 11, 23.5), radii: SIMD3(4.8, 4.8, 5.5)) { _, _, z, d in d < 0.72 && z <= 22 ? crystal : glass }
            g.fillCapsule(from: SIMD3(11, 11, 11.0), to: SIMD3(11, 11, 22.0), rStart: 0.55, rEnd: 0.55) { _, _, _, _ in gem }
            return finalize(&g, ox: -11, oy: -11, oz: -17, scale: 0.44, seed: 54)

        case .boots:
            var g = VoxelGrid(sizeX: 30, sizeY: 24, sizeZ: 28)
            for bx in [8.5 as Float, 21.5] {
                g.fillSweptCurve(points: [SIMD3(bx, 13.5, 22), SIMD3(bx, 13.5, 10), SIMD3(bx, 8.0, 5.5)], radii: [3.8, 3.6, 3.3]) { x, y, z, t in
                    t < 0.14 ? accHi : priRamp.sample(tone: 0.46 + (1.0 - t) * 0.25, x: x, y: y, z: z, seed: 55)
                }
                g.fillRotatedEllipsoid(center: SIMD3(bx, 13.5, 22.5), radii: SIMD3(4.4, 4.4, 1.5)) { _, _, _, _ in acc }
                let side: Float = bx < 15 ? -1 : 1
                g.fillSpireBlade(from: SIMD3(bx + side * 3.5, 14, 17), to: SIMD3(bx + side * 7.2, 20, 25), widthVec: SIMD3(0, 1, 0), thickness: 1.0, rStart: 2.6, rEnd: 0.4) { _, _, _, t, _ in t > 0.65 ? gem : clothWhite }
            }
            return finalize(&g, ox: -15, oy: -12, oz: -14, scale: 0.46, seed: 56)

        case .potion:
            var g = VoxelGrid(sizeX: 24, sizeY: 24, sizeZ: 32)
            let glass = VoxelCell(hex: 0xEDF8FF, alpha: 175, material: .translucent)
            let liquid = VoxelCell(hex: pHarm, material: .emissive)
            g.fillSphere(cx: 12, cy: 12, cz: 11.0, rx: 8.5, ry: 8.5, rz: 8.0) { _, _, z, d in
                if z <= 13 && d <= 0.84 { return z >= 12 ? gem : liquid }
                return glass
            }
            g.fillCapsule(from: SIMD3(12, 12, 18.0), to: SIMD3(12, 12, 24.5), rStart: 3.1, rEnd: 3.1) { _, _, z, _ in z <= 19 ? acc : glass }
            g.fillRotatedEllipsoid(center: SIMD3(12, 12, 25.0), radii: SIMD3(4.0, 4.0, 1.2)) { _, _, _, _ in glass }
            g.fillCylinder(cx: 12, cy: 12, z0: 25, z1: 29, radius: 2.7) { x, y, z, _ in leatherRamp.sample(tone: 0.56, x: x, y: y, z: z, seed: 57) }
            return finalize(&g, ox: -12, oy: -12, oz: -16, scale: 0.46, seed: 58)

        case .revivalStone:
            var g = VoxelGrid(sizeX: 24, sizeY: 24, sizeZ: 34)
            g.fillSpireBlade(from: SIMD3(12, 12, 2), to: SIMD3(12, 12, 31), widthVec: SIMD3(1, 0, 0), thickness: 6.2, rStart: 7.4, rEnd: 0.6) { _, _, z, _, _ in
                z % 4 == 0 ? gem : crystal
            }
            for sx in [-1.0 as Float, 1.0] {
                g.fillSweptCurve(points: [SIMD3(12, 12, 5), SIMD3(12 + sx * 8.5, 12, 16), SIMD3(12, 12, 27)], radii: [1.1, 1.25, 1.1]) { _, _, _, _ in accHi }
            }
            return finalize(&g, ox: -12, oy: -12, oz: -17, scale: 0.45, seed: 59)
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

    static func buildIconMinionEgg() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 14, sizeY: 14, sizeZ: 16)
        let shellLight = VoxelCell(hex: 0xFAF3DF)
        let shellShade = VoxelCell(hex: 0xE6D8B8)
        let spotGreen = VoxelCell(hex: 0x45C98E)
        let spotGold = VoxelCell(hex: 0xFFD95A, material: .emissive)
        let nestDark = VoxelCell(hex: 0x7A4E28)
        let nestMid = VoxelCell(hex: 0xA8723E)
        let cx: Float = 6.5, cy: Float = 6.5
        // Woven golden-bronze nest bowl
        for z in 1...4 {
            let outerR: Float = z == 1 ? 4.4 : 5.4
            let innerR: Float = z <= 2 ? 0.0 : 3.7
            for y in 0...13 {
                for x in 0...13 {
                    let d = hypot(Float(x) - cx, Float(y) - cy)
                    if d >= innerR && d <= outerR {
                        let twig = ((x + y + z) % 3 == 0) ? goldDark : ((x + z) % 2 == 0 ? nestMid : nestDark)
                        g.set(x, y, z, z == 4 && d >= 4.4 ? gold : twig)
                    }
                }
            }
        }
        // Tapered ivory companion egg with playful emerald & luminous gold speckles
        for z in 3...13 {
            let t = Float(z - 3) / 10.0
            let r = sin(t * Float.pi * 0.88 + 0.18) * 3.9 * (1.0 - max(0, t - 0.5) * 0.45)
            for y in 1...12 {
                for x in 1...12 {
                    let d = hypot(Float(x) - cx, Float(y) - cy)
                    if d <= r {
                        let isFrontSpot = (y < 6) && ((x == 5 && z == 7) || (x == 8 && z == 9) || (x == 6 && z == 10) || (x == 4 && z == 6))
                        let isGoldSpot = (y < 5) && ((x == 7 && z == 8) || (x == 5 && z == 11))
                        let isSideSpot = (y >= 8) && ((x == 6 && z == 8) || (x == 8 && z == 6))
                        let cell: VoxelCell = isGoldSpot ? spotGold : ((isFrontSpot || isSideSpot) ? spotGreen : (z >= 10 || y < 5 ? shellLight : shellShade))
                        g.set(x, y, z, cell)
                    }
                }
            }
        }
        g.set(6, 6, 14, spotGold); g.set(7, 6, 14, shellLight)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-7, -7, -8), voxelScale: 1.0)
    }

    static func buildIconQuizScroll() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 8, sizeZ: 16)
        let paper = VoxelCell(hex: 0xF7EAD0)
        let paperEdge = VoxelCell(hex: 0xDFC79C)
        let rod = VoxelCell(hex: 0x8F5E34)
        let rodDark = VoxelCell(hex: 0x623E20)
        let runeCyan = VoxelCell(hex: 0x4AF2FF, material: .emissive)
        let inkLine = VoxelCell(hex: 0x4B3626)
        // Top & bottom turned wooden rollers with gilded end caps
        for z in [2, 13] {
            g.fillBox(xRange: 2...13, yRange: 2...5, zRange: z...(z + 1), rod)
            g.fillBox(xRange: 2...13, yRange: 2...5, zRange: z...z, rodDark)
            g.fillBox(xRange: 1...1, yRange: 2...5, zRange: z...(z + 1), gold)
            g.fillBox(xRange: 14...14, yRange: 2...5, zRange: z...(z + 1), gold)
        }
        // Parchment body
        g.fillBox(xRange: 3...12, yRange: 3...4, zRange: 4...12) { x, _, z in
            (x == 3 || x == 12 || z == 4 || z == 12) ? paperEdge : paper
        }
        // Subtle ruled ink lines & glowing cyan '?' crest on the front face
        for x in 5...10 {
            if x != 7 && x != 8 { g.set(x, 2, 10, inkLine) }
        }
        g.set(6, 2, 10, runeCyan); g.set(7, 2, 11, runeCyan); g.set(8, 2, 11, runeCyan)
        g.set(9, 2, 10, runeCyan); g.set(9, 2, 9, runeCyan); g.set(8, 2, 8, runeCyan)
        g.set(7, 2, 7, runeCyan); g.set(7, 2, 5, runeCyan)
        // Wax seal accent on bottom-right corner
        let wax = VoxelCell(hex: 0xD94542)
        g.fillBox(xRange: 10...11, yRange: 2...2, zRange: 5...6, wax)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -4, -8), voxelScale: 1.0)
    }

    static func buildIconCrossedSwords() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 6, sizeZ: 16)
        let blade = VoxelCell(hex: 0xC8D5E3)
        let bladeHi = VoxelCell(hex: 0xF2F7FC)
        let grip = VoxelCell(hex: 0x5C3B24)
        let pommel = VoxelCell(hex: 0xFF4F5E, material: .emissive)
        func drawSword(mirror: Bool) {
            for i in 1...13 {
                let x = mirror ? (15 - i) : i
                let z = i + 1
                let yMid = mirror ? 3 : 2
                guard z >= 0 && z <= 15 && x >= 0 && x <= 15 else { continue }
                if i <= 3 {
                    g.set(x, yMid, z, i == 1 ? pommel : grip)
                } else {
                    g.set(x, yMid, z, i >= 12 ? bladeHi : blade)
                    if i >= 5 && i <= 12 {
                        let gx = mirror ? (x - 1) : (x + 1)
                        if gx >= 0 && gx <= 15 { g.set(gx, yMid, z, bladeHi) }
                    }
                }
            }
            // Gold crossguard perpendicular to the hilt
            for o in -2...2 {
                let cx = mirror ? (11 + o) : (4 + o)
                let cz = 5 - o
                if cx >= 0 && cx <= 15 && cz >= 0 && cz <= 15 {
                    g.set(cx, mirror ? 3 : 2, cz, gold)
                    g.set(cx, mirror ? 2 : 3, cz, goldDark)
                }
            }
        }
        drawSword(mirror: false)
        drawSword(mirror: true)
        // Bright steel clash glint at center
        g.set(7, 2, 8, VoxelCell(hex: 0xFFF3A8, material: .emissive))
        g.set(8, 3, 8, VoxelCell(hex: 0xFFF3A8, material: .emissive))
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -3, -8), voxelScale: 1.0)
    }

    static func buildIconArenaBanner() -> VoxelMeshData {
        var g = VoxelGrid(sizeX: 16, sizeY: 8, sizeZ: 16)
        let violet = VoxelCell(hex: 0x7A3FC4)
        let violetDark = VoxelCell(hex: 0x4E2485)
        let gem = VoxelCell(hex: 0xE6B8FF, material: .emissive)
        let cx: Float = 7.5
        // Royal horned duel shield
        for z in 2...13 {
            let t = Float(z - 2) / 11.0
            let halfW: Float = z <= 5 ? 1.8 + t * 8.5 : 5.4 - max(0, t - 0.85) * 4.5
            let xLo = max(2, Int(round(cx - halfW)))
            let xHi = min(13, Int(round(cx + halfW)))
            for x in xLo...xHi {
                let isRim = x == xLo || x == xHi || z == 2 || z == 13
                let cell = isRim ? gold : ((x + z) % 4 == 0 ? violetDark : violet)
                g.set(x, 3, z, cell)
                g.set(x, 4, z, isRim ? goldDark : violetDark)
            }
        }
        // Twin golden side wing-horns
        for i in 0...3 {
            g.set(2 - min(1, i / 2), 3, 10 + i, gold)
            g.set(13 + min(1, i / 2), 3, 10 + i, gold)
        }
        // Central glowing duel diamond crest
        g.fillBox(xRange: 6...9, yRange: 2...2, zRange: 7...10) { x, _, z in
            (x == 7 || x == 8) && (z == 8 || z == 9) ? gem : gold
        }
        g.set(7, 2, 11, gold); g.set(8, 2, 11, gold)
        g.set(7, 2, 6, gold); g.set(8, 2, 6, gold)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-8, -4, -8), voxelScale: 1.0)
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
        // Dramatic volcanic obsidian & basalt colosseum crag (replaces flat orange checkerboard disc!)
        var g = VoxelGrid(sizeX: 46, sizeY: 46, sizeZ: 22)
        let basaltDark = VoxelCell(hex: 0x282433)
        let basaltMid = VoxelCell(hex: 0x423C4F)
        let basaltHi = VoxelCell(hex: 0x585066)
        let obsRim = VoxelCell(hex: 0x332D40, material: .metal)
        let goldTrim = VoxelCell(hex: 0xD99634, material: .metal)
        let magma = VoxelCell(hex: 0xFF5D1F, material: .emissive)
        let emberCore = VoxelCell(hex: 0xFFC64A, material: .emissive)
        let c: Float = 22.5
        for z in 0...21 {
            let t = Float(z) / 18.0
            for y in 0...45 {
                for x in 0...45 {
                    let dx = Float(x) - c, dy = Float(y) - c
                    let d = hypot(dx, dy)
                    let wobble = (fHash(x / 2, y / 2, z * 3 + 7) - 0.5) * 3.0
                    let ang = atan2(dy, dx)
                    if z >= 18 && z <= 19 {
                        let rDeck: Float = z == 19 ? 21.4 : 22.0
                        if d <= rDeck {
                            if z == 19 && d > 20.0 {
                                // Runed bronze-gold perimeter rim
                                let rune = Int(abs(ang * 12.0)) % 3 == 0
                                g.set(x, y, z, rune ? magma : goldTrim)
                            } else if z == 19 && abs(d - 10.6) < 0.38 {
                                g.set(x, y, z, magma)
                            } else if z == 19 && d > 11.2 && abs(d - 11.2) < 0.45 && abs(sin(ang * 3.0)) < 0.16 {
                                g.set(x, y, z, obsRim)
                            } else {
                                // Weathered dark slate/basalt battle stones with clean recessed seams (no blocky orange specks!)
                                let radSeg = Int((d * 0.55).rounded())
                                let angSeg = Int(((ang + Float.pi) * 6.0 / Float.pi).rounded())
                                let seam = (abs(d - Float(radSeg) / 0.55) < 0.22) || (abs(sin(ang * 6.0)) < 0.035 && d > 3.5)
                                if seam {
                                    g.set(x, y, z, basaltDark)
                                } else {
                                    let n = fHash(radSeg, angSeg, 11)
                                    g.set(x, y, z, n > 0.66 ? basaltHi : (n > 0.28 ? basaltMid : basaltDark))
                                }
                            }
                        }
                    } else if z == 20 || z == 21 {
                        // Jagged perimeter rim-spikes crowning the volcanic pit
                        if d >= 20.2 && d <= 21.5 && abs(sin(ang * 4.0)) > 0.92 && (z == 20 || abs(sin(ang * 4.0)) > 0.97) {
                            g.set(x, y, z, z == 21 ? emberCore : obsRim)
                        }
                    } else {
                        let coneR = pow(max(0.0, t), 0.70) * 21.8 + wobble
                        if d <= coneR {
                            let vein = d > coneR - 1.9 && abs(sin(ang * 5.0 + Float(z) * 0.25)) < 0.14 && z < 16
                            g.set(x, y, z, vein ? (fHash(x, y, z) > 0.6 ? emberCore : magma) : (z % 4 == 0 ? basaltMid : basaltDark))
                        }
                    }
                }
            }
        }
        g.applyPainterlySurfaceShading(warmLightHex: 0xF5E7CE, coolShadowHex: 0x3D354A, strength: 0.30, mottle: 0.12, seed: 252)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-23, -23, -19.5), voxelScale: 1.0)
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
        // Sweeping fine-voxel 36×32×10 crescent blade arc (razor emissive leading edge + feathered translucent wake!)
        var g = VoxelGrid(sizeX: 36, sizeY: 32, sizeZ: 10)
        let core = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        let wakeHi = VoxelCell(hex: 0xFFF0C4, alpha: 165, material: .translucent)
        let wakeLo = VoxelCell(hex: 0xFFE6A8, alpha: 85, material: .translucent)
        let cx: Float = 11.0
        let cy: Float = 15.5
        for y in 0...31 {
            let dy = Float(y) - cy
            let ny = abs(dy) / 15.5
            let taper = max(0.0, 1.0 - ny * ny)
            for x in 0...35 {
                let dx = Float(x) - cx
                guard dx >= 0.0 else { continue }
                let d = hypot(dx, dy)
                let outerR: Float = 18.6 - ny * 1.4
                let innerR: Float = outerR - (1.2 + taper * 5.8)
                guard d >= innerR && d <= outerR else { continue }
                let zMid = max(1, min(8, Int((4.5 + sin(Float(y) * 0.16) * 2.0).rounded())))
                if d >= outerR - (1.0 + taper * 0.8) {
                    g.set(x, y, zMid, core)
                } else if d >= outerR - (2.4 + taper * 2.4) {
                    g.set(x, y, zMid, wakeHi)
                    g.set(x, y, max(0, zMid - 1), wakeLo)
                } else {
                    g.set(x, y, zMid, wakeLo)
                }
            }
        }
        // Subtle trailing star specks behind blade horns
        g.set(16, 4, 4, core); g.set(15, 27, 5, core); g.set(22, 9, 6, wakeHi); g.set(21, 22, 3, wakeHi)
        return VoxelMesher.mesh(g, originOffset: SIMD3(-18.0, -16.0, -5.0), voxelScale: 0.44)
    }

    static func buildVoxelFXShieldWall() -> VoxelMeshData {
        // Curved fine-voxel 12×40×32 Aegis lattice wall with emissive rune border & diamond center crest!
        var g = VoxelGrid(sizeX: 12, sizeY: 40, sizeZ: 32)
        let glass = VoxelCell(hex: 0x7CEEFF, alpha: 135, material: .translucent)
        let lattice = VoxelCell(hex: 0xC8FAFF, alpha: 175, material: .translucent)
        let rim = VoxelCell(hex: 0xFFFFFF, material: .emissive)
        for z in 0...31 {
            let dz = abs(Float(z) - 15.5)
            for y in 0...39 {
                let dy = Float(y) - 19.5
                let ny = dy / 19.5
                let curveX = max(1, min(10, Int((7.2 - ny * ny * 4.5).rounded())))
                let isRim = z == 0 || z == 31 || y == 0 || y == 39
                let isCrest = (abs(dy) + dz <= 5.5) && (abs(abs(dy) + dz - 5.0) <= 0.85)
                let isGrid = ((y + z) % 8 == 0) || ((y - z + 40) % 8 == 0)
                if isRim || isCrest {
                    g.set(curveX, y, z, rim)
                } else if isGrid {
                    g.set(curveX, y, z, lattice)
                } else {
                    g.set(curveX, y, z, glass)
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-6.0, -20.0, 0), voxelScale: 0.50)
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
