import SwiftUI
import UIKit
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Auto-Chess Campaign Topology

struct AutoChessWorldNode: Identifiable, Equatable {
    enum Role: Equatable {
        case camp
        case combat
        case elite
        case showdown
        case finalBoss
    }

    let id: Int
    let stage: Int
    let lane: Int // 0 in solo, 0..2 in team mode
    let role: Role
    let title: String
    let asset: String
    let position: CGPoint
    let width: CGFloat
}

struct AutoChessWorldRoad: Identifiable, Equatable {
    let id: String
    let from: CGPoint
    let to: CGPoint
    let hasBridge: Bool
}

struct AutoChessWorldTopology {
    let theme: MeadowMapTheme
    let nodes: [AutoChessWorldNode]
    let roads: [AutoChessWorldRoad]
    let totalStages: Int
    let teamCount: Int

    static func build(config: AutoChessConfig) -> AutoChessWorldTopology {
        let theme = config.resolvedMapTheme
        let stages = max(4, config.totalStages)
        let teams = config.mode.isTeamMode ? config.mode.teamCount : 1

        var nodes: [AutoChessWorldNode] = []
        var roads: [AutoChessWorldRoad] = []

        func nodeAsset(role: AutoChessWorldNode.Role) -> String {
            switch (theme, role) {
            case (.meadow, .camp): return "CampTent"
            case (.meadow, .combat): return "NodeCombatOutpost"
            case (.meadow, .elite): return "NodeCombatTower"
            case (.meadow, .showdown): return "NodeBossAltar"
            case (.meadow, .finalBoss): return "NodeBossSanctum"
            case (.skyIsland, .camp): return "SkyCampDock"
            case (.skyIsland, .combat): return "SkyCombatTower"
            case (.skyIsland, .elite): return "SkyCombatBastion"
            case (.skyIsland, .showdown): return "SkyBossAltar"
            case (.skyIsland, .finalBoss): return "SkyBossSanctum"
            }
        }

        func nodeTitle(stage: Int, role: AutoChessWorldNode.Role) -> String {
            switch (theme, role) {
            case (.meadow, .camp): return "林间大营"
            case (.meadow, .combat): return "第\(stage)关 · 哨站"
            case (.meadow, .elite): return "第\(stage)关 · 石塔"
            case (.meadow, .showdown): return "第\(stage)关 · 竞技坛"
            case (.meadow, .finalBoss): return "第\(stage)关 · 圣殿决战"
            case (.skyIsland, .camp): return "浮空营地"
            case (.skyIsland, .combat): return "第\(stage)关 · 云端哨塔"
            case (.skyIsland, .elite): return "第\(stage)关 · 苍穹堡垒"
            case (.skyIsland, .showdown): return "第\(stage)关 · 浮岛角斗坛"
            case (.skyIsland, .finalBoss): return "第\(stage)关 · 苍穹圣殿"
            }
        }

        if teams == 1 {
            // Solo S-curve golden path across 1280×720 world
            let count = stages + 1
            var prevPoint: CGPoint?
            for idx in 0..<count {
                let t = CGFloat(idx) / CGFloat(max(1, count - 1))
                let x = 135 + t * 980
                let wave = sin(t * .pi * 2.15) * 145
                let y = 390 + wave
                let role: AutoChessWorldNode.Role = idx == 0 ? .camp : (idx == count - 1 ? .finalBoss : (idx % 3 == 0 ? .elite : .combat))
                let pt = CGPoint(x: x, y: y)
                nodes.append(AutoChessWorldNode(
                    id: idx,
                    stage: idx,
                    lane: 0,
                    role: role,
                    title: nodeTitle(stage: idx, role: role),
                    asset: nodeAsset(role: role),
                    position: pt,
                    width: role == .finalBoss ? 154 : (role == .camp ? 130 : 108)
                ))
                if let prev = prevPoint {
                    let bridge = idx == count / 2 || (theme == .skyIsland && idx % 2 == 1)
                    roads.append(AutoChessWorldRoad(id: "0-\(idx)", from: prev, to: pt, hasBridge: bridge))
                }
                prevPoint = pt
            }
        } else {
            // 2 or 3 parallel converging paths meeting at the Final Boss Sanctum on the right!
            let laneYs: [CGFloat] = teams == 2 ? [255, 515] : [205, 395, 585]
            let finalPt = CGPoint(x: 1120, y: 395)
            let finalRole: AutoChessWorldNode.Role = .finalBoss
            let finalID = 900
            nodes.append(AutoChessWorldNode(
                id: finalID,
                stage: stages,
                lane: 0,
                role: finalRole,
                title: nodeTitle(stage: stages, role: finalRole),
                asset: nodeAsset(role: finalRole),
                position: finalPt,
                width: 164
            ))

            let midShowdownStage = max(2, stages / 2)
            for lane in 0..<teams {
                var prevPt: CGPoint?
                for step in 0..<stages {
                    let frac = CGFloat(step) / CGFloat(max(1, stages))
                    let x = 125 + frac * 940
                    let y = laneYs[lane] + sin(frac * .pi * 2.0 + CGFloat(lane)) * 22
                    let role: AutoChessWorldNode.Role = step == 0 ? .camp : (step == midShowdownStage ? .showdown : (step % 2 == 0 ? .elite : .combat))
                    let pt = CGPoint(x: x, y: y)
                    let id = lane * 100 + step
                    nodes.append(AutoChessWorldNode(
                        id: id,
                        stage: step,
                        lane: lane,
                        role: role,
                        title: nodeTitle(stage: step, role: role),
                        asset: nodeAsset(role: role),
                        position: pt,
                        width: role == .camp ? 116 : 92
                    ))
                    if let prev = prevPt {
                        let bridge = (step == stages / 2) || (theme == .skyIsland && step % 2 == 1)
                        roads.append(AutoChessWorldRoad(id: "\(lane)-\(step)", from: prev, to: pt, hasBridge: bridge))
                    }
                    prevPt = pt
                }
                if let last = prevPt {
                    roads.append(AutoChessWorldRoad(id: "\(lane)-final", from: last, to: finalPt, hasBridge: true))
                }
            }
        }

        return AutoChessWorldTopology(
            theme: theme,
            nodes: nodes,
            roads: roads,
            totalStages: stages,
            teamCount: teams
        )
    }

    func position(stage: Int, lane: Int) -> CGPoint {
        if stage >= totalStages, let finalNode = nodes.first(where: { $0.role == .finalBoss }) {
            return finalNode.position
        }
        if let hit = nodes.first(where: { $0.stage == stage && $0.lane == lane }) {
            return hit.position
        }
        return nodes.first(where: { $0.stage == stage })?.position ?? CGPoint(x: 640, y: 390)
    }

    func node(forStage stage: Int, lane: Int = 0) -> AutoChessWorldNode? {
        if stage >= totalStages, let finalNode = nodes.first(where: { $0.role == .finalBoss }) {
            return finalNode
        }
        return nodes.first(where: { $0.stage == stage && $0.lane == lane })
            ?? nodes.first(where: { $0.stage == stage })
    }
}

// MARK: - Baked World Sandbox Backdrop (Zero-Stutter NSCache)

private enum AutoChessWorldBackdropCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(topology: AutoChessWorldTopology) -> UIImage {
        let key = "ac-map:\(topology.theme.rawValue):\(topology.totalStages):\(topology.teamCount)" as NSString
        if let hit = cache.object(forKey: key) { return hit }

        let size = CGSize(width: 1280, height: 720)
        let rendered = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            switch topology.theme {
            case .meadow:
                drawMeadowBackdrop(cg: cg, size: size, topology: topology)
            case .skyIsland:
                drawSkyIslandBackdrop(cg: cg, size: size, topology: topology)
            }
        }
        cache.setObject(rendered, forKey: key)
        return rendered
    }

    private static func drawMeadowBackdrop(cg: CGContext, size: CGSize, topology: AutoChessWorldTopology) {
        if let ground = UIImage(named: "MeadowGround") {
            ground.draw(in: CGRect(origin: .zero, size: size))
        } else {
            UIColor(red: 0.36, green: 0.56, blue: 0.30, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: size))
        }

        // Gentle river cutting vertically near center so stone/wood bridges feel natural
        let riverPath = UIBezierPath()
        riverPath.move(to: CGPoint(x: 635, y: -20))
        riverPath.addCurve(to: CGPoint(x: 655, y: 740), controlPoint1: CGPoint(x: 575, y: 240), controlPoint2: CGPoint(x: 710, y: 480))
        UIColor(red: 0.22, green: 0.54, blue: 0.72, alpha: 0.88).setStroke()
        riverPath.lineWidth = 44
        riverPath.lineCapStyle = .round
        riverPath.stroke()
        UIColor(red: 0.42, green: 0.76, blue: 0.88, alpha: 0.55).setStroke()
        riverPath.lineWidth = 22
        riverPath.stroke()

        // Stone/dirt campaign trails
        for road in topology.roads {
            let p = UIBezierPath()
            p.move(to: road.from)
            p.addLine(to: road.to)
            UIColor(red: 0.45, green: 0.36, blue: 0.24, alpha: 0.52).setStroke()
            p.lineWidth = 26
            p.lineCapStyle = .round
            p.stroke()
            UIColor(red: 0.78, green: 0.67, blue: 0.48, alpha: 0.88).setStroke()
            p.lineWidth = 14
            p.stroke()

            if road.hasBridge, let bridge = UIImage(named: "MapBridgeHoriz") {
                let mid = CGPoint(x: (road.from.x + road.to.x) / 2, y: (road.from.y + road.to.y) / 2)
                bridge.draw(in: CGRect(x: mid.x - 42, y: mid.y - 26, width: 84, height: 52))
            }
        }

        // Scatter real meadow trees & flowers away from node footprints
        let decorPoints: [(String, CGPoint, CGFloat)] = [
            ("OakA", CGPoint(x: 85, y: 120), 96),
            ("MapTreeBirch", CGPoint(x: 280, y: 112), 82),
            ("MapTreeWillow", CGPoint(x: 520, y: 120), 92),
            ("OakA", CGPoint(x: 920, y: 115), 96),
            ("MapTreeBirch", CGPoint(x: 1180, y: 125), 86),
            ("MapTreeWillow", CGPoint(x: 190, y: 655), 88),
            ("OakA", CGPoint(x: 820, y: 660), 94),
            ("MapWildflowerBed", CGPoint(x: 420, y: 645), 62),
            ("MapWildflowerBed", CGPoint(x: 1030, y: 640), 62)
        ]
        for (name, pt, w) in decorPoints {
            drawCenteredSprite(name: name, at: pt, width: w)
        }
    }

    private static func drawSkyIslandBackdrop(cg: CGContext, size: CGSize, topology: AutoChessWorldTopology) {
        // Clear sunlit sky gradient
        let colors = [
            UIColor(red: 0.34, green: 0.68, blue: 0.96, alpha: 1).cgColor,
            UIColor(red: 0.64, green: 0.86, blue: 0.98, alpha: 1).cgColor,
            UIColor(red: 0.85, green: 0.94, blue: 1.0, alpha: 1).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
            cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }

        // Soft drifting cloud sea banks
        UIColor.white.withAlphaComponent(0.55).setFill()
        for i in 0..<14 {
            let cx = CGFloat(i) * 110 - 30
            let cy = CGFloat(140 + (i % 4) * 145)
            UIBezierPath(ovalIn: CGRect(x: cx, y: cy, width: 220, height: 64)).fill()
        }

        // Floating limestone cones + emerald highlands beneath each node cluster
        for node in topology.nodes {
            let rx: CGFloat = node.role == .finalBoss ? 128 : 88
            let ry: CGFloat = node.role == .finalBoss ? 52 : 36
            let c = node.position

            // Limestone tapered cliff underside
            let cliff = UIBezierPath()
            cliff.move(to: CGPoint(x: c.x - rx * 0.88, y: c.y + 8))
            cliff.addLine(to: CGPoint(x: c.x + rx * 0.88, y: c.y + 8))
            cliff.addLine(to: CGPoint(x: c.x + rx * 0.16, y: c.y + ry * 1.9))
            cliff.addLine(to: CGPoint(x: c.x - rx * 0.18, y: c.y + ry * 1.9))
            cliff.close()
            UIColor(red: 0.72, green: 0.76, blue: 0.82, alpha: 1).setFill()
            cliff.fill()

            // Warm sunlit highland grass top
            let islandRect = CGRect(x: c.x - rx, y: c.y - ry * 0.55, width: rx * 2, height: ry * 1.45)
            UIColor(red: 0.45, green: 0.76, blue: 0.36, alpha: 1).setFill()
            UIBezierPath(ovalIn: islandRect).fill()
            UIColor(red: 0.64, green: 0.86, blue: 0.44, alpha: 0.9).setFill()
            UIBezierPath(ovalIn: islandRect.insetBy(dx: 8, dy: 5)).fill()
        }

        // White marble sky roads & SkyBridgeHoriz spans across the clouds
        for road in topology.roads {
            let p = UIBezierPath()
            p.move(to: road.from)
            p.addLine(to: road.to)
            UIColor(red: 0.94, green: 0.92, blue: 0.86, alpha: 0.92).setStroke()
            p.lineWidth = 14
            p.lineCapStyle = .round
            p.stroke()
            UIColor(red: 0.92, green: 0.76, blue: 0.34, alpha: 0.75).setStroke()
            p.lineWidth = 3
            p.stroke()

            if road.hasBridge, let bridge = UIImage(named: "SkyBridgeHoriz") {
                let mid = CGPoint(x: (road.from.x + road.to.x) / 2, y: (road.from.y + road.to.y) / 2)
                bridge.draw(in: CGRect(x: mid.x - 44, y: mid.y - 28, width: 88, height: 56))
            }
        }

        let skyDecors: [(String, CGPoint, CGFloat)] = [
            ("SkyTreeGold", CGPoint(x: 90, y: 120), 86),
            ("SkyTreeBlossom", CGPoint(x: 1180, y: 135), 88),
            ("SkyCrystalCluster", CGPoint(x: 640, y: 145), 68),
            ("SkyMarblePillar", CGPoint(x: 1030, y: 635), 54)
        ]
        for (name, pt, w) in skyDecors {
            drawCenteredSprite(name: name, at: pt, width: w)
        }
    }

    private static func drawCenteredSprite(name: String, at point: CGPoint, width: CGFloat) {
        guard let img = UIImage(named: name) else { return }
        let ratio = img.size.height / max(1, img.size.width)
        let h = width * ratio
        img.draw(in: CGRect(x: point.x - width / 2, y: point.y - h * 0.85, width: width, height: h))
    }
}

// MARK: - Live Campaign Sandbox & Auto-March Overlays

struct AutoChessWorldMapView: View {
    @ObservedObject var autoChess: AutoChessCoordinator

    var body: some View {
        if let eng = autoChess.engine {
            let state = eng.state
            let topology = AutoChessWorldTopology.build(config: state.config)
            let backdrop = AutoChessWorldBackdropCache.image(topology: topology)

            TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                let now = ctx.date
                let marchElapsed = autoChess.marchActive ? now.timeIntervalSince(autoChess.marchStartedAt) : 0
                let marchProgress = autoChess.marchActive ? min(1.0, max(0.0, marchElapsed / 1.85)) : 0
                // Zoom gently from 1.0 -> 1.28 in the last 0.6s of the march
                let zoomScale: CGFloat = autoChess.marchActive && marchProgress > 0.68
                    ? 1.0 + 0.28 * CGFloat((marchProgress - 0.68) / 0.32)
                    : 1.0
                let focusPt = focusPoint(topology: topology, state: state, marchProgress: marchProgress)
                let offsetX = (640 - focusPt.x) * (zoomScale - 1.0)
                let offsetY = (360 - focusPt.y) * (zoomScale - 1.0)

                ZStack {
                    Image(uiImage: backdrop)
                        .resizable()
                        .frame(width: 1280, height: 720)

                    // Landmarks & cleared team banners
                    ForEach(topology.nodes) { node in
                        landmarkNodeView(node: node, clearedStages: state.clearedStages, state: state, topology: topology)
                    }

                    // Heroes & leading minions camped or marching along the roads!
                    ForEach(Array(state.heroes.enumerated()), id: \.element.id) { idx, hero in
                        let teamIdx = state.config.mode.isTeamMode ? hero.teamIndex : 0
                        let pos = heroMapPosition(
                            heroIndex: idx,
                            hero: hero,
                            teamIndex: teamIdx,
                            topology: topology,
                            state: state,
                            marchProgress: marchProgress,
                            time: now.timeIntervalSinceReferenceDate
                        )
                        let student = autoChess.heroStudent(for: hero, index: idx)
                        VStack(spacing: 1) {
                            HD2DBattleHero(
                                student: student,
                                height: 64,
                                action: autoChess.marchActive ? .attack : .ready,
                                ringColor: state.config.mode.isTeamMode ? AutoChessTeamTheme.color(for: teamIdx) : MiniGamePalette.side(idx)
                            )
                            Text(hero.name)
                                .font(.system(size: 10, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.black.opacity(0.68), in: Capsule())
                        }
                        .position(pos)
                        .zIndex(Double(pos.y))
                    }

                    // Compact node arrival banner during march
                    if autoChess.marchActive, marchProgress > 0.55,
                       let destNode = topology.node(forStage: autoChess.marchToStage, lane: 0) {
                        HStack(spacing: 8) {
                            Text("⚔️")
                            Text(destNode.title)
                                .font(.system(size: 22, weight: .black, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20).padding(.vertical, 8)
                        .background(.black.opacity(0.75), in: Capsule())
                        .overlay(Capsule().stroke(MiniGamePalette.goldBright, lineWidth: 2))
                        .position(x: 640, y: 120)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: 1280, height: 720)
                .scaleEffect(zoomScale)
                .offset(x: offsetX, y: offsetY)
            }
        }
    }

    private func landmarkNodeView(
        node: AutoChessWorldNode,
        clearedStages: Int,
        state: AutoChessState,
        topology: AutoChessWorldTopology
    ) -> some View {
        let cleared = node.stage > 0 && node.stage <= clearedStages
        let isCurrent = node.stage == state.currentStage
        let img = UIImage(named: node.asset)

        return ZStack(alignment: .top) {
            if let img {
                let ratio = img.size.height / max(1, img.size.width)
                Image(uiImage: img)
                    .resizable()
                    .interpolation(.none)
                    .frame(width: node.width, height: node.width * ratio)
            }
            if cleared {
                HStack(spacing: 3) {
                    if let banner = UIImage(named: "MapPropVictoryBanner") {
                        Image(uiImage: banner).resizable().frame(width: 22, height: 28)
                    } else {
                        Text("🚩").font(.caption)
                    }
                }
                .offset(y: -18)
            } else if isCurrent && node.role != .camp {
                Text("⚔️")
                    .font(.system(size: 18))
                    .padding(4)
                    .background(Color.orange.opacity(0.9), in: Circle())
                    .offset(y: -20)
            }
        }
        .position(x: node.position.x, y: node.position.y - 16)
        .zIndex(Double(node.position.y - 40))
    }

    private func focusPoint(topology: AutoChessWorldTopology, state: AutoChessState, marchProgress: Double) -> CGPoint {
        if autoChess.marchActive {
            let fromPt = topology.position(stage: autoChess.marchFromStage, lane: 0)
            let toPt = topology.position(stage: autoChess.marchToStage, lane: 0)
            let k = CGFloat(min(1.0, marchProgress / 0.68))
            return CGPoint(x: fromPt.x + (toPt.x - fromPt.x) * k, y: fromPt.y + (toPt.y - fromPt.y) * k)
        }
        return topology.position(stage: state.clearedStages, lane: 0)
    }

    private func heroMapPosition(
        heroIndex: Int,
        hero: AutoChessHero,
        teamIndex: Int,
        topology: AutoChessWorldTopology,
        state: AutoChessState,
        marchProgress: Double,
        time: Double
    ) -> CGPoint {
        let spreadX = CGFloat((heroIndex % 3) * 28 - 28)
        let spreadY = CGFloat((heroIndex / 3) * 26 + 18)
        if autoChess.marchActive {
            let fromPt = topology.position(stage: autoChess.marchFromStage, lane: teamIndex)
            let toPt = topology.position(stage: autoChess.marchToStage, lane: teamIndex)
            let walkK = CGFloat(min(1.0, marchProgress / 0.65))
            let bob = abs(sin(time * 12 + Double(heroIndex))) * 5
            return CGPoint(
                x: fromPt.x + (toPt.x - fromPt.x) * walkK + spreadX,
                y: fromPt.y + (toPt.y - fromPt.y) * walkK + spreadY - CGFloat(bob)
            )
        }
        let campStage = max(0, state.clearedStages)
        let base = topology.position(stage: campStage, lane: teamIndex)
        let sway = sin(time * 1.6 + Double(heroIndex)) * 4
        return CGPoint(x: base.x + spreadX + CGFloat(sway), y: base.y + spreadY)
    }
}
