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
    case metal = 5
    case crystal = 6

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

    var hexValue: UInt32 {
        (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b)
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

    /// Subtractive carving primitive: clears voxels inside a rotated ellipsoid to sculpt hollow ribcages, eye sockets, waists, and arches.
    mutating func carveEllipsoid(
        center: SIMD3<Float>, radii: SIMD3<Float>,
        rotX: Float = 0, rotY: Float = 0, rotZ: Float = 0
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
                    let x1 = dx * cZ - dy * sZ
                    let y1 = dx * sZ + dy * cZ
                    let z1 = dz
                    let x2 = x1 * cY + z1 * sY
                    let y2 = y1
                    let z2 = -x1 * sY + z1 * cY
                    let lx = x2
                    let ly = y2 * cX - z2 * sX
                    let lz = y2 * sX + z2 * cX
                    let nx = lx * irx, ny = ly * iry, nz = lz * irz
                    if nx * nx + ny * ny + nz * nz <= 1.0 {
                        clear(x, y, z)
                    }
                }
            }
        }
    }

    /// Swept tapered diamond/lenticular blade or spire for sharp curved horns, claws, dorsal fins, armor spikes, and notched blades.
    /// Shader receives `(x, y, z, tAlong, edgeFactor)` where `edgeFactor` is 0 at the spine and 1 at the cutting edge.
    mutating func fillSpireBlade(
        from a: SIMD3<Float>, to b: SIMD3<Float>,
        widthVec: SIMD3<Float>, thickness: Float,
        rStart: Float, rEnd: Float,
        shader: (Int, Int, Int, Float, Float) -> VoxelCell?
    ) {
        let axis = b - a
        let axisLenSq = simd_length_squared(axis)
        guard axisLenSq > 1e-6 else { return }
        let axisDir = axis / sqrt(axisLenSq)
        let wProj = widthVec - axisDir * simd_dot(widthVec, axisDir)
        let wLen = simd_length(wProj)
        guard wLen > 1e-6 else { return }
        let wDir = wProj / wLen
        let tDir = simd_cross(axisDir, wDir)

        let pad = max(rStart, rEnd) + max(0.5, thickness) + 0.6
        let lo = simd_min(a, b) - SIMD3<Float>(repeating: pad)
        let hi = simd_max(a, b) + SIMD3<Float>(repeating: pad)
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
                    let t = simd_dot(pa, axis) / axisLenSq
                    guard t >= 0.0 && t <= 1.0 else { continue }
                    let width = max(0.25, rStart + (rEnd - rStart) * t)
                    let thick = max(0.35, thickness * (1.0 - t * 0.48))
                    let perp = pa - axis * t
                    let u = abs(simd_dot(perp, wDir)) / width
                    let v = abs(simd_dot(perp, tDir)) / thick
                    // Diamond-lenticular cross section (sharp cutting edges, thick central ridge)
                    if u + v <= 1.05 {
                        if let cell = shader(x, y, z, t, min(1.0, u)) {
                            set(x, y, z, cell)
                        }
                    }
                }
            }
        }
    }

    /// Smooth 3D value noise (0...1) for coherent painterly brushstroke mottling.
    static func valueNoise3D(_ x: Float, _ y: Float, _ z: Float, seed: Int = 0) -> Float {
        let xi = Int(floor(x)), yi = Int(floor(y)), zi = Int(floor(z))
        let fx = x - Float(xi), fy = y - Float(yi), fz = z - Float(zi)
        let ux = fx * fx * (3.0 - 2.0 * fx)
        let uy = fy * fy * (3.0 - 2.0 * fy)
        let uz = fz * fz * (3.0 - 2.0 * fz)
        @inline(__always)
        func h(_ ix: Int, _ iy: Int, _ iz: Int) -> Float {
            var v = UInt32(bitPattern: Int32(truncatingIfNeeded: ix &* 374761393 &+ iy &* 668265263 &+ iz &* 2147483647 &+ seed &* 1274126177))
            v = (v ^ (v >> 13)) &* 1274126177
            v = v ^ (v >> 16)
            return Float(v & 0xFFFF) / 65535.0
        }
        let n000 = h(xi, yi, zi), n100 = h(xi + 1, yi, zi)
        let n010 = h(xi, yi + 1, zi), n110 = h(xi + 1, yi + 1, zi)
        let n001 = h(xi, yi, zi + 1), n101 = h(xi + 1, yi, zi + 1)
        let n011 = h(xi, yi + 1, zi + 1), n111 = h(xi + 1, yi + 1, zi + 1)
        let nx00 = n000 + (n100 - n000) * ux
        let nx10 = n010 + (n110 - n010) * ux
        let nx01 = n001 + (n101 - n001) * ux
        let nx11 = n011 + (n111 - n011) * ux
        let nxy0 = nx00 + (nx10 - nx00) * uy
        let nxy1 = nx01 + (nx11 - nx01) * uy
        return nxy0 + (nxy1 - nxy0) * uz
    }

    /// Multi-point smooth S-curve tube (Catmull-Rom) for graceful swan/dragon necks, arched backs, antlers, ribbons, and gnarled boughs.
    mutating func fillSweptCurve(
        points: [SIMD3<Float>],
        radii: [Float],
        stepsPerSegment: Int = 8,
        shader: (Int, Int, Int, Float) -> VoxelCell?
    ) {
        guard points.count >= 2, points.count == radii.count else { return }
        let n = points.count
        let segs = max(1, stepsPerSegment)
        func cr(_ p0: SIMD3<Float>, _ p1: SIMD3<Float>, _ p2: SIMD3<Float>, _ p3: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
            let t2 = t * t, t3 = t2 * t
            return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
        }
        var samples: [(SIMD3<Float>, Float, Float)] = []
        let totalSegs = n - 1
        for i in 0..<totalSegs {
            let p0 = points[max(0, i - 1)]
            let p1 = points[i]
            let p2 = points[i + 1]
            let p3 = points[min(n - 1, i + 2)]
            let r1 = radii[i], r2 = radii[i + 1]
            for s in 0...segs {
                if i > 0 && s == 0 { continue }
                let lt = Float(s) / Float(segs)
                let gt = (Float(i) + lt) / Float(totalSegs)
                let r = max(0.35, r1 + (r2 - r1) * lt)
                samples.append((cr(p0, p1, p2, p3, lt), r, gt))
            }
        }
        guard samples.count >= 2 else { return }
        for i in 1..<samples.count {
            let (a, ra, ta) = samples[i - 1]
            let (b, rb, tb) = samples[i]
            fillCapsule(from: a, to: b, rStart: ra, rEnd: rb) { x, y, z, lt in
                shader(x, y, z, ta + (tb - ta) * lt)
            }
        }
    }

    /// Sculpted articulated curved feather or ribbed dragon-membrane wing with scalloped trailing edge.
    /// Shader receives `(x, y, z, uSpan, vChord)` where u=0 at root -> 1 at tip, v=0 at leading edge -> 1 at trailing edge.
    mutating func fillFeatheredWing(
        root: SIMD3<Float>,
        elbow: SIMD3<Float>,
        tip: SIMD3<Float>,
        trailingBack: SIMD3<Float>,
        thickness: Float,
        featherCount: Int = 6,
        isMembrane: Bool = false,
        shader: (Int, Int, Int, Float, Float) -> VoxelCell?
    ) {
        let count = max(3, featherCount)
        let leadingPts = [root, elbow, tip]
        let leadingR: [Float] = isMembrane ? [thickness * 1.45, thickness * 1.15, max(0.55, thickness * 0.55)]
                                           : [thickness * 1.65, thickness * 1.35, max(0.65, thickness * 0.72)]
        // Sculpted curved leading arm bone / wing spar
        fillSweptCurve(points: leadingPts, radii: leadingR, stepsPerSegment: 7) { x, y, z, u in
            shader(x, y, z, u, 0.0)
        }
        // Individual sweeping layered feathers or ribbed scalloped membranes
        for i in 0..<count {
            let fu = Float(i) / Float(max(1, count - 1))
            let start: SIMD3<Float>
            if fu < 0.45 {
                let k = fu / 0.45
                start = root + (elbow - root) * k
            } else {
                let k = (fu - 0.45) / 0.55
                start = elbow + (tip - elbow) * k
            }
            let archLift = sin(fu * Float.pi) * (isMembrane ? 2.6 : 4.2)
            let trailBase = trailingBack + (tip - root) * (fu * (isMembrane ? 0.62 : 0.78))
            let lenScale: Float = isMembrane ? (0.85 + 0.35 * sin(fu * Float.pi * 0.85)) : (0.58 + 0.52 * sin(fu * Float.pi * 0.90))
            let end = start + (trailBase - start) * lenScale + SIMD3<Float>(0, isMembrane ? 1.8 : 2.6 * fu, -archLift * 0.25)
            let mid = (start + end) * 0.5 + SIMD3<Float>(0, 0.8, archLift * 0.45)
            if isMembrane {
                // Rib finger spar
                fillSweptCurve(points: [start, mid, end], radii: [max(0.55, thickness * 0.85), max(0.45, thickness * 0.62), 0.45], stepsPerSegment: 6) { x, y, z, v in
                    shader(x, y, z, fu, v * 0.92)
                }
                if i + 1 < count {
                    let fuN = Float(i + 1) / Float(max(1, count - 1))
                    let startN: SIMD3<Float>
                    if fuN < 0.45 {
                        startN = root + (elbow - root) * (fuN / 0.45)
                    } else {
                        startN = elbow + (tip - elbow) * ((fuN - 0.45) / 0.55)
                    }
                    let trailN = trailingBack + (tip - root) * (fuN * 0.62)
                    let lenN: Float = 0.85 + 0.35 * sin(fuN * Float.pi * 0.85)
                    let endN = startN + (trailN - startN) * lenN + SIMD3<Float>(0, 1.8, -sin(fuN * Float.pi) * 0.65)
                    // Scalloped recessed membrane webbing between adjacent ribs
                    let webEnd = (end + endN) * 0.5 + (start + startN - end - endN) * 0.14
                    let webThick = max(0.45, thickness * 0.48)
                    fillTrianglePlate(a: start, b: startN, c: webEnd, thickness: webThick) { x, y, z, u, v in
                        shader(x, y, z, fu + (fuN - fu) * u, min(1.0, v * 0.90))
                    }
                    fillTrianglePlate(a: start, b: end, c: webEnd, thickness: webThick) { x, y, z, u, v in
                        shader(x, y, z, fu, min(1.0, max(u, v) * 0.96))
                    }
                    fillTrianglePlate(a: startN, b: endN, c: webEnd, thickness: webThick) { x, y, z, u, v in
                        shader(x, y, z, fuN, min(1.0, max(u, v) * 0.96))
                    }
                }
            } else {
                // Broad overlapping primary/secondary plumage feathers!
                let fWidth = max(1.05, thickness * (1.85 - fu * 0.45))
                let perp = simd_normalize(simd_cross(end - start, SIMD3<Float>(0, 0, 1)) + SIMD3<Float>(0.01, 0.01, 0.0))
                fillSpireBlade(
                    from: start,
                    to: end,
                    widthVec: perp,
                    thickness: max(0.55, thickness * 0.72),
                    rStart: fWidth * 0.78,
                    rEnd: max(0.42, fWidth * 0.28)
                ) { x, y, z, v, edge in
                    let eFade: Float = edge > 0.72 ? 0.10 : 0.0
                    return shader(x, y, z, min(1.0, fu + eFade), v)
                }
                // Secondary upper covert layer for plush painterly volume
                if i < count - 1 {
                    let covEnd = start + (end - start) * 0.56 + SIMD3<Float>(0, 0.4, 0.65)
                    fillSpireBlade(
                        from: start + SIMD3<Float>(0, 0, 0.35),
                        to: covEnd,
                        widthVec: perp,
                        thickness: max(0.55, thickness * 0.85),
                        rStart: fWidth * 0.90,
                        rEnd: max(0.55, fWidth * 0.50)
                    ) { x, y, z, v, _ in
                        shader(x, y, z, max(0.0, fu - 0.08), v * 0.45)
                    }
                }
            }
        }
    }

    /// Single-pass painterly surface baker: shifts exposed opaque voxels subtly toward warm sunlight on top/sunward ridges
    /// and cool dusty shadow in crevices/undersides, adds coherent 3D brushstroke mottling, and quantizes RGB slightly
    /// so Greedy Meshing compresses efficiently. Always preserves `cell.bone` and `cell.material`!
    mutating func applyPainterlySurfaceShading(
        sunDir: SIMD3<Float> = simd_normalize(SIMD3(-0.45, -0.45, 0.78)),
        warmLightHex: UInt32 = 0xFCEFD6,
        coolShadowHex: UInt32 = 0x5B648A,
        strength: Float = 0.18,
        mottle: Float = 0.10,
        seed: Int = 17
    ) {
        let sx = sizeX, sy = sizeY, sz = sizeZ
        let snapshot = cells
        @inline(__always)
        func isOcc(_ x: Int, _ y: Int, _ z: Int) -> Bool {
            if x < 0 || x >= sx || y < 0 || y >= sy || z < 0 || z >= sz { return false }
            return !snapshot[(z * sy + y) * sx + x].isEmpty
        }
        let wR = Float((warmLightHex >> 16) & 0xFF) / 255.0
        let wG = Float((warmLightHex >> 8) & 0xFF) / 255.0
        let wB = Float(warmLightHex & 0xFF) / 255.0
        let cR = Float((coolShadowHex >> 16) & 0xFF) / 255.0
        let cG = Float((coolShadowHex >> 8) & 0xFF) / 255.0
        let cB = Float(coolShadowHex & 0xFF) / 255.0
        @inline(__always)
        func quant8(_ v: Float) -> UInt8 {
            let clamped = max(0.0, min(255.0, v * 255.0))
            return UInt8(min(255, (Int((clamped + 4.0) / 8.0)) * 8))
        }

        for z in 0..<sz {
            for y in 0..<sy {
                let row = (z * sy + y) * sx
                for x in 0..<sx {
                    let cell = snapshot[row + x]
                    guard !cell.isEmpty, cell.material != .emissive, cell.material != .translucent, cell.material != .water else { continue }
                    // Fast 6-neighbor interior cull
                    if isOcc(x - 1, y, z) && isOcc(x + 1, y, z) &&
                       isOcc(x, y - 1, z) && isOcc(x, y + 1, z) &&
                       isOcc(x, y, z - 1) && isOcc(x, y, z + 1) {
                        continue
                    }
                    // Smooth 3x3x3 outward normal & cavity occlusion
                    var nx: Float = 0, ny: Float = 0, nz: Float = 0
                    var occ = 0
                    for dz in -1...1 {
                        for dy in -1...1 {
                            for dx in -1...1 {
                                if dx == 0 && dy == 0 && dz == 0 { continue }
                                if isOcc(x + dx, y + dy, z + dz) {
                                    occ += 1
                                    nx -= Float(dx); ny -= Float(dy); nz -= Float(dz)
                                }
                            }
                        }
                    }
                    let nLen = sqrt(nx * nx + ny * ny + nz * nz)
                    let ndl: Float
                    if nLen > 1e-4 {
                        ndl = ((nx * sunDir.x + ny * sunDir.y + nz * sunDir.z) / nLen) * 0.5 + 0.5
                    } else {
                        ndl = 0.5
                    }
                    let cavity = Float(occ) / 26.0 // higher = deeper crease
                    let heightBias = (Float(z) / max(1.0, Float(sz - 1)) - 0.35) * 0.28
                    let brush = (Self.valueNoise3D(Float(x) * 0.22, Float(y) * 0.22, Float(z) * 0.22, seed: seed) - 0.5) * 2.0
                    let r0 = Float(cell.r) / 255.0
                    let g0 = Float(cell.g) / 255.0
                    let b0 = Float(cell.b) / 255.0

                    let warmMix = max(0.0, min(1.0, (ndl - 0.42) * 1.45 + heightBias - cavity * 0.45)) * strength * 0.58
                    let coolMix = max(0.0, min(1.0, (0.55 - ndl) * 1.15 + max(0.0, cavity - 0.38) * 1.25)) * strength * 0.62
                    let shade = max(0.76, min(1.18, 1.0 + brush * mottle + (ndl - 0.5) * strength * 0.42 - max(0.0, cavity - 0.42) * strength * 0.52))

                    let r = ((r0 * (1.0 - coolMix) + cR * coolMix) * (1.0 - warmMix) + wR * warmMix) * shade
                    let g = ((g0 * (1.0 - coolMix) + cG * coolMix) * (1.0 - warmMix) + wG * warmMix) * shade
                    let b = ((b0 * (1.0 - coolMix) + cB * coolMix) * (1.0 - warmMix) + wB * warmMix) * shade

                    cells[row + x] = VoxelCell(r: quant8(r), g: quant8(g), b: quant8(b), a: cell.a, material: cell.material, bone: cell.bone)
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

// MARK: - Painterly Storybook Multi-Tone Color Ramp

/// 5–7 stop hand-painted mineral/velvet pigment ramp with coherent 3D brushstroke noise.
struct PainterlyRamp {
    let stops: [(Float, Float, Float)]

    init(_ hexes: [UInt32]) {
        precondition(!hexes.isEmpty)
        self.stops = hexes.map { h in
            (Float((h >> 16) & 0xFF) / 255.0, Float((h >> 8) & 0xFF) / 255.0, Float(h & 0xFF) / 255.0)
        }
    }

    func sample(
        tone: Float,
        x: Int, y: Int, z: Int,
        seed: Int = 0,
        material: VoxelMaterial = .solid,
        patchScale: Float = 0.24,
        jitter: Float = 0.24
    ) -> VoxelCell {
        let n = (VoxelGrid.valueNoise3D(Float(x) * patchScale, Float(y) * patchScale, Float(z) * patchScale, seed: seed) - 0.5) * 2.0
        let t = max(0.0, min(1.0, tone + n * jitter))
        let pos = t * Float(stops.count - 1)
        let i0 = min(stops.count - 1, max(0, Int(floor(pos))))
        let i1 = min(stops.count - 1, i0 + 1)
        let f = pos - Float(i0)
        let a = stops[i0], b = stops[i1]
        @inline(__always)
        func q(_ v: Float) -> UInt8 {
            UInt8(min(255, max(0, Int((v * 255.0 + 4.0) / 8.0) * 8)))
        }
        return VoxelCell(
            r: q(a.0 + (b.0 - a.0) * f),
            g: q(a.1 + (b.1 - a.1) * f),
            b: q(a.2 + (b.2 - a.2) * f),
            a: 255,
            material: material
        )
    }

    /// Softens harsh primary caller hex tints gently toward sunlit storybook mineral/velvet pigments without greying them out.
    static func harmonizeStorybookHex(_ hex: UInt32, warmShift: Float = 0.10, desaturate: Float = 0.10) -> UInt32 {
        var r = Float((hex >> 16) & 0xFF) / 255.0
        var g = Float((hex >> 8) & 0xFF) / 255.0
        var b = Float(hex & 0xFF) / 255.0
        let luma = r * 0.299 + g * 0.587 + b * 0.114
        // Pull toward warm parchment grey instead of sterile digital grey
        let pR = luma * 1.06 + 0.03
        let pG = luma * 1.01 + 0.015
        let pB = luma * 0.90 + 0.02
        r = r * (1.0 - desaturate) + pR * desaturate
        g = g * (1.0 - desaturate) + pG * desaturate
        b = b * (1.0 - desaturate) + pB * desaturate
        r = r * (1.0 - warmShift) + 0.92 * warmShift
        g = g * (1.0 - warmShift) + 0.86 * warmShift
        b = b * (1.0 - warmShift) + 0.74 * warmShift
        // Softly lift crushed pure blacks into dusty velvet charcoal
        let floorL: Float = 0.11
        r = max(floorL, min(0.94, r))
        g = max(floorL, min(0.94, g))
        b = max(floorL + 0.02, min(0.94, b))
        return (UInt32((r * 255.0).rounded()) << 16) | (UInt32((g * 255.0).rounded()) << 8) | UInt32((b * 255.0).rounded())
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

        @inline(__always)
        func aoForFace(x: Int, y: Int, z: Int, nx: Int, ny: Int, nz: Int, face: FaceSpec, cell: VoxelCell) -> (Float, Float, Float, Float) {
            if cell.material == .emissive || cell.material == .translucent {
                return (1, 1, 1, 1)
            }
            if cell.material == .water {
                return (0.96, 0.96, 0.96, 0.96)
            }
            func vertAO(_ sign: (Int, Int)) -> Float {
                let s1 = occludes(nx + face.axisU.x * sign.0, ny + face.axisU.y * sign.0, nz + face.axisU.z * sign.0, matchingBone: cell.bone)
                let s2 = occludes(nx + face.axisV.x * sign.1, ny + face.axisV.y * sign.1, nz + face.axisV.z * sign.1, matchingBone: cell.bone)
                let c = occludes(nx + face.axisU.x * sign.0 + face.axisV.x * sign.1, ny + face.axisU.y * sign.0 + face.axisV.y * sign.1, nz + face.axisU.z * sign.0 + face.axisV.z * sign.1, matchingBone: cell.bone)
                let occ = (s1 == 1 && s2 == 1) ? 3 : (s1 + s2 + c)
                return aoCurve[occ]
            }
            let a0 = vertAO(face.aoSigns[0])
            let a1 = vertAO(face.aoSigns[1])
            let a2 = vertAO(face.aoSigns[2])
            let a3 = vertAO(face.aoSigns[3])
            if cell.material == .foliage {
                let avg = (a0 + a1 + a2 + a3) * 0.25
                let flat: Float = avg >= 0.86 ? 1.0 : 0.76
                return (flat, flat, flat, flat)
            }
            return (a0, a1, a2, a3)
        }

        // AO-safe, bone-safe greedy face merging (preserves per-voxel micro-bevels via tiled UVs 0..w, 0..h!)
        for face in faces {
            let dimN: Int
            let dimU: Int
            let dimV: Int
            if face.normal.x != 0 { dimN = sx; dimU = sy; dimV = sz }
            else if face.normal.y != 0 { dimN = sy; dimU = sx; dimV = sz }
            else { dimN = sz; dimU = sx; dimV = sy }

            @inline(__always)
            func toXYZ(_ d: Int, _ u: Int, _ v: Int) -> (Int, Int, Int) {
                if face.normal.x != 0 { return (d, u, v) }
                if face.normal.y != 0 { return (u, d, v) }
                return (u, v, d)
            }

            // Precompute corner dot products with axisU / axisV so merged quads expand along exact tangent axes
            let dotU = (
                face.corners[0].x * face.axisU.x + face.corners[0].y * face.axisU.y + face.corners[0].z * face.axisU.z,
                face.corners[1].x * face.axisU.x + face.corners[1].y * face.axisU.y + face.corners[1].z * face.axisU.z,
                face.corners[2].x * face.axisU.x + face.corners[2].y * face.axisU.y + face.corners[2].z * face.axisU.z,
                face.corners[3].x * face.axisU.x + face.corners[3].y * face.axisU.y + face.corners[3].z * face.axisU.z
            )
            let dotV = (
                face.corners[0].x * face.axisV.x + face.corners[0].y * face.axisV.y + face.corners[0].z * face.axisV.z,
                face.corners[1].x * face.axisV.x + face.corners[1].y * face.axisV.y + face.corners[1].z * face.axisV.z,
                face.corners[2].x * face.axisV.x + face.corners[2].y * face.axisV.y + face.corners[2].z * face.axisV.z,
                face.corners[3].x * face.axisV.x + face.corners[3].y * face.axisV.y + face.corners[3].z * face.axisV.z
            )

            var visited = [Bool](repeating: false, count: dimU * dimV)

            for d in 0..<dimN {
                if skipBottomFaceAtZ0 && d == 0 && face.normal.z == -1 { continue }
                for i in 0..<visited.count { visited[i] = false }

                for v in 0..<dimV {
                    for u in 0..<dimU {
                        let maskIdx = v * dimU + u
                        if visited[maskIdx] { continue }
                        let (x, y, z) = toXYZ(d, u, v)
                        let cell = cells[(z * sy + y) * sx + x]
                        if cell.isEmpty { continue }

                        let isTrans = cell.material.isTranslucent
                        let nx = x + face.normal.x
                        let ny = y + face.normal.y
                        let nz = z + face.normal.z
                        let neighbor = cellAt(nx, ny, nz)
                        if isTrans {
                            if !neighbor.isEmpty && (neighbor.isOpaque || neighbor.material == cell.material) && neighbor.bone == cell.bone {
                                continue
                            }
                        } else {
                            if neighbor.isOpaque && neighbor.bone == cell.bone { continue }
                        }

                        let aoVals = aoForFace(x: x, y: y, z: z, nx: nx, ny: ny, nz: nz, face: face, cell: cell)
                        let uniformAO = (aoVals.0 == aoVals.1 && aoVals.1 == aoVals.2 && aoVals.2 == aoVals.3)
                        let canMerge = uniformAO && cell.material != .water

                        @inline(__always)
                        func matchesAt(_ tu: Int, _ tv: Int) -> Bool {
                            let idx = tv * dimU + tu
                            if visited[idx] { return false }
                            let (tx, ty, tz) = toXYZ(d, tu, tv)
                            let tc = cells[(tz * sy + ty) * sx + tx]
                            if cell.material == .foliage {
                                if tc.material != .foliage || tc.bone != cell.bone || tc.a != cell.a { return false }
                                if abs(Int(tc.r) - Int(cell.r)) > 24 || abs(Int(tc.g) - Int(cell.g)) > 24 || abs(Int(tc.b) - Int(cell.b)) > 24 {
                                    return false
                                }
                            } else if tc != cell {
                                return false
                            }
                            let tnx = tx + face.normal.x, tny = ty + face.normal.y, tnz = tz + face.normal.z
                            let tnb = cellAt(tnx, tny, tnz)
                            if isTrans {
                                if !tnb.isEmpty && (tnb.isOpaque || tnb.material == tc.material) && tnb.bone == tc.bone { return false }
                            } else {
                                if tnb.isOpaque && tnb.bone == tc.bone { return false }
                            }
                            let tao = aoForFace(x: tx, y: ty, z: tz, nx: tnx, ny: tny, nz: tnz, face: face, cell: tc)
                            return tao.0 == aoVals.0 && tao.1 == aoVals.0 && tao.2 == aoVals.0 && tao.3 == aoVals.0
                        }

                        var w = 1
                        var h = 1
                        if canMerge {
                            while u + w < dimU && matchesAt(u + w, v) { w += 1 }
                            outer: while v + h < dimV {
                                for du in 0..<w {
                                    if !matchesAt(u + du, v + h) { break outer }
                                }
                                h += 1
                            }
                            for dv in 0..<h {
                                for du in 0..<w {
                                    visited[(v + dv) * dimU + (u + du)] = true
                                }
                            }
                        } else {
                            visited[maskIdx] = true
                        }

                        let col = cell.simdColor
                        let matF = Float(cell.material.rawValue)
                        let phase = grid.hashNoise(x, y, z) * 6.2831853
                        let baseWind: Float = cell.material == .foliage ? 1.0 : 0.0
                        let extraZ: Float = cell.bone > 0 ? Float(cell.bone) : baseWind
                        let wExp = w - 1
                        let hExp = h - 1

                        func buildVert(_ corner: SIMD3<Int>, _ cu: Int, _ cv: Int, _ ao: Float) -> VoxelVertex {
                            let gx = x + corner.x + face.axisU.x * (cu * wExp) + face.axisV.x * (cv * hExp)
                            let gy = y + corner.y + face.axisU.y * (cu * wExp) + face.axisV.y * (cv * hExp)
                            let gz = z + corner.z + face.axisU.z * (cu * wExp) + face.axisV.z * (cv * hExp)
                            let waterDip: Float = (cell.material == .water && (face.normal.z == 1 || corner.z == 1)) ? -0.18 : 0.0
                            let px = (Float(gx) + originOffset.x) * voxelScale
                            let py = (Float(gy) + originOffset.y) * voxelScale
                            let pz = (Float(gz) + waterDip + originOffset.z) * voxelScale
                            return VoxelVertex(
                                position: SIMD4(px, py, pz, ao),
                                normalMat: SIMD4(face.normalF.x, face.normalF.y, face.normalF.z, matF),
                                color: col,
                                uvExtra: SIMD4(Float(cu * w), Float(cv * h), extraZ, phase)
                            )
                        }

                        let v0 = buildVert(face.corners[0], dotU.0, dotV.0, aoVals.0)
                        let v1 = buildVert(face.corners[1], dotU.1, dotV.1, aoVals.1)
                        let v2 = buildVert(face.corners[2], dotU.2, dotV.2, aoVals.2)
                        let v3 = buildVert(face.corners[3], dotU.3, dotV.3, aoVals.3)

                        let flip = (aoVals.0 + aoVals.2) < (aoVals.1 + aoVals.3)
                        if isTrans {
                            if flip {
                                data.translucentVertices.append(contentsOf: [v1, v2, v3, v1, v3, v0])
                            } else {
                                data.translucentVertices.append(contentsOf: [v0, v1, v2, v0, v2, v3])
                            }
                        } else {
                            if flip {
                                data.opaqueVertices.append(contentsOf: [v1, v2, v3, v1, v3, v0])
                            } else {
                                data.opaqueVertices.append(contentsOf: [v0, v1, v2, v0, v2, v3])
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
