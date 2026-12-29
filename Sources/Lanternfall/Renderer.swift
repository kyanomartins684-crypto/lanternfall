import Foundation
import Metal
import MetalKit
import QuartzCore
import simd
import LanternCore

struct Uniforms {
    var viewProjection: simd_float4x4
    var model: simd_float4x4
    var cameraTime: SIMD4<Float>
    var fogColor: SIMD4<Float>
    var lighting: SIMD4<Float>
    var atlasInfo: SIMD4<Float>
}

struct EntityVertex {
    var position: SIMD3<Float>
    var color: SIMD4<Float>
}

private func simd_distance_to_chunk(_ c: ChunkCoordinate, _ p: SIMD3<Float>) -> Float {
    let center = SIMD3(Float(c.x * 32 + 16), Float(c.y * 32 + 16), Float(c.z * 32 + 16))
    return simd_distance(center, p)
}

final class ChunkRenderMesh {
    let coord: ChunkCoordinate
    var opaque: (MTLBuffer, MTLBuffer, Int)?
    var cutout: (MTLBuffer, MTLBuffer, Int)?
    var translucent: (MTLBuffer, MTLBuffer, Int)?

    init(coord: ChunkCoordinate) { self.coord = coord }

    var isEmpty: Bool { opaque == nil && cutout == nil && translucent == nil }
}

final class Renderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let atlas: TextureAtlas
    let atlasTexture: MTLTexture
    let depthPixelFormat: MTLPixelFormat
    var opaquePipeline: MTLRenderPipelineState?
    var cutoutPipeline: MTLRenderPipelineState?
    var translucentPipeline: MTLRenderPipelineState?
    var colorPipeline: MTLRenderPipelineState?
    var depthState: MTLDepthStencilState?
    var depthStateNoWrite: MTLDepthStencilState?

    let world: World
    var engine: GameEngine?
    var onFrame: ((Float) -> Void)?
    var meshes: [ChunkCoordinate: ChunkRenderMesh] = [:]
    var cameraPosition = SIMD3<Float>(0.5, 72, 0.5)
    var yaw: Float = 0.35
    var pitch: Float = -0.14
    var fov: Float = 74 * .pi / 180
    var renderDistance = 2
    var elapsed: Float = 0
    private var lastFrameTime: CFTimeInterval = CACurrentMediaTime()
    private let stateLock = NSLock()
    private var pendingCoords: [ChunkCoordinate] = []
    private var requested: Set<ChunkCoordinate> = []
    private let buildQueue = DispatchQueue(label: "lanternfall.chunkbuild", qos: .utility)
    private var chunksBuilt: Set<ChunkCoordinate> = []
    private var pendingMeshData: [(ChunkCoordinate, ChunkMeshData)] = []
    private var lastStreamTime: CFTimeInterval = 0
    private var lastDirtyTime: CFTimeInterval = 0
    var onStats: ((Double, Int, Int) -> Void)?
    private var frameCounter = 0
    private var fpsTimer: CFTimeInterval = CACurrentMediaTime()
    private var fpsValue: Double = 0
    var debugOverlay = false
    private var colorVertexBuffer: MTLBuffer?
    private var colorVertexCount = 0
    private var skyVertexBuffer: MTLBuffer?
    var setupError: String?
    private var visibleMeshScratch: [ChunkRenderMesh] = []
    private var colorVertexScratch: [EntityVertex] = []
    private var sortedTranslucentScratch: [(coord: ChunkCoordinate, distance: Float)] = []

    static func preferredDepthFormat(for device: MTLDevice) -> MTLPixelFormat {
        // Plain Metal depth format that works on Intel Iris (Metal 2) GPUs.
        return .depth32Float
    }

    init?(device: MTLDevice, engine: GameEngine) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.commandQueue = queue
        self.engine = engine
        self.world = engine.world
        self.atlas = TextureAtlas.shared
        self.depthPixelFormat = Renderer.preferredDepthFormat(for: device)
        guard let texture = Renderer.makeAtlasTexture(device: device, atlas: atlas) else { return nil }
        self.atlasTexture = texture
        super.init()
        do {
            try buildPipelines()
        } catch {
            self.setupError = "Metal setup failed: \(error.localizedDescription)"
            return nil
        }
        cameraPosition = engine.eyePosition
        requestInitialArea()
    }

    private static func makeAtlasTexture(device: MTLDevice, atlas: TextureAtlas) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: atlas.width, height: atlas.height, mipmapped: true)
        desc.usage = [.shaderRead]
        desc.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: desc) else { return nil }
        atlas.rgba.withUnsafeBytes { raw in
            texture.replace(region: MTLRegionMake2D(0, 0, atlas.width, atlas.height), mipmapLevel: 0, withBytes: raw.baseAddress!, bytesPerRow: atlas.width * 4)
        }
        if let queue = device.makeCommandQueue(), let cmd = queue.makeCommandBuffer(), let blit = cmd.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            cmd.commit()
            cmd.waitUntilCompleted()
        }
        return texture
    }

    private enum RenderSetupError: LocalizedError {
        case libraryMissing
        case functionMissing(String)
        case pipeline(String)

        var errorDescription: String? {
            switch self {
            case .libraryMissing: return "The Metal shader library could not be loaded."
            case .functionMissing(let name): return "The Metal shader function '\(name)' is missing."
            case .pipeline(let name): return "The Metal render pipeline '\(name)' could not be created."
            }
        }
    }

    private func buildPipelines() throws {
        guard let library = device.makeDefaultLibrary() else { throw RenderSetupError.libraryMissing }
        let vertexDescriptor = MTLVertexDescriptor()
        vertexDescriptor.attributes[0].format = .float3
        vertexDescriptor.attributes[0].offset = 0
        vertexDescriptor.attributes[0].bufferIndex = 0
        vertexDescriptor.attributes[1].format = .uint
        vertexDescriptor.attributes[1].offset = 12
        vertexDescriptor.attributes[1].bufferIndex = 0
        vertexDescriptor.attributes[2].format = .uint
        vertexDescriptor.attributes[2].offset = 16
        vertexDescriptor.attributes[2].bufferIndex = 0
        vertexDescriptor.layouts[0].stride = MemoryLayout<PackedVertex>.stride
        vertexDescriptor.layouts[0].stepFunction = .perVertex

        func makePipeline(name: String, blend: Bool) throws -> MTLRenderPipelineState {
            guard let vf = library.makeFunction(name: "lanternVertex") else { throw RenderSetupError.functionMissing("lanternVertex") }
            guard let ff = library.makeFunction(name: "lanternFragment") else { throw RenderSetupError.functionMissing("lanternFragment") }
            let d = MTLRenderPipelineDescriptor()
            d.label = name
            d.vertexFunction = vf
            d.fragmentFunction = ff
            d.vertexDescriptor = vertexDescriptor
            d.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
            d.depthAttachmentPixelFormat = depthPixelFormat
            d.colorAttachments[0].isBlendingEnabled = blend
            if blend {
                d.colorAttachments[0].rgbBlendOperation = .add
                d.colorAttachments[0].alphaBlendOperation = .add
                d.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
                d.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                d.colorAttachments[0].sourceAlphaBlendFactor = .one
                d.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do { return try device.makeRenderPipelineState(descriptor: d) }
            catch { throw RenderSetupError.pipeline("\(name): \(error.localizedDescription)") }
        }
        opaquePipeline = try makePipeline(name: "opaque", blend: false)
        cutoutPipeline = try makePipeline(name: "cutout", blend: false)
        translucentPipeline = try makePipeline(name: "translucent", blend: true)

        // Coloured boxes for creatures, villagers, particles and building/placement highlights.
        let colorDescriptor = MTLVertexDescriptor()
        colorDescriptor.attributes[0].format = .float3
        colorDescriptor.attributes[0].offset = 0
        colorDescriptor.attributes[0].bufferIndex = 0
        colorDescriptor.attributes[1].format = .float4
        colorDescriptor.attributes[1].offset = 16
        colorDescriptor.attributes[1].bufferIndex = 0
        colorDescriptor.layouts[0].stride = MemoryLayout<EntityVertex>.stride
        guard let cv = library.makeFunction(name: "lanternColorVertex") else { throw RenderSetupError.functionMissing("lanternColorVertex") }
        guard let cf = library.makeFunction(name: "lanternColorFragment") else { throw RenderSetupError.functionMissing("lanternColorFragment") }
        let cd = MTLRenderPipelineDescriptor()
        cd.label = "color"
        cd.vertexFunction = cv
        cd.fragmentFunction = cf
        cd.vertexDescriptor = colorDescriptor
        cd.colorAttachments[0].pixelFormat = .bgra8Unorm_srgb
        cd.depthAttachmentPixelFormat = depthPixelFormat
        cd.colorAttachments[0].isBlendingEnabled = true
        cd.colorAttachments[0].rgbBlendOperation = .add
        cd.colorAttachments[0].alphaBlendOperation = .add
        cd.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        cd.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        cd.colorAttachments[0].sourceAlphaBlendFactor = .one
        cd.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do { colorPipeline = try device.makeRenderPipelineState(descriptor: cd) }
        catch { throw RenderSetupError.pipeline("color: \(error.localizedDescription)") }

        let ds = MTLDepthStencilDescriptor()
        ds.depthCompareFunction = .less
        ds.isDepthWriteEnabled = true
        guard let d1 = device.makeDepthStencilState(descriptor: ds) else { throw RenderSetupError.pipeline("depth state") }
        depthState = d1
        ds.isDepthWriteEnabled = false
        guard let d2 = device.makeDepthStencilState(descriptor: ds) else { throw RenderSetupError.pipeline("depth no-write state") }
        depthStateNoWrite = d2
    }

    // MARK: Chunk streaming

    private func requestInitialArea() {
        guard let engine = engine else { return }
        let p = engine.player.position
        let pcx = floorDiv(Int(floor(p.x)), 32), pcz = floorDiv(Int(floor(p.z)), 32)
        let layer = floorDiv(Int(floor(p.y + 2)), 32)
        var coords: [ChunkCoordinate] = []
        for dx in -renderDistance...renderDistance {
            for dz in -renderDistance...renderDistance where dx * dx + dz * dz <= renderDistance * renderDistance + 1 {
                coords.append(ChunkCoordinate(x: pcx + dx, y: layer, z: pcz + dz))
            }
        }
        // Build the chunk under the player first, then the nearest ring, so terrain appears quickly.
        coords.sort { a, b in
            let da = (a.x - pcx) * (a.x - pcx) + (a.z - pcz) * (a.z - pcz)
            let db = (b.x - pcx) * (b.x - pcx) + (b.z - pcz) * (b.z - pcz)
            return da < db
        }
        enqueue(coords)
    }

    func enqueue(_ coords: [ChunkCoordinate]) {
        stateLock.lock()
        for c in coords where !requested.contains(c) && c.y >= 0 && c.y < TerrainGenerator.verticalChunks {
            requested.insert(c)
            pendingCoords.append(c)
        }
        stateLock.unlock()
        pump()
    }

    private func pump() {
        stateLock.lock()
        guard !pendingCoords.isEmpty else { stateLock.unlock(); return }
        let coord = pendingCoords.removeFirst()
        stateLock.unlock()
        buildQueue.async { [weak self] in
            guard let self = self else { return }
            let data = self.world.buildMesh(coord)
            self.stateLock.lock()
            self.pendingMeshData.append((coord, data))
            self.chunksBuilt.insert(coord)
            self.stateLock.unlock()
            self.pump()
        }
    }

    private func uploadPending() {
        // Upload at most two finished chunks per frame so buffer creation never stalls a frame.
        stateLock.lock()
        let take = min(pendingMeshData.count, 2)
        let items = Array(pendingMeshData.prefix(take))
        pendingMeshData.removeFirst(take)
        stateLock.unlock()
        for (coord, data) in items {
            let mesh = meshes[coord] ?? ChunkRenderMesh(coord: coord)
            mesh.opaque = upload(data.opaque)
            mesh.cutout = upload(data.cutout)
            mesh.translucent = upload(data.translucent)
            meshes[coord] = mesh
        }
    }

    private func upload(_ buffer: MeshBuffer) -> (MTLBuffer, MTLBuffer, Int)? {
        guard !buffer.vertices.isEmpty else { return nil }
        guard let vb = device.makeBuffer(bytes: buffer.vertices, length: buffer.vertices.count * MemoryLayout<PackedVertex>.stride, options: .storageModeShared),
              let ib = device.makeBuffer(bytes: buffer.indices, length: buffer.indices.count * MemoryLayout<UInt32>.stride, options: .storageModeShared) else { return nil }
        vb.label = "chunk vertices"
        ib.label = "chunk indices"
        return (vb, ib, buffer.indices.count)
    }

    private func updateStreaming() {
        guard let engine = engine else { return }
        let now = CACurrentMediaTime()
        // Rebuild edited chunks promptly.
        let dirty = world.takeDirtyMeshChunks()
        if !dirty.isEmpty {
            stateLock.lock()
            for c in dirty { requested.remove(c) }
            stateLock.unlock()
            enqueue(dirty.filter { meshes[$0] != nil })
        }
        guard now - lastStreamTime > 0.6 else { return }
        lastStreamTime = now
        let p = engine.player.position
        let pcx = floorDiv(Int(floor(p.x)), 32), pcz = floorDiv(Int(floor(p.z)), 32)
        let layer = floorDiv(Int(floor(p.y + 2)), 32)
        let radius = renderDistance
        var wanted: [ChunkCoordinate] = []
        for dx in -radius...radius {
            for dz in -radius...radius where dx * dx + dz * dz <= radius * radius + 1 {
                wanted.append(ChunkCoordinate(x: pcx + dx, y: layer, z: pcz + dz))
                if dx * dx + dz * dz <= 2 {
                    // Only load the chunk layer above when the player is near this layer's ceiling,
                    // and the layer below when near its floor. Requesting both at all times tripled
                    // the number of terrain chunks that had to be generated on the surface.
                    if p.y > Float((layer + 1) * 32) - 6 {
                        wanted.append(ChunkCoordinate(x: pcx + dx, y: layer + 1, z: pcz + dz))
                    }
                    if p.y < Float(layer * 32) + 3 {
                        wanted.append(ChunkCoordinate(x: pcx + dx, y: layer - 1, z: pcz + dz))
                    }
                }
            }
        }
        enqueue(wanted)
        // Unload chunks that are far from the player.
        var toRemove: [ChunkCoordinate] = []
        for coord in meshes.keys {
            let dx = coord.x - pcx, dz = coord.z - pcz, dy = coord.y - layer
            if abs(dx) > radius + 2 || abs(dz) > radius + 2 || abs(dy) > 3 { toRemove.append(coord) }
        }
        if !toRemove.isEmpty {
            stateLock.lock()
            for c in toRemove {
                meshes.removeValue(forKey: c)
                requested.remove(c)
                chunksBuilt.remove(c)
            }
            stateLock.unlock()
        }
    }

    // MARK: Frame

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = Float(min(0.1, max(0, now - lastFrameTime)))
        lastFrameTime = now
        elapsed += dt
        onFrame?(dt)
        uploadPending()
        updateStreaming()

        let daylight: Float
        let skyTop: SIMD3<Float>
        let skyHorizon: SIMD3<Float>
        var fog: SIMD3<Float>
        var fogDensity: Float = 0.010
        if let engine = engine {
            let thirdPerson = engine.player.cameraMode == .thirdPerson
            if thirdPerson {
                let distance: Float = 6.2
                let height: Float = 2.9
                let forward = SIMD3<Float>(sin(engine.player.yaw), 0, -cos(engine.player.yaw))
                cameraPosition = engine.player.position - forward * distance + SIMD3<Float>(0, height, 0)
                yaw = engine.player.yaw + .pi
                pitch = -0.32
            } else {
                cameraPosition = engine.eyePosition
                yaw = engine.player.yaw
                pitch = engine.player.pitch
            }
            let ds = engine.dayState
            daylight = ds.daylight
            switch ds.phase {
            case .day:
                skyTop = SIMD3(0.20, 0.48, 0.92)
                skyHorizon = SIMD3(0.72, 0.86, 0.96)
            case .dusk:
                skyTop = SIMD3(0.18, 0.16, 0.38)
                skyHorizon = SIMD3(0.95, 0.52, 0.30)
            case .night:
                skyTop = SIMD3(0.01, 0.02, 0.06)
                skyHorizon = SIMD3(0.05, 0.06, 0.14)
            case .dawn:
                skyTop = SIMD3(0.22, 0.28, 0.58)
                skyHorizon = SIMD3(0.95, 0.68, 0.52)
            }
            fog = skyHorizon
            switch engine.weather {
            case .clear: break
            case .rain:
                fog = mix(fog, SIMD3(0.52, 0.58, 0.64), t: 0.65); fogDensity = 0.016
            case .fog:
                fog = mix(fog, SIMD3(0.72, 0.76, 0.78), t: 0.75); fogDensity = 0.030
            case .snow:
                fog = mix(fog, SIMD3(0.82, 0.86, 0.92), t: 0.60); fogDensity = 0.018
            case .lumenStorm:
                fog = mix(fog, SIMD3(0.18, 0.36, 0.42), t: 0.60); fogDensity = 0.014
            }
            view.clearColor = MTLClearColor(red: Double(skyTop.x), green: Double(skyTop.y), blue: Double(skyTop.z), alpha: 1)
        } else {
            daylight = 1
            skyTop = SIMD3(0.20, 0.48, 0.92)
            skyHorizon = SIMD3(0.72, 0.86, 0.96)
            fog = skyHorizon
        }

        guard let drawable = view.currentDrawable,
              let descriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }
        guard let opaquePipeline, let cutoutPipeline, let translucentPipeline, let colorPipeline,
              let depthState, let depthStateNoWrite else { return }

        let size = view.drawableSize
        let aspect = Float(max(1, size.width) / max(1, size.height))
        let lookCenter: SIMD3<Float>
        if let engine = engine, engine.player.cameraMode == .thirdPerson {
            lookCenter = engine.player.position + SIMD3<Float>(0, 1.45, 0)
        } else {
            let direction = MathUtil.yawDirection(yaw: yaw, pitch: pitch)
            lookCenter = cameraPosition + direction
        }
        let viewMatrix = Matrix4.lookAt(eye: cameraPosition, center: lookCenter, up: SIMD3(0, 1, 0))
        let proj = Matrix4.perspective(fovY: fov, aspect: aspect, near: 0.06, far: Float(renderDistance + 3) * 32 + 128)
        let nightAmbient: Float = 0.075
        var uniforms = Uniforms(
            viewProjection: proj * viewMatrix,
            model: matrix_identity_float4x4,
            cameraTime: SIMD4(cameraPosition.x, cameraPosition.y, cameraPosition.z, elapsed),
            fogColor: SIMD4(fog.x, fog.y, fog.z, fogDensity),
            lighting: SIMD4(lerp(0.12, 0.85, daylight), 0.95, lerp(nightAmbient, 0.18, daylight), 0.0),
            atlasInfo: SIMD4(Float(atlas.width), Float(atlas.height), Float(TextureAtlas.columns), Float(TextureAtlas.tileCell))
        )

        // Sky gradient pass: a full-screen quad in NDC, drawn first with no depth write.
        let skyVertexCount = 6
        let skyStride = MemoryLayout<EntityVertex>.stride
        if skyVertexBuffer == nil || skyVertexBuffer!.length < skyVertexCount * skyStride {
            skyVertexBuffer = device.makeBuffer(length: skyVertexCount * skyStride, options: .storageModeShared)
            skyVertexBuffer?.label = "sky gradient"
        }
        if let buffer = skyVertexBuffer {
            let ptr = buffer.contents().bindMemory(to: EntityVertex.self, capacity: skyVertexCount)
            ptr[0] = EntityVertex(position: SIMD3(-1, -1, 0.999), color: SIMD4(skyHorizon.x, skyHorizon.y, skyHorizon.z, 1))
            ptr[1] = EntityVertex(position: SIMD3( 1, -1, 0.999), color: SIMD4(skyHorizon.x, skyHorizon.y, skyHorizon.z, 1))
            ptr[2] = EntityVertex(position: SIMD3( 1,  1, 0.999), color: SIMD4(skyTop.x, skyTop.y, skyTop.z, 1))
            ptr[3] = EntityVertex(position: SIMD3(-1, -1, 0.999), color: SIMD4(skyHorizon.x, skyHorizon.y, skyHorizon.z, 1))
            ptr[4] = EntityVertex(position: SIMD3( 1,  1, 0.999), color: SIMD4(skyTop.x, skyTop.y, skyTop.z, 1))
            ptr[5] = EntityVertex(position: SIMD3(-1,  1, 0.999), color: SIMD4(skyTop.x, skyTop.y, skyTop.z, 1))
            var skyUniforms = uniforms
            skyUniforms.viewProjection = matrix_identity_float4x4
            encoder.setRenderPipelineState(colorPipeline)
            encoder.setDepthStencilState(depthStateNoWrite)
            encoder.setCullMode(.none)
            encoder.setVertexBytes(&skyUniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: skyVertexCount)
        }

        encoder.setDepthStencilState(depthState)
        encoder.setCullMode(.back)
        // Quads are built counter-clockwise in world space, so front faces are counter-clockwise.
        encoder.setFrontFacing(.counterClockwise)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentTexture(atlasTexture, index: 0)
        encoder.setVertexBuffer(nil, offset: 0, index: 0)

        visibleMeshScratch.removeAll(keepingCapacity: true)
        frustumVisibleMeshes(into: &visibleMeshScratch, viewProjection: uniforms.viewProjection)
        let visible = visibleMeshScratch
        var drawCalls = 0

        func drawLayer(_ pipeline: MTLRenderPipelineState?, _ pick: (ChunkRenderMesh) -> (MTLBuffer, MTLBuffer, Int)?, cull: MTLCullMode, depth: MTLDepthStencilState?, cutoff: Float) {
            guard let pipeline, let depth else { return }
            encoder.setRenderPipelineState(pipeline)
            encoder.setDepthStencilState(depth)
            encoder.setCullMode(cull)
            uniforms.lighting.w = cutoff
            for mesh in visible {
                guard let (vb, ib, count) = pick(mesh) else { continue }
                uniforms.model = Matrix4.translation(SIMD3(Float(mesh.coord.x * 32), Float(mesh.coord.y * 32), Float(mesh.coord.z * 32)))
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                encoder.setVertexBuffer(vb, offset: 0, index: 0)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint32, indexBuffer: ib, indexBufferOffset: 0)
                drawCalls += 1
            }
        }

        drawLayer(opaquePipeline, { $0.opaque }, cull: .back, depth: depthState, cutoff: 0.0)
        drawLayer(cutoutPipeline, { $0.cutout }, cull: .none, depth: depthState, cutoff: 0.45)
        sortedTranslucentScratch.removeAll(keepingCapacity: true)
        for mesh in visible {
            if mesh.translucent != nil {
                sortedTranslucentScratch.append((coord: mesh.coord, distance: simd_distance_to_chunk(mesh.coord, cameraPosition)))
            }
        }
        sortedTranslucentScratch.sort { $0.distance > $1.distance }
        func drawTranslucent() {
            encoder.setRenderPipelineState(translucentPipeline)
            encoder.setDepthStencilState(depthStateNoWrite)
            encoder.setCullMode(.none)
            uniforms.lighting.w = 0.02
            for item in sortedTranslucentScratch {
                guard let mesh = meshes[item.coord], let (vb, ib, count) = mesh.translucent else { continue }
                uniforms.lighting.w = 0.02
                uniforms.model = Matrix4.translation(SIMD3(Float(mesh.coord.x * 32), Float(mesh.coord.y * 32), Float(mesh.coord.z * 32)))
                encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                encoder.setVertexBuffer(vb, offset: 0, index: 0)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint32, indexBuffer: ib, indexBufferOffset: 0)
                drawCalls += 1
            }
        }
        drawTranslucent()

        // Coloured geometry: sky crystal, clouds, creatures, villagers, bosses, target highlight.
        if let engine = engine {
            colorVertexScratch.removeAll(keepingCapacity: true)
            buildColorGeometry(into: &colorVertexScratch, engine: engine, daylight: daylight, skyTop: skyTop, skyHorizon: skyHorizon)
            let vertices = colorVertexScratch
            if !vertices.isEmpty {
                let needed = vertices.count * MemoryLayout<EntityVertex>.stride
                if colorVertexBuffer == nil || colorVertexBuffer!.length < needed {
                    colorVertexBuffer = device.makeBuffer(length: max(needed, 4096), options: .storageModeShared)
                    colorVertexBuffer?.label = "color geometry"
                }
                if let buffer = colorVertexBuffer {
                    vertices.withUnsafeBytes { raw in
                        if let base = raw.baseAddress { memcpy(buffer.contents(), base, needed) }
                    }
                    uniforms.model = matrix_identity_float4x4
                    encoder.setRenderPipelineState(colorPipeline)
                    encoder.setDepthStencilState(depthState)
                    encoder.setCullMode(.none)
                    encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
                    encoder.setVertexBuffer(buffer, offset: 0, index: 0)
                    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertices.count)
                    drawCalls += 1
                }
            }
        }

        encoder.endEncoding()
        commandBuffer.present(drawable)
        commandBuffer.commit()

        frameCounter += 1
        if now - fpsTimer >= 0.5 {
            fpsValue = Double(frameCounter) / (now - fpsTimer)
            frameCounter = 0
            fpsTimer = now
            onStats?(fpsValue, visible.count, drawCalls)
        }
    }

    private func frustumVisibleMeshes(into result: inout [ChunkRenderMesh], viewProjection: simd_float4x4) {
        let m = viewProjection
        let row0 = SIMD4(m.columns.0.x, m.columns.1.x, m.columns.2.x, m.columns.3.x)
        let row1 = SIMD4(m.columns.0.y, m.columns.1.y, m.columns.2.y, m.columns.3.y)
        let row2 = SIMD4(m.columns.0.z, m.columns.1.z, m.columns.2.z, m.columns.3.z)
        let row3 = SIMD4(m.columns.0.w, m.columns.1.w, m.columns.2.w, m.columns.3.w)
        let planes = [row3 + row0, row3 - row0, row3 + row1, row3 - row1, row3 + row2, row3 - row2]
        for mesh in meshes.values where !mesh.isEmpty {
            let center = SIMD3(Float(mesh.coord.x * 32 + 16), Float(mesh.coord.y * 32 + 16), Float(mesh.coord.z * 32 + 16))
            var inside = true
            for p in planes {
                let d = p.x * center.x + p.y * center.y + p.z * center.z + p.w
                if d < -30 { inside = false; break }
            }
            if inside { result.append(mesh) }
        }
    }

    // MARK: Coloured box geometry

    private func addBox(_ v: inout [EntityVertex], center: SIMD3<Float>, size: SIMD3<Float>, color: SIMD4<Float>, yaw: Float = 0, lit: Bool = true) {
        let h = size * 0.5
        let c = cos(yaw), s = sin(yaw)
        func point(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> {
            let rx = x * c - z * s
            let rz = x * s + z * c
            return center + SIMD3(rx, y, rz)
        }
        let faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, Float)] = [
            (SIMD3(1, 0, 0), SIMD3(1, 0, 1), SIMD3(1, 0, 0), SIMD3(1, 1, 0), 0.80),
            (SIMD3(-1, 0, 0), SIMD3(-1, 0, 0), SIMD3(-1, 0, 1), SIMD3(-1, 1, 0), 0.68),
            (SIMD3(0, 1, 0), SIMD3(-1, 1, 1), SIMD3(1, 1, 1), SIMD3(1, 1, -1), 1.0),
            (SIMD3(0, -1, 0), SIMD3(-1, -1, -1), SIMD3(1, -1, -1), SIMD3(1, -1, 1), 0.5),
            (SIMD3(0, 0, 1), SIMD3(-1, 0, 1), SIMD3(1, 0, 1), SIMD3(1, 1, 1), 0.76),
            (SIMD3(0, 0, -1), SIMD3(1, 0, -1), SIMD3(-1, 0, -1), SIMD3(-1, 1, -1), 0.6)
        ]
        for (_, a, b, d, shade) in faces {
            let p0 = point(a.x * h.x, a.y * h.y, a.z * h.z)
            let p1 = point(b.x * h.x, b.y * h.y, b.z * h.z)
            let p2 = point(d.x * h.x, d.y * h.y, d.z * h.z)
            let p3 = point((a + d - b).x * h.x, (a + d - b).y * h.y, (a + d - b).z * h.z)
            let k: Float = lit ? shade : 1
            let col = SIMD4(color.x * k, color.y * k, color.z * k, color.w)
            v.append(EntityVertex(position: p0, color: col))
            v.append(EntityVertex(position: p1, color: col))
            v.append(EntityVertex(position: p2, color: col))
            v.append(EntityVertex(position: p0, color: col))
            v.append(EntityVertex(position: p2, color: col))
            v.append(EntityVertex(position: p3, color: col))
        }
    }

    private func buildColorGeometry(into v: inout [EntityVertex], engine: GameEngine, daylight: Float, skyTop: SIMD3<Float>, skyHorizon: SIMD3<Float>) {
        v.reserveCapacity(6000)
        let nightShade = lerp(0.42, 1.0, daylight)
        // Sun / moon crystal.
        let crystalDir = simd_normalize(SIMD3<Float>(0.35, 0.62, -0.55))
        let crystalPos = cameraPosition + crystalDir * 150
        let crystalColor: SIMD4<Float> = daylight > 0.3 ? SIMD4(1.0, 0.86, 0.52, 1) : SIMD4(0.72, 0.82, 1.0, 1)
        addBox(&v, center: crystalPos, size: SIMD3(9, 9, 3), color: crystalColor, yaw: elapsed * 0.15, lit: false)
        addBox(&v, center: crystalPos, size: SIMD3(3, 3, 9), color: crystalColor, yaw: elapsed * 0.15, lit: false)
        // Clouds, wrapped around the player.
        let baseX = (cameraPosition.x / 96).rounded() * 96
        let baseZ = (cameraPosition.z / 96).rounded() * 96
        let cloudAlpha = lerp(0.28, 0.72, daylight)
        for i in 0..<9 {
            let fx = Float((i * 37) % 23) - 11, fz = Float((i * 53) % 29) - 14
            let cx = baseX + fx * 9 + elapsed * 0.6
            let cz = baseZ + fz * 9
            let cy = 118 + Float((i * 7) % 5) * 5
            let tint: SIMD4<Float> = SIMD4(skyTop.x * 0.5 + 0.5 * nightShade, skyTop.y * 0.5 + 0.55 * nightShade, skyTop.z * 0.5 + 0.58 * nightShade, cloudAlpha)
            addBox(&v, center: SIMD3(cx, cy, cz), size: SIMD3(24 + Float(i % 3) * 8, 2.6, 12), color: tint, lit: false)
            addBox(&v, center: SIMD3(cx + 7, cy + 2, cz), size: SIMD3(13, 2.2, 9), color: tint, lit: false)
        }
        // Creatures and villagers.
        for e in engine.entities {
            if e.kind == .soulLantern {
                let pulse = 0.7 + 0.3 * sin(elapsed * 4)
                addBox(&v, center: e.position + SIMD3(0, 0.35, 0), size: SIMD3(0.42, 0.5, 0.42), color: SIMD4(1.0 * pulse, 0.82 * pulse, 0.35, 1), yaw: e.yaw, lit: false)
                addBox(&v, center: e.position + SIMD3(0, 0.70, 0), size: SIMD3(0.2, 0.18, 0.2), color: SIMD4(0.25, 0.2, 0.1, 1))
                continue
            }
            appendCreature(&v, entity: e, shade: nightShade)
        }
        if engine.player.cameraMode == .thirdPerson {
            appendPlayer(&v, engine: engine, shade: nightShade, elapsed: elapsed)
        }
        // Block target highlight and mining progress.
        if let target = engine.miningTarget ?? engine.blockTarget()?.block {
            let c = SIMD3(Float(target.x) + 0.5, Float(target.y) + 0.5, Float(target.z) + 0.5)
            let alpha: Float = engine.miningProgress > 0 ? 0.22 + 0.34 * engine.miningProgress : 0.18
            let col: SIMD4<Float> = engine.miningProgress > 0 ? SIMD4(1.0, 0.72, 0.25, alpha) : SIMD4(1, 1, 1, alpha)
            addBox(&v, center: c, size: SIMD3(1.008, 1.008, 1.008), color: col, lit: false)
        }
        
    }

    private func appendCreature(_ v: inout [EntityVertex], entity e: GameEntity, shade: Float) {
        let kind = e.kind
        let s = max(0.7, kind.halfWidth * 1.35)
        let h = kind.height
        let speed = simd_length(e.velocity)
        let walkAmount = min(1.0, speed * 0.75)
        let phase = elapsed * 9.0 + Float(e.variant) * 1.7
        let leftSwing = sin(phase) * walkAmount
        let rightSwing = sin(phase + .pi) * walkAmount
        let idle = walkAmount < 0.08
        let idlePhase = elapsed * 0.6 + Float(e.variant) * 2.3
        let lookYaw = idle ? sin(idlePhase) * 0.45 : 0
        let graze = idle ? (sin(idlePhase * 0.7) * 0.5 + 0.5) * 0.35 : 0
        let flash = e.hurtFlash > 0 ? min(1, e.hurtFlash * 4) : 0
        let scared = flash
        let hop = scared > 0 ? 0.12 * scared : (walkAmount > 0 ? 0.04 * abs(leftSwing) : 0)
        let pos = e.position + SIMD3<Float>(0, 0.04 * abs(leftSwing) + hop, 0)
        let yaw = e.yaw
        func col(_ r: Float, _ g: Float, _ b: Float) -> SIMD4<Float> {
            let base = SIMD3(r * shade, g * shade, b * shade)
            let mixed = base + (SIMD3(1, 1, 1) - base) * flash
            return SIMD4(mixed.x, mixed.y, mixed.z, 1)
        }
        func part(_ ox: Float, _ oy: Float, _ oz: Float, _ sx: Float, _ sy: Float, _ sz: Float, _ c: SIMD4<Float>, yawOffset: Float = 0, legSwing: Float = 0) {
            let y = yaw + yawOffset
            let localZ = oz + legSwing * 0.14
            let localY = oy + (legSwing != 0 ? abs(legSwing) * 0.07 : 0)
            let rx = ox * cos(y) - localZ * sin(y)
            let rz = ox * sin(y) + localZ * cos(y)
            addBox(&v, center: pos + SIMD3(rx, localY, rz), size: SIMD3(sx, sy, sz), color: c, yaw: y)
        }
        func glow(_ ox: Float, _ oy: Float, _ oz: Float, _ sz: Float, _ c: SIMD4<Float>) {
            part(ox, oy, oz, sz, sz, sz, c)
        }
        let eye: SIMD4<Float> = kind.isHostile ? SIMD4(1.0, 0.35, 0.85, 1) : SIMD4(0.08, 0.07, 0.07, 1)
        switch kind {
        case .puffram:
            let wool = col(0.94, 0.88, 0.76)
            part(0, 0.62, 0, 0.95, 0.62, 1.15, wool)
            part(0, 0.98, -0.05, 0.8, 0.26, 0.85, col(1.0, 0.96, 0.86), yawOffset: lookYaw)
            part(0, 0.72 + graze * 0.05, -0.58 - graze * 0.12, 0.5, 0.45, 0.42, col(0.55, 0.42, 0.32), yawOffset: lookYaw * 0.6)
            part(-0.22, 0.9 + graze * 0.05, -0.62 - graze * 0.12, 0.1, 0.12, 0.1, eye); part(0.22, 0.9 + graze * 0.05, -0.62 - graze * 0.12, 0.1, 0.12, 0.1, eye)
            // Legs: left pair and right pair swing opposite.
            for (lx, swing) in [(Float(-0.3), leftSwing), (Float(0.3), rightSwing)] {
                for lz in [Float(-0.35), Float(0.35)] {
                    part(lx, 0.18, lz, 0.2, 0.36, 0.2, col(0.4, 0.29, 0.2), legSwing: swing)
                }
            }
            // Tail wag.
            part(0, 0.72, 0.55, 0.12, 0.12, 0.22, col(0.55, 0.42, 0.32), yawOffset: sin(elapsed * 4 + Float(e.variant)) * 0.35)
        case .mosshog:
            part(0, 0.44, 0, 0.85, 0.62, 1.05, col(0.26, 0.32, 0.2))
            part(0, 0.76, 0.05, 0.7, 0.18, 0.8, col(0.36, 0.56, 0.3))
            part(0, 0.48 + graze * 0.06, -0.55 - graze * 0.14, 0.55, 0.4, 0.42, col(0.42, 0.34, 0.26), yawOffset: lookYaw * 0.7)
            part(0, 0.42 + graze * 0.06, -0.76 - graze * 0.14, 0.28, 0.2, 0.12, col(0.75, 0.6, 0.55), yawOffset: lookYaw * 0.7)
            glow(-0.24, 0.62 + graze * 0.06, -0.58 - graze * 0.14, 0.09, col(0.9, 0.7, 0.3)); glow(0.24, 0.62 + graze * 0.06, -0.58 - graze * 0.14, 0.09, col(0.9, 0.7, 0.3))
            for (lx, swing) in [(Float(-0.27), leftSwing), (Float(0.27), rightSwing)] {
                for lz in [Float(-0.3), Float(0.3)] {
                    part(lx, 0.15, lz, 0.2, 0.3, 0.2, col(0.2, 0.15, 0.1), legSwing: swing)
                }
            }
            // Tail (small nub) wag.
            part(0, 0.5, 0.5, 0.18, 0.18, 0.22, col(0.26, 0.32, 0.2), yawOffset: sin(elapsed * 5 + Float(e.variant)) * 0.4)
        case .lanternfly:
            let pulse = 0.8 + 0.2 * sin(elapsed * 6 + Float(e.variant))
            part(0, 0.22, 0, 0.16, 0.16, 0.36, col(0.2, 0.22, 0.28))
            part(0, 0.24, -0.22, 0.2, 0.2, 0.2, SIMD4(1.0 * pulse, 0.85 * pulse, 0.35, 1))
            part(-0.28, 0.34, 0.02, 0.42, 0.05, 0.28, SIMD4(0.75, 0.85, 0.95, 0.65))
            part(0.28, 0.34, 0.02, 0.42, 0.05, 0.28, SIMD4(0.75, 0.85, 0.95, 0.65))
        case .glimmerfish:
            part(0, 0.15, 0, 0.28, 0.32, 0.62, col(0.3, 0.65, 0.85))
            part(0, 0.15, 0.42, 0.12, 0.34, 0.24, col(0.4, 0.8, 0.95))
            glow(-0.1, 0.2, -0.26, 0.07, SIMD4(0.8, 1, 1, 1))
        case .duneSkipper:
            part(0, 1.0, 0, 0.65, 0.6, 1.1, col(0.78, 0.62, 0.4))
            part(0, 1.1, 0.35, 0.35, 0.35, 0.35, col(0.82, 0.66, 0.44)) // hump
            part(0, 1.55 + graze * 0.04, -0.62 - graze * 0.1, 0.36, 0.65, 0.36, col(0.85, 0.7, 0.48), yawOffset: lookYaw * 0.6)
            part(0, 1.9 + graze * 0.04, -0.82 - graze * 0.1, 0.34, 0.28, 0.48, col(0.9, 0.76, 0.54), yawOffset: lookYaw * 0.8)
            part(-0.18, 2.05 + graze * 0.04, -0.72 - graze * 0.1, 0.08, 0.18, 0.08, col(0.82, 0.65, 0.42)) // ears
            part(0.18, 2.05 + graze * 0.04, -0.72 - graze * 0.1, 0.08, 0.18, 0.08, col(0.82, 0.65, 0.42))
            glow(-0.15, 1.98 + graze * 0.04, -1.02 - graze * 0.1, 0.08, eye); glow(0.15, 1.98 + graze * 0.04, -1.02 - graze * 0.1, 0.08, eye)
            for (lx, swing) in [(Float(-0.26), leftSwing), (Float(0.26), rightSwing)] {
                for lz in [Float(-0.4), Float(0.4)] {
                    part(lx, 0.38, lz, 0.14, 0.76, 0.14, col(0.6, 0.45, 0.28), legSwing: swing)
                }
            }
            // Tail.
            part(0, 0.9, 0.58, 0.1, 0.4, 0.1, col(0.7, 0.54, 0.34), yawOffset: sin(elapsed * 3 + Float(e.variant)) * 0.35)
        case .hollowling:
            part(0, 0.55, 0, 0.72, 0.95, 0.6, col(0.16, 0.1, 0.24))
            part(0, 1.08, -0.04, 0.5, 0.46, 0.46, col(0.22, 0.14, 0.3))
            part(0, 1.34, -0.02, 0.58, 0.12, 0.54, col(0.12, 0.07, 0.18))
            glow(-0.13, 1.12, -0.28, 0.11, SIMD4(1.0, 0.3, 0.85, 1)); glow(0.13, 1.12, -0.28, 0.11, SIMD4(1.0, 0.3, 0.85, 1))
            part(-0.22, 0.14, 0, 0.2, 0.3, 0.24, col(0.1, 0.06, 0.14), legSwing: leftSwing)
            part(0.22, 0.14, 0, 0.2, 0.3, 0.24, col(0.1, 0.06, 0.14), legSwing: rightSwing)
        case .mirejaw:
            part(0, 0.62, 0, 1.15, 0.85, 1.35, col(0.14, 0.36, 0.34))
            part(0, 0.96, -0.42, 0.95, 0.5, 0.7, col(0.18, 0.45, 0.4))
            part(0, 0.42, -0.74, 0.85, 0.22, 0.42, col(0.5, 0.65, 0.45))
            for i in -2...2 { part(Float(i) * 0.22, 1.3, 0.15, 0.12, 0.36, 0.14, col(0.35, 0.55, 0.45)) }
            glow(-0.28, 0.9, -0.76, 0.12, SIMD4(1, 0.65, 0.25, 1)); glow(0.28, 0.9, -0.76, 0.12, SIMD4(1, 0.65, 0.25, 1))
            for (i, (lx, lz)) in [(Float(-0.4), Float(-0.4)), (Float(0.4), Float(-0.4)), (Float(-0.4), Float(0.42)), (Float(0.4), Float(0.42))].enumerated() {
                let swing = (i % 2 == 0) ? leftSwing : rightSwing
                part(lx, 0.2, lz, 0.24, 0.4, 0.24, col(0.1, 0.25, 0.24), legSwing: swing)
            }
        case .shardback:
            part(0, 0.7, 0, 1.25, 0.9, 1.5, col(0.32, 0.33, 0.38))
            part(0, 0.58, -0.82, 0.65, 0.6, 0.45, col(0.25, 0.26, 0.3))
            glow(-0.22, 0.74, -1.0, 0.1, SIMD4(0.5, 0.95, 1, 1)); glow(0.22, 0.74, -1.0, 0.1, SIMD4(0.5, 0.95, 1, 1))
            for i in 0..<4 { part(Float(i) * 0.3 - 0.45, 1.28 + Float(i % 2) * 0.15, 0.15, 0.18, 0.55, 0.18, SIMD4(0.45, 0.85, 0.95, 1)) }
            for (i, (lx, lz)) in [(Float(-0.45), Float(-0.45)), (Float(0.45), Float(-0.45)), (Float(-0.45), Float(0.45)), (Float(0.45), Float(0.45))].enumerated() {
                let swing = (i % 2 == 0) ? leftSwing : rightSwing
                part(lx, 0.22, lz, 0.26, 0.44, 0.26, col(0.22, 0.23, 0.26), legSwing: swing)
            }
        case .gloomMoth:
            let flap = 0.35 + 0.25 * sin(elapsed * 18 + Float(e.variant))
            part(0, 0.18, 0, 0.22, 0.22, 0.45, col(0.22, 0.18, 0.26))
            part(-0.34, 0.22, 0.02, 0.6, 0.05, 0.5, SIMD4(0.35, 0.3, 0.42, 0.85))
            part(0.34, 0.22, 0.02, 0.6, 0.05, 0.5, SIMD4(0.35, 0.3, 0.42, 0.85))
            glow(-0.08, 0.22, -0.22, 0.06, SIMD4(0.95, 0.45, 0.9, 1)); glow(0.08, 0.22, -0.22, 0.06, SIMD4(0.95, 0.45, 0.9, 1))
            _ = flap
        case .glassStalker:
            part(0, 1.15, 0, 0.5, 1.1, 0.5, SIMD4(0.55, 0.9, 0.95, 0.82))
            part(0, 1.95, -0.04, 0.42, 0.36, 0.42, SIMD4(0.7, 0.97, 1.0, 0.9))
            glow(-0.11, 2.0, -0.24, 0.1, SIMD4(0.15, 0.3, 0.4, 1)); glow(0.11, 2.0, -0.24, 0.1, SIMD4(0.15, 0.3, 0.4, 1))
            for (i, (lx, lz)) in [(Float(-0.28), Float(-0.24)), (Float(0.28), Float(-0.24)), (Float(-0.28), Float(0.24)), (Float(0.28), Float(0.24))].enumerated() {
                let swing = (i % 2 == 0) ? leftSwing : rightSwing
                part(lx, 0.32, lz, 0.1, 0.68, 0.1, SIMD4(0.45, 0.8, 0.88, 0.85), legSwing: swing)
            }
        case .rimewight:
            part(0, 1.05, 0, 0.85, 1.5, 0.6, col(0.55, 0.7, 0.82))
            part(0, 2.0, -0.04, 0.55, 0.55, 0.55, col(0.72, 0.86, 0.95))
            part(0, 2.38, 0.02, 0.8, 0.12, 0.25, SIMD4(0.75, 0.95, 1, 1))
            glow(0, 1.3, -0.32, 0.24, SIMD4(0.55, 0.95, 1, 1))
            glow(-0.15, 2.08, -0.3, 0.1, SIMD4(0.2, 0.5, 0.9, 1)); glow(0.15, 2.08, -0.3, 0.1, SIMD4(0.2, 0.5, 0.9, 1))
            part(0, 0.2, 0, 0.6, 0.42, 0.5, col(0.4, 0.55, 0.7))
        case .cinderOx:
            part(0, 1.3, 0, 1.7, 1.35, 2.2, col(0.18, 0.15, 0.15))
            part(0, 1.4, -1.35, 1.0, 0.95, 0.75, col(0.22, 0.18, 0.17))
            part(-0.38, 1.85, -1.5, 0.16, 0.6, 0.16, col(0.1, 0.08, 0.08)); part(0.38, 1.85, -1.5, 0.16, 0.6, 0.16, col(0.1, 0.08, 0.08))
            glow(-0.28, 1.52, -1.74, 0.14, SIMD4(1.0, 0.5, 0.15, 1)); glow(0.28, 1.52, -1.74, 0.14, SIMD4(1.0, 0.5, 0.15, 1))
            part(-0.3, 1.98, 0.1, 0.35, 0.05, 1.2, SIMD4(1.0, 0.45, 0.12, 1)); part(0.35, 1.98, 0.2, 0.28, 0.05, 0.9, SIMD4(1.0, 0.55, 0.15, 1))
            for (lx, swing) in [(Float(-0.62), leftSwing), (Float(0.62), rightSwing)] {
                for lz in [Float(-0.72), Float(0.72)] {
                    part(lx, 0.36, lz, 0.32, 0.72, 0.32, col(0.12, 0.1, 0.1), legSwing: swing)
                }
            }
        case .trader, .smith, .farmer, .mapmaker:
            let tunic: SIMD4<Float>
            switch kind {
            case .trader: tunic = col(0.68, 0.32, 0.2)
            case .smith: tunic = col(0.3, 0.32, 0.38)
            case .farmer: tunic = col(0.35, 0.5, 0.25)
            default: tunic = col(0.28, 0.38, 0.58)
            }
            part(0, 0.62, 0, 0.55, 0.9, 0.4, tunic)
            glow(-0.11, 1.42, -0.22, 0.07, eye); glow(0.11, 1.42, -0.22, 0.07, eye)
            part(-0.17, 0.16, 0, 0.22, 0.32, 0.3, col(0.22, 0.16, 0.12), legSwing: leftSwing)
            part(0.17, 0.16, 0, 0.22, 0.32, 0.3, col(0.22, 0.16, 0.12), legSwing: rightSwing)
            part(-0.36, 0.7, 0.02, 0.16, 0.75, 0.2, tunic, yawOffset: leftSwing * 0.05)
            part(0.36, 0.7, 0.02, 0.16, 0.75, 0.2, tunic, yawOffset: rightSwing * 0.05)
            // Head look-around when idle.
            part(0, 1.38, 0, 0.42, 0.42, 0.42, col(0.82, 0.64, 0.48), yawOffset: lookYaw)
            part(0, 1.66, 0, 0.9, 0.1, 0.9, col(0.82, 0.68, 0.32), yawOffset: lookYaw * 0.5)
            part(0, 1.78, 0, 0.45, 0.24, 0.45, col(0.86, 0.72, 0.36), yawOffset: lookYaw * 0.5)
            if kind == .trader { part(0, 0.8, 0.3, 0.6, 0.55, 0.25, col(0.55, 0.4, 0.22)) }
            if kind == .smith { part(0.46, 0.95, -0.1, 0.24, 0.24, 0.24, col(0.5, 0.52, 0.56)) }
            if kind == .mapmaker { part(0, 0.76, -0.24, 0.34, 0.28, 0.05, col(0.9, 0.85, 0.7)) }
        case .fenMother, .glassColossus, .frostChoir, .hollowKing, .theUnlit:
            appendBoss(&v, entity: e, shade: shade)
        case .soulLantern:
            break
        }
        _ = s; _ = h
    }

    private func appendPlayer(_ v: inout [EntityVertex], engine: GameEngine, shade: Float, elapsed: Float) {
        let p = engine.player.position
        let yaw = engine.player.yaw
        let speed = simd_length(engine.player.velocity)
        let walking = speed > 0.12 && engine.player.onGround
        let jump = !engine.player.onGround
        let step = walking ? sin(elapsed * 11.0) : 0
        let bodyBob: Float = walking ? 0.05 * abs(sin(elapsed * 11.0)) : 0
        let jumpLift: Float = jump ? min(0.22, max(0, engine.player.velocity.y * 0.07)) : 0
        // Crouch while airborne falling: tuck legs up.
        let falling = jump && engine.player.velocity.y < -0.5
        func col(_ r: Float, _ g: Float, _ b: Float) -> SIMD4<Float> { SIMD4(r * shade, g * shade, b * shade, 1) }
        func part(_ ox: Float, _ oy: Float, _ oz: Float, _ sx: Float, _ sy: Float, _ sz: Float, _ c: SIMD4<Float>) {
            let rx = ox * cos(yaw) - oz * sin(yaw)
            let rz = ox * sin(yaw) + oz * cos(yaw)
            addBox(&v, center: p + SIMD3(rx, oy + bodyBob + jumpLift, rz), size: SIMD3(sx, sy, sz), color: c, yaw: yaw)
        }
        let look = engine.player.avatar
        let skinRGB = look.skin
        let shirtRGB = look.shirt
        let pantsRGB = look.trouser
        let hairRGB = look.hair
        let skin = col(skinRGB.x, skinRGB.y, skinRGB.z)
        let shirt = col(shirtRGB.x, shirtRGB.y, shirtRGB.z)
        let pants = col(pantsRGB.x, pantsRGB.y, pantsRGB.z)
        let hair = col(hairRGB.x, hairRGB.y, hairRGB.z)
        let boot = col(0.18, 0.14, 0.12)
        // Body and head tilt slightly forward while jumping for a natural pose.
        let lean: Float = jump ? 0.12 : 0
        part(0, 1.05, 0, 0.55, 0.72, 0.32, shirt)
        part(lean * 0.3, 1.62, 0, 0.42, 0.42, 0.42, skin)
        // Arms: swing with walk, lift while jumping.
        let armSwing: Float = jump ? 0.55 : (walking ? step * 0.35 : 0)
        part(-0.38, 1.05, 0.02, 0.16, 0.62, 0.2, shirt)
        part(0.38, 1.05, 0.02, 0.16, 0.62, 0.2, shirt)
        part(-0.38, 1.05 + armSwing, 0.05 + lean * 0.1, 0.14, 0.18, 0.14, skin)
        part(0.38, 1.05 - armSwing, 0.05 + lean * 0.1, 0.14, 0.18, 0.14, skin)
        // Legs: swing opposite; tuck up on jump.
        if jump {
            if falling {
                // Reach legs down to land.
                part(-0.16, 0.4, 0.12, 0.2, 0.42, 0.24, pants)
                part(0.16, 0.4, 0.12, 0.2, 0.42, 0.24, pants)
                part(-0.16, 0.12, 0.18, 0.22, 0.16, 0.28, boot)
                part(0.16, 0.12, 0.18, 0.22, 0.16, 0.28, boot)
            } else {
                // Tucked pose: thighs up, shins back, feet tucked.
                part(-0.16, 0.72, -0.05, 0.2, 0.34, 0.24, pants)
                part(0.16, 0.72, -0.05, 0.2, 0.34, 0.24, pants)
                part(-0.16, 0.42, -0.22, 0.22, 0.16, 0.28, boot)
                part(0.16, 0.42, -0.22, 0.22, 0.16, 0.28, boot)
            }
        } else {
            let legSwing: Float = walking ? step * 0.32 : 0
            part(-0.16, 0.32, 0.02 + legSwing * 0.06, 0.2, 0.62, 0.24, pants)
            part(0.16, 0.32, 0.02 - legSwing * 0.06, 0.2, 0.62, 0.24, pants)
            part(-0.16, 0.05 + (walking ? abs(step) * 0.05 : 0), 0.04, 0.22, 0.16, 0.28, boot)
            part(0.16, 0.05 + (walking ? abs(step) * 0.05 : 0), 0.04, 0.22, 0.16, 0.28, boot)
        }
        // Hair: 0 bald, 1 short, 2 long, 3 bun, 4 mohawk, 5 fringe.
        let hairStyle = look.hairStyle
        if hairStyle != 0 {
            if hairStyle != 4 {
                part(0, 1.80, 0, 0.46, 0.12, 0.46, hair)
                part(0, 1.70, 0.19, 0.46, 0.22, 0.10, hair)
                part(-0.22, 1.68, 0.03, 0.05, 0.20, 0.42, hair)
                part(0.22, 1.68, 0.03, 0.05, 0.20, 0.42, hair)
            }
            switch hairStyle {
            case 2: part(0, 1.44, 0.22, 0.44, 0.46, 0.08, hair)
            case 3: part(0, 1.94, 0.06, 0.20, 0.20, 0.20, hair)
            case 4:
                part(0, 1.87, 0.01, 0.12, 0.12, 0.46, hair)
                part(0, 1.70, 0.19, 0.46, 0.12, 0.06, hair)
            case 5: part(0, 1.77, -0.20, 0.42, 0.08, 0.06, hair)
            default: break
            }
        }
        // Face on the front of the head (local forward is -Z).
        let eye = col(0.10, 0.09, 0.08)
        let mouth = col(0.42, 0.20, 0.18)
        let tooth = col(0.94, 0.92, 0.86)
        let faceZ: Float = -0.213
        part(-0.09, 1.66, faceZ, 0.07, 0.07, 0.02, eye)
        if look.face == 3 {
            part(0.09, 1.66, faceZ, 0.08, 0.03, 0.02, eye)
        } else {
            part(0.09, 1.66, faceZ, 0.07, 0.07, 0.02, eye)
        }
        switch look.face {
        case 2:
            part(0, 1.52, faceZ, 0.16, 0.07, 0.02, mouth)
            part(0, 1.545, faceZ - 0.002, 0.12, 0.02, 0.02, tooth)
        case 1, 3:
            part(0, 1.53, faceZ, 0.12, 0.03, 0.02, mouth)
            part(-0.075, 1.545, faceZ, 0.035, 0.03, 0.02, mouth)
            part(0.075, 1.545, faceZ, 0.035, 0.03, 0.02, mouth)
        default:
            part(0, 1.53, faceZ, 0.12, 0.03, 0.02, mouth)
        }
        _ = falling
    }

    private func appendBoss(_ v: inout [EntityVertex], entity e: GameEntity, shade: Float) {
        let pos = e.position
        let yaw = e.yaw
        let flash = e.hurtFlash > 0 ? min(1, e.hurtFlash * 4) : 0
        func col(_ r: Float, _ g: Float, _ b: Float) -> SIMD4<Float> {
            let base = SIMD3(r * shade, g * shade, b * shade)
            let mixed = base + (SIMD3(1, 1, 1) - base) * flash
            return SIMD4(mixed.x, mixed.y, mixed.z, 1)
        }
        func part(_ ox: Float, _ oy: Float, _ oz: Float, _ sx: Float, _ sy: Float, _ sz: Float, _ c: SIMD4<Float>) {
            let rx = ox * cos(yaw) - oz * sin(yaw)
            let rz = ox * sin(yaw) + oz * cos(yaw)
            addBox(&v, center: pos + SIMD3(rx, oy, rz), size: SIMD3(sx, sy, sz), color: c, yaw: yaw)
        }
        let bob = 0.15 + 0.08 * sin(elapsed * 2.5)
        let phase = Float(e.bossPhase)
        let glowColor: SIMD4<Float>
        let bodyColor: SIMD4<Float>
        switch e.kind {
        case .fenMother: bodyColor = col(0.16, 0.38, 0.28); glowColor = SIMD4(0.55, 1.0, 0.45, 1)
        case .glassColossus: bodyColor = SIMD4(0.45, 0.86, 0.95, 0.88); glowColor = SIMD4(0.75, 0.98, 1.0, 1)
        case .frostChoir: bodyColor = col(0.65, 0.8, 0.92); glowColor = SIMD4(0.55, 0.85, 1.0, 1)
        case .hollowKing: bodyColor = col(0.16, 0.1, 0.26); glowColor = SIMD4(1.0, 0.35, 0.85, 1)
        default: bodyColor = col(0.1, 0.07, 0.1); glowColor = SIMD4(1.0, 0.45, 0.15, 1)
        }
        let h = e.kind.height
        part(0, bob + h * 0.42, 0, 1.9, h * 0.62, 1.3, bodyColor)
        part(0, bob + h * 0.82, -0.08, 1.05, h * 0.28, 0.95, bodyColor)
        part(-0.24, bob + h * 0.84, -0.58, 0.16, 0.16, 0.1, glowColor)
        part(0.24, bob + h * 0.84, -0.58, 0.16, 0.16, 0.1, glowColor)
        part(0, bob + 1.0 + 0.1 * phase, -0.28, 0.85, 0.85, 0.2, SIMD4(glowColor.x, glowColor.y, glowColor.z, 0.85))
        if e.kind == .hollowKing || e.kind == .theUnlit {
            for i in -2...2 { part(Float(i) * 0.28, bob + h * 0.98, 0, 0.18, 0.42 + (i % 2 == 0 ? 0.16 : 0), 0.18, col(0.95, 0.78, 0.3)) }
        }
        if e.kind == .glassColossus {
            for i in 0..<5 { part(Float(i) * 0.4 - 0.8, bob + h * 0.95, 0.15, 0.2, 0.85 + Float(i % 2) * 0.35, 0.2, SIMD4(0.6, 0.95, 1, 0.85)) }
        }
        // Arms or wing shadows.
        let swing = 0.18 * sin(elapsed * 2.0)
        part(-1.15, bob + h * 0.45 + swing, -0.2, 0.32, h * 0.5, 0.4, bodyColor)
        part(1.15, bob + h * 0.45 - swing, -0.2, 0.32, h * 0.5, 0.4, bodyColor)
        if e.kind == .frostChoir {
            for i in 0..<3 { part(Float(i - 1) * 0.65, bob + h * 0.72, 0.35, 0.28, 0.8, 0.28, col(0.8, 0.92, 1.0)) }
        }
        _ = phase
    }
}
