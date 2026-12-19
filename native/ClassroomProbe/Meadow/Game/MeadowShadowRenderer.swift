import MetalKit
import SpriteKit
import simd
import MeadowWorldSupport
import MeadowClassroomSupport

/// One MTKView, one queue and one submitted frame own both the native backdrop
/// and SKRenderer foreground. No rendering is submitted from an SKScene callback.
final class MeadowShadowRenderer: NSObject, MTKViewDelegate {
    private struct HeroState: Equatable {
        let index: Int
        let foot: CGPoint
        let facing: Int
        let frame: Int
        let phase: CGFloat
        let appearanceIndex: Int
        let weaponID:String?
        let armorID:String?
        let breath: CGFloat

        init(_ hero: MeadowHeroCaster) {
            index = hero.index
            foot = hero.foot
            facing = hero.facing
            frame = hero.frame
            phase = hero.phase
            appearanceIndex = hero.appearanceIndex
            weaponID=hero.weaponID;armorID=hero.armorID
            breath = hero.breath
        }
    }

    private struct MeadowBiomeUniforms {
        var boss0 = SIMD4<Float>.zero
        var boss1 = SIMD4<Float>.zero
        var boss2 = SIMD4<Float>.zero
        var boss3 = SIMD4<Float>.zero
        var params = SIMD4<Float>(0, 1, 0, 0) // x = biomePhase, y = blendStrength, z = terrainFieldActive
        var plunge = SIMD4<Float>.zero        // xy = plungePool center, z = active (>0.5)
    }

    private struct Draw {
        let buffer: MTLBuffer
        let count: Int
        let texture: MTLTexture
        let kind: Float
        var uvRect = SIMD4<Float>(0, 0, 1, 1)
    }
    static let units: Float = 32
    let device: MTLDevice
    private static let shadowResolution = 2048
    var shadowSize: Int { Self.shadowResolution }
    let shadowsEnabled = true
    private let queue: MTLCommandQueue
    private let depthTexture: MTLTexture
    private let depthPipeline: MTLRenderPipelineState
    private let receiverPipeline: MTLRenderPipelineState
    private let presentationPipeline: MTLRenderPipelineState
    private let depthState: MTLDepthStencilState
    private let receiver: MTLBuffer
    private let receiverBounds: CGRect
    private let theme: MeadowMapTheme
    private let biomeUniforms: MeadowBiomeUniforms
    private var staticDraws: [Draw] = []
    private var textures: [String: MTLTexture] = [:]
    private var backgroundTarget: MTLTexture?
    private var foregroundRenderer: SKRenderer?
    /// Draws only the on-map UI pass. SKRenderer keeps per-frame vertex/uniform buffers; rendering the same renderer
    /// twice into one command buffer let the second pass overwrite data the first still needed (map badges drawn as
    /// white boxes, objects at the map edge flickering). This one is never updated, only rendered.
    private var overlayRenderer: SKRenderer?
    var classroomMirrorEnabled=false
    var onClassroomMapFrame:((CGImage)->Void)?
    private var mirrorBusy=false
    private var mirrorClock=ClassroomPreviewClock()
    private var mirrorBuffer:MTLBuffer?
    private var mirrorTarget:MTLTexture?
    private let mirrorReadback=DispatchQueue(label:"classroom.preview.readback",qos:.utility)
    /// HD-2D world grade between the composed world and on-map UI. Nil only if
    /// its pipelines failed to build; the original single-pass path remains.
    let postProcess: MeadowPostProcess?
    private weak var gameScene: GameScene?
    var alignmentReview = false
    var onFirstFrameCompleted: (() -> Void)?
    var onFrameFailed: ((Error) -> Void)?
    // Keep at most one complete map frame queued. If the GPU is busy, the next
    // display callback skips submission instead of accumulating work.
    private let inFlight = DispatchSemaphore(value: 1)
    private(set) var casterCount = 0
    private(set) var submittedFrames = 0
    private(set) var textureUploadCount = 0
    private var lastRenderTime: TimeInterval = -.infinity
    private var lastCamera: MeadowViewport?
    private var lastHeroes: [HeroState] = []
    private var lastIncludesEnvironment: Bool?
    private var firstFrameReported = false
    private var gpuStopped = false

    convenience init(device: MTLDevice, world: LivingWorld) throws {
        try self.init(device: device, props: world.casterProps, roadMask: world.roadMask, terrainField: world.terrainField, waterFlowField: world.waterFlowField, plungePool: world.waterSystem?.plungePool, bounds: world.worldBounds, seed: world.definition.seed, theme: world.definition.resolvedTheme)
        world.terrain.removeFromParent()
    }

    init(device: MTLDevice, props: [SceneDefinition.Prop], roadMask: CGImage,
         terrainField: CGImage? = nil, waterFlowField: MeadowRoadMask.WaterFlowField? = nil, plungePool: CGPoint? = nil,
         bounds: CGRect = LivingWorld.bounds, images: [String: CGImage] = [:], seed: UInt64 = 31827,
         theme: MeadowMapTheme = .meadow, progress: ((Double, String) -> Void)? = nil) throws {
        self.receiverBounds = bounds
        self.theme = theme
        var biome = MeadowBiomeUniforms()
        biome.params = SIMD4<Float>(Float(Double(seed % 1024) * 0.61803398875), 1.0, terrainField != nil ? 1.0 : 0.0, waterFlowField != nil ? 1.0 : 0.0)
        if let plungePool {
            biome.plunge = SIMD4<Float>(Float(plungePool.x), Float(plungePool.y), 1.0, theme == .skyIsland ? 1.0 : 0.0)
        } else if theme == .skyIsland {
            biome.plunge = SIMD4<Float>(0, 0, 0, 1.0)
        }
        let bossCoords = props.filter { $0.asset.hasPrefix("NodeBoss") || $0.asset.hasPrefix("SkyBoss") }.prefix(4).map { SIMD4<Float>(Float($0.x), Float($0.y + 26), 1, 0) }
        if bossCoords.count > 0 { biome.boss0 = bossCoords[0] }
        if bossCoords.count > 1 { biome.boss1 = bossCoords[1] }
        if bossCoords.count > 2 { biome.boss2 = bossCoords[2] }
        if bossCoords.count > 3 { biome.boss3 = bossCoords[3] }
        self.biomeUniforms = biome
        self.device = device
        progress?(0.02, "准备投影队列")
        guard let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary() else { throw ShadowLabError.setup("地图 Metal 初始化失败") }
        self.queue = queue
        progress?(0.06, "分配阴影深度图")
        guard let depth = Self.makeDepthTexture(device: device, size: Self.shadowResolution) else { throw ShadowLabError.setup("地图深度贴图分配失败") }
        depthTexture = depth
        progress?(0.10, "编译阴影着色器")
        let pipeline = MTLRenderPipelineDescriptor()
        pipeline.vertexFunction = library.makeFunction(name: "labCutoutShadowVertex")
        pipeline.fragmentFunction = library.makeFunction(name: "meadowCutoutShadowFragment")
        pipeline.depthAttachmentPixelFormat = .depth32Float
        depthPipeline = try device.makeRenderPipelineState(descriptor: pipeline)
        progress?(0.20, "编译地面着色器")
        let color = MTLRenderPipelineDescriptor()
        color.vertexFunction = library.makeFunction(name: "labColorVertex")
        color.fragmentFunction = library.makeFunction(name: "meadowGroundFragment")
        color.colorAttachments[0].pixelFormat = .bgra8Unorm
        let attachment = color.colorAttachments[0]!
        attachment.isBlendingEnabled = false
        attachment.sourceRGBBlendFactor = .one; attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
        attachment.sourceAlphaBlendFactor = .one; attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        receiverPipeline = try device.makeRenderPipelineState(descriptor: color)
        let presentation = MTLRenderPipelineDescriptor()
        presentation.vertexFunction = library.makeFunction(name: "meadowBackdropVertex")
        presentation.fragmentFunction = library.makeFunction(name: "meadowBackdropFragment")
        presentation.colorAttachments[0].pixelFormat = .bgra8Unorm
        presentationPipeline = try device.makeRenderPipelineState(descriptor: presentation)
        postProcess = try? MeadowPostProcess(device: device, library: library,
                                             enabled: !ProcessInfo.processInfo.arguments.contains("-noPostProcess"))
        progress?(0.27, "准备地面深度状态")
        let state = MTLDepthStencilDescriptor(); state.depthCompareFunction = .lessEqual; state.isDepthWriteEnabled = true
        guard let depthState = device.makeDepthStencilState(descriptor: state) else { throw ShadowLabError.setup("地图深度状态失败") }
        self.depthState = depthState
        var mesh = ShadowLabMesh()
        // For Sky Island, expand the ground/sky backdrop quad widely beyond receiverBounds so animated sunlit sky
        // & drifting cumulus clouds extend seamlessly edge-to-edge on ultra-wide / zoomed-out giant maps!
        let b = theme == .skyIsland ? bounds.insetBy(dx: -1100, dy: -460) : bounds
        let a = Self.root(CGPoint(x: b.minX, y: b.minY)), c = Self.root(CGPoint(x: b.maxX, y: b.maxY))
        mesh.triangle(a, SIMD3(c.x, a.y, 0), c); mesh.triangle(a, c, SIMD3(a.x, c.y, 0))
        guard let buffer = device.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * MemoryLayout<ShadowLabVertex>.stride) else { throw ShadowLabError.setup("地图接收网格失败") }
        receiver = buffer
        super.init()
        progress?(0.32, "生成物件投影网格")
        // Group static instances by their original art; the depth pass needs one draw per asset.
        var groups: [String: ShadowLabMesh] = [:]
        var art = images
        func assetImage(_ name: String) -> CGImage? {
            if let cached = art[name] { return cached }
            let loaded = (HeroFrames.isGenerated(name)
                ? HeroFrames.image(named: name)
                : (VoxelSpriteBaker.shared.worldAssetImage(named: name) ?? UIImage(named: name)))?.cgImage; art[name] = loaded; return loaded
        }
        for (index, prop) in props.enumerated() {
            guard let asset = ShadowLabAsset(rawValue: prop.asset), let image = assetImage(prop.asset) else { throw ShadowLabError.setup("未配置投影素材：\(prop.asset)") }
            // Skip ground decals AND tiny ground-flush flowers/grass tufts from the directional shadow depth map:
            // eliminates 1px swaying shadow-dot flicker while keeping all trees, shrubs, rocks & buildings crisp!
            if asset.isGroundDecal || asset.isFlower { continue }
            let instance = ShadowLabInstance(asset: asset, root: Self.root(CGPoint(x: prop.x, y: prop.y)), width: Float(prop.width) / Self.units,
                                             aspect: Float(image.height) / Float(image.width), anchor: SIMD2(0.5, asset.anchorY))
            // Mutate the grouped value in place: extracting a mesh from the
            // dictionary then appending copied all preceding vertices per prop.
            groups[prop.asset, default: ShadowLabMesh()].meadowCaster(instance,
                mirrored: prop.mirror && asset.isFlower, wind: prop.wind, phase: Float(prop.x * 0.03 + prop.y * 0.017))
            progress?(0.32 + 0.40 * Double(index + 1) / Double(max(1, props.count)), "生成物件投影网格")
            casterCount += 1
        }
        // The pole and cloth also cast through their own transparent artwork.
        for prop in props where prop.asset == "WatchTower" {
            guard let image = assetImage("Banner"), let tower = assetImage("WatchTower") else { throw ShadowLabError.setup("旗帜投影素材缺失") }
            let height = Float(prop.width) * Float(tower.height) / Float(tower.width)
            let root = Self.root(CGPoint(x: prop.x, y: prop.y)) + SIMD3<Float>(0, 0, height * (Float(LivingWorld.towerBannerRoofAnchorY) - ShadowLabAsset.tower.anchorY) / Self.units / ShadowLabMath.cameraUp.z)
            let width = min(34, max(22, Float(prop.width) * 0.40)) / Self.units
            let instance = ShadowLabInstance(asset: .banner, root: root, width: width, aspect: Float(image.height) / Float(image.width), anchor: SIMD2(0.035, 0.04))
            groups["Banner", default: ShadowLabMesh()].meadowCaster(instance, wind: 2, phase: Float(prop.x * 0.03))
            casterCount += 1
        }
        for (index, group) in groups.sorted(by: { $0.key < $1.key }).enumerated() {
            let (name, mesh) = group
            let texture = try upload(assetImage(name)!)
            textures[name] = texture
            staticDraws.append(try draw(mesh, texture: texture, kind: ShadowLabAsset(rawValue: name)!.casterKind))
            progress?(0.72 + 0.13 * Double(index + 1) / Double(max(1, groups.count)), "上传环境投影素材")
        }
        // Upload each hero atlas once during loading. Changing a walk frame
        // only changes UV bounds; it never decodes/crops/uploads on a live frame.
        for (index, name) in HeroFrames.atlasNames.enumerated() {
            guard let atlas = assetImage(name) else { throw ShadowLabError.setup("人物投影素材缺失") }
            textures[name] = try upload(atlas)
            progress?(0.85 + Double(index + 1) / Double(HeroFrames.atlasNames.count) * 0.13, "上传人物投影图集")
        }
        guard let grass = assetImage("MeadowGround") else { throw ShadowLabError.setup("地表素材缺失") }
        let grassTex = try upload(grass)
        textures["MeadowGround"] = grassTex
        for groundName in ["MapGroundAutumn", "MapGroundBlossom", "MapGroundSanctum", "MapCliffWallTile"] {
            if let img = assetImage(groundName) { textures[groundName] = try upload(img) }
            else { textures[groundName] = grassTex }
        }
        textures["RoadMask"] = try uploadRawRGBA(roadMask)
        if let terrainField {
            textures["TerrainField"] = try uploadRawRGBA(terrainField)
        } else {
            textures["TerrainField"] = textures["RoadMask"]
        }
        if let waterFlowField {
            textures["WaterFlow"] = try uploadRGBA16Unorm(waterFlowField)
        }
        progress?(1, "完成地表投影")
    }

    static func root(_ point: CGPoint) -> SIMD3<Float> {
        SIMD3((Float(point.x) - 640) / units, (360 - Float(point.y)) / (units * ShadowLabMath.cameraUp.y), 0)
    }

    private static func makeDepthTexture(device: MTLDevice, size: Int) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: size, height: size, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        return device.makeTexture(descriptor: descriptor)
    }

    private func draw(_ mesh: ShadowLabMesh, texture: MTLTexture, kind: Float) throws -> Draw {
        guard let buffer = device.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * MemoryLayout<ShadowLabVertex>.stride) else { throw ShadowLabError.setup("地图投影网格上传失败") }
        return Draw(buffer: buffer, count: mesh.vertices.count, texture: texture, kind: kind)
    }

    /// Uploads half-res 16-bit-per-channel (`rgba16Unorm`) continuous water depth & curvilinear (S, N) flow field.
    private func uploadRGBA16Unorm(_ field: MeadowRoadMask.WaterFlowField) throws -> MTLTexture {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Unorm, width: field.width, height: field.height, mipmapped: false)
        d.storageMode = .shared; d.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: d) else { throw ShadowLabError.setup("水系流场纹理分配失败") }
        field.data.withUnsafeBytes { raw in
            guard let ptr = raw.baseAddress else { return }
            texture.replace(region: MTLRegionMake2D(0, 0, field.width, field.height), mipmapLevel: 0, withBytes: ptr, bytesPerRow: field.width * 8)
        }
        textureUploadCount += 1
        return texture
    }

    /// Uploads raw unpremultiplied 4-channel data masks (RoadMask / TerrainField) bit-for-bit without alpha premultiplication.
    private func uploadRawRGBA(_ image: CGImage) throws -> MTLTexture {
        let w = image.width, h = image.height
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        d.storageMode = .shared; d.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: d),
              let cfData = image.dataProvider?.data,
              let ptr = CFDataGetBytePtr(cfData),
              CFDataGetLength(cfData) >= image.bytesPerRow * h else {
            return try upload(image)
        }
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: ptr, bytesPerRow: image.bytesPerRow)
        textureUploadCount += 1
        return texture
    }

    private func upload(_ image: CGImage) throws -> MTLTexture {
        // The same premultiplied decode and top-origin UV convention as the approved lab.
        let w = image.width, h = image.height
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let ok = rgba.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        d.storageMode = .shared; d.usage = .shaderRead
        guard ok, let texture = device.makeTexture(descriptor: d) else { throw ShadowLabError.setup("地图素材上传失败") }
        rgba.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: w * 4) }
        textureUploadCount += 1
        return texture
    }

    // Equipment changes prewarm only the selected two atlases, outside combat.
    // Do not preload the entire armor x appearance x weapon Cartesian product.
    func prepareP1Equipment(appearance:Int,weapon:String?,armor:String?,retainingCurrent:Bool=false,hair:String?=nil,hairColor:String?=nil,face:String?=nil) throws {
        let names=[false,true].map { HeroFrames.atlasName(heroIndex:0,diagonal:$0,appearanceIndex:appearance,weaponID:weapon,armorID:armor,hair:hair,hairColor:hairColor,face:face) }
        var prepared:[String:MTLTexture]=[:]
        for name in names where textures[name]==nil {
            guard let image=HeroFrames.image(named:name)?.cgImage else { throw ShadowLabError.setup("护甲投影素材缺失") }
            prepared[name]=try upload(image)
        }
        for name in Array(textures.keys) where !retainingCurrent && HeroFrames.isEquipmentAtlas(name) && !names.contains(name) { textures.removeValue(forKey:name) }
        for (name,texture) in prepared { textures[name]=texture }
    }
    func retainCampaignArmorAtlases(_ names:Set<String>){
        for name in Array(textures.keys) where HeroFrames.isEquipmentAtlas(name) && !names.contains(name){textures.removeValue(forKey:name)}
    }
    private func heroTexture(_ hero: MeadowHeroCaster) throws -> MTLTexture {
        let name = HeroFrames.atlasName(heroIndex: hero.index, diagonal: hero.facing >= 4,
                                       appearanceIndex: hero.appearanceIndex,weaponID:hero.weaponID,armorID:hero.armorID,hair:hero.hairID,hairColor:hero.hairColorID,face:hero.faceID)
        if textures[name] == nil, HeroFrames.isGenerated(name), let image = HeroFrames.image(named: name)?.cgImage {
            // 像素人物的图集按外观现烘：没预先上传的（比如没自定义外观的旅人换了武器）第一次用到时补传
            textures[name] = try upload(image)
        }
        guard let texture = textures[name] else { throw ShadowLabError.setup("人物投影图集未加载") }
        return texture
    }

    private func encode(command: MTLCommandBuffer, target: MTLRenderPassDescriptor, camera: MeadowViewport,
                        time: TimeInterval, sunCast: CGVector, heroes: [MeadowHeroCaster], shadows: Bool = true, roads: Bool = true, alignment: Bool = false, includeEnvironment: Bool = true) throws {
        let renderShadows = shadows && shadowsEnabled
        if renderShadows {
            try encodeShadowDepth(command: command, draws: shadowDraws(heroes: heroes, includeEnvironment: includeEnvironment), camera: camera, time: time, sunCast: sunCast)
        }
        try encodeGround(command: command, target: target, camera: camera, time: time, sunCast: sunCast,
                         shadows: renderShadows, roads: roads && includeEnvironment, alignment: alignment)
    }

    private func shadowDraws(heroes: [MeadowHeroCaster], includeEnvironment: Bool = true) throws -> [Draw] {
        var draws = includeEnvironment ? staticDraws : []
        for hero in heroes {
            let texture = try heroTexture(hero)
            var mesh = ShadowLabMesh()
            let pose = HeroPose(heroIndex: hero.index, facing: hero.facing, frame: hero.frame, phase: hero.phase)
            let offset = pose.bodyOffset()
            let foot = CGPoint(x: hero.foot.x + offset.x, y: hero.foot.y - offset.y)
            // Idle breathing scales height about the same ground anchor as the sprite.
            let instance = ShadowLabInstance(asset: .hero, root: Self.root(foot), width: 64 / Self.units, aspect: Float(hero.breath), anchor: SIMD2(0.5, 0.125))
            mesh.imageCaster(instance, mirrored: HeroFrames.isMirrored(hero.facing), pose: pose)
            var item = try draw(mesh, texture: texture, kind: 2)
            item.uvRect = HeroFrames.atlasRect(facing: hero.facing, frame: hero.frame, heroIndex: hero.index)
            draws.append(item)
        }
        return draws
    }

    private func encodeGround(command: MTLCommandBuffer, target: MTLRenderPassDescriptor, camera: MeadowViewport,
                              time: TimeInterval, sunCast: CGVector, shadows: Bool, roads: Bool = true, alignment: Bool = false) throws {
        var u = makeUniforms(camera: camera, time: time, sunCast: sunCast, shadows: shadows)
        target.colorAttachments[0].loadAction = .clear; target.colorAttachments[0].storeAction = .store
        target.colorAttachments[0].clearColor = theme == .skyIsland
            ? MTLClearColor(red: 0.44, green: 0.74, blue: 0.96, alpha: 1)
            : MTLClearColor(red: 0.15, green: 0.20, blue: 0.08, alpha: 1)
        guard let color = command.makeRenderCommandEncoder(descriptor: target) else { throw ShadowLabError.setup("地图接收通道失败") }
        color.label = shadows ? "Opaque grass + road material + PCF reception" : "Opaque grass + road material; no shadow sampling"
        color.setRenderPipelineState(receiverPipeline); color.setCullMode(.none)
        color.setVertexBuffer(receiver, offset: 0, index: 0)
        color.setVertexBytes(&u, length: MemoryLayout<ShadowLabUniforms>.stride, index: 1)
        color.setFragmentBytes(&u, length: MemoryLayout<ShadowLabUniforms>.stride, index: 1)
        color.setFragmentTexture(textures["MeadowGround"], index: 0)
        color.setFragmentTexture(depthTexture, index: 1)
        color.setFragmentTexture(textures["RoadMask"], index: 2)
        color.setFragmentTexture(textures["MapGroundAutumn"] ?? textures["MeadowGround"], index: 3)
        color.setFragmentTexture(textures["MapGroundBlossom"] ?? textures["MeadowGround"], index: 4)
        color.setFragmentTexture(textures["MapGroundSanctum"] ?? textures["MeadowGround"], index: 5)
        color.setFragmentTexture(textures["TerrainField"] ?? textures["RoadMask"], index: 6)
        color.setFragmentTexture(textures["MapCliffWallTile"] ?? textures["MeadowGround"], index: 7)
        color.setFragmentTexture(textures["WaterFlow"] ?? textures["TerrainField"] ?? textures["RoadMask"], index: 8)
        var settings = SIMD4<Float>(roads ? 1 : 0, alignment ? 1 : 0, Float(receiverBounds.height), 0)
        color.setFragmentBytes(&settings, length: MemoryLayout<SIMD4<Float>>.stride, index: 2)
        var biome = biomeUniforms
        if !roads { biome.params.y = 0 }
        color.setFragmentBytes(&biome, length: MemoryLayout<MeadowBiomeUniforms>.stride, index: 3)
        color.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6); color.endEncoding()
    }

    private func makeUniforms(camera: MeadowViewport, time: TimeInterval, sunCast: CGVector, shadows: Bool) -> ShadowLabUniforms {
        let up = ShadowLabMath.cameraUp
        let sun = simd_normalize(SIMD3(-Float(sunCast.dx) * up.z, Float(sunCast.dy) * up.z / up.y, 1))
        // Camera-centered, texel-snapped orthographic shadow frustum:
        // ~2.5x higher shadow-map resolution than whole-map bounds AND zero sub-texel shadow swimming/flicker!
        let scaleX = max(0.25, hypot(camera.xAxis.dx, camera.xAxis.dy))
        let scaleY = max(0.25, hypot(camera.yAxis.dx, camera.yAxis.dy))
        let visW = Float(camera.size.width / scaleX) / Self.units
        let visH = Float(camera.size.height / scaleY) / (Self.units * up.y)
        let halfSpan = max(25.0, min(42.0, max(visW, visH) * 0.72 + 7.0))
        let baseView = ShadowLabMath.lookAt(eye: sun * 85, target: .zero, up: SIMD3(0, 0, 1))
        let rawCenterX = (camera.size.width * 0.5 - camera.origin.x) / (abs(camera.xAxis.dx) > 0.05 ? camera.xAxis.dx : scaleX)
        let rawCenterY = (camera.size.height * 0.5 - camera.origin.y) / (abs(camera.yAxis.dy) > 0.05 ? camera.yAxis.dy : scaleY)
        let clampedCenter = CGPoint(
            x: max(receiverBounds.minX, min(receiverBounds.maxX, rawCenterX)),
            y: max(receiverBounds.minY, min(receiverBounds.maxY, rawCenterY))
        )
        let focus = Self.root(clampedCenter)
        let focusLight = baseView * SIMD4<Float>(focus.x, focus.y, 0, 1)
        let texel = (halfSpan * 2.0) / Float(shadowSize)
        let snapX = floor(focusLight.x / texel) * texel
        let snapY = floor(focusLight.y / texel) * texel
        var ortho = ShadowLabMath.orthographic(halfWidth: halfSpan, halfHeight: halfSpan, near: 0.1, far: 180)
        // Shift orthographic frustum cleanly onto texel-snapped focus in light space
        ortho.columns.3.x -= snapX / halfSpan
        ortho.columns.3.y -= snapY / halfSpan
        let light = ortho * baseView
        return ShadowLabUniforms(camera: camera.matrix, light: light, sunTime: SIMD4(sun, Float(time)), options: SIMD4(shadows ? 1 : 0, 1 / Float(shadowSize), 1, 1))
    }

    private func encodeShadowDepth(command: MTLCommandBuffer, draws: [Draw], camera: MeadowViewport,
                                   time: TimeInterval, sunCast: CGVector) throws {
        var u = makeUniforms(camera: camera, time: time, sunCast: sunCast, shadows: true)
        let pass = MTLRenderPassDescriptor(); pass.depthAttachment.texture = depthTexture
        pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .store; pass.depthAttachment.clearDepth = 1
        guard let depth = command.makeRenderCommandEncoder(descriptor: pass) else { throw ShadowLabError.setup("地图深度通道失败") }
        depth.label = "All meadow assets: alpha relief depth"
        depth.setRenderPipelineState(depthPipeline); depth.setDepthStencilState(depthState); depth.setCullMode(.none)
        depth.setVertexBytes(&u, length: MemoryLayout<ShadowLabUniforms>.stride, index: 1)
        depth.setFragmentBytes(&u, length: MemoryLayout<ShadowLabUniforms>.stride, index: 1)
        for item in draws {
            var settings = SIMD4<Float>(item.kind, 0.32, 0, 0)
            depth.setVertexBuffer(item.buffer, offset: 0, index: 0); depth.setFragmentTexture(item.texture, index: 0)
            depth.setFragmentBytes(&settings, length: MemoryLayout<SIMD4<Float>>.stride, index: 2)
            var uvRect = item.uvRect
            depth.setFragmentBytes(&uvRect, length: MemoryLayout<SIMD4<Float>>.stride, index: 3)
            depth.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: item.count)
        }
        depth.endEncoding()
    }

    func start(in view: MTKView, scene: GameScene) {
        gameScene = scene
        let foreground = SKRenderer(device: device)
        foreground.scene = scene
        foregroundRenderer = foreground
        let overlay = SKRenderer(device: device)
        overlay.scene = scene
        overlayRenderer = overlay
        lastCamera = nil; lastRenderTime = -.infinity; lastHeroes = []; lastIncludesEnvironment = nil
        view.delegate = self
        view.preferredFramesPerSecond = MeadowFrameRate.map
        view.isPaused = false
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard !gpuStopped, let foreground = foregroundRenderer, let scene = gameScene,
              inFlight.wait(timeout: .now()) == .success else { return }
        if scene.size != view.bounds.size { scene.size = view.bounds.size }
        foreground.update(atTime: CACurrentMediaTime())
        guard let frame = scene.metalFrame(viewSize: view.bounds.size),
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { inFlight.signal(); return }
        let frameNumber = submittedFrames + 1
        do {
            let command = try MeadowGPUDiagnostics.command(queue: queue, label: "C02 单视图完整组合 #\(frameNumber)")
            try encodeComposite(command: command, target: pass, frame: frame, foreground: foreground)
            let mirror=encodeClassroomMirror(command:command,texture:drawable.texture)
            let semaphore = inFlight
            command.addCompletedHandler { [weak self] buffer in
                if let error = buffer.error {
                    let failure = MeadowGPUDiagnostics.shared.failed(error, stage: "C02 单视图完整组合", command: buffer,
                        context: ["frame": frameNumber, "environmentTime": frame.time, "gaitTest": !frame.includeEnvironment,
                                  "shadowMap": self?.shadowSize ?? 0, "cameraPoints": [Double(frame.camera.size.width), Double(frame.camera.size.height)]])
                    DispatchQueue.main.async {
                        self?.mirrorBusy=false;self?.gpuStopped = true; self?.onFrameFailed?(failure); semaphore.signal()
                    }
                    return
                }
                semaphore.signal()
                guard buffer.status == .completed else {DispatchQueue.main.async{self?.mirrorBusy=false};return}
                if let mirror,let self {
                    self.mirrorReadback.async { [weak self] in
                        let image=Self.makeClassroomMirror(mirror)
                        DispatchQueue.main.async {
                            guard let self else{return};self.mirrorBusy=false
                            if self.classroomMirrorEnabled,let image{self.onClassroomMapFrame?(image)}
                        }
                    }
                }
                DispatchQueue.main.async {
                    guard let self else { return }
                    let record = frameNumber <= 2 || frameNumber == 60
                    MeadowGPUDiagnostics.shared.passed("C02 组合帧 #\(frameNumber)", command: buffer, recordEvent: record, group: "liveComposite")
                    if !self.firstFrameReported {
                        self.firstFrameReported = true
                        self.onFirstFrameCompleted?()
                    }
                }
            }
            command.present(drawable); command.commit(); submittedFrames = frameNumber
            scene.shadowFrames = submittedFrames
        } catch {
            inFlight.signal(); gpuStopped = true; onFrameFailed?(error)
        }
    }

    private struct MirrorCopy {let buffer:MTLBuffer;let width:Int,height:Int,row:Int}
    private func encodeClassroomMirror(command:MTLCommandBuffer,texture:MTLTexture)->MirrorCopy? {
        let now=CACurrentMediaTime()
        guard classroomMirrorEnabled,onClassroomMapFrame != nil,!mirrorBusy,mirrorClock.take(at:now) else{return nil}
        let size=ClassroomPreviewPolicy.size(for:CGSize(width:texture.width,height:texture.height)),width=Int(size.width),height=Int(size.height)
        if mirrorTarget?.width != width || mirrorTarget?.height != height {
            let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
            descriptor.storageMode = .private;descriptor.usage=[.renderTarget,.shaderRead]
            mirrorTarget=device.makeTexture(descriptor:descriptor)
        }
        let row=((width*4+255)/256)*256,length=row*height
        if mirrorBuffer?.length != length {mirrorBuffer=device.makeBuffer(length:length,options:.storageModeShared)}
        guard let target=mirrorTarget,let buffer=mirrorBuffer else{return nil}
        let pass=MTLRenderPassDescriptor();pass.colorAttachments[0].texture=target
        pass.colorAttachments[0].loadAction = .dontCare;pass.colorAttachments[0].storeAction = .store
        guard let encoder=command.makeRenderCommandEncoder(descriptor:pass) else{return nil}
        encoder.setRenderPipelineState(presentationPipeline);encoder.setFragmentTexture(texture,index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);encoder.endEncoding()
        guard let blit=command.makeBlitCommandEncoder() else{return nil}
        blit.copy(from:target,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(x:0,y:0,z:0),sourceSize:MTLSize(width:width,height:height,depth:1),to:buffer,destinationOffset:0,destinationBytesPerRow:row,destinationBytesPerImage:length)
        blit.endEncoding();mirrorBusy=true
        return MirrorCopy(buffer:buffer,width:width,height:height,row:row)
    }
    /// Worker queue only: copy pixels/construct CGImage before returning to UI.
    private static func makeClassroomMirror(_ copy:MirrorCopy)->CGImage? {
        let data=Data(bytes:copy.buffer.contents(),count:copy.row*copy.height)
        guard let provider=CGDataProvider(data:data as CFData) else{return nil}
        // The map is opaque: ignore the drawable's alpha, which the on-map UI pass can leave below 1 at a sprite's
        // transparent corners (they showed as white boxes over the teacher's light backdrop).
        return CGImage(width:copy.width,height:copy.height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:copy.row,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipFirst.rawValue)),provider:provider,decode:nil,shouldInterpolate:false,intent:.defaultIntent)
    }

    /// The offscreen repeated probe and the live drawable use this same path.
    /// Render terrain & HD crystal water at Retina resolution (capped at 2560px) for crisp ripples, sparkles & cliffs.
    func encodeComposite(command: MTLCommandBuffer, target: MTLRenderPassDescriptor, frame: MeadowFrameState,
                         foreground: SKRenderer, forceBackground: Bool = false) throws {
        let outW = target.colorAttachments[0].texture?.width ?? Int(frame.camera.size.width.rounded(.up))
        let outH = target.colorAttachments[0].texture?.height ?? Int(frame.camera.size.height.rounded(.up))
        let cap = min(1.0, 2560.0 / Double(max(1, max(outW, outH))))
        let width = max(1, Int((Double(outW) * cap).rounded(.up)))
        let height = max(1, Int((Double(outH) * cap).rounded(.up)))
        var recreated = false
        if backgroundTarget?.width != width || backgroundTarget?.height != height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            descriptor.storageMode = .private; descriptor.usage = [.renderTarget, .shaderRead]
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw ShadowLabError.setup("组合地表目标分配失败") }
            texture.label = "Meadow point-resolution backdrop"
            backgroundTarget = texture; recreated = true
        }
        let heroes = frame.heroes.map(HeroState.init)
        let heroChanged = heroes != lastHeroes
        let environmentChanged = frame.includeEnvironment != lastIncludesEnvironment
        // Moving casters are part of this cached backdrop, including their
        // shadows. Track foot roots as well as poses so a stationary gait frame
        // cannot leave the shadow behind while the SpriteKit actor advances.
        // Time-varying lighting and fog follow each submitted 60 Hz scene sample.
        // Reuse a static gait-test backdrop; never gate animated scenery at 30 Hz.
        let environmentAdvanced = frame.includeEnvironment && frame.time != lastRenderTime
        if forceBackground || recreated || frame.camera != lastCamera || environmentChanged
            || heroChanged || environmentAdvanced {
            let backdrop = MTLRenderPassDescriptor(); backdrop.colorAttachments[0].texture = backgroundTarget
            try encode(command: command, target: backdrop, camera: frame.camera, time: frame.time,
                       sunCast: frame.world.effects.currentCast, heroes: frame.heroes, alignment: alignmentReview, includeEnvironment: frame.includeEnvironment)
            lastRenderTime = frame.time; lastCamera = frame.camera
            lastHeroes = heroes; lastIncludesEnvironment = frame.includeEnvironment
        }
        guard let output = target.colorAttachments[0].texture else { throw ShadowLabError.setup("组合背景呈现编码失败") }
        let viewport = CGRect(x: 0, y: 0, width: output.width, height: output.height)
        // Gait review and pixel-alignment captures stay ungraded on purpose.
        if let post = postProcess, post.isEnabled, frame.includeEnvironment, !alignmentReview,
           let scene = foreground.scene {
            // 1. Backdrop + SpriteKit world (minus on-map UI) into the offscreen world target.
            let world = try post.worldTarget(width: output.width, height: output.height)
            let worldPass = MTLRenderPassDescriptor(); worldPass.colorAttachments[0].texture = world
            try encodeBackdrop(command: command, target: worldPass)
            let overlays = MeadowPostProcess.overlayNodes(in: frame.world, scene: scene)
            let restoreOverlays = MeadowPostProcess.hide(overlays)
            foreground.render(withViewport: viewport, commandBuffer: command, renderPassDescriptor: worldPass)
            restoreOverlays()
            // 2. Grade into the real target. 3. On-map UI on top, unblurred and ungraded.
            try post.encode(command: command, target: target, camera: frame.camera, time: frame.time)
            if !overlays.isEmpty {
                let restoreWorld = MeadowPostProcess.isolate(overlays, world: frame.world, scene: scene)
                target.colorAttachments[0].loadAction = .load
                (overlayRenderer ?? foreground).render(withViewport: viewport, commandBuffer: command, renderPassDescriptor: target)
                restoreWorld()
            }
            return
        }
        if postProcess?.isEnabled == false { postProcess?.releaseTargets() }
        try encodeBackdrop(command: command, target: target)
        foreground.render(withViewport: viewport, commandBuffer: command, renderPassDescriptor: target)
    }

    /// Clear `target`, draw the cached point-resolution backdrop, leave it loadable.
    private func encodeBackdrop(command: MTLCommandBuffer, target: MTLRenderPassDescriptor) throws {
        target.colorAttachments[0].loadAction = .clear; target.colorAttachments[0].storeAction = .store
        guard let present = command.makeRenderCommandEncoder(descriptor: target) else { throw ShadowLabError.setup("组合背景呈现编码失败") }
        present.label = "Point-resolution backdrop to Retina target"
        present.setRenderPipelineState(presentationPipeline)
        present.setFragmentTexture(backgroundTarget, index: 0)
        present.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        present.endEncoding()
        target.colorAttachments[0].loadAction = .load
    }

    /// Run only on the loader's worker queue, before any SpriteKit texture
    /// preload/rendering. Separate command buffers identify the failed native pass.
    func diagnoseStartup(size: CGSize, diagnostics: MeadowGPUDiagnostics = .shared,
                         progress: (Double, String) -> Void = { _, _ in }) throws {
        let pixels = CGSize(width: max(1, size.width.rounded(.up)), height: max(1, size.height.rounded(.up)))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: Int(pixels.width), height: Int(pixels.height), mipmapped: false)
        descriptor.storageMode = .private; descriptor.usage = .renderTarget
        guard let target = device.makeTexture(descriptor: descriptor) else { throw ShadowLabError.setup("地表诊断目标分配失败") }
        let camera = MeadowViewport(size: size, center: CGPoint(x: 640, y: 360), scale: min(size.width / 1280, size.height / 720))
        let heroes = (0..<3).map { MeadowHeroCaster(index: $0, foot: CGPoint(x: 300 + $0 * 100, y: 442), facing: 0, frame: 0) }
        let labels = ["A01 原生 Metal 清屏", "A02 地表材质（无阴影）", "A03 全物件＋待机人物阴影深度", "A04 地表阴影接收 PCF"]
        for (index, label) in labels.enumerated() {
            progress(Double(index) / Double(labels.count), label)
            diagnostics.beginStage(label, kind: "native Metal; no SpriteKit rendering", size: index == 2 ? CGSize(width: shadowSize, height: shadowSize) : pixels)
            let command = try MeadowGPUDiagnostics.command(queue: queue, label: label)
            let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = target
            if index == 0 {
                pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
                guard let clear = command.makeRenderCommandEncoder(descriptor: pass) else { throw ShadowLabError.setup("清屏诊断编码失败") }
                clear.label = label; clear.endEncoding()
            } else if index == 2 {
                try encodeShadowDepth(command: command, draws: shadowDraws(heroes: heroes), camera: camera, time: 1, sunCast: MeadowSun.cast)
            } else {
                try encodeGround(command: command, target: pass, camera: camera, time: 1, sunCast: MeadowSun.cast, shadows: index == 3)
            }
            command.commit(); command.waitUntilCompleted()
            if let error = command.error { throw diagnostics.failed(error, stage: label, command: command) }
            guard command.status == .completed else { throw diagnostics.failed(ShadowLabError.setup("诊断命令未完成"), stage: label, command: command) }
            diagnostics.passed(label, command: command)
        }
        progress(1, "原生 Metal 分通道检查完成")
    }

    func groundSnapshot(world: LivingWorld, width: Int = 768, height: Int = 432, roads: Bool = true, shadows: Bool = true, camera: MeadowViewport? = nil, alignment: Bool = false, heroes: [MeadowHeroCaster] = []) throws -> (image: UIImage, bgra: [UInt8]) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        d.storageMode = .shared; d.usage = .renderTarget
        guard let target = device.makeTexture(descriptor: d), let command = queue.makeCommandBuffer() else { throw ShadowLabError.setup("地面检查缓冲区失败") }
        let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = target
        try encode(command: command, target: pass, camera: camera ?? MeadowViewport(size: CGSize(width: width, height: height), center: CGPoint(x: 640, y: 360), scale: CGFloat(width) / 1280), time: 1, sunCast: world.effects.currentCast, heroes: heroes, shadows: shadows, roads: roads, alignment: alignment)
        command.commit(); command.waitUntilCompleted()
        if let error = command.error { throw error }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { target.getBytes($0.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0) }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData), let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { throw ShadowLabError.setup("地面检查图像失败") }
        return (UIImage(cgImage: image), bytes)
    }

    /// Native pipeline execution check: no image readback or effect inspection.
    func validateSubmission(world: LivingWorld, heroes: [MeadowHeroCaster]) throws {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 128, height: 72, mipmapped: false)
        d.storageMode = .private; d.usage = .renderTarget
        guard let texture = device.makeTexture(descriptor: d), let command = queue.makeCommandBuffer() else { throw ShadowLabError.setup("地图运行检查分配失败") }
        let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = texture
        try encode(command: command, target: pass, camera: MeadowViewport(size: CGSize(width: 128, height: 72), center: CGPoint(x: 640, y: 360), scale: 0.1), time: 1, sunCast: world.effects.currentCast, heroes: heroes)
        command.commit(); command.waitUntilCompleted()
        if let error = command.error { throw error }
        guard command.status == .completed else { throw ShadowLabError.setup("地图 Metal 检查未完成") }
    }
}

struct MeadowHeroCaster {
    let index: Int
    let foot: CGPoint
    let facing: Int
    let frame: Int
    var phase: CGFloat = 0
    var hairID:String?=nil
    var hairColorID:String?=nil
    var faceID:String?=nil
    var appearanceIndex: Int = 0
    var weaponID:String?="trainingSword"
    var armorID:String?
    /// Idle-breathing vertical scale, mirrored from the foreground sprite.
    var breath: CGFloat = 1
}

struct MeadowFrameState {
    let world: LivingWorld
    let camera: MeadowViewport
    let time: TimeInterval
    let heroes: [MeadowHeroCaster]
    var includeEnvironment: Bool = true
}

/// Map frame rate. Mac defaults to a steady 30 (a fanless Mac also encoding an AirPlay / Sidecar screen cannot hold
/// 60, and an uneven 40–60 looks worse than a steady 30); iPad keeps 60. "更多 › 地图 60 帧" switches it.
enum MeadowFrameRate {
    static let key = "meadow.highFrameRate"
    static var high: Bool {
        get {
            if let v = UserDefaults.standard.object(forKey: key) as? Bool { return v }
            #if targetEnvironment(macCatalyst)
            return false
            #else
            return true
            #endif
        }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    static var map: Int { high ? 60 : 30 }
}
