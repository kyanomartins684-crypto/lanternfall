import Foundation
import Metal
import MetalKit
import QuartzCore
import simd
import ImageIO
import UniformTypeIdentifiers

public struct LFUniforms {
    public var viewProjection: simd_float4x4
    public var camTime: SIMD4<Float>
    public var fog: SIMD4<Float>
    public var lighting: SIMD4<Float>
    public var tint: SIMD4<Float>
}

private final class LFRenderMesh {
    var opaqueBuffer: MTLBuffer?
    var opaqueIndices: MTLBuffer?
    var opaqueCount = 0
    var blendBuffer: MTLBuffer?
    var blendIndices: MTLBuffer?
    var blendCount = 0
}

/// Metal renderer for the new Lanternfall game: textured voxel chunks, coloured box models for
/// the player, the 21 mobs and dropped items, with the same face shading and light rules as the Godot version.
public final class LFRenderer: NSObject, MTKViewDelegate {
    public let device: MTLDevice
    private let queue: MTLCommandQueue
    private let textures = LFTextures.shared
    private var atlasTexture: MTLTexture?
    private var opaquePipeline: MTLRenderPipelineState?
    private var blendPipeline: MTLRenderPipelineState?
    private var depthState: MTLDepthStencilState?
    private var depthStateNoWrite: MTLDepthStencilState?
    public weak var game: LFGame? {
        didSet {
            // A different game (for example the title world) has its own chunks: drop old meshes.
            guard oldValue !== game else { return }
            meshes.removeAll()
            lastCenterChunk = LFChunkCoord(x: 99999, z: 99999)
            entityVertexBuffer = nil; entityIndexBuffer = nil; entityIndexCount = 0
            visibleChunks = 0; drawnTriangles = 0
        }
    }
    public var cameraPosition = SIMD3<Float>(0, 80, 0)
    public var cameraYaw: Float = 0
    public var cameraPitch: Float = 0
    public var fov: Float = 72 * .pi / 180
    public var aspect: Float = 1
    public var setupError: String?
    public private(set) var visibleChunks = 0
    public private(set) var drawnTriangles = 0
    private var meshes: [LFChunkCoord: LFRenderMesh] = [:]
    private var entityVertexBuffer: MTLBuffer?
    private var entityIndexBuffer: MTLBuffer?
    private var entityIndexCount = 0
    private var entityCapacity = 0
    private var entityIndices: [UInt32] = []
    private var entityVerts: [LFVertex] = []
    private var elapsed: Float = 0
    private var lastFrameTime = CACurrentMediaTime()
    private var frames = 0
    private var fpsWindow = CACurrentMediaTime()
    public private(set) var fps: Float = 0
    /// When set, the next drawn frame is copied into a PNG at this path (used for screenshots).
    public var capturePath: String?
    public private(set) var captured = false
    public var onCaptured: (() -> Void)?
    private var pendingCapture: (String, MTLTexture)?
    private var lastCenterChunk = LFChunkCoord(x: 99999, z: 99999)
    private var missingCursor = 0

    private static let faceN: [SIMD3<Float>] = [SIMD3(1, 0, 0), SIMD3(-1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, -1, 0), SIMD3(0, 0, 1), SIMD3(0, 0, -1)]
    private static let faceC: [[SIMD3<Float>]] = [
        [SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(1, 1, 0)],
        [SIMD3(0, 0, 1), SIMD3(0, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 1, 1)],
        [SIMD3(0, 1, 0), SIMD3(1, 1, 0), SIMD3(1, 1, 1), SIMD3(0, 1, 1)],
        [SIMD3(0, 0, 0), SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(0, 0, 1)],
        [SIMD3(0, 0, 1), SIMD3(1, 0, 1), SIMD3(1, 1, 1), SIMD3(0, 1, 1)],
        [SIMD3(1, 0, 0), SIMD3(0, 0, 0), SIMD3(0, 1, 0), SIMD3(1, 1, 0)]
    ]
    private static let faceUV: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)]
    private static let faceShade: [Float] = [0.82, 0.82, 1.0, 0.55, 0.72, 0.72]

    public init?(device: MTLDevice) {
        guard let q = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = q
        super.init()
        do { try setup() } catch {
            setupError = "\(error)"
            return nil
        }
    }

    private func setup() throws {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: LFTextures.width, height: LFTextures.height, mipmapped: false)
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { throw NSError(domain: "lf", code: 1) }
        textures.rgba.withUnsafeBytes { raw in
            tex.replace(region: MTLRegionMake2D(0, 0, LFTextures.width, LFTextures.height), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: LFTextures.width * 4)
        }
        atlasTexture = tex

        guard let library = device.makeDefaultLibrary() ?? (try? device.makeDefaultLibrary(bundle: .main)) else { throw NSError(domain: "lf", code: 2) }
        guard let vf = library.makeFunction(name: "lfVertex"), let ff = library.makeFunction(name: "lfFragment") else { throw NSError(domain: "lf", code: 3) }
        let vd = MTLVertexDescriptor()
        vd.attributes[0].format = .float3; vd.attributes[0].offset = 0; vd.attributes[0].bufferIndex = 0
        vd.attributes[1].format = .float2; vd.attributes[1].offset = 12; vd.attributes[1].bufferIndex = 0
        vd.attributes[2].format = .float4; vd.attributes[2].offset = 20; vd.attributes[2].bufferIndex = 0
        vd.attributes[3].format = .float2; vd.attributes[3].offset = 36; vd.attributes[3].bufferIndex = 0
        vd.layouts[0].stride = 44
        vd.layouts[0].stepFunction = .perVertex

        func makePipeline(blend: Bool) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = vf
            d.fragmentFunction = ff
            d.vertexDescriptor = vd
            d.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
            d.depthAttachmentPixelFormat = .depth32Float
            d.rasterSampleCount = 1
            if blend {
                d.colorAttachments[0].isBlendingEnabled = true
                d.colorAttachments[0].rgbBlendOperation = .add
                d.colorAttachments[0].alphaBlendOperation = .add
                d.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
                d.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                d.colorAttachments[0].sourceAlphaBlendFactor = .one
                d.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        opaquePipeline = try makePipeline(blend: false)
        blendPipeline = try makePipeline(blend: true)

        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .less
        ds.isDepthWriteEnabled = true
        depthState = device.makeDepthStencilState(descriptor: ds)
        ds.isDepthWriteEnabled = false
        depthStateNoWrite = device.makeDepthStencilState(descriptor: ds)
    }

    // MARK: MTKViewDelegate

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        if size.height > 0 { aspect = Float(size.width / size.height) }
    }

    private struct LFSceneLook {
        var camPos: SIMD3<Float>
        var viewProjection: simd_float4x4
        var fogLin: SIMD4<Float>
        var tintLin: SIMD4<Float>
        var day: Float
        var fogDensity: Float
    }

    private func sceneLook(_ g: LFGame, aspect: Float) -> LFSceneLook {
        let day = g.daylight
        let biome = g.currentBiome
        let fogCol = biome.fogNight.mixed(biome.fogDay, day)
        let tintMix = min(max((day - 0.12) / 0.55, 0), 1)
        let tint = LFColor(r: 0.6, g: 0.66, b: 0.92).mixed(LFColor(r: 1, g: 1, b: 1), tintMix)
        let fwd = g.lookDir
        var camPos: SIMD3<Float>
        if g.thirdPerson {
            let eye = g.eye
            var dist: Float = 3.9
            var t: Float = 0.4
            while t < dist {
                let p = eye - fwd * t
                if g.world.isSolid(Int(floor(p.x)), Int(floor(p.y)), Int(floor(p.z))) { dist = max(0.4, t - 0.3); break }
                t += 0.25
            }
            camPos = eye - fwd * dist + SIMD3(0, 0.28, 0)
        } else {
            camPos = g.eye
        }
        cameraPosition = camPos
        let proj = LFRenderer.perspective(fovY: fov, aspect: max(0.2, aspect), near: 0.08, far: 260)
        let viewM = LFRenderer.lookAt(eye: camPos, target: camPos + fwd, up: SIMD3(0, 1, 0))
        return LFSceneLook(camPos: camPos, viewProjection: simd_mul(proj, viewM), fogLin: LFRenderer.lin(fogCol.simd),
                           tintLin: LFRenderer.lin(tint.simd), day: day, fogDensity: 0.010)
    }

    private func encodeScene(_ enc: MTLRenderCommandEncoder, _ g: LFGame, _ look: LFSceneLook) -> (Int, Int) {
        elapsed += 0.0001
        _ = elapsed
        var u = LFUniforms(viewProjection: look.viewProjection,
                           camTime: SIMD4(look.camPos.x, look.camPos.y, look.camPos.z, elapsed),
                           fog: SIMD4(look.fogLin.x, look.fogLin.y, look.fogLin.z, look.fogDensity),
                           lighting: SIMD4(look.day, 1.0, 0.1, 0),
                           tint: SIMD4(look.tintLin.x, look.tintLin.y, look.tintLin.z, 0.08))
        enc.setCullMode(.none)
        enc.setVertexBytes(&u, length: MemoryLayout<LFUniforms>.stride, index: 1)
        enc.setFragmentBytes(&u, length: MemoryLayout<LFUniforms>.stride, index: 1)
        enc.setFragmentTexture(atlasTexture, index: 0)
        var tris = 0
        var visible = 0
        enc.setRenderPipelineState(opaquePipeline!)
        enc.setDepthStencilState(depthState)
        for (_, m) in meshes {
            guard let vb = m.opaqueBuffer, let ib = m.opaqueIndices, m.opaqueCount > 0 else { continue }
            enc.setVertexBuffer(vb, offset: 0, index: 0)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: m.opaqueCount, indexType: .uint32, indexBuffer: ib, indexBufferOffset: 0)
            tris += m.opaqueCount / 3
            visible += 1
        }
        if let vb = entityVertexBuffer, let ib = entityIndexBuffer, entityIndexCount > 0 {
            enc.setVertexBuffer(vb, offset: 0, index: 0)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: entityIndexCount, indexType: .uint32, indexBuffer: ib, indexBufferOffset: 0)
            tris += entityIndexCount / 3
        }
        enc.setRenderPipelineState(blendPipeline!)
        enc.setDepthStencilState(depthStateNoWrite)
        for (_, m) in meshes {
            guard let vb = m.blendBuffer, let ib = m.blendIndices, m.blendCount > 0 else { continue }
            enc.setVertexBuffer(vb, offset: 0, index: 0)
            enc.drawIndexedPrimitives(type: .triangle, indexCount: m.blendCount, indexType: .uint32, indexBuffer: ib, indexBufferOffset: 0)
            tris += m.blendCount / 3
        }
        return (tris, visible)
    }

    public func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(0.1, now - lastFrameTime))
        lastFrameTime = now
        elapsed += dt
        frames += 1
        if now - fpsWindow >= 1.0 {
            fps = Float(frames) / Float(now - fpsWindow)
            frames = 0
            fpsWindow = now
        }
        aspect = view.drawableSize.height > 0 ? Float(view.drawableSize.width / view.drawableSize.height) : aspect
        if frames <= 2 { lfLog("draw frame=\(frames) size=\(view.drawableSize) game=\(game != nil)") }
        guard let g = game else { return }
        streamChunks(g)
        // Grow the generated area while the game runs so the first seconds fill the view.
        if frames % 6 == 0 { growChunks(g) }
        buildEntities(g)
        let look = sceneLook(g, aspect: aspect)
        view.clearColor = MTLClearColor(red: Double(look.fogLin.x), green: Double(look.fogLin.y), blue: Double(look.fogLin.z), alpha: 1)
        guard let drawable = view.currentDrawable, let pass = view.currentRenderPassDescriptor,
              let cmd = queue.makeCommandBuffer(), let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else {
            if frames <= 3 { lfLog("draw: no drawable/pass (frames=\(frames))") }
            return
        }
        let (tris, visible) = encodeScene(enc, g, look)
        enc.endEncoding()
        if let path = capturePath {
            lfLog("capture -> \(path)")
            capturePath = nil
            let src = drawable.texture
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: src.pixelFormat, width: src.width, height: src.height, mipmapped: false)
            td.usage = [.shaderRead]
            td.storageMode = .shared
            if let tex = device.makeTexture(descriptor: td), let blit = cmd.makeBlitCommandEncoder() {
                blit.copy(from: src, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                          sourceSize: MTLSize(width: src.width, height: src.height, depth: 1),
                          to: tex, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
                blit.endEncoding()
                pendingCapture = (path, tex)
            }
        }
        cmd.present(drawable)
        cmd.commit()
        drawnTriangles = tris
        visibleChunks = visible
        if let (path, tex) = pendingCapture {
            pendingCapture = nil
            cmd.waitUntilCompleted()
            let ok = LFRenderer.saveTexturePNG(tex, to: path)
            lfLog("capture saved=\(ok)")
            if ok {
                captured = true
                onCaptured?()
            }
        }
    }

    /// Draws the world into an off-screen texture and writes it to a PNG. This does not need a
    /// window, so proof screenshots work even while the Mac display is asleep or locked.
    #if os(macOS)
    public func renderOffscreen(_ g: LFGame, width: Int, height: Int, to path: String) -> Bool {
        let px = g.renderRadius
        let pcx = Int(floor(g.pos.x)) >> 4; let pcz = Int(floor(g.pos.z)) >> 4
        for dx in -px...px { for dz in -px...px { g.world.ensureChunk(LFChunkCoord(x: pcx + dx, z: pcz + dz)) } }
        for c in g.world.dirtyList() {
            g.world.clearDirty(c)
            if abs(c.x - pcx) > px + 1 || abs(c.z - pcz) > px + 1 { continue }
            if g.world.chunk(c) != nil { storeMesh(c, g.world.buildMesh(c)) }
        }
        for dx in -px...px { for dz in -px...px {
            let c = LFChunkCoord(x: pcx + dx, z: pcz + dz)
            if meshes[c] == nil, g.world.chunk(c) != nil { storeMesh(c, g.world.buildMesh(c)) }
        } }
        buildEntities(g)
        let look = sceneLook(g, aspect: Float(width) / Float(height))
        let colorDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
        colorDesc.usage = [.renderTarget, .shaderRead]
        colorDesc.storageMode = .shared
        let depthDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: width, height: height, mipmapped: false)
        depthDesc.usage = [.renderTarget]
        depthDesc.storageMode = .private
        guard let colorTex = device.makeTexture(descriptor: colorDesc), let depthTex = device.makeTexture(descriptor: depthDesc),
              let cmd = queue.makeCommandBuffer() else { return false }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = colorTex
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: Double(look.fogLin.x), green: Double(look.fogLin.y), blue: Double(look.fogLin.z), alpha: 1)
        pass.depthAttachment.texture = depthTex
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1.0
        guard let enc = cmd.makeRenderCommandEncoder(descriptor: pass) else { return false }
        let (tris, visible) = encodeScene(enc, g, look)
        enc.endEncoding()
        cmd.commit()
        cmd.waitUntilCompleted()
        drawnTriangles = tris
        visibleChunks = visible
        let ok = LFRenderer.saveTexturePNG(colorTex, to: path)
        lfLog("offscreen render saved=\(ok) tris=\(tris) chunks=\(visible) -> \(path)")
        return ok
    }
    #endif

    /// Generates the remaining chunks around the player over several frames.
    private func growChunks(_ g: LFGame) {
        let r = g.renderRadius
        let pcx = Int(floor(g.pos.x)) >> 4; let pcz = Int(floor(g.pos.z)) >> 4
        var made = 0
        for dx in -r...r {
            for dz in -r...r {
                let c = LFChunkCoord(x: pcx + dx, z: pcz + dz)
                if g.world.chunk(c) == nil {
                    g.world.ensureChunk(c)
                    made += 1
                    if made >= 1 { return }
                }
            }
        }
    }

    /// Writes a BGRA8 Metal texture to a PNG file.
    static func saveTexturePNG(_ tex: MTLTexture, to path: String) -> Bool {
        let w = tex.width; let h = tex.height
        let bpr = w * 4
        var bytes = [UInt8](repeating: 0, count: bpr * h)
        tex.getBytes(&bytes, bytesPerRow: bpr, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return false }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue).union(.byteOrder32Little)
        guard let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bpr, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return false }
        let url = URL(fileURLWithPath: path)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, img, nil)
        return CGImageDestinationFinalize(dest)
    }

    // MARK: Chunk streaming

    private func streamChunks(_ g: LFGame) {
        let world = g.world
        let r = g.renderRadius
        let pcx = Int(floor(g.pos.x)) >> 4
        let pcz = Int(floor(g.pos.z)) >> 4
        let center = LFChunkCoord(x: pcx, z: pcz)
        if center != lastCenterChunk {
            lastCenterChunk = center
            // Drop meshes that are now out of range.
            for c in meshes.keys where abs(c.x - pcx) > r + 1 || abs(c.z - pcz) > r + 1 {
                meshes.removeValue(forKey: c)
            }
        }
        // Generate up to 1 missing chunk per frame (nearest first).
        var best: LFChunkCoord?
        var bestD = Int.max
        for dx in -r...r {
            for dz in -r...r {
                let c = LFChunkCoord(x: pcx + dx, z: pcz + dz)
                if world.chunk(c) == nil {
                    let d = dx * dx + dz * dz
                    if d < bestD { bestD = d; best = c }
                }
            }
        }
        if let c = best {
            world.ensureChunk(c)
            let mesh = world.buildMesh(c)
            storeMesh(c, mesh)
        }
        // Rebuild up to 2 dirty chunks per frame.
        var rebuilt = 0
        for c in world.dirtyList() {
            if rebuilt >= 2 { break }
            world.clearDirty(c)
            if abs(c.x - pcx) > r + 1 || abs(c.z - pcz) > r + 1 { continue }
            if world.chunk(c) == nil { continue }
            storeMesh(c, world.buildMesh(c))
            rebuilt += 1
        }
    }

    private func storeMesh(_ c: LFChunkCoord, _ mesh: LFMeshData) {
        if mesh.isEmpty { meshes.removeValue(forKey: c); return }
        let rm = meshes[c] ?? LFRenderMesh()
        if !mesh.opaque.isEmpty {
            rm.opaqueBuffer = device.makeBuffer(bytes: mesh.opaque, length: mesh.opaque.count * MemoryLayout<LFVertex>.stride, options: .storageModeShared)
            rm.opaqueIndices = device.makeBuffer(bytes: mesh.opaqueIndices, length: mesh.opaqueIndices.count * 4, options: .storageModeShared)
            rm.opaqueCount = mesh.opaqueIndices.count
        } else {
            rm.opaqueBuffer = nil; rm.opaqueIndices = nil; rm.opaqueCount = 0
        }
        if !mesh.blend.isEmpty {
            rm.blendBuffer = device.makeBuffer(bytes: mesh.blend, length: mesh.blend.count * MemoryLayout<LFVertex>.stride, options: .storageModeShared)
            rm.blendIndices = device.makeBuffer(bytes: mesh.blendIndices, length: mesh.blendIndices.count * 4, options: .storageModeShared)
            rm.blendCount = mesh.blendIndices.count
        } else {
            rm.blendBuffer = nil; rm.blendIndices = nil; rm.blendCount = 0
        }
        meshes[c] = rm
    }

    // MARK: Entity boxes

    static func lin(_ c: SIMD4<Float>) -> SIMD4<Float> {
        return SIMD4(pow(max(0, c.x), 2.2), pow(max(0, c.y), 2.2), pow(max(0, c.z), 2.2), c.w)
    }

    private func appendModel(_ model: LFBoxModel, origin: SIMD3<Float>, yaw: Float, light: SIMD2<Float>) {
        for b in model.boxes {
            let half = b.size * 0.5
            let col = LFRenderer.lin(b.color)
            for f in 0..<6 {
                let shade = LFRenderer.faceShade[f]
                let base = UInt32(entityVerts.count)
                for ci in 0..<4 {
                    let cc = LFRenderer.faceC[f][ci]
                    var p = (cc * 2 - SIMD3(1, 1, 1)) * half + b.center
                    // Rotate around the pivot: roll (Z), pitch (X), yaw (Y).
                    var r = p - b.pivot
                    if b.roll != 0 { let c = cos(b.roll), s = sin(b.roll); r = SIMD3(r.x * c - r.y * s, r.x * s + r.y * c, r.z) }
                    if b.pitch != 0 { let c = cos(b.pitch), s = sin(b.pitch); r = SIMD3(r.x, r.y * c - r.z * s, r.y * s + r.z * c) }
                    if b.yaw != 0 { let c = cos(b.yaw), s = sin(b.yaw); r = SIMD3(r.x * c + r.z * s, r.y, -r.x * s + r.z * c) }
                    p = r + b.pivot
                    // Model yaw around the feet, then move to the world position.
                    let c = cos(yaw), s = sin(yaw)
                    let w = SIMD3(p.x * c + p.z * s, p.y, -p.x * s + p.z * c) + origin
                    entityVerts.append(LFVertex(w.x, w.y, w.z, 0.5, 0.5, col.x * shade, col.y * shade, col.z * shade, col.w, light.x, light.y))
                }
                entityIndices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
            }
        }
    }

    private func appendCube(center: SIMD3<Float>, size: Float, color: LFColor, uv: (SIMD2<Float>, SIMD2<Float>), spin: Float, light: SIMD2<Float>) {
        appendBox(center: center, size: SIMD3<Float>(size, size, size), color: color, uv: uv, spin: spin, light: light)
    }

    private func appendBox(center: SIMD3<Float>, size: SIMD3<Float>, color: LFColor, uv: (SIMD2<Float>, SIMD2<Float>), spin: Float, light: SIMD2<Float>) {
        let linC = LFRenderer.lin(color.simd)
        let half = size * 0.5
        let pivot = center
        for f in 0..<6 {
            let shade = LFRenderer.faceShade[f]
            let base = UInt32(entityVerts.count)
            for ci in 0..<4 {
                let cc = LFRenderer.faceC[f][ci]
                let t = LFRenderer.faceUV[ci]
                var p = (cc * 2 - SIMD3(1, 1, 1)) * half + center
                let r = p - pivot
                let c = cos(spin), s = sin(spin)
                p = SIMD3(r.x * c + r.z * s, r.y, -r.x * s + r.z * c) + pivot
                let u = uv.0.x + (uv.1.x - uv.0.x) * t.x
                let v = uv.0.y + (uv.1.y - uv.0.y) * t.y
                entityVerts.append(LFVertex(p.x, p.y, p.z, u, v, linC.x * shade, linC.y * shade, linC.z * shade, linC.w, light.x, light.y))
            }
            entityIndices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
        }
    }

    private func appendWireBox(min p0: SIMD3<Float>, light: SIMD2<Float>) {
        let t: Float = 0.025
        let e: Float = 0.004
        let lo = p0 - SIMD3(e, e, e)
        let hi = p0 + SIMD3(1 + e, 1 + e, 1 + e)
        let col = LFColor(r: 0.03, g: 0.03, b: 0.03, a: 1)
        func edge(_ a: SIMD3<Float>, _ b: SIMD3<Float>) {
            let c = (a + b) * 0.5
            let s = abs(b.x - a.x) + abs(b.y - a.y) + abs(b.z - a.z) + t
            appendCube(center: c, size: 0.03, color: LFColor(r: 0.4, g: 0.4, b: 0.4, a: 1), uv: (SIMD2(0.005, 0.005), SIMD2(0.006, 0.006)), spin: 0, light: light)
            _ = s; _ = col
            _ = (hi, lo)
        }
        // 12 thin bars built as long boxes along X, Y and Z at the 8 corners.
        let corners = [lo, SIMD3(hi.x, lo.y, lo.z), SIMD3(lo.x, hi.y, lo.z), SIMD3(hi.x, hi.y, lo.z),
                       SIMD3(lo.x, lo.y, hi.z), SIMD3(hi.x, lo.y, hi.z), SIMD3(lo.x, hi.y, hi.z), hi]
        for i in 0..<8 {
            for j in (i + 1)..<8 {
                let a = corners[i]; let b = corners[j]
                let diff = abs(b.x - a.x) + abs(b.y - a.y) + abs(b.z - a.z)
                if abs(diff - (hi.x - lo.x)) < 0.01 || abs(diff - (hi.y - lo.y)) < 0.01 || abs(diff - (hi.z - lo.z)) < 0.01 {
                    let c = (a + b) * 0.5
                    let sz = SIMD3(max(abs(b.x - a.x), 0.03), max(abs(b.y - a.y), 0.03), max(abs(b.z - a.z), 0.03))
                    let base = UInt32(entityVerts.count)
                    for f in 0..<6 {
                        let shade = LFRenderer.faceShade[f]
                        for ci in 0..<4 {
                            let cc = LFRenderer.faceC[f][ci]
                            let p = (cc * 2 - SIMD3(1, 1, 1)) * sz * 0.5 + c
                            entityVerts.append(LFVertex(p.x, p.y, p.z, 0.5, 0.5, pow(0.06, 2.2) * shade, pow(0.06, 2.2) * shade, pow(0.06, 2.2) * shade, 1, light.x, light.y))
                        }
                        entityIndices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
                    }
                }
            }
        }
        _ = edge
    }

    private func buildEntities(_ g: LFGame) {
        entityVerts.removeAll(keepingCapacity: true)
        entityIndices.removeAll(keepingCapacity: true)
        let day = g.daylight
        let light = SIMD2<Float>(day * 0.86 + 0.14, 0.32)
        let white = (SIMD2<Float>(0.01, 0.01), SIMD2<Float>(0.02, 0.02))

        if g.thirdPerson {
            let model = LFAvatarGeometry.build(g.avatar.resolve(), walkPhase: g.walkPhase, moving: g.moveAmount > 0.12, swing: g.swing)
            appendModel(model, origin: g.pos, yaw: g.yaw, light: light)
        }
        for m in g.mobs {
            let model = LFMobGeometry.build(m.def, walkPhase: m.walkPhase, moving: m.moving, windup: m.windup > 0 ? 1 : 0, job: m.job)
            appendModel(model, origin: m.pos, yaw: m.yaw, light: light)
        }
        for d in g.drops {
            let uv = textures.uvForItem(d.key)
            let bob = sin(d.age * 3) * 0.06
            appendCube(center: d.pos + SIMD3(0, bob, 0), size: 0.3, color: LFColor(r: 1, g: 1, b: 1, a: 1), uv: uv, spin: d.age * 1.8, light: light)
        }
        // Block break particles: small cube pieces in the block's colours that shrink away.
        for p in g.particles {
            let k = max(0, 1 - p.age / p.life)
            appendCube(center: p.pos, size: 0.17 * k + 0.01, color: p.color, uv: white, spin: p.age * 5, light: light)
        }
        let skyLight = SIMD2<Float>(1.0, 1.0)
        // Ranged mob and boss shots: glowing cubes that tumble in flight.
        for pr in g.projectiles {
            appendCube(center: pr.pos, size: 0.24, color: pr.color, uv: white, spin: pr.life * 2, light: skyLight)
        }
        // Square sun: bright, flat and unlit, high in the sky along the daytime arc.
        if g.dayTime < 0.52 {
            let a = Float.pi * (g.dayTime / 0.5)
            var d = SIMD3<Float>(cos(a), sin(a) * 0.62 + 0.06, 0.35)
            d /= simd_length(d)
            appendBox(center: g.pos + d * 240 + SIMD3<Float>(0, 0.6, 0), size: SIMD3<Float>(26, 26, 1.2),
                      color: LFColor(r: 1.0, g: 0.96, b: 0.62, a: 1), uv: white, spin: 0, light: skyLight)
        }
        // Flat white cloud blocks drifting slowly across the sky around the player.
        let drift = (g.playTime * 1.4).truncatingRemainder(dividingBy: 320)
        for i in 0..<24 {
            var cx = Float((i * 7919 + 13) % 320) - drift
            cx = cx.truncatingRemainder(dividingBy: 320)
            if cx < 0 { cx += 320 }
            let wx = g.pos.x + cx
            let wz = g.pos.z + Float((i * 104729 + 41) % 140) - 70
            let wy: Float = 98 + Float((i * 5) % 5)
            let w = 12 + Float((i * 31) % 14)
            let dd = 6 + Float((i * 17) % 8)
            appendBox(center: SIMD3(wx, wy, wz), size: SIMD3<Float>(w, 2.4, dd),
                      color: LFColor(r: 1, g: 1, b: 1, a: 1), uv: white, spin: 0, light: skyLight)
        }
        if let hit = g.target, g.mineProgress > 0 {
            // 8-stage crack overlay: dark line pieces grow over all faces of the mined block.
            let stage = min(7, max(0, Int(g.mineProgress * 8)))
            let origin = SIMD3(Float(hit.x), Float(hit.y), Float(hit.z))
            let dark = LFColor(r: 0.04, g: 0.035, b: 0.03, a: 1)
            let segs: [(Float, Float, Float, Float)] = [
                (0.20, 0.36, 0.22, 0.08), (0.36, 0.44, 0.08, 0.18), (0.44, 0.48, 0.22, 0.08), (0.62, 0.40, 0.08, 0.18),
                (0.66, 0.24, 0.18, 0.08), (0.26, 0.62, 0.22, 0.08), (0.50, 0.66, 0.08, 0.18), (0.58, 0.76, 0.24, 0.08)
            ]
            let eps: Float = 0.006
            let t: Float = 0.01
            for i in 0...stage {
                let s = segs[i]
                let cu = s.0 + s.2 * 0.5
                let cv = s.1 + s.3 * 0.5
                // top and bottom faces: u -> x, v -> z
                appendBox(center: origin + SIMD3(cu, 1 + eps, cv), size: SIMD3(s.2, t, s.3), color: dark, uv: white, spin: 0, light: skyLight)
                appendBox(center: origin + SIMD3(cu, -eps, cv), size: SIMD3(s.2, t, s.3), color: dark, uv: white, spin: 0, light: skyLight)
                // +X and -X faces: u -> z, v -> y
                appendBox(center: origin + SIMD3(1 + eps, cv, cu), size: SIMD3(t, s.3, s.2), color: dark, uv: white, spin: 0, light: skyLight)
                appendBox(center: origin + SIMD3(-eps, cv, cu), size: SIMD3(t, s.3, s.2), color: dark, uv: white, spin: 0, light: skyLight)
                // +Z and -Z faces: u -> x, v -> y
                appendBox(center: origin + SIMD3(cu, cv, 1 + eps), size: SIMD3(s.2, s.3, t), color: dark, uv: white, spin: 0, light: skyLight)
                appendBox(center: origin + SIMD3(cu, cv, -eps), size: SIMD3(s.2, s.3, t), color: dark, uv: white, spin: 0, light: skyLight)
            }
        }
        _ = white
        let vCount = entityVerts.count
        if vCount > 0 {
            let vBytes = vCount * MemoryLayout<LFVertex>.stride
            if entityCapacity < vBytes {
                entityVertexBuffer = device.makeBuffer(length: max(vBytes, 1 << 20), options: .storageModeShared)
                entityCapacity = max(vBytes, 1 << 20)
            }
            if let vb = entityVertexBuffer {
                entityVerts.withUnsafeBytes { raw in
                    vb.contents().copyMemory(from: raw.baseAddress!, byteCount: vBytes)
                }
            }
            entityIndexBuffer = device.makeBuffer(bytes: entityIndices, length: entityIndices.count * 4, options: .storageModeShared)
            entityIndexCount = entityIndices.count
        } else {
            entityIndexCount = 0
        }
    }

    // MARK: Matrices

    static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let y = 1 / tan(fovY * 0.5)
        let x = y / aspect
        let z = far / (near - far)
        let col0 = SIMD4<Float>(x, 0, 0, 0)
        let col1 = SIMD4<Float>(0, y, 0, 0)
        let col2 = SIMD4<Float>(0, 0, z, -1)
        let col3 = SIMD4<Float>(0, 0, near * z, 0)
        return simd_float4x4(col0, col1, col2, col3)
    }

    static func lookAt(eye: SIMD3<Float>, target: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let f = simd_normalize(target - eye)
        let s = simd_normalize(simd_cross(f, up))
        let u = simd_cross(s, f)
        let col0 = SIMD4<Float>(s.x, u.x, -f.x, 0)
        let col1 = SIMD4<Float>(s.y, u.y, -f.y, 0)
        let col2 = SIMD4<Float>(s.z, u.z, -f.z, 0)
        let col3 = SIMD4<Float>(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)
        return simd_float4x4(col0, col1, col2, col3)
    }
}
