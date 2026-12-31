import SwiftUI
import UIKit
import MetalKit
import UniformTypeIdentifiers

// MARK: - Voxel Lab Controller Bridge

@MainActor
final class VoxelLabController: ObservableObject {
    @Published var preset: VoxelDemoPreset = .meadow
    @Published var autoSun = true
    @Published var sunAngle: Float = -0.68
    @Published var shadowsEnabled = true
    @Published var aoEnabled = true
    @Published var bevelEnabled = true
    @Published var postProcessEnabled = true
    @Published var paused = false
    @Published var stats = VoxelLabStats(fps: 0, voxelCount: 0, triangleCount: 0, shadowSize: 2048, importedName: nil)
    @Published var importedInfo: VoxelImportInfo?
    @Published var alertMessage: String?
    @Published var initError: String?

    let renderer: VoxelLabRenderer?

    init(initialPreset: VoxelDemoPreset = .meadow) {
        if let device = MTLCreateSystemDefaultDevice() {
            do {
                let r = try VoxelLabRenderer(device: device, initialPreset: initialPreset)
                self.renderer = r
                self.sunAngle = r.manualSunAngle
                r.onStats = { [weak self] s in
                    self?.stats = s
                }
                r.onError = { [weak self] msg in
                    self?.alertMessage = msg
                }
            } catch {
                self.renderer = nil
                self.initError = error.localizedDescription
            }
        } else {
            self.renderer = nil
            self.initError = "当前设备不支持 Metal 渲染"
        }
    }

    func selectPreset(_ next: VoxelDemoPreset) {
        preset = next
        guard let renderer else { return }
        renderer.preset = next
        sunAngle = renderer.manualSunAngle
    }

    func syncSettings() {
        guard let renderer else { return }
        renderer.automaticSun = autoSun
        renderer.manualSunAngle = sunAngle
        renderer.shadowsEnabled = shadowsEnabled
        renderer.aoEnabled = aoEnabled
        renderer.bevelEnabled = bevelEnabled
        renderer.postProcessEnabled = postProcessEnabled
        renderer.paused = paused
    }

    func resetCamera() {
        renderer?.resetCamera()
    }

    func importVox(url: URL) {
        guard let renderer else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let info = try renderer.importVox(data: data, name: url.lastPathComponent)
            importedInfo = info
            alertMessage = "已导入 \(info.name)（\(info.sizeX)×\(info.sizeY)×\(info.sizeZ)，\(info.voxelCount) 体素）并摆放到中央广场！"
        } catch {
            alertMessage = "导入失败：\(error.localizedDescription)"
        }
    }

    func clearImported() {
        renderer?.clearImportedVox()
        importedInfo = nil
    }

    func applyImportedAsHero() {
        guard let info = importedInfo, let mesh = renderer?.importedMeshData else { return }
        VoxelCustomAppearanceStore.shared.setHeroOverride(name: info.name, mesh: mesh)
        alertMessage = "已将 \(info.name) 设为全局 3D 英雄外观（自走棋大地图、战斗、小游戏与经典模式实时生效）！"
    }

    func applyImportedAsBoss() {
        guard let info = importedInfo, let mesh = renderer?.importedMeshData else { return }
        VoxelCustomAppearanceStore.shared.setBossOverride(name: info.name, mesh: mesh)
        alertMessage = "已将 \(info.name) 设为全局 3D Boss 外观！"
    }

    func resetCustomAppearances() {
        VoxelCustomAppearanceStore.shared.clearOverrides()
        alertMessage = "已恢复默认 3D 精雕英雄与 Boss 外观。"
    }

    func makeSampleVoxData() -> Data {
        let chest = VoxelProceduralAssets.buildSampleTreasureChestVox()
        return VoxExporter.export(chest)
    }
}

// MARK: - FileDocument for Exporting Sample .vox

private struct VoxSampleDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - UIViewRepresentable MTKView with Orbit / Zoom Gestures

private struct VoxelMetalSurface: UIViewRepresentable {
    let renderer: VoxelLabRenderer

    func makeCoordinator() -> Coordinator { Coordinator(renderer: renderer) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .invalid // Managed internally by VoxelLabRenderer
        view.preferredFramesPerSecond = 30
        view.contentScaleFactor = 1.0
        view.framebufferOnly = true
        view.delegate = renderer

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        view.addGestureRecognizer(pinch)

        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Coordinator: NSObject {
        let renderer: VoxelLabRenderer
        private var startYaw: Float = 0
        private var startPitch: Float = 0
        private var startZoom: Float = 1

        init(renderer: VoxelLabRenderer) {
            self.renderer = renderer
        }

        @objc func handlePan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            if g.state == .began {
                startYaw = renderer.yaw
                startPitch = renderer.pitch
            }
            renderer.yaw = startYaw - Float(t.x) * 0.0085
            renderer.pitch = max(0.28, min(1.32, startPitch + Float(t.y) * 0.0065))
        }

        @objc func handlePinch(_ g: UIPinchGestureRecognizer) {
            if g.state == .began {
                startZoom = renderer.zoom
            }
            renderer.zoom = max(0.55, min(2.2, startZoom * Float(g.scale)))
        }
    }
}

// MARK: - Voxel Lab Main SwiftUI Sheet

struct VoxelLabView: View {
    var initialPreset: VoxelDemoPreset = .meadow
    var onClose: () -> Void
    @StateObject private var controller: VoxelLabController
    @State private var showImporter = false
    @State private var showExporter = false
    @State private var exportDoc = VoxSampleDocument(data: Data())

    init(initialPreset: VoxelDemoPreset = .meadow, onClose: @escaping () -> Void) {
        self.initialPreset = initialPreset
        self.onClose = onClose
        _controller = StateObject(wrappedValue: VoxelLabController(initialPreset: initialPreset))
    }

    var body: some View {
        ZStack {
            Color(red: 0.14, green: 0.18, blue: 0.22).ignoresSafeArea()

            if let renderer = controller.renderer {
                VoxelMetalSurface(renderer: renderer)
                    .ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.yellow)
                    Text(controller.initError ?? "Metal 渲染器初始化失败")
                        .foregroundStyle(.white)
                        .font(.headline)
                }
            }

            VStack(spacing: 0) {
                topBar
                Spacer()
                bottomBar
            }
            .padding(14)
        }
        .onChange(of: controller.autoSun) { _, _ in controller.syncSettings() }
        .onChange(of: controller.sunAngle) { _, _ in controller.syncSettings() }
        .onChange(of: controller.shadowsEnabled) { _, _ in controller.syncSettings() }
        .onChange(of: controller.aoEnabled) { _, _ in controller.syncSettings() }
        .onChange(of: controller.bevelEnabled) { _, _ in controller.syncSettings() }
        .onChange(of: controller.postProcessEnabled) { _, _ in controller.syncSettings() }
        .onChange(of: controller.paused) { _, _ in controller.syncSettings() }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.data, UTType(filenameExtension: "vox") ?? .data],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                controller.importVox(url: url)
            } else if case let .failure(err) = result {
                controller.alertMessage = "选择文件失败：\(err.localizedDescription)"
            }
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDoc,
            contentType: UTType(filenameExtension: "vox") ?? .data,
            defaultFilename: "sample_treasure_chest.vox"
        ) { result in
            switch result {
            case let .success(url):
                controller.alertMessage = "已导出示例宝箱：\(url.lastPathComponent)"
            case let .failure(err):
                controller.alertMessage = "导出失败：\(err.localizedDescription)"
            }
        }
        .alert("3D 体素实验室", isPresented: Binding(
            get: { controller.alertMessage != nil },
            set: { if !$0 { controller.alertMessage = nil } }
        )) {
            Button("好的", role: .cancel) { controller.alertMessage = nil }
        } message: {
            Text(controller.alertMessage ?? "")
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button(action: onClose) {
                Label("返回", systemImage: "xmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.black.opacity(0.55))

            HStack(spacing: 4) {
                ForEach(VoxelDemoPreset.allCases) { item in
                    Button {
                        controller.selectPreset(item)
                    } label: {
                        Label(item.title, systemImage: item.icon)
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(controller.preset == item ? Color.orange.opacity(0.92) : Color.clear, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
            }
            .padding(3)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer(minLength: 8)

            if let info = controller.importedInfo {
                HStack(spacing: 6) {
                    Image(systemName: "cube.fill").foregroundStyle(.yellow)
                    Text(info.name).lineLimit(1)
                    Button("设为英雄") { controller.applyImportedAsHero() }
                        .buttonStyle(.borderedProminent).tint(.green).controlSize(.mini)
                    Button("设为Boss") { controller.applyImportedAsBoss() }
                        .buttonStyle(.borderedProminent).tint(.orange).controlSize(.mini)
                    Button {
                        controller.clearImported()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.6), in: Capsule())
            } else if VoxelCustomAppearanceStore.shared.heroOverrideName != nil || VoxelCustomAppearanceStore.shared.bossOverrideName != nil {
                Button("恢复默认外观") { controller.resetCustomAppearances() }
                    .font(.system(size: 11.5, weight: .bold))
                    .buttonStyle(.bordered)
                    .tint(.yellow)
            }

            Button {
                exportDoc = VoxSampleDocument(data: controller.makeSampleVoxData())
                showExporter = true
            } label: {
                Label("导出示例 .vox", systemImage: "square.and.arrow.up")
                    .font(.system(size: 13, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .tint(.white)

            Button {
                showImporter = true
            } label: {
                Label("导入 .vox", systemImage: "square.and.arrow.down")
                    .font(.system(size: 13, weight: .bold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            toggleChip("移轴光影", icon: "camera.filters", isOn: $controller.postProcessEnabled)
            toggleChip("投影", icon: "sun.max.trianglebadge.exclamationmark", isOn: $controller.shadowsEnabled)
            toggleChip("AO", icon: "circle.lefthalf.filled", isOn: $controller.aoEnabled)
            toggleChip("倒角", icon: "cube", isOn: $controller.bevelEnabled)
            toggleChip("日照动态", icon: "sun.horizon.fill", isOn: $controller.autoSun)

            HStack(spacing: 6) {
                Image(systemName: "sun.max.fill").foregroundStyle(.yellow).font(.caption)
                Slider(value: $controller.sunAngle, in: -1.4...1.4)
                    .frame(width: 110)
                    .onChange(of: controller.sunAngle) { _, _ in
                        if controller.autoSun { controller.autoSun = false }
                    }
            }

            Button {
                controller.paused.toggle()
            } label: {
                Image(systemName: controller.paused ? "play.fill" : "pause.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.18), in: Circle())
            }

            Button {
                controller.resetCamera()
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.18), in: Circle())
            }

            Spacer(minLength: 4)

            Text(String(format: "%.0f FPS · %d 体素 · %d 三角面", controller.stats.fps, controller.stats.voxelCount, controller.stats.triangleCount))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(0.22), lineWidth: 1))
    }

    private func toggleChip(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isOn.wrappedValue ? .black : .white)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(isOn.wrappedValue ? Color.yellow.opacity(0.92) : Color.white.opacity(0.14), in: Capsule())
        }
    }
}
