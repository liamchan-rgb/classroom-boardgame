import Foundation
import simd

// MARK: - Voxel Material & Cell

/// Material tags baked into vertex `normalMat.w` and interpreted by `VoxelShaders.metal`.
enum VoxelMaterial: UInt8 {
    case solid = 0
    case foliage = 1
    case water = 2
    case emissive = 3
    case translucent = 4

    var isTranslucent: Bool {
        self == .water || self == .translucent
    }
}

// MARK: - Rigid Per-Voxel Skeletal Bones

/// Rigid bone tags encoded into vertex `uvExtra.z` when > 0 so GPU animation rotates limbs cleanly without shearing or flattening cubes.
enum VoxelBone: UInt8 {
    case root = 0
    case torso = 1
    case head = 2
    case jaw = 3
    case leftArm = 4
    case rightArm = 5
    case leftLeg = 6
    case rightLeg = 7
    case hindLeft = 8
    case hindRight = 9
    case leftWing = 10
    case rightWing = 11
    case tail = 12
    case cape = 13
    case crest = 14
}

struct VoxelCell: Equatable {
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var a: UInt8
    var material: VoxelMaterial
    var bone: UInt8

    static let empty = VoxelCell(r: 0, g: 0, b: 0, a: 0, material: .solid)

    var isEmpty: Bool { a == 0 }
    var isOpaque: Bool { a > 0 && !material.isTranslucent }

    init(r: UInt8, g: UInt8, b: UInt8, a: UInt8 = 255, material: VoxelMaterial = .solid, bone: UInt8 = 0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
        self.material = material
        self.bone = bone
    }

    init(hex: UInt32, alpha: UInt8 = 255, material: VoxelMaterial = .solid, bone: UInt8 = 0) {
        self.r = UInt8((hex >> 16) & 0xFF)
        self.g = UInt8((hex >> 8) & 0xFF)
        self.b = UInt8(hex & 0xFF)
        self.a = alpha
        self.material = material
        self.bone = bone
    }

    var simdColor: SIMD4<Float> {
        SIMD4<Float>(Float(r) / 255.0, Float(g) / 255.0, Float(b) / 255.0, Float(a) / 255.0)
    }

    func shaded(factor: Float) -> VoxelCell {
        func clampByte(_ v: Float) -> UInt8 { UInt8(max(0, min(255, Int(v.rounded())))) }
        return VoxelCell(
            r: clampByte(Float(r) * factor),
            g: clampByte(Float(g) * factor),
            b: clampByte(Float(b) * factor),
            a: a,
            material: material,
            bone: bone
        )
    }
}

// MARK: - Voxel Grid (Right-Handed Z-Up: X right, Y depth/north, Z height)

struct VoxelBounds: Equatable {
    var minX: Int
    var minY: Int
    var minZ: Int
    var maxX: Int
    var maxY: Int
    var maxZ: Int

    var sizeX: Int { max(0, maxX - minX + 1) }
    var sizeY: Int { max(0, maxY - minY + 1) }
    var sizeZ: Int { max(0, maxZ - minZ + 1) }
}

struct VoxelGrid {
    let sizeX: Int
    let sizeY: Int
    let sizeZ: Int
    var currentBone: VoxelBone = .root
    private(set) var cells: [VoxelCell]

    init(sizeX: Int, sizeY: Int, sizeZ: Int) {
        precondition(sizeX > 0 && sizeY > 0 && sizeZ > 0)
        self.sizeX = sizeX
        self.sizeY = sizeY
        self.sizeZ = sizeZ
        self.cells = Array(repeating: .empty, count: sizeX * sizeY * sizeZ)
    }

    mutating func withBone(_ bone: VoxelBone, _ body: (inout VoxelGrid) -> Void) {
        let prev = currentBone
        currentBone = bone
        body(&self)
        currentBone = prev
    }

    @inline(__always)
    private func index(_ x: Int, _ y: Int, _ z: Int) -> Int {
        (z * sizeY + y) * sizeX + x
    }

    @inline(__always)
    func inBounds(_ x: Int, _ y: Int, _ z: Int) -> Bool {
        x >= 0 && x < sizeX && y >= 0 && y < sizeY && z >= 0 && z < sizeZ
    }

    func get(_ x: Int, _ y: Int, _ z: Int) -> VoxelCell {
        guard inBounds(x, y, z) else { return .empty }
        return cells[index(x, y, z)]
    }

    mutating func set(_ x: Int, _ y: Int, _ z: Int, _ cell: VoxelCell) {
        guard inBounds(x, y, z) else { return }
        var c = cell
        if !c.isEmpty && c.bone == 0 { c.bone = currentBone.rawValue }
        cells[index(x, y, z)] = c
    }

    mutating func clear(_ x: Int, _ y: Int, _ z: Int) {
        guard inBounds(x, y, z) else { return }
        cells[index(x, y, z)] = .empty
    }

    var voxelCount: Int {
        cells.reduce(0) { $0 + ($1.isEmpty ? 0 : 1) }
    }

    func trimmedBounds() -> VoxelBounds? {
        var found = false
        var minX = Int.max, minY = Int.max, minZ = Int.max
        var maxX = Int.min, maxY = Int.min, maxZ = Int.min
        for z in 0..<sizeZ {
            for y in 0..<sizeY {
                let row = (z * sizeY + y) * sizeX
                for x in 0..<sizeX {
                    if !cells[row + x].isEmpty {
                        found = true
                        if x < minX { minX = x }
                        if y < minY { minY = y }
                        if z < minZ { minZ = z }
                        if x > maxX { maxX = x }
                        if y > maxY { maxY = y }
                        if z > maxZ { maxZ = z }
                    }
                }
            }
        }
        guard found else { return nil }
        return VoxelBounds(minX: minX, minY: minY, minZ: minZ, maxX: maxX, maxY: maxY, maxZ: maxZ)
    }

    mutating func fillBox(
        xRange: ClosedRange<Int>,
        yRange: ClosedRange<Int>,
        zRange: ClosedRange<Int>,
        _ cell: VoxelCell
    ) {
        let x0 = max(0, xRange.lowerBound), x1 = min(sizeX - 1, xRange.upperBound)
        let y0 = max(0, yRange.lowerBound), y1 = min(sizeY - 1, yRange.upperBound)
        let z0 = max(0, zRange.lowerBound), z1 = min(sizeZ - 1, zRange.upperBound)
        guard x0 <= x1, y0 <= y1, z0 <= z1 else { return }
        var stamped = cell
        if !stamped.isEmpty && stamped.bone == 0 { stamped.bone = currentBone.rawValue }
        for z in z0...z1 {
            for y in y0...y1 {
                let row = (z * sizeY + y) * sizeX
                for x in x0...x1 {
                    cells[row + x] = stamped
                }
            }
        }
    }

    mutating func fillBox(
        x: Int, y: Int, z: Int, w: Int, d: Int, h: Int,
        _ cell: VoxelCell
    ) {
        guard w > 0, d > 0, h > 0 else { return }
        fillBox(xRange: x...(x + w - 1), yRange: y...(y + d - 1), zRange: z...(z + h - 1), cell)
    }

    mutating func fillBox(
        xRange: ClosedRange<Int>,
        yRange: ClosedRange<Int>,
        zRange: ClosedRange<Int>,
        shader: (Int, Int, Int) -> VoxelCell?
    ) {
        let x0 = max(0, xRange.lowerBound), x1 = min(sizeX - 1, xRange.upperBound)
        let y0 = max(0, yRange.lowerBound), y1 = min(sizeY - 1, yRange.upperBound)
        let z0 = max(0, zRange.lowerBound), z1 = min(sizeZ - 1, zRange.upperBound)
        guard x0 <= x1, y0 <= y1, z0 <= z1 else { return }
        for z in z0...z1 {
            for y in y0...y1 {
                for x in x0...x1 {
                    if let c = shader(x, y, z) {
                        set(x, y, z, c)
                    }
                }
            }
        }
    }

    mutating func fillSphere(
        cx: Float, cy: Float, cz: Float,
        rx: Float, ry: Float, rz: Float,
        shader: (Int, Int, Int, Float) -> VoxelCell?
    ) {
        let x0 = max(0, Int(floor(cx - rx))), x1 = min(sizeX - 1, Int(ceil(cx + rx)))
        let y0 = max(0, Int(floor(cy - ry))), y1 = min(sizeY - 1, Int(ceil(cy + ry)))
        let z0 = max(0, Int(floor(cz - rz))), z1 = min(sizeZ - 1, Int(ceil(cz + rz)))
        guard x0 <= x1, y0 <= y1, z0 <= z1 else { return }
        let irx = 1 / max(rx, 0.001), iry = 1 / max(ry, 0.001), irz = 1 / max(rz, 0.001)
        for z in z0...z1 {
            for y in y0...y1 {
                for x in x0...x1 {
                    let dx = (Float(x) + 0.5 - cx) * irx
                    let dy = (Float(y) + 0.5 - cy) * iry
                    let dz = (Float(z) + 0.5 - cz) * irz
                    let distSq = dx * dx + dy * dy + dz * dz
                    if distSq <= 1.0, let c = shader(x, y, z, sqrt(distSq)) {
                        set(x, y, z, c)
                    }
                }
            }
        }
    }

    mutating func fillCylinder(
        cx: Float, cy: Float, z0: Int, z1: Int,
        radius: Float,
        shader: (Int, Int, Int, Float) -> VoxelCell?
    ) {
        let x0 = max(0, Int(floor(cx - radius))), x1 = min(sizeX - 1, Int(ceil(cx + radius)))
        let y0 = max(0, Int(floor(cy - radius))), y1 = min(sizeY - 1, Int(ceil(cy + radius)))
        let loZ = max(0, min(z0, z1)), hiZ = min(sizeZ - 1, max(z0, z1))
        guard x0 <= x1, y0 <= y1, loZ <= hiZ else { return }
        let r2 = radius * radius
        for z in loZ...hiZ {
            for y in y0...y1 {
                for x in x0...x1 {
                    let dx = Float(x) + 0.5 - cx
                    let dy = Float(y) + 0.5 - cy
                    let d2 = dx * dx + dy * dy
                    if d2 <= r2, let c = shader(x, y, z, sqrt(d2) / max(radius, 0.001)) {
                        set(x, y, z, c)
                    }
                }
            }
        }
    }

    mutating func fillCone(
        cx: Float, cy: Float, zBase: Int, height: Int,
        baseRadius: Float, topRadius: Float = 0.0,
        shader: (Int, Int, Int, Float) -> VoxelCell?
    ) {
        guard height > 0 else { return }
        for dz in 0..<height {
            let t = height == 1 ? 0 : Float(dz) / Float(height - 1)
            let r = baseRadius + (topRadius - baseRadius) * t
            let z = zBase + dz
            if z < 0 || z >= sizeZ { continue }
            let x0 = max(0, Int(floor(cx - r - 0.5))), x1 = min(sizeX - 1, Int(ceil(cx + r + 0.5)))
            let y0 = max(0, Int(floor(cy - r - 0.5))), y1 = min(sizeY - 1, Int(ceil(cy + r + 0.5)))
            guard x0 <= x1, y0 <= y1 else { continue }
            for y in y0...y1 {
                for x in x0...x1 {
                    let dx = Float(x) + 0.5 - cx
                    let dy = Float(y) + 0.5 - cy
                    if dx * dx + dy * dy <= max(0.25, r * r) {
                        if let c = shader(x, y, z, t) {
                            set(x, y, z, c)
                        }
                    }
                }
            }
        }
    }

    // MARK: Organic 3D Sculpting Primitives

    mutating func fillCapsule(
        from a: SIMD3<Float>, to b: SIMD3<Float>,
        rStart: Float, rEnd: Float,
        shader: (Int, Int, Int, Float) -> VoxelCell?
    ) {
        let maxR = max(rStart, rEnd) + 0.5
        let lo = simd_min(a, b) - SIMD3<Float>(repeating: maxR)
        let hi = simd_max(a, b) + SIMD3<Float>(repeating: maxR)
        let x0 = max(0, Int(floor(lo.x))), x1 = min(sizeX - 1, Int(ceil(hi.x)))
        let y0 = max(0, Int(floor(lo.y))), y1 = min(sizeY - 1, Int(ceil(hi.y)))
        let z0 = max(0, Int(floor(lo.z))), z1 = min(sizeZ - 1, Int(ceil(hi.z)))
        guard x0 <= x1, y0 <= y1, z0 <= z1 else { return }
        let ab = b - a
        let abLenSq = simd_length_squared(ab)
        for z in z0...z1 {
            let pz = Float(z) + 0.5
            for y in y0...y1 {
                let py = Float(y) + 0.5
                for x in x0...x1 {
                    let p = SIMD3<Float>(Float(x) + 0.5, py, pz)
                    let t: Float
                    if abLenSq > 1e-6 {
                        t = min(1.0, max(0.0, simd_dot(p - a, ab) / abLenSq))
                    } else {
                        t = 0.0
                    }
                    let proj = a + ab * t
                    let r = rStart + (rEnd - rStart) * t
                    if simd_length_squared(p - proj) <= r * r {
                        if let c = shader(x, y, z, t) {
                            set(x, y, z, c)
                        }
                    }
                }
            }
        }
    }

    mutating func fillBezierTube(
        p0: SIMD3<Float>, p1: SIMD3<Float>, p2: SIMD3<Float>,
        r0: Float, r1: Float, steps: Int = 18,
        shader: (Int, Int, Int, Float) -> VoxelCell?
    ) {
        let count = max(1, steps)
        let inv = 1.0 / Float(count)
        func eval(_ t: Float) -> SIMD3<Float> {
            let u = 1.0 - t
            return u * u * p0 + 2.0 * u * t * p1 + t * t * p2
        }
        var prev = p0
        var prevR = r0
        for i in 1...count {
            let t0 = Float(i - 1) * inv
            let t1 = Float(i) * inv
            let next = eval(t1)
            let nextR = r0 + (r1 - r0) * t1
            fillCapsule(from: prev, to: next, rStart: prevR, rEnd: nextR) { x, y, z, localT in
                let tGlobal = t0 + (t1 - t0) * localT
                return shader(x, y, z, tGlobal)
            }
            prev = next
            prevR = nextR
        }
    }

    mutating func fillRotatedEllipsoid(
        center: SIMD3<Float>, radii: SIMD3<Float>,
        rotX: Float = 0, rotY: Float = 0, rotZ: Float = 0,
        shader: (Int, Int, Int, Float) -> VoxelCell?
    ) {
        let maxR = max(radii.x, max(radii.y, radii.z)) + 0.5
        let x0 = max(0, Int(floor(center.x - maxR))), x1 = min(sizeX - 1, Int(ceil(center.x + maxR)))
        let y0 = max(0, Int(floor(center.y - maxR))), y1 = min(sizeY - 1, Int(ceil(center.y + maxR)))
        let z0 = max(0, Int(floor(center.z - maxR))), z1 = min(sizeZ - 1, Int(ceil(center.z + maxR)))
        guard x0 <= x1, y0 <= y1, z0 <= z1 else { return }
        let irx = 1.0 / max(radii.x, 0.001)
        let iry = 1.0 / max(radii.y, 0.001)
        let irz = 1.0 / max(radii.z, 0.001)
        let cX = cos(-rotX), sX = sin(-rotX)
        let cY = cos(-rotY), sY = sin(-rotY)
        let cZ = cos(-rotZ), sZ = sin(-rotZ)
        for z in z0...z1 {
            let dz = Float(z) + 0.5 - center.z
            for y in y0...y1 {
                let dy = Float(y) + 0.5 - center.y
                for x in x0...x1 {
                    let dx = Float(x) + 0.5 - center.x
                    // Inverse Z -> Y -> X rotation
                    let x1 = dx * cZ - dy * sZ
                    let y1 = dx * sZ + dy * cZ
                    let z1 = dz
                    let x2 = x1 * cY + z1 * sY
                    let y2 = y1
                    let z2 = -x1 * sY + z1 * cY
                    let lx = x2
                    let ly = y2 * cX - z2 * sX
                    let lz = y2 * sX + z2 * cX
                    let nx = lx * irx
                    let ny = ly * iry
                    let nz = lz * irz
                    let distSq = nx * nx + ny * ny + nz * nz
                    if distSq <= 1.0, let c = shader(x, y, z, sqrt(distSq)) {
                        set(x, y, z, c)
                    }
                }
            }
        }
    }

    /// Rasterizes a solid slab triangle plate. Shader receives `(x, y, z, u, v)` where `proj ≈ (1 - u - v)*a + u*b + v*c`.
    mutating func fillTrianglePlate(
        a: SIMD3<Float>, b: SIMD3<Float>, c: SIMD3<Float>,
        thickness: Float,
        shader: (Int, Int, Int, Float, Float) -> VoxelCell?
    ) {
        let e1 = b - a
        let e2 = c - a
        let crossN = simd_cross(e1, e2)
        let nLen = simd_length(crossN)
        guard nLen > 1e-6 else { return }
        let n = crossN / nLen
        let d00 = simd_dot(e1, e1)
        let d01 = simd_dot(e1, e2)
        let d11 = simd_dot(e2, e2)
        let denom = d00 * d11 - d01 * d01
        guard abs(denom) > 1e-6 else { return }
        let invDenom = 1.0 / denom

        let pad = thickness + 0.5
        let lo = simd_min(a, simd_min(b, c)) - SIMD3<Float>(repeating: pad)
        let hi = simd_max(a, simd_max(b, c)) + SIMD3<Float>(repeating: pad)
        let x0 = max(0, Int(floor(lo.x))), x1 = min(sizeX - 1, Int(ceil(hi.x)))
        let y0 = max(0, Int(floor(lo.y))), y1 = min(sizeY - 1, Int(ceil(hi.y)))
        let z0 = max(0, Int(floor(lo.z))), z1 = min(sizeZ - 1, Int(ceil(hi.z)))
        guard x0 <= x1, y0 <= y1, z0 <= z1 else { return }

        for z in z0...z1 {
            let pz = Float(z) + 0.5
            for y in y0...y1 {
                let py = Float(y) + 0.5
                for x in x0...x1 {
                    let pa = SIMD3<Float>(Float(x) + 0.5, py, pz) - a
                    let planeDist = simd_dot(pa, n)
                    guard abs(planeDist) <= thickness else { continue }
                    let proj = pa - n * planeDist
                    let d20 = simd_dot(proj, e1)
                    let d21 = simd_dot(proj, e2)
                    let u = (d11 * d20 - d01 * d21) * invDenom
                    let v = (d00 * d21 - d01 * d20) * invDenom
                    let w = 1.0 - u - v
                    if u >= -0.05 && v >= -0.05 && w >= -0.05 {
                        if let cell = shader(x, y, z, min(1.0, max(0.0, u)), min(1.0, max(0.0, v))) {
                            set(x, y, z, cell)
                        }
                    }
                }
            }
        }
    }

    func hashNoise(_ x: Int, _ y: Int, _ z: Int = 0) -> Float {
        var h = UInt32(bitPattern: Int32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ z &* 2147483647))
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Float(h & 0xFFFF) / 65535.0
    }
}

// MARK: - Metal Vertex Layout (All SIMD4 — Zero Alignment Traps)

struct VoxelVertex {
    /// xyz = world/local position, w = vertex Ambient Occlusion (0.42...1.0)
    var position: SIMD4<Float>
    /// xyz = outward unit normal, w = material ID (VoxelMaterial rawValue)
    var normalMat: SIMD4<Float>
    /// rgba normalized 0...1
    var color: SIMD4<Float>
    /// xy = quad local UV 0...1, z = wind sway weight, w = phase seed
    var uvExtra: SIMD4<Float>
}

struct VoxelMeshData {
    var opaqueVertices: [VoxelVertex] = []
    var translucentVertices: [VoxelVertex] = []
}

// MARK: - Face-Culling Mesher with 4-Neighbor Corner AO & Diagonal Flip

enum VoxelMesher {
    private struct FaceSpec {
        let normal: SIMD3<Int>
        let normalF: SIMD3<Float>
        /// Four quad corners in CCW order when looking at the front face from outside (right-handed Z-up).
        let corners: [SIMD3<Int>]
        let uvs: [SIMD2<Float>]
        /// Tangent axes for corner AO sampling.
        let axisU: SIMD3<Int>
        let axisV: SIMD3<Int>
        /// Sign of (axisU, axisV) offset from face center for each of the 4 corners.
        let aoSigns: [(Int, Int)]
    }

    // Verified CCW winding for outward normals (cross(c1-c0, c2-c0) == normal):
    private static let faces: [FaceSpec] = [
        // +X: (1,0,0) -> cross((0,1,0), (0,0,1)) = (1,0,0)
        FaceSpec(
            normal: SIMD3(1, 0, 0), normalF: SIMD3(1, 0, 0),
            corners: [SIMD3(1, 0, 0), SIMD3(1, 1, 0), SIMD3(1, 1, 1), SIMD3(1, 0, 1)],
            uvs: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)],
            axisU: SIMD3(0, 1, 0), axisV: SIMD3(0, 0, 1),
            aoSigns: [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ),
        // -X: (-1,0,0) -> cross((0,-1,0), (0,0,1)) = (-1,0,0)
        FaceSpec(
            normal: SIMD3(-1, 0, 0), normalF: SIMD3(-1, 0, 0),
            corners: [SIMD3(0, 1, 0), SIMD3(0, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 1)],
            uvs: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)],
            axisU: SIMD3(0, 1, 0), axisV: SIMD3(0, 0, 1),
            aoSigns: [(1, -1), (-1, -1), (-1, 1), (1, 1)]
        ),
        // +Y: (0,1,0) -> cross((-1,0,0), (0,0,1)) = (0,1,0)
        FaceSpec(
            normal: SIMD3(0, 1, 0), normalF: SIMD3(0, 1, 0),
            corners: [SIMD3(1, 1, 0), SIMD3(0, 1, 0), SIMD3(0, 1, 1), SIMD3(1, 1, 1)],
            uvs: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)],
            axisU: SIMD3(1, 0, 0), axisV: SIMD3(0, 0, 1),
            aoSigns: [(1, -1), (-1, -1), (-1, 1), (1, 1)]
        ),
        // -Y: (0,-1,0) -> cross((1,0,0), (0,0,1)) = (0,-1,0)
        FaceSpec(
            normal: SIMD3(0, -1, 0), normalF: SIMD3(0, -1, 0),
            corners: [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(0, 0, 1)],
            uvs: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)],
            axisU: SIMD3(1, 0, 0), axisV: SIMD3(0, 0, 1),
            aoSigns: [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ),
        // +Z: (0,0,1) -> cross((1,0,0), (0,1,0)) = (0,0,1)
        FaceSpec(
            normal: SIMD3(0, 0, 1), normalF: SIMD3(0, 0, 1),
            corners: [SIMD3(0, 0, 1), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(0, 1, 1)],
            uvs: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)],
            axisU: SIMD3(1, 0, 0), axisV: SIMD3(0, 1, 0),
            aoSigns: [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ),
        // -Z: (0,0,-1) -> cross((1,0,0), (0,-1,0)) = (0,0,-1)
        FaceSpec(
            normal: SIMD3(0, 0, -1), normalF: SIMD3(0, 0, -1),
            corners: [SIMD3(0, 1, 0), SIMD3(1, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 0)],
            uvs: [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)],
            axisU: SIMD3(1, 0, 0), axisV: SIMD3(0, 1, 0),
            aoSigns: [(-1, 1), (1, 1), (1, -1), (-1, -1)]
        ),
    ]

    private static let aoCurve: [Float] = [1.0, 0.78, 0.60, 0.42]

    static func mesh(
        _ grid: VoxelGrid,
        originOffset: SIMD3<Float> = .zero,
        voxelScale: Float = 1.0,
        skipBottomFaceAtZ0: Bool = false
    ) -> VoxelMeshData {
        var data = VoxelMeshData()
        data.opaqueVertices.reserveCapacity(grid.voxelCount * 8)

        let sx = grid.sizeX, sy = grid.sizeY, sz = grid.sizeZ
        let cells = grid.cells

        @inline(__always)
        func cellAt(_ x: Int, _ y: Int, _ z: Int) -> VoxelCell {
            if x < 0 || x >= sx || y < 0 || y >= sy || z < 0 || z >= sz { return .empty }
            return cells[(z * sy + y) * sx + x]
        }

        @inline(__always)
        func occludes(_ x: Int, _ y: Int, _ z: Int, matchingBone: UInt8) -> Int {
            let c = cellAt(x, y, z)
            if matchingBone > 0 {
                return (c.isOpaque && c.bone == matchingBone) ? 1 : 0
            }
            return c.isOpaque ? 1 : 0
        }

        for z in 0..<sz {
            for y in 0..<sy {
                let row = (z * sy + y) * sx
                for x in 0..<sx {
                    let cell = cells[row + x]
                    if cell.isEmpty { continue }

                    let isTrans = cell.material.isTranslucent
                    let col = cell.simdColor
                    let matF = Float(cell.material.rawValue)
                    let phase = grid.hashNoise(x, y, z) * 6.2831853
                    let baseWind: Float = cell.material == .foliage ? 1.0 : 0.0
                    let extraZ: Float = cell.bone > 0 ? Float(cell.bone) : baseWind

                    for face in faces {
                        if skipBottomFaceAtZ0 && z == 0 && face.normal.z == -1 { continue }
                        let nx = x + face.normal.x
                        let ny = y + face.normal.y
                        let nz = z + face.normal.z
                        let neighbor = cellAt(nx, ny, nz)

                        if isTrans {
                            // Cull internal faces between identical translucent materials on the same bone (keep joint end-caps sealed!)
                            if !neighbor.isEmpty && (neighbor.isOpaque || neighbor.material == cell.material) && neighbor.bone == cell.bone {
                                continue
                            }
                        } else {
                            if neighbor.isOpaque && neighbor.bone == cell.bone { continue }
                        }

                        var verts = (
                            VoxelVertex(position: .zero, normalMat: .zero, color: col, uvExtra: .zero),
                            VoxelVertex(position: .zero, normalMat: .zero, color: col, uvExtra: .zero),
                            VoxelVertex(position: .zero, normalMat: .zero, color: col, uvExtra: .zero),
                            VoxelVertex(position: .zero, normalMat: .zero, color: col, uvExtra: .zero)
                        )
                        var aoVals: (Float, Float, Float, Float) = (1, 1, 1, 1)

                        func makeVert(_ i: Int) -> (VoxelVertex, Float) {
                            let corner = face.corners[i]
                            let sign = face.aoSigns[i]
                            let ao: Float
                            if cell.material == .emissive || cell.material == .translucent {
                                ao = 1.0
                            } else if cell.material == .water {
                                ao = 0.96
                            } else {
                                let s1 = occludes(
                                    nx + face.axisU.x * sign.0,
                                    ny + face.axisU.y * sign.0,
                                    nz + face.axisU.z * sign.0,
                                    matchingBone: cell.bone
                                )
                                let s2 = occludes(
                                    nx + face.axisV.x * sign.1,
                                    ny + face.axisV.y * sign.1,
                                    nz + face.axisV.z * sign.1,
                                    matchingBone: cell.bone
                                )
                                let c = occludes(
                                    nx + face.axisU.x * sign.0 + face.axisV.x * sign.1,
                                    ny + face.axisU.y * sign.0 + face.axisV.y * sign.1,
                                    nz + face.axisU.z * sign.0 + face.axisV.z * sign.1,
                                    matchingBone: cell.bone
                                )
                                let occ = (s1 == 1 && s2 == 1) ? 3 : (s1 + s2 + c)
                                ao = aoCurve[occ]
                            }
                            let px = (Float(x + corner.x) + originOffset.x) * voxelScale
                            let py = (Float(y + corner.y) + originOffset.y) * voxelScale
                            // Slight water surface drop for crisp bank ledges
                            let waterDip: Float = (cell.material == .water && face.normal.z == 1) ? -0.18 : ((cell.material == .water && corner.z == 1) ? -0.18 : 0.0)
                            let pz = (Float(z + corner.z) + waterDip + originOffset.z) * voxelScale
                            let v = VoxelVertex(
                                position: SIMD4(px, py, pz, ao),
                                normalMat: SIMD4(face.normalF.x, face.normalF.y, face.normalF.z, matF),
                                color: col,
                                uvExtra: SIMD4(face.uvs[i].x, face.uvs[i].y, extraZ, phase)
                            )
                            return (v, ao)
                        }

                        let r0 = makeVert(0); verts.0 = r0.0; aoVals.0 = r0.1
                        let r1 = makeVert(1); verts.1 = r1.0; aoVals.1 = r1.1
                        let r2 = makeVert(2); verts.2 = r2.0; aoVals.2 = r2.1
                        let r3 = makeVert(3); verts.3 = r3.0; aoVals.3 = r3.1

                        // Flip quad diagonal to eliminate interpolation anisotropy with corner AO
                        let flip = (aoVals.0 + aoVals.2) < (aoVals.1 + aoVals.3)
                        if isTrans {
                            if flip {
                                data.translucentVertices.append(verts.1)
                                data.translucentVertices.append(verts.2)
                                data.translucentVertices.append(verts.3)
                                data.translucentVertices.append(verts.1)
                                data.translucentVertices.append(verts.3)
                                data.translucentVertices.append(verts.0)
                            } else {
                                data.translucentVertices.append(verts.0)
                                data.translucentVertices.append(verts.1)
                                data.translucentVertices.append(verts.2)
                                data.translucentVertices.append(verts.0)
                                data.translucentVertices.append(verts.2)
                                data.translucentVertices.append(verts.3)
                            }
                        } else {
                            if flip {
                                data.opaqueVertices.append(verts.1)
                                data.opaqueVertices.append(verts.2)
                                data.opaqueVertices.append(verts.3)
                                data.opaqueVertices.append(verts.1)
                                data.opaqueVertices.append(verts.3)
                                data.opaqueVertices.append(verts.0)
                            } else {
                                data.opaqueVertices.append(verts.0)
                                data.opaqueVertices.append(verts.1)
                                data.opaqueVertices.append(verts.2)
                                data.opaqueVertices.append(verts.0)
                                data.opaqueVertices.append(verts.2)
                                data.opaqueVertices.append(verts.3)
                            }
                        }
                    }
                }
            }
        }

        return data
    }
}

// MARK: - MagicaVoxel .vox Parser & Exporter (RIFF VOX v150)

enum VoxIOError: LocalizedError {
    case invalidHeader
    case truncatedFile
    case missingModel
    case invalidDimensions(Int, Int, Int)

    var errorDescription: String? {
        switch self {
        case .invalidHeader: return "不是有效的 MagicaVoxel (.vox) 文件头"
        case .truncatedFile: return ".vox 文件内容不完整或已损坏"
        case .missingModel: return ".vox 文件中未找到 SIZE / XYZI 体素数据"
        case let .invalidDimensions(x, y, z): return "无效的体素尺寸：\(x)×\(y)×\(z)"
        }
    }
}

struct VoxModelResult {
    let grid: VoxelGrid
    let voxelCount: Int
    let version: UInt32
}

enum VoxImporter {
    /// Standard MagicaVoxel 256-color default palette (indices 1...255 used by XYZI colorIndex).
    static let defaultPalette: [UInt32] = {
        var pal = Array<UInt32>(repeating: 0xFFFFFFFF, count: 256)
        pal[0] = 0x00000000
        let raw: [UInt32] = [
            0xffffffff, 0xffffccff, 0xffff99ff, 0xffff66ff, 0xffff33ff, 0xffff00ff, 0xffccffff, 0xffccccff,
            0xffcc99ff, 0xffcc66ff, 0xffcc33ff, 0xffcc00ff, 0xff99ffff, 0xff99ccff, 0xff9999ff, 0xff9966ff,
            0xff9933ff, 0xff9900ff, 0xff66ffff, 0xff66ccff, 0xff6699ff, 0xff6666ff, 0xff6633ff, 0xff6600ff,
            0xff33ffff, 0xff33ccff, 0xff3399ff, 0xff3366ff, 0xff3333ff, 0xff3300ff, 0xff00ffff, 0xff00ccff,
            0xff0099ff, 0xff0066ff, 0xff0033ff, 0xff0000ff, 0xccffffff, 0xccffccff, 0xccff99ff, 0xccff66ff,
            0xccff33ff, 0xccff00ff, 0xccccffff, 0xccccccff, 0xcccc99ff, 0xcccc66ff, 0xcccc33ff, 0xcccc00ff,
            0xcc99ffff, 0xcc99ccff, 0xcc9999ff, 0xcc9966ff, 0xcc9933ff, 0xcc9900ff, 0xcc66ffff, 0xcc66ccff,
            0xcc6699ff, 0xcc6666ff, 0xcc6633ff, 0xcc6600ff, 0xcc33ffff, 0xcc33ccff, 0xcc3399ff, 0xcc3366ff,
            0xcc3333ff, 0xcc3300ff, 0xcc00ffff, 0xcc00ccff, 0xcc0099ff, 0xcc0066ff, 0xcc0033ff, 0xcc0000ff,
            0x99ffffff, 0x99ffccff, 0x99ff99ff, 0x99ff66ff, 0x99ff33ff, 0x99ff00ff, 0x99ccffff, 0x99ccccff,
            0x99cc99ff, 0x99cc66ff, 0x99cc33ff, 0x99cc00ff, 0x9999ffff, 0x9999ccff, 0x999999ff, 0x999966ff,
            0x999933ff, 0x999900ff, 0x9966ffff, 0x9966ccff, 0x996699ff, 0x996666ff, 0x996633ff, 0x996600ff,
            0x9933ffff, 0x9933ccff, 0x993399ff, 0x993366ff, 0x993333ff, 0x993300ff, 0x9900ffff, 0x9900ccff,
            0x990099ff, 0x990066ff, 0x990033ff, 0x990000ff, 0x66ffffff, 0x66ffccff, 0x66ff99ff, 0x66ff66ff,
            0x66ff33ff, 0x66ff00ff, 0x66ccffff, 0x66ccccff, 0x66cc99ff, 0x66cc66ff, 0x66cc33ff, 0x66cc00ff,
            0x6699ffff, 0x6699ccff, 0x669999ff, 0x669966ff, 0x669933ff, 0x669900ff, 0x6666ffff, 0x6666ccff,
            0x666699ff, 0x666666ff, 0x666633ff, 0x666600ff, 0x6633ffff, 0x6633ccff, 0x663399ff, 0x663366ff,
            0x663333ff, 0x663300ff, 0x6600ffff, 0x6600ccff, 0x660099ff, 0x660066ff, 0x660033ff, 0x660000ff,
            0x33ffffff, 0x33ffccff, 0x33ff99ff, 0x33ff66ff, 0x33ff33ff, 0x33ff00ff, 0x33ccffff, 0x33ccccff,
            0x33cc99ff, 0x33cc66ff, 0x33cc33ff, 0x33cc00ff, 0x3399ffff, 0x3399ccff, 0x339999ff, 0x339966ff,
            0x339933ff, 0x339900ff, 0x3366ffff, 0x3366ccff, 0x336699ff, 0x336666ff, 0x336633ff, 0x336600ff,
            0x3333ffff, 0x3333ccff, 0x333399ff, 0x333366ff, 0x333333ff, 0x333300ff, 0x3300ffff, 0x3300ccff,
            0x330099ff, 0x330066ff, 0x330033ff, 0x330000ff, 0x00ffffff, 0x00ffccff, 0x00ff99ff, 0x00ff66ff,
            0x00ff33ff, 0x00ff00ff, 0x00ccffff, 0x00ccccff, 0x00cc99ff, 0x00cc66ff, 0x00cc33ff, 0x00cc00ff,
            0x0099ffff, 0x0099ccff, 0x009999ff, 0x009966ff, 0x009933ff, 0x009900ff, 0x0066ffff, 0x0066ccff,
            0x006699ff, 0x006666ff, 0x006633ff, 0x006600ff, 0x0033ffff, 0x0033ccff, 0x003399ff, 0x003366ff,
            0x003333ff, 0x003300ff, 0x0000ffff, 0x0000ccff, 0x000099ff, 0x000066ff, 0x000033ff, 0xee0000ff,
            0xdd0000ff, 0xbb0000ff, 0xaa0000ff, 0x880000ff, 0x770000ff, 0x550000ff, 0x440000ff, 0x220000ff,
            0x110000ff, 0x00ee00ff, 0x00dd00ff, 0x00bb00ff, 0x00aa00ff, 0x008800ff, 0x007700ff, 0x005500ff,
            0x004400ff, 0x002200ff, 0x001100ff, 0x0000eeff, 0x0000ddff, 0x0000bbff, 0x0000aaff, 0x000088ff,
            0x000077ff, 0x000055ff, 0x000044ff, 0x000022ff, 0x000011ff, 0xeeeeeeff, 0xddddddff, 0xbbbbbbff,
            0xaaaaaaff, 0x888888ff, 0x777777ff, 0x555555ff, 0x444444ff, 0x222222ff, 0x111111ff, 0x000000ff
        ]
        for i in 0..<min(raw.count, 255) {
            pal[i + 1] = raw[i]
        }
        return pal
    }()

    static func parse(data: Data) throws -> VoxModelResult {
        let bytes = [UInt8](data)
        guard bytes.count >= 20 else { throw VoxIOError.truncatedFile }
        guard bytes[0] == 0x56, bytes[1] == 0x4F, bytes[2] == 0x58, bytes[3] == 0x20 else {
            throw VoxIOError.invalidHeader
        }

        func readU32(_ offset: Int) throws -> UInt32 {
            guard offset + 4 <= bytes.count else { throw VoxIOError.truncatedFile }
            return UInt32(bytes[offset])
                | (UInt32(bytes[offset + 1]) << 8)
                | (UInt32(bytes[offset + 2]) << 16)
                | (UInt32(bytes[offset + 3]) << 24)
        }

        func readID(_ offset: Int) throws -> String {
            guard offset + 4 <= bytes.count else { throw VoxIOError.truncatedFile }
            return String(bytes: bytes[offset..<(offset + 4)], encoding: .ascii) ?? ""
        }

        let version = try readU32(4)
        var offset = 8
        let mainID = try readID(offset)
        guard mainID == "MAIN" else { throw VoxIOError.invalidHeader }
        let mainContent = Int(try readU32(offset + 4))
        let mainChildren = Int(try readU32(offset + 8))
        offset += 12 + mainContent

        let endOffset = min(bytes.count, offset + mainChildren)
        var sizeX = 0, sizeY = 0, sizeZ = 0
        var hasSize = false
        var rawVoxels: [(UInt8, UInt8, UInt8, UInt8)] = []
        var palette = defaultPalette

        while offset + 12 <= endOffset {
            let chunkID = try readID(offset)
            let contentSize = Int(try readU32(offset + 4))
            let childrenSize = Int(try readU32(offset + 8))
            offset += 12
            guard offset + contentSize <= bytes.count else { throw VoxIOError.truncatedFile }

            switch chunkID {
            case "SIZE":
                if !hasSize && contentSize >= 12 {
                    sizeX = Int(try readU32(offset))
                    sizeY = Int(try readU32(offset + 4))
                    sizeZ = Int(try readU32(offset + 8))
                    hasSize = true
                }
            case "XYZI":
                if rawVoxels.isEmpty && contentSize >= 4 {
                    let count = Int(try readU32(offset))
                    guard offset + 4 + count * 4 <= bytes.count else { throw VoxIOError.truncatedFile }
                    rawVoxels.reserveCapacity(count)
                    for i in 0..<count {
                        let base = offset + 4 + i * 4
                        rawVoxels.append((bytes[base], bytes[base + 1], bytes[base + 2], bytes[base + 3]))
                    }
                }
            case "RGBA":
                if contentSize >= 1024 {
                    for i in 0..<255 {
                        let base = offset + i * 4
                        let r = UInt32(bytes[base])
                        let g = UInt32(bytes[base + 1])
                        let b = UInt32(bytes[base + 2])
                        let a = UInt32(bytes[base + 3])
                        palette[i + 1] = (r << 24) | (g << 16) | (b << 8) | a
                    }
                }
            default:
                break
            }

            offset += contentSize + childrenSize
        }

        guard hasSize, !rawVoxels.isEmpty else { throw VoxIOError.missingModel }
        guard sizeX > 0, sizeY > 0, sizeZ > 0, sizeX <= 256, sizeY <= 256, sizeZ <= 256 else {
            throw VoxIOError.invalidDimensions(sizeX, sizeY, sizeZ)
        }

        // Convert to right-handed Z-up grid, ground bottom at Z = 0.
        var minZ = Int.max
        for v in rawVoxels { minZ = min(minZ, Int(v.2)) }
        let zShift = minZ == Int.max ? 0 : minZ
        var grid = VoxelGrid(sizeX: sizeX, sizeY: sizeY, sizeZ: max(1, sizeZ - zShift))

        var placed = 0
        for (vx, vy, vz, cIdx) in rawVoxels {
            let rgba = palette[Int(cIdx)]
            let r = UInt8((rgba >> 24) & 0xFF)
            let g = UInt8((rgba >> 16) & 0xFF)
            let b = UInt8((rgba >> 8) & 0xFF)
            let a = UInt8(rgba & 0xFF)
            let alpha = a == 0 ? UInt8(255) : a
            grid.set(Int(vx), Int(vy), Int(vz) - zShift, VoxelCell(r: r, g: g, b: b, a: alpha, material: .solid))
            placed += 1
        }
        return VoxModelResult(grid: grid, voxelCount: placed, version: version)
    }
}

enum VoxExporter {
    /// Exports a `VoxelGrid` into a valid MagicaVoxel v150 `.vox` binary file (`MAIN` + `SIZE` + `XYZI` + `RGBA`).
    static func export(_ grid: VoxelGrid) -> Data {
        var colorToIndex: [UInt32: UInt8] = [:]
        var paletteBytes = [UInt8](repeating: 0, count: 256 * 4)
        var xyzi: [UInt8] = []
        var nextIndex = 1

        func paletteKey(_ c: VoxelCell) -> UInt32 {
            (UInt32(c.r) << 24) | (UInt32(c.g) << 16) | (UInt32(c.b) << 8) | UInt32(c.a)
        }

        func indexFor(_ c: VoxelCell) -> UInt8 {
            let key = paletteKey(c)
            if let existing = colorToIndex[key] { return existing }
            if nextIndex <= 255 {
                let idx = UInt8(nextIndex)
                colorToIndex[key] = idx
                let base = (nextIndex - 1) * 4
                paletteBytes[base] = c.r
                paletteBytes[base + 1] = c.g
                paletteBytes[base + 2] = c.b
                paletteBytes[base + 3] = c.a
                nextIndex += 1
                return idx
            }
            // Fallback nearest color match when >255 unique colors exist
            var bestIdx: UInt8 = 1
            var bestDist = Int.max
            for i in 1...255 {
                let base = (i - 1) * 4
                let dr = Int(c.r) - Int(paletteBytes[base])
                let dg = Int(c.g) - Int(paletteBytes[base + 1])
                let db = Int(c.b) - Int(paletteBytes[base + 2])
                let d = dr * dr + dg * dg + db * db
                if d < bestDist { bestDist = d; bestIdx = UInt8(i) }
            }
            return bestIdx
        }

        var count: UInt32 = 0
        for z in 0..<grid.sizeZ {
            for y in 0..<grid.sizeY {
                for x in 0..<grid.sizeX {
                    let c = grid.get(x, y, z)
                    if c.isEmpty { continue }
                    xyzi.append(UInt8(min(255, x)))
                    xyzi.append(UInt8(min(255, y)))
                    xyzi.append(UInt8(min(255, z)))
                    xyzi.append(indexFor(c))
                    count += 1
                }
            }
        }

        var out = Data()
        func appendASCII(_ s: String) { out.append(contentsOf: s.utf8) }
        func appendU32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { out.append(contentsOf: $0) }
        }

        let sizeChunkBytes: UInt32 = 12 + 12
        let xyziContentBytes: UInt32 = 4 + count * 4
        let xyziChunkBytes: UInt32 = 12 + xyziContentBytes
        let rgbaChunkBytes: UInt32 = 12 + 1024
        let childrenBytes: UInt32 = sizeChunkBytes + xyziChunkBytes + rgbaChunkBytes

        appendASCII("VOX ")
        appendU32(150)

        appendASCII("MAIN")
        appendU32(0)
        appendU32(childrenBytes)

        appendASCII("SIZE")
        appendU32(12)
        appendU32(0)
        appendU32(UInt32(min(256, grid.sizeX)))
        appendU32(UInt32(min(256, grid.sizeY)))
        appendU32(UInt32(min(256, grid.sizeZ)))

        appendASCII("XYZI")
        appendU32(xyziContentBytes)
        appendU32(0)
        appendU32(count)
        out.append(contentsOf: xyzi)

        appendASCII("RGBA")
        appendU32(1024)
        appendU32(0)
        out.append(contentsOf: paletteBytes)

        return out
    }
}
