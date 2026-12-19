import MetalKit
import UIKit
import simd

// MARK: - Uniform Structs (All SIMD4 / float4x4 — Exact Metal Match)

private struct VoxelFrameUniforms {
    var viewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var sunDirTime: SIMD4<Float>
    var cameraPos: SIMD4<Float>
    var skyTop: SIMD4<Float>
    var skyHorizon: SIMD4<Float>
    var options: SIMD4<Float> // x=shadows, y=1/shadowSize, z=aoStrength, w=bevelStrength
}

private struct VoxelDrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>     // x=emissiveBoost, y=windScale, z=flashWhite, w=animPhase
    var animParams: SIMD4<Float> = .zero // x=mode, y=speed, z=actionProgress, w=moveIntensity/wingRoot
}

struct VoxelImportInfo: Equatable {
    let name: String
    let sizeX: Int
    let sizeY: Int
    let sizeZ: Int
    let voxelCount: Int
    let triangleCount: Int
}

struct VoxelLabStats: Equatable {
    let fps: Double
    let voxelCount: Int
    let triangleCount: Int
    let shadowSize: Int
    let importedName: String?
}

private struct VoxelGPUMesh {
    let opaqueBuffer: MTLBuffer?
    let opaqueCount: Int
    let translucentBuffer: MTLBuffer?
    let translucentCount: Int
}

private struct VoxelDynamicGPU {
    let part: VoxelPartMesh
    let gpu: VoxelGPUMesh
}

// MARK: - Pure-Metal 3D Voxel Renderer (with MeadowPostProcess Tilt-Shift & Atmosphere)

final class VoxelLabRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let shadowSize = 2048

    // Public interactive settings
    var preset: VoxelDemoPreset = .meadow {
        didSet {
            if preset != oldValue {
                rebuildScene(preset: preset)
            }
        }
    }
    var paused = false
    var automaticSun = true
    var manualSunAngle: Float = -0.68
    var shadowsEnabled = true
    var aoEnabled = true
    var bevelEnabled = true
    var postProcessEnabled = true {
        didSet { postProcess.isEnabled = postProcessEnabled }
    }
    var yaw: Float = 0.22
    var pitch: Float = 0.74
    var zoom: Float = 1.0
    var onStats: ((VoxelLabStats) -> Void)?
    var onError: ((String) -> Void)?

    private(set) var elapsed: Float = 0
    private(set) var currentAsset: VoxelSceneAsset!
    private(set) var importedInfo: VoxelImportInfo?

    var currentSunAngle: Float {
        automaticSun ? (currentAsset.defaultSunAngle + sin(elapsed * 0.22) * 0.42) : manualSunAngle
    }

    private let queue: MTLCommandQueue
    private let postProcess: MeadowPostProcess
    private let skyPipeline: MTLRenderPipelineState
    private let shadowPipeline: MTLRenderPipelineState
    private let opaquePipeline: MTLRenderPipelineState
    private let translucentPipeline: MTLRenderPipelineState
    private let depthStateWrite: MTLDepthStencilState
    private let depthStateReadOnly: MTLDepthStencilState
    private let depthStateNone: MTLDepthStencilState
    private let shadowMap: MTLTexture
    private var mainDepthTexture: MTLTexture?

    private var staticGPU: VoxelGPUMesh?
    private var dynamicGPUs: [VoxelDynamicGPU] = []
    private var importedGPU: VoxelGPUMesh?
    private(set) var importedMeshData: VoxelMeshData?
    private var importedScale: Float = 1.0
    private var importedTriangles = 0

    private var lastFrameTime = CACurrentMediaTime()
    private var statsTime = CACurrentMediaTime()
    private var statsFrames = 0
    private let inFlight = DispatchSemaphore(value: 2)
    private let stateLock = NSLock()

    init(device: MTLDevice, initialPreset: VoxelDemoPreset = .meadow) throws {
        self.device = device
        guard let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary() else {
            throw ShadowLabError.setup("无法创建 Metal 命令队列或加载着色器库")
        }
        self.queue = queue
        self.postProcess = try MeadowPostProcess(device: device, library: library, enabled: true)
        Self.applyDioramaPostProcessSettings(to: postProcess)

        // 2048×2048 directional shadow depth map
        let sDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: shadowSize, height: shadowSize, mipmapped: false
        )
        sDesc.storageMode = .private
        sDesc.usage = [.renderTarget, .shaderRead]
        guard let sMap = device.makeTexture(descriptor: sDesc) else {
            throw ShadowLabError.setup("无法分配 3D 体素阴影深度贴图")
        }
        sMap.label = "VoxelLab 2048 shadow map"
        self.shadowMap = sMap

        // Sky backdrop pipeline (bgra8Unorm + depth32Float, no depth write)
        let skyDesc = MTLRenderPipelineDescriptor()
        skyDesc.label = "Voxel sky backdrop"
        skyDesc.vertexFunction = library.makeFunction(name: "voxelSkyVertex")
        skyDesc.fragmentFunction = library.makeFunction(name: "voxelSkyFragment")
        skyDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        skyDesc.depthAttachmentPixelFormat = .depth32Float
        self.skyPipeline = try device.makeRenderPipelineState(descriptor: skyDesc)

        // Shadow depth-only pipeline
        let shDesc = MTLRenderPipelineDescriptor()
        shDesc.label = "Voxel directional shadow pass"
        shDesc.vertexFunction = library.makeFunction(name: "voxelShadowVertex")
        shDesc.fragmentFunction = nil
        shDesc.depthAttachmentPixelFormat = .depth32Float
        self.shadowPipeline = try device.makeRenderPipelineState(descriptor: shDesc)

        // Main opaque voxel pipeline
        let opDesc = MTLRenderPipelineDescriptor()
        opDesc.label = "Voxel opaque pass"
        opDesc.vertexFunction = library.makeFunction(name: "voxelMainVertex")
        opDesc.fragmentFunction = library.makeFunction(name: "voxelMainFragment")
        opDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        opDesc.depthAttachmentPixelFormat = .depth32Float
        self.opaquePipeline = try device.makeRenderPipelineState(descriptor: opDesc)

        // Main translucent voxel pipeline (water, energy shield)
        let trDesc = MTLRenderPipelineDescriptor()
        trDesc.label = "Voxel translucent pass"
        trDesc.vertexFunction = library.makeFunction(name: "voxelMainVertex")
        trDesc.fragmentFunction = library.makeFunction(name: "voxelMainFragment")
        trDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        trDesc.depthAttachmentPixelFormat = .depth32Float
        if let ca = trDesc.colorAttachments[0] {
            ca.isBlendingEnabled = true
            ca.sourceRGBBlendFactor = .sourceAlpha
            ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
            ca.sourceAlphaBlendFactor = .one
            ca.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        self.translucentPipeline = try device.makeRenderPipelineState(descriptor: trDesc)

        let dsWrite = MTLDepthStencilDescriptor()
        dsWrite.depthCompareFunction = .lessEqual
        dsWrite.isDepthWriteEnabled = true
        self.depthStateWrite = device.makeDepthStencilState(descriptor: dsWrite)!

        let dsRead = MTLDepthStencilDescriptor()
        dsRead.depthCompareFunction = .lessEqual
        dsRead.isDepthWriteEnabled = false
        self.depthStateReadOnly = device.makeDepthStencilState(descriptor: dsRead)!

        let dsNone = MTLDepthStencilDescriptor()
        dsNone.depthCompareFunction = .always
        dsNone.isDepthWriteEnabled = false
        self.depthStateNone = device.makeDepthStencilState(descriptor: dsNone)!

        self.preset = initialPreset
        super.init()
        rebuildScene(preset: initialPreset)
    }

    private static func applyDioramaPostProcessSettings(to pp: MeadowPostProcess) {
        var s = MeadowPostProcess.Settings.hd2d
        s.focus = 0.52
        s.clearHalfBand = 0.24
        s.smallReached = 0.40
        s.largeReached = 0.62
        s.tiltSmallSigma = 0.0022
        s.tiltLargeSigma = 0.0056
        s.bloomThreshold = 0.80
        s.bloomKnee = 0.18
        s.bloomSmall = 0.26
        s.bloomLarge = 0.15
        s.sCurve = 0.30
        s.saturation = 1.14
        s.warmHighlights = 0.026
        s.coolShadows = 0.028
        s.vignette = 0.28
        s.shaftIntensity = 0.062
        pp.settings = s
    }

    private func makeGPUMesh(opaque: [VoxelVertex], translucent: [VoxelVertex]) -> VoxelGPUMesh {
        let opBuf: MTLBuffer? = opaque.isEmpty ? nil : opaque.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = translucent.isEmpty ? nil : translucent.withUnsafeBytes { raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }
        return VoxelGPUMesh(
            opaqueBuffer: opBuf,
            opaqueCount: opaque.count,
            translucentBuffer: trBuf,
            translucentCount: translucent.count
        )
    }

    func rebuildScene(preset: VoxelDemoPreset) {
        let asset = VoxelProceduralAssets.build(preset: preset)
        let sGPU = makeGPUMesh(opaque: asset.staticOpaque, translucent: asset.staticTranslucent)
        let dGPUs = asset.dynamicParts.map { part in
            VoxelDynamicGPU(part: part, gpu: makeGPUMesh(opaque: part.opaqueVertices, translucent: part.translucentVertices))
        }
        stateLock.lock()
        currentAsset = asset
        staticGPU = sGPU
        dynamicGPUs = dGPUs
        yaw = asset.defaultYaw
        pitch = asset.defaultPitch
        zoom = 1.0
        manualSunAngle = asset.defaultSunAngle
        postProcess.settings.haze = asset.hazeColor
        stateLock.unlock()
    }

    func resetCamera() {
        guard let asset = currentAsset else { return }
        yaw = asset.defaultYaw
        pitch = asset.defaultPitch
        zoom = 1.0
    }

    // MARK: - .vox Runtime Import

    @discardableResult
    func importVox(data: Data, name: String) throws -> VoxelImportInfo {
        let parsed = try VoxImporter.parse(data: data)
        let grid = parsed.grid
        let bounds = grid.trimmedBounds() ?? VoxelBounds(minX: 0, minY: 0, minZ: 0, maxX: grid.sizeX - 1, maxY: grid.sizeY - 1, maxZ: grid.sizeZ - 1)
        let centerX = Float(bounds.minX + bounds.maxX + 1) * 0.5
        let centerY = Float(bounds.minY + bounds.maxY + 1) * 0.5
        let offset = SIMD3<Float>(-centerX, -centerY, -Float(bounds.minZ))
        let mesh = VoxelMesher.mesh(grid, originOffset: offset, voxelScale: 1.0)
        let gpu = makeGPUMesh(opaque: mesh.opaqueVertices, translucent: mesh.translucentVertices)
        let maxFootprint = Float(max(1, max(bounds.sizeX, bounds.sizeY)))
        let targetWidth = currentAsset?.pedestalTargetWidth ?? 4.8
        let computedScale = min(0.60, max(0.06, targetWidth / maxFootprint))
        let tris = (mesh.opaqueVertices.count + mesh.translucentVertices.count) / 3

        let info = VoxelImportInfo(
            name: name,
            sizeX: bounds.sizeX,
            sizeY: bounds.sizeY,
            sizeZ: bounds.sizeZ,
            voxelCount: parsed.voxelCount,
            triangleCount: tris
        )
        stateLock.lock()
        importedGPU = gpu
        importedMeshData = mesh
        importedScale = computedScale
        importedTriangles = tris
        importedInfo = info
        stateLock.unlock()
        return info
    }

    func clearImportedVox() {
        stateLock.lock()
        importedGPU = nil
        importedMeshData = nil
        importedInfo = nil
        importedTriangles = 0
        stateLock.unlock()
    }

    private func totalTriangles() -> Int {
        var verts = (staticGPU?.opaqueCount ?? 0) + (staticGPU?.translucentCount ?? 0)
        for d in dynamicGPUs {
            verts += d.gpu.opaqueCount + d.gpu.translucentCount
        }
        return verts / 3 + importedTriangles
    }

    private func ensureMainDepth(width: Int, height: Int) throws -> MTLTexture {
        if let existing = mainDepthTexture, existing.width == width, existing.height == height {
            return existing
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float, width: width, height: height, mipmapped: false
        )
        desc.storageMode = .private
        desc.usage = .renderTarget
        guard let tex = device.makeTexture(descriptor: desc) else {
            throw ShadowLabError.setup("无法分配主渲染深度缓冲区")
        }
        tex.label = "VoxelLab main depth"
        mainDepthTexture = tex
        return tex
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if !paused {
            elapsed += Float(min(0.1, max(0.0, now - lastFrameTime)))
        }
        lastFrameTime = now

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

        command.label = "VoxelLab Metal frame"
        do {
            try encodeFrame(command: command, finalPass: passDescriptor, width: w, height: h, time: elapsed)
            let sem = inFlight
            command.addCompletedHandler { [weak self] buf in
                sem.signal()
                if let err = buf.error {
                    DispatchQueue.main.async { self?.onError?(err.localizedDescription) }
                }
            }
            command.present(drawable)
            command.commit()

            statsFrames += 1
            if now - statsTime >= 0.8 {
                let fps = Double(statsFrames) / max(0.001, now - statsTime)
                let stats = VoxelLabStats(
                    fps: fps,
                    voxelCount: (currentAsset?.voxelCount ?? 0) + (importedInfo?.voxelCount ?? 0),
                    triangleCount: totalTriangles(),
                    shadowSize: shadowSize,
                    importedName: importedInfo?.name
                )
                DispatchQueue.main.async { [weak self] in
                    self?.onStats?(stats)
                }
                statsTime = now
                statsFrames = 0
            }
        } catch {
            inFlight.signal()
            onError?(error.localizedDescription)
        }
    }

    // MARK: - Math Helpers (Right-Handed Z-Up, Metal NDC Z in 0...1)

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

    private static func dynamicTransform(for part: VoxelPartMesh, time: Float) -> (simd_float4x4, SIMD4<Float>) {
        var pos = part.basePosition
        var rotX: Float = 0
        var rotZ: Float = 0
        var rotY: Float = 0
        var scaleVec = SIMD3<Float>(repeating: part.scale)
        var tint = part.tint

        switch part.animation {
        case .none:
            break
        case let .orbitWalk(center, rx, ry, speed, phase, bob):
            let ang = time * speed + phase
            pos = SIMD3(center.x + cos(ang) * rx, center.y + sin(ang) * ry, center.z + abs(sin(ang * 5.0)) * bob)
            // Face travel tangent (hero mesh front is -Y)
            let dx = -sin(ang) * rx
            let dy = cos(ang) * ry
            rotZ = atan2(dy, dx) + Float.pi * 0.5
        case .limbSwing:
            break
        case let .idleBounce(amp, speed, phase):
            let wave = sin(time * speed + phase)
            pos.z += max(0, wave) * amp
            let squash = 1.0 + wave * 0.06
            scaleVec = SIMD3(part.scale / sqrt(max(0.5, squash)), part.scale / sqrt(max(0.5, squash)), part.scale * squash)
        case let .rotateZ(speed, bobAmp, bobSpeed):
            rotZ = time * speed
            pos.z += sin(time * bobSpeed) * bobAmp
        case let .orbitRing(tiltX, tiltY, speed, phase, bobAmp, bobSpeed):
            rotX = tiltX
            rotY = tiltY
            rotZ = time * speed + phase
            pos.z += sin(time * bobSpeed) * bobAmp
        case let .floatCloud(amp, speed, phase):
            pos.x += sin(time * speed + phase) * amp
            pos.z += cos(time * speed * 0.7 + phase) * (amp * 0.25)
        case let .bannerWave(speed, phase):
            rotZ = sin(time * speed + phase) * 0.26
        case .campfireFlicker:
            let f = 0.88 + 0.18 * sin(time * 11.0) + 0.10 * cos(time * 17.0)
            scaleVec = SIMD3(part.scale * (0.95 + 0.08 * sin(time * 9.0)), part.scale * 0.96, part.scale * f)
            tint = SIMD4(1.0, 0.9 + 0.1 * sin(time * 13.0), 0.78, 1.0)
        case let .waterDrop(baseZ, span, speed, phase):
            let frac = (time * speed + phase).truncatingRemainder(dividingBy: 1.0)
            pos.z = baseZ + (1.0 - frac) * span
        case .weaponBob:
            rotY = sin(time * 3.0) * 0.12
        }

        let model = Self.translation(pos) * Self.rotationX(rotX) * Self.rotationY(rotY) * Self.rotationZ(rotZ) * Self.scale(scaleVec)
        return (model, tint)
    }

    // MARK: - Frame Encoding (Shadow Pass -> Main 3D Pass -> MeadowPostProcess)

    private func encodeFrame(
        command: MTLCommandBuffer,
        finalPass: MTLRenderPassDescriptor,
        width: Int,
        height: Int,
        time: Float
    ) throws {
        stateLock.lock()
        let asset = currentAsset!
        let sGPU = staticGPU
        let dGPUs = dynamicGPUs
        let impGPU = importedGPU
        let impScale = importedScale
        let curYaw = yaw
        let curPitch = max(0.28, min(1.32, pitch))
        let curZoom = max(0.55, min(2.2, zoom))
        stateLock.unlock()

        let aspect = Float(width) / max(1.0, Float(height))
        let target = asset.cameraTarget
        let dist = asset.defaultDistance / curZoom
        let horiz = cos(curPitch) * dist
        // Camera rests at -Y looking +Y so hero front (-Y) faces the viewer cleanly
        let eye = target + SIMD3<Float>(sin(curYaw) * horiz, -cos(curYaw) * horiz, sin(curPitch) * dist)
        let viewMat = ShadowLabMath.lookAt(eye: eye, target: target, up: SIMD3(0, 0, 1))
        let projMat = Self.perspective(fovY: 30.0 * .pi / 180.0, aspect: aspect, near: 2.0, far: 220.0)
        let viewProj = projMat * viewMat

        // Sun shines from front-left-above so shadows fan cleanly behind right
        let sunAngle = currentSunAngle
        let sunDir = simd_normalize(SIMD3<Float>(sin(sunAngle) * 0.90, -0.58 + cos(sunAngle) * 0.35, 1.18))

        // Texel-snapped orthographic shadow frustum
        let halfSpan: Float = 26.0
        let lightTarget = SIMD3<Float>(0, 0, 2.0)
        let lightView = ShadowLabMath.lookAt(eye: lightTarget + sunDir * 48.0, target: lightTarget, up: SIMD3(0, 0, 1))
        let lightProj = ShadowLabMath.orthographic(halfWidth: halfSpan, halfHeight: halfSpan, near: 1.0, far: 110.0)
        let lightViewProj = lightProj * lightView

        var frameUniforms = VoxelFrameUniforms(
            viewProj: viewProj,
            lightViewProj: lightViewProj,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(eye, asset.fogDensity),
            skyTop: SIMD4(asset.skyTop, 1.0),
            skyHorizon: SIMD4(asset.skyHorizon, 1.0),
            options: SIMD4(
                shadowsEnabled ? 1.0 : 0.0,
                1.0 / Float(shadowSize),
                aoEnabled ? 0.92 : 0.0,
                bevelEnabled ? 0.85 : 0.0
            )
        )

        let identity = matrix_identity_float4x4

        // Precompute dynamic draw calls (keep patrolling hero beside plaza when an imported .vox is displayed)
        var dynamicDraws: [(VoxelGPUMesh, VoxelDrawUniforms)] = []
        dynamicDraws.reserveCapacity(dGPUs.count + 1)
        for (idx, item) in dGPUs.enumerated() {
            if impGPU != nil && item.part.name == "heroKnight" {
                continue
            }
            let (m, tint) = Self.dynamicTransform(for: item.part, time: time)
            let pName = item.part.name.lowercased()
            let animP: SIMD4<Float>
            if pName.contains("hero") || pName.contains("knight") || pName.contains("mage") || pName.contains("ranger") {
                animP = SIMD4(2, 10.5, 0, pName.contains("hero") ? 1.0 : 0.0)
            } else if pName.contains("slime") || pName.contains("shroom") {
                animP = SIMD4(7, 5.2, 0, 1.0)
            } else if pName.contains("boss") && !pName.contains("shield") && !pName.contains("ring") {
                animP = SIMD4(3, 2.4, 0, 1.0)
            } else if pName.contains("banner") || pName.contains("flag") {
                animP = SIMD4(9, 0, 0, 0)
            } else {
                animP = .zero
            }
            let u = VoxelDrawUniforms(
                model: m,
                normalMatrix: m,
                tint: tint,
                params: SIMD4(item.part.emissiveBoost, 1.0, 0.0, Float(idx) * 1.1),
                animParams: animP
            )
            dynamicDraws.append((item.gpu, u))
        }
        var importedDraw: (VoxelGPUMesh, VoxelDrawUniforms)? = nil
        if let imp = impGPU {
            let m = Self.translation(asset.pedestalCenter) * Self.rotationZ(sin(time * 0.45) * 0.35) * Self.scale(SIMD3(repeating: impScale))
            importedDraw = (imp, VoxelDrawUniforms(model: m, normalMatrix: m, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0)))
        }

        // 1. Directional Shadow Depth Pass
        if shadowsEnabled {
            let shPass = MTLRenderPassDescriptor()
            shPass.depthAttachment.texture = shadowMap
            shPass.depthAttachment.loadAction = .clear
            shPass.depthAttachment.storeAction = .store
            shPass.depthAttachment.clearDepth = 1.0
            guard let shEnc = command.makeRenderCommandEncoder(descriptor: shPass) else {
                throw ShadowLabError.setup("无法创建阴影通道")
            }
            shEnc.label = "Voxel shadow depth"
            shEnc.setRenderPipelineState(shadowPipeline)
            shEnc.setDepthStencilState(depthStateWrite)
            shEnc.setCullMode(.back)
            shEnc.setFrontFacing(.counterClockwise)
            shEnc.setVertexBytes(&frameUniforms, length: MemoryLayout<VoxelFrameUniforms>.stride, index: 1)

            if let s = sGPU, let buf = s.opaqueBuffer, s.opaqueCount > 0 {
                var drawU = VoxelDrawUniforms(model: identity, normalMatrix: identity, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0))
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
                shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: s.opaqueCount)
            }
            for (gpu, var drawU) in dynamicDraws {
                if let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 {
                    shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                    shEnc.setVertexBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
                    shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
                }
            }
            if let (imp, impU) = importedDraw, let buf = imp.opaqueBuffer, imp.opaqueCount > 0 {
                var u = impU
                shEnc.setVertexBuffer(buf, offset: 0, index: 0)
                shEnc.setVertexBytes(&u, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
                shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: imp.opaqueCount)
            }
            shEnc.endEncoding()
        }

        // 2. Main 3D Pass (renders into MeadowPostProcess offscreen target when enabled)
        let depthTex = try ensureMainDepth(width: width, height: height)
        let mainPass: MTLRenderPassDescriptor
        if postProcessEnabled {
            let worldTarget = try postProcess.worldTarget(width: width, height: height)
            let p = MTLRenderPassDescriptor()
            p.colorAttachments[0].texture = worldTarget
            p.colorAttachments[0].loadAction = .dontCare
            p.colorAttachments[0].storeAction = .store
            p.depthAttachment.texture = depthTex
            p.depthAttachment.loadAction = .clear
            p.depthAttachment.storeAction = .dontCare
            p.depthAttachment.clearDepth = 1.0
            mainPass = p
        } else {
            finalPass.colorAttachments[0].loadAction = .dontCare
            finalPass.colorAttachments[0].storeAction = .store
            finalPass.depthAttachment.texture = depthTex
            finalPass.depthAttachment.loadAction = .clear
            finalPass.depthAttachment.storeAction = .dontCare
            finalPass.depthAttachment.clearDepth = 1.0
            mainPass = finalPass
        }

        guard let enc = command.makeRenderCommandEncoder(descriptor: mainPass) else {
            throw ShadowLabError.setup("无法创建 3D 体素主渲染通道")
        }
        enc.label = "Voxel 3D main pass"

        // 2a. Sky Gradient
        enc.setRenderPipelineState(skyPipeline)
        enc.setDepthStencilState(depthStateNone)
        enc.setCullMode(.none)
        enc.setFragmentBytes(&frameUniforms, length: MemoryLayout<VoxelFrameUniforms>.stride, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        // 2b. Opaque Voxel Geometry
        enc.setRenderPipelineState(opaquePipeline)
        enc.setDepthStencilState(depthStateWrite)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameUniforms, length: MemoryLayout<VoxelFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameUniforms, length: MemoryLayout<VoxelFrameUniforms>.stride, index: 1)
        enc.setFragmentTexture(shadowMap, index: 0)

        if let s = sGPU, let buf = s.opaqueBuffer, s.opaqueCount > 0 {
            var drawU = VoxelDrawUniforms(model: identity, normalMatrix: identity, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0))
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: s.opaqueCount)
        }
        for (gpu, var drawU) in dynamicDraws {
            if let buf = gpu.opaqueBuffer, gpu.opaqueCount > 0 {
                enc.setVertexBuffer(buf, offset: 0, index: 0)
                enc.setVertexBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
                enc.setFragmentBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.opaqueCount)
            }
        }
        if let (imp, impU) = importedDraw, let buf = imp.opaqueBuffer, imp.opaqueCount > 0 {
            var u = impU
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&u, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&u, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: imp.opaqueCount)
        }

        // 2c. Translucent Voxel Geometry (Water, Spherical Energy Shield — back-face culled to prevent interior double-stacking)
        enc.setRenderPipelineState(translucentPipeline)
        enc.setDepthStencilState(depthStateReadOnly)
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)

        if let s = sGPU, let buf = s.translucentBuffer, s.translucentCount > 0 {
            var drawU = VoxelDrawUniforms(model: identity, normalMatrix: identity, tint: SIMD4(1, 1, 1, 1), params: SIMD4(0, 1, 0, 0))
            enc.setVertexBuffer(buf, offset: 0, index: 0)
            enc.setVertexBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
            enc.setFragmentBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: s.translucentCount)
        }
        for (gpu, var drawU) in dynamicDraws {
            if let buf = gpu.translucentBuffer, gpu.translucentCount > 0 {
                enc.setVertexBuffer(buf, offset: 0, index: 0)
                enc.setVertexBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
                enc.setFragmentBytes(&drawU, length: MemoryLayout<VoxelDrawUniforms>.stride, index: 2)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: gpu.translucentCount)
            }
        }
        enc.endEncoding()

        // 3. Reuse MeadowPostProcess for authentic Tilt-Shift, Bloom, Warm Haze, Shafts, Grade & Vignette!
        if postProcessEnabled {
            let vp = MeadowViewport(
                size: CGSize(width: width, height: height),
                center: CGPoint(x: 640 + Double(curYaw * 160), y: 360),
                scale: CGFloat(curZoom)
            )
            try postProcess.encode(command: command, target: finalPass, camera: vp, time: TimeInterval(time))
        }
    }

    // MARK: - Offscreen Snapshot for Automated Visual Review

    func renderSnapshot(width: Int = 1280, height: Int = 720, time: Float = 1.6) throws -> UIImage {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false
        )
        desc.usage = [.renderTarget]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc),
              let command = queue.makeCommandBuffer() else {
            throw ShadowLabError.setup("无法分配离屏审图纹理")
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        try encodeFrame(command: command, finalPass: pass, width: width, height: height, time: time)
        command.commit()
        command.waitUntilCompleted()
        if let err = command.error { throw err }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(
                raw.baseAddress!,
                bytesPerRow: width * 4,
                from: MTLRegionMake2D(0, 0, width, height),
                mipmapLevel: 0
            )
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(
                width: width, height: height,
                bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else {
            throw ShadowLabError.setup("离屏 PNG 图像生成失败")
        }
        return UIImage(cgImage: cg)
    }
}

// MARK: - Silent Offscreen Visual Audit Entry (`-voxelVisualReview <dir>`)

enum VoxelLabVisualAudit {
    static func runAndExit(outputDirectory: String) {
        let dir = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let device = MTLCreateSystemDefaultDevice() else {
                throw ShadowLabError.setup("无可用 Metal GPU 设备")
            }
            let renderer = try VoxelLabRenderer(device: device, initialPreset: .meadow)
            var report: [[String: Any]] = []

            func capture(_ file: String, preset: VoxelDemoPreset, time: Float) throws {
                if renderer.preset != preset { renderer.preset = preset }
                let img = try renderer.renderSnapshot(width: 1280, height: 720, time: time)
                guard let png = img.pngData() else { throw ShadowLabError.setup("PNG 编码失败") }
                let outURL = dir.appendingPathComponent(file)
                try png.write(to: outURL, options: .atomic)
                report.append([
                    "file": file,
                    "preset": preset.rawValue,
                    "voxelCount": renderer.currentAsset.voxelCount + (renderer.importedInfo?.voxelCount ?? 0),
                    "imported": renderer.importedInfo?.name ?? NSNull(),
                    "bytes": png.count
                ])
            }

            try capture("01_meadow_diorama.png", preset: .meadow, time: 1.4)
            try capture("02_sky_island_diorama.png", preset: .skyIsland, time: 1.8)
            try capture("03_battle_arena_diorama.png", preset: .battleArena, time: 2.1)

            // Export sample .vox -> parse back -> import onto Meadow central stone plaza!
            let chestGrid = VoxelProceduralAssets.buildSampleTreasureChestVox()
            let voxData = VoxExporter.export(chestGrid)
            let voxURL = dir.appendingPathComponent("sample_treasure_chest.vox")
            try voxData.write(to: voxURL, options: .atomic)

            renderer.preset = .meadow
            let imported = try renderer.importVox(data: voxData, name: "sample_treasure_chest.vox")
            // Zoom slightly in so the imported .vox treasure chest on the plaza reads super clearly
            renderer.zoom = 1.45
            renderer.yaw = 0.25
            renderer.pitch = 0.62
            try capture("04_vox_import_roundtrip.png", preset: .meadow, time: 0.6)

            renderer.clearImportedVox()
            renderer.preset = .battleArena
            renderer.zoom = 1.95
            renderer.yaw = 0.08
            renderer.pitch = 0.52
            try capture("05_boss_shield_closeup.png", preset: .battleArena, time: 2.1)

            let summary: [String: Any] = [
                "device": device.name,
                "shadowSize": renderer.shadowSize,
                "exportedVoxBytes": voxData.count,
                "importedVox": [
                    "name": imported.name,
                    "size": [imported.sizeX, imported.sizeY, imported.sizeZ],
                    "voxelCount": imported.voxelCount,
                    "triangles": imported.triangleCount
                ],
                "captures": report
            ]
            let json = try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys])
            try json.write(to: dir.appendingPathComponent("summary.json"), options: .atomic)
            exit(0)
        } catch {
            fputs("VoxelLabVisualAudit FAILED: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
}
