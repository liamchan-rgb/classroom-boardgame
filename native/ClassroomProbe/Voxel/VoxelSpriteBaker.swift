import UIKit
import Metal
import simd
import ClassroomGameCore
import MeadowWorldSupport

// MARK: - Custom .vox Appearance Store (Shared across World Map, Combat Stage, Mini-Games & Classic Mode)

final class VoxelCustomAppearanceStore {
    static let shared = VoxelCustomAppearanceStore()

    private let lock = NSLock()
    private(set) var heroOverride: (name: String, mesh: VoxelMeshData)?
    private(set) var bossOverride: (name: String, mesh: VoxelMeshData)?
    private(set) var revision: Int = 0

    var heroOverrideName: String? {
        lock.lock(); defer { lock.unlock() }
        return heroOverride?.name
    }

    var bossOverrideName: String? {
        lock.lock(); defer { lock.unlock() }
        return bossOverride?.name
    }

    func setHeroOverride(name: String, mesh: VoxelMeshData) {
        lock.lock()
        heroOverride = (name, mesh)
        revision += 1
        lock.unlock()
        VoxelSpriteBaker.shared.invalidateDynamicCaches()
    }

    func setBossOverride(name: String, mesh: VoxelMeshData) {
        lock.lock()
        bossOverride = (name, mesh)
        revision += 1
        lock.unlock()
        VoxelSpriteBaker.shared.invalidateDynamicCaches()
    }

    func clearOverrides() {
        lock.lock()
        heroOverride = nil
        bossOverride = nil
        revision += 1
        lock.unlock()
        VoxelSpriteBaker.shared.invalidateDynamicCaches()
    }
}

// MARK: - Pure-Metal 3D Voxel Sprite & Backdrop Baker (Shared by Classic Mode, Mini-Games & Trial Tower)

enum VoxelSpritePose: String, CaseIterable {
    case ready
    case attack
    case `guard`
    case hurt
    case victory
    case defeat
}

private struct VoxelBakeFrameUniforms {
    var viewProj: simd_float4x4
    var lightViewProj: simd_float4x4
    var sunDirTime: SIMD4<Float>
    var cameraPos: SIMD4<Float>
    var skyTop: SIMD4<Float>
    var skyHorizon: SIMD4<Float>
    var options: SIMD4<Float>
}

private struct VoxelBakeDrawUniforms {
    var model: simd_float4x4
    var normalMatrix: simd_float4x4
    var tint: SIMD4<Float>
    var params: SIMD4<Float>
    var animParams: SIMD4<Float> = .zero
}

final class VoxelSpriteBaker {
    static let shared = VoxelSpriteBaker()

    private let lock = NSLock()
    private let spriteCache = NSCache<NSString, UIImage>()
    private let backdropCache = NSCache<NSString, UIImage>()
    private var device: MTLDevice?
    private var queue: MTLCommandQueue?
    private var opaquePipeline: MTLRenderPipelineState?
    private var translucentPipeline: MTLRenderPipelineState?
    private var shadowPipeline: MTLRenderPipelineState?
    private var depthWrite: MTLDepthStencilState?
    private var depthRead: MTLDepthStencilState?
    private var shadowMap: MTLTexture?
    private var setupAttempted = false

    private init() {
        spriteCache.countLimit = 240
        backdropCache.countLimit = 24
    }

    func invalidateDynamicCaches() {
        spriteCache.removeAllObjects()
    }

    private func ensureMetal() -> Bool {
        if opaquePipeline != nil { return true }
        if setupAttempted { return false }
        setupAttempted = true
        guard let dev = MTLCreateSystemDefaultDevice(),
              let q = dev.makeCommandQueue(),
              let lib = dev.makeDefaultLibrary() else { return false }

        func makePipe(_ v: String, _ f: String?, blend: Bool = false) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: v)
            d.fragmentFunction = f.flatMap { lib.makeFunction(name: $0) }
            if f != nil { d.colorAttachments[0].pixelFormat = .bgra8Unorm }
            d.depthAttachmentPixelFormat = .depth32Float
            if blend, let ca = d.colorAttachments[0] {
                ca.isBlendingEnabled = true
                ca.sourceRGBBlendFactor = .sourceAlpha
                ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
                ca.sourceAlphaBlendFactor = .one
                ca.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try? dev.makeRenderPipelineState(descriptor: d)
        }

        let sDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 512, height: 512, mipmapped: false)
        sDesc.storageMode = .private
        sDesc.usage = [.renderTarget, .shaderRead]
        guard let sMap = dev.makeTexture(descriptor: sDesc),
              let op = makePipe("voxelMainVertex", "voxelMainFragment"),
              let tr = makePipe("voxelMainVertex", "voxelMainFragment", blend: true),
              let sh = makePipe("voxelShadowVertex", nil) else { return false }

        let dW = MTLDepthStencilDescriptor()
        dW.depthCompareFunction = .lessEqual
        dW.isDepthWriteEnabled = true
        let dR = MTLDepthStencilDescriptor()
        dR.depthCompareFunction = .lessEqual
        dR.isDepthWriteEnabled = false

        device = dev
        queue = q
        shadowMap = sMap
        opaquePipeline = op
        translucentPipeline = tr
        shadowPipeline = sh
        depthWrite = dev.makeDepthStencilState(descriptor: dW)
        depthRead = dev.makeDepthStencilState(descriptor: dR)
        return true
    }

    // MARK: - Math Helpers

    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let f = 1.0 / tan(fovY * 0.5)
        return simd_float4x4(columns: (
            SIMD4(f / max(aspect, 0.01), 0, 0, 0),
            SIMD4(0, f, 0, 0),
            SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, (near * far) / (near - far), 0)
        ))
    }

    private static func rotationZ(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (SIMD4(c, s, 0, 0), SIMD4(-s, c, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1)))
    }

    private static func scale(_ s: Float) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(s, 0, 0, 0), SIMD4(0, s, 0, 0), SIMD4(0, 0, s, 0), SIMD4(0, 0, 0, 1)))
    }

    private static func translation(_ p: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(p.x, p.y, p.z, 1)))
    }

    // MARK: - Core Offscreen Transparent Render

    private func renderMesh(
        _ mesh: VoxelMeshData,
        width: Int = 256,
        height: Int = 256,
        yaw: Float,
        pitch: Float = 0.34,
        fitScale: Float = 1.0,
        targetZ: Float = 10.0,
        distance: Float = 56.0,
        animParams: SIMD4<Float> = .zero,
        time: Float = 0.16,
        flashWhite: Float = 0.0,
        emissiveBoost: Float = 0.22
    ) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        guard ensureMetal(),
              let device, let queue, let shadowMap,
              let opPipe = opaquePipeline, let trPipe = translucentPipeline,
              let shPipe = shadowPipeline, let dWrite = depthWrite, let dRead = depthRead,
              let cmd = queue.makeCommandBuffer() else { return nil }

        let opBuf: MTLBuffer? = mesh.opaqueVertices.isEmpty ? nil : mesh.opaqueVertices.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
        }
        let trBuf: MTLBuffer? = mesh.translucentVertices.isEmpty ? nil : mesh.translucentVertices.withUnsafeBytes {
            device.makeBuffer(bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
        }
        guard opBuf != nil || trBuf != nil else { return nil }

        let cDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        cDesc.usage = [.renderTarget]
        cDesc.storageMode = .shared
        let dDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        dDesc.usage = [.renderTarget]
        dDesc.storageMode = .private
        guard let colorTex = device.makeTexture(descriptor: cDesc),
              let depthTex = device.makeTexture(descriptor: dDesc) else { return nil }

        let target = SIMD3<Float>(0, 0, targetZ)
        let eye = target + SIMD3<Float>(0, -cos(pitch) * distance, sin(pitch) * distance)
        let aspect = Float(width) / max(1, Float(height))
        let viewProj = Self.perspective(fovY: 26.0 * .pi / 180.0, aspect: aspect, near: 2.0, far: 220.0)
            * ShadowLabMath.lookAt(eye: eye, target: target, up: SIMD3(0, 0, 1))
        let sunDir = simd_normalize(SIMD3<Float>(-0.56, -0.48, 1.15))
        let lightViewProj = ShadowLabMath.orthographic(halfWidth: 22, halfHeight: 22, near: 1, far: 100)
            * ShadowLabMath.lookAt(eye: target + sunDir * 44.0, target: target, up: SIMD3(0, 0, 1))

        var frameU = VoxelBakeFrameUniforms(
            viewProj: viewProj,
            lightViewProj: lightViewProj,
            sunDirTime: SIMD4(sunDir, time),
            cameraPos: SIMD4(eye, 0.0), // Zero fog on crisp cutout sprites
            skyTop: SIMD4(0.45, 0.68, 0.94, 999.0),
            skyHorizon: SIMD4(0.92, 0.96, 1.0, 1.0),
            options: SIMD4(1.0, 1.0 / 512.0, 0.68, 0.78)
        )
        let model = Self.rotationZ(yaw) * Self.scale(fitScale)
        var drawU = VoxelBakeDrawUniforms(
            model: model,
            normalMatrix: model,
            tint: SIMD4(1, 1, 1, 1),
            params: SIMD4(emissiveBoost, 0.0, flashWhite, 0.35),
            animParams: animParams
        )

        // 1. Self-shadow pass
        let shPass = MTLRenderPassDescriptor()
        shPass.depthAttachment.texture = shadowMap
        shPass.depthAttachment.loadAction = .clear
        shPass.depthAttachment.storeAction = .store
        shPass.depthAttachment.clearDepth = 1.0
        if let opBuf, let shEnc = cmd.makeRenderCommandEncoder(descriptor: shPass) {
            shEnc.setRenderPipelineState(shPipe)
            shEnc.setDepthStencilState(dWrite)
            shEnc.setCullMode(.back)
            shEnc.setFrontFacing(.counterClockwise)
            shEnc.setVertexBuffer(opBuf, offset: 0, index: 0)
            shEnc.setVertexBytes(&frameU, length: MemoryLayout<VoxelBakeFrameUniforms>.stride, index: 1)
            shEnc.setVertexBytes(&drawU, length: MemoryLayout<VoxelBakeDrawUniforms>.stride, index: 2)
            shEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: mesh.opaqueVertices.count)
            shEnc.endEncoding()
        }

        // 2. Transparent cutout main pass
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = colorTex
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = depthTex
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1.0

        guard let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        enc.setCullMode(.back)
        enc.setFrontFacing(.counterClockwise)
        enc.setVertexBytes(&frameU, length: MemoryLayout<VoxelBakeFrameUniforms>.stride, index: 1)
        enc.setFragmentBytes(&frameU, length: MemoryLayout<VoxelBakeFrameUniforms>.stride, index: 1)
        enc.setVertexBytes(&drawU, length: MemoryLayout<VoxelBakeDrawUniforms>.stride, index: 2)
        enc.setFragmentBytes(&drawU, length: MemoryLayout<VoxelBakeDrawUniforms>.stride, index: 2)
        enc.setFragmentTexture(shadowMap, index: 0)

        if let opBuf {
            enc.setRenderPipelineState(opPipe)
            enc.setDepthStencilState(dWrite)
            enc.setVertexBuffer(opBuf, offset: 0, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: mesh.opaqueVertices.count)
        }
        if let trBuf {
            enc.setRenderPipelineState(trPipe)
            enc.setDepthStencilState(dRead)
            enc.setVertexBuffer(trBuf, offset: 0, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: mesh.translucentVertices.count)
        }
        enc.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
        guard cmd.error == nil else { return nil }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            colorTex.getBytes(raw.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
              ) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: - Public Cached Sprite & Backdrop API

    enum VoxelUIIconKind: String {
        case chestClosed, chestOpen, crown, star, hammer, battery, blessing
        case brawlPower, brawlShield, brawlHeal, brawlGiant, brawlHaste, brawlBomb
    }

    private static func classifyItemShape(id: String, item: ItemDefinition?) -> VoxelSculptedLibrary.VoxelItemIconShape {
        let low = id.lowercased()
        if item?.kind == .revivalStone || low.contains("revival") { return .revivalStone }
        if low.contains("potion") || low.contains("elixir") { return .potion }
        if let slot = item?.slot {
            switch slot {
            case .weapon:
                if low.contains("bow") || low.contains("slingshot") { return .bow }
                if low.contains("staff") || low.contains("wand") || low.contains("scepter") || low.contains("codex") { return .staff }
                if low.contains("harp") || low.contains("lute") { return .instrument }
                if low.contains("spear") || low.contains("lance") || low.contains("halberd") { return .spear }
                if low.contains("axe") || low.contains("hammer") || low.contains("mace") { return .axe }
                if low.contains("great") || low.contains("claymore") || low.contains("dragon") || low.contains("astral") { return .greatsword }
                return .sword
            case .armor:
                if low.contains("shield") || low.contains("buckler") || low.contains("aegis") { return .shield }
                if low.contains("robe") || low.contains("cloak") || low.contains("mantle") || low.contains("vestment") || low.contains("tunic") { return .robeArmor }
                return .plateArmor
            case .accessory:
                if low.contains("boot") || low.contains("greave") || low.contains("stride") { return .boots }
                if low.contains("amulet") || low.contains("charm") || low.contains("pendant") || low.contains("emblem") || low.contains("crest") { return .amulet }
                return .ring
            }
        }
        if low.contains("bow") { return .bow }
        if low.contains("staff") || low.contains("wand") || low.contains("scepter") { return .staff }
        if low.contains("shield") { return .shield }
        if low.contains("robe") || low.contains("cloak") { return .robeArmor }
        if low.contains("armor") || low.contains("plate") || low.contains("mail") { return .plateArmor }
        if low.contains("boot") { return .boots }
        if low.contains("amulet") || low.contains("charm") { return .amulet }
        if low.contains("ring") { return .ring }
        return .sword
    }

    private static func itemPalette(id: String, item: ItemDefinition?) -> (primary: UInt32, accent: UInt32, gem: UInt32) {
        let low = id.lowercased()
        let set = item?.setID
            ?? (low.hasPrefix("starlight") ? "starlight"
                : low.hasPrefix("dragon") ? "dragonMark"
                : low.hasPrefix("wildwood") ? "wildwood"
                : low.hasPrefix("gale") ? "galeHunter"
                : low.hasPrefix("oak") ? "oakBastion"
                : low.hasPrefix("ember") ? "emberArcana"
                : low.hasPrefix("aegis") ? "aegisSeraph"
                : low.hasPrefix("astral") ? "astralSovereign" : nil)
        switch set {
        case "wildwood": return (0x4FB864, 0xA87643, 0x9BFF78)
        case "galeHunter": return (0x3CC4E6, 0xEAEFF5, 0x8CFFFF)
        case "oakBastion": return (0x8BA64B, 0xA67542, 0xFFE37A)
        case "starlight": return (0x54A6FF, 0xF5D26B, 0xB8F0FF)
        case "emberArcana": return (0xEB6B38, 0xF5BE42, 0xFFE866)
        case "dragonMark": return (0xD9453B, 0xFFD24D, 0xFF9642)
        case "aegisSeraph": return (0xF5D86E, 0xFFFFFF, 0xFFF6A8)
        case "astralSovereign": return (0x9B62FF, 0xFFE27A, 0xE6B8FF)
        default:
            if low.contains("large") || low.contains("small") { return (0xFF4757, 0xF2D492, 0xFF9EB0) }
            if low.contains("shield") { return (0x389BFF, 0xE8F5FF, 0x8AF4FF) }
            if low.contains("revival") { return (0xFFB830, 0xFFF2C2, 0xFFF8D6) }
            switch ItemRarity.of(id, item: item) {
            case .legendary: return (0xFFAE33, 0xFFF2B2, 0xFFE866)
            case .epic: return (0xA25EFF, 0xFFE07A, 0xDFB8FF)
            case .rare: return (0x4796FF, 0xDCEAFF, 0x8CE8FF)
            case .common: return (0x9EADB8, 0xD9B464, 0xEAF4FF)
            }
        }
    }

    func itemIconImage(id: String, item: ItemDefinition?) -> UIImage? {
        let shape = Self.classifyItemShape(id: id, item: item)
        let pal = Self.itemPalette(id: id, item: item)
        let key = "icon:item:\(shape.rawValue):\(pal.primary):\(pal.accent):\(pal.gem)" as NSString
        if let hit = spriteCache.object(forKey: key) { return hit }
        let mesh = VoxelSculptedLibrary.buildItemIcon(shape: shape, primaryHex: pal.primary, accentHex: pal.accent, gemHex: pal.gem)
        guard let img = renderMesh(mesh, width: 160, height: 160, yaw: 0.42, pitch: 0.24, fitScale: 1.0, targetZ: 0.0, distance: 37.0, emissiveBoost: 0.52) else {
            return nil
        }
        spriteCache.setObject(img, forKey: key)
        return img
    }

    func uiIconImage(kind: VoxelUIIconKind) -> UIImage? {
        let key = "icon:ui:\(kind.rawValue)" as NSString
        if let hit = spriteCache.object(forKey: key) { return hit }
        let (mesh, yaw, pitch, tz, dist): (VoxelMeshData, Float, Float, Float, Float) = {
            switch kind {
            case .chestClosed: return (VoxelSculptedLibrary.buildCombatCrate(), 0.44, 0.36, 5.2, 42.0)
            case .chestOpen: return (VoxelSculptedLibrary.buildCombatCrateOpen(), 0.44, 0.36, 5.8, 42.0)
            case .crown: return (VoxelSculptedLibrary.buildIconCrown(), 0.35, 0.36, 4.2, 30.0)
            case .star: return (VoxelSculptedLibrary.buildIconStar(), 0.28, 0.16, 0.0, 38.0)
            case .hammer: return (VoxelSculptedLibrary.buildIconForgeHammer(), 0.42, 0.22, 0.0, 42.0)
            case .battery: return (VoxelSculptedLibrary.buildIconBattery(), 0.45, 0.26, 0.0, 38.0)
            case .blessing: return (VoxelSculptedLibrary.buildIconBlessingCrystal(), 0.38, 0.22, 0.0, 38.0)
            case .brawlPower: return (VoxelSculptedLibrary.buildBrawlPowerItem(kind: "power"), 0.42, 0.22, 0.0, 44.0)
            case .brawlShield: return (VoxelSculptedLibrary.buildBrawlPowerItem(kind: "shield"), 0.35, 0.20, 0.0, 40.0)
            case .brawlHeal: return (VoxelSculptedLibrary.buildBrawlPowerItem(kind: "heal"), 0.38, 0.22, 0.0, 30.0)
            case .brawlGiant: return (VoxelSculptedLibrary.buildBrawlPowerItem(kind: "giant"), 0.35, 0.36, 4.2, 30.0)
            case .brawlHaste: return (VoxelSculptedLibrary.buildBrawlPowerItem(kind: "haste"), 0.25, 0.18, 0.0, 34.0)
            case .brawlBomb: return (VoxelSculptedLibrary.buildCombatGadgetBomb(), 0.42, 0.28, 0.0, 30.0)
            }
        }()
        guard let img = renderMesh(mesh, width: 160, height: 160, yaw: yaw, pitch: pitch, fitScale: 1.0, targetZ: tz, distance: dist, emissiveBoost: 0.48) else {
            return nil
        }
        spriteCache.setObject(img, forKey: key)
        return img
    }

    func heroPortraitImage(style: VoxelHeroStyle) -> UIImage? {
        let rev = VoxelCustomAppearanceStore.shared.revision
        let key = "portrait:\(rev):\(style.archetype.rawValue):\(style.bodyHex):\(style.capeHex):\(style.hairHex):\(style.star)" as NSString
        if let hit = spriteCache.object(forKey: key) { return hit }
        let mesh = VoxelCustomAppearanceStore.shared.heroOverride?.mesh ?? VoxelSculptedLibrary.buildSculptedHero(style: style)
        guard let img = renderMesh(mesh, width: 160, height: 160, yaw: 0.42, pitch: 0.16, fitScale: 1.0, targetZ: 14.0, distance: 31.0, animParams: SIMD4(2, 10.5, 0, 0), time: 0.12) else {
            return nil
        }
        spriteCache.setObject(img, forKey: key)
        return img
    }

    func heroImage(style: VoxelHeroStyle, pose: VoxelSpritePose = .ready, mirrored: Bool = false) -> UIImage? {
        let rev = VoxelCustomAppearanceStore.shared.revision
        let key = "hero:\(rev):\(style.archetype.rawValue):\(style.bodyHex):\(style.capeHex):\(style.hairHex):\(style.star):\(pose.rawValue):\(mirrored)" as NSString
        if let hit = spriteCache.object(forKey: key) { return hit }

        let mesh = VoxelCustomAppearanceStore.shared.heroOverride?.mesh ?? VoxelSculptedLibrary.buildSculptedHero(style: style)
        let yaw: Float = mirrored ? -0.58 : 0.58
        let atkSpeed: Float = style.archetype == .ranger ? 12.5 : (style.archetype == .mage ? 8.5 : 10.5)
        let anim: SIMD4<Float>
        let flash: Float
        switch pose {
        case .ready: anim = SIMD4(2, atkSpeed, 0.0, 0.0); flash = 0
        case .attack: anim = SIMD4(2, atkSpeed, 0.42, 0.45); flash = 0
        case .guard: anim = SIMD4(2, 10.5, 0.15, 0.0); flash = 0
        case .hurt: anim = SIMD4(2, 10.5, -0.78, 0.0); flash = 0.25
        case .victory: anim = SIMD4(2, 10.5, 1.35, 0.0); flash = 0
        case .defeat: anim = SIMD4(2, 10.5, 2.0, 0.0); flash = 0
        }
        guard let img = renderMesh(mesh, width: 256, height: 256, yaw: yaw, pitch: 0.30, fitScale: 1.0, targetZ: 10.8, distance: 56.0, animParams: anim, time: 0.14, flashWhite: flash) else {
            return nil
        }
        spriteCache.setObject(img, forKey: key)
        return img
    }

    func monsterImage(species: String, isBoss: Bool, pose: VoxelSpritePose = .ready, mirrored: Bool = false) -> UIImage? {
        let rev = VoxelCustomAppearanceStore.shared.revision
        let key = "mon:\(rev):\(species):\(isBoss):\(pose.rawValue):\(mirrored)" as NSString
        if let hit = spriteCache.object(forKey: key) { return hit }

        let mesh: VoxelMeshData
        if isBoss, let custom = VoxelCustomAppearanceStore.shared.bossOverride?.mesh {
            mesh = custom
        } else {
            mesh = isBoss ? VoxelSculptedLibrary.buildSculptedBoss(species: species) : VoxelSculptedLibrary.buildSculptedMonster(species: species)
        }
        let low = species.lowercased()
        let frontIsPosY = !isBoss && (low.contains("wolf") || low.contains("hound") || low.contains("boar") || low.contains("beast"))
        let baseYaw: Float = isBoss ? 0.48 : (frontIsPosY ? -2.42 : 0.56)
        let yaw: Float = mirrored ? -baseYaw : baseYaw

        let mode: Float
        if isBoss {
            let isDragon = low.contains("dragon") || low.contains("drake") || low.contains("flame") || low.contains("fire") || low.contains("ember")
            mode = isDragon ? 10 : 3
        } else if low.contains("owl") || low.contains("wasp") || low.contains("bat") || low.contains("bird") {
            mode = 1
        } else if frontIsPosY {
            mode = 4
        } else if low.contains("goblin") || low.contains("archer") || low.contains("bandit") || low.contains("guardian") || low.contains("golem") || low.contains("knight") {
            mode = 11
        } else {
            mode = 7
        }
        let act: Float = pose == .attack ? 0.48 : (pose == .hurt ? -0.75 : 0.0)
        let flash: Float = pose == .hurt ? 0.28 : 0.0
        let animP = SIMD4<Float>(mode, mode == 1 ? 9.0 : 0.0, act, mode == 1 ? 2.90 : 1.0)
        let tz: Float = isBoss ? 11.4 : 6.4
        let dist: Float = isBoss ? 66.0 : 42.0

        guard let img = renderMesh(mesh, width: 256, height: 256, yaw: yaw, pitch: 0.30, fitScale: 1.0, targetZ: tz, distance: dist, animParams: animP, time: 0.16, flashWhite: flash, emissiveBoost: 0.36) else {
            return nil
        }
        spriteCache.setObject(img, forKey: key)
        return img
    }

    /// Maps Classic Meadow world map landmark & flora asset names to pure-Metal 3D voxel sprites.
    /// Returns nil for unmapped assets (roads, water, UI icons) so existing PNG fallbacks remain seamless.
    func worldAssetImage(named name: String) -> UIImage? {
        let key = "world:\(name)" as NSString
        if let hit = spriteCache.object(forKey: key) { return hit }

        let meshAndScale: (VoxelMeshData, Float, Float, Float)? = {
            switch name {
            // Meadow Landmarks
            case "CampTent": return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .camp, theme: .meadow), 0.22, 8.0, 56.0)
            case "NodeCombatOutpost", "NodeCombatTower", "NodeCombatDen":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .elite, theme: .meadow), 0.0, 12.0, 68.0)
            case "NodeBossSanctum", "NodeBossAltar", "NodeBossRuins":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .finalBoss, theme: .meadow), 0.0, 12.5, 74.0)
            case "NodeRewardCache", "NodeRewardWagon", "NodeRewardCottage":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .wonder, theme: .meadow), 0.18, 8.5, 52.0)
            case "NodeWaystone", "NodeShrine", "NodePavilion":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .wonder, theme: .meadow), 0.12, 9.5, 56.0)
            // Sky Landmarks
            case "SkyCampDock": return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .camp, theme: .skyIsland), 0.18, 8.5, 58.0)
            case "SkyCombatTower", "SkyCombatBastion":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .elite, theme: .skyIsland), 0.0, 12.0, 68.0)
            case "SkyBossSanctum", "SkyBossAltar":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .finalBoss, theme: .skyIsland), 0.0, 12.5, 74.0)
            case "SkyRewardCache", "SkyRewardGreenhouse":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .wonder, theme: .skyIsland), 0.12, 8.5, 52.0)
            case "SkyEmptyGazebo", "SkyEmptyWaystone":
                return (VoxelSculptedLibrary.buildLandmark(asset: name, role: .wonder, theme: .skyIsland), 0.12, 9.5, 56.0)
            // Trees & Flora
            case "MapTreeAncientOak", "ForestTreeOak": return (VoxelSculptedLibrary.buildTree(kind: .ancientOak), 0.35, 11.5, 62.0)
            case "MapTreeBirch": return (VoxelSculptedLibrary.buildTree(kind: .birch), 0.35, 11.5, 60.0)
            case "MapTreeWillow": return (VoxelSculptedLibrary.buildTree(kind: .willow), 0.35, 11.5, 62.0)
            case "MapTreeAutumnMaple", "MapTreeAutumn": return (VoxelSculptedLibrary.buildTree(kind: .autumnMaple), 0.35, 11.5, 60.0)
            case "MapTreeAutumnOak": return (VoxelSculptedLibrary.buildTree(kind: .autumnOak), 0.35, 11.5, 60.0)
            case "MapTreeBlossom", "MapTreeSakura": return (VoxelSculptedLibrary.buildTree(kind: .blossom), 0.35, 11.5, 60.0)
            case "MapTreePine", "MapTreeAlpinePine": return (VoxelSculptedLibrary.buildTree(kind: .alpinePine), 0.35, 12.0, 62.0)
            case "MapTreeCypress": return (VoxelSculptedLibrary.buildTree(kind: .cypress), 0.35, 12.0, 62.0)
            case "SkyTreeGold": return (VoxelSculptedLibrary.buildTree(kind: .skyGold), 0.35, 11.5, 60.0)
            case "SkyTreeSakura", "SkyTreeBlossom": return (VoxelSculptedLibrary.buildTree(kind: .skySakura), 0.35, 11.5, 60.0)
            case "MapShrubFlower", "MapFloweringShrub", "MapBush": return (VoxelSculptedLibrary.buildFlora(kind: .floweringShrub), 0.25, 4.5, 34.0)
            case "MapShrubAutumn": return (VoxelSculptedLibrary.buildFlora(kind: .autumnShrub), 0.25, 4.5, 34.0)
            case "MapBushBerry", "MapBerryBush": return (VoxelSculptedLibrary.buildFlora(kind: .berryBush), 0.25, 4.5, 34.0)
            case "MapFern", "MapFernsCluster": return (VoxelSculptedLibrary.buildFlora(kind: .fernCluster), 0.25, 4.0, 32.0)
            case "MapWildflower", "MapWildflowerBed": return (VoxelSculptedLibrary.buildFlora(kind: .wildflowerBed), 0.25, 3.0, 30.0)
            case "MapReedsCattail": return (VoxelSculptedLibrary.buildFlora(kind: .cattailReeds), 0.25, 5.5, 36.0)
            case "MapRiverBoulders", "MapRock": return (VoxelSculptedLibrary.buildFlora(kind: .riverBoulders), 0.25, 4.5, 36.0)
            case "MapCritterBunny": return (VoxelSculptedLibrary.buildAmbientBunny(), 0.45, 4.0, 28.0)
            case "MapCritterDuck": return (VoxelSculptedLibrary.buildAmbientDuck(), 0.45, 3.5, 28.0)
            case "MapCritterBird": return (VoxelSculptedLibrary.buildAmbientBird(isSky: false), 0.45, 2.5, 30.0)
            case "SkyCrystalCluster": return (VoxelSculptedLibrary.buildSkyCrystalCluster(), 0.22, 8.5, 48.0)
            case "MapLampPost", "MapLantern": return (VoxelSculptedLibrary.buildLanternPost(cyan: false), 0.0, 7.5, 44.0)
            case "MiniGameBrazier": return (VoxelSculptedLibrary.buildCombatBrazier(), 0.15, 5.5, 36.0)
            case "SkyMarblePillar": return (VoxelSculptedLibrary.buildCombatDividerPillar(isSky: true), 0.0, 7.0, 42.0)
            case "MapPropRuinedPillar": return (VoxelSculptedLibrary.buildCombatDividerPillar(isSky: false), 0.0, 7.0, 42.0)
            default: return nil
            }
        }()

        guard let (mesh, yaw, tz, dist) = meshAndScale,
              let img = renderMesh(mesh, width: 256, height: 256, yaw: yaw, pitch: 0.42, fitScale: 1.0, targetZ: tz, distance: dist, emissiveBoost: 0.30) else {
            return nil
        }
        spriteCache.setObject(img, forKey: key)
        return img
    }

    /// Cached full-resolution 1280×720 pure-Metal 3D Voxel arena backdrop for Classic Battles, 7 Mini-Games & Trial Tower!
    func backdropImage(environment: VoxelCombatEnvironment, stage: Int = 1) -> UIImage? {
        let key = "bg:\(environment.rawValue):\(stage % 4)" as NSString
        if let hit = backdropCache.object(forKey: key) { return hit }
        let snap = VoxelCombatSceneSnapshot(
            theme: environment.isSky ? .skyIsland : .meadow,
            environment: environment,
            variantSeed: stage,
            stage: stage,
            kind: environment.isFinalStyle ? .finalBoss : .standardWave,
            laneCount: 1,
            teamIndices: [0],
            heroes: [],
            monsters: [],
            crate: nil,
            showdownChestPos: nil
        )
        lock.lock()
        let ok = ensureMetal()
        let dev = self.device
        lock.unlock()
        guard ok, let dev,
              let renderer = try? AutoChessVoxelCombatRenderer(device: dev) else { return nil }
        renderer.updateScene(snap)
        guard let img = try? renderer.renderOffscreenSnapshot(width: 1280, height: 720, time: 1.6) else { return nil }
        backdropCache.setObject(img, forKey: key)
        return img
    }
}
