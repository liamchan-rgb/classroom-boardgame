import SwiftUI
import UIKit
import MetalKit
import SpriteKit
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Auto-Chess Campaign Topology (Drives Real Metal + SpriteKit MeadowLoader)

struct AutoChessWorldNode: Identifiable, Equatable {
    enum Role: Equatable {
        case camp
        case wonder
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
    /// Road junction point in 1280×720 map coordinates (landmark building sits at `y - 26`, matching RandomMap.swift).
    let position: CGPoint
    let width: CGFloat
}

struct AutoChessWorldRoad: Identifiable, Equatable {
    let id: String
    let fromID: Int
    let toID: Int
    let fromStage: Int
    let toStage: Int
    let lane: Int
    let points: [CGPoint]
}

struct AutoChessWorldTopology: Equatable {
    let theme: MeadowMapTheme
    let nodes: [AutoChessWorldNode]
    let roads: [AutoChessWorldRoad]
    let totalStages: Int
    let teamCount: Int
    let boardStage: Int
    let boardSeed: UInt64
    let generatedMap: GeneratedMeadowMap?
    let coordinateHeight: CGFloat

    var signature: String {
        "\(theme.rawValue):\(totalStages):\(teamCount):s\(boardStage):\(boardSeed):h\(Int(coordinateHeight))"
    }

    var nodeStageMap: [Int: Int] {
        Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0.stage) })
    }

    /// Exact screen-space (1280×720) projection matching `GameScene.layoutWorld()` when `autoChessSandboxMode == true`.
    static func projectWorldPoint(_ pt: CGPoint, mapHeight: CGFloat) -> CGPoint {
        let safeH = max(720, mapHeight)
        let scale = min(1.0, 720.0 / safeH)
        let camY = safeH * 0.5 + (safeH > 720 ? 28 : 0)
        return CGPoint(
            x: 640 + (pt.x - 640) * scale,
            y: 360 + (pt.y - camY) * scale
        )
    }

    static func build(config: AutoChessConfig, board: AutoChessMapBoard? = nil) -> AutoChessWorldTopology {
        let theme = config.resolvedMapTheme
        let stages = max(4, config.totalStages)
        let teams = config.mode.isTeamMode ? config.mode.teamCount : 1

        func sampledCurve(from a: CGPoint, to b: CGPoint, bend: CGFloat) -> [CGPoint] {
            let mid = CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)
            let dx = b.x - a.x, dy = b.y - a.y
            let len = max(1, hypot(dx, dy))
            let nx = -dy / len, ny = dx / len
            let ctrl = CGPoint(x: mid.x + nx * bend, y: mid.y + ny * bend)
            let steps = max(8, Int(len / 18))
            return (0...steps).map { i in
                let t = CGFloat(i) / CGFloat(steps)
                let omt = 1 - t
                let x = omt * omt * a.x + 2 * omt * t * ctrl.x + t * t * b.x
                let y = omt * omt * a.y + 2 * omt * t * ctrl.y + t * t * b.y
                return CGPoint(x: x, y: y)
            }
        }

        // Primary path: genuine original `GeneratedMeadowMap` (`RandomMap.swift`) with 100+ procedural props,
        // ponds, waterfalls, cliffs, autumn/blossom zones, and real obstacle-avoiding curved roads!
        if let board, let gMap = board.generatedMap, !board.nodes.isEmpty {
            let mapH = CGFloat(gMap.coordinateHeight)
            let propByNodeID = Dictionary(uniqueKeysWithValues: gMap.props.compactMap { prop -> (Int, MeadowWorldProp)? in
                guard let nid = prop.nodeID else { return nil }
                return (nid, prop)
            })
            let worldNodes: [AutoChessWorldNode] = board.nodes.map { n in
                let prop = propByNodeID[n.id]
                let spec = n.kind.landmarkAsset(theme: theme, variant: n.id)
                let role: AutoChessWorldNode.Role = {
                    switch n.kind {
                    case .camp: return .camp
                    case .showdownGate: return .showdown
                    case .finalBoss: return .finalBoss
                    case .battleGate: return .elite
                    default: return .wonder
                    }
                }()
                let screenPt = Self.projectWorldPoint(CGPoint(x: n.x, y: n.y), mapHeight: mapH)
                return AutoChessWorldNode(
                    id: n.id,
                    stage: n.kind.isBattleGate ? n.stage : max(0, n.stage - 1),
                    lane: n.lane,
                    role: role,
                    title: n.title,
                    asset: prop?.asset ?? spec.asset,
                    position: screenPt,
                    width: CGFloat(prop?.width ?? spec.width)
                )
            }
            let byID = Dictionary(uniqueKeysWithValues: worldNodes.map { ($0.id, $0) })
            let worldRoads: [AutoChessWorldRoad] = gMap.roads.map { r in
                let fromNode = byID[r.from]
                let toNode = byID[r.to]
                let projectedPts = r.points.map { Self.projectWorldPoint(CGPoint(x: $0.x, y: $0.y), mapHeight: mapH) }
                return AutoChessWorldRoad(
                    id: "\(r.from)->\(r.to)",
                    fromID: r.from,
                    toID: r.to,
                    fromStage: fromNode?.stage ?? 0,
                    toStage: toNode?.stage ?? 0,
                    lane: 0,
                    points: projectedPts
                )
            }
            return AutoChessWorldTopology(
                theme: theme,
                nodes: worldNodes,
                roads: worldRoads,
                totalStages: stages,
                teamCount: teams,
                boardStage: board.stage,
                boardSeed: board.seed,
                generatedMap: gMap,
                coordinateHeight: mapH
            )
        }

        // Legacy board fallback (old saves decoded without `generatedMap`).
        if let board, !board.nodes.isEmpty {
            let scaleMult: CGFloat = teams >= 3 ? 0.88 : 1.0
            let worldNodes: [AutoChessWorldNode] = board.nodes.map { n in
                let spec = n.kind.landmarkAsset(theme: theme, variant: n.stage + n.lane + n.id)
                let role: AutoChessWorldNode.Role = {
                    switch n.kind {
                    case .camp: return .camp
                    case .showdownGate: return .showdown
                    case .finalBoss: return .finalBoss
                    case .battleGate: return .elite
                    default: return .wonder
                    }
                }()
                return AutoChessWorldNode(
                    id: n.id,
                    stage: n.kind.isBattleGate ? n.stage : max(0, n.stage - 1),
                    lane: n.lane,
                    role: role,
                    title: n.title,
                    asset: spec.asset,
                    position: CGPoint(x: n.x, y: n.y),
                    width: CGFloat(spec.width) * (n.kind == .camp ? 1.0 : scaleMult)
                )
            }
            let byID = Dictionary(uniqueKeysWithValues: worldNodes.map { ($0.id, $0) })
            let worldRoads: [AutoChessWorldRoad] = board.edges.enumerated().compactMap { idx, e in
                guard let a = byID[e.fromID], let b = byID[e.toID] else { return nil }
                let dy = b.position.y - a.position.y
                let bend: CGFloat = abs(dy) > 10 ? (dy < 0 ? -18 : 18) : (idx % 2 == 0 ? 12 : -12)
                return AutoChessWorldRoad(
                    id: e.id,
                    fromID: e.fromID,
                    toID: e.toID,
                    fromStage: a.stage,
                    toStage: b.stage,
                    lane: e.lane,
                    points: sampledCurve(from: a.position, to: b.position, bend: bend)
                )
            }
            return AutoChessWorldTopology(
                theme: theme,
                nodes: worldNodes,
                roads: worldRoads,
                totalStages: stages,
                teamCount: teams,
                boardStage: board.stage,
                boardSeed: board.seed,
                generatedMap: nil,
                coordinateHeight: 720
            )
        }

        var nodes: [AutoChessWorldNode] = []
        var roads: [AutoChessWorldRoad] = []

        func assetSpec(role: AutoChessWorldNode.Role, step: Int) -> (asset: String, width: CGFloat) {
            switch (theme, role) {
            case (.meadow, .camp): return ("CampTent", 105)
            case (.meadow, .wonder): return ("NodeRewardCache", 78)
            case (.meadow, .combat):
                return step % 2 == 0 ? ("NodeCombatDen", 92) : ("NodeCombatOutpost", 90)
            case (.meadow, .elite): return ("NodeCombatTower", 90)
            case (.meadow, .showdown): return ("NodeBossAltar", 102)
            case (.meadow, .finalBoss): return ("NodeBossSanctum", 104)
            case (.skyIsland, .camp): return ("SkyCampDock", 116)
            case (.skyIsland, .wonder): return ("SkyRewardCache", 80)
            case (.skyIsland, .combat):
                return step % 2 == 0 ? ("SkyCombatBastion", 100) : ("SkyCombatTower", 56)
            case (.skyIsland, .elite): return ("SkyCombatBastion", 104)
            case (.skyIsland, .showdown): return ("SkyBossAltar", 114)
            case (.skyIsland, .finalBoss): return ("SkyBossSanctum", 122)
            }
        }

        func nodeTitle(stage: Int, role: AutoChessWorldNode.Role) -> String {
            switch (theme, role) {
            case (.meadow, .camp): return "林间大营"
            case (.meadow, .wonder): return "秘境奇遇"
            case (.meadow, .combat): return "第\(stage)关 · 林间哨站"
            case (.meadow, .elite): return "第\(stage)关 · 精英石塔"
            case (.meadow, .showdown): return "第\(stage)关 · 竞技祭坛"
            case (.meadow, .finalBoss): return "第\(stage)关 · 圣殿决战"
            case (.skyIsland, .camp): return "浮空营地"
            case (.skyIsland, .wonder): return "天界奇遇"
            case (.skyIsland, .combat): return "第\(stage)关 · 云端哨塔"
            case (.skyIsland, .elite): return "第\(stage)关 · 苍穹堡垒"
            case (.skyIsland, .showdown): return "第\(stage)关 · 浮岛角斗坛"
            case (.skyIsland, .finalBoss): return "第\(stage)关 · 苍穹圣殿"
            }
        }

        if teams == 1 {
            // Solo scenic S-curve campaign across 1280×720 world, clear of top HUD & northern mountain rim
            let count = stages + 1
            var prev: AutoChessWorldNode?
            for idx in 0..<count {
                let t = CGFloat(idx) / CGFloat(max(1, count - 1))
                let x = 148 + t * 984
                let wave = sin(t * .pi * 2.05 - 0.15) * 140
                let y = 408 + wave
                let role: AutoChessWorldNode.Role = idx == 0 ? .camp : (idx == count - 1 ? .finalBoss : (idx % 3 == 0 ? .elite : .combat))
                let spec = assetSpec(role: role, step: idx)
                let node = AutoChessWorldNode(
                    id: idx + 1,
                    stage: idx,
                    lane: 0,
                    role: role,
                    title: nodeTitle(stage: idx, role: role),
                    asset: spec.asset,
                    position: CGPoint(x: x, y: y),
                    width: spec.width
                )
                nodes.append(node)
                if let p = prev {
                    let bend: CGFloat = idx % 2 == 0 ? 18 : -18
                    roads.append(AutoChessWorldRoad(
                        id: "0-\(idx)",
                        fromID: p.id,
                        toID: node.id,
                        fromStage: p.stage,
                        toStage: node.stage,
                        lane: 0,
                        points: sampledCurve(from: p.position, to: node.position, bend: bend)
                    ))
                }
                prev = node
            }
        } else {
            // 2 or 3 parallel paths converging onto the Final Boss Sanctum on the right
            let laneYs: [CGFloat] = teams == 2 ? [272, 528] : [224, 412, 588]
            let finalPt = CGPoint(x: 1126, y: 408)
            let finalSpec = assetSpec(role: .finalBoss, step: stages)
            let finalNode = AutoChessWorldNode(
                id: 900,
                stage: stages,
                lane: 0,
                role: .finalBoss,
                title: nodeTitle(stage: stages, role: .finalBoss),
                asset: finalSpec.asset,
                position: finalPt,
                width: finalSpec.width
            )

            let midShowdownStage = max(2, stages / 2)
            for lane in 0..<teams {
                var prev: AutoChessWorldNode?
                for step in 0..<stages {
                    let frac = CGFloat(step) / CGFloat(max(1, stages))
                    let x = 138 + frac * 918
                    let sway = sin(frac * .pi * 2.0 + CGFloat(lane) * 1.1) * (teams == 2 ? 24 : 14)
                    let y = laneYs[lane] + sway
                    let role: AutoChessWorldNode.Role = step == 0 ? .camp : (step == midShowdownStage ? .showdown : (step % 2 == 0 ? .elite : .combat))
                    let spec = assetSpec(role: role, step: step + lane)
                    let node = AutoChessWorldNode(
                        id: (lane + 1) * 100 + step,
                        stage: step,
                        lane: lane,
                        role: role,
                        title: nodeTitle(stage: step, role: role),
                        asset: spec.asset,
                        position: CGPoint(x: x, y: y),
                        width: spec.width * (teams == 3 && role != .camp ? 0.90 : 1.0)
                    )
                    nodes.append(node)
                    if let p = prev {
                        let bend: CGFloat = (step + lane) % 2 == 0 ? 14 : -14
                        roads.append(AutoChessWorldRoad(
                            id: "\(lane)-\(step)",
                            fromID: p.id,
                            toID: node.id,
                            fromStage: p.stage,
                            toStage: node.stage,
                            lane: lane,
                            points: sampledCurve(from: p.position, to: node.position, bend: bend)
                        ))
                    }
                    prev = node
                }
                if let last = prev {
                    roads.append(AutoChessWorldRoad(
                        id: "\(lane)-final",
                        fromID: last.id,
                        toID: finalNode.id,
                        fromStage: last.stage,
                        toStage: finalNode.stage,
                        lane: lane,
                        points: sampledCurve(from: last.position, to: finalNode.position, bend: lane == 0 ? -18 : 18)
                    ))
                }
            }
            nodes.append(finalNode)
        }

        return AutoChessWorldTopology(
            theme: theme,
            nodes: nodes,
            roads: roads,
            totalStages: stages,
            teamCount: teams,
            boardStage: 0,
            boardSeed: 0,
            generatedMap: nil,
            coordinateHeight: 720
        )
    }

    func position(nodeID: Int) -> CGPoint? {
        nodes.first(where: { $0.id == nodeID })?.position
    }

    func gateNode(forLane lane: Int) -> AutoChessWorldNode? {
        nodes.first(where: { ($0.role == .finalBoss || $0.role == .showdown || $0.role == .elite) && $0.lane == lane })
            ?? nodes.first(where: { $0.role == .finalBoss || $0.role == .showdown || $0.role == .elite })
            ?? nodes.last
    }

    func shortestPathNodeIDs(from startID: Int, to endID: Int) -> [Int] {
        if startID == endID { return [startID] }
        var directed: [Int: [Int]] = [:]
        var undirected: [Int: [Int]] = [:]
        for r in roads {
            directed[r.fromID, default: []].append(r.toID)
            undirected[r.fromID, default: []].append(r.toID)
            undirected[r.toID, default: []].append(r.fromID)
        }
        func bfs(adj: [Int: [Int]]) -> [Int]? {
            var queue: [[Int]] = [[startID]]
            var visited: Set<Int> = [startID]
            while !queue.isEmpty {
                let path = queue.removeFirst()
                guard let curr = path.last else { continue }
                for nxt in adj[curr, default: []] {
                    if nxt == endID { return path + [nxt] }
                    if visited.insert(nxt).inserted {
                        queue.append(path + [nxt])
                    }
                }
            }
            return nil
        }
        return bfs(adj: directed) ?? bfs(adj: undirected) ?? [startID, endID]
    }

    func polyline(nodeIDs: [Int]) -> [CGPoint] {
        guard !nodeIDs.isEmpty else { return [] }
        if nodeIDs.count == 1 {
            return position(nodeID: nodeIDs[0]).map { [$0] } ?? []
        }
        var chain: [CGPoint] = []
        for i in 0..<(nodeIDs.count - 1) {
            let a = nodeIDs[i], b = nodeIDs[i + 1]
            if let road = roads.first(where: { $0.fromID == a && $0.toID == b }) {
                if chain.isEmpty { chain.append(contentsOf: road.points) }
                else { chain.append(contentsOf: road.points.dropFirst()) }
            } else if let rev = roads.first(where: { $0.fromID == b && $0.toID == a }) {
                let pts = Array(rev.points.reversed())
                if chain.isEmpty { chain.append(contentsOf: pts) }
                else { chain.append(contentsOf: pts.dropFirst()) }
            } else if let pa = position(nodeID: a), let pb = position(nodeID: b) {
                if chain.isEmpty { chain.append(pa) }
                chain.append(pb)
            }
        }
        return chain
    }

    func samplePathPoint(nodeIDs: [Int], progress: CGFloat) -> CGPoint {
        let clamped = max(0, min(1, progress))
        guard !nodeIDs.isEmpty else { return CGPoint(x: 640, y: 400) }
        if nodeIDs.count == 1 { return position(nodeID: nodeIDs[0]) ?? CGPoint(x: 640, y: 400) }
        let chain = polyline(nodeIDs: nodeIDs)
        guard chain.count >= 2 else { return position(nodeID: nodeIDs.last!) ?? CGPoint(x: 640, y: 400) }
        return Self.interpolate(polyline: chain, t: clamped)
    }

    /// Converts topology into a genuine `SceneDefinition` fed directly to `MeadowLoader`,
    /// `MeadowRoadMask`, `LivingWorld`, and `MeadowShadowRenderer` (real Metal PCF shadows,
    /// river/lake or floating sky archipelago, bridges, waterfalls, dense forests, ambient wildlife).
    func makeSceneDefinition() -> SceneDefinition {
        if let generatedMap {
            return SceneDefinition.generated(generatedMap)
        }
        let baseSeed: UInt64 = theme == .skyIsland ? 739141 : 482917
        let seed = baseSeed ^ (UInt64(totalStages) &* 2654435761) ^ (UInt64(teamCount) &* 40503) ^ boardSeed

        let props: [SceneDefinition.Prop] = nodes.map { node in
            SceneDefinition.Prop(
                asset: node.asset,
                x: node.position.x,
                y: node.position.y - 26,
                width: node.width,
                mirror: false,
                wind: 0,
                nodeID: node.id
            )
        }

        let sceneRoads: [SceneDefinition.Road] = roads.map { road in
            SceneDefinition.Road(
                from: road.fromID,
                to: road.toID,
                width: teamCount >= 3 ? 20 : 24,
                points: road.points.map { MapPoint(x: $0.x, y: $0.y) },
                sampled: true
            )
        }

        let discoveries: [SceneDefinition.Discovery] = nodes
            .filter { $0.role != .camp }
            .map { node in
                let kind: String
                switch node.role {
                case .finalBoss, .showdown: kind = "boss"
                case .wonder: kind = "reward"
                default: kind = "combat"
                }
                return SceneDefinition.Discovery(
                    x: node.position.x,
                    y: node.position.y,
                    title: node.title,
                    kind: kind,
                    nodeID: node.id
                )
            }

        let startNode = nodes.first(where: { $0.role == .camp }) ?? nodes.first
        let spawn = startNode.map { MapPoint(x: $0.position.x, y: $0.position.y) } ?? MapPoint(x: 160, y: 400)

        return SceneDefinition(
            seed: seed,
            props: props,
            roads: sceneRoads,
            discoveries: discoveries,
            textureBudgetMiB: 166.14,
            spawn: spawn,
            startNodeID: startNode?.id,
            mapHeight: 720,
            theme: theme
        )
    }

    func position(stage: Int, lane: Int) -> CGPoint {
        if stage >= totalStages, let finalNode = nodes.first(where: { $0.role == .finalBoss }) {
            return finalNode.position
        }
        if let hit = nodes.first(where: { $0.stage == stage && $0.lane == lane }) {
            return hit.position
        }
        return nodes.first(where: { $0.stage == stage })?.position ?? CGPoint(x: 640, y: 400)
    }

    func node(forStage stage: Int, lane: Int = 0) -> AutoChessWorldNode? {
        if stage >= totalStages, let finalNode = nodes.first(where: { $0.role == .finalBoss }) {
            return finalNode
        }
        return nodes.first(where: { $0.stage == stage && $0.lane == lane })
            ?? nodes.first(where: { $0.stage == stage })
    }

    /// Samples the exact road polyline between `fromStage` and `toStage` on `lane` so heroes walk along
    /// the real dirt/marble roads and across real bridges instead of cutting straight across grass or rivers.
    func sampleRoadPoint(fromStage: Int, toStage: Int, lane: Int, progress: CGFloat) -> CGPoint {
        let clamped = max(0, min(1, progress))
        if let road = roads.first(where: { $0.lane == lane && $0.fromStage == fromStage && $0.toStage == toStage })
            ?? roads.first(where: { $0.fromStage == fromStage && $0.toStage == toStage }) {
            return Self.interpolate(polyline: road.points, t: clamped)
        }
        // Fallback when jumping multiple stages: chain consecutive road segments along the lane
        if fromStage < toStage {
            var chain: [CGPoint] = []
            for s in fromStage..<toStage {
                if let seg = roads.first(where: { $0.lane == lane && $0.fromStage == s && $0.toStage == s + 1 })
                    ?? roads.first(where: { $0.fromStage == s && $0.toStage == s + 1 }) {
                    if chain.isEmpty { chain.append(contentsOf: seg.points) }
                    else { chain.append(contentsOf: seg.points.dropFirst()) }
                }
            }
            if chain.count >= 2 {
                return Self.interpolate(polyline: chain, t: clamped)
            }
        }
        let a = position(stage: fromStage, lane: lane)
        let b = position(stage: toStage, lane: lane)
        return CGPoint(x: a.x + (b.x - a.x) * clamped, y: a.y + (b.y - a.y) * clamped)
    }

    private static func interpolate(polyline: [CGPoint], t: CGFloat) -> CGPoint {
        guard polyline.count >= 2 else { return polyline.first ?? CGPoint(x: 640, y: 400) }
        var lengths: [CGFloat] = [0]
        var total: CGFloat = 0
        for i in 1..<polyline.count {
            total += hypot(polyline[i].x - polyline[i - 1].x, polyline[i].y - polyline[i - 1].y)
            lengths.append(total)
        }
        guard total > 0.01 else { return polyline[0] }
        let target = t * total
        for i in 1..<lengths.count where lengths[i] >= target {
            let segLen = max(0.001, lengths[i] - lengths[i - 1])
            let f = (target - lengths[i - 1]) / segLen
            let p0 = polyline[i - 1], p1 = polyline[i]
            return CGPoint(x: p0.x + (p1.x - p0.x) * f, y: p0.y + (p1.y - p0.y) * f)
        }
        return polyline.last!
    }
}

// MARK: - Real Metal + SpriteKit World Map Controller (Single Shared GPU Instance)

@MainActor
final class AutoChessWorldMapController: UIViewController {
    private var groundView: MTKView?
    private var voxelRenderer: AutoChessVoxelMapRenderer?
    private var loadedSignature = ""
    private var isMapPaused = false

    private let loadingBackdrop = UIView()
    private let loadingIndicator = UIActivityIndicatorView(style: .medium)
    private let loadingLabel = UILabel()

    var isReady: Bool { voxelRenderer != nil && loadingBackdrop.isHidden }

    override func loadView() {
        let root = UIView(frame: CGRect(origin: .zero, size: CGSize(width: 1280, height: 720)))
        root.backgroundColor = UIColor(red: 0.16, green: 0.25, blue: 0.14, alpha: 1)
        root.clipsToBounds = true
        root.isUserInteractionEnabled = false
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let device = MTLCreateSystemDefaultDevice() {
            let mtk = MTKView(frame: view.bounds, device: device)
            mtk.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            mtk.colorPixelFormat = .bgra8Unorm
            mtk.depthStencilPixelFormat = .invalid // Managed by AutoChessVoxelMapRenderer
            mtk.framebufferOnly = true
            mtk.enableSetNeedsDisplay = false
            mtk.isPaused = true
            mtk.preferredFramesPerSecond = 30
            mtk.contentScaleFactor = 1
            mtk.drawableSize = CGSize(width: 1280, height: 720)
            mtk.isUserInteractionEnabled = false
            view.addSubview(mtk)
            groundView = mtk

            if let vr = try? AutoChessVoxelMapRenderer(device: device) {
                vr.onReady = { [weak self] in
                    guard let self else { return }
                    self.loadingIndicator.stopAnimating()
                    UIView.animate(withDuration: 0.22) {
                        self.loadingBackdrop.alpha = 0
                    } completion: { _ in
                        self.loadingBackdrop.isHidden = true
                    }
                    self.groundView?.isPaused = self.isMapPaused
                }
                mtk.delegate = vr
                self.voxelRenderer = vr
            }
        }

        loadingBackdrop.frame = view.bounds
        loadingBackdrop.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        loadingBackdrop.backgroundColor = UIColor(red: 0.15, green: 0.23, blue: 0.14, alpha: 1)
        view.addSubview(loadingBackdrop)

        loadingIndicator.color = .white
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false
        loadingLabel.font = .systemFont(ofSize: 16, weight: .bold)
        loadingLabel.textColor = UIColor(white: 0.96, alpha: 0.92)
        loadingLabel.text = "正在雕琢 3D 体素大地图…"
        loadingLabel.translatesAutoresizingMaskIntoConstraints = false

        let stack = UIStackView(arrangedSubviews: [loadingIndicator, loadingLabel])
        stack.axis = .horizontal
        stack.spacing = 10
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        loadingBackdrop.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: loadingBackdrop.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: loadingBackdrop.centerYAnchor)
        ])
        loadingIndicator.startAnimating()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let canvas = CGSize(width: 1280, height: 720)
        if let mtk = groundView {
            mtk.frame = view.bounds
            mtk.contentScaleFactor = 1
            if mtk.drawableSize != canvas { mtk.drawableSize = canvas }
        }
    }

    func configure(topology: AutoChessWorldTopology, clearedStages: Int, currentStage: Int) {
        loadViewIfNeeded()
        let bgColor = topology.theme == .skyIsland
            ? UIColor(red: 0.44, green: 0.74, blue: 0.96, alpha: 1)
            : UIColor(red: 0.16, green: 0.25, blue: 0.14, alpha: 1)
        view.backgroundColor = bgColor
        loadingBackdrop.backgroundColor = bgColor

        let sig = "\(topology.signature):c\(clearedStages)"
        if loadedSignature == sig { return }
        loadedSignature = sig

        loadingBackdrop.isHidden = false
        loadingBackdrop.alpha = 1
        loadingIndicator.startAnimating()
        loadingLabel.text = topology.theme == .skyIsland ? "正在雕琢天空浮岛 3D 体素群岛…" : "正在雕琢林地秘境 3D 体素大地图…"
        voxelRenderer?.configure(topology: topology, clearedStages: clearedStages, async: true)
    }

    func updateHeroes(_ actors: [VoxelMapHeroActor]) {
        voxelRenderer?.updateHeroes(actors)
    }

    func updateCamera(_ camera: AutoChessVoxelCamera) {
        voxelRenderer?.updateCamera(camera)
    }

    func updateSelectedHeroes(_ ids: Set<String>) {
        voxelRenderer?.updateSelectedHeroes(ids)
    }

    func updateBeacons(_ beacons: [VoxelMapBeacon]) {
        voxelRenderer?.updateBeacons(beacons)
    }

    func setPaused(_ paused: Bool) {
        isMapPaused = paused
        voxelRenderer?.setPaused(paused)
        groundView?.isPaused = paused
    }

    func reset() {
        groundView?.isPaused = true
        voxelRenderer?.setPaused(true)
        loadedSignature = ""
        loadingBackdrop.isHidden = false
        loadingBackdrop.alpha = 1
    }

    /// Renders a single real GPU pure-Metal 3D Voxel frame offscreen (1280×720) for silent visual verification.
    static func renderOffscreenSnapshot(
        topology: AutoChessWorldTopology,
        clearedStages: Int = 0,
        currentStage: Int = 1,
        heroes: [VoxelMapHeroActor] = [],
        beacons: [VoxelMapBeacon] = [],
        camera: AutoChessVoxelCamera? = nil,
        completion: @escaping (UIImage?) -> Void
    ) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let vr = try? AutoChessVoxelMapRenderer(device: device) else {
            completion(nil)
            return
        }
        vr.configure(topology: topology, clearedStages: clearedStages, async: false)
        vr.updateHeroes(heroes)
        vr.updateBeacons(beacons)
        let img = try? vr.renderOffscreenSnapshot(width: 1280, height: 720, time: 1.6, camera: camera)
        completion(img)
    }
}

// MARK: - Dual-Window Safe Metal Map Host & GPU Live Mirror

private struct AutoChessMetalMapHost: UIViewControllerRepresentable {
    let controller: AutoChessWorldMapController
    let topology: AutoChessWorldTopology
    let clearedStages: Int
    let currentStage: Int
    let heroes: [VoxelMapHeroActor]
    let selectedHeroIDs: Set<String>
    let beacons: [VoxelMapBeacon]
    let camera: AutoChessVoxelCamera

    func makeUIViewController(context: Context) -> AutoChessMetalMapContainer {
        AutoChessMetalMapContainer()
    }

    func updateUIViewController(_ container: AutoChessMetalMapContainer, context: Context) {
        controller.configure(topology: topology, clearedStages: clearedStages, currentStage: currentStage)
        controller.updateHeroes(heroes)
        controller.updateSelectedHeroes(selectedHeroIDs)
        controller.updateBeacons(beacons)
        controller.updateCamera(camera)
        controller.setPaused(false)
        container.install(controller)
    }
}

private final class AutoChessMetalMapContainer: UIViewController {
    private weak var installed: AutoChessWorldMapController?

    override func loadView() {
        view = UIView(frame: CGRect(origin: .zero, size: CGSize(width: 1280, height: 720)))
        view.backgroundColor = .clear
        view.clipsToBounds = true
        view.isUserInteractionEnabled = false
    }

    func install(_ child: AutoChessWorldMapController) {
        guard installed !== child || child.parent !== self else { return }
        if let old = installed, old.parent === self {
            old.willMove(toParent: nil)
            old.view.removeFromSuperview()
            old.removeFromParent()
        }
        installed = child
        if child.parent != nil {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(child.view)
        child.didMove(toParent: self)
    }
}

private struct AutoChessMetalMapMirror: UIViewRepresentable {
    let controller: AutoChessWorldMapController

    func makeUIView(context: Context) -> AutoChessMetalMapMirrorView {
        let v = AutoChessMetalMapMirrorView()
        v.sourceController = controller
        return v
    }

    func updateUIView(_ view: AutoChessMetalMapMirrorView, context: Context) {
        view.sourceController = controller
    }

    static func dismantleUIView(_ view: AutoChessMetalMapMirrorView, coordinator: ()) {
        view.stop()
    }
}

private final class AutoChessMetalMapMirrorView: UIView {
    weak var sourceController: AutoChessWorldMapController?
    private var link: CADisplayLink?
    private var current: UIView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { stop(); return }
        guard link == nil else { return }
        let dl = CADisplayLink(target: AutoChessMapMirrorTarget(self), selector: #selector(AutoChessMapMirrorTarget.tick))
        #if targetEnvironment(macCatalyst)
        dl.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 20, preferred: 20)
        #else
        dl.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        #endif
        dl.add(to: .main, forMode: .common)
        link = dl
    }

    func stop() {
        link?.invalidate()
        link = nil
        current?.removeFromSuperview()
        current = nil
    }

    fileprivate func tick() {
        guard let source = sourceController?.view, source.window != nil else { return }
        guard let snap = source.snapshotView(afterScreenUpdates: false) else { return }
        snap.frame = bounds
        snap.isUserInteractionEnabled = false
        addSubview(snap)
        current?.removeFromSuperview()
        current = snap
    }
}

private final class AutoChessMapMirrorTarget: NSObject {
    weak var view: AutoChessMetalMapMirrorView?
    init(_ view: AutoChessMetalMapMirrorView) { self.view = view }
    @objc func tick() { view?.tick() }
}

// MARK: - Live Campaign Sandbox & Auto-March Overlays

/// Frame-rate-independent smooth 3D camera follower (avoids quantized SwiftUI `.task` stepping).
private final class AutoChessSmoothCameraTracker {
    var target: SIMD2<Float>?
    var distance: Float?
    var lastTime: TimeInterval?

    func step(desired: AutoChessVoxelCamera, now: Date) -> AutoChessVoxelCamera {
        let tNow = now.timeIntervalSinceReferenceDate
        let dt: Double
        if let prev = lastTime {
            dt = min(0.08, max(0.008, tNow - prev))
        } else {
            dt = 1.0 / 30.0
        }
        lastTime = tNow
        guard let curT = target, let curD = distance else {
            target = desired.target
            distance = desired.distance
            return desired
        }
        let alpha = Float(1.0 - exp(-dt * 4.5))
        let nextT = curT + (desired.target - curT) * alpha
        let nextD = curD + (desired.distance - curD) * alpha
        target = nextT
        distance = nextD
        return AutoChessVoxelCamera(target: nextT, distance: nextD)
    }
}

/// Reusable 3D voxel node emblem matching the storybook dungeon/meadow aesthetic (replaces mismatched emoji!).
struct StorybookMapNodeIcon: View {
    let kind: AutoChessMapNodeKind
    var size: CGFloat = 22

    static func glyph(for kind: AutoChessMapNodeKind) -> VoxelSpriteBaker.VoxelUIIconKind {
        switch kind {
        case .treasure: return .chestClosed
        case .forge: return .hammer
        case .caravan: return .minionEgg
        case .shrine: return .battery
        case .pavilion: return .blessing
        case .waystone: return .quizScroll
        case .battleGate: return .crossedSwords
        case .showdownGate: return .arenaBanner
        case .finalBoss: return .crown
        case .camp: return .star
        }
    }

    var body: some View {
        StorybookVoxelGlyph(kind: Self.glyph(for: kind), size: size)
    }
}

func autoChessNodeMicroRewardTag(_ kind: AutoChessMapNodeKind) -> (symbol: String, text: String, tint: Color)? {
    switch kind {
    case .treasure: return ("star.fill", "+2", MiniGamePalette.goldBright)
    case .forge: return ("hammer.fill", "+1", Color(red: 1.0, green: 0.66, blue: 0.30))
    case .caravan: return ("pawprint.fill", "+1", Color(red: 0.36, green: 0.88, blue: 0.65))
    case .shrine: return ("bolt.fill", "+1", StorybookUI.auroraCyan)
    case .pavilion: return ("sparkles", "祝福", Color(red: 0.82, green: 0.68, blue: 1.0))
    case .waystone: return ("questionmark.circle.fill", "特技", Color(red: 0.42, green: 0.90, blue: 0.94))
    case .battleGate: return ("flame.fill", "狂暴", Color(red: 1.0, green: 0.48, blue: 0.30))
    case .showdownGate, .finalBoss: return ("crown.fill", "2★", MiniGamePalette.goldBright)
    case .camp: return nil
    }
}

struct AutoChessWorldMapView: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    var teacherPreview: Bool = false
    var externalConnected: Bool = false
    /// Optional pre-rendered Metal world image used by silent offscreen visual audit snapshots.
    var staticBackdropOverride: UIImage? = nil

    @State private var camTracker = AutoChessSmoothCameraTracker()

    static func computeBeacons(
        autoChess: AutoChessCoordinator,
        elevationMap: AutoChessVoxelElevationMap,
        state: AutoChessState,
        now: Date
    ) -> [VoxelMapBeacon] {
        guard let board = state.mapBoard, !autoChess.marchActive else { return [] }
        var beacons: [VoxelMapBeacon] = []
        let isTeam = state.config.mode.isTeamMode
        func teamVec(_ idx: Int) -> SIMD4<Float> {
            guard isTeam else { return SIMD4(0.95, 0.80, 0.44, 1.0) }
            switch idx {
            case 0: return SIMD4(0.92, 0.48, 0.42, 1.0)
            case 1: return SIMD4(0.44, 0.70, 0.96, 1.0)
            default: return SIMD4(0.96, 0.80, 0.38, 1.0)
            }
        }
        // Subtle refined 3D ring under each team's currently visible tile (smooth glow rings drawn in SwiftUI overlay)
        for tIdx in board.teamProgress.keys.sorted() {
            let nid: Int? = {
                if let seq = autoChess.mapTurnSequence, seq.teamIndex == tIdx {
                    return seq.visibleNodeID(at: now)
                }
                return board.teamProgress[tIdx]?.currentNodeID
            }()
            if let nid, let wp = elevationMap.nodeWorldPoint(nodeID: nid) {
                beacons.append(VoxelMapBeacon(position: wp, color: teamVec(tIdx), scale: 0.30, showSparkles: false))
            }
        }
        if let seq = autoChess.mapTurnSequence {
            switch seq.phase {
            case .awaitingFork:
                let choiceCols: [SIMD4<Float>] = [
                    SIMD4(0.36, 0.86, 0.82, 1.0),
                    SIMD4(0.64, 0.62, 0.98, 1.0),
                    SIMD4(0.98, 0.74, 0.38, 1.0)
                ]
                for (idx, cid) in seq.awaitingForkNodeIDs.enumerated() {
                    if let wp = elevationMap.nodeWorldPoint(nodeID: cid) {
                        // scale 0.0 -> orbiting 3D sparkle stars only, while sleek alpha-blended ring renders in SwiftUI!
                        beacons.append(VoxelMapBeacon(position: wp, color: choiceCols[idx % choiceCols.count], scale: 0.0, showSparkles: true))
                    }
                }
            case .landingReveal:
                if let wp = elevationMap.nodeWorldPoint(nodeID: seq.landedNodeID) {
                    beacons.append(VoxelMapBeacon(position: wp, color: SIMD4(1.0, 0.88, 0.44, 1.0), scale: 0.0, showSparkles: true))
                }
            case .rollingDice, .hopping:
                break
            }
        } else if let forkTeam = board.teamProgress.values.first(where: { $0.pendingBranchChoices.count >= 2 }) {
            let choiceCols: [SIMD4<Float>] = [
                SIMD4(0.36, 0.86, 0.82, 1.0),
                SIMD4(0.64, 0.62, 0.98, 1.0),
                SIMD4(0.98, 0.74, 0.38, 1.0)
            ]
            for (idx, cid) in forkTeam.pendingBranchChoices.enumerated() {
                if let wp = elevationMap.nodeWorldPoint(nodeID: cid) {
                    beacons.append(VoxelMapBeacon(position: wp, color: choiceCols[idx % choiceCols.count], scale: 0.0, showSparkles: true))
                }
            }
        }
        return beacons
    }

    /// Single source of truth for both live rendering and offscreen visual audits (0.00px alignment).
    static func desiredCamera(
        autoChess: AutoChessCoordinator,
        topology: AutoChessWorldTopology,
        elevationMap: AutoChessVoxelElevationMap,
        state: AutoChessState,
        now: Date
    ) -> AutoChessVoxelCamera {
        let pan = autoChess.mapCameraPanOffset
        let centroid = elevationMap.mapCentroidXY()
        let userDist = max(58.0, min(156.0, autoChess.mapCameraDistance))

        if autoChess.mapCameraOverview {
            return AutoChessVoxelCamera(target: centroid, distance: max(userDist, AutoChessVoxelCamera.overviewDistance - 4.0))
        }

        if autoChess.marchActive {
            let elapsed = max(0, now.timeIntervalSince(autoChess.marchStartedAt))
            let p = min(1.0, elapsed / 1.65)
            let eased = p * p * (3.0 - 2.0 * p)
            let focusXY: SIMD2<Float> = {
                if let sanctum = topology.nodes.first(where: { $0.role == .showdown || $0.role == .finalBoss }),
                   let nw = elevationMap.nodeByID[sanctum.id] {
                    return nw.pos
                }
                return centroid
            }()
            let dist = AutoChessVoxelCamera.defaultCloseDistance
                + (AutoChessVoxelCamera.marchZoomDistance - AutoChessVoxelCamera.defaultCloseDistance) * Float(eased)
            return AutoChessVoxelCamera(target: focusXY, distance: dist)
        }

        // Strict 4-beat sequence camera tracking (no jumping ahead of the animation!)
        if let seq = autoChess.mapTurnSequence {
            switch seq.phase {
            case .rollingDice:
                if let sid = seq.pathNodeIDs.first, let nw = elevationMap.nodeByID[sid] {
                    return AutoChessVoxelCamera(target: nw.pos + SIMD2(0, 2.2) + pan, distance: userDist)
                }
            case .hopping:
                if seq.pathNodeIDs.count >= 2 {
                    let prog = seq.hopProgress(at: now)
                    let aID = seq.pathNodeIDs[prog.hopIndex]
                    let bID = seq.pathNodeIDs[min(seq.pathNodeIDs.count - 1, prog.hopIndex + 1)]
                    let segPts = elevationMap.roadPolylineWorldPoints(nodeIDs: [aID, bID], topology: topology)
                    let u = min(1.0, prog.hopLocalT / 0.84)
                    let eased = u * u * (3.0 - 2.0 * u)
                    if segPts.count >= 2 {
                        let exact = eased * Double(segPts.count - 1)
                        let i0 = min(segPts.count - 2, max(0, Int(floor(exact))))
                        let f = Float(exact - Double(i0))
                        let p = segPts[i0] + (segPts[i0 + 1] - segPts[i0]) * f
                        return AutoChessVoxelCamera(target: SIMD2(p.x, p.y) + pan, distance: userDist)
                    }
                }
            case .awaitingFork:
                var sum = SIMD2<Float>.zero
                var count: Float = 0
                if let fid = seq.pathNodeIDs.last, let cur = elevationMap.nodeByID[fid] {
                    sum += cur.pos; count += 1
                }
                for cid in seq.awaitingForkNodeIDs {
                    if let cn = elevationMap.nodeByID[cid] {
                        sum += cn.pos; count += 1
                    }
                }
                if count > 0 {
                    let forkDist = abs(userDist - AutoChessVoxelCamera.defaultCloseDistance) < 1.0
                        ? AutoChessVoxelCamera.forkDistance : userDist
                    return AutoChessVoxelCamera(target: (sum / count) + pan, distance: forkDist)
                }
            case .landingReveal:
                if let nw = elevationMap.nodeByID[seq.landedNodeID] {
                    return AutoChessVoxelCamera(target: nw.pos + SIMD2(0, 2.0) + pan, distance: userDist)
                }
            }
        }

        // Fork choice active (outside sequence, e.g. resumed save) -> frame fork + choices together!
        if let board = state.mapBoard,
           let forkTeam = board.teamProgress.values.first(where: { $0.pendingBranchChoices.count >= 2 }) {
            var sum = SIMD2<Float>.zero
            var count: Float = 0
            if let cur = elevationMap.nodeByID[forkTeam.currentNodeID] {
                sum += cur.pos; count += 1
            }
            for cid in forkTeam.pendingBranchChoices {
                if let cn = elevationMap.nodeByID[cid] {
                    sum += cn.pos; count += 1
                }
            }
            if count > 0 {
                let forkDist = abs(userDist - AutoChessVoxelCamera.defaultCloseDistance) < 1.0
                    ? AutoChessVoxelCamera.forkDistance : userDist
                return AutoChessVoxelCamera(target: (sum / count) + pan, distance: forkDist)
            }
        }

        // Idle: frame the active team's current node (spacious intimate diorama framing!).
        let activeLane: Int = {
            if let st = autoChess.selectedMapTeamIndex, state.mapBoard?.teamProgress[st] != nil { return st }
            if let wt = autoChess.mapWalkTeamIndex, state.mapBoard?.teamProgress[wt] != nil { return wt }
            if state.mapBoard?.teamProgress[autoChess.mapDiceTeamIndex] != nil { return autoChess.mapDiceTeamIndex }
            return 0
        }()
        if let nid = state.mapBoard?.teamProgress[activeLane]?.currentNodeID,
           let nw = elevationMap.nodeByID[nid] {
            return AutoChessVoxelCamera(target: nw.pos + SIMD2(0, 2.5) + pan, distance: userDist)
        }
        return AutoChessVoxelCamera(target: centroid + pan, distance: userDist)
    }

    var body: some View {
        if let eng = autoChess.engine {
            let state = eng.state
            let topology = AutoChessWorldTopology.build(config: state.config, board: state.mapBoard)
            let elevationMap = AutoChessVoxelElevationMap.cached(for: topology)

            TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                let now = ctx.date
                let desiredCam = Self.desiredCamera(
                    autoChess: autoChess,
                    topology: topology,
                    elevationMap: elevationMap,
                    state: state,
                    now: now
                )
                // Instant exact match for static audit frames; silky exponential damping for live auto-follow!
                let liveCam: AutoChessVoxelCamera = staticBackdropOverride != nil
                    ? desiredCam
                    : camTracker.step(desired: desiredCam, now: now)
                let _ = { autoChess.lastRenderedMapCamera = liveCam }()

                let selectedSet: Set<String> = {
                    var s = Set<String>()
                    if let sid = autoChess.selectedMapHeroID { s.insert(sid) }
                    return s
                }()

                let liveActors = AutoChessWorldSquadOverlay.computeHeroActors(
                    autoChess: autoChess,
                    topology: topology,
                    elevationMap: elevationMap,
                    state: state,
                    now: now
                )
                let liveBeacons = Self.computeBeacons(
                    autoChess: autoChess,
                    elevationMap: elevationMap,
                    state: state,
                    now: now
                )
                let activeTeamIdx: Int = {
                    if let seq = autoChess.mapTurnSequence { return seq.teamIndex }
                    if let st = autoChess.selectedMapTeamIndex, state.mapBoard?.teamProgress[st] != nil { return st }
                    return state.mapBoard?.activeTurnTeamIndex ?? 0
                }()
                let leadActorPos: CGPoint? = {
                    let lane = autoChess.mapTurnSequence?.teamIndex ?? activeTeamIdx
                    if let lead = liveActors.first(where: { actor in
                        state.heroes.first(where: { $0.id == actor.id })?.teamIndex == lane || !state.config.mode.isTeamMode
                    }) {
                        return liveCam.worldToScreen(lead.worldPosition + SIMD3(0, 0, lead.bobOffset + 4.4))
                    }
                    return nil
                }()

                ZStack {
                    // 1. REAL Pure-Metal 3D Voxel World Map with native 3D camera pan/zoom (zero SwiftUI stretching!)
                    if let staticImg = staticBackdropOverride {
                        Image(uiImage: staticImg)
                            .resizable()
                            .frame(width: 1280, height: 720)
                    } else if teacherPreview && externalConnected {
                        AutoChessMetalMapMirror(controller: autoChess.worldMapController)
                            .frame(width: 1280, height: 720)
                    } else {
                        AutoChessMetalMapHost(
                            controller: autoChess.worldMapController,
                            topology: topology,
                            clearedStages: state.clearedStages,
                            currentStage: state.currentStage,
                            heroes: liveActors,
                            selectedHeroIDs: selectedSet,
                            beacons: liveBeacons,
                            camera: liveCam
                        )
                        .frame(width: 1280, height: 720)
                    }

                    // 1b. Route guidance arrows (idle preview, bold fork arrows, solid walked + dashed upcoming + step shock rings)
                    if let board = state.mapBoard, !autoChess.marchActive {
                        AutoChessMapRouteOverlay(
                            board: board,
                            topology: topology,
                            elevationMap: elevationMap,
                            camera: liveCam,
                            sequence: autoChess.mapTurnSequence,
                            activeTeamIndex: activeTeamIdx,
                            isTeamMode: state.config.mode.isTeamMode,
                            now: now
                        )
                    }

                    // 1c. Color-coded landmark badges, pulsing fork medallions (`① 🎁 藏箱`) & hop step pips (`1..4`)
                    if let board = state.mapBoard, !autoChess.marchActive {
                        AutoChessExpeditionNodeBadges(
                            board: board,
                            elevationMap: elevationMap,
                            camera: liveCam,
                            sequence: autoChess.mapTurnSequence,
                            isTeamMode: state.config.mode.isTeamMode,
                            leadHeroScreenPos: leadActorPos,
                            now: now
                        )
                    }

                    // 2. Clean 3D-projected hero name pills (0.00px locked to Metal 3D voxel heroes!)
                    AutoChessWorldSquadOverlay(
                        actors: liveActors,
                        state: state,
                        camera: liveCam
                    )

                    // 3. Beat 1: Tumbling 3D Die Medallion (ZERO sentences!)
                    if !autoChess.marchActive, let seq = autoChess.mapTurnSequence {
                        switch seq.phase {
                        case .rollingDice(let start):
                            AutoChessDiceRollMedallion(
                                teamIndex: seq.teamIndex,
                                isTeamMode: state.config.mode.isTeamMode,
                                face: seq.face,
                                age: max(0, now.timeIntervalSince(start)),
                                fadeOut: 1.0
                            )
                            .position(x: 640, y: 182)
                        case .hopping(let start):
                            let hopAge = max(0, now.timeIntervalSince(start))
                            if hopAge < 0.36 {
                                AutoChessDiceRollMedallion(
                                    teamIndex: seq.teamIndex,
                                    isTeamMode: state.config.mode.isTeamMode,
                                    face: seq.face,
                                    age: 1.25,
                                    fadeOut: max(0, 1.0 - hopAge / 0.36)
                                )
                                .position(x: 640, y: 156 - CGFloat(hopAge * 52))
                            }
                        case .landingReveal(let start):
                            if let wp = elevationMap.nodeWorldPoint(nodeID: seq.landedNodeID) {
                                let sp = liveCam.worldToScreen(wp + SIMD3<Float>(0, 1.8, 5.2))
                                let cx = max(180, min(1100, sp.x))
                                let cy = max(124, min(500, sp.y - 54))
                                AutoChessLandingCallout(
                                    teamIndex: seq.teamIndex,
                                    isTeamMode: state.config.mode.isTeamMode,
                                    nodeKind: seq.landedNodeKind,
                                    rewardBadges: seq.rewardBadges,
                                    age: max(0, now.timeIntervalSince(start))
                                )
                                .position(x: cx, y: cy)
                            }
                        case .awaitingFork:
                            EmptyView()
                        }
                    }
                }
                .frame(width: 1280, height: 720)
                .clipped()
                .overlay(alignment: .top) {
                    VStack(spacing: 8) {
                        if let board = state.mapBoard, !autoChess.marchActive {
                            AutoChessExpeditionMilestoneStrip(engine: eng, board: board)
                                .padding(.top, 64)
                        }

                        if autoChess.marchActive {
                            HStack(spacing: 8) {
                                Image(systemName: "flag.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(MiniGamePalette.goldBright)
                                Text("\(state.currentStage)/\(state.config.totalStages)")
                                    .font(.system(size: 22, weight: .black, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(StorybookUI.parchmentTop)
                            }
                            .padding(.horizontal, 22).padding(.vertical, 8)
                            .background(StorybookUI.woodSurface, in: Capsule())
                            .overlay(Capsule().stroke(StorybookUI.bronzeRim, lineWidth: 2))
                            .overlay(Capsule().inset(by: 2.2).stroke(StorybookUI.innerHighlight, lineWidth: 0.7))
                            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                            .padding(.top, 78)
                            .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .allowsHitTesting(false)
                }
                .overlay(alignment: .bottom) {
                    if !autoChess.marchActive {
                        AutoChessHeroRosterStrip(engine: eng, catalog: autoChess.catalog, recentSlotLandings: autoChess.recentSlotLandings, now: now)
                            .padding(.horizontal, 12)
                            .padding(.bottom, 8)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }
}

/// Color-coded storybook landmark markers, pulsing 44pt fork medallions (`① 🎁 藏箱`), step pips (`1..4`), and team countdown pills.
private struct AutoChessExpeditionNodeBadges: View {
    let board: AutoChessMapBoard
    let elevationMap: AutoChessVoxelElevationMap
    let camera: AutoChessVoxelCamera
    let sequence: AutoChessMapTurnSequence?
    let isTeamMode: Bool
    let leadHeroScreenPos: CGPoint?
    let now: Date

    private func nodeAccent(_ kind: AutoChessMapNodeKind) -> Color {
        switch kind {
        case .treasure: return Color(red: 0.86, green: 0.58, blue: 0.12)
        case .forge: return Color(red: 0.78, green: 0.38, blue: 0.16)
        case .caravan: return Color(red: 0.16, green: 0.62, blue: 0.44)
        case .shrine: return Color(red: 0.12, green: 0.62, blue: 0.76)
        case .pavilion: return Color(red: 0.36, green: 0.38, blue: 0.78)
        case .waystone: return Color(red: 0.54, green: 0.30, blue: 0.78)
        case .battleGate: return Color(red: 0.76, green: 0.20, blue: 0.18)
        case .showdownGate, .finalBoss: return Color(red: 0.48, green: 0.18, blue: 0.64)
        case .camp: return StorybookUI.woodTop
        }
    }

    var body: some View {
        let time = now.timeIntervalSinceReferenceDate
        let pulse = 0.5 + 0.5 * sin(time * 2.8)
        let seqHidingFuture: Bool = {
            guard let seq = sequence else { return false }
            switch seq.phase {
            case .rollingDice, .hopping: return true
            case .awaitingFork, .landingReveal: return false
            }
        }()
        let allVisited: Set<Int> = {
            var set = Set(board.teamProgress.values.flatMap(\.visitedNodeIDs))
            if seqHidingFuture, let seq = sequence {
                set.remove(seq.landedNodeID)
                if seq.pathNodeIDs.count >= 2 {
                    for nid in seq.pathNodeIDs.dropFirst() {
                        if case .hopping = seq.phase {
                            let p = seq.hopProgress(at: now)
                            if let idx = seq.pathNodeIDs.firstIndex(of: nid), idx > p.hopIndex + (p.hopLocalT >= 0.84 ? 1 : 0) {
                                set.remove(nid)
                            }
                        } else {
                            set.remove(nid)
                        }
                    }
                }
            }
            return set
        }()
        let forkChoices: [Int] = {
            if let seq = sequence {
                if case .awaitingFork = seq.phase { return seq.awaitingForkNodeIDs }
                return []
            }
            return board.teamProgress.values.first(where: { $0.pendingBranchChoices.count >= 2 })?.pendingBranchChoices ?? []
        }()
        let nodeByID = Dictionary(uniqueKeysWithValues: board.nodes.map { ($0.id, $0) })
        let reachableNextIDs: Set<Int> = {
            guard !seqHidingFuture else { return [] }
            var next = Set<Int>()
            for prog in board.teamProgress.values {
                if let cur = nodeByID[prog.currentNodeID] {
                    next.formUnion(cur.nextIDs)
                }
            }
            return next
        }()
        let hopState: (path: [Int], hopIdx: Int, localT: Double, remaining: Int)? = {
            guard let seq = sequence, case .hopping = seq.phase, seq.pathNodeIDs.count >= 2 else { return nil }
            let p = seq.hopProgress(at: now)
            return (seq.pathNodeIDs, p.hopIndex, p.hopLocalT, p.remainingSteps)
        }()
        let choiceBadges = ["①", "②", "③"]
        let choiceTints: [Color] = [.teal, .indigo, .orange]

        ZStack {
            ForEach(board.nodes) { node in
                if let wp = elevationMap.nodeWorldPoint(nodeID: node.id) {
                    let pt = camera.worldToScreen(wp)
                    if pt.x >= -44 && pt.x <= 1324 && pt.y >= -44 && pt.y <= 764 {
                        let visited = allVisited.contains(node.id)
                        let isReachable = !visited && reachableNextIDs.contains(node.id)
                        let forkIdx = forkChoices.firstIndex(of: node.id)
                        let hopStepNum: Int? = {
                            guard let hs = hopState, let idx = hs.path.firstIndex(of: node.id), idx >= 1 else { return nil }
                            return idx
                        }()

                        if let forkIdx {
                            let tint = choiceTints[forkIdx % choiceTints.count]
                            let num = forkIdx < choiceBadges.count ? choiceBadges[forkIdx] : "•"
                            let badgePt = camera.worldToScreen(wp + SIMD3<Float>(0, 2.35, 3.8))
                            let cue = autoChessNodeMicroRewardTag(node.kind)
                            VStack(spacing: 3) {
                                ZStack {
                                    Circle()
                                        .stroke(MiniGamePalette.goldBright.opacity(0.65 + 0.35 * pulse), lineWidth: 3)
                                        .frame(width: 54 + CGFloat(pulse * 8), height: 54 + CGFloat(pulse * 8))
                                    Circle()
                                        .fill(LinearGradient(colors: [tint.opacity(0.96), StorybookUI.woodBottom.opacity(0.95)], startPoint: .top, endPoint: .bottom))
                                        .frame(width: 48, height: 48)
                                        .overlay(Circle().stroke(MiniGamePalette.goldBright, lineWidth: 2.3))
                                        .shadow(color: .black.opacity(0.48), radius: 6, y: 2)
                                    StorybookMapNodeIcon(kind: node.kind, size: 30)
                                    Text(num)
                                        .font(.system(size: 12, weight: .black, design: .rounded))
                                        .foregroundStyle(StorybookUI.ink)
                                        .frame(width: 19, height: 19)
                                        .background(MiniGamePalette.goldBright, in: Circle())
                                        .overlay(Circle().stroke(.white, lineWidth: 1))
                                        .offset(x: -18, y: -17)
                                }
                                if let cue {
                                    HStack(spacing: 2.5) {
                                        Image(systemName: cue.symbol)
                                            .font(.system(size: 9.5, weight: .black))
                                            .foregroundStyle(cue.tint)
                                        Text(cue.text)
                                            .font(.system(size: 10.5, weight: .black, design: .rounded))
                                            .foregroundStyle(.white)
                                    }
                                    .padding(.horizontal, 6.5).padding(.vertical, 2)
                                    .background(StorybookUI.woodSurface, in: Capsule())
                                    .overlay(Capsule().stroke(cue.tint.opacity(0.85), lineWidth: 1))
                                    .shadow(color: .black.opacity(0.42), radius: 3, y: 1)
                                }
                            }
                            .position(x: badgePt.x, y: max(100, min(574, badgePt.y)))
                        } else if let stepNum = hopStepNum, let hs = hopState {
                            let passed = stepNum <= hs.hopIdx + (hs.localT >= 0.84 ? 1 : 0)
                            let isCurrentTarget = stepNum == hs.hopIdx + 1 && !passed
                            let badgePt = camera.worldToScreen(wp + SIMD3<Float>(0, 2.2, 4.0))
                            ZStack {
                                if isCurrentTarget {
                                    Circle()
                                        .stroke(MiniGamePalette.goldBright.opacity(0.85), lineWidth: 2.8)
                                        .frame(width: 34 + CGFloat(pulse * 8), height: 34 + CGFloat(pulse * 8))
                                }
                                Circle()
                                    .fill(passed ? Color(red: 0.16, green: 0.72, blue: 0.36) : StorybookUI.woodTop)
                                    .frame(width: 28, height: 28)
                                    .overlay(Circle().stroke(passed ? Color.white : MiniGamePalette.goldBright, lineWidth: 2))
                                    .shadow(color: .black.opacity(0.4), radius: 4, y: 1.5)
                                if passed {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 12, weight: .black))
                                        .foregroundStyle(.white)
                                } else {
                                    Text("\(stepNum)")
                                        .font(.system(size: 13.5, weight: .black, design: .rounded))
                                        .foregroundStyle(MiniGamePalette.goldBright)
                                }
                            }
                            .position(x: badgePt.x, y: max(84, min(585, badgePt.y)))
                        } else if node.kind != .camp {
                            let isSanctum = node.kind == .showdownGate || node.kind == .finalBoss
                            let isOutpost = node.kind == .battleGate
                            let liftZ: Float = isSanctum ? 6.2 : (isOutpost ? 5.2 : 3.6)
                            let badgePt = camera.worldToScreen(wp + SIMD3<Float>(0, 2.35, liftZ))
                            let topFade = max(0.0, min(1.0, (badgePt.y - 68.0) / 18.0))
                            let botFade = max(0.0, min(1.0, (612.0 - badgePt.y) / 16.0))
                            let sideFade = max(0.0, min(1.0, min(badgePt.x - 16.0, 1264.0 - badgePt.x) / 14.0))
                            let edgeOpacity = topFade * botFade * sideFade
                            if edgeOpacity > 0.02 {
                                ZStack {
                                    if isReachable {
                                        Circle()
                                            .stroke(MiniGamePalette.goldBright.opacity(0.42 + 0.45 * pulse), lineWidth: 2.2)
                                            .frame(width: 36 + CGFloat(pulse * 7), height: 36 + CGFloat(pulse * 7))
                                    }
                                    Group {
                                        if visited {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11.5, weight: .black))
                                                .foregroundStyle(StorybookUI.parchmentTop.opacity(0.76))
                                        } else {
                                            StorybookMapNodeIcon(kind: node.kind, size: 22)
                                        }
                                    }
                                    .frame(width: 32, height: 32)
                                    .background(
                                        visited ? StorybookUI.woodBottom.opacity(0.56) : nodeAccent(node.kind).opacity(0.92),
                                        in: Circle()
                                    )
                                    .overlay(
                                        Circle().stroke(
                                            visited ? Color.white.opacity(0.28) : (isReachable ? MiniGamePalette.goldBright : StorybookUI.bronzeRim),
                                            lineWidth: isReachable ? 2.0 : 1.6
                                        )
                                    )
                                    .shadow(color: .black.opacity(0.40), radius: 4, y: 1.5)
                                }
                                .opacity(Double(edgeOpacity))
                                .position(x: badgePt.x, y: badgePt.y)
                            }
                        }
                    }
                }
            }

            // Floating step-countdown bubble directly above lead hopping hero!
            if let hs = hopState, let pos = leadHeroScreenPos, hs.remaining > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.forward.circle.fill")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(MiniGamePalette.goldBright)
                    Text("\(hs.remaining)")
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10).padding(.vertical, 3.5)
                .background(StorybookUI.woodSurface, in: Capsule())
                .overlay(Capsule().stroke(MiniGamePalette.goldBright, lineWidth: 1.8))
                .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
                .scaleEffect(1.0 + 0.08 * CGFloat(pulse))
                .position(x: max(60, min(1220, pos.x)), y: max(108, min(540, pos.y - 42)))
            }

            // Floating `[Team Crest] 剩 N 步` pill above team waiting at a fork!
            if !forkChoices.isEmpty {
                let forkInfo: (teamIdx: Int, nodeID: Int, rem: Int)? = {
                    if let seq = sequence, case .awaitingFork = seq.phase, let nid = seq.pathNodeIDs.last {
                        return (seq.teamIndex, nid, max(1, seq.remainingStepsAtFork))
                    }
                    if let ft = board.teamProgress.values.first(where: { $0.pendingBranchChoices.count >= 2 }) {
                        return (ft.teamIndex, ft.currentNodeID, max(1, ft.remainingStepsAfterFork))
                    }
                    return nil
                }()
                if let info = forkInfo, let wp = elevationMap.nodeWorldPoint(nodeID: info.nodeID) {
                    let pt = camera.worldToScreen(wp + SIMD3<Float>(0, 0, 4.4))
                    HStack(spacing: 5) {
                        if isTeamMode { StorybookTeamCrest(teamIndex: info.teamIdx, size: 15) }
                        Image(systemName: "arrow.forward.circle.fill")
                            .font(.system(size: 12.5, weight: .black))
                            .foregroundStyle(MiniGamePalette.goldBright)
                        Text("\(info.rem)")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 11).padding(.vertical, 4.5)
                    .background(StorybookUI.woodSurface, in: Capsule())
                    .overlay(Capsule().stroke(MiniGamePalette.goldBright, lineWidth: 1.8))
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
                    .position(x: max(90, min(1190, pt.x)), y: max(108, min(560, pt.y)))
                }
            }
        }
        .frame(width: 1280, height: 720)
        .allowsHitTesting(false)
    }
}

/// Compact icon-first top strip: shared battle countdown (`⚔️ 开战 X/Y ••••`) & per-team rolls (`🎲 N`) + 4-pip milestone (`🏅 ••••`).
private struct AutoChessExpeditionMilestoneStrip: View {
    let engine: AutoChessEngine
    let board: AutoChessMapBoard

    var body: some View {
        let rollsNow = board.rollsInCurrentCycle
        let rollsGoal = max(1, board.rollsToTriggerBattle)
        let battleReady = board.readyForBattle

        HStack(spacing: 8) {
            // Shared Combined Roll Counter -> Triggers All-Team Battle!
            HStack(spacing: 6) {
                if battleReady {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(StorybookUI.ink)
                } else {
                    StorybookVoxelGlyph(kind: .crossedSwords, size: 17)
                }
                Text(battleReady ? "GO!" : "\(rollsNow)/\(rollsGoal)")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(battleReady ? StorybookUI.ink : StorybookUI.parchmentTop)
                HStack(spacing: 3) {
                    ForEach(0..<rollsGoal, id: \.self) { idx in
                        Circle()
                            .fill(idx < rollsNow
                                  ? (battleReady ? StorybookUI.ink : Color(red: 0.98, green: 0.56, blue: 0.22))
                                  : Color.white.opacity(0.24))
                            .frame(width: 6.5, height: 6.5)
                    }
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 5)
            .background {
                if battleReady {
                    Capsule().fill(Color(red: 0.98, green: 0.80, blue: 0.28))
                } else {
                    Capsule().fill(StorybookUI.woodSurface)
                }
            }
            .overlay(Capsule().stroke(battleReady ? Color.white : StorybookUI.bronzeRim, lineWidth: 1.4))
            .shadow(color: .black.opacity(0.32), radius: 5, y: 2)

            // Per-Team Remaining Rolls (`🎲 N`) + 4-Pip Milestone Meter (`🏅 ••••`)
            ForEach(engine.activeTeamIndices, id: \.self) { tIdx in
                if let prog = board.teamProgress[tIdx] {
                    let isTeam = engine.state.config.mode.isTeamMode
                    let isActiveTurn = isTeam && board.activeTurnTeamIndex == tIdx && !battleReady
                    let tint = isTeam ? AutoChessTeamTheme.color(for: tIdx) : StorybookUI.bronzeRim
                    let stepsIntoMilestone = prog.totalSteps % 4
                    HStack(spacing: 7) {
                        if isActiveTurn {
                            Circle()
                                .fill(MiniGamePalette.goldBright)
                                .frame(width: 6.5, height: 6.5)
                                .shadow(color: MiniGamePalette.goldBright, radius: 4)
                        }
                        if isTeam {
                            StorybookTeamCrest(teamIndex: tIdx, size: 13)
                        } else {
                            Circle().fill(tint).frame(width: 8, height: 8)
                        }
                        HStack(spacing: 3) {
                            Image(systemName: "die.face.3.fill")
                                .font(.system(size: 12.5, weight: .bold))
                            Text("\(prog.actionPoints)")
                                .font(.system(size: 11.5, weight: .black, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundStyle(prog.actionPoints > 0 ? Color(red: 0.48, green: 0.94, blue: 0.72) : Color.white.opacity(0.45))

                        HStack(spacing: 3) {
                            Image(systemName: "rosette")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(MiniGamePalette.goldBright)
                            ForEach(0..<4, id: \.self) { dot in
                                Circle()
                                    .fill(dot < stepsIntoMilestone ? MiniGamePalette.goldBright : Color.white.opacity(0.24))
                                    .frame(width: 5.5, height: 5.5)
                            }
                        }
                        if prog.pendingOpeningMorale {
                            Image(systemName: "flame.fill").font(.system(size: 10.5)).foregroundStyle(.orange)
                        }
                        if prog.pendingOpeningFreeze {
                            Image(systemName: "snowflake").font(.system(size: 10.5)).foregroundStyle(StorybookUI.auroraCyan)
                        }
                        if prog.pendingOpeningBonusMob {
                            Image(systemName: "tornado").font(.system(size: 10.5)).foregroundStyle(Color(red: 0.86, green: 0.66, blue: 1.0))
                        }
                    }
                    .padding(.horizontal, 11).padding(.vertical, 5)
                    .background(StorybookUI.woodSurface, in: Capsule())
                    .overlay(Capsule().stroke(isActiveTurn ? MiniGamePalette.goldBright : (prog.actionPoints > 0 ? tint.opacity(0.95) : StorybookUI.bronzeSoft), lineWidth: isActiveTurn ? 2.1 : 1.3))
                    .shadow(color: isActiveTurn ? MiniGamePalette.goldBright.opacity(0.35) : .black.opacity(0.32), radius: isActiveTurn ? 7 : 5, y: 2)
                }
            }
        }
    }
}

/// Beat 1: Centered tumbling storybook die medallion (`1..4` cycle -> golden lock burst, ZERO sentences!).
private struct AutoChessDiceRollMedallion: View {
    let teamIndex: Int
    let isTeamMode: Bool
    let face: AutoChessDiceFace
    let age: TimeInterval
    let fadeOut: Double

    var body: some View {
        let locked = age >= 0.68
        let displayNum: Int = locked ? face.dieNumber : (Int(age * 9.0) % 4) + 1
        let tColor = isTeamMode ? AutoChessTeamTheme.color(for: teamIndex) : GameTheme.primary
        let spinDeg: Double = locked ? 0 : sin(age * 16.0) * 14.0
        let lockPop: CGFloat = locked ? (1.0 + CGFloat(max(0, 1.0 - (age - 0.68) / 0.30)) * 0.24) : 1.0

        ZStack {
            if locked {
                Circle()
                    .fill(RadialGradient(colors: [MiniGamePalette.goldBright.opacity(0.62), .clear], center: .center, startRadius: 10, endRadius: 68))
                    .frame(width: 136, height: 136)
            }
            HStack(spacing: 12) {
                if isTeamMode {
                    StorybookTeamCrest(teamIndex: teamIndex, size: 28)
                }
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [StorybookUI.parchmentTop, Color(red: 0.92, green: 0.84, blue: 0.66)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 66, height: 66)
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(locked ? MiniGamePalette.goldBright : tColor, lineWidth: 3.2))
                        .shadow(color: .black.opacity(0.45), radius: 8, y: 4)
                    Text("\(displayNum)")
                        .font(.system(size: 36, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(locked ? StorybookUI.ink : tColor)
                }
                .rotationEffect(.degrees(spinDeg))
                .rotation3DEffect(.degrees(locked ? 0 : age * 380), axis: (x: 0.35, y: 1.0, z: 0.1), perspective: 0.5)

                if locked, let tag = face.specialTag {
                    Text(tag)
                        .font(.system(size: 18, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(tColor, in: Capsule())
                        .overlay(Capsule().stroke(MiniGamePalette.goldBright, lineWidth: 1.6))
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(StorybookUI.woodSurface, in: Capsule())
            .overlay(Capsule().stroke(locked ? MiniGamePalette.goldBright : StorybookUI.bronzeRim, lineWidth: 2.2))
            .shadow(color: .black.opacity(0.55), radius: 14, y: 6)
        }
        .scaleEffect(lockPop)
        .opacity(fadeOut)
        .allowsHitTesting(false)
    }
}

/// Beat 4: Zero-prose landing callout floating right above the arrived building with compact icon+value chips.
private struct AutoChessLandingCallout: View {
    let teamIndex: Int
    let isTeamMode: Bool
    let nodeKind: AutoChessMapNodeKind
    let rewardBadges: [AutoChessMapRewardBadge]
    let age: TimeInterval

    var body: some View {
        let pop: CGFloat = age < 0.34 ? (0.80 + CGFloat(age / 0.34) * 0.22) : 1.0
        let alpha: Double = age > 2.85 ? max(0, 1.0 - (age - 2.85) / 0.55) : 1.0
        HStack(spacing: 6) {
            if isTeamMode { StorybookTeamCrest(teamIndex: teamIndex, size: 16) }
            StorybookMapNodeIcon(kind: nodeKind, size: 26)
            ForEach(Array(rewardBadges.prefix(4).enumerated()), id: \.offset) { _, b in
                let c = Color(red: Double((b.tintHex >> 16) & 0xFF) / 255, green: Double((b.tintHex >> 8) & 0xFF) / 255, blue: Double(b.tintHex & 0xFF) / 255)
                HStack(spacing: 3) {
                    Image(systemName: b.symbol).font(.system(size: 11.5, weight: .black)).foregroundStyle(c)
                    Text(b.label).font(.system(size: 12.5, weight: .black, design: .rounded)).foregroundStyle(.white)
                }
                .padding(.horizontal, 7).padding(.vertical, 3.5)
                .background(Color.black.opacity(0.45), in: Capsule())
                .overlay(Capsule().stroke(c.opacity(0.85), lineWidth: 1))
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(StorybookUI.woodSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MiniGamePalette.goldBright, lineWidth: 1.9))
        .shadow(color: .black.opacity(0.5), radius: 10, y: 4)
        .scaleEffect(pop)
        .opacity(alpha)
        .allowsHitTesting(false)
    }
}

/// Renders the Auto-Chess heroes (and their leading star minion) cleanly around the active landmark
/// or marching in staggered RPG column formation along the sampled road — ZERO overlapping sprites or labels!
struct AutoChessWorldSquadOverlay: View {
    let actors: [VoxelMapHeroActor]
    let state: AutoChessState
    let camera: AutoChessVoxelCamera

    static func computeHeroActors(
        autoChess: AutoChessCoordinator,
        topology: AutoChessWorldTopology,
        elevationMap: AutoChessVoxelElevationMap,
        state: AutoChessState,
        now: Date
    ) -> [VoxelMapHeroActor] {
        let time = now.timeIntervalSinceReferenceDate
        let isTeam = state.config.mode.isTeamMode
        var grouped: [Int: [(globalIndex: Int, hero: AutoChessHero)]] = [:]
        for (idx, h) in state.heroes.enumerated() {
            let lane = isTeam ? h.teamIndex : 0
            grouped[lane, default: []].append((idx, h))
        }
        var actors: [VoxelMapHeroActor] = []
        actors.reserveCapacity(state.heroes.count)
        for lane in grouped.keys.sorted() {
            let laneHeroes = grouped[lane] ?? []
            for (localIdx, entry) in laneHeroes.enumerated() {
                let (wPos, facing, bob, isWalking) = heroTransform(
                    autoChess: autoChess,
                    topology: topology,
                    elevationMap: elevationMap,
                    state: state,
                    localIndex: localIdx,
                    laneCount: laneHeroes.count,
                    lane: lane,
                    globalIndex: entry.globalIndex,
                    now: now,
                    time: time
                )
                let style = VoxelHeroStyle.from(hero: entry.hero, index: entry.globalIndex, isTeamMode: isTeam)
                let scale: Float = laneHeroes.count >= 5 ? 0.112 : 0.125
                actors.append(VoxelMapHeroActor(
                    id: entry.hero.id,
                    style: style,
                    worldPosition: wPos,
                    facingAngle: facing,
                    bobOffset: bob,
                    scale: scale,
                    teamColorHex: style.bodyHex,
                    isWalking: isWalking,
                    animPhase: Float(entry.globalIndex) * 1.13
                ))
            }
        }
        return actors
    }

    var body: some View {
        let isTeam = state.config.mode.isTeamMode
        ZStack {
            ForEach(Array(state.heroes.enumerated()), id: \.element.id) { idx, hero in
                if let actor = actors.first(where: { $0.id == hero.id }) {
                    let pos = camera.worldToScreen(actor.worldPosition + SIMD3<Float>(0, 0, actor.bobOffset * 0.65))
                    if pos.x >= -40 && pos.x <= 1320 && pos.y >= -40 && pos.y <= 760 {
                        let lane = isTeam ? hero.teamIndex : 0
                        let teamColor = isTeam
                            ? AutoChessTeamTheme.color(for: lane)
                            : MiniGamePalette.side(idx)
                        Text(hero.star >= 4 ? "★\(hero.name)" : hero.name)
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).padding(.vertical, 1.5)
                            .background(Color.black.opacity(0.76), in: Capsule())
                            .overlay(Capsule().stroke(hero.star >= 5 ? Color.yellow : teamColor.opacity(0.90), lineWidth: 1.1))
                            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                            .position(x: pos.x, y: pos.y + 10)
                            .zIndex(Double(pos.y))
                    }
                }
            }
        }
        .frame(width: 1280, height: 720)
        .allowsHitTesting(false)
    }

    private static func heroTransform(
        autoChess: AutoChessCoordinator,
        topology: AutoChessWorldTopology,
        elevationMap: AutoChessVoxelElevationMap,
        state: AutoChessState,
        localIndex: Int,
        laneCount: Int,
        lane: Int,
        globalIndex: Int,
        now: Date,
        time: Double
    ) -> (world: SIMD3<Float>, facing: Float, bob: Float, isWalking: Bool) {
        func partyFormation(nodeID: Int, bounce: Float, isMoving: Bool) -> (world: SIMD3<Float>, facing: Float, bob: Float, isWalking: Bool) {
            let base: SIMD3<Float> = elevationMap.nodeWorldPoint(nodeID: nodeID)
                ?? elevationMap.worldPoint(forLogical: topology.position(stage: max(0, state.clearedStages), lane: lane))
            let perRow = min(laneCount, laneCount <= 3 ? laneCount : (laneCount == 4 ? 2 : 3))
            let row = localIndex / max(1, perRow)
            let col = localIndex % max(1, perRow)
            let colsInRow = min(perRow, laneCount - row * perRow)
            let spacingX: Float = laneCount <= 4 ? 2.6 : 2.2
            let spacingY: Float = 2.0
            let offsetX = (Float(col) - Float(colsInRow - 1) * 0.5) * spacingX
            let offsetY: Float = -0.3 - Float(row) * spacingY
            let sway = Float(sin(time * 1.4 + Double(globalIndex)) * 0.12)
            let wx = base.x + offsetX + sway
            let wy = base.y + offsetY
            let wz = elevationMap.isSky ? base.z : elevationMap.sampleHeight(wx, wy)
            return (SIMD3(wx, wy, wz), Float(sin(time * 0.7 + Double(globalIndex)) * 0.14), bounce, isMoving)
        }

        // Strict 4-beat movement choreography — gentle storybook walking pace, zero teleporting!
        if !autoChess.marchActive, let seq = autoChess.mapTurnSequence, seq.teamIndex == lane {
            switch seq.phase {
            case .rollingDice:
                let startID = seq.pathNodeIDs.first ?? seq.landedNodeID
                let bob = Float(max(0, sin(time * 3.0 + Double(globalIndex))) * 0.10)
                return partyFormation(nodeID: startID, bounce: bob, isMoving: false)

            case .hopping(let start):
                if seq.pathNodeIDs.count >= 2 {
                    let hops = seq.pathNodeIDs.count - 1
                    let stagger = Double(localIndex) * 0.08
                    let elapsed = max(0, now.timeIntervalSince(start) - stagger)
                    let hopDur = AutoChessMapTurnSequence.hopDuration
                    let clamped = min(Double(hops) * hopDur - 0.0001, max(0, elapsed))
                    let h = min(hops - 1, max(0, Int(floor(clamped / hopDur))))
                    let u = min(1.0, max(0.0, (clamped - Double(h) * hopDur) / hopDur))
                    let aID = seq.pathNodeIDs[h]
                    let bID = seq.pathNodeIDs[h + 1]
                    let segPts = elevationMap.roadPolylineWorldPoints(nodeIDs: [aID, bID], topology: topology)
                    if segPts.count >= 2 {
                        let moveFrac = 0.84
                        let airT = min(1.0, u / moveFrac)
                        let eased = airT * airT * (3.0 - 2.0 * airT)
                        func sampleSeg(_ t: Double) -> SIMD3<Float> {
                            let exact = t * Double(segPts.count - 1)
                            let i0 = min(segPts.count - 2, max(0, Int(floor(exact))))
                            let f = Float(exact - Double(i0))
                            return segPts[i0] + (segPts[i0 + 1] - segPts[i0]) * f
                        }
                        let roadPt = sampleSeg(eased)
                        let aheadPt = sampleSeg(min(1.0, eased + 0.08))
                        let dx = aheadPt.x - roadPt.x
                        let dy = aheadPt.y - roadPt.y
                        let len = max(0.01, hypot(dx, dy))
                        let sideX = -dy / len, sideY = dx / len
                        let lateral: Float = (localIndex % 2 == 0 ? -1 : 1) * (laneCount > 1 ? 0.95 : 0)
                        let bob: Float = u < moveFrac
                            ? Float(abs(sin(airT * .pi * 3.0)) * 0.28 + sin(airT * .pi) * 0.34)
                            : Float(sin(((u - moveFrac) / (1.0 - moveFrac)) * .pi) * 0.12)
                        let facing: Float = len > 0.01 ? (atan2(dy, dx) + Float.pi * 0.5) : 0
                        return (SIMD3(roadPt.x + sideX * lateral, roadPt.y + sideY * lateral, roadPt.z), facing, bob, u < moveFrac)
                    }
                }

            case .awaitingFork:
                let forkID = seq.pathNodeIDs.last ?? seq.landedNodeID
                let bob = Float(abs(sin(time * 2.8 + Double(globalIndex))) * 0.10)
                return partyFormation(nodeID: forkID, bounce: bob, isMoving: false)

            case .landingReveal(let start):
                let age = max(0, now.timeIntervalSince(start))
                let celeb: Float = age < 0.76 ? Float(abs(sin((age / 0.38) * .pi)) * 0.46) : Float(max(0, sin(time * 2.0 + Double(globalIndex))) * 0.08)
                return partyFormation(nodeID: seq.landedNodeID, bounce: celeb, isMoving: false)
            }
        }

        // Cozy party formation in world units right inside the node plateau terrace!
        let curID = state.mapBoard?.teamProgress[lane]?.currentNodeID ?? 0
        let rallyHop: Float = autoChess.marchActive
            ? Float(abs(sin(time * 5.0 + Double(globalIndex))) * 0.18)
            : Float(max(0, sin(time * 2.0 + Double(globalIndex))) * 0.08)
        return partyFormation(nodeID: curID, bounce: rallyHop, isMoving: autoChess.marchActive)
    }
}

/// Visual road guidance overlay: idle next-step previews, bold animated fork arrows, and walked/upcoming hop trails.
private struct AutoChessMapRouteOverlay: View {
    let board: AutoChessMapBoard
    let topology: AutoChessWorldTopology
    let elevationMap: AutoChessVoxelElevationMap
    let camera: AutoChessVoxelCamera
    let sequence: AutoChessMapTurnSequence?
    let activeTeamIndex: Int
    let isTeamMode: Bool
    let now: Date

    private func drawArrowHead(ctx: inout GraphicsContext, tip: CGPoint, prev: CGPoint, color: Color, size: CGFloat) {
        let dx = tip.x - prev.x, dy = tip.y - prev.y
        let len = hypot(dx, dy)
        guard len > 1.0 else { return }
        let ux = dx / len, uy = dy / len
        let px = -uy, py = ux
        let base = CGPoint(x: tip.x - ux * size, y: tip.y - uy * size)
        var tri = Path()
        tri.move(to: tip)
        tri.addLine(to: CGPoint(x: base.x + px * size * 0.58, y: base.y + py * size * 0.58))
        tri.addLine(to: CGPoint(x: base.x - px * size * 0.58, y: base.y - py * size * 0.58))
        tri.closeSubpath()
        ctx.fill(tri, with: .color(color))
    }

    var body: some View {
        let time = now.timeIntervalSinceReferenceDate
        let choiceColors: [Color] = [.teal, .indigo, .orange]

        Canvas { ctx, _ in
            // Case 1: Fork choice active -> BOLD glowing animated curved arrows to ① ② ③
            let forkPair: (fromID: Int, choices: [Int])? = {
                if let seq = sequence {
                    if case .awaitingFork = seq.phase, let fid = seq.pathNodeIDs.last, !seq.awaitingForkNodeIDs.isEmpty {
                        return (fid, seq.awaitingForkNodeIDs)
                    }
                    return nil
                }
                if let ft = board.teamProgress.values.first(where: { $0.pendingBranchChoices.count >= 2 }) {
                    return (ft.currentNodeID, ft.pendingBranchChoices)
                }
                return nil
            }()

            if let fp = forkPair {
                for (idx, cid) in fp.choices.enumerated() {
                    let wp = elevationMap.roadPolylineWorldPoints(nodeIDs: [fp.fromID, cid], topology: topology)
                    let pts = wp.map { camera.worldToScreen($0) }
                    guard pts.count >= 2 else { continue }
                    var p = Path()
                    p.move(to: pts[0])
                    for q in pts.dropFirst() { p.addLine(to: q) }
                    let c = choiceColors[idx % choiceColors.count]
                    let dashOff = -CGFloat((time * 14.0).truncatingRemainder(dividingBy: 26))
                    ctx.stroke(p, with: .color(c.opacity(0.32)), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
                    ctx.stroke(p, with: .color(Color.black.opacity(0.55)), style: StrokeStyle(lineWidth: 7.5, lineCap: .round, lineJoin: .round, dash: [11, 8], dashPhase: dashOff))
                    ctx.stroke(p, with: .color(Color(red: 1.0, green: 0.94, blue: 0.56).opacity(0.96)), style: StrokeStyle(lineWidth: 4.0, lineCap: .round, lineJoin: .round, dash: [11, 8], dashPhase: dashOff))
                    drawArrowHead(ctx: &ctx, tip: pts[pts.count - 1], prev: pts[pts.count - 2], color: MiniGamePalette.goldBright, size: 15)
                    // Silky alpha-blended target ground ellipse under each branch tile!
                    if let destWP = elevationMap.nodeWorldPoint(nodeID: cid) {
                        let dc = camera.worldToScreen(destWP)
                        let pulseR = CGFloat(4.0 * sin(time * 4.5 + Double(idx)))
                        let rx: CGFloat = 46 + pulseR, ry: CGFloat = 24 + pulseR * 0.52
                        let glowRect = CGRect(x: dc.x - rx, y: dc.y - ry, width: rx * 2, height: ry * 2)
                        ctx.fill(Path(ellipseIn: glowRect), with: .color(c.opacity(0.20)))
                        ctx.stroke(Path(ellipseIn: glowRect), with: .color(MiniGamePalette.goldBright.opacity(0.86)), lineWidth: 2.8)
                    }
                }
                return
            }

            // Case 1b: Landing reveal -> silky warm golden ground aura under the arrived building!
            if let seq = sequence, case .landingReveal(let start) = seq.phase,
               let destWP = elevationMap.nodeWorldPoint(nodeID: seq.landedNodeID) {
                let dc = camera.worldToScreen(destWP)
                let age = max(0, now.timeIntervalSince(start))
                let pulseR = CGFloat(6.0 * sin(age * 3.2))
                let rx: CGFloat = 52 + pulseR, ry: CGFloat = 27 + pulseR * 0.52
                let rect = CGRect(x: dc.x - rx, y: dc.y - ry, width: rx * 2, height: ry * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(MiniGamePalette.goldBright.opacity(0.22)))
                ctx.stroke(Path(ellipseIn: rect), with: .color(MiniGamePalette.goldBright.opacity(0.92)), lineWidth: 3.0)
                return
            }

            // Case 2: Hopping -> solid gold walked trail + dashed upcoming trail + landing shock rings!
            if let seq = sequence, case .hopping = seq.phase, seq.pathNodeIDs.count >= 2 {
                let teamTint = isTeamMode ? AutoChessTeamTheme.color(for: seq.teamIndex) : MiniGamePalette.goldBright
                let prog = seq.hopProgress(at: now)
                for h in 0..<(seq.pathNodeIDs.count - 1) {
                    let segPts = elevationMap.roadPolylineWorldPoints(nodeIDs: [seq.pathNodeIDs[h], seq.pathNodeIDs[h + 1]], topology: topology).map { camera.worldToScreen($0) }
                    guard segPts.count >= 2 else { continue }
                    var p = Path()
                    p.move(to: segPts[0])
                    for q in segPts.dropFirst() { p.addLine(to: q) }
                    if h < prog.hopIndex {
                        ctx.stroke(p, with: .color(teamTint.opacity(0.35)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
                        ctx.stroke(p, with: .color(MiniGamePalette.goldBright.opacity(0.96)), style: StrokeStyle(lineWidth: 4.4, lineCap: .round))
                    } else if h == prog.hopIndex {
                        ctx.stroke(p, with: .color(Color.black.opacity(0.55)), style: StrokeStyle(lineWidth: 6.5, lineCap: .round, dash: [8, 6]))
                        ctx.stroke(p, with: .color(MiniGamePalette.goldBright.opacity(0.94)), style: StrokeStyle(lineWidth: 3.8, lineCap: .round, dash: [8, 6]))
                        if prog.hopLocalT >= 0.84, let wp = elevationMap.nodeWorldPoint(nodeID: seq.pathNodeIDs[h + 1]) {
                            let c = camera.worldToScreen(wp)
                            let rt = CGFloat((prog.hopLocalT - 0.84) / 0.16)
                            let r: CGFloat = 14 + rt * 32
                            let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.56, width: r * 2, height: r * 1.12))
                            ctx.stroke(ring, with: .color(MiniGamePalette.goldBright.opacity(Double(1.0 - rt) * 0.92)), lineWidth: 3.0)
                        }
                    } else {
                        ctx.stroke(p, with: .color(Color.black.opacity(0.45)), style: StrokeStyle(lineWidth: 5.5, lineCap: .round, dash: [6, 8]))
                        ctx.stroke(p, with: .color(Color.white.opacity(0.76)), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, dash: [6, 8]))
                    }
                }
                return
            }

            // Case 3: Idle -> subtle golden dotted preview arrows toward unvisited 1-step neighbors!
            guard sequence == nil,
                  let prog = board.teamProgress[activeTeamIndex],
                  let curNode = board.nodes.first(where: { $0.id == prog.currentNodeID }) else { return }
            let unvisited = curNode.nextIDs.filter { !prog.visitedNodeIDs.contains($0) }
            let targets = unvisited.isEmpty ? curNode.nextIDs : unvisited
            let dashOff = -CGFloat((time * 10.0).truncatingRemainder(dividingBy: 18))
            for nid in targets.prefix(3) {
                let pts = elevationMap.roadPolylineWorldPoints(nodeIDs: [curNode.id, nid], topology: topology).map { camera.worldToScreen($0) }
                guard pts.count >= 2 else { continue }
                var p = Path()
                p.move(to: pts[0])
                for q in pts.dropFirst() { p.addLine(to: q) }
                ctx.stroke(p, with: .color(Color.black.opacity(0.38)), style: StrokeStyle(lineWidth: 5.0, lineCap: .round, dash: [6, 8], dashPhase: dashOff))
                ctx.stroke(p, with: .color(MiniGamePalette.goldBright.opacity(0.65)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [6, 8], dashPhase: dashOff))
                drawArrowHead(ctx: &ctx, tip: pts[pts.count - 1], prev: pts[pts.count - 2], color: MiniGamePalette.goldBright.opacity(0.78), size: 9)
            }
        }
        .frame(width: 1280, height: 720)
        .allowsHitTesting(false)
    }
}

/// PreferenceKey reporting exact 1280×720 stage coordinates of roster cards, equipment slots, and minion slots.
struct AutoChessSlotFramesKey: PreferenceKey {
    static var defaultValue: [AutoChessSlotAnchorKey: CGRect] = [:]
    static func reduce(value: inout [AutoChessSlotAnchorKey: CGRect], nextValue: () -> [AutoChessSlotAnchorKey: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Persistent bottom roster bar on the World Map showing every student's live Star-Up XP progress,
/// Egg-Hatch progress, real 3-slot Equipment icons (+forge), and real 3-slot Minion pixel sprites (+star/enhance).
private struct AutoChessHeroRosterStrip: View {
    let engine: AutoChessEngine
    let catalog: GameCatalog
    var recentSlotLandings: [AutoChessSlotAnchorKey: Date] = [:]
    var now: Date = Date()

    var body: some View {
        let state = engine.state
        let compact = state.heroes.count >= 5
        HStack(spacing: compact ? 6 : 8) {
            ForEach(Array(state.heroes.enumerated()), id: \.element.id) { idx, hero in
                heroCard(hero: hero, index: idx, compact: compact)
            }
        }
        .frame(maxWidth: 1256)
    }

    @ViewBuilder
    private func heroCard(hero: AutoChessHero, index: Int, compact: Bool) -> some View {
        let state = engine.state
        let teamColor = state.config.mode.isTeamMode
            ? AutoChessTeamTheme.color(for: hero.teamIndex)
            : MiniGamePalette.side(index)
        let thresholds = engine.starThresholds
        let xpInfo: (label: String, fraction: CGFloat, isResonance: Bool) = {
            if hero.star < 5 {
                let lo = thresholds[max(0, hero.star - 1)]
                let hi = max(lo + 1, thresholds[min(4, hero.star)])
                let cur = max(0, hero.xp - lo)
                let span = max(1, hi - lo)
                return ("\(cur)/\(span)", CGFloat(min(1, Double(cur) / Double(span))), false)
            } else {
                let step = max(1, engine.resonanceStep)
                let overflow = max(0, hero.xp - thresholds[4])
                let cur = overflow % step
                return ("+\(hero.resonance) \(cur)/\(step)", CGFloat(min(1, Double(cur) / Double(step))), true)
            }
        }()
        let eggSpan = max(1, engine.eggInterval)
        let eggCur = min(eggSpan, Int(floor(hero.eggProgress + 0.0001)))
        let eggFrac = CGFloat(min(1, max(0, hero.eggProgress / Double(eggSpan))))
        let mergeTargetStar = nextMergeTargetStar(minions: hero.minions)

        let heroStyle = VoxelHeroStyle.from(hero: hero, index: index, isTeamMode: state.config.mode.isTeamMode)

        HStack(alignment: .center, spacing: compact ? 6 : 9) {
            // Baked 3D Hero Bust Avatar for instant classroom recognition!
            StorybookHeroAvatar(style: heroStyle, teamColor: teamColor, size: compact ? 36 : 48)

            VStack(alignment: .leading, spacing: compact ? 3.5 : 4.5) {
                // Row 1: Enlarged Name + Star Badge + Score + 3-Pip Energy Gauge
                HStack(spacing: 5) {
                    Text(hero.name)
                        .font(.system(size: compact ? 13 : 15.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(StorybookUI.parchmentTop)
                        .lineLimit(1)
                    Text("\(hero.star)★")
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .black, design: .rounded))
                        .foregroundStyle(StorybookUI.ink)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(MiniGamePalette.goldBright, in: Capsule())
                    Spacer(minLength: 2)
                    HStack(spacing: 2.5) {
                        StorybookVoxelGlyph(kind: .star, size: compact ? 12 : 14, fallbackSymbol: "star.fill")
                        Text("\(hero.personalScore)")
                            .font(.system(size: compact ? 13 : 15, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MiniGamePalette.goldBright)
                    }
                    // 3-pip Shield Energy meter
                    HStack(spacing: 2) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: compact ? 8.5 : 9.5, weight: .bold))
                            .foregroundStyle(StorybookUI.auroraCyan)
                        ForEach(0..<3, id: \.self) { pip in
                            Circle()
                                .fill(pip < hero.batteries ? StorybookUI.auroraCyan : Color.white.opacity(0.20))
                                .frame(width: compact ? 4.8 : 5.5, height: compact ? 4.8 : 5.5)
                        }
                    }
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Color.black.opacity(0.28), in: Capsule())
                }

                // Row 2: Live Star-Up XP Bar + Live Egg-Hatch Bar
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(xpInfo.label)
                            .font(.system(size: compact ? 8.8 : 9.5, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(xpInfo.isResonance ? Color(red: 0.86, green: 0.66, blue: 1.0) : MiniGamePalette.goldBright)
                            .lineLimit(1)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.42))
                                Capsule()
                                    .fill(
                                        xpInfo.isResonance
                                        ? LinearGradient(colors: [.purple, Color(red: 0.92, green: 0.56, blue: 1.0)], startPoint: .leading, endPoint: .trailing)
                                        : LinearGradient(colors: [Color(red: 0.96, green: 0.64, blue: 0.16), MiniGamePalette.goldBright], startPoint: .leading, endPoint: .trailing)
                                    )
                                    .frame(width: max(4, geo.size.width * xpInfo.fraction))
                            }
                        }
                        .frame(height: 5)
                    }

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 2.5) {
                            Image(systemName: "oval.fill")
                                .font(.system(size: 7.5))
                            Text("\(eggCur)/\(eggSpan)")
                                .font(.system(size: compact ? 8.8 : 9.5, weight: .heavy, design: .rounded))
                                .monospacedDigit()
                        }
                        .foregroundStyle(Color(red: 0.58, green: 0.94, blue: 0.72))
                        .lineLimit(1)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.42))
                                Capsule()
                                    .fill(LinearGradient(colors: [Color(red: 0.22, green: 0.74, blue: 0.46), Color(red: 0.54, green: 0.94, blue: 0.66)], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(3, geo.size.width * eggFrac))
                            }
                        }
                        .frame(height: 5)
                    }
                    .frame(width: compact ? 48 : 58)
                }

                // Row 3: Real 3-Slot Equipment Icons + Real 3-Slot Minion Sprites
                HStack(spacing: compact ? 3.5 : 5) {
                    HStack(spacing: compact ? 2.5 : 2.5) {
                        ForEach([ItemSlot.weapon, .armor, .accessory], id: \.self) { slot in
                            equipmentSlotView(hero: hero, slot: slot, size: compact ? 21 : 24)
                        }
                    }

                    Rectangle()
                        .fill(StorybookUI.bronzeSoft)
                        .frame(width: 1, height: compact ? 18 : 22)

                    HStack(spacing: 2.5) {
                        ForEach(0..<3, id: \.self) { mIdx in
                            let minion = mIdx < hero.minions.count ? hero.minions[mIdx] : nil
                            minionSlotView(minion: minion, size: compact ? 23 : 26, heroID: hero.id, slotIndex: mIdx)
                        }
                    }

                    if !compact {
                        Spacer(minLength: 2)
                        HStack(spacing: 2.5) {
                            Image(systemName: "pawprint.fill")
                                .font(.system(size: 8.5, weight: .bold))
                            Text("\(hero.minions.count)/3")
                                .font(.system(size: 10.0, weight: .black, design: .rounded))
                                .monospacedDigit()
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(Color(red: 0.68, green: 0.94, blue: 0.78))
                    }
                }
            }
        }
        .padding(.horizontal, compact ? 7 : 10)
        .padding(.vertical, compact ? 6 : 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StorybookUI.woodSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(teamColor.opacity(0.85), lineWidth: 1.6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12.2, style: .continuous)
                .inset(by: 1.8)
                .stroke(StorybookUI.bronzeRim.opacity(0.32), lineWidth: 0.7)
        )
        .overlay(alignment: .topTrailing) {
            if let mergeTargetStar {
                HStack(spacing: 2) {
                    Image(systemName: "sparkles").font(.system(size: 8, weight: .bold))
                    Text("→\(mergeTargetStar)★")
                        .font(.system(size: 9.2, weight: .black, design: .rounded))
                        .monospacedDigit()
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(StorybookUI.ink)
                .padding(.horizontal, 6.5).padding(.vertical, 2)
                .background(MiniGamePalette.goldBright, in: Capsule())
                .overlay(Capsule().stroke(StorybookUI.ink.opacity(0.28), lineWidth: 0.9))
                .shadow(color: .black.opacity(0.32), radius: 3, y: 1.5)
                .offset(x: -10, y: -9)
            }
        }
        .shadow(color: .black.opacity(0.45), radius: 7, y: 3)
        .background(
            GeometryReader { g in
                Color.clear.preference(key: AutoChessSlotFramesKey.self, value: [.heroCard(hero.id): g.frame(in: .named("autoChessStage"))])
            }
        )
    }

    @ViewBuilder
    private func equipmentSlotView(hero: AutoChessHero, slot: ItemSlot, size: CGFloat) -> some View {
        let itemID = hero.equipped[slot]
        let itemDef = itemID.flatMap { try? catalog.item($0) }
        let forge = hero.forgeLevels[slot, default: 0]
        let rank = itemID.map { AutoChessEngine.equipmentTierRank($0, catalog: catalog) } ?? 0
        let landAge = recentSlotLandings[.equipment(hero.id, slot)].map { now.timeIntervalSince($0) }
        let landingPulse: CGFloat = (landAge != nil && landAge! >= 0 && landAge! < 0.65) ? CGFloat(sin((landAge! / 0.65) * .pi)) : 0
        let borderColor: Color = {
            switch rank {
            case 5: return Color(red: 0.36, green: 0.94, blue: 1.0)
            case 4: return Color(red: 1.0, green: 0.78, blue: 0.24)
            case 3: return Color(red: 0.78, green: 0.48, blue: 1.0)
            case 2: return Color(red: 0.36, green: 0.72, blue: 1.0)
            case 1: return Color.white.opacity(0.45)
            default: return Color.white.opacity(0.16)
            }
        }()

        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(itemID == nil ? StorybookUI.woodBottom.opacity(0.70) : borderColor.opacity(0.32))
            if let itemID, let itemDef {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(RadialGradient(colors: [Color.white.opacity(0.28), Color.clear], center: .center, startRadius: 1, endRadius: size * 0.55))
                Image(uiImage: MeadowItemIcon.image(itemID, item: itemDef, side: max(48, (size - 4) * 2)))
                    .interpolation(.high)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size - 2, height: size - 2)
            } else {
                Image(systemName: slot == .weapon ? "flame" : (slot == .armor ? "shield" : "sparkles"))
                    .font(.system(size: size * 0.40, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.24))
            }
            if forge > 0 {
                Text("+\(forge)")
                    .font(.system(size: 7.5, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 2.5)
                    .background(Color.orange.opacity(0.92), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .offset(x: 2, y: 2)
            }
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(landingPulse > 0.05 ? MiniGamePalette.goldBright : borderColor, lineWidth: itemID == nil ? 0.8 : (1.3 + landingPulse * 1.4))
        )
        .scaleEffect(1.0 + landingPulse * 0.24)
        .shadow(color: landingPulse > 0.05 ? MiniGamePalette.goldBright.opacity(Double(landingPulse) * 0.75) : .clear, radius: 7)
        .background(
            GeometryReader { g in
                Color.clear.preference(key: AutoChessSlotFramesKey.self, value: [.equipment(hero.id, slot): g.frame(in: .named("autoChessStage"))])
            }
        )
    }

    @ViewBuilder
    private func minionSlotView(minion: AutoChessMinion?, size: CGFloat, heroID: String, slotIndex: Int) -> some View {
        let landAge = recentSlotLandings[.minion(heroID, slotIndex)].map { now.timeIntervalSince($0) }
        let landingPulse: CGFloat = (landAge != nil && landAge! >= 0 && landAge! < 0.65) ? CGFloat(sin((landAge! / 0.65) * .pi)) : 0
        let borderColor: Color = {
            guard let m = minion else { return Color.white.opacity(0.14) }
            switch m.star {
            case 3: return Color(red: 1.0, green: 0.84, blue: 0.22)
            case 2: return Color(red: 0.56, green: 0.84, blue: 1.0)
            default: return Color(red: 0.50, green: 0.88, blue: 0.64)
            }
        }()
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(minion == nil ? StorybookUI.woodBottom.opacity(0.70) : borderColor.opacity(0.18))
            if let m = minion {
                if let img = VoxelSpriteBaker.shared.monsterImage(species: m.species, isBoss: false, pose: .ready, mirrored: false) {
                    Image(uiImage: img)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: size - 2, height: size - 2)
                        .clipped()
                } else {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: size * 0.40, weight: .semibold))
                        .foregroundStyle(borderColor)
                }
                Text("\(m.star)★")
                    .font(.system(size: 7.2, weight: .black, design: .rounded))
                    .foregroundStyle(m.star >= 3 ? .black : .white)
                    .padding(.horizontal, 2.5)
                    .background((m.star >= 3 ? Color.yellow : Color.black.opacity(0.76)), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .offset(x: -1, y: -1)
                if m.enhanceLevel > 0 {
                    Text("+\(m.enhanceLevel)")
                        .font(.system(size: 7.0, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 2)
                        .background(Color.purple.opacity(0.9), in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .offset(x: 1, y: 1)
                }
            } else {
                Image(systemName: "pawprint.fill")
                    .font(.system(size: size * 0.34, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.20))
            }
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(landingPulse > 0.05 ? MiniGamePalette.goldBright : borderColor, style: StrokeStyle(lineWidth: minion == nil ? 0.8 : (1.3 + landingPulse * 1.4), dash: (minion == nil && landingPulse <= 0.05) ? [3, 2] : []))
        )
        .scaleEffect(1.0 + landingPulse * 0.24)
        .shadow(color: landingPulse > 0.05 ? MiniGamePalette.goldBright.opacity(Double(landingPulse) * 0.75) : .clear, radius: 7)
        .background(
            GeometryReader { g in
                Color.clear.preference(key: AutoChessSlotFramesKey.self, value: [.minion(heroID, slotIndex): g.frame(in: .named("autoChessStage"))])
            }
        )
    }

    private func nextMergeTargetStar(minions: [AutoChessMinion]) -> Int? {
        var counts: [String: (star: Int, count: Int)] = [:]
        for m in minions where m.star < 3 {
            let key = "\(m.species)#\(m.star)"
            let next = (counts[key]?.count ?? 0) + 1
            counts[key] = (m.star, next)
            if next >= 2 { return m.star + 1 }
        }
        return nil
    }
}

// MARK: - Silent Offscreen Visual Verification Harness (`-autoChessVisualReview <dir>`)

@MainActor
enum AutoChessVisualAudit {
    static func runAndExit(outputDirectory: String) {
        let outURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)

        let tempStoreDir = outURL.appendingPathComponent(".tmp-store", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempStoreDir, withIntermediateDirectories: true)

        let coord = AutoChessCoordinator(storeDirectory: tempStoreDir)
        let catalog = coord.catalog

        func savePNG(_ image: UIImage?, name: String) {
            guard let image, let data = image.pngData() else {
                fputs("[AutoChessVisualAudit] FAILED to render \(name)\n", stderr)
                return
            }
            let fileURL = outURL.appendingPathComponent(name)
            try? data.write(to: fileURL)
            fputs("[AutoChessVisualAudit] Wrote \(fileURL.path) (\(Int(image.size.width))x\(Int(image.size.height)))\n", stderr)
        }

        func renderStageImage(staticBackdrop: UIImage? = nil) -> UIImage? {
            var combatBackdrop: UIImage? = nil
            var combatCam: VoxelCombatCamera? = nil
            if staticBackdrop == nil, let eng = coord.engine, let battle = eng.state.activeBattle {
                let snap = AutoChessStageView.buildVoxelCombatSnapshot(
                    engine: eng,
                    battle: battle,
                    choreographer: coord.choreographer,
                    now: Date()
                )
                combatCam = snap.camera
                combatBackdrop = AutoChessCombatStageController.renderOffscreenSnapshot(snapshot: snap, time: 1.6)
            }
            let root = AutoChessStageView(
                autoChess: coord,
                teacherPreview: false,
                externalConnected: false,
                staticWorldBackdropOverride: staticBackdrop,
                staticCombatBackdropOverride: combatBackdrop,
                staticCombatCameraOverride: combatCam
            )
            .frame(width: 1280, height: 720)
            let renderer = ImageRenderer(content: root)
            renderer.scale = 1.0
            renderer.isOpaque = true
            return renderer.uiImage
        }

        func startOrLog(config: AutoChessConfig, students: [AutoChessStudentSetup]) {
            do {
                try coord.startNew(config: config, students: students)
            } catch {
                fputs("[AutoChessVisualAudit] startNew ERROR: \(error)\n", stderr)
            }
        }

        func waitMetalSnapshot(topology: AutoChessWorldTopology, cleared: Int, current: Int, overview: Bool = false) -> UIImage? {
            var done = false
            var result: UIImage?
            let elevMap = AutoChessVoxelElevationMap.cached(for: topology)
            let now = Date()
            let heroes = coord.engine.map {
                AutoChessWorldSquadOverlay.computeHeroActors(
                    autoChess: coord,
                    topology: topology,
                    elevationMap: elevMap,
                    state: $0.state,
                    now: now
                )
            } ?? []
            let cam: AutoChessVoxelCamera? = coord.engine.map { eng in
                if overview {
                    return AutoChessVoxelCamera(target: elevMap.mapCentroidXY(), distance: AutoChessVoxelCamera.overviewDistance)
                }
                return AutoChessWorldMapView.desiredCamera(
                    autoChess: coord,
                    topology: topology,
                    elevationMap: elevMap,
                    state: eng.state,
                    now: now
                )
            }
            let beacons = coord.engine.map {
                AutoChessWorldMapView.computeBeacons(autoChess: coord, elevationMap: elevMap, state: $0.state, now: now)
            } ?? []
            AutoChessWorldMapController.renderOffscreenSnapshot(topology: topology, clearedStages: cleared, currentStage: current, heroes: heroes, beacons: beacons, camera: cam) { img in
                result = img
                done = true
            }
            let deadline = Date().addingTimeInterval(35)
            while !done && Date() < deadline {
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.03))
            }
            if result == nil {
                fputs("[AutoChessVisualAudit] Metal snapshot returned nil for \(topology.signature)\n", stderr)
            }
            return result
        }

        func warmSync() {
            coord.warmSprites()
            let end = Date().addingTimeInterval(0.6)
            while Date() < end {
                RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.03))
            }
        }

        let soloStudents = [
            AutoChessStudentSetup(id: "s1", name: "小明", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "s2", name: "小红", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "s3", name: "小华", classID: "archmage", teamIndex: 0),
            AutoChessStudentSetup(id: "s4", name: "小芳", classID: "paladin", teamIndex: 0)
        ]

        // 1. Meadow World Map (Solo, idle at CampTent — richly populated gear, minions & progress bars!)
        let cfg1 = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 8, mapTheme: .meadow)
        startOrLog(config: cfg1, students: soloStudents)
        if var eng = coord.engine {
            for _ in 0..<5 { _ = eng.recordAnswer(studentID: "s1", kind: .bookHighlight, catalog: catalog) }
            for _ in 0..<8 { _ = eng.recordAnswer(studentID: "s2", kind: .bookPraise, catalog: catalog) }
            for _ in 0..<4 { _ = eng.recordAnswer(studentID: "s3", kind: .bookPraise, catalog: catalog) }
            for _ in 0..<7 { _ = eng.recordAnswer(studentID: "s4", kind: .bookHighlight, catalog: catalog) }
            _ = try? eng.equipOrForge(studentID: "s1", itemID: "greatSword", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s1", itemID: "runeArmor", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s1", itemID: "greatSword", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s2", itemID: "huntingBow", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s2", itemID: "actionRing", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s3", itemID: "legendaryStaff", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s4", itemID: "starlightBlade", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s4", itemID: "starlightArmor", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s4", itemID: "starlightCharm", catalog: catalog)
            eng.grantMinion(to: "s1", species: "stoneGuardian", star: 2)
            eng.grantMinion(to: "s2", species: "hopShroom", star: 1)
            eng.grantMinion(to: "s2", species: "hopShroom", star: 1)
            eng.grantMinion(to: "s3", species: "shadowOwl", star: 1)
            eng.grantMinion(to: "s4", species: "wolf", star: 3)
            coord.replaceEngineForAudit(eng)
        }
        warmSync()
        let topo1 = AutoChessWorldTopology.build(config: cfg1, board: coord.engine?.state.mapBoard)
        let snap1 = waitMetalSnapshot(topology: topo1, cleared: 0, current: 1)
        savePNG(snap1, name: "00_raw_metal_meadow.png")
        savePNG(waitMetalSnapshot(topology: topo1, cleared: 0, current: 1, overview: true), name: "00_raw_metal_meadow_overview.png")
        savePNG(renderStageImage(staticBackdrop: snap1), name: "01_world_meadow_solo.png")

        // 2. Sky Island World Map (Solo, cleared 2 stages)
        let cfg2 = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 8, mapTheme: .skyIsland)
        startOrLog(config: cfg2, students: soloStudents)
        if let eng = coord.engine {
            var st = eng.state
            st.clearedStages = 2
            st.currentStage = 3
            coord.replaceEngineForAudit(AutoChessEngine(state: st))
        }
        warmSync()
        let topo2 = AutoChessWorldTopology.build(config: cfg2, board: coord.engine?.state.mapBoard)
        let snap2 = waitMetalSnapshot(topology: topo2, cleared: 2, current: 3)
        savePNG(snap2, name: "00_raw_metal_sky.png")
        savePNG(waitMetalSnapshot(topology: topo2, cleared: 2, current: 3, overview: true), name: "00_raw_metal_sky_overview.png")
        savePNG(renderStageImage(staticBackdrop: snap2), name: "02_world_sky_solo.png")

        // 3. Meadow World Map (2-team parallel converging, mid-march!)
        let twoTeamStudents = [
            AutoChessStudentSetup(id: "r1", name: "红一", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "r2", name: "红二", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "b1", name: "蓝一", classID: "paladin", teamIndex: 1),
            AutoChessStudentSetup(id: "b2", name: "蓝二", classID: "archmage", teamIndex: 1)
        ]
        let cfg3 = AutoChessConfig.preset(.standard2h, teamCount: 2, totalStages: 6, mapTheme: .meadow)
        startOrLog(config: cfg3, students: twoTeamStudents)
        coord.marchFromStage = 0
        coord.marchToStage = 1
        coord.marchStartedAt = Date().addingTimeInterval(-0.65)
        coord.marchActive = true
        warmSync()
        let topo3 = AutoChessWorldTopology.build(config: cfg3, board: coord.engine?.state.mapBoard)
        let snap3 = waitMetalSnapshot(topology: topo3, cleared: 0, current: 1)
        savePNG(snap3, name: "00_raw_metal_meadow_2team.png")
        savePNG(renderStageImage(staticBackdrop: snap3), name: "03_world_meadow_2team_march.png")
        coord.marchActive = false

        // 4. Meadow Combat Stage (Solo, Boss + Real 3D Shield + Grounded Heroes & Minions)
        startOrLog(config: cfg1, students: soloStudents)
        for s in soloStudents {
            coord.highlight(studentID: s.id)
            coord.praise(studentID: s.id)
            coord.praise(studentID: s.id)
        }
        if var eng = coord.engine {
            _ = eng.beginBattle(stage: 3, catalog: catalog)
            var st = eng.state
            if var battle = st.activeBattle, !battle.lanes.isEmpty {
                battle.lanes[0].mobHP = 0
                battle.lanes[0].shieldActive = true
                battle.lanes[0].bossSpecies = "thornTreant"
                battle.lanes[0].bossName = "荆棘树人王"
                st.activeBattle = battle
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
        }
        warmSync()
        do {
            let now = Date()
            coord.choreographer.shieldPhases[0] = .idle(now.addingTimeInterval(-0.5))
            // Pose heroes mid-cleave/cast and Boss dynamically tracking heroes with 3D VFX!
            let bPos = coord.choreographer.bossPositions[0] ?? CGPoint(x: 960, y: 565)
            for i in coord.choreographer.units.indices {
                var u = coord.choreographer.units[i]
                u.action = .attack
                u.actionAt = now.addingTimeInterval(-0.20)
                u.lungeAt = now.addingTimeInterval(u.isMelee ? -0.19 : -0.22)
                u.isMoving = false
                coord.choreographer.unitTargetPos[u.id] = CGPoint(x: bPos.x, y: bPos.y - 60)
                coord.choreographer.units[i] = u
            }
            if let frontHero = coord.choreographer.units.first(where: { $0.isHero && $0.isMelee }) {
                coord.choreographer.bossFocusPos[0] = CGPoint(x: frontHero.x, y: frontHero.y)
            }
            coord.choreographer.bossCastAt[0] = now.addingTimeInterval(-0.42)
            coord.choreographer.bossLungeAt[0] = now.addingTimeInterval(-0.36)
            coord.choreographer.lastCameraPunchAt = now.addingTimeInterval(-0.08)
            coord.choreographer.lastCameraPunchStrength = 0.65
            var auditFX: [AutoChessStageFX] = []
            if let melee = coord.choreographer.units.first(where: { $0.isHero && $0.isMelee }) {
                auditFX.append(AutoChessStageFX(clipID: "melee_slash_arc", playedAt: now.addingTimeInterval(-0.10), anchor: CGPoint(x: melee.x + 76, y: melee.y - 42), pixelScale: 1.75, direction: 1, target: CGPoint(x: bPos.x, y: bPos.y - 58)))
            }
            if let mage = coord.choreographer.units.first(where: { $0.isHero && !$0.isMelee && ($0.classID == "archmage" || $0.classID == "elementalist") }) {
                auditFX.append(AutoChessStageFX(clipID: "mage_cast_circle", playedAt: now.addingTimeInterval(-0.18), anchor: CGPoint(x: mage.x, y: mage.y), pixelScale: 1.35, direction: 1, ownerUnitID: mage.id))
            }
            auditFX.append(AutoChessStageFX(clipID: "boss_shield_hit", playedAt: now.addingTimeInterval(-0.10), anchor: CGPoint(x: bPos.x - 74, y: bPos.y - 62), pixelScale: 1.7, direction: 1, target: bPos))
            auditFX.append(AutoChessStageFX(clipID: "boss_slam_wave", playedAt: now.addingTimeInterval(-0.16), anchor: bPos, pixelScale: 2.0, direction: -1))
            coord.choreographer.fxList = auditFX
            coord.choreographer.projectiles = [
                AutoChessProjectileFX(id: UUID(), clipID: "fire_orb", playedAt: now.addingTimeInterval(-0.18), from: CGPoint(x: 340, y: 455), to: CGPoint(x: 920, y: 495), pixelScale: 1.75, delay: 0, flight: 0.36, arc: 48),
                AutoChessProjectileFX(id: UUID(), clipID: "projectiles_arrow_42", playedAt: now.addingTimeInterval(-0.12), from: CGPoint(x: 320, y: 410), to: CGPoint(x: 900, y: 485), pixelScale: 1.65, delay: 0, flight: 0.32, arc: 22)
            ]
        }
        savePNG(renderStageImage(), name: "04_combat_meadow_solo_boss_shield.png")

        // 5. Sky Island Combat Stage (Solo, Boss + Real 3D Astral Shield on Marble Terrace)
        startOrLog(config: cfg2, students: soloStudents)
        for s in soloStudents {
            coord.highlight(studentID: s.id)
            coord.praise(studentID: s.id)
        }
        if var eng = coord.engine {
            _ = eng.beginBattle(stage: 4, catalog: catalog)
            var st = eng.state
            if var battle = st.activeBattle, !battle.lanes.isEmpty {
                battle.lanes[0].mobHP = 0
                battle.lanes[0].shieldActive = true
                battle.lanes[0].bossSpecies = "eclipseBehemoth"
                battle.lanes[0].bossName = "星蚀巨兽"
                st.activeBattle = battle
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
        }
        warmSync()
        do {
            let now = Date()
            coord.choreographer.shieldPhases[0] = .idle(now.addingTimeInterval(-0.5))
            let bPos = coord.choreographer.bossPositions[0] ?? CGPoint(x: 960, y: 565)
            if let frontHero = coord.choreographer.units.first(where: { $0.isHero }) {
                coord.choreographer.bossFocusPos[0] = CGPoint(x: frontHero.x, y: frontHero.y)
            }
            for i in coord.choreographer.units.indices {
                coord.choreographer.units[i].action = .attack
                coord.choreographer.units[i].lungeAt = now.addingTimeInterval(-0.20)
                coord.choreographer.unitTargetPos[coord.choreographer.units[i].id] = CGPoint(x: bPos.x, y: bPos.y - 60)
            }
            coord.choreographer.fxList = [
                AutoChessStageFX(clipID: "boss_shield_hit", playedAt: now.addingTimeInterval(-0.12), anchor: CGPoint(x: bPos.x - 74, y: bPos.y - 64), pixelScale: 1.65, direction: 1, target: bPos),
                AutoChessStageFX(clipID: "melee_slash_arc", playedAt: now.addingTimeInterval(-0.11), anchor: CGPoint(x: bPos.x - 108, y: bPos.y - 48), pixelScale: 1.65, direction: 1, target: CGPoint(x: bPos.x, y: bPos.y - 56))
            ]
            coord.choreographer.projectiles = [
                AutoChessProjectileFX(id: UUID(), clipID: "wind_thunder_bolt", playedAt: now.addingTimeInterval(-0.16), from: CGPoint(x: 340, y: 465), to: CGPoint(x: bPos.x - 60, y: bPos.y - 60), pixelScale: 1.75, delay: 0, flight: 0.36, arc: 30)
            ]
        }
        savePNG(renderStageImage(), name: "05_combat_sky_boss_shield.png")

        // 6. 2-Team Left-Right Mirror Arena with BIG Owned Minions, Timer & Cross-Team Interference!
        startOrLog(config: cfg3, students: twoTeamStudents)
        for s in twoTeamStudents {
            for _ in 0..<5 { coord.highlight(studentID: s.id) }
        }
        if var eng = coord.engine {
            _ = eng.beginBattle(stage: 2, catalog: catalog)
            var st = eng.state
            if var battle = st.activeBattle, battle.lanes.count == 2 {
                battle.timeRemaining = 41
                battle.lanes[0].mobHP = 0
                battle.lanes[0].clearedMobs = true
                battle.lanes[0].bossSpecies = "caveTroll"
                battle.lanes[0].bossName = "洞穴巨魔"
                battle.lanes[0].bossHP = battle.lanes[0].bossMaxHP * 6 / 10
                battle.lanes[0].moraleBoostRemaining = 8.0
                battle.lanes[1].mobHP = battle.lanes[1].mobMaxHP / 2
                st.activeBattle = battle
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
        }
        warmSync()
        do {
            let now = Date()
            coord.choreographer.activeInterTeamBanner = ("⚡ 红队率先清场！全军狂暴 +30%，向对手 Boss 注入护盾干扰！", now)
            let bPos0 = coord.choreographer.bossPositions[0] ?? CGPoint(x: 520, y: 562)
            for i in coord.choreographer.units.indices where i % 2 == 0 {
                coord.choreographer.units[i].lungeAt = now.addingTimeInterval(-0.18)
                coord.choreographer.units[i].action = .attack
                coord.choreographer.units[i].isMoving = true
                if coord.choreographer.units[i].laneIndex == 0 {
                    coord.choreographer.unitTargetPos[coord.choreographer.units[i].id] = bPos0
                }
            }
            if let rHero = coord.choreographer.units.first(where: { $0.laneIndex == 0 && $0.isHero }) {
                coord.choreographer.bossFocusPos[0] = CGPoint(x: rHero.x, y: rHero.y)
            }
            coord.choreographer.bossCastAt[0] = now.addingTimeInterval(-0.36)
            coord.choreographer.bossLungeAt[0] = now.addingTimeInterval(-0.34)
            coord.choreographer.fxList = [
                AutoChessStageFX(clipID: "boss_slam_wave", playedAt: now.addingTimeInterval(-0.14), anchor: bPos0, pixelScale: 1.85, direction: -1),
                AutoChessStageFX(clipID: "melee_slash_arc", playedAt: now.addingTimeInterval(-0.11), anchor: CGPoint(x: bPos0.x - 62, y: bPos0.y - 42), pixelScale: 1.5, direction: 1, target: bPos0)
            ]
        }
        savePNG(renderStageImage(), name: "06_combat_meadow_2team_mirror.png")

        // 7. 3-Team Side-by-Side 3-Column Arena on ONE Natural Horizon!
        let threeTeamStudents = [
            AutoChessStudentSetup(id: "t0a", name: "红一", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "t0b", name: "红二", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "t1a", name: "蓝一", classID: "paladin", teamIndex: 1),
            AutoChessStudentSetup(id: "t1b", name: "蓝二", classID: "archmage", teamIndex: 1),
            AutoChessStudentSetup(id: "t2a", name: "黄一", classID: "dragonKnight", teamIndex: 2),
            AutoChessStudentSetup(id: "t2b", name: "黄二", classID: "elementalist", teamIndex: 2)
        ]
        let cfg4 = AutoChessConfig.preset(.standard2h, teamCount: 3, totalStages: 6, mapTheme: .meadow)
        startOrLog(config: cfg4, students: threeTeamStudents)
        for s in threeTeamStudents {
            coord.highlight(studentID: s.id)
            coord.praise(studentID: s.id)
        }
        if var eng = coord.engine {
            _ = eng.beginBattle(stage: 2, catalog: catalog)
            coord.replaceEngineForAudit(eng)
            coord.choreographer.syncBattleSetup(engine: eng, catalog: catalog)
        }
        warmSync()
        savePNG(renderStageImage(), name: "07_combat_meadow_3team_columns.png")

        // 8. Final Boss Colossal Tug-of-War (2-Team)
        startOrLog(config: cfg3, students: twoTeamStudents)
        for s in twoTeamStudents {
            coord.highlight(studentID: s.id)
            coord.praise(studentID: s.id)
        }
        if var eng = coord.engine {
            _ = eng.beginBattle(stage: cfg3.totalStages, kind: .finalBoss, catalog: catalog)
            var st = eng.state
            if var battle = st.activeBattle, !battle.lanes.isEmpty {
                battle.lanes[0].mobHP = 0
                battle.lanes[0].bossSpecies = "ruinDragon"
                battle.lanes[0].bossName = "灭世古龙"
                battle.lanes[0].damageByTeam = [0: 1450, 1: 1120]
                st.activeBattle = battle
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
        }
        warmSync()
        do {
            let now = Date()
            let bPos = coord.choreographer.bossPositions[0] ?? CGPoint(x: 960, y: 585)
            coord.choreographer.bossCastAt[0] = now.addingTimeInterval(-0.42)
            coord.choreographer.bossLungeAt[0] = now.addingTimeInterval(-0.38)
            if let h0 = coord.choreographer.units.first(where: { $0.isHero }) {
                coord.choreographer.bossFocusPos[0] = CGPoint(x: h0.x, y: h0.y)
            }
            for i in coord.choreographer.units.indices {
                coord.choreographer.units[i].action = .attack
                coord.choreographer.units[i].lungeAt = now.addingTimeInterval(-0.18 - Double(i % 3) * 0.04)
                coord.choreographer.units[i].isMoving = true
                coord.choreographer.unitTargetPos[coord.choreographer.units[i].id] = CGPoint(x: bPos.x, y: bPos.y - 70)
            }
            coord.choreographer.fxList = [
                AutoChessStageFX(clipID: "fire_fire_breath_5", playedAt: now.addingTimeInterval(-0.24), anchor: CGPoint(x: bPos.x - 75, y: bPos.y - 78), pixelScale: 1.75, direction: -1, target: CGPoint(x: 420, y: 470)),
                AutoChessStageFX(clipID: "boss_slam_wave", playedAt: now.addingTimeInterval(-0.18), anchor: bPos, pixelScale: 2.25, direction: -1),
                AutoChessStageFX(clipID: "impacts_crit_hit_3", playedAt: now.addingTimeInterval(-0.12), anchor: CGPoint(x: bPos.x - 108, y: bPos.y - 62), pixelScale: 1.8, direction: 1)
            ]
        }
        savePNG(renderStageImage(), name: "08_combat_final_boss_tug.png")

        // 9. Post-Battle Victory & Per-Student Damage / Tanking / MVP Telemetry Settlement Popup (with Bonus Quiz Bar!)
        coord.pendingBattleSummary = AutoChessBattleSummary(
            stage: 2,
            totalStages: 6,
            kind: .standardWave,
            clearGrade: "S",
            timeRemaining: 34,
            timeLimit: 60,
            timedOut: false,
            winningTeamIndex: 0,
            timeBonusPoints: [0: 5, 1: 2],
            interTeamEvents: ["⚡ 红队率先清场！全军狂暴 +30%，向对手 Boss 注入护盾干扰！", "🔥 红队率先破盾！团队 +2 分并触发狂暴压制！"],
            isFinalStage: false,
            heroStats: [
                "r1": AutoChessHeroBattleStats(studentID: "r1", heroDamage: 268, minionDamage: 144, shieldBreakDamage: 112, damageTaken: 315, shieldAbsorbed: 84, healingDone: 28, chargeHits: 2, quizCorrect: 2, quizAnswered: 2),
                "r2": AutoChessHeroBattleStats(studentID: "r2", heroDamage: 382, minionDamage: 196, shieldBreakDamage: 138, damageTaken: 62, shieldAbsorbed: 12, healingDone: 0, chargeHits: 0, quizCorrect: 2, quizAnswered: 2),
                "b1": AutoChessHeroBattleStats(studentID: "b1", heroDamage: 214, minionDamage: 98, shieldBreakDamage: 88, damageTaken: 274, shieldAbsorbed: 60, healingDone: 42, chargeHits: 1, quizCorrect: 1, quizAnswered: 2),
                "b2": AutoChessHeroBattleStats(studentID: "b2", heroDamage: 305, minionDamage: 128, shieldBreakDamage: 95, damageTaken: 84, shieldAbsorbed: 18, healingDone: 0, chargeHits: 0, quizCorrect: 2, quizAnswered: 2)
            ],
            defeated: false,
            postBattleChallenge: AutoChessPostBattleChallenge(mode: .bonusReward, accumulatedScore: 6, targetScore: 12, completed: false, questionsAnswered: 1)
        )
        savePNG(renderStageImage(), name: "09_battle_victory_summary.png")
        coord.pendingBattleSummary = nil

        // 10. Clear 3-row formation opening (mixed hero/minion owners prove minions sort by THEIR OWN row!)
        let formationStudents = [
            AutoChessStudentSetup(id: "f1", name: "卫士", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "f2", name: "骑士", classID: "paladin", teamIndex: 0),
            AutoChessStudentSetup(id: "f3", name: "魔剑", classID: "spellblade", teamIndex: 0),
            AutoChessStudentSetup(id: "f4", name: "斥候", classID: "scout", teamIndex: 0),
            AutoChessStudentSetup(id: "f5", name: "游侠", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "f6", name: "法导", classID: "archmage", teamIndex: 0)
        ]
        startOrLog(config: cfg1, students: formationStudents)
        coord.recentToast = nil
        if var eng = coord.engine {
            // Backline mage owns frontline stoneGuardian; frontline tank owns backline goblinArcher!
            eng.grantMinion(to: "f6", species: "stoneGuardian", star: 2)
            eng.grantMinion(to: "f1", species: "goblinArcher", star: 1)
            eng.grantMinion(to: "f3", species: "hopShroom", star: 2)
            _ = eng.beginBattle(stage: 2, catalog: catalog)
            coord.replaceEngineForAudit(eng)
            coord.choreographer.reset()
            coord.choreographer.syncBattleSetup(engine: eng, catalog: catalog)
            coord.choreographer.snapUnitsToEngineForAudit(engine: eng)
        }
        warmSync()
        savePNG(renderStageImage(), name: "10_combat_formation_opening.png")

        // 11. Same squad mid-fight after 2.4s: melee vanguard + mage's stoneGuardian + spellblade physically engaged on mobs!
        if var eng = coord.engine {
            for _ in 0..<12 {
                _ = eng.stepBattle(dt: 0.20, catalog: catalog)
            }
            coord.replaceEngineForAudit(eng)
            coord.choreographer.snapUnitsToEngineForAudit(engine: eng)
        }
        savePNG(renderStageImage(), name: "11_combat_melee_engaged_mob.png")

        // 12. Same squad engaged in semicircular flank wrap right around the Boss!
        if var eng = coord.engine {
            var st = eng.state
            if var b = st.activeBattle, !b.lanes.isEmpty {
                b.lanes[0].mobHP = 0
                b.lanes[0].clearedMobs = true
                b.lanes[0].enemyFrontX = 0.86
                b.lanes[0].bossSpecies = "thornTreant"
                b.lanes[0].bossName = "千年古树精"
                b.lanes[0].frontlineHolding = true
                for (k, var p) in b.lanes[0].unitPositions where p.isMelee {
                    p.depthX = 0.76
                    p.engaged = true
                    p.motion = .engaged
                    b.lanes[0].unitPositions[k] = p
                }
                st.activeBattle = b
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
            coord.choreographer.snapUnitsToEngineForAudit(engine: updated)
        }
        savePNG(renderStageImage(), name: "12_combat_melee_engaged_boss.png")

        // 13. All-backline unscreened squad after 5s: enemies rush straight into the rear exposing mages (-25% DPS)!
        let allRanged = [
            AutoChessStudentSetup(id: "r1", name: "法导", classID: "archmage", teamIndex: 0),
            AutoChessStudentSetup(id: "r2", name: "游侠", classID: "ranger", teamIndex: 0)
        ]
        startOrLog(config: cfg1, students: allRanged)
        if var eng = coord.engine {
            _ = eng.beginBattle(stage: 1, catalog: catalog)
            for _ in 0..<25 {
                _ = eng.stepBattle(dt: 0.20, catalog: catalog)
            }
            coord.replaceEngineForAudit(eng)
            coord.choreographer.reset()
            coord.choreographer.syncBattleSetup(engine: eng, catalog: catalog)
            coord.choreographer.snapUnitsToEngineForAudit(engine: eng)
        }
        warmSync()
        savePNG(renderStageImage(), name: "13_combat_exposed_backline.png")

        // 14. 2-Team Mirror with BOLD Rune-Stone Divider, Perched Shared Mystery Crate, Mid-Air Flung Mob, Flying Bomb & Frost/Giant Effects!
        startOrLog(config: cfg3, students: twoTeamStudents)
        coord.recentToast = nil
        if var eng = coord.engine {
            eng.grantMinion(to: "r1", species: "wolf", star: 2)
            eng.grantMinion(to: "b2", species: "shadowOwl", star: 2)
            _ = eng.beginBattle(stage: 2, catalog: catalog)
            for _ in 0..<10 {
                _ = eng.stepBattle(dt: 0.25, catalog: catalog)
            }
            var st = eng.state
            if var b = st.activeBattle, b.lanes.count == 2 {
                b.timeRemaining = 44
                b.lanes[0].giantBoostRemaining = 5.4
                b.lanes[1].chillRemaining = 4.6
                b.activeBorderCrate = AutoChessBorderCrate(
                    id: UUID(),
                    dividerIndex: 0,
                    contenderLanes: [0, 1],
                    damageProgress: [0: 46, 1: 31],
                    goalDamage: 60,
                    spawnedAtElapsed: 3.5
                )
                st.activeBattle = b
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.reset()
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
            coord.choreographer.snapUnitsToEngineForAudit(engine: updated)
        }
        warmSync()
        do {
            let now = Date()
            coord.choreographer.barrierFlashAt[0] = now.addingTimeInterval(-0.18)
            coord.choreographer.flyingMobs = [
                AutoChessFlyingMob(
                    id: UUID(),
                    species: "hopShroom",
                    from: CGPoint(x: 420, y: 465),
                    to: CGPoint(x: 840, y: 472),
                    fromLane: 0,
                    toLane: 1,
                    dividerIndex: 0,
                    bonusHP: 20,
                    startedAt: now.addingTimeInterval(-0.44),
                    duration: 0.92,
                    arcHeight: 195,
                    spins: 2.6,
                    crossedBarrier: true,
                    landed: false
                )
            ]
            coord.choreographer.flyingGadgets = [
                AutoChessFlyingGadget(
                    id: UUID(),
                    gadget: .prankBomb,
                    spriteName: AutoChessGadgetKind.prankBomb.spriteName,
                    label: "🧨弹跳捣蛋炸弹",
                    from: CGPoint(x: 640, y: 428),
                    to: CGPoint(x: 920, y: 495),
                    dividerIndex: 0,
                    startedAt: now.addingTimeInterval(-0.34),
                    duration: 0.62,
                    arcHeight: 130,
                    crossedBarrier: true
                )
            ]
            coord.choreographer.craters = [
                AutoChessGroundCrater(id: UUID(), x: 845, y: 505, scale: 1.08, createdAt: now.addingTimeInterval(-0.6), tint: .orange)
            ]
            coord.choreographer.projectiles = [
                AutoChessProjectileFX(id: UUID(), clipID: "frost_bolt", playedAt: now.addingTimeInterval(-0.14), from: CGPoint(x: 1120, y: 465), to: CGPoint(x: 790, y: 472), pixelScale: 1.2, delay: 0, flight: 0.32, arc: 35)
            ]
            coord.choreographer.fxList = [
                AutoChessStageFX(id: UUID(), clipID: "holy_sunburst_39", playedAt: now.addingTimeInterval(-0.16), anchor: CGPoint(x: 420, y: 495), pixelScale: 1.4, direction: 1, ownerUnitID: nil)
            ]
            coord.choreographer.activeInterTeamBanner = ("💥 全垒打！红队把小怪拍飞砸进了蓝队阵地！", now)
        }
        savePNG(renderStageImage(), name: "14_combat_2team_divider_fling_crate.png")

        // 15. 3-Team Sky Island Columns with Marble Pillar & Crystal Dividers, Border Crate & Cross-Lane Flung Wolf!
        let cfgSky3 = AutoChessConfig.preset(.standard2h, teamCount: 3, totalStages: 6, mapTheme: .skyIsland)
        startOrLog(config: cfgSky3, students: threeTeamStudents)
        coord.recentToast = nil
        if var eng = coord.engine {
            _ = eng.beginBattle(stage: 2, catalog: catalog)
            var st = eng.state
            if var b = st.activeBattle, b.lanes.count == 3 {
                b.activeBorderCrate = AutoChessBorderCrate(
                    id: UUID(),
                    dividerIndex: 0,
                    contenderLanes: [0, 1],
                    damageProgress: [0: 32, 1: 41],
                    goalDamage: 55,
                    spawnedAtElapsed: 3.5
                )
                st.activeBattle = b
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.reset()
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
            coord.choreographer.snapUnitsToEngineForAudit(engine: updated)
        }
        warmSync()
        do {
            let now = Date()
            coord.choreographer.barrierFlashAt[1] = now.addingTimeInterval(-0.14)
            coord.choreographer.flyingMobs = [
                AutoChessFlyingMob(
                    id: UUID(),
                    species: "wolf",
                    from: CGPoint(x: 725, y: 468),
                    to: CGPoint(x: 1090, y: 478),
                    fromLane: 1,
                    toLane: 2,
                    dividerIndex: 1,
                    bonusHP: 18,
                    startedAt: now.addingTimeInterval(-0.46),
                    duration: 0.92,
                    arcHeight: 175,
                    spins: 2.4,
                    crossedBarrier: true,
                    landed: false
                )
            ]
        }
        savePNG(renderStageImage(), name: "15_combat_3team_sky_dividers.png")

        // 16: New bright glass TV quiz card — flashcard BEFORE reveal (must hide Chinese back / zero spoiler leak)
        let quizFlash = QuizQuestion(
            prompt: "ear",
            options: ["耳朵"],
            answer: 0,
            kind: .flashcard,
            difficulty: 2
        )
        coord.beginQuizSession(context: .bossShield(laneIndex: 0), initialQuestion: quizFlash)
        coord.quizShowAnswer = false
        QuizCardLayout.shared.compact = false
        savePNG(renderStageImage(), name: "16_quiz_tv_flashcard_hidden.png")

        // 17: New bright glass TV quiz card — 4-option choice AFTER reveal (green correct option + explanation)
        let quizChoice = QuizQuestion(
            prompt: "Which animal says \"meow\"?",
            options: ["A dog", "A cat", "A rabbit", "A tiger"],
            answer: 1,
            explanation: "Cat means 小猫，叫声是 meow。",
            kind: .choice,
            difficulty: 2
        )
        coord.beginQuizSession(context: .bossShield(laneIndex: 0), initialQuestion: quizChoice)
        coord.quizShowAnswer = true
        savePNG(renderStageImage(), name: "17_quiz_tv_choice_revealed.png")
        coord.clearQuizFields(closeHostDock: false)

        // 18: Branching 2-Team Meadow World Map — Red mid-roll paused at fork with pulsing upper/lower highlights!
        let cfg18 = AutoChessConfig.preset(.standard2h, teamCount: 2, totalStages: 6, seed: 2026, mapTheme: .meadow)
        let team2Students = [
            AutoChessStudentSetup(id: "r1", name: "红一", classID: "guardian", teamIndex: 0),
            AutoChessStudentSetup(id: "r2", name: "红二", classID: "ranger", teamIndex: 0),
            AutoChessStudentSetup(id: "b1", name: "蓝一", classID: "paladin", teamIndex: 1),
            AutoChessStudentSetup(id: "b2", name: "蓝二", classID: "archmage", teamIndex: 1)
        ]
        startOrLog(config: cfg18, students: team2Students)
        if var eng = coord.engine {
            for _ in 0..<4 { _ = eng.recordAnswer(studentID: "r1", kind: .bookHighlight, catalog: catalog) }
            for _ in 0..<6 { _ = eng.recordAnswer(studentID: "r2", kind: .bookHighlight, catalog: catalog) }
            for _ in 0..<4 { _ = eng.recordAnswer(studentID: "b1", kind: .bookPraise, catalog: catalog) }
            for _ in 0..<5 { _ = eng.recordAnswer(studentID: "b2", kind: .bookHighlight, catalog: catalog) }
            _ = try? eng.equipOrForge(studentID: "r1", itemID: "greatSword", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "r2", itemID: "huntingBow", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "b1", itemID: "runeArmor", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "b2", itemID: "legendaryStaff", catalog: catalog)
            eng.grantMinion(to: "r1", species: "wolf", star: 2)
            eng.grantMinion(to: "r2", species: "goblinArcher", star: 1)
            eng.grantMinion(to: "b1", species: "stoneGuardian", star: 1)
            eng.grantMinion(to: "b2", species: "shadowOwl", star: 2)
            coord.replaceEngineForAudit(eng)
        }
        warmSync()
        if var eng = coord.engine {
            let res = eng.rollMapDice(forTeam: 0, forcedFace: .tailwind4, catalog: catalog)
            coord.replaceEngineForAudit(eng)
            if !res.awaitingBranchChoices.isEmpty {
                coord.mapTurnSequence = AutoChessMapTurnSequence(
                    id: UUID(), teamIndex: 0, face: res.face, totalSteps: res.effectiveSteps,
                    pathNodeIDs: res.pathNodeIDs, landedNodeID: res.landedNode.id,
                    landedNodeKind: res.landedNode.kind, landedNodeTitle: res.landedNode.title,
                    precisionDoubled: false, rewardBadges: [], milestoneClaimed: false,
                    awaitingForkNodeIDs: res.awaitingBranchChoices.map(\.id),
                    remainingStepsAtFork: eng.state.mapBoard?.teamProgress[0]?.remainingStepsAfterFork ?? 3,
                    triggeredSkill: nil, battleTriggered: false,
                    rollsInCycle: res.rollsInCycle, rollsToTriggerBattle: res.rollsToTriggerBattle,
                    phase: .awaitingFork(startedAt: Date())
                )
            }
        }
        let topo18 = AutoChessWorldTopology.build(config: cfg18, board: coord.engine?.state.mapBoard)
        let snap18 = waitMetalSnapshot(topology: topo18, cleared: 0, current: 1)
        savePNG(renderStageImage(staticBackdrop: snap18), name: "18_world_branching_2team_fork.png")
        coord.cancelMapSequence()

        // 19: Beat 4 Landing Reveal on Sky Island (golden sparkly beacon + compact icon+value callout, zero prose!)
        let cfg19 = AutoChessConfig.preset(.standard2h, teamCount: 2, totalStages: 6, seed: 77, mapTheme: .skyIsland)
        startOrLog(config: cfg19, students: team2Students)
        warmSync()
        if var eng = coord.engine {
            var res = eng.rollMapDice(forTeam: 0, forcedFace: .precision1, catalog: catalog)
            if !res.awaitingBranchChoices.isEmpty {
                res = eng.chooseMapBranch(teamIndex: 0, targetNodeID: res.awaitingBranchChoices[0].id, catalog: catalog)
            }
            coord.replaceEngineForAudit(eng)
            coord.mapTurnSequence = AutoChessMapTurnSequence(
                id: UUID(), teamIndex: 0, face: res.face, totalSteps: res.effectiveSteps,
                pathNodeIDs: res.pathNodeIDs, landedNodeID: res.landedNode.id,
                landedNodeKind: res.landedNode.kind, landedNodeTitle: res.landedNode.title,
                precisionDoubled: res.precisionDoubled, rewardBadges: res.rewardBadges,
                milestoneClaimed: res.milestoneClaimed, awaitingForkNodeIDs: [],
                remainingStepsAtFork: 0, triggeredSkill: nil, battleTriggered: false,
                rollsInCycle: res.rollsInCycle, rollsToTriggerBattle: res.rollsToTriggerBattle,
                phase: .landingReveal(startedAt: Date().addingTimeInterval(-0.32))
            )
        }
        let topo19 = AutoChessWorldTopology.build(config: cfg19, board: coord.engine?.state.mapBoard)
        let snap19 = waitMetalSnapshot(topology: topo19, cleared: 0, current: 1)
        savePNG(renderStageImage(staticBackdrop: snap19), name: "19_world_branching_sky_2team.png")
        coord.cancelMapSequence()

        // 20: Complete 22-Species 3D Voxel Bestiary Audit Sheet (Verify EVERY Mob & Boss Matches Its Chinese Name!)
        let allSpecies: [(id: String, name: String, isBoss: Bool)] = [
            ("slime", "捣蛋史莱姆", false),
            ("hopShroom", "蹦跳菇灵", false),
            ("acornBandit", "橡果盗贼鼠", false),
            ("bubbleCrab", "溪畔泡泡蟹", false),
            ("wolf", "森林狼", false),
            ("goblinArcher", "哥布林弓手", false),
            ("stingWasp", "毒刺大黄蜂", false),
            ("brambleSprite", "荆棘藤蔓妖", false),
            ("goblinShaman", "哥布林萨满", false),
            ("emberLizard", "灰烬火蜥蜴", false),
            ("shadowOwl", "影翼夜枭", false),
            ("stoneGuardian", "石像守卫", false),
            ("runeKnight", "符文铠甲兵", false),
            ("crystalGolem", "晶核魔像", true),
            ("frostAlphaWolf", "暗霜狼王", true),
            ("mushroomKing", "巨冠菇王", true),
            ("caveTroll", "洞穴巨魔", true),
            ("goblinWarlord", "哥布林战酋", true),
            ("thornTreant", "千年古树精", true),
            ("ruinDragon", "遗迹魔龙", true),
            ("frostPhoenix", "冰晶霜凰", true),
            ("eclipseBehemoth", "蚀星古巨像", true)
        ]
        let bestiaryView = VStack(spacing: 10) {
            Text("全部 22 种 3D 体素怪物 & Boss 图鉴检视")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(.white)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(196), spacing: 10), count: 6), spacing: 10) {
                ForEach(allSpecies, id: \.id) { entry in
                    VStack(spacing: 4) {
                        if let img = VoxelSpriteBaker.shared.monsterImage(species: entry.id, isBoss: entry.isBoss) {
                            Image(uiImage: img)
                                .interpolation(.high)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 112, height: 102)
                        } else {
                            Color.red.opacity(0.4).frame(width: 112, height: 102)
                        }
                        Text(entry.name)
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(entry.isBoss ? Color.yellow : Color.white)
                        Text("\(entry.id)\(entry.isBoss ? " · BOSS" : "")")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.68))
                    }
                    .frame(width: 192, height: 152)
                    .background(entry.isBoss ? Color(red: 0.24, green: 0.16, blue: 0.30) : Color(red: 0.14, green: 0.18, blue: 0.24), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(entry.isBoss ? Color.orange.opacity(0.75) : Color.cyan.opacity(0.45), lineWidth: 1.5))
                }
            }
        }
        .padding(18)
        .frame(width: 1280, height: 720)
        .background(Color(red: 0.08, green: 0.10, blue: 0.14))
        let bestiaryRenderer = ImageRenderer(content: bestiaryView)
        bestiaryRenderer.scale = 1.0
        bestiaryRenderer.isOpaque = true
        savePNG(bestiaryRenderer.uiImage, name: "20_bestiary_all_22_monsters.png")

        // 21. Rotating 3D Loot-Fly Showcase (equipment spin + minion fly into exact roster slots!)
        startOrLog(config: cfg1, students: soloStudents)
        if var eng = coord.engine {
            _ = try? eng.equipOrForge(studentID: "s1", itemID: "dragonFangSword", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s2", itemID: "galeLongbow", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s3", itemID: "astralCodex", catalog: catalog)
            _ = try? eng.equipOrForge(studentID: "s4", itemID: "aegisArmor", catalog: catalog)
            eng.grantMinion(to: "s2", species: "stoneGuardian", star: 2)
            coord.replaceEngineForAudit(eng)
        }
        warmSync()
        let lootSnap = waitMetalSnapshot(topology: topo1, cleared: 0, current: 1)
        let lootNow = Date()
        coord.mapDiceDisplayFace = nil
        coord.mapDiceRollAt = nil
        coord.activeLootFlies = [
            AutoChessLootFlyItem(studentID: "s1", heroName: "小明", teamIndex: 0, kind: .equipment(itemID: "dragonFangSword", slot: .weapon, name: "龙牙剑", forgeLevel: 1, rarityRank: 4), createdAt: lootNow.addingTimeInterval(-2.65), delay: 0),
            AutoChessLootFlyItem(studentID: "s2", heroName: "小红", teamIndex: 0, kind: .minion(species: "stoneGuardian", star: 2, slotIndex: 0, name: "岩石守卫", isMerge: false), createdAt: lootNow.addingTimeInterval(-2.65), delay: 0)
        ]
        savePNG(renderStageImage(staticBackdrop: lootSnap), name: "21_loot_fly_showcase.png")

        // 27. Metallic Foil Booster Pack Stage (left: SSR card pulling UP out of open pouch at 1.66s, right: SR pack mid-rip at 0.96s!)
        let packNow = Date()
        coord.activeLootFlies = [
            AutoChessLootFlyItem(studentID: "s1", heroName: "小明", teamIndex: 0, kind: .equipment(itemID: "dragonFangSword", slot: .weapon, name: "龙牙剑", forgeLevel: 1, rarityRank: 4), createdAt: packNow.addingTimeInterval(-1.66), delay: 0),
            AutoChessLootFlyItem(studentID: "s2", heroName: "小红", teamIndex: 0, kind: .minion(species: "stoneGuardian", star: 2, slotIndex: 0, name: "岩石守卫", isMerge: false), createdAt: packNow.addingTimeInterval(-0.96), delay: 0)
        ]
        savePNG(renderStageImage(staticBackdrop: lootSnap), name: "27_loot_pack_rip_stage.png")
        coord.activeLootFlies.removeAll()

        // 26. AutoChessSetupSheet 2-team layout verification (UIHostingController snapshot avoids ImageRenderer UIKit Slider crash!)
        let setupSize = CGSize(width: 960, height: 670)
        let setupVC = UIHostingController(rootView: AutoChessSetupSheet(autoChess: coord, initialTeamModeCount: 2, onClose: {}))
        let setupWin = UIWindow(frame: CGRect(origin: .zero, size: setupSize))
        setupWin.rootViewController = setupVC
        setupVC.view.frame = CGRect(origin: .zero, size: setupSize)
        setupWin.makeKeyAndVisible()
        setupVC.view.setNeedsLayout()
        setupVC.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))
        let setupFmt = UIGraphicsImageRendererFormat()
        setupFmt.scale = 1.0
        setupFmt.opaque = true
        let setupImg = UIGraphicsImageRenderer(size: setupSize, format: setupFmt).image { _ in
            setupVC.view.drawHierarchy(in: CGRect(origin: .zero, size: setupSize), afterScreenUpdates: true)
        }
        setupWin.isHidden = true
        setupWin.rootViewController = nil
        savePNG(setupImg, name: "26_setup_sheet_layout.png")

        // 22. Defeat Revival Progress Card & 23. Shield-Break Quiz Card with 10s Timer + Progress Bar!
        coord.pendingBattleSummary = AutoChessBattleSummary(
            stage: 3, totalStages: 8, kind: .standardWave, clearGrade: "F",
            timeRemaining: 0, timeLimit: 60, timedOut: true, winningTeamIndex: nil,
            timeBonusPoints: [:], interTeamEvents: [], isFinalStage: false,
            heroStats: [
                "s1": AutoChessHeroBattleStats(studentID: "s1", heroDamage: 180, minionDamage: 60, shieldBreakDamage: 0, damageTaken: 240, shieldAbsorbed: 30, healingDone: 0, chargeHits: 1, quizCorrect: 1, quizAnswered: 2),
                "s2": AutoChessHeroBattleStats(studentID: "s2", heroDamage: 220, minionDamage: 85, shieldBreakDamage: 0, damageTaken: 90, shieldAbsorbed: 10, healingDone: 0, chargeHits: 0, quizCorrect: 1, quizAnswered: 2)
            ],
            defeated: true,
            postBattleChallenge: AutoChessPostBattleChallenge(mode: .revive, accumulatedScore: 6, targetScore: 12, completed: false, questionsAnswered: 1)
        )
        savePNG(renderStageImage(staticBackdrop: lootSnap), name: "22_defeat_revive_summary.png")
        coord.pendingBattleSummary = nil

        if var eng = coord.engine {
            _ = eng.beginBattle(stage: 3, catalog: catalog)
            var st = eng.state
            if var b = st.activeBattle {
                b.lanes[0].mobHP = 0
                b.lanes[0].shieldActive = true
                b.lanes[0].shieldQuizScore = 6
                b.lanes[0].shieldQuizTarget = 12
                st.activeBattle = b
            }
            let updated = AutoChessEngine(state: st)
            coord.replaceEngineForAudit(updated)
            coord.choreographer.syncBattleSetup(engine: updated, catalog: catalog)
        }
        coord.quizContext = .bossShield(laneIndex: 0)
        coord.quizStars = 2
        coord.quizShowAnswer = false
        coord.quizQuestionDuration = 10
        coord.quizTimerEnabled = true
        coord.quizTimerStartedAt = Date().addingTimeInterval(-3.0)
        coord.activeBankQuestion = QuizQuestion(
            prompt: "Choose the correct word: The knight raised his ___ shield.",
            options: ["golden", "sleepy", "melted", "broken"],
            answer: 0,
            difficulty: 2
        )
        savePNG(renderStageImage(), name: "23_shield_quiz_timer_bar.png")
        coord.clearQuizFields(closeHostDock: false)

        // 24. Beat 1: Tumbling Die Medallion locked on 3 (heroes cleanly held at start tile!)
        // 25. Beat 2: Mid-air parabolic tile hop 1 of 3 (step pips 1..3 + live countdown pill over team!)
        startOrLog(config: cfg18, students: team2Students)
        warmSync()
        if var eng = coord.engine {
            var hopRes = eng.rollMapDice(forTeam: 0, forcedFace: .stride3, catalog: catalog)
            if !hopRes.awaitingBranchChoices.isEmpty {
                hopRes = eng.chooseMapBranch(teamIndex: 0, targetNodeID: hopRes.awaitingBranchChoices[0].id, catalog: catalog)
            }
            coord.replaceEngineForAudit(eng)
            let beatBase = AutoChessMapTurnSequence(
                id: UUID(), teamIndex: 0, face: .stride3, totalSteps: 3,
                pathNodeIDs: hopRes.pathNodeIDs, landedNodeID: hopRes.landedNode.id,
                landedNodeKind: hopRes.landedNode.kind, landedNodeTitle: hopRes.landedNode.title,
                precisionDoubled: false, rewardBadges: hopRes.rewardBadges,
                milestoneClaimed: false, awaitingForkNodeIDs: [], remainingStepsAtFork: 0,
                triggeredSkill: nil, battleTriggered: false,
                rollsInCycle: hopRes.rollsInCycle, rollsToTriggerBattle: hopRes.rollsToTriggerBattle,
                phase: .rollingDice(startedAt: Date().addingTimeInterval(-0.82))
            )
            let topo24 = AutoChessWorldTopology.build(config: cfg18, board: eng.state.mapBoard)
            coord.mapTurnSequence = beatBase
            let snap24 = waitMetalSnapshot(topology: topo24, cleared: 0, current: 1)
            savePNG(renderStageImage(staticBackdrop: snap24), name: "24_world_dice_tumble_beat1.png")

            var hoppingSeq = beatBase
            hoppingSeq.phase = .hopping(startedAt: Date().addingTimeInterval(-0.48))
            coord.mapTurnSequence = hoppingSeq
            let snap25 = waitMetalSnapshot(topology: topo24, cleared: 0, current: 1)
            hoppingSeq.phase = .hopping(startedAt: Date().addingTimeInterval(-0.48))
            coord.mapTurnSequence = hoppingSeq
            savePNG(renderStageImage(staticBackdrop: snap25), name: "25_world_hopping_step_countdown.png")
            coord.cancelMapSequence()
        }

        try? FileManager.default.removeItem(at: tempStoreDir)
        exit(0)
    }
}

