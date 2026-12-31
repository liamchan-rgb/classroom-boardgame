import Metal
import UIKit
import simd

private struct VBPTUniforms {
    var cameraPos: SIMD4<Float>
    var camRight: SIMD4<Float>
    var camUp: SIMD4<Float>
    var camForward: SIMD4<Float>
    var worldOrigin: SIMD4<Int32>
    var worldDims: SIMD4<Int32>
    var brickDims: SIMD4<Int32>
    var sunDir: SIMD4<Float>
    var sunColor: SIMD4<Float>
    var skyZenith: SIMD4<Float>
    var skyHorizon: SIMD4<Float>
    var frameParams: SIMD4<Float>
    var postParams: SIMD4<Float>
}

/// Progressive 64-spp 2-level Sparse-Brick Voxel Path Tracer for `VoxelArtReviewBench` hero inspection.
/// Automatically converges & pauses (`isConverged == true`) for 0% idle GPU burn!
final class VoxelBenchPathTracer {
    static let emptyBrick: UInt32 = 0xFFFFFFFF
    static let solidBit: UInt32 = 0x80000000

    let device: MTLDevice
    let maxSamples: Int = 64

    private let ptPSO: MTLComputePipelineState
    private let atrousPSO: MTLComputePipelineState
    private let compPSO: MTLComputePipelineState

    private let brickDims = SIMD3<Int32>(16, 16, 12) // 128×128×96 brick grid!
    private let worldDims = SIMD3<Int32>(128, 128, 96)
    private let worldOrigin = SIMD3<Int32>(-64, -64, -6)
    private var brickMapBuffer: MTLBuffer
    private var brickDataBuffer: MTLBuffer

    private var accumA: MTLTexture?
    private var accumB: MTLTexture?
    private var accumFlip = false
    private var gND: MTLTexture?
    private var gAlb: MTLTexture?
    private var denA: MTLTexture?
    private var denB: MTLTexture?
    private var curW = 0
    private var curH = 0
    private(set) var sampleCount: Int = 0
    private(set) var centerZ: Float = 16.0
    private(set) var fitRadius: Float = 22.0
    private var cachedSignature: String = ""

    var isConverged: Bool { sampleCount >= maxSamples }

    init(device: MTLDevice, library: MTLLibrary) throws {
        self.device = device
        func makeC(_ name: String) throws -> MTLComputePipelineState {
            guard let fn = library.makeFunction(name: name) else {
                throw ShadowLabError.setup("缺少审核台路径追踪函数：\(name)")
            }
            return try device.makeComputePipelineState(function: fn)
        }
        ptPSO = try makeC("vbpt_pathtrace_kernel")
        atrousPSO = try makeC("vbpt_atrous_kernel")
        compPSO = try makeC("vbpt_composite_kernel")

        let bCount = Int(brickDims.x * brickDims.y * brickDims.z)
        let initMap = [UInt32](repeating: Self.emptyBrick, count: bCount)
        brickMapBuffer = initMap.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)!
        }
        var dummy: UInt32 = 0
        brickDataBuffer = device.makeBuffer(bytes: &dummy, length: 4, options: .storageModeShared)!
    }

    func resetAccumulation() {
        sampleCount = 0
        accumFlip = false
    }

    /// Rasterizes any `VoxelMeshData` surface triangle list onto our 128×128×96 Z-up Sparse Brick grid + warm sandstone studio floor!
    func uploadMesh(_ mesh: VoxelMeshData, signature: String, frontIsPosY: Bool = false) {
        if signature == cachedSignature { return }
        cachedSignature = signature
        resetAccumulation()

        // Measure mesh bounds in local space
        let verts = mesh.opaqueVertices
        if verts.isEmpty { return }
        var mn = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var mx = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        for v in verts {
            let p = SIMD3<Float>(v.position.x, v.position.y, v.position.z)
            mn = simd_min(mn, p); mx = simd_max(mx, p)
        }
        let span = simd_max(mx - mn, SIMD3<Float>(repeating: 1.0))
        let maxDim = max(span.x, max(span.y, span.z))
        let targetMax: Float = 54.0
        let scale = targetMax / maxDim
        let baseCenter = SIMD3<Float>((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mn.z)
        centerZ = span.z * scale * 0.5
        fitRadius = max(14.0, simd_length(span * scale) * 0.48)

        let totalBricks = Int(brickDims.x * brickDims.y * brickDims.z)
        var bMap = [UInt32](repeating: Self.emptyBrick, count: totalBricks)
        var bData: [UInt32] = []
        bData.reserveCapacity(120 * 512)

        func setVoxel(_ x: Int, _ y: Int, _ z: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8, mat: UInt8) {
            let gx = x - Int(worldOrigin.x)
            let gy = y - Int(worldOrigin.y)
            let gz = z - Int(worldOrigin.z)
            guard gx >= 0, gx < Int(worldDims.x), gy >= 0, gy < Int(worldDims.y), gz >= 0, gz < Int(worldDims.z) else { return }
            let bx = gx >> 3, by = gy >> 3, bz = gz >> 3
            let bIdx = (bz * Int(brickDims.y) + by) * Int(brickDims.x) + bx
            var bId = bMap[bIdx]
            if bId == Self.emptyBrick {
                bId = UInt32(bData.count / 512)
                bMap[bIdx] = bId
                bData.append(contentsOf: repeatElement(UInt32(0), count: 512))
            }
            let lx = gx & 7, ly = gy & 7, lz = gz & 7
            let pk = Self.solidBit | (UInt32(mat & 0x7) << 24) | (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b)
            bData[Int(bId) * 512 + (lz << 6) + (ly << 3) + lx] = pk
        }

        // Warm sunlit sandstone studio plinth & scattered daisies under the asset!
        let plinthR = 40
        for y in -plinthR...plinthR {
            for x in -plinthR...plinthR {
                let d = sqrt(Float(x * x + y * y))
                if d > Float(plinthR) { continue }
                let rim = d > Float(plinthR - 2)
                if rim {
                    setVoxel(x, y, -1, 198, 152, 68, mat: 5) // antique gold rim
                    setVoxel(x, y, -2, 156, 122, 74, mat: 0)
                } else {
                    let tile = ((x + 64) / 6 + (y + 64) / 6) % 2 == 0
                    if tile { setVoxel(x, y, -1, 178, 156, 122, mat: 0) }
                    else { setVoxel(x, y, -1, 158, 138, 108, mat: 0) }
                    setVoxel(x, y, -2, 130, 110, 82, mat: 0)
                }
            }
        }

        // Voxelize mesh triangles densely onto Z-up brick grid
        let triCount = verts.count / 3
        for ti in 0..<triCount {
            let v0 = verts[ti * 3], v1 = verts[ti * 3 + 1], v2 = verts[ti * 3 + 2]
            func mapP(_ v: VoxelVertex) -> SIMD3<Float> {
                var p = (SIMD3<Float>(v.position.x, v.position.y, v.position.z) - baseCenter) * scale
                if frontIsPosY { p = SIMD3(-p.x, -p.y, p.z) }
                return p
            }
            let p0 = mapP(v0), p1 = mapP(v1), p2 = mapP(v2)
            let n = SIMD3<Float>(v0.normalMat.x, v0.normalMat.y, v0.normalMat.z) * (frontIsPosY ? SIMD3(-1, -1, 1) : SIMD3(1, 1, 1))
            let c = v0.color
            let r = UInt8(max(0, min(255, Int((c.x * 255).rounded()))))
            let g = UInt8(max(0, min(255, Int((c.y * 255).rounded()))))
            let b = UInt8(max(0, min(255, Int((c.z * 255).rounded()))))
            let mat = UInt8(max(0, min(6, Int(v0.normalMat.w.rounded()))))

            // Step along triangle surface proportionally to edge lengths so thin blades & wings stay solid
            let e1 = p1 - p0, e2 = p2 - p0
            let steps = max(2, min(24, Int(ceil(max(simd_length(e1), simd_length(e2)) * 1.45))))
            for iu in 0...steps {
                let fu = Float(iu) / Float(steps)
                let rem = steps - iu
                for iv in 0...rem {
                    let fv = Float(iv) / Float(steps)
                    let p = p0 + e1 * fu + e2 * fv - n * 0.42
                    setVoxel(Int(p.x.rounded()), Int(p.y.rounded()), Int(max(0.0, p.z).rounded()), r, g, b, mat: mat)
                }
            }
        }

        if bData.isEmpty { bData.append(0) }
        brickMapBuffer = bMap.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)!
        }
        brickDataBuffer = bData.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)!
        }
    }

    private func ensureTextures(width: Int, height: Int) throws {
        if curW == width && curH == height && accumA != nil { return }
        curW = max(32, width); curH = max(32, height)
        resetAccumulation()
        func makeT(_ fmt: MTLPixelFormat) -> MTLTexture {
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: fmt, width: curW, height: curH, mipmapped: false)
            td.usage = [.shaderRead, .shaderWrite]
            td.storageMode = .private
            return device.makeTexture(descriptor: td)!
        }
        accumA = makeT(.rgba32Float)
        accumB = makeT(.rgba32Float)
        gND = makeT(.rgba16Float)
        gAlb = makeT(.rgba16Float)
        denA = makeT(.rgba16Float)
        denB = makeT(.rgba16Float)
    }

    private func dispatch2D(_ enc: MTLComputeCommandEncoder, _ pso: MTLComputePipelineState, _ w: Int, _ h: Int) {
        enc.setComputePipelineState(pso)
        let tg = MTLSize(width: 8, height: 8, depth: 1)
        let grid = MTLSize(width: (w + 7) / 8, height: (h + 7) / 8, depth: 1)
        enc.dispatchThreadgroups(grid, threadsPerThreadgroup: tg)
    }

    func encode(
        command: MTLCommandBuffer,
        outputTexture: MTLTexture,
        yaw: Float,
        pitch: Float,
        zoom: Float,
        mood: VoxelArtLightingMood,
        samplesThisFrame: Int = 2,
        skipIfConverged: Bool = true
    ) throws {
        let w = outputTexture.width, h = outputTexture.height
        try ensureTextures(width: w, height: h)
        guard let aA = accumA, let aB = accumB, let nd = gND, let alb = gAlb, let dA = denA, let dB = denB else { return }

        let target = SIMD3<Float>(0, 0, centerZ)
        let fovDeg: Float = 36.0
        let dist = (fitRadius / sin((fovDeg * 0.5) * .pi / 180.0)) * 1.18 * max(0.4, min(2.6, zoom))
        let effP = max(0.08, min(1.38, pitch))
        let eye = target + SIMD3<Float>(sin(yaw) * cos(effP) * dist, -cos(yaw) * cos(effP) * dist, sin(effP) * dist)
        let fwd = simd_normalize(target - eye)
        let right = simd_normalize(simd_cross(fwd, SIMD3<Float>(0, 0, 1)))
        let up = simd_cross(right, fwd)
        let aspect = Float(w) / Float(max(1, h))
        let tanHalf = tan((fovDeg * 0.5) * .pi / 180.0)

        let sunLin = VoxelGIUniforms.moodSunAndExposure(mood.code)
        let skyZ = VoxelGIUniforms.linearizeSRGB(mood.skyTop)
        let skyH = VoxelGIUniforms.linearizeSRGB(mood.skyHorizon)

        func makeU(_ sppIdx: Int) -> VBPTUniforms {
            VBPTUniforms(
                cameraPos: SIMD4(eye, 0),
                camRight: SIMD4(right, tanHalf * aspect),
                camUp: SIMD4(up, tanHalf),
                camForward: SIMD4(fwd, mood.code),
                worldOrigin: SIMD4(worldOrigin.x, worldOrigin.y, worldOrigin.z, 0),
                worldDims: SIMD4(worldDims.x, worldDims.y, worldDims.z, 0),
                brickDims: SIMD4(brickDims.x, brickDims.y, brickDims.z, 0),
                sunDir: SIMD4(mood.sunDir, 0.055),
                sunColor: SIMD4(sunLin.sunLinear, mood.code == 2.0 ? 1.3 : 2.35),
                skyZenith: SIMD4(skyZ, 1),
                skyHorizon: SIMD4(skyH, 1),
                frameParams: SIMD4(Float(sppIdx), Float(w), Float(h), sunLin.exposure * 0.72),
                postParams: SIMD4(2.0, max(0.32, 1.0 - Float(sppIdx) / 40.0), 0.36, 0.16)
            )
        }

        let shouldTrace = !(skipIfConverged && sampleCount >= maxSamples)
        var lastAccum = accumFlip ? aB : aA
        if shouldTrace, let enc = command.makeComputeCommandEncoder() {
            for _ in 0..<max(1, samplesThisFrame) {
                let rTex = accumFlip ? aB : aA
                let wTex = accumFlip ? aA : aB
                var u = makeU(sampleCount)
                enc.setBytes(&u, length: MemoryLayout<VBPTUniforms>.stride, index: 0)
                enc.setBuffer(brickMapBuffer, offset: 0, index: 1)
                enc.setBuffer(brickDataBuffer, offset: 0, index: 2)
                enc.setTexture(rTex, index: 0)
                enc.setTexture(wTex, index: 1)
                enc.setTexture(nd, index: 2)
                enc.setTexture(alb, index: 3)
                dispatch2D(enc, ptPSO, w, h)
                lastAccum = wTex
                accumFlip.toggle()
                sampleCount += 1
            }
            enc.endEncoding()
        }

        var u = makeU(max(0, sampleCount - 1))
        if let enc = command.makeComputeCommandEncoder() {
            let steps: [(Int32, MTLTexture, MTLTexture)] = [(1, lastAccum, dA), (2, dA, dB), (4, dB, dA)]
            for (s, src, dst) in steps {
                var sv = s
                enc.setBytes(&sv, length: MemoryLayout<Int32>.stride, index: 0)
                enc.setTexture(src, index: 0)
                enc.setTexture(nd, index: 1)
                enc.setTexture(alb, index: 2)
                enc.setTexture(dst, index: 3)
                dispatch2D(enc, atrousPSO, w, h)
            }
            enc.setBytes(&u, length: MemoryLayout<VBPTUniforms>.stride, index: 0)
            enc.setTexture(lastAccum, index: 0)
            enc.setTexture(dA, index: 1)
            enc.setTexture(outputTexture, index: 2)
            dispatch2D(enc, compPSO, w, h)
            enc.endEncoding()
        }
    }

    func renderSnapshot(asset: VoxelArtAsset, width: Int = 512, height: Int = 420, samples: Int = 48, mood: VoxelArtLightingMood? = nil) -> UIImage? {
        guard let builder = asset.meshBuilder else { return nil }
        let spec = builder(2, 0)
        uploadMesh(spec.mesh, signature: asset.id, frontIsPosY: spec.frontIsPosY)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.shaderWrite, .shaderRead]
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc), let q = device.makeCommandQueue() else { return nil }
        var remaining = max(1, samples)
        while remaining > 0 {
            let batch = min(8, remaining)
            guard let cmd = q.makeCommandBuffer() else { break }
            try? encode(command: cmd, outputTexture: target, yaw: -0.48 + spec.yawBias, pitch: 0.34 + spec.pitchBias, zoom: 1.0, mood: mood ?? spec.defaultMood, samplesThisFrame: batch, skipIfConverged: false)
            cmd.commit()
            cmd.waitUntilCompleted()
            remaining -= batch
        }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            target.getBytes(raw.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let prov = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                provider: prov, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else { return nil }
        return UIImage(cgImage: cg)
    }
}
