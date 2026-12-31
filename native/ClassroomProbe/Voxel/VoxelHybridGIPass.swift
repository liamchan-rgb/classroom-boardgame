import Metal
import simd

/// Exact layout match with `VoxelGIUniforms` in `VoxelHybridGIShaders.metal`.
struct VoxelGIUniforms {
    var viewProj: simd_float4x4
    var invViewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var cameraPos: SIMD4<Float>        // xyz = eye, w = fogDensity
    var sunDirTime: SIMD4<Float>       // xyz = unit sun direction (toward sun), w = time
    var sunColorStrength: SIMD4<Float> // rgb = linear sun color, w = godRayStrength
    var skyTop: SIMD4<Float>           // rgb = linear zenith sky, w = fogStart
    var skyHorizon: SIMD4<Float>       // rgb = linear horizon/fog color, w = moodCode
    var giParams: SIMD4<Float>         // x = giBounceStrength, y = aoStrength, z = exposure, w = frameIndex
    var texSize: SIMD4<Float>          // xy = full (W, H), zw = half (hW, hH)

    static func linearizeSRGB(_ c: SIMD3<Float>) -> SIMD3<Float> {
        func f(_ v: Float) -> Float {
            let x = max(0, min(1, v))
            return x <= 0.04045 ? (x / 12.92) : pow((x + 0.055) / 1.055, 2.4)
        }
        return SIMD3(f(c.x), f(c.y), f(c.z))
    }

    static func moodSunAndExposure(_ moodCode: Float) -> (sunLinear: SIMD3<Float>, godRay: Float, exposure: Float, giBounce: Float) {
        if moodCode < 1.5 {
            // 1.0 Sunlit Meadow (rich golden honey key + crisp contrast, zero milky washout!)
            return (SIMD3(1.0, 0.85, 0.56), 0.00075, 0.72, 0.52)
        } else if moodCode < 2.5 {
            // 2.0 Starlit Velvet Night (cool silver moonlight + deep indigo contrast)
            return (SIMD3(0.68, 0.76, 1.0), 0.00055, 0.96, 0.56)
        } else if moodCode < 3.5 {
            // 3.0 Ember Sanctum (copper-amber shafts, crisp obsidian shadow contrast)
            return (SIMD3(1.0, 0.60, 0.32), 0.00105, 0.88, 0.62)
        } else if moodCode < 4.5 {
            // 4.0 Glacier Frost (crisp cool pearl shafts, zero clipping)
            return (SIMD3(0.78, 0.90, 1.0), 0.00065, 0.68, 0.52)
        } else if moodCode < 5.5 {
            // 5.0 Apricot-Rose Dusk / Autumn Outpost (golden-rose god rays!)
            return (SIMD3(1.0, 0.66, 0.38), 0.00135, 0.78, 0.60)
        } else if moodCode < 6.5 {
            // 6.0 Velvet Astral & Antique Gold
            return (SIMD3(0.84, 0.72, 1.0), 0.00075, 0.94, 0.58)
        } else if moodCode < 7.5 {
            // 7.0 Misty Botanical Emerald Woods
            return (SIMD3(0.76, 0.96, 0.78), 0.00095, 0.84, 0.56)
        } else {
            // 8.0 Sky Celestial Porcelain-Cream (airy warm gold key, crisp sky depth, zero whiteout!)
            return (SIMD3(1.0, 0.90, 0.70), 0.00065, 0.66, 0.48)
        }
    }
}

/// Exact layout match with `VoxelPostUniforms` in `VoxelHybridGIShaders.metal`.
struct VoxelPostUniforms {
    var view: SIMD4<Float>
    var tilt: SIMD4<Float>
    var bloom: SIMD4<Float>
    var grade: SIMD4<Float>
    var vignette: SIMD4<Float>
    var haze: SIMD4<Float>
    var shafts: SIMD4<Float>
    var shaftColor: SIMD4<Float>
    var worldOrigin: SIMD4<Float>
}

/// Shared quad-to-triangle index buffer pool and lossless quad packer (6 -> 4 vertices per voxel quad).
enum VoxelQuadPacker {
    static func pack(_ verts: [VoxelVertex]) -> (verts: [VoxelVertex], indexCount: Int, isIndexed: Bool) {
        let count = verts.count
        guard count >= 6 && count % 6 == 0 else {
            return (verts, count, false)
        }
        let quadCount = count / 6
        for q in 0..<quadCount {
            let b = q * 6
            let v0 = verts[b], v2 = verts[b + 2], v3 = verts[b + 3], v4 = verts[b + 4]
            if v0.position != v3.position || v2.position != v4.position ||
               v0.normalMat != v3.normalMat || v2.normalMat != v4.normalMat {
                return (verts, count, false)
            }
        }
        var packed: [VoxelVertex] = []
        packed.reserveCapacity(quadCount * 4)
        for q in 0..<quadCount {
            let b = q * 6
            packed.append(verts[b])
            packed.append(verts[b + 1])
            packed.append(verts[b + 2])
            packed.append(verts[b + 5])
        }
        return (packed, quadCount * 6, true)
    }
}

enum VoxelQuadIndexPool {
    private static let lock = NSLock()
    private static var cache: [ObjectIdentifier: (buffer: MTLBuffer, quadCapacity: Int)] = [:]

    static func sharedBuffer(device: MTLDevice, quadCount: Int) -> MTLBuffer? {
        guard quadCount > 0 else { return nil }
        let key = ObjectIdentifier(device)
        lock.lock()
        defer { lock.unlock() }
        if let entry = cache[key], entry.quadCapacity >= quadCount {
            return entry.buffer
        }
        var cap = max(65536, cache[key]?.quadCapacity ?? 0)
        while cap < quadCount { cap *= 2 }
        var indices = [UInt32]()
        indices.reserveCapacity(cap * 6)
        for q in 0..<UInt32(cap) {
            let base = q * 4
            indices.append(base)
            indices.append(base + 1)
            indices.append(base + 2)
            indices.append(base)
            indices.append(base + 2)
            indices.append(base + 3)
        }
        guard let buf = indices.withUnsafeBytes({ raw in
            device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
        }) else {
            return cache[key]?.buffer
        }
        buf.label = "Voxel shared quad index buffer (\(cap) quads)"
        cache[key] = (buf, cap)
        return buf
    }
}

/// Reusable 60fps Apple Silicon Real-Time Hybrid Voxel GI + Volumetric God Rays + À-Trous + Fast Post-Process Pass.
final class VoxelHybridGIPass {
    let device: MTLDevice
    private let giPSO: MTLComputePipelineState
    private let atrousPSO: MTLComputePipelineState
    private let applyGIPSO: MTLComputePipelineState
    private let compositePSO: MTLComputePipelineState
    private let postDownsamplePSO: MTLComputePipelineState
    private let postBlurPSO: MTLComputePipelineState
    private let finalPostPSO: MTLRenderPipelineState

    private var gColorA: MTLTexture?
    private var gColorB: MTLTexture?
    private var gNormalMat: MTLTexture?
    private var gAlbedo: MTLTexture?
    private var giA: MTLTexture?
    private var giB: MTLTexture?
    private var shaftsA: MTLTexture?
    private var shaftsB: MTLTexture?
    private var postTiltA: MTLTexture?
    private var postTiltB: MTLTexture?
    private var postBloomA: MTLTexture?
    private var postBloomB: MTLTexture?
    private var curW = 0
    private var curH = 0
    private var frameCounter: Float = 0

    init(device: MTLDevice, library: MTLLibrary) throws {
        self.device = device
        func makeCompute(_ name: String) throws -> MTLComputePipelineState {
            guard let fn = library.makeFunction(name: name) else {
                throw ShadowLabError.setup("缺少 Hybrid GI 着色器函数：\(name)")
            }
            return try device.makeComputePipelineState(function: fn)
        }
        self.giPSO = try makeCompute("voxel_hybrid_gi_kernel")
        self.atrousPSO = try makeCompute("voxel_gi_atrous_kernel")
        self.applyGIPSO = try makeCompute("voxel_apply_gi_kernel")
        self.compositePSO = try makeCompute("voxel_hdr_aces_composite_kernel")
        self.postDownsamplePSO = try makeCompute("voxel_post_downsample_kernel")
        self.postBlurPSO = try makeCompute("voxel_post_blur_kernel")

        let postDesc = MTLRenderPipelineDescriptor()
        postDesc.label = "Voxel fast final post composite"
        guard let vFn = library.makeFunction(name: "voxel_final_post_vertex"),
              let fFn = library.makeFunction(name: "voxel_final_post_fragment") else {
            throw ShadowLabError.setup("缺少 Voxel 快速后处理着色器函数")
        }
        postDesc.vertexFunction = vFn
        postDesc.fragmentFunction = fFn
        postDesc.colorAttachments[0].pixelFormat = .bgra8Unorm
        postDesc.depthAttachmentPixelFormat = .invalid
        self.finalPostPSO = try device.makeRenderPipelineState(descriptor: postDesc)
    }

    static func configureMRTPipeline(_ d: MTLRenderPipelineDescriptor) {
        d.colorAttachments[0].pixelFormat = .rg11b10Float
        d.colorAttachments[1].pixelFormat = .rgba8Unorm
        d.colorAttachments[2].pixelFormat = .rgba8Unorm
        d.depthAttachmentPixelFormat = .depth32Float
    }

    static func configureTranslucentHDRPipeline(_ d: MTLRenderPipelineDescriptor) {
        d.colorAttachments[0].pixelFormat = .rg11b10Float
        d.depthAttachmentPixelFormat = .depth32Float
        if let ca = d.colorAttachments[0] {
            ca.isBlendingEnabled = true
            ca.sourceRGBBlendFactor = .sourceAlpha
            ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
            ca.sourceAlphaBlendFactor = .one
            ca.destinationAlphaBlendFactor = .zero
        }
    }

    func ensureTargets(width: Int, height: Int) throws {
        let w = max(16, width), h = max(16, height)
        if curW == w && curH == h && gColorA != nil { return }
        curW = w; curH = h
        // 1/4-resolution GI, volumetric shafts, and tilt-shift/bloom targets
        let gw = max(8, (w + 3) / 4), gh = max(8, (h + 3) / 4)

        func makeTex(_ label: String, _ fmt: MTLPixelFormat, _ tw: Int, _ th: Int, _ usage: MTLTextureUsage) throws -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: tw, height: th, mipmapped: false)
            desc.storageMode = .private
            desc.usage = usage
            guard let t = device.makeTexture(descriptor: desc) else {
                throw ShadowLabError.setup("无法分配 Hybrid GI 纹理：\(label)")
            }
            t.label = label
            return t
        }

        gColorA = try makeTex("VGI gColorA", .rg11b10Float, w, h, [.renderTarget, .shaderRead, .shaderWrite])
        gColorB = try makeTex("VGI gColorB", .rg11b10Float, w, h, [.renderTarget, .shaderRead, .shaderWrite])
        gNormalMat = try makeTex("VGI gNormalMat", .rgba8Unorm, w, h, [.renderTarget, .shaderRead])
        gAlbedo = try makeTex("VGI gAlbedo", .rgba8Unorm, w, h, [.renderTarget, .shaderRead])
        giA = try makeTex("VGI giA", .rgba16Float, gw, gh, [.shaderRead, .shaderWrite])
        giB = try makeTex("VGI giB", .rgba16Float, gw, gh, [.shaderRead, .shaderWrite])
        shaftsA = try makeTex("VGI shaftsA", .rgba16Float, gw, gh, [.shaderRead, .shaderWrite])
        shaftsB = try makeTex("VGI shaftsB", .rgba16Float, gw, gh, [.shaderRead, .shaderWrite])
        postTiltA = try makeTex("VGI postTiltA", .rgba8Unorm, gw, gh, [.shaderRead, .shaderWrite])
        postTiltB = try makeTex("VGI postTiltB", .rgba8Unorm, gw, gh, [.shaderRead, .shaderWrite])
        postBloomA = try makeTex("VGI postBloomA", .rgba8Unorm, gw, gh, [.shaderRead, .shaderWrite])
        postBloomB = try makeTex("VGI postBloomB", .rgba8Unorm, gw, gh, [.shaderRead, .shaderWrite])
    }

    func opaqueRenderPassDescriptor(depthTexture: MTLTexture) throws -> MTLRenderPassDescriptor {
        try ensureTargets(width: depthTexture.width, height: depthTexture.height)
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = gColorA
        p.colorAttachments[0].loadAction = .dontCare
        p.colorAttachments[0].storeAction = .store
        p.colorAttachments[1].texture = gNormalMat
        p.colorAttachments[1].loadAction = .clear
        p.colorAttachments[1].storeAction = .store
        p.colorAttachments[1].clearColor = MTLClearColor(red: 0.5, green: 0.5, blue: 1.0, alpha: 0.0)
        p.colorAttachments[2].texture = gAlbedo
        p.colorAttachments[2].loadAction = .clear
        p.colorAttachments[2].storeAction = .store
        p.colorAttachments[2].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        p.depthAttachment.texture = depthTexture
        p.depthAttachment.loadAction = .clear
        p.depthAttachment.storeAction = .store
        p.depthAttachment.clearDepth = 1.0
        return p
    }

    func translucentRenderPassDescriptor(depthTexture: MTLTexture) -> MTLRenderPassDescriptor {
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = gColorB
        p.colorAttachments[0].loadAction = .load
        p.colorAttachments[0].storeAction = .store
        p.depthAttachment.texture = depthTexture
        p.depthAttachment.loadAction = .load
        p.depthAttachment.storeAction = .dontCare
        return p
    }

    private func dispatch2D(_ enc: MTLComputeCommandEncoder, _ pso: MTLComputePipelineState, _ w: Int, _ h: Int) {
        enc.setComputePipelineState(pso)
        let tg = MTLSize(width: 8, height: 8, depth: 1)
        let grid = MTLSize(width: (w + 7) / 8, height: (h + 7) / 8, depth: 1)
        enc.dispatchThreadgroups(grid, threadsPerThreadgroup: tg)
    }

    func encodeGIPasses(
        command: MTLCommandBuffer,
        depthTexture: MTLTexture,
        shadowMap: MTLTexture,
        uniforms: VoxelGIUniforms
    ) {
        guard let cA = gColorA, let cB = gColorB, let nm = gNormalMat, let alb = gAlbedo,
              let gA = giA, let gB = giB, let sA = shaftsA, let sB = shaftsB,
              let enc = command.makeComputeCommandEncoder() else { return }
        enc.label = "Voxel Hybrid GI & Shafts"

        var u = uniforms
        frameCounter = (frameCounter + 1.0).truncatingRemainder(dividingBy: 64.0)
        u.giParams.w = frameCounter
        u.texSize = SIMD4(Float(curW), Float(curH), Float(gA.width), Float(gA.height))

        // 1. 1/3-res SSGI + Crevice AO + Shadow-Occluded Volumetric God Rays
        enc.setBytes(&u, length: MemoryLayout<VoxelGIUniforms>.stride, index: 0)
        enc.setTexture(cA, index: 0)
        enc.setTexture(nm, index: 1)
        enc.setTexture(depthTexture, index: 2)
        enc.setTexture(shadowMap, index: 3)
        enc.setTexture(gA, index: 4)
        enc.setTexture(sA, index: 5)
        dispatch2D(enc, giPSO, gA.width, gA.height)

        // 2. 2-pass 3×3 edge-stopping À-Trous spatial denoiser (steps 1, 2 -> final output in gA / sA!)
        let passes: [(Int32, MTLTexture, MTLTexture, MTLTexture, MTLTexture)] = [
            (1, gA, sA, gB, sB),
            (2, gB, sB, gA, sA),
        ]
        for (step, giIn, shIn, giOut, shOut) in passes {
            var s = step
            enc.setBytes(&s, length: MemoryLayout<Int32>.stride, index: 0)
            enc.setTexture(giIn, index: 0)
            enc.setTexture(shIn, index: 1)
            enc.setTexture(nm, index: 2)
            enc.setTexture(depthTexture, index: 3)
            enc.setTexture(giOut, index: 4)
            enc.setTexture(shOut, index: 5)
            dispatch2D(enc, atrousPSO, gA.width, gA.height)
        }

        // 3. Apply denoised GI bounce + velvety AO onto linear HDR target (cA -> cB)
        enc.setBytes(&u, length: MemoryLayout<VoxelGIUniforms>.stride, index: 0)
        enc.setTexture(cA, index: 0)
        enc.setTexture(alb, index: 1)
        enc.setTexture(nm, index: 2)
        enc.setTexture(gA, index: 3)
        enc.setTexture(depthTexture, index: 4)
        enc.setTexture(cB, index: 5)
        enc.setTexture(sA, index: 6)
        dispatch2D(enc, applyGIPSO, curW, curH)

        enc.endEncoding()
    }

    func encodeACESComposite(
        command: MTLCommandBuffer,
        outputTexture: MTLTexture,
        depthTexture: MTLTexture,
        uniforms: VoxelGIUniforms
    ) {
        guard let cB = gColorB, let sA = shaftsA,
              let enc = command.makeComputeCommandEncoder() else { return }
        enc.label = "Voxel ACES Filmic Composite"
        var u = uniforms
        enc.setBytes(&u, length: MemoryLayout<VoxelGIUniforms>.stride, index: 0)
        enc.setTexture(cB, index: 0)
        enc.setTexture(sA, index: 1)
        enc.setTexture(depthTexture, index: 2)
        enc.setTexture(outputTexture, index: 3)
        dispatch2D(enc, compositePSO, outputTexture.width, outputTexture.height)
        enc.endEncoding()
    }

    func encodeFastPostComposite(
        command: MTLCommandBuffer,
        finalPass: MTLRenderPassDescriptor,
        outputWidth: Int,
        outputHeight: Int,
        depthTexture: MTLTexture,
        uniforms: VoxelGIUniforms,
        postSettings: MeadowPostProcess.Settings,
        time: Float,
        worldOrigin: SIMD2<Float> = SIMD2(640, 360),
        worldScale: Float = 1.0,
        applyPostProcess: Bool = true
    ) throws {
        guard let cB = gColorB, let sA = shaftsA,
              let tA = postTiltA, let tB = postTiltB,
              let bA = postBloomA, let bB = postBloomB else {
            throw ShadowLabError.setup("Voxel 快速后处理纹理未准备")
        }

        let ps = postSettings
        var pu = VoxelPostUniforms(
            view: SIMD4(Float(outputWidth), Float(outputHeight), ps.bloomThreshold, ps.bloomKnee),
            tilt: SIMD4(ps.focus, ps.clearHalfBand, ps.smallReached, ps.largeReached),
            bloom: SIMD4(ps.bloomSmall + ps.bloomLarge, applyPostProcess ? 1.0 : 0.0, uniforms.giParams.z, time),
            grade: SIMD4(ps.sCurve, ps.saturation, ps.warmHighlights, ps.coolShadows),
            vignette: SIMD4(ps.vignette, ps.vignetteInner, ps.vignetteOuter, 0.0),
            haze: ps.haze,
            shafts: SIMD4(ps.shaftIntensity, Float(time.truncatingRemainder(dividingBy: 3600.0)), ps.shaftPeriod, ps.shaftDrift),
            shaftColor: SIMD4(ps.shaftColor, 0.0),
            worldOrigin: SIMD4(worldOrigin.x, worldOrigin.y, worldScale, 0.0)
        )

        if applyPostProcess {
            guard let cEnc = command.makeComputeCommandEncoder() else {
                throw ShadowLabError.setup("无法创建 Voxel 后处理计算通道")
            }
            cEnc.label = "Voxel Fast Post Downsample & Blur"

            cEnc.setBytes(&pu, length: MemoryLayout<VoxelPostUniforms>.stride, index: 0)
            cEnc.setTexture(cB, index: 0)
            cEnc.setTexture(sA, index: 1)
            cEnc.setTexture(tA, index: 2)
            cEnc.setTexture(bA, index: 3)
            dispatch2D(cEnc, postDownsamplePSO, tA.width, tA.height)

            var axisH = SIMD2<Float>(1.0, 0.0)
            cEnc.setBytes(&axisH, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            cEnc.setTexture(tA, index: 1)
            cEnc.setTexture(bA, index: 2)
            cEnc.setTexture(tB, index: 3)
            cEnc.setTexture(bB, index: 4)
            dispatch2D(cEnc, postBlurPSO, tB.width, tB.height)

            var axisV = SIMD2<Float>(0.0, 1.0)
            cEnc.setBytes(&axisV, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            cEnc.setTexture(tB, index: 1)
            cEnc.setTexture(bB, index: 2)
            cEnc.setTexture(tA, index: 3)
            cEnc.setTexture(bA, index: 4)
            dispatch2D(cEnc, postBlurPSO, tA.width, tA.height)

            cEnc.endEncoding()
        }

        finalPass.colorAttachments[0].loadAction = .dontCare
        finalPass.colorAttachments[0].storeAction = .store
        guard let rEnc = command.makeRenderCommandEncoder(descriptor: finalPass) else {
            throw ShadowLabError.setup("无法创建 Voxel 最终合成渲染通道")
        }
        rEnc.label = "Voxel Fast ACES + Tilt-Shift Composite"
        rEnc.setRenderPipelineState(finalPostPSO)
        var giU = uniforms
        rEnc.setFragmentBytes(&giU, length: MemoryLayout<VoxelGIUniforms>.stride, index: 0)
        rEnc.setFragmentBytes(&pu, length: MemoryLayout<VoxelPostUniforms>.stride, index: 1)
        rEnc.setFragmentTexture(cB, index: 0)
        rEnc.setFragmentTexture(sA, index: 1)
        rEnc.setFragmentTexture(depthTexture, index: 2)
        rEnc.setFragmentTexture(tA, index: 3)
        rEnc.setFragmentTexture(bA, index: 4)
        rEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        rEnc.endEncoding()
    }
}
