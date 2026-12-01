import Foundation
import ClassroomGameCore

/// Species artwork is independent of persistent battle IDs and rule stats.
public struct MonsterVisualSpec:Equatable {
    public let id:String
    public init(id:String){self.id=id}
    public var asset:String { "MeadowMonster"+id.prefix(1).uppercased()+id.dropFirst() }
    public static let bossIDs:Set<String>=["caveTroll","ruinDragon","mushroomKing","goblinWarlord","thornTreant","frostPhoenix","eclipseBehemoth"]
    public static let colossalBossIDs:Set<String>=["thornTreant","ruinDragon","frostPhoenix","eclipseBehemoth"]
    public static let apexIDs:Set<String>=["crystalGolem","frostAlphaWolf"]

    /// Strength-tiered, ecologically realistic scale (relative to hero height ≈ 135 world units):
    /// tiny starters (< hero) -> skirmishers (~hero) -> heavy elites (1.4–1.8×) -> regional bosses (2.0–2.4×) ->
    /// colossal endgame bosses (2.9–3.9× hero, towering up to & breaking past the upper stage edge!).
    public var scale:Double {
        switch id {
        // Tier 1: Starter critters (HP 8–12)
        case "slime":           return 0.52
        case "acornBandit":     return 0.56
        case "goblinArcher":    return 0.58
        case "hopShroom":       return 0.62
        case "bubbleCrab":      return 0.64
        case "wolf":            return 0.64
        // Tier 2: Mid-small skirmishers (HP 14–22)
        case "stingWasp":       return 0.78
        case "goblinShaman":    return 0.78
        case "brambleSprite":   return 0.84
        case "shadowOwl":       return 0.88
        case "emberLizard":     return 0.94
        // Tier 3: Heavy elites & sentinels (HP 24–36)
        case "stoneGuardian":   return 0.88
        case "runeKnight":      return 1.06
        case "frostAlphaWolf":  return 1.18
        case "crystalGolem":    return 1.24
        // Tier 4: Regional bosses & warlords (HP 36–54)
        case "mushroomKing":    return 1.38
        case "caveTroll":       return 1.48
        case "goblinWarlord":   return 1.56
        // Tier 5: Colossal endgame bosses (HP 60–96) — towering up to & breaking past screen top!
        case "thornTreant":     return 2.04
        case "ruinDragon":      return 2.28
        case "frostPhoenix":    return 2.42
        case "eclipseBehemoth": return 2.82
        default:                return 0.88
        }
    }

    /// True for colossal endgame bosses whose height towers near or past the top edge of the battle stage.
    public var isColossal:Bool { Self.colossalBossIDs.contains(id) }

    /// Actual opaque artwork height (pixels inside the 384×256 motion cell) for exact header/FX elevation.
    public var spriteVisibleHeightPx:Double {
        let heights:[String:Double]=[
            "slime":190,"acornBandit":166,"hopShroom":147,"bubbleCrab":148,"wolf":183,"goblinArcher":222,
            "stingWasp":160,"goblinShaman":172,"brambleSprite":178,"shadowOwl":174,"emberLizard":156,"stoneGuardian":222,
            "runeKnight":186,"frostAlphaWolf":176,"crystalGolem":196,"mushroomKing":192,"caveTroll":222,"goblinWarlord":202,
            "thornTreant":214,"ruinDragon":222,"frostPhoenix":220,"eclipseBehemoth":216
        ]
        return heights[id] ?? 200
    }

    /// Rendered silhouette height in battle world units.
    public var visualHeight:Double { spriteVisibleHeightPx * scale }

    /// Dynamic skill-FX multiplier matched to monster size (hero baseline = 1.0; tiny critters ~0.86, colossal bosses up to ~2.12).
    public var fxScale:Double { max(0.76, min(2.12, 0.56 + 0.56 * scale)) }

    /// Ground selection ring radius scaled proportionally to monster footprint.
    public var footprintRadius:Double { max(58, min(205, 110 * scale)) }

    /// True visual torso center in world coordinates (for ranged spells, hit bursts, and boss breath/beam origins).
    public func visualTorsoCenter(at foot:PartyPoint)->PartyPoint {
        let centerOffsetX:Double = (id == "ruinDragon" ? -16 : id == "wolf" || id == "frostAlphaWolf" ? -12 : 0) * scale
        return PartyPoint(foot.x + centerOffsetX, foot.y - visualHeight * 0.46)
    }

    public var hitAnchor:PartyPoint {
        // Y keeps exact battle-lane melee strike elevation (`foot.y - 72`) across every species scale
        // so melee heroes always stay grounded on the lane; X places strike contact cleanly at each species'
        // front body face (never clipping into colossal bosses, never hovering far from tiny starters).
        let frontOffsetWorld:[String:Double]=[
            "slime":-72,"acornBandit":-50,"hopShroom":-48,"bubbleCrab":-52,"wolf":-78,"goblinArcher":-52,
            "stingWasp":-56,"goblinShaman":-56,"brambleSprite":-68,"shadowOwl":-64,"emberLizard":-74,"stoneGuardian":-76,
            "runeKnight":-82,"frostAlphaWolf":-96,"crystalGolem":-102,"mushroomKing":-104,"caveTroll":-116,"goblinWarlord":-124,
            "thornTreant":-130,"ruinDragon":-150,"frostPhoenix":-136,"eclipseBehemoth":-152
        ]
        let dxWorld = frontOffsetWorld[id] ?? -76
        return PartyPoint(178.5 + dxWorld / scale, 240.0 - 72.0 / scale)
    }

    public func hitPoint(at foot:PartyPoint)->PartyPoint {
        PartyPoint(foot.x + (hitAnchor.x - 178.5) * scale, foot.y + (hitAnchor.y - 240) * scale)
    }

    public var contactX:Double {
        ["slime":20,"wolf":6,"stoneGuardian":72,"caveTroll":50,
         "hopShroom":32,"bubbleCrab":30,"brambleSprite":38,"runeKnight":56,
         "crystalGolem":64,"frostAlphaWolf":22,"mushroomKing":44,"thornTreant":58][id].map(Double.init) ?? 42
    }
    public func shieldCapacity(catalog:GameCatalog)->Int {
        guard let definition=try? catalog.monster(id) else{return 8}
        let amounts=definition.skills.compactMap{try? catalog.skill($0)}.flatMap(\.effects).filter{$0.kind == .shield}.map(\.amount)
        return max(1,([definition.shield]+amounts).max() ?? 0)
    }
    public static let rangedIDs:Set<String>=[
        "goblinArcher","ruinDragon","acornBandit","stingWasp","goblinShaman",
        "emberLizard","shadowOwl","goblinWarlord","frostPhoenix","eclipseBehemoth"
    ]
    public var ranged:Bool { Self.rangedIDs.contains(id) }
    public var muzzleOffset:PartyPoint {
        let offsets:[String:PartyPoint]=[
            "goblinArcher":PartyPoint(-82,-144),"ruinDragon":PartyPoint(-143,-149),
            "acornBandit":PartyPoint(-86,-83),"stingWasp":PartyPoint(-63,-102),
            "goblinShaman":PartyPoint(-59,-86),"emberLizard":PartyPoint(-84,-78),
            "shadowOwl":PartyPoint(-80,-109),"goblinWarlord":PartyPoint(-108,-101),
            "frostPhoenix":PartyPoint(-85,-118),"eclipseBehemoth":PartyPoint(-76,-108)
        ]
        return offsets[id] ?? PartyPoint(-82,-120)
    }
    public static let ids=[
        "slime","wolf","goblinArcher","stoneGuardian","caveTroll","ruinDragon",
        "hopShroom","acornBandit","bubbleCrab","stingWasp","brambleSprite","goblinShaman",
        "emberLizard","shadowOwl","runeKnight","crystalGolem","frostAlphaWolf",
        "mushroomKing","goblinWarlord","thornTreant","frostPhoenix","eclipseBehemoth"
    ]
    public static func find(_ id:String?)->Self? { guard let id,ids.contains(id) else{return nil};return Self(id:id) }
    public func frame(time:Double,attackAge:Double?,castAge:Double?,hurtAge:Double?,preparing:Bool=false)->Int {
        if let age=hurtAge,age>=0,age<0.40{return 48+min(7,Int(age/0.40*8))}
        if let age=attackAge,age>=0,age<0.96{return 12+min(23,Int(age/0.96*24))}
        if let age=castAge,age>=0,age<1.40{return 36+min(11,Int(age/1.40*12))}
        if preparing{return 36+Int((sin(time*3)+1)*1.5)}
        return min(11,Int(max(0,time).truncatingRemainder(dividingBy:2.4)/2.4*12))
    }
    public static let deathDuration=0.8
    public static func deathFrame(_ age:Double)->Int { min(39,max(0,Int(max(0,age)/deathDuration*40))) }
    /// The missile departs the actual left-facing muzzle/bow, then contacts at .46.
    public func projectile(age:Double,foot:PartyPoint,target:PartyPoint)->BowProjectile? {
        guard ranged,age>=0.24,age<0.46 else{return nil}
        let m=muzzleOffset
        let from=PartyPoint(foot.x+m.x*scale,foot.y+m.y*scale)
        let t=(age-0.24)/0.22,tip=PartyPoint(from.x+(target.x-from.x)*t,from.y+(target.y-from.y)*t)
        let dx=target.x-from.x,dy=target.y-from.y,length=max(1,hypot(dx,dy)),span=["goblinArcher","stingWasp","frostPhoenix"].contains(id) ? 35.0:18.0
        return BowProjectile(tail:PartyPoint(tip.x-dx/length*span,tip.y-dy/length*span),tip:tip,alpha:1)
    }
}
