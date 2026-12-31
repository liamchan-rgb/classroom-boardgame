import SwiftUI
import MetalKit
import UIKit
import simd
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Art Review Bench Categories, Moods & Actions

enum VoxelArtCategory: String, CaseIterable, Identifiable {
    case monsters
    case heroes
    case stages
    case landmarks
    case floraWildlife
    case props
    case iconsVfx

    var id: String { rawValue }

    var title: String {
        switch self {
        case .monsters: return "怪物/Boss"
        case .heroes: return "英雄职业"
        case .stages: return "场景舞台"
        case .landmarks: return "地标建筑"
        case .floraWildlife: return "树木生态"
        case .props: return "战斗道具"
        case .iconsVfx: return "图标特效"
        }
    }

    var systemImage: String {
        switch self {
        case .monsters: return "flame.fill"
        case .heroes: return "shield.lefthalf.filled"
        case .stages: return "map.fill"
        case .landmarks: return "building.columns.fill"
        case .floraWildlife: return "leaf.fill"
        case .props: return "shippingbox.fill"
        case .iconsVfx: return "sparkles"
        }
    }
}

enum VoxelArtLightingMood: Int, CaseIterable, Identifiable {
    case sunlit = 1
    case moonlit = 2
    case ember = 3
    case frost = 4
    case dusk = 5
    case astral = 6
    case emerald = 7
    case skyCelestial = 8

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .sunlit: return "晴空"
        case .moonlit: return "月夜"
        case .ember: return "熔岩"
        case .frost: return "冰川"
        case .dusk: return "黄昏"
        case .astral: return "星穹"
        case .emerald: return "翡翠"
        case .skyCelestial: return "苍穹"
        }
    }

    var code: Float { Float(rawValue) }

    var swatchColor: Color {
        switch self {
        case .sunlit: return Color(red: 0.45, green: 0.74, blue: 0.96)
        case .moonlit: return Color(red: 0.34, green: 0.44, blue: 0.76)
        case .ember: return Color(red: 0.95, green: 0.44, blue: 0.24)
        case .frost: return Color(red: 0.62, green: 0.85, blue: 0.98)
        case .dusk: return Color(red: 0.96, green: 0.62, blue: 0.30)
        case .astral: return Color(red: 0.64, green: 0.42, blue: 0.92)
        case .emerald: return Color(red: 0.28, green: 0.78, blue: 0.56)
        case .skyCelestial: return Color(red: 0.52, green: 0.84, blue: 1.0)
        }
    }

    var skyTop: SIMD3<Float> {
        switch self {
        case .sunlit: return SIMD3(0.46, 0.60, 0.74)
        case .moonlit: return SIMD3(0.14, 0.17, 0.34)
        case .ember: return SIMD3(0.20, 0.13, 0.18)
        case .frost: return SIMD3(0.28, 0.42, 0.60)
        case .dusk: return SIMD3(0.40, 0.30, 0.46)
        case .astral: return SIMD3(0.14, 0.10, 0.30)
        case .emerald: return SIMD3(0.12, 0.24, 0.23)
        case .skyCelestial: return SIMD3(0.34, 0.56, 0.78)
        }
    }

    var skyHorizon: SIMD3<Float> {
        switch self {
        case .sunlit: return SIMD3(0.90, 0.87, 0.80)
        case .moonlit: return SIMD3(0.28, 0.30, 0.48)
        case .ember: return SIMD3(0.54, 0.32, 0.26)
        case .frost: return SIMD3(0.76, 0.84, 0.92)
        case .dusk: return SIMD3(0.90, 0.68, 0.52)
        case .astral: return SIMD3(0.36, 0.28, 0.54)
        case .emerald: return SIMD3(0.26, 0.44, 0.40)
        case .skyCelestial: return SIMD3(0.84, 0.89, 0.94)
        }
    }

    var haze: SIMD4<Float> { SIMD4<Float>(skyHorizon.x, skyHorizon.y, skyHorizon.z, 0.22) }

    var sunDir: SIMD3<Float> {
        switch self {
        case .sunlit: return simd_normalize(SIMD3(-0.56, -0.52, 1.05))
        case .moonlit: return simd_normalize(SIMD3(0.45, -0.45, 0.95))
        case .ember: return simd_normalize(SIMD3(-0.42, -0.58, 0.82))
        case .frost: return simd_normalize(SIMD3(0.50, -0.50, 1.02))
        case .dusk: return simd_normalize(SIMD3(-0.82, -0.35, 0.52))
        case .astral: return simd_normalize(SIMD3(0.35, -0.55, 0.90))
        case .emerald: return simd_normalize(SIMD3(-0.40, -0.45, 1.10))
        case .skyCelestial: return simd_normalize(SIMD3(-0.48, -0.44, 1.16))
        }
    }
}

enum VoxelArtActionPose: String, CaseIterable, Identifiable {
    case idle
    case move
    case attack
    case hurt
    case victory
    case ko

    var id: String { rawValue }

    var title: String {
        switch self {
        case .idle: return "待机"
        case .move: return "移动"
        case .attack: return "攻击/施法"
        case .hurt: return "受击"
        case .victory: return "欢呼"
        case .ko: return "倒地"
        }
    }
}

enum VoxelArtCameraPreset: String, CaseIterable, Identifiable {
    case threeQuarter
    case front
    case right
    case back
    case top

    var id: String { rawValue }

    var title: String {
        switch self {
        case .threeQuarter: return "3/4"
        case .front: return "正"
        case .right: return "侧"
        case .back: return "背"
        case .top: return "俯"
        }
    }

    var yaw: Float {
        switch self {
        case .threeQuarter: return -0.48
        case .front: return 0.0
        case .right: return -Float.pi * 0.5
        case .back: return Float.pi
        case .top: return -0.15
        }
    }

    var pitch: Float {
        switch self {
        case .threeQuarter: return 0.34
        case .front: return 0.14
        case .right: return 0.22
        case .back: return 0.24
        case .top: return 1.18
        }
    }
}

struct VoxelArtMeshSpec {
    let mesh: VoxelMeshData
    var animMode: Float = 0
    var animSpeed: Float = 4.0
    var animMoveOrWing: Float = 0
    var frontIsPosY: Bool = false
    var windScale: Float = 0
    var emissiveBoost: Float = 0.24
    var showShieldOverlay: Bool = false
    var translucentVFX: Bool = false
    var defaultMood: VoxelArtLightingMood = .sunlit
    var plinthEnabledByDefault: Bool = true
    var pitchBias: Float = 0.0
    var yawBias: Float = 0.0
    var auraSpecies: String? = nil
    var auraIsBoss: Bool = false
    var heroAuraArchetype: VoxelHeroArchetype? = nil
    var heroAuraStar: Int = 1
    var heroAuraStyle: VoxelHeroStyle? = nil
}

enum VoxelArtStageSource {
    case autoChess(VoxelCombatEnvironment, MeadowMapTheme, AutoChessBattleKind, Int, String)
    case miniGame(MiniGameVoxelPreset)
}

struct VoxelArtAsset: Identifiable {
    let id: String
    let category: VoxelArtCategory
    let name: String
    let subtitle: String
    let badge: String?
    let tags: [String]
    let meshBuilder: ((_ heroStar: Int, _ heroPalette: Int) -> VoxelArtMeshSpec)?
    let stageSource: VoxelArtStageSource?

    var isStage: Bool { stageSource != nil }

    var badgeColor: Color {
        switch badge {
        case "Boss": return Color(red: 0.92, green: 0.36, blue: 0.30)
        case "小怪": return Color(red: 0.34, green: 0.72, blue: 0.50)
        case "英雄": return Color(red: 0.32, green: 0.62, blue: 0.96)
        case "自走棋": return Color(red: 0.95, green: 0.62, blue: 0.24)
        case "小游戏": return Color(red: 0.42, green: 0.80, blue: 0.74)
        case "试炼塔": return Color(red: 0.68, green: 0.50, blue: 0.96)
        case "空岛": return Color(red: 0.46, green: 0.78, blue: 0.98)
        case "特效": return Color(red: 0.98, green: 0.78, blue: 0.28)
        case "护盾": return Color(red: 0.28, green: 0.88, blue: 1.00)
        default: return Color.white.opacity(0.28)
        }
    }

    func matches(query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        if name.lowercased().contains(q) || id.lowercased().contains(q) || subtitle.lowercased().contains(q) {
            return true
        }
        if let badge, badge.lowercased().contains(q) { return true }
        return tags.contains { $0.lowercased().contains(q) }
    }
}

struct VoxelArtMeshMetrics: Equatable {
    let opaqueVertices: Int
    let translucentVertices: Int
    let triangleCount: Int
    let boundsSize: SIMD3<Float>
    let animMode: Float
    let frontIsPosY: Bool
}

// MARK: - Complete Asset Catalog (All 22 Monsters/Bosses, 4 Heroes, 23 Stages, Landmarks, Flora/Wildlife, Props, Icons & VFX)

enum VoxelArtCatalog {
    static let heroPaletteNames = ["蓝队", "红队", "绿队", "紫晶", "琥珀", "苍青"]

    static let allTrialTowerBiomes: [(biome: TrialTowerBiome, floor: Int, name: String)] = [
        (.sunlitMeadow, 1, "试炼塔 1F · 晴光草甸"),
        (.woodlandTrail, 2, "试炼塔 2F · 林间古道"),
        (.deepWoods, 3, "试炼塔 3F · 幽翠密林"),
        (.sunlitArena, 4, "试炼塔 4F · 晴空擂台"),
        (.duskArena, 5, "试炼塔 5F · 暮色竞技场"),
        (.moonlitRuins, 6, "试炼塔 6F · 月夜遗迹"),
        (.emeraldAbyss, 7, "试炼塔 7F · 翡翠深渊"),
        (.emberSanctum, 8, "试炼塔 8F · 熔岩圣殿"),
        (.frostSanctum, 9, "试炼塔 9F · 极寒霜殿"),
        (.astralSanctum, 10, "试炼塔 10F · 星穹圣殿")
    ]

    static let allAssets: [VoxelArtAsset] = buildAllAssets()

    static func assets(in category: VoxelArtCategory) -> [VoxelArtAsset] {
        allAssets.filter { $0.category == category }
    }

    static func count(in category: VoxelArtCategory) -> Int {
        allAssets.reduce(0) { $0 + ($1.category == category ? 1 : 0) }
    }

    static func asset(id: String) -> VoxelArtAsset? {
        allAssets.first { $0.id == id }
    }

    private static func meshAsset(
        id: String,
        category: VoxelArtCategory,
        name: String,
        subtitle: String,
        badge: String? = nil,
        tags: [String] = [],
        _ builder: @escaping (_ heroStar: Int, _ heroPalette: Int) -> VoxelArtMeshSpec
    ) -> VoxelArtAsset {
        VoxelArtAsset(id: id, category: category, name: name, subtitle: subtitle, badge: badge, tags: tags, meshBuilder: builder, stageSource: nil)
    }

    private static func stageAsset(
        id: String,
        name: String,
        subtitle: String,
        badge: String,
        tags: [String] = [],
        source: VoxelArtStageSource
    ) -> VoxelArtAsset {
        VoxelArtAsset(id: id, category: .stages, name: name, subtitle: subtitle, badge: badge, tags: tags, meshBuilder: nil, stageSource: source)
    }

    private static func buildAllAssets() -> [VoxelArtAsset] {
        var list: [VoxelArtAsset] = []

        // 1. All 22 Monsters & Bosses
        let creatures: [(species: String, name: String, isBoss: Bool, extraTags: [String])] = [
            ("slime", "捣蛋史莱姆", false, ["果冻", "水滴"]),
            ("hopShroom", "蹦跳菇灵", false, ["蘑菇", "森林"]),
            ("acornBandit", "橡果盗贼鼠", false, ["老鼠", "盗贼", "匕首"]),
            ("bubbleCrab", "溪畔泡泡蟹", false, ["螃蟹", "泡泡", "溪流"]),
            ("wolf", "森林狼", false, ["野兽", "犬系", "四足"]),
            ("goblinArcher", "哥布林弓手", false, ["哥布林", "弓箭"]),
            ("stingWasp", "毒刺大黄蜂", false, ["昆虫", "飞行", "毒刺"]),
            ("brambleSprite", "荆棘藤蔓妖", false, ["植物", "藤蔓", "玫瑰"]),
            ("goblinShaman", "哥布林萨满", false, ["哥布林", "法杖", "施法"]),
            ("emberLizard", "灰烬火蜥蜴", false, ["蜥蜴", "火焰", "四足"]),
            ("shadowOwl", "影翼夜枭", false, ["猫头鹰", "飞行", "夜行"]),
            ("stoneGuardian", "石像守卫", false, ["石像", "重甲"]),
            ("runeKnight", "符文铠甲兵", false, ["骑士", "巨盾", "符文"]),
            ("crystalGolem", "晶核魔像", true, ["魔像", "紫晶", "玄武岩"]),
            ("frostAlphaWolf", "暗霜狼王", true, ["狼王", "冰霜", "四足"]),
            ("mushroomKing", "巨冠菇王", true, ["蘑菇", "国王", "披风"]),
            ("caveTroll", "洞穴巨魔", true, ["巨魔", "獠牙", "木棒"]),
            ("goblinWarlord", "哥布林战酋", true, ["哥布林", "巨斧", "炸弹"]),
            ("thornTreant", "千年古树精", true, ["树精", "森林", "藤根"]),
            ("ruinDragon", "遗迹魔龙", true, ["巨龙", "翼膜", "火焰"]),
            ("frostPhoenix", "冰晶霜凰", true, ["凤凰", "冰晶", "神鸟"]),
            ("eclipseBehemoth", "蚀星古巨像", true, ["巨像", "星穹", "终局"])
        ]
        for c in creatures {
            list.append(meshAsset(
                id: "creature.\(c.species)",
                category: .monsters,
                name: c.name,
                subtitle: c.species,
                badge: c.isBoss ? "Boss" : "小怪",
                tags: c.extraTags + [c.isBoss ? "boss" : "mob", "monster"]
            ) { _, _ in
                let p = VoxelSculptedLibrary.creatureProfile(for: c.species, isBoss: c.isBoss)
                let mesh = VoxelSculptedLibrary.buildSculptedCreature(species: c.species, isBoss: c.isBoss)
                let mood: VoxelArtLightingMood =
                    c.species == "frostPhoenix" || c.species == "frostAlphaWolf" ? .frost :
                    c.species == "ruinDragon" || c.species == "emberLizard" ? .ember :
                    c.species == "eclipseBehemoth" ? .astral :
                    c.species == "shadowOwl" ? .moonlit : .sunlit
                return VoxelArtMeshSpec(
                    mesh: mesh,
                    animMode: p.animMode,
                    animSpeed: p.animSpeed,
                    animMoveOrWing: p.animMoveOrWing,
                    frontIsPosY: p.frontIsPosY,
                    emissiveBoost: c.isBoss ? 0.34 : 0.24,
                    defaultMood: mood,
                    auraSpecies: c.species,
                    auraIsBoss: c.isBoss
                )
            })
        }

        // 2. Hero Archetypes (4 live customizable archetypes)
        let heroArchetypes: [(VoxelHeroArchetype, String, String, Float, [String])] = [
            (.knight, "骑士", "knight", 11.0, ["近战", "重劈", "盾牌"]),
            (.paladin, "圣骑士", "paladin", 9.8, ["近战", "圣盾", "守卫"]),
            (.mage, "法师", "mage", 8.5, ["远程", "法杖", "施法"]),
            (.ranger, "游侠", "ranger", 12.5, ["远程", "弓箭", "敏捷"])
        ]
        for (arch, title, slug, spd, tags) in heroArchetypes {
            list.append(meshAsset(
                id: "hero.\(slug)",
                category: .heroes,
                name: title,
                subtitle: "hero.\(slug)",
                badge: "英雄",
                tags: tags + ["hero", "class"]
            ) { star, palette in
                let style = VoxelHeroStyle.fromGeneric(archetype: arch, sideIndex: palette, star: star, weaponID: (star <= 1 ? nil : (arch == .knight ? (star >= 4 ? "dragonFangSword" : "flameAxe") : (arch == .paladin ? (star >= 4 ? "aegisLance" : "oakHammer") : (arch == .mage ? (star >= 4 ? "astralCodex" : "emberStaff") : (star >= 4 ? "astralGreatbow" : "wildwoodSpear"))))), armorID: (star <= 1 ? nil : (arch == .knight ? "dragonArmor" : (arch == .paladin ? (star >= 4 ? "aegisArmor" : "mithrilPlate") : (arch == .mage ? (star >= 4 ? "astralArmor" : "emberArmor") : (star >= 4 ? "galeArmor" : "wildwoodArmor"))))), accessoryID: (star <= 1 ? nil : (arch == .knight ? (star >= 4 ? "crownOfValor" : "actionRing") : (arch == .paladin ? (star >= 4 ? "crownOfValor" : "rubyHeartPendant") : (arch == .mage ? (star >= 4 ? "astralCharm" : "emberCharm") : (star >= 4 ? "galeCharm" : "swiftBootsCharm"))))), weaponForge: star >= 4 ? 3 : (star >= 3 ? 2 : 0))
                return VoxelArtMeshSpec(
                    mesh: VoxelSculptedLibrary.buildSculptedHero(style: style),
                    animMode: 2,
                    animSpeed: spd,
                    animMoveOrWing: 0,
                    frontIsPosY: false,
                    emissiveBoost: 0.26,
                    heroAuraArchetype: arch,
                    heroAuraStar: star,
                    heroAuraStyle: style
                )
            })
        }

        // 3. Stages & Battlefields (7 Auto-Chess + 6 Mini-Games + 10 Trial Tower Biomes = 23)
        let acStages: [(VoxelCombatEnvironment, String, MeadowMapTheme, AutoChessBattleKind, Int, String)] = [
            (.meadowRiverside, "林间溪畔与木桥", .meadow, .standardWave, 1, "ruinDragon"),
            (.meadowAutumnOutpost, "秋枫古道哨站", .meadow, .standardWave, 2, "goblinWarlord"),
            (.meadowBlossomShrine, "樱花方形庭院", .meadow, .standardWave, 3, "mushroomKing"),
            (.meadowHighlandTower, "高地双塔要塞前庭", .meadow, .standardWave, 4, "caveTroll"),
            (.meadowObsidianSanctum, "黑曜裂谷神殿长阶", .meadow, .finalBoss, 5, "eclipseBehemoth"),
            (.skyCelestialDais, "浮空群岛白玉长廊", .skyIsland, .standardWave, 3, "frostPhoenix"),
            (.skyBastionSanctum, "白玉方庭苍穹堡垒", .skyIsland, .finalBoss, 5, "eclipseBehemoth")
        ]
        for (env, title, theme, kind, stg, bossSpecies) in acStages {
            list.append(stageAsset(
                id: "stage.ac.\(env.rawValue)",
                name: title,
                subtitle: env.rawValue,
                badge: "自走棋",
                tags: ["战场", "舞台", theme == .skyIsland ? "空岛" : "林地"],
                source: .autoChess(env, theme, kind, stg, bossSpecies)
            ))
        }

        let mgStages: [(MiniGameVoxelPreset, String, String)] = [
            (.bossSanctum, "Boss 破盾圣殿", "bossSanctum"),
            (.campDefense, "营地保卫横路", "campDefense"),
            (.festivalRace(finishX: 6), "嘉年华直道赛道", "festivalRace"),
            (.memoryGarden, "记忆庭院方台", "memoryGarden"),
            (.arenaTournament, "晴空 PvP 竞技圆台", "arenaTournament"),
            (.brawlColosseum, "怪物大乱斗浮岛", "brawlColosseum")
        ]
        for (preset, title, sub) in mgStages {
            list.append(stageAsset(
                id: "stage.mg.\(sub)",
                name: title,
                subtitle: sub,
                badge: "小游戏",
                tags: ["小游戏", "舞台"],
                source: .miniGame(preset)
            ))
        }

        for entry in allTrialTowerBiomes {
            list.append(stageAsset(
                id: "stage.tower.\(entry.biome.rawValue)",
                name: entry.name,
                subtitle: entry.biome.rawValue,
                badge: "试炼塔",
                tags: ["试炼塔", "无尽", "floor\(entry.floor)"],
                source: .miniGame(.trialTower(entry.biome))
            ))
        }

        // 4. Landmarks, Architecture, Bridges & Terrain Features
        let landmarks: [(String, String, String, String?, () -> VoxelMeshData)] = [
            ("lm.campTent", "林地营地帐篷", "buildLandmark(.camp)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "Camp", role: .camp, theme: .meadow) }),
            ("lm.watchtower", "守望箭塔", "buildLandmark(.combat)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "Tower", role: .combat, theme: .meadow) }),
            ("lm.bossSanctum", "黑曜Boss神殿", "buildLandmark(.finalBoss)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "Sanctum", role: .finalBoss, theme: .meadow) }),
            ("lm.bossAltar", "祭坛Boss圣殿", "buildLandmark(Altar)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "BossAltar", role: .finalBoss, theme: .meadow) }),
            ("lm.rewardCottage", "奖励小屋", "buildLandmark(.wonder)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "Cottage", role: .wonder, theme: .meadow) }),
            ("lm.merchantWagon", "行商马车", "buildLandmark(Wagon)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "MerchantWagon", role: .wonder, theme: .meadow) }),
            ("lm.shrine", "蓝顶神龛亭", "buildLandmark(Shrine)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "Shrine", role: .wonder, theme: .meadow) }),
            ("lm.waystone", "符文路标石", "buildLandmark(Waystone)", "林地", { VoxelSculptedLibrary.buildLandmark(asset: "Waystone", role: .wonder, theme: .meadow) }),
            ("lm.skyCampDock", "浮空营地泊台", "buildLandmark(sky/.camp)", "空岛", { VoxelSculptedLibrary.buildLandmark(asset: "Dock", role: .camp, theme: .skyIsland) }),
            ("lm.skyBastion", "苍穹堡垒", "buildLandmark(sky/.combat)", "空岛", { VoxelSculptedLibrary.buildLandmark(asset: "Bastion", role: .combat, theme: .skyIsland) }),
            ("lm.skyBossSanctum", "苍穹Boss神殿", "buildLandmark(sky/.finalBoss)", "空岛", { VoxelSculptedLibrary.buildLandmark(asset: "SkySanctum", role: .finalBoss, theme: .skyIsland) }),
            ("lm.skyGazebo", "白玉凉亭", "buildLandmark(sky/Gazebo)", "空岛", { VoxelSculptedLibrary.buildLandmark(asset: "Gazebo", role: .wonder, theme: .skyIsland) }),
            ("lm.skyWaystone", "空岛符文碑", "buildLandmark(sky/Waystone)", "空岛", { VoxelSculptedLibrary.buildLandmark(asset: "Waystone", role: .wonder, theme: .skyIsland) }),
            ("lm.skyRewardCache", "浮空宝藏台", "buildLandmark(sky/Cache)", "空岛", { VoxelSculptedLibrary.buildLandmark(asset: "Cache", role: .wonder, theme: .skyIsland) }),
            ("lm.woodBridge", "木质拱桥", "buildWoodArchBridge", "林地", { VoxelSculptedLibrary.buildWoodArchBridge() }),
            ("lm.skyBridge", "白玉天桥", "buildSkyMarbleBridge", "空岛", { VoxelSculptedLibrary.buildSkyMarbleBridge() }),
            ("lm.campPalisade", "营地木栅栏", "buildCampTimberPalisade", "建筑", { VoxelSculptedLibrary.buildCampTimberPalisade() }),
            ("lm.campPlinth", "营地石阶踏台", "buildCampSteppingPlinth", "建筑", { VoxelSculptedLibrary.buildCampSteppingPlinth() }),
            ("lm.raceFinishArch", "赛跑终点拱门", "buildRaceFinishArch", "小游戏", { VoxelSculptedLibrary.buildRaceFinishArch() }),
            ("lm.arenaDais", "大理石竞技圆台", "buildTournamentArenaDais", "小游戏", { VoxelSculptedLibrary.buildTournamentArenaDais() }),
            ("lm.brawlIsland", "大乱斗浮空岛台", "buildBrawlColosseumIsland", "小游戏", { VoxelSculptedLibrary.buildBrawlColosseumIsland() }),
            ("lm.mountainPeak", "远景山峰", "buildMountainPeak", "地形", { VoxelSculptedLibrary.buildMountainPeak() }),
            ("lm.waterfallGorge", "瀑布岩峡", "buildWaterfallGorge", "地形", { VoxelSculptedLibrary.buildWaterfallGorge() }),
            ("lm.cliffBluff", "林地岩壁高台", "buildVoxelCliffBluff(false)", "地形", { VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: false) }),
            ("lm.terraceStairs", "林地石阶梯", "buildStoneTerraceStairs(false)", "地形", { VoxelSculptedLibrary.buildStoneTerraceStairs(isSky: false) }),
            ("lm.skyCliffBluff", "空岛白岩浮台", "buildVoxelCliffBluff(true)", "空岛", { VoxelSculptedLibrary.buildVoxelCliffBluff(isSky: true) }),
            ("lm.floatingBase", "浮空岛底岩", "buildFloatingIslandBase", "空岛", { VoxelSculptedLibrary.buildFloatingIslandBase() }),
            ("lm.skyWaterfall", "浮空飞瀑", "buildSkyWaterfallRibbon", "空岛", { VoxelSculptedLibrary.buildSkyWaterfallRibbon() }),
            ("lm.skyCrystal", "苍穹晶簇", "buildSkyCrystalCluster", "空岛", { VoxelSculptedLibrary.buildSkyCrystalCluster() }),
            ("lm.obsidianSpire", "黑曜晶簇", "buildObsidianSpireCluster", "建筑", { VoxelSculptedLibrary.buildObsidianSpireCluster() }),
            ("lm.ruinedPillar", "残破石柱", "buildRuinedStonePillar", "建筑", { VoxelSculptedLibrary.buildRuinedStonePillar() }),
            ("lm.paverMeadow", "青苔石阶簇", "buildSteppingPaverCluster(0)", "地形", { VoxelSculptedLibrary.buildSteppingPaverCluster(style: 0) }),
            ("lm.paverObsidian", "黑曜石阶簇", "buildSteppingPaverCluster(2)", "建筑", { VoxelSculptedLibrary.buildSteppingPaverCluster(style: 2) }),
            ("lm.cloudCluster", "立体云团", "buildCloudCluster", "空岛", { VoxelSculptedLibrary.buildCloudCluster() }),
            ("lm.rockCluster", "岩石簇", "buildRockCluster", "地形", { VoxelSculptedLibrary.buildRockCluster() }),
            ("lm.lanternWarm", "暖光路灯柱", "buildLanternPost(false)", "建筑", { VoxelSculptedLibrary.buildLanternPost(cyan: false) }),
            ("lm.lanternCyan", "青晶路灯柱", "buildLanternPost(true)", "空岛", { VoxelSculptedLibrary.buildLanternPost(cyan: true) })
        ]
        for (id, name, sub, badge, fn) in landmarks {
            list.append(meshAsset(id: id, category: .landmarks, name: name, subtitle: sub, badge: badge, tags: [name, sub]) { _, _ in
                VoxelArtMeshSpec(
                    mesh: fn(),
                    emissiveBoost: 0.30,
                    plinthEnabledByDefault: !(id == "lm.floatingBase" || id == "lm.cloudCluster" || id == "lm.brawlIsland" || id == "lm.skyWaterfall")
                )
            })
        }

        // 5. Trees (11), Flora (9) & Ambient Wildlife (7)
        let treeNames: [(VoxelTreeKind, String)] = [
            (.ancientOak, "古橡巨树"),
            (.oak, "青翠橡树"),
            (.birch, "白桦树"),
            (.willow, "垂柳"),
            (.wisteria, "垂藤紫藤树"),
            (.autumnOak, "金秋橡树"),
            (.autumnMaple, "赤红枫树"),
            (.blossom, "樱花树"),
            (.alpinePine, "高山青松"),
            (.cypress, "柏树"),
            (.skyGold, "空岛金叶树"),
            (.skySakura, "空岛樱树")
        ]
        for (kind, title) in treeNames {
            list.append(meshAsset(id: "tree.\(kind)", category: .floraWildlife, name: title, subtitle: "VoxelTreeKind.\(kind)", badge: "树木", tags: ["tree", "植物", title]) { _, _ in
                VoxelArtMeshSpec(mesh: VoxelSculptedLibrary.buildTree(kind: kind), windScale: 1.0)
            })
        }

        let floraNames: [(VoxelFloraKind, String)] = [
            (.floweringShrub, "繁花灌木"),
            (.autumnShrub, "秋色灌木"),
            (.berryBush, "浆果丛"),
            (.fernCluster, "蕨类簇"),
            (.cattailReeds, "香蒲芦苇"),
            (.wildflowerBed, "野花花坛"),
            (.lupineSpires, "鲁冰花穗簇"),
            (.hedgerowMound, "繁花绿篱丛"),
            (.hangingVines, "悬崖垂藤花瀑"),
            (.mossyLogMushroom, "苔藓倒木菇"),
            (.lilyPadLotus, "荷叶莲花"),
            (.riverBoulders, "溪畔鹅卵石")
        ]
        for (kind, title) in floraNames {
            list.append(meshAsset(id: "flora.\(kind)", category: .floraWildlife, name: title, subtitle: "VoxelFloraKind.\(kind)", badge: "植被", tags: ["flora", "植物", title]) { _, _ in
                VoxelArtMeshSpec(mesh: VoxelSculptedLibrary.buildFlora(kind: kind), windScale: 1.0)
            })
        }

        let wildlife: [(String, String, String, Float, Float, Float, Bool, () -> VoxelMeshData)] = [
            ("wl.butterfly", "林间彩蝶", "buildAmbientButterfly", 1, 14.0, 2.0, false, { VoxelSculptedLibrary.buildAmbientButterfly(hex: 0xFFBC42) }),
            ("wl.meadowBird", "草甸飞鸟", "buildAmbientBird(false)", 1, 11.0, 1.5, false, { VoxelSculptedLibrary.buildAmbientBird(isSky: false) }),
            ("wl.skyBird", "苍穹灵鸟", "buildAmbientBird(true)", 1, 11.0, 1.5, false, { VoxelSculptedLibrary.buildAmbientBird(isSky: true) }),
            ("wl.bunny", "林间白兔", "buildAmbientBunny", 5, 5.2, 0.0, true, { VoxelSculptedLibrary.buildAmbientBunny() }),
            ("wl.sheep", "草甸绵羊", "buildAmbientSheep", 6, 3.6, 0.0, true, { VoxelSculptedLibrary.buildAmbientSheep() }),
            ("wl.duck", "溪畔小鸭", "buildAmbientDuck", 8, 4.0, 0.0, true, { VoxelSculptedLibrary.buildAmbientDuck() }),
            ("wl.firefly", "荧光萤火虫", "buildAmbientFirefly", 1, 18.0, 1.2, false, { VoxelSculptedLibrary.buildAmbientFirefly(hex: 0xFFE97D) })
        ]
        for (id, name, sub, mode, spd, wing, frontPosY, fn) in wildlife {
            let isFlying = id == "wl.butterfly" || id == "wl.meadowBird" || id == "wl.skyBird" || id == "wl.firefly"
            list.append(meshAsset(id: id, category: .floraWildlife, name: name, subtitle: sub, badge: "生态", tags: ["wildlife", "动物", name]) { _, _ in
                VoxelArtMeshSpec(
                    mesh: fn(),
                    animMode: mode,
                    animSpeed: spd,
                    animMoveOrWing: wing,
                    frontIsPosY: frontPosY,
                    emissiveBoost: id == "wl.firefly" ? 0.90 : 0.20,
                    defaultMood: id == "wl.firefly" ? .moonlit : .sunlit,
                    plinthEnabledByDefault: !isFlying
                )
            })
        }

        // 6. Combat Props, Crates, Gadgets & Brawl Items
        let props: [(String, String, String, String?, () -> VoxelMeshData)] = [
            ("prop.parapetMeadow", "林地石垛城墙", "buildCombatParapetWall", "掩体", { VoxelSculptedLibrary.buildCombatParapetWall(isSky: false, finalBoss: false) }),
            ("prop.parapetObsidian", "黑曜Boss城垛", "buildCombatParapetWall(final)", "掩体", { VoxelSculptedLibrary.buildCombatParapetWall(isSky: false, finalBoss: true) }),
            ("prop.parapetSky", "白玉空岛护栏", "buildCombatParapetWall(sky)", "空岛", { VoxelSculptedLibrary.buildCombatParapetWall(isSky: true, finalBoss: false) }),
            ("prop.archMeadow", "遗迹断拱门", "buildCombatRuinedArch", "掩体", { VoxelSculptedLibrary.buildCombatRuinedArch(isSky: false, finalBoss: false) }),
            ("prop.archObsidian", "黑曜神殿残拱", "buildCombatRuinedArch(final)", "掩体", { VoxelSculptedLibrary.buildCombatRuinedArch(isSky: false, finalBoss: true) }),
            ("prop.archSky", "白玉圣殿拱门", "buildCombatRuinedArch(sky)", "空岛", { VoxelSculptedLibrary.buildCombatRuinedArch(isSky: true, finalBoss: false) }),
            ("prop.bannerRed", "红队战旗", "buildCombatBattleBanner(red)", "旗帜", { VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0xD44237, isSky: false) }),
            ("prop.bannerBlue", "蓝队战旗", "buildCombatBattleBanner(blue)", "旗帜", { VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0x3271C9, isSky: false) }),
            ("prop.bannerSky", "苍穹礼旗", "buildCombatBattleBanner(sky)", "空岛", { VoxelSculptedLibrary.buildCombatBattleBanner(hex: 0x4FC3FF, isSky: true) }),
            ("prop.weaponRack", "木质武器架", "buildCombatWeaponRack", "营地", { VoxelSculptedLibrary.buildCombatWeaponRack() }),
            ("prop.campfire", "营地篝火", "buildCombatCampfire", "营地", { VoxelSculptedLibrary.buildCombatCampfire() }),
            ("prop.brazier", "战斗铁火盆", "buildCombatBrazier", "营地", { VoxelSculptedLibrary.buildCombatBrazier() }),
            ("prop.dividerPillar", "分隔石柱", "buildCombatDividerPillar", "掩体", { VoxelSculptedLibrary.buildCombatDividerPillar(isSky: false) }),
            ("prop.dividerWall", "分隔矮墙", "buildCombatDividerWallSegment", "掩体", { VoxelSculptedLibrary.buildCombatDividerWallSegment(isSky: false) }),
            ("prop.crate", "补给木箱", "buildCombatCrate", "宝箱", { VoxelSculptedLibrary.buildCombatCrate() }),
            ("prop.crateOpen", "开启木宝箱", "buildCombatCrateOpen", "宝箱", { VoxelSculptedLibrary.buildCombatCrateOpen() }),
            ("prop.crater", "撞击弹坑", "buildCombatImpactCrater", "特效", { VoxelSculptedLibrary.buildCombatImpactCrater() }),
            ("prop.gadgetBomb", "道具·炸弹", "buildCombatGadgetBomb", "道具", { VoxelSculptedLibrary.buildCombatGadgetBomb() }),
            ("prop.gadgetFrost", "道具·冰霜晶", "buildCombatGadgetFrostCrystal", "道具", { VoxelSculptedLibrary.buildCombatGadgetFrostCrystal() }),
            ("prop.gadgetPotion", "道具·巨人药水", "buildCombatGadgetGiantPotion", "道具", { VoxelSculptedLibrary.buildCombatGadgetGiantPotion() }),
            ("prop.gadgetDrum", "道具·顺风战鼓", "buildCombatGadgetTailwindDrum", "道具", { VoxelSculptedLibrary.buildCombatGadgetTailwindDrum() }),
            ("prop.gadgetCandy", "道具·幸运糖果", "buildCombatGadgetCandy", "道具", { VoxelSculptedLibrary.buildCombatGadgetCandy() }),
            ("prop.brawlPower", "大乱斗·强力剑", "buildBrawlPowerItem(power)", "小游戏", { VoxelSculptedLibrary.buildBrawlPowerItem(kind: "power") }),
            ("prop.brawlShield", "大乱斗·护盾", "buildBrawlPowerItem(shield)", "小游戏", { VoxelSculptedLibrary.buildBrawlPowerItem(kind: "shield") }),
            ("prop.brawlHeal", "大乱斗·治疗十字", "buildBrawlPowerItem(heal)", "小游戏", { VoxelSculptedLibrary.buildBrawlPowerItem(kind: "heal") }),
            ("prop.brawlGiant", "大乱斗·巨大王冠", "buildBrawlPowerItem(giant)", "小游戏", { VoxelSculptedLibrary.buildBrawlPowerItem(kind: "giant") }),
            ("prop.brawlHaste", "大乱斗·疾风羽", "buildBrawlPowerItem(haste)", "小游戏", { VoxelSculptedLibrary.buildBrawlPowerItem(kind: "haste") }),
            ("prop.brawlMeteor", "大乱斗·炽焰陨石", "buildBrawlFlamingMeteor", "小游戏", { VoxelSculptedLibrary.buildBrawlFlamingMeteor() })
        ]
        for (id, name, sub, badge, fn) in props {
            list.append(meshAsset(id: id, category: .props, name: name, subtitle: sub, badge: badge, tags: [name, sub]) { _, _ in
                VoxelArtMeshSpec(
                    mesh: fn(),
                    emissiveBoost: id == "prop.brawlMeteor" || id == "prop.campfire" || id == "prop.brazier" ? 0.55 : 0.25,
                    defaultMood: id == "prop.brawlMeteor" || id == "prop.parapetObsidian" || id == "prop.archObsidian" ? .ember : .sunlit
                )
            })
        }

        // 7. 3D Equipment Icons (22), UI Emblems (5) & 3D VFX Meshes (17)
        let iconShapes: [(VoxelSculptedLibrary.VoxelItemIconShape, String, UInt32, UInt32, UInt32, Int, VoxelGearTheme)] = [
            (.sword, "装备·单手剑", 0xBCC7D4, 0xCFA856, 0x7CE6FF, 2, .neutral),
            (.greatsword, "装备·龙牙巨剑", 0xC9453B, 0xEBC254, 0xFF9C4B, 4, .dragon),
            (.dagger, "装备·暗影双匕", 0x7F54CC, 0xEBC968, 0xDFB8FF, 4, .astral),
            (.axe, "装备·炎铁战斧", 0xD46238, 0xE0AE46, 0xFFDC78, 3, .ember),
            (.hammer, "装备·橡木战锤", 0x7E964C, 0xA07040, 0xF5DA7A, 3, .oak),
            (.spear, "装备·苍穹圣枪", 0xE6C96E, 0xEFEAE0, 0xFFF3B8, 4, .aegis),
            (.bow, "装备·疾风长弓", 0x4FB6CF, 0xDCE5EE, 0x9CF7FF, 3, .gale),
            (.crossbow, "装备·迅雷手弩", 0x568EE0, 0xE5C163, 0xB8EFFF, 3, .starlight),
            (.staff, "装备·秘焰法杖", 0xD46238, 0xE0AE46, 0xFFDC78, 4, .ember),
            (.codex, "装备·星辰魔典", 0x7F54CC, 0xEBC968, 0xDFB8FF, 5, .astral),
            (.instrument, "装备·吟游竖琴", 0xE6C96E, 0xA07040, 0x9CF7FF, 3, .aegis),
            (.plateArmor, "装备·龙纹重甲", 0xC9453B, 0xEBC254, 0xFF9C4B, 4, .dragon),
            (.robeArmor, "装备·星辉法袍", 0x568EE0, 0xE5C163, 0xB8EFFF, 4, .starlight),
            (.cloak, "装备·疾风斗篷", 0x5AA36A, 0x9C6E42, 0x9EF5B4, 3, .wildwood),
            (.shield, "装备·苍穹圆盾", 0x6FAFD6, 0xDFEBF5, 0xB5F6FF, 3, .frost),
            (.ring, "饰品·魔力戒指", 0xE6C96E, 0xEFEAE0, 0xB8EFFF, 3, .starlight),
            (.amulet, "饰品·林野橡果坠", 0x5AA36A, 0x9C6E42, 0x9EF5B4, 3, .wildwood),
            (.crown, "饰品·勇者金冠", 0xE6C96E, 0xFFF2C2, 0xFF9C4B, 5, .aegis),
            (.hourglass, "饰品·永恒星漏", 0x7F54CC, 0xEBC968, 0xB8EFFF, 5, .astral),
            (.boots, "饰品·疾风战靴", 0x4FB6CF, 0xDCE5EE, 0x9CF7FF, 3, .gale),
            (.potion, "消耗·治疗药水", 0xDE5860, 0xDFBC7A, 0xFFAAB4, 2, .ember),
            (.revivalStone, "消耗·复活石", 0x6FAFD6, 0xEBC254, 0xFFF4C8, 4, .aegis)
        ]
        for (shape, name, p, a, g, rarity, theme) in iconShapes {
            list.append(meshAsset(id: "icon.\(shape.rawValue)", category: .iconsVfx, name: name, subtitle: "itemIcon.\(shape.rawValue)", badge: rarity >= 4 ? "传说" : "图标", tags: ["icon", "装备", name]) { _, _ in
                VoxelArtMeshSpec(
                    mesh: VoxelSculptedLibrary.buildItemIcon(shape: shape, primaryHex: p, accentHex: a, gemHex: g, rarityTier: rarity, setTheme: theme),
                    emissiveBoost: 0.36
                )
            })
        }

        let uiIcons: [(String, String, String, () -> VoxelMeshData)] = [
            ("ui.crown", "徽章·冠军皇冠", "buildIconCrown", { VoxelSculptedLibrary.buildIconCrown() }),
            ("ui.star", "徽章·星级金星", "buildIconStar", { VoxelSculptedLibrary.buildIconStar() }),
            ("ui.hammer", "徽章·锻造铁锤", "buildIconForgeHammer", { VoxelSculptedLibrary.buildIconForgeHammer() }),
            ("ui.battery", "徽章·充能电池", "buildIconBattery", { VoxelSculptedLibrary.buildIconBattery() }),
            ("ui.blessing", "徽章·祝福水晶", "buildIconBlessingCrystal", { VoxelSculptedLibrary.buildIconBlessingCrystal() })
        ]
        for (id, name, sub, fn) in uiIcons {
            list.append(meshAsset(id: id, category: .iconsVfx, name: name, subtitle: sub, badge: "图标", tags: ["ui", "徽章", name]) { _, _ in
                VoxelArtMeshSpec(mesh: fn(), emissiveBoost: 0.42)
            })
        }

        let vfxMeshes: [(String, String, String, String, Bool, () -> VoxelMeshData)] = [
            ("vfx.flameWisp", "特效·微体素火舌", "buildFXFlameWisp", "精雕FX", false, { VoxelSculptedLibrary.buildFXFlameWisp() }),
            ("vfx.frostPlume", "特效·极光冰翎", "buildFXFrostPlume", "精雕FX", false, { VoxelSculptedLibrary.buildFXFrostPlume() }),
            ("vfx.starCross", "特效·六芒星芒", "buildFXStarCross", "精雕FX", false, { VoxelSculptedLibrary.buildFXStarCross() }),
            ("vfx.runeRing", "特效·细线法阵环", "buildFXRuneRing", "精雕FX", false, { VoxelSculptedLibrary.buildFXRuneRing() }),
            ("vfx.petalLeaf", "特效·樱瓣落叶", "buildFXPetalLeaf", "精雕FX", false, { VoxelSculptedLibrary.buildFXPetalLeaf() }),
            ("vfx.prismShard", "特效·六棱晶柱", "buildFXPrismShard", "精雕FX", false, { VoxelSculptedLibrary.buildFXPrismShard() }),
            ("vfx.bolt", "特效·破空箭矢光束", "buildVoxelFXBolt", "特效", false, { VoxelSculptedLibrary.buildVoxelFXBolt() }),
            ("vfx.orb", "特效·奥术能量球", "buildVoxelFXOrb", "特效", false, { VoxelSculptedLibrary.buildVoxelFXOrb() }),
            ("vfx.spark", "特效·星芒碎晶", "buildVoxelFXSparkCube", "特效", false, { VoxelSculptedLibrary.buildVoxelFXSparkCube() }),
            ("vfx.shockRing", "特效·冲击波圆环", "buildVoxelFXShockRing", "特效", false, { VoxelSculptedLibrary.buildVoxelFXShockRing() }),
            ("vfx.pillar", "特效·天降光柱", "buildVoxelFXPillar", "特效", false, { VoxelSculptedLibrary.buildVoxelFXPillar() }),
            ("vfx.barrierRing", "特效·符文结界环", "buildVoxelFXBarrierRing", "特效", false, { VoxelSculptedLibrary.buildVoxelFXBarrierRing() }),
            ("vfx.slashArc", "特效·弯月斩击弧", "buildVoxelFXSlashArc", "特效", false, { VoxelSculptedLibrary.buildVoxelFXSlashArc() }),
            ("vfx.shieldWall", "特效·护盾光墙", "buildVoxelFXShieldWall", "特效", false, { VoxelSculptedLibrary.buildVoxelFXShieldWall() }),
            ("vfx.vineErupt", "特效·藤蔓喷涌", "buildVoxelFXVineErupt", "特效", false, { VoxelSculptedLibrary.buildVoxelFXVineErupt() }),
            ("vfx.selectionHalo", "特效·脚下选中光环", "buildSelectionHalo", "特效", false, { VoxelSculptedLibrary.buildSelectionHalo() }),
            ("vfx.bossShield", "特效·Boss 球形护盾", "buildCombatShieldShell+Ring", "护盾", true, { VoxelSculptedLibrary.buildCombatShieldShell() })
        ]
        for (id, name, sub, badge, isShield, fn) in vfxMeshes {
            list.append(meshAsset(id: id, category: .iconsVfx, name: name, subtitle: sub, badge: badge, tags: ["vfx", "特效", name]) { _, _ in
                VoxelArtMeshSpec(
                    mesh: fn(),
                    emissiveBoost: id == "vfx.petalLeaf" ? 0.16 : 0.72,
                    showShieldOverlay: isShield,
                    translucentVFX: !isShield,
                    defaultMood: .moonlit,
                    plinthEnabledByDefault: false
                )
            })
        }

        return list
    }
}

// MARK: - Uniform Structs (Exact Match with VoxelShaders.metal)

private struct BenchFrameUniforms {
    var viewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var sunDirTime: SIMD4<Float>
    var cameraPos: SIMD4<Float>
    var skyTop: SIMD4<Float>
    var skyHorizon: SIMD4<Float>
    var options: SIMD4<Float>
}

private struct BenchDrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>
    var animParams: SIMD4<Float> = .zero
}

private struct BenchGPUMesh {
    let opaqueBuffer: MTLBuffer?
    let opaqueCount: Int
    let translucentBuffer: MTLBuffer?
    let translucentCount: Int
}

// MARK: - Dedicated 60fps Metal Turntable & Offscreen Snapshot Renderer

final class VoxelArtTurntableRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let shadowSize = 1024

    private let queue: MTLCommandQueue
    private let postProcess: MeadowPostProcess
    private let hybridGI: VoxelHybridGIPass
    private let pathTracer: VoxelBenchPathTracer
    private let skyPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let opaquePipeline: MTLRenderPipelineState
    private let translucentPipeline: MTLRenderPipelineState
    private let depthStateWrite: MTLDepthStencilState
    private let depthStateReadOnly: MTLDepthStencilState
    private let depthStateNone: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private var mainDepthTexture: MTLTexture?

    private let plinthGPU: BenchGPUMesh
    private let shieldShellGPU: BenchGPUMesh
    private let shieldRingGPU: BenchGPUMesh
    private let fxFlameWispGPU: BenchGPUMesh
    private let fxFrostPlumeGPU: BenchGPUMesh
    private let fxStarCrossGPU: BenchGPUMesh
    private let fxRuneRingGPU: BenchGPUMesh
    private let fxPetalLeafGPU: BenchGPUMesh
    private let fxPrismShardGPU: BenchGPUMesh
    private var currentGPU: BenchGPUMesh?
    private var currentSpec: VoxelArtMeshSpec?
    private var currentCenter = SIMD3<Float>(0, 0, 8)
    private var currentRadius: Float = 12
    private var currentBaseZShift: Float = 0
    private var currentAssetKey: String = ""

    // Interactive state (dirty tracking enables 0% GPU idle when static!)
    var staticDirty: Bool = true
    var yaw: Float = -0.48 { didSet { if yaw != oldValue { staticDirty = true } } }
    var pitch: Float = 0.34 { didSet { if pitch != oldValue { staticDirty = true } } }
    var zoom: Float = 1.0 { didSet { if zoom != oldValue { staticDirty = true } } }
    var autoSpin: Bool = true { didSet { if autoSpin != oldValue { staticDirty = true } } }
    var isDragging: Bool = false { didSet { if isDragging != oldValue { staticDirty = true } } }
    var showPlinth: Bool = true { didSet { if showPlinth != oldValue { staticDirty = true } } }
    var showBossShield: Bool = false { didSet { if showBossShield != oldValue { staticDirty = true } } }
    var shadowsEnabled: Bool = true { didSet { if shadowsEnabled != oldValue { staticDirty = true } } }
    var aoEnabled: Bool = true { didSet { if aoEnabled != oldValue { staticDirty = true } } }
    var bevelEnabled: Bool = true { didSet { if bevelEnabled != oldValue { staticDirty = true } } }
    var postProcessEnabled: Bool = true {
        didSet {
            postProcess.isEnabled = postProcessEnabled
            if postProcessEnabled != oldValue { staticDirty = true }
        }
    }
    var pathTraceEnabled: Bool = false {
        didSet {
            if pathTraceEnabled != oldValue {
                pathTracer.resetAccumulation()
                staticDirty = true
            }
        }
    }
    var lightingMood: VoxelArtLightingMood = .sunlit {
        didSet {
            if lightingMood != oldValue {
                pathTracer.resetAccumulation()
                staticDirty = true
            }
        }
    }
    var actionPose: VoxelArtActionPose = .idle { didSet { if actionPose != oldValue { staticDirty = true } } }
    var playing: Bool = true { didSet { if playing != oldValue { staticDirty = true } } }
    var playbackSpeed: Float = 1.0 { didSet { if playbackSpeed != oldValue { staticDirty = true } } }

    var onMetrics: ((VoxelArtMeshMetrics, Double) -> Void)?

    private var elapsed: Float = 0
    private var lastFrameTime = CACurrentMediaTime()
    private var fpsAccumTime = CACurrentMediaTime()
    private var fpsFrames = 0
    private var lastFPS: Double = 60.0
    private let inFlight = DispatchSemaphore(value: 2)
    private let lock = NSLock()

    init(device: MTLDevice) throws {
        self.device = device
        guard let q = device.makeCommandQueue(), let lib = device.makeDefaultLibrary() else {
            throw ShadowLabError.setup("无法创建美术审核台 Metal 管线")
        }
        self.queue = q
        self.postProcess = try MeadowPostProcess(device: device, library: lib, enabled: true)
        self.hybridGI = try VoxelHybridGIPass(device: device, library: lib)
        self.pathTracer = try VoxelBenchPathTracer(device: device, library: lib)
        var s = MeadowPostProcess.Settings.hd2d
        self.postProcess.settings = MeadowPostProcess.Settings.voxelPainterly(
            haze: SIMD4(0.84, 0.90, 0.96, 0.14),
            shaftColor: SIMD3(1.0, 0.94, 0.80),
            shaftIntensity: 0.08,
            focus: 0.50,
            clearHalfBand: 0.30,
            bloomThreshold: 0.72,
            bloomSmall: 0.24,
            bloomLarge: 0.14
        )

        let sDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: shadowSize, height: shadowSize, mipmapped: false)
        sDesc.storageMode = .private
        sDesc.usage = [.renderTarget, .shaderRead]
        guard let sMap = device.makeTexture(descriptor: sDesc) else {
            throw ShadowLabError.setup("无法创建审核台阴影贴图")
        }
        self.shadowMap = sMap

        let skyDesc = MTLRenderPipelineDescriptor()
        skyDesc.vertexFunction = lib.makeFunction(name: "voxelSkyVertex")
        skyDesc.fragmentFunction = lib.makeFunction(name: "voxelSkyFragmentHDR")
        VoxelHybridGIPass.configureMRTPipeline(skyDesc)
        self.skyPipeline = try device.makeRenderPipelineState(descriptor: skyDesc)

        let shDesc = MTLRenderPipelineDescriptor()
        shDesc.vertexFunction = lib.makeFunction(name: "voxelShadowVertex")
        shDesc.fragmentFunction = nil
        shDesc.depthAttachmentPixelFormat = .depth32Float
        self.shadowPipeline = try device.makeRenderPipelineState(descriptor: shDesc)

        let opDesc = MTLRenderPipelineDescriptor()
        opDesc.vertexFunction = lib.makeFunction(name: "voxelMainVertex")
        opDesc.fragmentFunction = lib.makeFunction(name: "voxelMainFragmentHDR")
        VoxelHybridGIPass.configureMRTPipeline(opDesc)
        self.opaquePipeline = try device.makeRenderPipelineState(descriptor: opDesc)

        let trDesc = MTLRenderPipelineDescriptor()
        trDesc.vertexFunction = lib.makeFunction(name: "voxelMainVertex")
        trDesc.fragmentFunction = lib.makeFunction(name: "voxelTranslucentFragmentHDR")
        VoxelHybridGIPass.configureTranslucentHDRPipeline(trDesc)
        self.translucentPipeline = try device.makeRenderPipelineState(descriptor: trDesc)

        let dW = MTLDepthStencilDescriptor()
        dW.depthCompareFunction = .lessEqual
        dW.isDepthWriteEnabled = true
        self.depthStateWrite = device.makeDepthStencilState(descriptor: dW)!

        let dR = MTLDepthStencilDescriptor()
        dR.depthCompareFunction = .lessEqual
        dR.isDepthWriteEnabled = false
        self.depthStateReadOnly = device.makeDepthStencilState(descriptor: dR)!

        let dN = MTLDepthStencilDescriptor()
        dN.depthCompareFunction = .always
        dN.isDepthWriteEnabled = false
        self.depthStateNone = device.makeDepthStencilState(descriptor: dN)!

        self.plinthGPU = Self.makeGPUMesh(device: device, data: Self.buildStudioPlinthMesh())
        self.shieldShellGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildCombatShieldShell())
        self.shieldRingGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildCombatShieldRing())
        self.fxFlameWispGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildFXFlameWisp())
        self.fxFrostPlumeGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildFXFrostPlume())
        self.fxStarCrossGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildFXStarCross())
        self.fxRuneRingGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildFXRuneRing())
        self.fxPetalLeafGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildFXPetalLeaf())
        self.fxPrismShardGPU = Self.makeGPUMesh(device: device, data: VoxelSculptedLibrary.buildFXPrismShard())
        super.init()
    }

    private static func buildStudioPlinthMesh() -> VoxelMeshData {
        // Subtle circular stone-slate studio pedestal with front direction notch at -Y
        var g = VoxelGrid(sizeX: 32, sizeY: 32, sizeZ: 4)
        let topA = VoxelCell(hex: 0x3D4652)
        let topB = VoxelCell(hex: 0x47515E)
        let rim = VoxelCell(hex: 0x627082)
        let side = VoxelCell(hex: 0x293038)
        let notch = VoxelCell(hex: 0x5CE0FF, material: .emissive)
        let cx: Float = 15.5
        let cy: Float = 15.5
        for z in 0...3 {
            for y in 0...31 {
                for x in 0...31 {
                    let dx = Float(x) - cx
                    let dy = Float(y) - cy
                    let r = hypot(dx, dy)
                    let maxR: Float = z == 3 ? 14.5 : (z == 2 ? 15.2 : 15.8)
                    if r <= maxR {
                        if z == 3 {
                            if abs(dx) < 1.2 && dy < -12.0 && dy > -14.8 {
                                g.set(x, y, z, notch)
                            } else if r > 13.0 {
                                g.set(x, y, z, rim)
                            } else {
                                let checker = ((x / 2) + (y / 2)) % 2 == 0
                                g.set(x, y, z, checker ? topA : topB)
                            }
                        } else {
                            g.set(x, y, z, side)
                        }
                    }
                }
            }
        }
        return VoxelMesher.mesh(g, originOffset: SIMD3(-16.0, -16.0, -4.0), voxelScale: 1.0)
    }

    private static func makeGPUMesh(device: MTLDevice, data: VoxelMeshData) -> BenchGPUMesh {
        let opBuf: MTLBuffer? = data.opaqueVertices.isEmpty ? nil : data.opaqueVertices.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = data.translucentVertices.isEmpty ? nil : data.translucentVertices.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        return BenchGPUMesh(opaqueBuffer: opBuf, opaqueCount: data.opaqueVertices.count, translucentBuffer: trBuf, translucentCount: data.translucentVertices.count)
    }

    static func computeBounds(of mesh: VoxelMeshData) -> (center: SIMD3<Float>, size: SIMD3<Float>, minZ: Float, radius: Float) {
        var minP = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var maxP = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        var found = false
        for v in mesh.opaqueVertices {
            let p = SIMD3(v.position.x, v.position.y, v.position.z)
            minP = simd_min(minP, p)
            maxP = simd_max(maxP, p)
            found = true
        }
        if !found {
            for v in mesh.translucentVertices {
                let p = SIMD3(v.position.x, v.position.y, v.position.z)
                minP = simd_min(minP, p)
                maxP = simd_max(maxP, p)
                found = true
            }
        }
        guard found else {
            return (SIMD3(0, 0, 4), SIMD3(8, 8, 8), 0, 8)
        }
        let size = maxP - minP
        let center = (minP + maxP) * 0.5
        let radius = max(3.5, simd_length(size) * 0.5)
        return (center, size, minP.z, radius)
    }

    func setAsset(_ asset: VoxelArtAsset, heroStar: Int, heroPalette: Int, key: String, resetCamera: Bool = false) {
        guard let builder = asset.meshBuilder else { return }
        if key == currentAssetKey && !resetCamera { return }
        let spec = builder(heroStar, heroPalette)
        let gpu = Self.makeGPUMesh(device: device, data: spec.mesh)
        let bounds = Self.computeBounds(of: spec.mesh)
        let baseShift = -bounds.minZ
        let center = SIMD3<Float>(0, 0, (bounds.center.z + baseShift))

        lock.lock()
        currentGPU = gpu
        currentSpec = spec
        currentCenter = center
        currentRadius = bounds.radius
        currentBaseZShift = baseShift
        currentAssetKey = key
        staticDirty = true
        if resetCamera {
            yaw = VoxelArtCameraPreset.threeQuarter.yaw + spec.yawBias
            pitch = VoxelArtCameraPreset.threeQuarter.pitch + spec.pitchBias
            zoom = 1.0
        }
        lock.unlock()

        let metrics = VoxelArtMeshMetrics(
            opaqueVertices: spec.mesh.opaqueVertices.count,
            translucentVertices: spec.mesh.translucentVertices.count,
            triangleCount: (spec.mesh.opaqueVertices.count + spec.mesh.translucentVertices.count) / 3,
            boundsSize: bounds.size,
            animMode: spec.animMode,
            frontIsPosY: spec.frontIsPosY
        )
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onMetrics?(metrics, self.lastFPS)
        }
    }

    // MARK: - Math Helpers

    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let f = 1.0 / tan(fovY * 0.5)
        return simd_float4x4(columns: (
            SIMD4(f / max(aspect, 0.01), 0, 0, 0),
            SIMD4(0, f, 0, 0),
            SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, (near * far) / (near - far), 0)
        ))
    }

    private static func translation(_ p: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(1, 0, 0, 0),
            SIMD4(0, 1, 0, 0),
            SIMD4(0, 0, 1, 0),
            SIMD4(p.x, p.y, p.z, 1)
        ))
    }

    private static func scale(_ s: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(s.x, 0, 0, 0),
            SIMD4(0, s.y, 0, 0),
            SIMD4(0, 0, s.z, 0),
            SIMD4(0, 0, 0, 1)
        ))
    }

    private static func rotationZ(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (
            SIMD4(c, s, 0, 0),
            SIMD4(-s, c, 0, 0),
            SIMD4(0, 0, 1, 0),
            SIMD4(0, 0, 0, 1)
        ))
    }

    private static func rotationX(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (
            SIMD4(1, 0, 0, 0),
            SIMD4(0, c, s, 0),
            SIMD4(0, -s, c, 0),
            SIMD4(0, 0, 0, 1)
        ))
    }

    private static func rotationY(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (
            SIMD4(c, 0, -s, 0),
            SIMD4(0, 1, 0, 0),
            SIMD4(s, 0, c, 0),
            SIMD4(0, 0, 0, 1)
        ))
    }

    private func animParams(for spec: VoxelArtMeshSpec, pose: VoxelArtActionPose, time: Float) -> SIMD4<Float> {
        guard spec.animMode > 0.5 else { return .zero }
        let isArticulated = (spec.animMode == 2 || spec.animMode == 3 || spec.animMode == 4 || spec.animMode == 10 || spec.animMode == 11 || spec.animMode == 12 || spec.animMode == 13)
        var action: Float = 0
        var move: Float = spec.animMoveOrWing
        switch pose {
        case .idle:
            action = 0
            if isArticulated { move = 0.06 }
        case .move:
            action = 0
            if isArticulated { move = 1.0 }
        case .attack:
            action = (time * 1.15).truncatingRemainder(dividingBy: 1.0)
            if isArticulated { move = 0.35 }
        case .hurt:
            action = -abs(sin(time * 4.8))
        case .victory:
            action = spec.animMode == 2 ? 1.35 : (time * 1.1).truncatingRemainder(dividingBy: 0.9)
            if isArticulated { move = 0.2 }
        case .ko:
            action = 2.0
            if isArticulated { move = 0.0 }
        }
        return SIMD4<Float>(spec.animMode, spec.animSpeed, action, move)
    }

    private func ensureMainDepth(width: Int, height: Int) throws -> MTLTexture {
        if let existing = mainDepthTexture, existing.width == width, existing.height == height {
            return existing
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        desc.storageMode = .private
        desc.usage = [.renderTarget, .shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ShadowLabError.setup("无法创建审核台深度缓冲区")
        }
        mainDepthTexture = tex
        return tex
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(0.08, max(0.0, now - lastFrameTime)))
        lastFrameTime = now
        if pathTraceEnabled {
            if isDragging || autoSpin {
                if autoSpin && !isDragging { yaw += dt * 0.35 }
                pathTracer.resetAccumulation()
            } else if pathTracer.isConverged {
                // Zero-GPU idle once 64 spp converges!
                return
            }
        } else {
            if playing { elapsed += dt * playbackSpeed }
            if autoSpin && !isDragging { yaw += dt * 0.42 }
            if !playing && !autoSpin && !isDragging && !staticDirty {
                // Zero-GPU idle sleep when viewing a static paused model!
                return
            }
        }

        guard inFlight.wait(timeout: .now()) == .success else { return }
        guard let drawable = view.currentDrawable,
              let passDescriptor = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer() else {
            inFlight.signal()
            return
        }
        let w = Int(view.drawableSize.width)
        let h = Int(view.drawableSize.height)
        guard w > 0, h > 0 else {
            inFlight.signal()
            return
        }

        do {
            if pathTraceEnabled, let spec = currentSpec {
                let sig = "\(currentAssetKey):\(spec.mesh.opaqueVertices.count)"
                pathTracer.uploadMesh(spec.mesh, signature: sig, frontIsPosY: spec.frontIsPosY)
                try pathTracer.encode(
                    command: command,
                    outputTexture: drawable.texture,
                    yaw: yaw,
                    pitch: pitch,
                    zoom: zoom,
                    mood: lightingMood,
                    samplesThisFrame: isDragging ? 1 : 2,
                    skipIfConverged: true
                )
            } else {
                staticDirty = false
                try encodeFrame(command: command, finalPass: passDescriptor, width: w, height: h, time: elapsed)
            }
            let sem = inFlight
            command.addCompletedHandler { _ in sem.signal() }
            command.present(drawable)
            command.commit()

            fpsFrames += 1
            if now - fpsAccumTime >= 0.6 {
                lastFPS = Double(fpsFrames) / max(0.001, now - fpsAccumTime)
                fpsAccumTime = now
                fpsFrames = 0
                if let spec = currentSpec, let gpu = currentGPU {
                    let metrics = VoxelArtMeshMetrics(
                        opaqueVertices: gpu.opaqueCount,
                        translucentVertices: gpu.translucentCount,
                        triangleCount: (gpu.opaqueCount + gpu.translucentCount) / 3,
                        boundsSize: SIMD3(0, 0, 0),
                        animMode: spec.animMode,
                        frontIsPosY: spec.frontIsPosY
                    )
                    // Only push FPS without overwriting valid bounds computed on setAsset
                    _ = metrics
                }
            }
        } catch {
            inFlight.signal()
        }
    }

    private func encodeFrame(
        command: MTLCommandBuffer,
        finalPass: MTLRenderPassDescriptor,
        width: Int,
        height: Int,
        time: Float,
        forcePostProcess: Bool? = nil,
        overrideShield: Bool? = nil
    ) throws {
        lock.lock()
        let gpu = currentGPU
        let spec = currentSpec
        let center = currentCenter
        let radius = currentRadius
        let baseShift = currentBaseZShift
        lock.unlock()

        let aspect = Float(width) / max(1, Float(height))
        let fovY: Float = 30.0 * .pi / 180.0
        let fitDist = (radius / sin(fovY * 0.5)) * 1.48 * max(0.35, min(3.2, zoom))
        let effPitch = max(0.04, min(1.42, pitch))
        let horiz = cos(effPitch) * fitDist
        let eye = center + SIMD3<Float>(sin(yaw) * horiz, -cos(yaw) * horiz, sin(effPitch) * fitDist)
        let viewProj = Self.perspective(fovY: fovY, aspect: aspect, near: max(0.5, radius * 0.08), far: max(220, fitDist * 4.5))
            * ShadowLabMath.lookAt(eye: eye, target: center, up: SIMD3(0, 0, 1))

        let mood = lightingMood
        let sunDir = mood.sunDir
        let shExtent = max(14.0, radius * 1.85)
        let lightViewProj = ShadowLabMath.orthographic(halfWidth: shExtent, halfHeight: shExtent, near: 1.0, far: shExtent * 6.5)
            * ShadowLabMath.lookAt(eye: center + sunDir * (shExtent * 3.0), target: center, up: SIMD3(0, 0, 1))

        var frameU = BenchFrameUniforms(
            viewProj: viewProj,
            lightViewProj: lightViewProj,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(eye, 0.0),
            skyTop: SIMD4(mood.skyTop, max(120, fitDist * 2.4)),
            skyHorizon: SIMD4(mood.skyHorizon, mood.code),
            options: SIMD4(shadowsEnabled ? 2.0 : 0.0, 1.0 / Float(shadowSize), aoEnabled ? 0.68 : 0.0, bevelEnabled ? 0.72 : 0.0)
        )

        let frontYaw: Float = (spec?.frontIsPosY == true) ? Float.pi : 0.0
        let assetModel = Self.translation(SIMD3(0, 0, baseShift)) * Self.rotationZ(frontYaw)
        let assetAnim = spec.map { animParams(for: $0, pose: actionPose, time: time) } ?? .zero
        var assetDraw = BenchDrawUniforms(
            model: assetModel,
            normalMatrix: assetModel,
            tint: SIMD4(1, 1, 1, 1),
            params: SIMD4(spec?.emissiveBoost ?? 0.24, (spec?.translucentVFX == true) ? -2.0 : (spec?.windScale ?? 0), 0, 0.25),
            animParams: assetAnim
        )

        let plinthScale = max(0.32, radius * 0.088)
        let plinthModel = Self.scale(SIMD3(plinthScale, plinthScale, max(0.38, plinthScale * 0.65)))
        var plinthDraw = BenchDrawUniforms(
            model: plinthModel,
            normalMatrix: plinthModel,
            tint: SIMD4(1, 1, 1, 1),
            params: SIMD4(0.18, 0, 0, 0),
            animParams: .zero
        )

        let drawShield = overrideShield ?? (showBossShield || spec?.showShieldOverlay == true)
        let shieldScale = max(0.22, (radius / 20.5) * (spec?.showShieldOverlay == true ? 0.74 : 1.06))
        let shieldCenter = center + SIMD3<Float>(0, 0, 0.4)
        let sShellModel = Self.translation(shieldCenter) * Self.rotationZ(time * 0.35) * Self.scale(SIMD3(repeating: shieldScale))
        var sShellDraw = BenchDrawUniforms(
            model: sShellModel,
            normalMatrix: sShellModel,
            tint: SIMD4(0.32, 0.88, 1.0, 0.76),
            params: SIMD4(0.55, 0, 0, 0),
            animParams: .zero
        )
        let sRing1Model = Self.translation(shieldCenter) * Self.rotationZ(time * 0.82) * Self.rotationX(0.36) * Self.scale(SIMD3(repeating: shieldScale * 1.04))
        var sRing1Draw = BenchDrawUniforms(
            model: sRing1Model,
            normalMatrix: sRing1Model,
            tint: SIMD4(0.52, 0.94, 1.0, 0.92),
            params: SIMD4(0.85, -2.0, 0, 0),
            animParams: .zero
        )
        let sRing2Model = Self.translation(shieldCenter) * Self.rotationZ(-time * 0.62) * Self.rotationY(-0.42) * Self.scale(SIMD3(repeating: shieldScale * 1.06))
        var sRing2Draw = sRing1Draw
        sRing2Draw.model = sRing2Model
        sRing2Draw.normalMatrix = sRing2Model
        sRing2Draw.tint = SIMD4(1.0, 0.95, 0.72, 0.92)

        // 1. Shadow Pass
        if shadowsEnabled {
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
                shEnc.setVertexBytes(&frameU, length: MemoryLayout<BenchFrameUniforms>.stride, index: 1)
                if showPlinth, let pBuf = plinthGPU.opaqueBuffer, plinthGPU.opaqueCount > 0 {
                    shEnc.setVertexBuffer(pBuf, offset: 0, index: 0)
                    shEnc.setVertexBytes(&plinthDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: plinthGPU.opaqueCount)
                }
                if let opBuf = gpu?.opaqueBuffer, let opCnt = gpu?.opaqueCount, opCnt > 0 {
                    shEnc.setVertexBuffer(opBuf, offset: 0, index: 0)
                    shEnc.setVertexBytes(&assetDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: opCnt)
                }
                shEnc.endEncoding()
            }
        }

        // 2. Main Linear HDR MRT Pass -> Hybrid GI -> Translucent HDR -> Fast ACES + optional Tilt-Shift!
        let usePP = forcePostProcess ?? postProcessEnabled
        let depthTex = try ensureMainDepth(width: width, height: height)
        let mainPass = try hybridGI.opaqueRenderPassDescriptor(depthTexture: depthTex)
        let giMood = VoxelGIUniforms.moodSunAndExposure(mood.code)
        let giU = VoxelGIUniforms(
            viewProj: viewProj,
            invViewProj: simd_inverse(viewProj),
            lightViewProj: lightViewProj,
            cameraPos: SIMD4(eye, 0.0),
            sunDirTime: SIMD4(sunDir, time),
            sunColorStrength: SIMD4(giMood.sunLinear, giMood.godRay * 0.55),
            skyTop: SIMD4(VoxelGIUniforms.linearizeSRGB(mood.skyTop), max(120, fitDist * 2.4)),
            skyHorizon: SIMD4(VoxelGIUniforms.linearizeSRGB(mood.skyHorizon), mood.code),
            giParams: SIMD4(giMood.giBounce, 0.78, giMood.exposure, 0),
            texSize: SIMD4(Float(width), Float(height), Float(max(8, (width + 3) / 4)), Float(max(8, (height + 3) / 4)))
        )

        guard let enc = command.makeRenderCommandEncoder(descriptor: mainPass) else {
            throw ShadowLabError.setup("无法创建审核台主渲染通道")
        }

        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthStateNone)
        enc.setCullMode(.none)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<BenchFrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        enc.setRenderPipelineState(opaquePipeline)
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<BenchFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<BenchFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)

        if showPlinth, let pBuf = plinthGPU.opaqueBuffer, plinthGPU.opaqueCount > 0 {
            enc.setVertexBuffer(pBuf, offset: 0, index: 0)
            enc.setVertexBytes(&plinthDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&plinthDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: plinthGPU.opaqueCount)
        }
        if let opBuf = gpu?.opaqueBuffer, let opCnt = gpu?.opaqueCount, opCnt > 0 {
            enc.setVertexBuffer(opBuf, offset: 0, index: 0)
            enc.setVertexBytes(&assetDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&assetDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: opCnt)
        }
        var auraOpaqueDraws: [(BenchGPUMesh, BenchDrawUniforms)] = []
        var auraTransDraws: [(BenchGPUMesh, BenchDrawUniforms)] = []
        if let auraSpecies = spec?.auraSpecies {
            let auraParticles = VoxelCreatureAura.particles(for: auraSpecies, isBoss: spec?.auraIsBoss ?? false, time: time, phase: 0.25)
            let auraBase = Self.translation(SIMD3(0, 0, baseShift)) * Self.rotationZ(frontYaw)
            for p in auraParticles {
                let fxGPU: BenchGPUMesh
                switch p.shape {
                case .flameWisp: fxGPU = fxFlameWispGPU
                case .frostPlume: fxGPU = fxFrostPlumeGPU
                case .starCross: fxGPU = fxStarCrossGPU
                case .runeRing: fxGPU = fxRuneRingGPU
                case .petalLeaf: fxGPU = fxPetalLeafGPU
                case .prismShard: fxGPU = fxPrismShardGPU
                }
                let pm = auraBase
                    * Self.translation(p.localOffset)
                    * Self.rotationZ(p.rotEuler.z)
                    * Self.rotationY(p.rotEuler.y)
                    * Self.rotationX(p.rotEuler.x)
                    * Self.scale(p.scale)
                let du = BenchDrawUniforms(model: pm, normalMatrix: pm, tint: p.tint, params: SIMD4(p.emissive, -2.0, 0, 0), animParams: .zero)
                if fxGPU.opaqueCount > 0 {
                    auraOpaqueDraws.append((fxGPU, du))
                }
                if p.translucent && fxGPU.translucentCount > 0 {
                    auraTransDraws.append((fxGPU, du))
                }
            }
        }
        if let heroArch = spec?.heroAuraArchetype {
            let heroParticles = spec?.heroAuraStyle.map {
                VoxelHeroWeaponAura.particles(style: $0, time: time, phase: 0.25, actionProgress: assetAnim.z)
            } ?? VoxelHeroWeaponAura.particles(archetype: heroArch, star: spec?.heroAuraStar ?? 1, time: time, phase: 0.25, actionProgress: assetAnim.z)
            let auraBase = Self.translation(SIMD3(0, 0, baseShift)) * Self.rotationZ(frontYaw)
            for p in heroParticles {
                let fxGPU: BenchGPUMesh
                switch p.shape {
                case .flameWisp: fxGPU = fxFlameWispGPU
                case .frostPlume: fxGPU = fxFrostPlumeGPU
                case .starCross: fxGPU = fxStarCrossGPU
                case .runeRing: fxGPU = fxRuneRingGPU
                case .petalLeaf: fxGPU = fxPetalLeafGPU
                case .prismShard: fxGPU = fxPrismShardGPU
                }
                let pm = auraBase
                    * Self.translation(p.localOffset)
                    * Self.rotationZ(p.rotEuler.z)
                    * Self.rotationY(p.rotEuler.y)
                    * Self.rotationX(p.rotEuler.x)
                    * Self.scale(p.scale)
                let du = BenchDrawUniforms(model: pm, normalMatrix: pm, tint: p.tint, params: SIMD4(p.emissive, -2.0, 0, 0), animParams: .zero)
                if fxGPU.opaqueCount > 0 {
                    auraOpaqueDraws.append((fxGPU, du))
                }
                if p.translucent && fxGPU.translucentCount > 0 {
                    auraTransDraws.append((fxGPU, du))
                }
            }
        }
        for (fxGPU, var du) in auraOpaqueDraws {
            if let buf = fxGPU.opaqueBuffer, fxGPU.opaqueCount > 0 {
                enc.setVertexBuffer(buf, offset: 0, index: 0)
                enc.setVertexBytes(&du, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                enc.setFragmentBytes(&du, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: fxGPU.opaqueCount)
            } else if let buf = fxGPU.translucentBuffer, fxGPU.translucentCount > 0 {
                auraTransDraws.append((fxGPU, du))
            }
        }
        if drawShield, let roBuf = shieldRingGPU.opaqueBuffer, shieldRingGPU.opaqueCount > 0 {
            enc.setVertexBuffer(roBuf, offset: 0, index: 0)
            enc.setVertexBytes(&sRing1Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&sRing1Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: shieldRingGPU.opaqueCount)
            enc.setVertexBytes(&sRing2Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&sRing2Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: shieldRingGPU.opaqueCount)
        }
        enc.endEncoding()

        hybridGI.encodeGIPasses(command: command, depthTexture: depthTex, shadowMap: shadowMap, uniforms: giU)

        // Translucent HDR pass (slime jelly, bubbles, wings, VFX, ethereal Boss shield)
        let trPass = hybridGI.translucentRenderPassDescriptor(depthTexture: depthTex)
        if let trEnc = command.makeRenderCommandEncoder(descriptor: trPass) {
            trEnc.setRenderPipelineState(translucentPipeline)
            trEnc.setDepthStencilState(depthStateReadOnly)
            trEnc.setCullMode(.back)
            trEnc.setFrontFacing(.counterClockwise)
            trEnc.setVertexBytes(&frameU, length: MemoryLayout<BenchFrameUniforms>.stride, index: 1)
            trEnc.setFragmentBytes(&frameU, length: MemoryLayout<BenchFrameUniforms>.stride, index: 1)
            trEnc.setFragmentTexture(shadowMap, index: 0)

            if let trBuf = gpu?.translucentBuffer, let trCnt = gpu?.translucentCount, trCnt > 0 {
                if spec?.showShieldOverlay != true {
                    trEnc.setVertexBuffer(trBuf, offset: 0, index: 0)
                    trEnc.setVertexBytes(&assetDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.setFragmentBytes(&assetDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: trCnt)
                }
            }
            if drawShield {
                if let shBuf = shieldShellGPU.translucentBuffer, shieldShellGPU.translucentCount > 0 {
                    trEnc.setVertexBuffer(shBuf, offset: 0, index: 0)
                    trEnc.setVertexBytes(&sShellDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.setFragmentBytes(&sShellDraw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: shieldShellGPU.translucentCount)
                }
                if let rBuf = shieldRingGPU.translucentBuffer, shieldRingGPU.translucentCount > 0 {
                    trEnc.setVertexBuffer(rBuf, offset: 0, index: 0)
                    trEnc.setVertexBytes(&sRing1Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.setFragmentBytes(&sRing1Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: shieldRingGPU.translucentCount)
                    trEnc.setVertexBytes(&sRing2Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.setFragmentBytes(&sRing2Draw, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: shieldRingGPU.translucentCount)
                }
            }
            for (fxGPU, var du) in auraTransDraws {
                if let buf = fxGPU.translucentBuffer, fxGPU.translucentCount > 0 {
                    trEnc.setVertexBuffer(buf, offset: 0, index: 0)
                    trEnc.setVertexBytes(&du, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.setFragmentBytes(&du, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: fxGPU.translucentCount)
                } else if let buf = fxGPU.opaqueBuffer, fxGPU.opaqueCount > 0 {
                    trEnc.setVertexBuffer(buf, offset: 0, index: 0)
                    trEnc.setVertexBytes(&du, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.setFragmentBytes(&du, length: MemoryLayout<BenchDrawUniforms>.stride, index: 2)
                    trEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: fxGPU.opaqueCount)
                }
            }
            trEnc.endEncoding()
        }

        postProcess.settings.haze = mood.haze
        try hybridGI.encodeFastPostComposite(
            command: command,
            finalPass: finalPass,
            outputWidth: width,
            outputHeight: height,
            depthTexture: depthTex,
            uniforms: giU,
            postSettings: postProcess.settings,
            time: time,
            worldOrigin: SIMD2(640 + yaw * 120, 360),
            worldScale: zoom,
            applyPostProcess: usePP
        )
    }

    func renderOffscreenImage(
        asset: VoxelArtAsset,
        width: Int,
        height: Int,
        heroStar: Int = 2,
        heroPalette: Int = 0,
        yaw: Float = -0.48,
        pitch: Float = 0.34,
        zoom: Float = 1.0,
        mood: VoxelArtLightingMood? = nil,
        pose: VoxelArtActionPose = .idle,
        showPlinth: Bool? = nil,
        showShield: Bool = false,
        usePostProcess: Bool = true,
        time: Float = 0.42
    ) -> UIImage? {
        guard let builder = asset.meshBuilder else { return nil }
        let spec = builder(heroStar, heroPalette)
        let gpu = Self.makeGPUMesh(device: device, data: spec.mesh)
        let bounds = Self.computeBounds(of: spec.mesh)
        let baseShift = -bounds.minZ
        let center = SIMD3<Float>(0, 0, bounds.center.z + baseShift)

        lock.lock()
        let prevGPU = currentGPU; let prevSpec = currentSpec
        let prevCenter = currentCenter; let prevRadius = currentRadius; let prevBase = currentBaseZShift
        let prevYaw = self.yaw; let prevPitch = self.pitch; let prevZoom = self.zoom
        let prevMood = self.lightingMood; let prevPose = self.actionPose; let prevPlinth = self.showPlinth
        currentGPU = gpu; currentSpec = spec; currentCenter = center; currentRadius = bounds.radius; currentBaseZShift = baseShift
        self.yaw = yaw + spec.yawBias; self.pitch = pitch + spec.pitchBias; self.zoom = zoom
        self.lightingMood = mood ?? spec.defaultMood
        self.actionPose = pose
        self.showPlinth = showPlinth ?? spec.plinthEnabledByDefault
        lock.unlock()

        defer {
            lock.lock()
            currentGPU = prevGPU; currentSpec = prevSpec
            currentCenter = prevCenter; currentRadius = prevRadius; currentBaseZShift = prevBase
            self.yaw = prevYaw; self.pitch = prevPitch; self.zoom = prevZoom
            self.lightingMood = prevMood; self.actionPose = prevPose; self.showPlinth = prevPlinth
            lock.unlock()
        }

        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead, .shaderWrite]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc),
              let cmd = queue.makeCommandBuffer() else { return nil }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 1.0)

        do {
            try encodeFrame(command: cmd, finalPass: pass, width: width, height: height, time: time, forcePostProcess: usePostProcess, overrideShield: showShield || spec.showShieldOverlay)
        } catch {
            return nil
        }
        cmd.commit()
        cmd.waitUntilCompleted()
        guard cmd.error == nil else { return nil }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Demo Stage Snapshot Builders (For All 23 Stages)

enum VoxelArtStageDemoFactory {
    static func autoChessSnapshot(
        environment: VoxelCombatEnvironment,
        theme: MeadowMapTheme,
        kind: AutoChessBattleKind,
        stage: Int,
        bossSpecies: String,
        includeActors: Bool
    ) -> VoxelCombatSceneSnapshot {
        let heroes: [VoxelCombatHeroActor] = includeActors ? [
            VoxelCombatHeroActor(id: "h1", style: .fromGeneric(archetype: .paladin, sideIndex: 0, star: 3), screenPos: CGPoint(x: 360, y: 452), facing: 1, hopOffset: 0, scale: 0.28, flashWhite: 0, tint: SIMD4(1, 1, 1, 1), tiltAngle: 0, alive: true, moveIntensity: 0.2, actionProgress: 0.0, animPhase: 0.1, yawAngle: 1.48),
            VoxelCombatHeroActor(id: "h2", style: .fromGeneric(archetype: .knight, sideIndex: 1, star: 2), screenPos: CGPoint(x: 410, y: 516), facing: 1, hopOffset: 0, scale: 0.28, flashWhite: 0, tint: SIMD4(1, 1, 1, 1), tiltAngle: 0, alive: true, moveIntensity: 0.5, actionProgress: 0.35, animPhase: 0.7, yawAngle: 1.25),
            VoxelCombatHeroActor(id: "h3", style: .fromGeneric(archetype: .mage, sideIndex: 2, star: 3), screenPos: CGPoint(x: 262, y: 486), facing: 1, hopOffset: 0, scale: 0.27, flashWhite: 0, tint: SIMD4(1, 1, 1, 1), tiltAngle: 0, alive: true, moveIntensity: 0.1, actionProgress: 0.42, animPhase: 1.4, yawAngle: 1.54),
            VoxelCombatHeroActor(id: "h4", style: .fromGeneric(archetype: .ranger, sideIndex: 3, star: 2), screenPos: CGPoint(x: 298, y: 396), facing: 1, hopOffset: 0, scale: 0.27, flashWhite: 0, tint: SIMD4(1, 1, 1, 1), tiltAngle: 0, alive: true, moveIntensity: 0.15, actionProgress: 0.28, animPhase: 2.1, yawAngle: 1.68)
        ] : []

        let monsters: [VoxelCombatMonsterActor] = includeActors ? [
            VoxelCombatMonsterActor(id: "b1", species: bossSpecies, screenPos: CGPoint(x: 848, y: 462), facing: -1, hopOffset: 0, scale: 0.38, flashWhite: 0, tint: SIMD4(1, 1, 1, 1), dead: false, isBoss: true, shieldActive: kind == .finalBoss, shieldTint: SIMD4(0.32, 0.88, 1.0, 0.86), shieldFlash: 0, shieldScale: 0.50, moveIntensity: 0.2, actionProgress: 0.30, animPhase: 0.4, yawAngle: -1.55),
            VoxelCombatMonsterActor(id: "m1", species: "goblinArcher", screenPos: CGPoint(x: 742, y: 534), facing: -1, hopOffset: 0, scale: 0.26, flashWhite: 0, tint: SIMD4(1, 1, 1, 1), dead: false, isBoss: false, shieldActive: false, shieldTint: .zero, shieldFlash: 0, shieldScale: 0.3, moveIntensity: 0.3, actionProgress: 0, animPhase: 1.1, yawAngle: -1.65),
            VoxelCombatMonsterActor(id: "m2", species: "wolf", screenPos: CGPoint(x: 720, y: 390), facing: -1, hopOffset: 0, scale: 0.26, flashWhite: 0, tint: SIMD4(1, 1, 1, 1), dead: false, isBoss: false, shieldActive: false, shieldTint: .zero, shieldFlash: 0, shieldScale: 0.3, moveIntensity: 0.5, actionProgress: 0, animPhase: 2.0, yawAngle: -1.40)
        ] : []

        return VoxelCombatSceneSnapshot(
            theme: theme,
            environment: environment,
            variantSeed: stage,
            stage: stage,
            kind: kind,
            laneCount: 1,
            teamIndices: [0],
            heroes: heroes,
            monsters: monsters,
            crate: nil,
            showdownChestPos: nil
        )
    }

    static func miniGameSnapshot(preset: MiniGameVoxelPreset, includeActors: Bool) -> MiniGameVoxelSnapshot {
        let bossSpecies: String
        let mobSpecies: String
        switch preset {
        case .bossSanctum: bossSpecies = "eclipseBehemoth"; mobSpecies = "goblinShaman"
        case .campDefense: bossSpecies = "caveTroll"; mobSpecies = "wolf"
        case .festivalRace: bossSpecies = "hopShroom"; mobSpecies = "slime"
        case .memoryGarden: bossSpecies = "mushroomKing"; mobSpecies = "bubbleCrab"
        case .arenaTournament: bossSpecies = "runeKnight"; mobSpecies = "acornBandit"
        case .brawlColosseum: bossSpecies = "ruinDragon"; mobSpecies = "emberLizard"
        case .trialTower(let biome):
            switch biome {
            case .sunlitMeadow: bossSpecies = "mushroomKing"; mobSpecies = "hopShroom"
            case .woodlandTrail: bossSpecies = "thornTreant"; mobSpecies = "wolf"
            case .deepWoods: bossSpecies = "brambleSprite"; mobSpecies = "shadowOwl"
            case .sunlitArena: bossSpecies = "goblinWarlord"; mobSpecies = "goblinArcher"
            case .duskArena: bossSpecies = "caveTroll"; mobSpecies = "emberLizard"
            case .moonlitRuins: bossSpecies = "crystalGolem"; mobSpecies = "runeKnight"
            case .emeraldAbyss: bossSpecies = "thornTreant"; mobSpecies = "stingWasp"
            case .emberSanctum: bossSpecies = "ruinDragon"; mobSpecies = "emberLizard"
            case .frostSanctum: bossSpecies = "frostPhoenix"; mobSpecies = "frostAlphaWolf"
            case .astralSanctum: bossSpecies = "eclipseBehemoth"; mobSpecies = "stoneGuardian"
            }
        }

        let heroes: [MiniGameVoxelHero] = includeActors ? [
            MiniGameVoxelHero(id: "h1", style: .fromGeneric(archetype: .knight, sideIndex: 0, star: 3), screenPos: CGPoint(x: 370, y: 470), facing: 1, scale: 0.30, moveIntensity: 0.5, actionProgress: 0.30, animPhase: 0.2, yawAngle: 1.50),
            MiniGameVoxelHero(id: "h2", style: .fromGeneric(archetype: .mage, sideIndex: 1, star: 2), screenPos: CGPoint(x: 270, y: 430), facing: 1, scale: 0.28, moveIntensity: 0.2, actionProgress: 0.40, animPhase: 0.8, yawAngle: 1.48),
            MiniGameVoxelHero(id: "h3", style: .fromGeneric(archetype: .ranger, sideIndex: 2, star: 3), screenPos: CGPoint(x: 290, y: 530), facing: 1, scale: 0.28, moveIntensity: 0.3, actionProgress: 0.20, animPhase: 1.6, yawAngle: 1.60)
        ] : []

        let monsters: [MiniGameVoxelMonster] = includeActors ? [
            MiniGameVoxelMonster(id: "b1", species: bossSpecies, screenPos: CGPoint(x: 840, y: 468), facing: -1, scale: 0.38, isBoss: true, shieldActive: preset == .bossSanctum, shieldScale: 0.50, moveIntensity: 0.2, actionProgress: 0.25, animPhase: 0.5, yawAngle: -1.55),
            MiniGameVoxelMonster(id: "m1", species: mobSpecies, screenPos: CGPoint(x: 710, y: 532), facing: -1, scale: 0.26, isBoss: false, moveIntensity: 0.4, actionProgress: 0, animPhase: 1.1, yawAngle: -1.62)
        ] : []

        return MiniGameVoxelSnapshot(preset: preset, heroes: heroes, monsters: monsters, campActiveStep: 2)
    }
}

// MARK: - Asynchronous Thumbnail Cache (Single Serial Queue — Zero UI Jank)

@MainActor
final class VoxelArtThumbnailCache: ObservableObject {
    static let shared = VoxelArtThumbnailCache()

    private let memory = NSCache<NSString, UIImage>()
    private var inFlightKeys = Set<String>()
    private let queue = DispatchQueue(label: "com.classroom.voxel.artbench.thumbs", qos: .utility)
    private lazy var turntable: VoxelArtTurntableRenderer? = {
        guard let dev = MTLCreateSystemDefaultDevice() else { return nil }
        return try? VoxelArtTurntableRenderer(device: dev)
    }()

    @Published private(set) var revision: Int = 0

    private init() {
        memory.countLimit = 220
    }

    func cachedImage(for asset: VoxelArtAsset, heroStar: Int = 2, heroPalette: Int = 0) -> UIImage? {
        let key = cacheKey(for: asset, heroStar: heroStar, heroPalette: heroPalette)
        if let img = memory.object(forKey: key as NSString) {
            return img
        }
        requestRender(asset: asset, key: key, heroStar: heroStar, heroPalette: heroPalette)
        return nil
    }

    private func cacheKey(for asset: VoxelArtAsset, heroStar: Int, heroPalette: Int) -> String {
        if asset.category == .heroes {
            return "\(asset.id):s\(heroStar):p\(heroPalette)"
        }
        return asset.id
    }

    private func requestRender(asset: VoxelArtAsset, key: String, heroStar: Int, heroPalette: Int) {
        guard !inFlightKeys.contains(key) else { return }
        inFlightKeys.insert(key)

        if let stageSource = asset.stageSource {
            Task.detached(priority: .utility) {
                let img: UIImage?
                switch stageSource {
                case let .autoChess(env, theme, kind, stg, boss):
                    let snap = VoxelArtStageDemoFactory.autoChessSnapshot(environment: env, theme: theme, kind: kind, stage: stg, bossSpecies: boss, includeActors: true)
                    img = await MainActor.run {
                        AutoChessCombatStageController.renderOffscreenSnapshot(snapshot: snap, time: 1.4)
                    }
                case let .miniGame(preset):
                    let snap = VoxelArtStageDemoFactory.miniGameSnapshot(preset: preset, includeActors: true)
                    img = await MainActor.run {
                        MiniGameVoxelStageController.renderOffscreenSnapshot(snapshot: snap, time: 1.4)
                    }
                }
                await MainActor.run {
                    self.inFlightKeys.remove(key)
                    if let img {
                        self.memory.setObject(img, forKey: key as NSString)
                        self.revision += 1
                    }
                }
            }
            return
        }

        let renderer = turntable
        queue.async { [weak self] in
            let img = renderer?.renderOffscreenImage(
                asset: asset,
                width: 240,
                height: 240,
                heroStar: heroStar,
                heroPalette: heroPalette,
                zoom: 1.05,
                usePostProcess: false,
                time: 0.35
            )
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlightKeys.remove(key)
                if let img {
                    self.memory.setObject(img, forKey: key as NSString)
                    self.revision += 1
                }
            }
        }
    }
}

// MARK: - Live Interactive MTKView Wrapper

final class VoxelArtTurntableMTKHost: UIView {
    let mtkView: MTKView
    let renderer: VoxelArtTurntableRenderer

    var onUserInteract: (() -> Void)?

    private var dragStartYaw: Float = 0
    private var dragStartPitch: Float = 0
    private var pinchStartZoom: Float = 1.0

    init(frame: CGRect, device: MTLDevice, renderer: VoxelArtTurntableRenderer) {
        self.renderer = renderer
        self.mtkView = MTKView(frame: frame, device: device)
        super.init(frame: frame)
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.depthStencilPixelFormat = .invalid
        mtkView.contentScaleFactor = 1.0
        mtkView.preferredFramesPerSecond = 30
        mtkView.framebufferOnly = false
        mtkView.delegate = renderer
        mtkView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(mtkView)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(pan)
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        addGestureRecognizer(pinch)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: self)
        switch g.state {
        case .began:
            renderer.isDragging = true
            mtkView.preferredFramesPerSecond = 60
            dragStartYaw = renderer.yaw
            dragStartPitch = renderer.pitch
            onUserInteract?()
        case .changed:
            renderer.yaw = dragStartYaw - Float(t.x) * 0.011
            renderer.pitch = max(0.04, min(1.40, dragStartPitch + Float(t.y) * 0.008))
        case .ended, .cancelled, .failed:
            renderer.isDragging = false
            mtkView.preferredFramesPerSecond = 30
        default:
            break
        }
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began:
            pinchStartZoom = renderer.zoom
        case .changed:
            renderer.zoom = max(0.38, min(3.0, pinchStartZoom / Float(max(0.25, g.scale))))
        default:
            break
        }
    }
}

struct VoxelArtTurntableView: UIViewRepresentable {
    let asset: VoxelArtAsset
    let heroStar: Int
    let heroPalette: Int
    let lightingMood: VoxelArtLightingMood
    let actionPose: VoxelArtActionPose
    let playing: Bool
    let playbackSpeed: Float
    let autoSpin: Bool
    let showPlinth: Bool
    let showBossShield: Bool
    let shadowsEnabled: Bool
    let aoEnabled: Bool
    let bevelEnabled: Bool
    let postProcessEnabled: Bool
    let pathTraceEnabled: Bool
    let zoom: Float
    let cameraPresetSignal: Int
    let cameraPreset: VoxelArtCameraPreset
    let onMetrics: (VoxelArtMeshMetrics, Double) -> Void

    final class Coordinator {
        var renderer: VoxelArtTurntableRenderer?
        var lastPresetSignal: Int = -1
        var lastAssetID: String = ""
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let r = try? VoxelArtTurntableRenderer(device: dev) else {
            let fallback = UIView()
            fallback.backgroundColor = UIColor(white: 0.1, alpha: 1)
            return fallback
        }
        r.onMetrics = onMetrics
        context.coordinator.renderer = r
        return VoxelArtTurntableMTKHost(frame: CGRect(x: 0, y: 0, width: 800, height: 600), device: dev, renderer: r)
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let r = context.coordinator.renderer else { return }
        r.onMetrics = onMetrics
        let isNewAsset = context.coordinator.lastAssetID != asset.id
        context.coordinator.lastAssetID = asset.id
        let key = asset.category == .heroes ? "\(asset.id):s\(heroStar):p\(heroPalette)" : asset.id
        r.setAsset(asset, heroStar: heroStar, heroPalette: heroPalette, key: key, resetCamera: isNewAsset)
        r.lightingMood = lightingMood
        r.actionPose = actionPose
        r.playing = playing
        r.playbackSpeed = playbackSpeed
        r.autoSpin = autoSpin
        r.showPlinth = showPlinth
        r.showBossShield = showBossShield
        r.shadowsEnabled = shadowsEnabled
        r.aoEnabled = aoEnabled
        r.bevelEnabled = bevelEnabled
        r.postProcessEnabled = postProcessEnabled
        r.pathTraceEnabled = pathTraceEnabled
        if !r.isDragging {
            r.zoom = zoom
        }
        if context.coordinator.lastPresetSignal != cameraPresetSignal {
            context.coordinator.lastPresetSignal = cameraPresetSignal
            let yawBias = asset.meshBuilder?(heroStar, heroPalette).yawBias ?? 0
            let pitchBias = asset.meshBuilder?(heroStar, heroPalette).pitchBias ?? 0
            r.yaw = cameraPreset.yaw + yawBias
            r.pitch = cameraPreset.pitch + pitchBias
        }
    }
}

// MARK: - Live Stage Inspector Wrapper (Reuses Real Auto-Chess & Mini-Game Metal Engines)

struct VoxelArtLiveStageView: View {
    let source: VoxelArtStageSource
    let includeActors: Bool
    @State private var acController = AutoChessCombatStageController()
    @State private var mgController = MiniGameVoxelStageController()

    var body: some View {
        switch source {
        case let .autoChess(env, theme, kind, stg, boss):
            let snap = VoxelArtStageDemoFactory.autoChessSnapshot(
                environment: env, theme: theme, kind: kind, stage: stg, bossSpecies: boss, includeActors: includeActors
            )
            AutoChessMetalCombatHost(controller: acController, snapshot: snap)
        case let .miniGame(preset):
            let snap = VoxelArtStageDemoFactory.miniGameSnapshot(preset: preset, includeActors: includeActors)
            MiniGameMetalStageHost(controller: mgController, snapshot: snap)
        }
    }
}

// MARK: - Main Art Review Bench SwiftUI Workbench

struct VoxelArtReviewBenchView: View {
    enum Mode: String, CaseIterable {
        case inspector = "精检 3D"
        case gallery = "总览画廊"
    }

    var initialCategory: VoxelArtCategory = .monsters
    var initialAssetID: String? = nil
    var onClose: (() -> Void)? = nil
    var auditPreviewImage: UIImage? = nil
    var auditThumbnails: [String: UIImage] = [:]
    var auditMetrics: VoxelArtMeshMetrics? = nil

    @StateObject private var thumbCache = VoxelArtThumbnailCache.shared
    @State private var category: VoxelArtCategory
    @State private var mode: Mode = .inspector
    @State private var selectedID: String
    @State private var searchText: String = ""

    // Controls
    @State private var lightingMood: VoxelArtLightingMood = .sunlit
    @State private var actionPose: VoxelArtActionPose = .idle
    @State private var playing: Bool = true
    @State private var playbackSpeed: Float = 1.0
    @State private var autoSpin: Bool = true
    @State private var showPlinth: Bool = true
    @State private var showBossShield: Bool = false
    @State private var shadowsEnabled: Bool = true
    @State private var aoEnabled: Bool = true
    @State private var bevelEnabled: Bool = true
    @State private var postProcessEnabled: Bool = true
    @State private var pathTraceEnabled: Bool = false
    @State private var stageIncludeActors: Bool = true
    @State private var zoom: Float = 1.0
    @State private var cameraPreset: VoxelArtCameraPreset = .threeQuarter
    @State private var cameraPresetSignal: Int = 0
    @State private var heroStar: Int = 2
    @State private var heroPalette: Int = 0
    @State private var showVoxelLabSheet: Bool = false

    @State private var metrics: VoxelArtMeshMetrics? = nil
    @State private var liveFPS: Double = 60.0

    init(
        initialCategory: VoxelArtCategory = .monsters,
        initialAssetID: String? = nil,
        onClose: (() -> Void)? = nil,
        auditPreviewImage: UIImage? = nil,
        auditThumbnails: [String: UIImage] = [:],
        auditMetrics: VoxelArtMeshMetrics? = nil
    ) {
        self.initialCategory = initialCategory
        self.initialAssetID = initialAssetID
        self.onClose = onClose
        self.auditPreviewImage = auditPreviewImage
        self.auditThumbnails = auditThumbnails
        self.auditMetrics = auditMetrics
        _category = State(initialValue: initialCategory)
        let defaultID = initialAssetID
            ?? VoxelArtCatalog.assets(in: initialCategory).first?.id
            ?? VoxelArtCatalog.allAssets.first!.id
        _selectedID = State(initialValue: defaultID)
    }

    private var filteredAssets: [VoxelArtAsset] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            return VoxelArtCatalog.allAssets.filter { $0.matches(query: q) }
        }
        return VoxelArtCatalog.assets(in: category)
    }

    private var selectedAsset: VoxelArtAsset {
        if let found = VoxelArtCatalog.asset(id: selectedID) {
            return found
        }
        return filteredAssets.first ?? VoxelArtCatalog.allAssets[0]
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            categoryBar
            Divider().overlay(Color.white.opacity(0.08))
            if mode == .inspector {
                inspectorBody
            } else {
                galleryBody
            }
        }
        .background(Color(red: 0.08, green: 0.09, blue: 0.12))
        .foregroundStyle(.white)
        .sheet(isPresented: $showVoxelLabSheet) {
            VoxelLabView(initialPreset: .meadow, onClose: { showVoxelLabSheet = false })
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "cube.transparent.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color(red: 0.36, green: 0.88, blue: 0.98))
                Text("3D 体素美术审核台")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                Text("\(VoxelArtCatalog.allAssets.count) 项资产")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.10)))
                    .foregroundStyle(Color.white.opacity(0.82))
            }

            Spacer(minLength: 8)

            // Search
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                if auditPreviewImage != nil {
                    Text("搜索中文名 / ID / 标签")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.45))
                        .frame(width: 190, alignment: .leading)
                } else {
                    TextField("搜索中文名 / ID / 标签", text: $searchText)
                        .font(.subheadline)
                        .textFieldStyle(.plain)
                        .frame(width: 190)
                }
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))

            // Mode toggle
            HStack(spacing: 2) {
                ForEach(Mode.allCases, id: \.self) { m in
                    Button { mode = m } label: {
                        Label(m.rawValue, systemImage: m == .inspector ? "cube.fill" : "square.grid.3x3.fill")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(mode == m ? Color(red: 0.24, green: 0.62, blue: 0.90) : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08)))

            Button { showVoxelLabSheet = true } label: {
                Label(".vox 导入", systemImage: "square.and.arrow.down")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.cyan.opacity(0.18)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.cyan.opacity(0.45), lineWidth: 1))
            }
            .buttonStyle(.plain)

            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(red: 0.11, green: 0.13, blue: 0.17))
    }

    // MARK: - Category Pill Bar

    private var categoryBar: some View {
        let pills = HStack(spacing: 8) {
            ForEach(VoxelArtCategory.allCases) { cat in
                let active = searchText.isEmpty && category == cat
                Button {
                    searchText = ""
                    category = cat
                    if let first = VoxelArtCatalog.assets(in: cat).first {
                        selectAsset(first)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: cat.systemImage)
                            .font(.caption2.weight(.bold))
                        Text(cat.title)
                            .font(.caption.weight(.bold))
                        Text("\(VoxelArtCatalog.count(in: cat))")
                            .font(.caption2.weight(.heavy).monospacedDigit())
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(active ? Color.black.opacity(0.26) : Color.white.opacity(0.12)))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(active ? Color(red: 0.25, green: 0.72, blue: 0.68) : Color.white.opacity(0.07)))
                    .overlay(Capsule().stroke(active ? Color.white.opacity(0.32) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            if !searchText.isEmpty {
                Text("搜索结果：\(filteredAssets.count) 项")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.yellow)
                    .padding(.leading, 8)
            }
            if auditPreviewImage != nil {
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)

        return Group {
            if auditPreviewImage != nil {
                pills
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    pills
                }
            }
        }
        .background(Color(red: 0.095, green: 0.11, blue: 0.15))
    }

    // MARK: - Inspector Mode

    private var inspectorBody: some View {
        HStack(spacing: 0) {
            sidebarList
            Divider().overlay(Color.white.opacity(0.08))
            VStack(spacing: 0) {
                viewportArea
                Divider().overlay(Color.white.opacity(0.08))
                controlDeck
            }
        }
    }

    private var sidebarList: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(filteredAssets.count) 项")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Button { stepSelection(-1) } label: {
                    Image(systemName: "chevron.up").font(.caption.weight(.bold))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 6)
                Button { stepSelection(1) } label: {
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.04))

            if auditPreviewImage != nil {
                VStack(spacing: 4) {
                    ForEach(Array(filteredAssets.prefix(11))) { item in
                        sidebarRow(item)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        let _ = thumbCache.revision
                        ForEach(filteredAssets) { item in
                            sidebarRow(item)
                        }
                    }
                    .padding(8)
                }
            }
        }
        .frame(width: 268)
        .background(Color(red: 0.09, green: 0.105, blue: 0.14))
    }

    private func sidebarRow(_ item: VoxelArtAsset) -> some View {
        let isSelected = item.id == selectedAsset.id
        return Button { selectAsset(item) } label: {
            HStack(spacing: 9) {
                thumbnailBox(item, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(item.name)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                        if let badge = item.badge {
                            Text(badge)
                                .font(.system(size: 9, weight: .heavy))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(item.badgeColor))
                                .foregroundStyle(.white)
                        }
                    }
                    Text(item.subtitle)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Color(red: 0.22, green: 0.56, blue: 0.80).opacity(0.45) : Color.white.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isSelected ? Color(red: 0.44, green: 0.84, blue: 1.0).opacity(0.85) : Color.clear, lineWidth: 1.2)
            )
        }
        .buttonStyle(.plain)
    }

    private var viewportArea: some View {
        ZStack {
            if let auditPreviewImage {
                Color.clear
                    .overlay(
                        Image(uiImage: auditPreviewImage)
                            .resizable()
                            .scaledToFill()
                    )
                    .clipped()
            } else if let stageSource = selectedAsset.stageSource {
                VoxelArtLiveStageView(source: stageSource, includeActors: stageIncludeActors)
                    .id("\(selectedAsset.id):\(stageIncludeActors)")
            } else {
                VoxelArtTurntableView(
                    asset: selectedAsset,
                    heroStar: heroStar,
                    heroPalette: heroPalette,
                    lightingMood: lightingMood,
                    actionPose: actionPose,
                    playing: playing,
                    playbackSpeed: playbackSpeed,
                    autoSpin: autoSpin,
                    showPlinth: showPlinth,
                    showBossShield: showBossShield,
                    shadowsEnabled: shadowsEnabled,
                    aoEnabled: aoEnabled,
                    bevelEnabled: bevelEnabled,
                    postProcessEnabled: postProcessEnabled,
                    pathTraceEnabled: pathTraceEnabled,
                    zoom: zoom,
                    cameraPresetSignal: cameraPresetSignal,
                    cameraPreset: cameraPreset
                ) { m, fps in
                    self.metrics = m
                    self.liveFPS = fps
                }
            }

            // Top-left specs HUD
            VStack {
                HStack(alignment: .top) {
                    specsOverlay
                    Spacer()
                    if !selectedAsset.isStage {
                        cameraOverlay
                    } else {
                        stageToggleOverlay
                    }
                }
                .padding(12)
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.06, green: 0.07, blue: 0.10))
        .clipped()
    }

    private var specsOverlay: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(selectedAsset.name)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                if let badge = selectedAsset.badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .heavy))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(selectedAsset.badgeColor))
                }
            }
            Text(selectedAsset.subtitle)
                .font(.caption2.monospaced())
                .foregroundStyle(.white.opacity(0.75))
            if !selectedAsset.isStage, let m = metrics ?? auditMetrics {
                HStack(spacing: 10) {
                    Text("\(m.opaqueVertices + m.translucentVertices) 顶点 · \(m.triangleCount) 三角面")
                    if m.boundsSize.x > 0.01 {
                        Text(String(format: "%.0f×%.0f×%.0f", m.boundsSize.x, m.boundsSize.y, m.boundsSize.z))
                    }
                    if m.animMode > 0.5 {
                        Text("Mode \(Int(m.animMode))")
                    }
                    Text(m.frontIsPosY ? "+Y 正面" : "-Y 正面")
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Color(red: 0.72, green: 0.90, blue: 1.0))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.black.opacity(0.56)))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private var cameraOverlay: some View {
        HStack(spacing: 4) {
            ForEach(VoxelArtCameraPreset.allCases) { p in
                Button {
                    cameraPreset = p
                    cameraPresetSignal += 1
                    autoSpin = false
                } label: {
                    Text(p.title)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7).fill(cameraPreset == p ? Color.cyan.opacity(0.35) : Color.clear))
                }
                .buttonStyle(.plain)
            }
            Divider().frame(height: 14).overlay(Color.white.opacity(0.25))
            Button { zoom = max(0.45, zoom - 0.18) } label: {
                Image(systemName: "plus.magnifyingglass").font(.caption)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
            Button { zoom = min(2.6, zoom + 0.18) } label: {
                Image(systemName: "minus.magnifyingglass").font(.caption)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
            Button {
                zoom = 1.0
                cameraPreset = .threeQuarter
                cameraPresetSignal += 1
            } label: {
                Image(systemName: "arrow.counterclockwise").font(.caption)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.56)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private var stageToggleOverlay: some View {
        HStack(spacing: 4) {
            Button { stageIncludeActors = true } label: {
                Label("含演示角色", systemImage: "figure.fencing")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(stageIncludeActors ? Color.cyan.opacity(0.35) : Color.clear))
            }
            .buttonStyle(.plain)
            Button { stageIncludeActors = false } label: {
                Label("纯空场地", systemImage: "square.dashed")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 7).fill(!stageIncludeActors ? Color.cyan.opacity(0.35) : Color.clear))
            }
            .buttonStyle(.plain)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.black.opacity(0.56)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    // MARK: - Control Deck

    private var controlDeck: some View {
        VStack(spacing: 8) {
            if !selectedAsset.isStage {
                // Row 1: Animation Pose + Hero / Boss specific toggles
                HStack(spacing: 8) {
                    Text("动作").font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 4) {
                        ForEach(VoxelArtActionPose.allCases) { p in
                            Button { actionPose = p } label: {
                                Text(p.title)
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(actionPose == p ? Color.orange.opacity(0.82) : Color.white.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button { playing.toggle() } label: {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)

                    if selectedAsset.category == .heroes {
                        Divider().frame(height: 16).overlay(Color.white.opacity(0.18))
                        HStack(spacing: 3) {
                            ForEach(1...4, id: \.self) { st in
                                Button { heroStar = st } label: {
                                    Text("\(st)★")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 4)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(heroStar == st ? Color.yellow.opacity(0.8) : Color.white.opacity(0.08)))
                                        .foregroundStyle(heroStar == st ? .black : .white)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        HStack(spacing: 3) {
                            ForEach(0..<VoxelArtCatalog.heroPaletteNames.count, id: \.self) { idx in
                                Button { heroPalette = idx } label: {
                                    Text(VoxelArtCatalog.heroPaletteNames[idx])
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 4)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(heroPalette == idx ? Color.blue.opacity(0.75) : Color.white.opacity(0.08)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else if selectedAsset.category == .monsters {
                        Divider().frame(height: 16).overlay(Color.white.opacity(0.18))
                        toggleChip("护盾预览", active: $showBossShield, icon: "shield.fill", tint: .cyan)
                    }

                    Spacer(minLength: 0)
                }

                // Row 2: Lighting Moods + Render Switches
                HStack(spacing: 8) {
                    Text("光影").font(.caption2.weight(.bold)).foregroundStyle(.white.opacity(0.6))
                    HStack(spacing: 4) {
                        ForEach(VoxelArtLightingMood.allCases) { m in
                            Button { lightingMood = m } label: {
                                HStack(spacing: 4) {
                                    Circle().fill(m.swatchColor).frame(width: 7, height: 7)
                                    Text(m.title).font(.caption2.weight(.bold))
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 7).fill(lightingMood == m ? Color.white.opacity(0.22) : Color.white.opacity(0.06)))
                                .overlay(RoundedRectangle(cornerRadius: 7).stroke(lightingMood == m ? m.swatchColor : Color.clear, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider().frame(height: 16).overlay(Color.white.opacity(0.18))
                    toggleChip("旋转", active: $autoSpin, icon: "arrow.triangle.2.circlepath", tint: .mint)
                    toggleChip("底座", active: $showPlinth, icon: "cylinder.fill", tint: .gray)
                    toggleChip("阴影", active: $shadowsEnabled, icon: "sun.max.fill", tint: .yellow)
                    toggleChip("AO", active: $aoEnabled, icon: "circle.lefthalf.filled", tint: .indigo)
                    toggleChip("倒角", active: $bevelEnabled, icon: "cube.fill", tint: .teal)
                    toggleChip("移轴", active: $postProcessEnabled, icon: "camera.aperture", tint: .pink)
                    toggleChip("✨ 光追精渲", active: $pathTraceEnabled, icon: "rays", tint: .orange)
                    Spacer(minLength: 0)
                }
            } else {
                HStack(spacing: 12) {
                    Label("实时 3D 舞台预览：可切换「含演示角色 / 纯空场地」检查地形、建筑、光影与角色比例", systemImage: "info.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.76))
                    Spacer()
                    Button { stepSelection(-1) } label: {
                        Label("上一场地", systemImage: "chevron.left")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    Button { stepSelection(1) } label: {
                        Label("下一场地", systemImage: "chevron.right")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color(red: 0.105, green: 0.12, blue: 0.16))
    }

    // MARK: - Contact Sheet Gallery Mode

    private var galleryBody: some View {
        let _ = thumbCache.revision
        return ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 176, maximum: 230), spacing: 12)], spacing: 12) {
                ForEach(filteredAssets) { item in
                    Button {
                        selectAsset(item)
                        mode = .inspector
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ZStack(alignment: .topTrailing) {
                                thumbnailBox(item, size: 152, fullWidth: true)
                                if let badge = item.badge {
                                    Text(badge)
                                        .font(.system(size: 10, weight: .heavy))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(item.badgeColor))
                                        .padding(6)
                                }
                            }
                            Text(item.name)
                                .font(.subheadline.weight(.bold))
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                            Text(item.subtitle)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.white.opacity(0.55))
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .padding(.bottom, 6)
                        }
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(item.id == selectedAsset.id ? Color.cyan : Color.white.opacity(0.08), lineWidth: 1.2)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
    }

    // MARK: - Helpers

    private func toggleChip(_ title: String, active: Binding<Bool>, icon: String, tint: Color) -> some View {
        Button { active.wrappedValue.toggle() } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10))
                Text(title).font(.caption2.weight(.bold))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(active.wrappedValue ? tint.opacity(0.32) : Color.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(active.wrappedValue ? tint.opacity(0.85) : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func thumbnailBox(_ item: VoxelArtAsset, size: CGFloat, fullWidth: Bool = false) -> some View {
        let img = auditThumbnails[item.id] ?? (auditPreviewImage == nil ? thumbCache.cachedImage(for: item, heroStar: heroStar, heroPalette: heroPalette) : nil)
        return ZStack {
            Color(red: 0.06, green: 0.075, blue: 0.11)
            if let img {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ProgressView()
                    .scaleEffect(0.65)
                    .tint(.white.opacity(0.45))
            }
        }
        .frame(width: fullWidth ? nil : size, height: fullWidth ? 120 : size)
        .frame(maxWidth: fullWidth ? .infinity : nil)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func selectAsset(_ item: VoxelArtAsset) {
        selectedID = item.id
        if let spec = item.meshBuilder?(heroStar, heroPalette) {
            lightingMood = spec.defaultMood
            showPlinth = spec.plinthEnabledByDefault
            showBossShield = spec.showShieldOverlay
        }
        cameraPreset = .threeQuarter
        cameraPresetSignal += 1
        zoom = 1.0
    }

    private func stepSelection(_ delta: Int) {
        let list = filteredAssets
        guard !list.isEmpty else { return }
        if let idx = list.firstIndex(where: { $0.id == selectedID }) {
            let next = (idx + delta + list.count) % list.count
            selectAsset(list[next])
        } else {
            selectAsset(list[0])
        }
    }
}

// MARK: - Offscreen Visual Audit Generator (-artReviewBenchAudit <dir>)

@MainActor
enum VoxelArtReviewBenchAudit {
    static func runAndExit(outputDirectory: String) -> Never {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)

        guard let device = MTLCreateSystemDefaultDevice(),
              let renderer = try? VoxelArtTurntableRenderer(device: device) else {
            fputs("ERROR: Failed to initialize VoxelArtTurntableRenderer\n", stderr)
            exit(1)
        }

        func save(_ image: UIImage?, _ name: String) {
            guard let img = image, let data = img.pngData() else {
                fputs("WARN: Missing image for \(name)\n", stderr)
                return
            }
            let url = URL(fileURLWithPath: outputDirectory).appendingPathComponent(name)
            try? data.write(to: url)
            print("Saved \(url.path) (\(Int(img.size.width))x\(Int(img.size.height)))")
        }

        func renderSheet(title: String, items: [(label: String, badge: String?, image: UIImage?)], cols: Int, cellW: CGFloat = 250, cellH: CGFloat = 220) -> UIImage {
            let rows = max(1, (items.count + cols - 1) / cols)
            let pad: CGFloat = 18
            let headerH: CGFloat = 62
            let totalW = CGFloat(cols) * cellW + CGFloat(cols + 1) * pad
            let totalH = headerH + CGFloat(rows) * cellH + CGFloat(rows + 1) * pad

            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1.0
            let r = UIGraphicsImageRenderer(size: CGSize(width: totalW, height: totalH), format: fmt)
            return r.image { ctx in
                UIColor(red: 0.08, green: 0.095, blue: 0.13, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 28, weight: .heavy),
                    .foregroundColor: UIColor.white
                ]
                (title as NSString).draw(at: CGPoint(x: pad, y: 16), withAttributes: titleAttrs)

                for (idx, item) in items.enumerated() {
                    let col = idx % cols
                    let row = idx / cols
                    let x = pad + CGFloat(col) * (cellW + pad)
                    let y = headerH + pad + CGFloat(row) * (cellH + pad)
                    let card = CGRect(x: x, y: y, width: cellW, height: cellH)
                    let path = UIBezierPath(roundedRect: card, cornerRadius: 12)
                    UIColor(red: 0.13, green: 0.15, blue: 0.20, alpha: 1).setFill()
                    path.fill()
                    UIColor.white.withAlphaComponent(0.10).setStroke()
                    path.lineWidth = 1.2
                    path.stroke()

                    let imgRect = CGRect(x: x + 8, y: y + 8, width: cellW - 16, height: cellH - 44)
                    let clip = UIBezierPath(roundedRect: imgRect, cornerRadius: 8)
                    ctx.cgContext.saveGState()
                    clip.addClip()
                    if let img = item.image {
                        img.draw(in: imgRect)
                    } else {
                        UIColor.black.setFill()
                        ctx.fill(imgRect)
                    }
                    ctx.cgContext.restoreGState()

                    if let b = item.badge {
                        let bColor: UIColor = b == "Boss" ? UIColor(red: 0.90, green: 0.34, blue: 0.28, alpha: 1) :
                            b == "小怪" ? UIColor(red: 0.28, green: 0.68, blue: 0.48, alpha: 1) :
                            b == "自走棋" ? UIColor(red: 0.92, green: 0.58, blue: 0.22, alpha: 1) :
                            b == "试炼塔" ? UIColor(red: 0.62, green: 0.44, blue: 0.92, alpha: 1) :
                            UIColor(red: 0.26, green: 0.66, blue: 0.80, alpha: 1)
                        let bRect = CGRect(x: x + cellW - 68, y: y + 14, width: 56, height: 20)
                        bColor.setFill()
                        UIBezierPath(roundedRect: bRect, cornerRadius: 10).fill()
                        let bAttrs: [NSAttributedString.Key: Any] = [
                            .font: UIFont.systemFont(ofSize: 11, weight: .heavy),
                            .foregroundColor: UIColor.white
                        ]
                        let sz = (b as NSString).size(withAttributes: bAttrs)
                        (b as NSString).draw(at: CGPoint(x: bRect.midX - sz.width * 0.5, y: bRect.midY - sz.height * 0.5), withAttributes: bAttrs)
                    }

                    let lAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 14, weight: .bold),
                        .foregroundColor: UIColor.white
                    ]
                    (item.label as NSString).draw(at: CGPoint(x: x + 10, y: y + cellH - 29), withAttributes: lAttrs)
                }
            }
        }

        // 01: All 22 Monsters & Bosses (consistent bright studio lighting for clear silhouette review)
        var monsterThumbs: [String: UIImage] = [:]
        let monsterItems = VoxelArtCatalog.assets(in: .monsters).map { asset -> (String, String?, UIImage?) in
            let img = renderer.renderOffscreenImage(asset: asset, width: 320, height: 260, zoom: 1.02, mood: .sunlit)
            if let img { monsterThumbs[asset.id] = img }
            return (asset.name, asset.badge, img)
        }
        save(renderSheet(title: "3D 体素美术审核台 · 怪物与 Boss (22)", items: monsterItems, cols: 6), "01_sheet_monsters_bosses.png")

        // 02: Heroes Variants (4 Archetypes × 3 star/team/pose rows)
        var heroItems: [(String, String?, UIImage?)] = []
        let poses: [(VoxelArtActionPose, Int, Int, String, Float)] = [
            (.idle, 1, 0, "1★ 蓝待机", 0.35),
            (.attack, 3, 1, "3★ 红攻击", 0.24),
            (.victory, 4, 2, "4★ 绿欢呼", 0.42)
        ]
        for (pose, star, pal, pLabel, tSample) in poses {
            for asset in VoxelArtCatalog.assets(in: .heroes) {
                heroItems.append((
                    "\(asset.name) · \(pLabel)",
                    "英雄",
                    renderer.renderOffscreenImage(asset: asset, width: 320, height: 260, heroStar: star, heroPalette: pal, zoom: 1.02, pose: pose, time: tSample)
                ))
            }
        }
        save(renderSheet(title: "3D 体素美术审核台 · 英雄职业与星级/动作 (12)", items: heroItems, cols: 4, cellW: 280, cellH: 240), "02_sheet_heroes_variants.png")

        // 03: Landmarks & Props sample sheet (top 18 architectural + battle props)
        let lmSlice = Array(VoxelArtCatalog.assets(in: .landmarks).prefix(18))
        let lmItems = lmSlice.map { asset in
            (asset.name, asset.badge, renderer.renderOffscreenImage(asset: asset, width: 320, height: 260, zoom: 1.06))
        }
        save(renderSheet(title: "3D 体素美术审核台 · 地标与建筑精选 (18/\(VoxelArtCatalog.count(in: .landmarks)))", items: lmItems, cols: 6), "03_sheet_landmarks.png")

        // 04: Flora & Wildlife
        let fwItems = VoxelArtCatalog.assets(in: .floraWildlife).map { asset in
            (asset.name, asset.badge, renderer.renderOffscreenImage(asset: asset, width: 300, height: 240, zoom: 1.05))
        }
        save(renderSheet(title: "3D 体素美术审核台 · 树木、植被与生态 (\(fwItems.count))", items: fwItems, cols: 6, cellW: 230, cellH: 210), "04_sheet_flora_wildlife.png")

        // 05: Equipment Icons, UI Emblems & 3D VFX
        let ivItems = VoxelArtCatalog.assets(in: .iconsVfx).map { asset in
            (asset.name, asset.badge, renderer.renderOffscreenImage(asset: asset, width: 280, height: 220, zoom: 1.08))
        }
        save(renderSheet(title: "3D 体素美术审核台 · 装备图标、徽章与特效 (\(ivItems.count))", items: ivItems, cols: 6, cellW: 235, cellH: 205), "05_sheet_icons_vfx.png")

        // 06: Stages Preview (All 7 Auto-Chess + 6 Mini-Games + 5 Sample Trial Tower = 18)
        let stageAssets = Array(VoxelArtCatalog.assets(in: .stages).prefix(18))
        let stageItems: [(String, String?, UIImage?)] = stageAssets.map { asset in
            let img: UIImage?
            switch asset.stageSource {
            case let .autoChess(env, theme, kind, stg, boss):
                img = AutoChessCombatStageController.renderOffscreenSnapshot(
                    snapshot: VoxelArtStageDemoFactory.autoChessSnapshot(environment: env, theme: theme, kind: kind, stage: stg, bossSpecies: boss, includeActors: true),
                    time: 1.5
                )
            case let .miniGame(preset):
                img = MiniGameVoxelStageController.renderOffscreenSnapshot(
                    snapshot: VoxelArtStageDemoFactory.miniGameSnapshot(preset: preset, includeActors: true),
                    time: 1.5
                )
            case .none:
                img = nil
            }
            return (asset.name, asset.badge, img)
        }
        save(renderSheet(title: "3D 体素美术审核台 · 战斗场地与小游戏舞台 (18/\(VoxelArtCatalog.count(in: .stages)))", items: stageItems, cols: 3, cellW: 410, cellH: 256), "06_sheet_stages_preview.png")

        // 07: High-res Turntable Detail (ruinDragon with Boss Shield in Ember mood)
        let dragon = VoxelArtCatalog.asset(id: "creature.ruinDragon")!
        let dragonHeroImg = renderer.renderOffscreenImage(
            asset: dragon,
            width: 1280,
            height: 720,
            yaw: -0.52,
            pitch: 0.28,
            zoom: 0.96,
            mood: .ember,
            pose: .attack,
            showPlinth: true,
            showShield: true,
            usePostProcess: true,
            time: 0.45
        )
        save(dragonHeroImg, "07_bench_turntable_detail_dragon_shield.png")

        // 08: Full SwiftUI Workbench Layout Preview
        let dragonSpec = dragon.meshBuilder?(1, 0)
        let dragonAuditMetrics: VoxelArtMeshMetrics? = dragonSpec.map { sp in
            let op = sp.mesh.opaqueVertices.count
            let tr = sp.mesh.translucentVertices.count
            let bounds = VoxelArtTurntableRenderer.computeBounds(of: sp.mesh)
            return VoxelArtMeshMetrics(
                opaqueVertices: op,
                translucentVertices: tr,
                triangleCount: (op + tr) / 3,
                boundsSize: bounds.size,
                animMode: sp.animMode,
                frontIsPosY: sp.frontIsPosY
            )
        }
        let benchView = VoxelArtReviewBenchView(
            initialCategory: .monsters,
            initialAssetID: "creature.ruinDragon",
            onClose: {},
            auditPreviewImage: dragonHeroImg,
            auditThumbnails: monsterThumbs,
            auditMetrics: dragonAuditMetrics
        )
        .frame(width: 1360, height: 820)
        .clipped()
        let rendererSwiftUI = ImageRenderer(content: benchView)
        rendererSwiftUI.scale = 1.0
        save(rendererSwiftUI.uiImage, "08_bench_ui_layout.png")

        // 09: Rigid-Bone Articulation Verification Sheet (Idle / Move / Attack — zero cube flattening!)
        let showcaseIDs = [
            "creature.ruinDragon",
            "creature.runeKnight",
            "creature.frostPhoenix",
            "creature.shadowOwl",
            "creature.stingWasp",
            "creature.eclipseBehemoth",
            "creature.caveTroll",
            "creature.bubbleCrab"
        ]
        var poseItems: [(String, String?, UIImage?)] = []
        let poseChecks: [(VoxelArtActionPose, String, Float)] = [
            (.idle, "待机", 0.20),
            (.move, "移动", 0.45),
            (.attack, "攻击", 0.34)
        ]
        for id in showcaseIDs {
            guard let asset = VoxelArtCatalog.asset(id: id) else { continue }
            for (pose, pName, tSample) in poseChecks {
                poseItems.append((
                    "\(asset.name) · \(pName)",
                    asset.badge,
                    renderer.renderOffscreenImage(
                        asset: asset,
                        width: 340,
                        height: 260,
                        yaw: -0.56,
                        pitch: 0.24,
                        zoom: 1.06,
                        mood: .sunlit,
                        pose: pose,
                        showPlinth: true,
                        showShield: false,
                        usePostProcess: false,
                        time: tSample
                    )
                ))
            }
        }
        save(renderSheet(title: "刚性骨骼多部位动作校验 · 待机 / 移动 / 攻击 (零压扁变形)", items: poseItems, cols: 3, cellW: 340, cellH: 230), "09_sheet_articulation_poses.png")

        // 10: Weapon-Specific Attack Style Verification Sheet (Windup t=0.22 / Strike t=0.40 / Follow t=0.56)
        let weaponShowcaseIDs = [
            "hero.knight",
            "hero.paladin",
            "hero.mage",
            "hero.ranger",
            "creature.runeKnight",
            "creature.goblinArcher",
            "creature.goblinShaman",
            "creature.acornBandit",
            "creature.stoneGuardian",
            "creature.goblinWarlord",
            "creature.eclipseBehemoth",
            "creature.crystalGolem",
            "creature.mushroomKing"
        ]
        var weaponItems: [(String, String?, UIImage?)] = []
        let atkPhases: [(String, Float)] = [
            ("蓄力", 0.22),
            ("击发", 0.40),
            ("收势", 0.56)
        ]
        for id in weaponShowcaseIDs {
            guard let asset = VoxelArtCatalog.asset(id: id) else { continue }
            let star = asset.category == .heroes ? 3 : 2
            let pal = asset.category == .heroes ? 0 : 0
            for (phaseName, progress) in atkPhases {
                weaponItems.append((
                    "\(asset.name) · \(phaseName) (\(String(format: "%.2f", progress)))",
                    asset.badge,
                    renderer.renderOffscreenImage(
                        asset: asset,
                        width: 340,
                        height: 260,
                        heroStar: star,
                        heroPalette: pal,
                        yaw: -0.58,
                        pitch: 0.24,
                        zoom: 1.06,
                        mood: .sunlit,
                        pose: .attack,
                        showPlinth: true,
                        showShield: false,
                        usePostProcess: false,
                        time: progress / 1.15
                    )
                ))
            }
        }
        save(renderSheet(title: "武器动作模组校验 · 蓄力 (0.22) / 击发 (0.40) / 收势 (0.56) · 刀刃朝前(-Y)", items: weaponItems, cols: 3, cellW: 340, cellH: 230), "10_sheet_weapon_attack_styles.png")

        // 11: Remaining Trial Tower Sanctum Stages (6F–10F)
        let extraStages = Array(VoxelArtCatalog.assets(in: .stages).dropFirst(18))
        let extraStageItems: [(String, String?, UIImage?)] = extraStages.map { asset in
            let img: UIImage?
            if case let .miniGame(preset) = asset.stageSource {
                img = MiniGameVoxelStageController.renderOffscreenSnapshot(
                    snapshot: VoxelArtStageDemoFactory.miniGameSnapshot(preset: preset, includeActors: true),
                    time: 1.5
                )
            } else {
                img = nil
            }
            return (asset.name, asset.badge, img)
        }
        if !extraStageItems.isEmpty {
            save(renderSheet(title: "3D 体素美术审核台 · 试炼塔圣殿舞台 (6F–10F)", items: extraStageItems, cols: 3, cellW: 410, cellH: 256), "11_sheet_tower_sanctums.png")
        }

        // 12: Progressive 48-spp Sparse-Brick Path Traced Showcase Sheet!
        if let lib = device.makeDefaultLibrary(), let pt = try? VoxelBenchPathTracer(device: device, library: lib) {
            let ptIDs = [
                "creature.ruinDragon",
                "creature.thornTreant",
                "creature.frostPhoenix",
                "hero.knight",
                "lm.watchtower",
                "lm.shrine"
            ]
            var ptItems: [(String, String?, UIImage?)] = []
            for id in ptIDs {
                guard let asset = VoxelArtCatalog.asset(id: id) else { continue }
                let img = pt.renderSnapshot(asset: asset, width: 440, height: 320, samples: 48, mood: .sunlit)
                ptItems.append((asset.name, "光追48spp", img))
            }
            if !ptItems.isEmpty {
                save(renderSheet(title: "3D 体素美术审核台 · Sparse-Brick 光追精渲 showcase (48 spp)", items: ptItems, cols: 3, cellW: 420, cellH: 300), "12_sheet_pathtraced_showcase.png")
            }
        }

        // 13: Mythic Frost Phoenix & Exaggerated Boss Elemental Aura Showcase (3×3, 9 Headline Monsters!)
        let showcaseSpecs: [(String, VoxelArtLightingMood, Float, Float)] = [
            ("creature.frostPhoenix", .moonlit, -0.58, 1.18),
            ("creature.ruinDragon", .ember, -0.52, 1.02),
            ("creature.eclipseBehemoth", .astral, -0.46, 1.02),
            ("creature.crystalGolem", .moonlit, -0.48, 1.02),
            ("creature.thornTreant", .sunlit, -0.44, 1.02),
            ("creature.caveTroll", .sunlit, -0.46, 1.02),
            ("creature.goblinWarlord", .ember, -0.48, 1.02),
            ("creature.mushroomKing", .moonlit, -0.46, 1.02),
            ("creature.runeKnight", .frost, -0.48, 1.04)
        ]
        let showcaseItems: [(String, String?, UIImage?)] = showcaseSpecs.compactMap { id, mood, yaw, zoom -> (String, String?, UIImage?)? in
            guard let asset = VoxelArtCatalog.asset(id: id) else { return nil }
            let img = renderer.renderOffscreenImage(
                asset: asset,
                width: 540,
                height: 400,
                yaw: yaw,
                pitch: 0.28,
                zoom: zoom,
                mood: mood,
                pose: .idle,
                showPlinth: id != "creature.frostPhoenix",
                usePostProcess: true,
                time: 0.45
            )
            return (asset.name, asset.badge, img)
        }
        if !showcaseItems.isEmpty {
            save(renderSheet(title: "3D 体素美术审核台 · 强力首领夸张廓形与精雕微体素特效 (9)", items: showcaseItems, cols: 3, cellW: 540, cellH: 400), "13_sheet_phoenix_boss_showcase.png")
        }

        // 14: Dynamic Secondary Motion & Weapon Enchantment Proof Sheet (4 rows × 3 timestamps: 0.00s / 0.55s / 1.10s)
        let motionRows: [(String, VoxelArtLightingMood, VoxelArtActionPose, Int, Float, Bool, Float)] = [
            ("creature.eclipseBehemoth", .astral, .move, 1, -0.46, true, 1.02),
            ("creature.frostPhoenix", .moonlit, .idle, 1, -0.58, false, 1.15),
            ("creature.goblinWarlord", .ember, .move, 1, -0.48, true, 1.02),
            ("hero.paladin", .sunlit, .move, 3, -0.52, true, 1.06)
        ]
        let timestamps: [Float] = [0.00, 0.55, 1.10]
        var motionItems: [(String, String?, UIImage?)] = []
        for (id, mood, pose, star, yaw, plinth, zoom) in motionRows {
            guard let asset = VoxelArtCatalog.asset(id: id) else { continue }
            for ts in timestamps {
                let img = renderer.renderOffscreenImage(
                    asset: asset,
                    width: 460,
                    height: 340,
                    heroStar: star,
                    heroPalette: 0,
                    yaw: yaw,
                    pitch: 0.26,
                    zoom: zoom,
                    mood: mood,
                    pose: pose,
                    showPlinth: plinth,
                    usePostProcess: true,
                    time: ts
                )
                motionItems.append(("\(asset.name) · t=\(String(format: "%.2f", ts))s", asset.badge, img))
            }
        }
        if !motionItems.isEmpty {
            save(renderSheet(title: "3D 体素美术审核台 · 动态布料/星环/尾羽与高阶武器流光检验 (0.00→1.10s)", items: motionItems, cols: 3, cellW: 460, cellH: 340), "14_sheet_dynamic_motion_weapons.png")
        }

        exit(0)
    }
}
