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

    var signature: String {
        "\(theme.rawValue):\(totalStages):\(teamCount)"
    }

    var nodeStageMap: [Int: Int] {
        Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0.stage) })
    }

    static func build(config: AutoChessConfig) -> AutoChessWorldTopology {
        let theme = config.resolvedMapTheme
        let stages = max(4, config.totalStages)
        let teams = config.mode.isTeamMode ? config.mode.teamCount : 1

        var nodes: [AutoChessWorldNode] = []
        var roads: [AutoChessWorldRoad] = []

        func assetSpec(role: AutoChessWorldNode.Role, step: Int) -> (asset: String, width: CGFloat) {
            switch (theme, role) {
            case (.meadow, .camp): return ("CampTent", 105)
            case (.meadow, .combat):
                return step % 2 == 0 ? ("NodeCombatDen", 92) : ("NodeCombatOutpost", 90)
            case (.meadow, .elite): return ("NodeCombatTower", 90)
            case (.meadow, .showdown): return ("NodeBossAltar", 102)
            case (.meadow, .finalBoss): return ("NodeBossSanctum", 104)
            case (.skyIsland, .camp): return ("SkyCampDock", 116)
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
            case (.meadow, .combat): return "第\(stage)关 · 林间哨站"
            case (.meadow, .elite): return "第\(stage)关 · 精英石塔"
            case (.meadow, .showdown): return "第\(stage)关 · 竞技祭坛"
            case (.meadow, .finalBoss): return "第\(stage)关 · 圣殿决战"
            case (.skyIsland, .camp): return "浮空营地"
            case (.skyIsland, .combat): return "第\(stage)关 · 云端哨塔"
            case (.skyIsland, .elite): return "第\(stage)关 · 苍穹堡垒"
            case (.skyIsland, .showdown): return "第\(stage)关 · 浮岛角斗坛"
            case (.skyIsland, .finalBoss): return "第\(stage)关 · 苍穹圣殿"
            }
        }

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
            teamCount: teams
        )
    }

    /// Converts topology into a genuine `SceneDefinition` fed directly to `MeadowLoader`,
    /// `MeadowRoadMask`, `LivingWorld`, and `MeadowShadowRenderer` (real Metal PCF shadows,
    /// river/lake or floating sky archipelago, bridges, waterfalls, dense forests, ambient wildlife).
    func makeSceneDefinition() -> SceneDefinition {
        let baseSeed: UInt64 = theme == .skyIsland ? 739141 : 482917
        let seed = baseSeed ^ (UInt64(totalStages) &* 2654435761) ^ (UInt64(teamCount) &* 40503)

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
                let kind: String = (node.role == .finalBoss || node.role == .showdown) ? "boss" : "combat"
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
    private var renderer: MeadowShadowRenderer?
    private var scene: GameScene?
    private var loadedSignature = ""
    private var loadingSignature = ""
    private var loadGeneration = 0
    private var pendingProgress: (cleared: Int, current: Int, nodeStages: [Int: Int]) = (0, 1, [:])
    private var isMapPaused = false

    private let loadingBackdrop = UIView()
    private let loadingIndicator = UIActivityIndicatorView(style: .medium)
    private let loadingLabel = UILabel()

    var isReady: Bool { renderer != nil && scene != nil && loadingBackdrop.isHidden }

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
            mtk.framebufferOnly = false
            mtk.enableSetNeedsDisplay = false
            mtk.isPaused = true
            mtk.contentScaleFactor = 1
            mtk.drawableSize = CGSize(width: 1280, height: 720)
            mtk.isUserInteractionEnabled = false
            view.addSubview(mtk)
            groundView = mtk
        }

        loadingBackdrop.frame = view.bounds
        loadingBackdrop.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        loadingBackdrop.backgroundColor = UIColor(red: 0.15, green: 0.23, blue: 0.14, alpha: 1)
        view.addSubview(loadingBackdrop)

        loadingIndicator.color = .white
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false
        loadingLabel.font = .systemFont(ofSize: 16, weight: .bold)
        loadingLabel.textColor = UIColor(white: 0.96, alpha: 0.92)
        loadingLabel.text = "正在生成 HD-2D 战役大地图…"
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
        if let scene, scene.size != canvas {
            scene.resizeMapViewport(to: canvas, referenceSize: canvas)
        }
    }

    func configure(topology: AutoChessWorldTopology, clearedStages: Int, currentStage: Int) {
        loadViewIfNeeded()
        pendingProgress = (clearedStages, currentStage, topology.nodeStageMap)

        let bgColor = topology.theme == .skyIsland
            ? UIColor(red: 0.44, green: 0.74, blue: 0.96, alpha: 1)
            : UIColor(red: 0.16, green: 0.25, blue: 0.14, alpha: 1)
        view.backgroundColor = bgColor
        loadingBackdrop.backgroundColor = bgColor

        let sig = topology.signature
        if loadedSignature == sig, let scene {
            scene.syncAutoChessProgress(clearedStages: clearedStages, currentStage: currentStage, nodeStages: topology.nodeStageMap)
            return
        }
        guard loadingSignature != sig else { return }

        loadingSignature = sig
        loadGeneration += 1
        let gen = loadGeneration
        let definition = topology.makeSceneDefinition()

        groundView?.isPaused = true
        loadingBackdrop.isHidden = false
        loadingBackdrop.alpha = 1
        loadingIndicator.startAnimating()
        loadingLabel.text = topology.theme == .skyIsland ? "正在生成天空岛战役群岛…" : "正在生成林地战役大地图…"

        MeadowLoader.load(
            device: groundView?.device,
            definition: definition,
            diagnosticSize: nil,
            progress: { [weak self] _, text in
                guard let self, self.loadGeneration == gen else { return }
                self.loadingLabel.text = text
            }
        ) { [weak self] result in
            guard let self, self.loadGeneration == gen else { return }
            switch result {
            case .success(let prepared):
                let newScene = GameScene(size: CGSize(width: 1280, height: 720))
                newScene.autoChessSandboxMode = true
                newScene.prepare(prepared, progress: { _ in }) { [weak self] in
                    guard let self, self.loadGeneration == gen else { return }
                    guard let mtk = self.groundView, let preparedRenderer = prepared.renderer else { return }
                    newScene.activateForMetalRenderer()
                    newScene.syncAutoChessProgress(
                        clearedStages: self.pendingProgress.cleared,
                        currentStage: self.pendingProgress.current,
                        nodeStages: self.pendingProgress.nodeStages
                    )
                    preparedRenderer.onFirstFrameCompleted = { [weak self] in
                        guard let self, self.loadGeneration == gen else { return }
                        self.loadingIndicator.stopAnimating()
                        UIView.animate(withDuration: 0.22) {
                            self.loadingBackdrop.alpha = 0
                        } completion: { _ in
                            self.loadingBackdrop.isHidden = true
                        }
                    }
                    self.scene = newScene
                    self.renderer = preparedRenderer
                    self.loadedSignature = sig
                    preparedRenderer.start(in: mtk, scene: newScene)
                    mtk.isPaused = self.isMapPaused
                }
            case .failure(let error):
                self.loadingLabel.text = "地图加载失败：\(error.localizedDescription)"
            }
        }
    }

    func setPaused(_ paused: Bool) {
        isMapPaused = paused
        guard loadedSignature != "" else { return }
        groundView?.isPaused = paused
    }

    func reset() {
        loadGeneration += 1
        groundView?.isPaused = true
        groundView?.delegate = nil
        renderer = nil
        scene = nil
        loadedSignature = ""
        loadingSignature = ""
        loadingBackdrop.isHidden = false
        loadingBackdrop.alpha = 1
    }

    /// Renders a single real GPU Metal + SpriteKit frame offscreen (1280×720) for silent visual verification.
    static func renderOffscreenSnapshot(
        topology: AutoChessWorldTopology,
        clearedStages: Int = 0,
        currentStage: Int = 1,
        completion: @escaping (UIImage?) -> Void
    ) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else {
            completion(nil)
            return
        }
        let definition = topology.makeSceneDefinition()
        MeadowLoader.load(
            device: device,
            definition: definition,
            diagnosticSize: nil,
            progress: { _, _ in }
        ) { result in
            guard case .success(let prepared) = result, let renderer = prepared.renderer else {
                completion(nil)
                return
            }
            let size = CGSize(width: 1280, height: 720)
            let scene = GameScene(size: size)
            scene.autoChessSandboxMode = true
            scene.prepare(prepared, progress: { _ in }) {
                scene.activateForMetalRenderer()
                scene.syncAutoChessProgress(
                    clearedStages: clearedStages,
                    currentStage: currentStage,
                    nodeStages: topology.nodeStageMap
                )
                let foreground = SKRenderer(device: device)
                foreground.scene = scene
                foreground.update(atTime: CACurrentMediaTime())
                // Advance one beat so ambient water/lighting & initial SpriteKit layout settle
                foreground.update(atTime: CACurrentMediaTime() + 0.05)

                guard let frame = scene.metalFrame(viewSize: size) else {
                    completion(nil)
                    return
                }
                let width = 1280, height = 720
                let texDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
                texDesc.storageMode = .shared
                texDesc.usage = [.renderTarget, .shaderRead]
                guard let targetTex = device.makeTexture(descriptor: texDesc),
                      let cmd = queue.makeCommandBuffer() else {
                    completion(nil)
                    return
                }
                let pass = MTLRenderPassDescriptor()
                pass.colorAttachments[0].texture = targetTex
                pass.colorAttachments[0].loadAction = .clear
                pass.colorAttachments[0].storeAction = .store

                do {
                    try renderer.encodeComposite(command: cmd, target: pass, frame: frame, foreground: foreground, forceBackground: true)
                    cmd.commit()
                    cmd.waitUntilCompleted()

                    let bytesPerRow = width * 4
                    var bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
                    targetTex.getBytes(&bytes, bytesPerRow: bytesPerRow, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
                    let data = Data(bytes)
                    guard let provider = CGDataProvider(data: data as CFData),
                          let cg = CGImage(
                              width: width,
                              height: height,
                              bitsPerComponent: 8,
                              bitsPerPixel: 32,
                              bytesPerRow: bytesPerRow,
                              space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)),
                              provider: provider,
                              decode: nil,
                              shouldInterpolate: true,
                              intent: .defaultIntent
                          ) else {
                        completion(nil)
                        return
                    }
                    completion(UIImage(cgImage: cg))
                } catch {
                    completion(nil)
                }
            }
        }
    }
}

// MARK: - Dual-Window Safe Metal Map Host & GPU Live Mirror

private struct AutoChessMetalMapHost: UIViewControllerRepresentable {
    let controller: AutoChessWorldMapController
    let topology: AutoChessWorldTopology
    let clearedStages: Int
    let currentStage: Int

    func makeUIViewController(context: Context) -> AutoChessMetalMapContainer {
        AutoChessMetalMapContainer()
    }

    func updateUIViewController(_ container: AutoChessMetalMapContainer, context: Context) {
        controller.configure(topology: topology, clearedStages: clearedStages, currentStage: currentStage)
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

struct AutoChessWorldMapView: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    var teacherPreview: Bool = false
    var externalConnected: Bool = false
    /// Optional pre-rendered Metal world image used by silent offscreen visual audit snapshots.
    var staticBackdropOverride: UIImage? = nil

    var body: some View {
        if let eng = autoChess.engine {
            let state = eng.state
            let topology = AutoChessWorldTopology.build(config: state.config)

            TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
                let now = ctx.date
                let marchElapsed = autoChess.marchActive ? now.timeIntervalSince(autoChess.marchStartedAt) : 0
                let marchProgress = autoChess.marchActive ? min(1.0, max(0.0, marchElapsed / 1.85)) : 0
                // Gentle zoom-in 1.0 -> 1.28 during the final 0.6s of the march into the target node
                let zoomScale: CGFloat = autoChess.marchActive && marchProgress > 0.68
                    ? 1.0 + 0.28 * CGFloat((marchProgress - 0.68) / 0.32)
                    : 1.0
                let focusPt = focusPoint(topology: topology, state: state, marchProgress: marchProgress)
                let offsetX = (640 - focusPt.x) * (zoomScale - 1.0)
                let offsetY = (360 - focusPt.y) * (zoomScale - 1.0)

                ZStack {
                    // 1. REAL Metal + SpriteKit Meadow / Sky Island HD-2D World (zero fake CoreGraphics!)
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
                            currentStage: state.currentStage
                        )
                        .frame(width: 1280, height: 720)
                    }

                    // 2. Cleanly Spaced Heroes Camped Around Node or Marching Along the Real Curved Roads
                    AutoChessWorldSquadOverlay(
                        autoChess: autoChess,
                        topology: topology,
                        state: state,
                        marchProgress: marchProgress,
                        time: now.timeIntervalSinceReferenceDate
                    )
                }
                .frame(width: 1280, height: 720)
                .scaleEffect(zoomScale)
                .offset(x: offsetX, y: offsetY)
                .overlay(alignment: .top) {
                    // 3. Screen-Fixed Node Arrival Banner During March (never collides with top HUD during zoom!)
                    if autoChess.marchActive, marchProgress > 0.55,
                       let destNode = topology.node(forStage: autoChess.marchToStage, lane: 0) {
                        HStack(spacing: 8) {
                            Text("⚔️")
                            Text(destNode.title)
                                .font(.system(size: 20, weight: .black, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20).padding(.vertical, 7)
                        .background(.black.opacity(0.76), in: Capsule())
                        .overlay(Capsule().stroke(MiniGamePalette.goldBright, lineWidth: 2))
                        .padding(.top, 78)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
            }
        }
    }

    private func focusPoint(topology: AutoChessWorldTopology, state: AutoChessState, marchProgress: Double) -> CGPoint {
        if autoChess.marchActive {
            let walkK = CGFloat(min(1.0, marchProgress / 0.68))
            return topology.sampleRoadPoint(
                fromStage: autoChess.marchFromStage,
                toStage: autoChess.marchToStage,
                lane: 0,
                progress: walkK
            )
        }
        return topology.position(stage: state.clearedStages, lane: 0)
    }
}

/// Renders the Auto-Chess heroes (and their leading star minion) cleanly around the active landmark
/// or marching in staggered RPG column formation along the sampled road — ZERO overlapping sprites or labels!
struct AutoChessWorldSquadOverlay: View {
    @ObservedObject var autoChess: AutoChessCoordinator
    let topology: AutoChessWorldTopology
    let state: AutoChessState
    let marchProgress: Double
    let time: Double

    var body: some View {
        let grouped = groupedByLane()
        ZStack {
            ForEach(Array(grouped.keys.sorted()), id: \.self) { lane in
                let laneHeroes = grouped[lane] ?? []
                ForEach(Array(laneHeroes.enumerated()), id: \.element.hero.id) { localIdx, entry in
                    let pos = heroPosition(
                        localIndex: localIdx,
                        laneCount: laneHeroes.count,
                        lane: lane,
                        globalIndex: entry.globalIndex
                    )
                    let student = autoChess.heroStudent(for: entry.hero, index: entry.globalIndex)
                    let teamColor = state.config.mode.isTeamMode
                        ? AutoChessTeamTheme.color(for: lane)
                        : MiniGamePalette.side(entry.globalIndex)
                    let heroH: CGFloat = laneHeroes.count >= 5 ? 48 : 54

                    ZStack(alignment: .bottom) {
                        // Crisp elliptical ground contact shadow
                        Ellipse()
                            .fill(Color.black.opacity(0.36))
                            .frame(width: heroH * 0.62, height: heroH * 0.18)
                            .offset(y: -14)

                        VStack(spacing: 1) {
                            HD2DBattleHero(
                                student: student,
                                height: heroH,
                                action: autoChess.marchActive ? .attack : .ready,
                                ringColor: entry.hero.star >= 5 ? .yellow : teamColor
                            )
                            Text(entry.hero.name)
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6).padding(.vertical, 1.5)
                                .background(Color.black.opacity(0.76), in: Capsule())
                                .overlay(Capsule().stroke(teamColor.opacity(0.85), lineWidth: 1))
                        }
                    }
                    .position(x: pos.x, y: pos.y - heroH * 0.35)
                    .zIndex(Double(pos.y))
                }
            }
        }
        .frame(width: 1280, height: 720)
        .allowsHitTesting(false)
    }

    private func groupedByLane() -> [Int: [(globalIndex: Int, hero: AutoChessHero)]] {
        var dict: [Int: [(Int, AutoChessHero)]] = [:]
        for (idx, h) in state.heroes.enumerated() {
            let lane = state.config.mode.isTeamMode ? h.teamIndex : 0
            dict[lane, default: []].append((idx, h))
        }
        return dict
    }

    private func heroPosition(localIndex: Int, laneCount: Int, lane: Int, globalIndex: Int) -> CGPoint {
        if autoChess.marchActive {
            // Staggered marching caravan along the actual road polyline (zero overlapping nameplates!)
            let leadProgress = CGFloat(min(1.0, marchProgress / 0.68))
            let trailGap = CGFloat(localIndex) * 0.22
            let progress = max(0, min(1, leadProgress - trailGap))
            let roadPt = topology.sampleRoadPoint(
                fromStage: autoChess.marchFromStage,
                toStage: autoChess.marchToStage,
                lane: lane,
                progress: progress
            )
            let lateral: CGFloat = (localIndex % 2 == 0 ? -1 : 1) * (laneCount > 1 ? 18 : 0)
            let bob = abs(sin(time * 13 + Double(globalIndex))) * 5
            return CGPoint(
                x: min(1224, max(56, roadPt.x)),
                y: min(656, max(108, roadPt.y + lateral - CGFloat(bob)))
            )
        }

        // Camped tightly around the active plaza so everyone stays squarely on island turf with zero overlap!
        let campStage = max(0, state.clearedStages)
        let base = topology.position(stage: campStage, lane: lane)
        let perRow = min(laneCount, laneCount <= 3 ? laneCount : (laneCount == 4 ? 2 : 3))
        let row = localIndex / max(1, perRow)
        let col = localIndex % max(1, perRow)
        let colsInRow = min(perRow, laneCount - row * perRow)
        let spacingX: CGFloat = laneCount <= 4 ? 62 : 56
        let spacingY: CGFloat = 42
        let offsetX = (CGFloat(col) - CGFloat(colsInRow - 1) * 0.5) * spacingX
        let offsetY: CGFloat = 6 + CGFloat(row) * spacingY
        let sway = sin(time * 1.4 + Double(globalIndex)) * 2.0
        return CGPoint(
            x: min(1210, max(70, base.x + offsetX + CGFloat(sway))),
            y: min(648, max(125, base.y + offsetY))
        )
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
            let root = AutoChessStageView(
                autoChess: coord,
                teacherPreview: false,
                externalConnected: false,
                staticWorldBackdropOverride: staticBackdrop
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

        func waitMetalSnapshot(topology: AutoChessWorldTopology, cleared: Int, current: Int) -> UIImage? {
            var done = false
            var result: UIImage?
            AutoChessWorldMapController.renderOffscreenSnapshot(topology: topology, clearedStages: cleared, currentStage: current) { img in
                result = img
                done = true
            }
            let deadline = Date().addingTimeInterval(25)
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

        // 1. Meadow World Map (Solo, idle at CampTent)
        let cfg1 = AutoChessConfig.preset(.standard2h, teamCount: 1, totalStages: 8, mapTheme: .meadow)
        startOrLog(config: cfg1, students: soloStudents)
        warmSync()
        let topo1 = AutoChessWorldTopology.build(config: cfg1)
        let snap1 = waitMetalSnapshot(topology: topo1, cleared: 0, current: 1)
        savePNG(snap1, name: "00_raw_metal_meadow.png")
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
        let topo2 = AutoChessWorldTopology.build(config: cfg2)
        let snap2 = waitMetalSnapshot(topology: topo2, cleared: 2, current: 3)
        savePNG(snap2, name: "00_raw_metal_sky.png")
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
        let topo3 = AutoChessWorldTopology.build(config: cfg3)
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
            coord.choreographer.shieldPhases[0] = .idle(Date().addingTimeInterval(-0.5))
        }
        warmSync()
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
            coord.choreographer.shieldPhases[0] = .idle(Date().addingTimeInterval(-0.5))
        }
        warmSync()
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
            coord.choreographer.activeInterTeamBanner = ("⚡ 红队率先清场！全军狂暴 +30%，向对手 Boss 注入护盾干扰！", Date())
        }
        warmSync()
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
        savePNG(renderStageImage(), name: "08_combat_final_boss_tug.png")

        // 9. Post-Battle Victory & Remaining-Time Speed Bonus Settlement Popup!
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
            isFinalStage: false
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

        try? FileManager.default.removeItem(at: tempStoreDir)
        exit(0)
    }
}

