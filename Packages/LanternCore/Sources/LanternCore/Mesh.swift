import Foundation
import simd

public enum BlockFace: Int, CaseIterable, Sendable {
    case posX = 0, negX = 1, posY = 2, negY = 3, posZ = 4, negZ = 5

    /// Face key used by block texture definitions.
    public var textureFace: BlockFace {
        switch self {
        case .posY: return .posY
        case .negY: return .negY
        case .posZ: return .posZ          // back / side
        case .negZ: return .negZ          // front
        default: return self
        }
    }

    public var normal: SIMD3<Float> {
        switch self {
        case .posX: return SIMD3(1, 0, 0)
        case .negX: return SIMD3(-1, 0, 0)
        case .posY: return SIMD3(0, 1, 0)
        case .negY: return SIMD3(0, -1, 0)
        case .posZ: return SIMD3(0, 0, 1)
        case .negZ: return SIMD3(0, 0, -1)
        }
    }

    public var normalInt: SIMD3<Int> {
        let n = normal
        return SIMD3(Int(n.x), Int(n.y), Int(n.z))
    }
}

/// 20-byte packed vertex: position, face, corner, texture, lights, AO, animation and quad size.
public struct PackedVertex: Equatable, Sendable {
    public var x: Float
    public var y: Float
    public var z: Float
    public var data: UInt32
    public var size: UInt32

    public init(x: Float, y: Float, z: Float, data: UInt32, size: UInt32) {
        self.x = x; self.y = y; self.z = z; self.data = data; self.size = size
    }

    public static func pack(face: Int, corner: Int, tile: Int, blockLight: Int, skyLight: Int, ao: Int, anim: Int) -> UInt32 {
        let f = UInt32(face & 7)
        let c = UInt32(corner & 3)
        let t = UInt32(tile & 511)
        let bl = UInt32(blockLight & 15)
        let sl = UInt32(skyLight & 15)
        let a = UInt32(ao & 3)
        let an = UInt32(anim & 3)
        return f | (c << 3) | (t << 5) | (bl << 14) | (sl << 18) | (a << 22) | (an << 24)
    }

    public var face: Int { Int(data & 7) }
    public var corner: Int { Int((data >> 3) & 3) }
    public var tileIndex: Int { Int((data >> 5) & 511) }
    public var blockLight: Int { Int((data >> 14) & 15) }
    public var skyLight: Int { Int((data >> 18) & 15) }
    public var ao: Int { Int((data >> 22) & 3) }
    public var animation: Int { Int((data >> 24) & 3) }
    public var sizeU: Int { Int(size & 0xFFFF) }
    public var sizeV: Int { Int((size >> 16) & 0xFFFF) }
}

public struct MeshBuffer: Sendable {
    public var vertices: [PackedVertex] = []
    public var indices: [UInt32] = []
    public init() {}
    public var isEmpty: Bool { indices.isEmpty }
    public mutating func append(_ other: MeshBuffer) {
        let base = UInt32(vertices.count)
        vertices.append(contentsOf: other.vertices)
        indices.append(contentsOf: other.indices.map { $0 + base })
    }
}

public struct ChunkMeshData: Sendable {
    public var opaque = MeshBuffer()
    public var cutout = MeshBuffer()
    public var translucent = MeshBuffer()
    public init() {}
    public var isEmpty: Bool { opaque.isEmpty && cutout.isEmpty && translucent.isEmpty }
    public var vertexCount: Int { opaque.vertices.count + cutout.vertices.count + translucent.vertices.count }
    public var triangleCount: Int { (opaque.indices.count + cutout.indices.count + translucent.indices.count) / 3 }
}

/// Immutable copy of one chunk plus its one-block margin and its packed light map.
/// Lighting and meshing read only this snapshot, so they never hold the world lock.
struct MeshSnapshot {
    static let margin = 34
    let chunkX: Int
    let chunkY: Int
    let chunkZ: Int
    let seed: Int
    /// 34x34x34 blocks in local coordinates -1...32, indexed (y * 34 + z) * 34 + x after +1 shift.
    let blocks: [BlockID]
    /// 32x32x32 packed light, indexed (y * 32 + z) * 32 + x.
    let light: [UInt8]

    init(coord: ChunkCoordinate, seed: Int, blocks: [BlockID], light: [UInt8]) {
        self.chunkX = coord.x
        self.chunkY = coord.y
        self.chunkZ = coord.z
        self.seed = seed
        self.blocks = blocks
        self.light = light
    }

    @inline(__always)
    func blockLocal(_ lx: Int, _ ly: Int, _ lz: Int) -> BlockID {
        blocks[((ly + 1) * 34 + (lz + 1)) * 34 + (lx + 1)]
    }

    @inline(__always)
    func block(_ wx: Int, _ wy: Int, _ wz: Int) -> BlockID {
        let lx = wx - chunkX * 32, ly = wy - chunkY * 32, lz = wz - chunkZ * 32
        if lx < -1 || lx > 32 || ly < -1 || ly > 32 || lz < -1 || lz > 32 {
            if wy < 0 { return B.deeprock }
            return B.air
        }
        return blocks[((ly + 1) * 34 + (lz + 1)) * 34 + (lx + 1)]
    }

    @inline(__always)
    func isOpaqueFullCube(_ wx: Int, _ wy: Int, _ wz: Int) -> Bool {
        BlockCatalog.shared.trait(block(wx, wy, wz)).opaqueCube
    }

    @inline(__always)
    func lightAt(_ wx: Int, _ wy: Int, _ wz: Int) -> (block: UInt8, sky: UInt8) {
        let lx = wx - chunkX * 32, ly = wy - chunkY * 32, lz = wz - chunkZ * 32
        if lx >= 0, lx < 32, ly >= 0, ly < 32, lz >= 0, lz < 32 {
            let packed = light[(ly * 32 + lz) * 32 + lx]
            return (packed >> 4, packed & 0x0F)
        }
        let t = BlockCatalog.shared.trait(block(wx, wy, wz))
        if t.opaqueCube { return (t.light, 0) }
        return (t.light, 15)
    }
}

public enum ChunkMesher {
    private struct MaskCell: Equatable {
        var tile: UInt16
        var blockLight: UInt8
        var skyLight: UInt8
        var ao: UInt8
        var anim: UInt8
        var face: UInt8

        var packedAO: UInt8 { ao }
    }

    private static let atlas = TextureAtlas.shared
    private static let catalog = BlockCatalog.shared

    static func build(coord: ChunkCoordinate, snapshot: MeshSnapshot) -> ChunkMeshData {
        var out = ChunkMeshData()
        let ox = coord.x * 32, oy = coord.y * 32, oz = coord.z * 32

        // 1. Greedy meshed full cubes, one rendering layer at a time.
        // One 32^3 scan with reference-free traits records the tight bounds of each layer and
        // whether any custom-shape blocks exist. Most surface chunks only need a few y slices.
        let traits = catalog.traits
        let blocks = snapshot.blocks
        var boundsO = LayerBounds(), boundsC = LayerBounds(), boundsT = LayerBounds()
        var hasCustom = false
        for ly in 0..<32 {
            for lz in 0..<32 {
                let base = ((ly + 1) * 34 + (lz + 1)) * 34 + 1
                for lx in 0..<32 {
                    let id = blocks[base + lx]
                    if id == B.air { continue }
                    let t = traits[Int(id)]
                    if t.shape == .cube {
                        switch t.layer {
                        case .opaque: boundsO.add(lx, ly, lz)
                        case .cutout: boundsC.add(lx, ly, lz)
                        case .translucent: boundsT.add(lx, ly, lz)
                        case .none: break
                        }
                    } else if t.shape != .none {
                        hasCustom = true
                    }
                }
            }
        }
        let layers: [(RenderLayer, LayerBounds)] = [(.opaque, boundsO), (.cutout, boundsC), (.translucent, boundsT)]
        for (layer, bounds) in layers where !bounds.isEmpty {
            var target = MeshBuffer()
            for face in BlockFace.allCases {
                greedyLayer(face: face, layer: layer, bounds: bounds, ox: ox, oy: oy, oz: oz, snapshot: snapshot, out: &target)
            }
            switch layer {
            case .opaque: out.opaque.append(target)
            case .cutout: out.cutout.append(target)
            case .translucent: out.translucent.append(target)
            case .none: break
            }
        }

        // 2. Custom shapes, plants and liquids.
        if hasCustom {
        for ly in 0..<32 {
            for lz in 0..<32 {
                for lx in 0..<32 {
                    let id = snapshot.blockLocal(lx, ly, lz)
                    if id == B.air { continue }
                    let t = traits[Int(id)]
                    if t.shape == .cube || t.shape == .none { continue }
                    let def = catalog[id]
                    let wx = ox + lx, wy = oy + ly, wz = oz + lz
                    let variant = Int(MathUtil.hash(wx, wy, wz, seed: snapshot.seed &+ 771) % 3)
                    switch def.shape {
                    case .liquid:
                        addLiquid(def: def, x: wx, y: wy, z: wz, snapshot: snapshot, out: &out)
                    case .cross:
                        addCross(def: def, x: wx, y: wy, z: wz, variant: variant, snapshot: snapshot, out: &out)
                    case .slab:
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: [Box(SIMD3(0, 0, 0), SIMD3(1, 0.5, 1))], out: &out)
                    case .stairs:
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: [
                            Box(SIMD3(0, 0, 0), SIMD3(1, 0.5, 1)),
                            Box(SIMD3(0, 0.5, 0.5), SIMD3(1, 1, 1)),
                        ], out: &out)
                    case .fence:
                        var boxes = [Box(SIMD3(0.375, 0, 0.375), SIMD3(0.625, 1, 0.625))]
                        if connectsFence(snapshot.block(wx + 1, wy, wz)) { boxes += [Box(SIMD3(0.625, 0.25, 0.4375), SIMD3(1, 0.4375, 0.5625)), Box(SIMD3(0.625, 0.625, 0.4375), SIMD3(1, 0.8125, 0.5625))] }
                        if connectsFence(snapshot.block(wx - 1, wy, wz)) { boxes += [Box(SIMD3(0, 0.25, 0.4375), SIMD3(0.375, 0.4375, 0.5625)), Box(SIMD3(0, 0.625, 0.4375), SIMD3(0.375, 0.8125, 0.5625))] }
                        if connectsFence(snapshot.block(wx, wy, wz + 1)) { boxes += [Box(SIMD3(0.4375, 0.25, 0.625), SIMD3(0.5625, 0.4375, 1)), Box(SIMD3(0.4375, 0.625, 0.625), SIMD3(0.5625, 0.8125, 1))] }
                        if connectsFence(snapshot.block(wx, wy, wz - 1)) { boxes += [Box(SIMD3(0.4375, 0.25, 0), SIMD3(0.5625, 0.4375, 0.375)), Box(SIMD3(0.4375, 0.625, 0), SIMD3(0.5625, 0.8125, 0.375))] }
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: boxes, out: &out)
                    case .door:
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: [Box(SIMD3(0.06, 0, 0), SIMD3(0.94, 0.94, 0.16))], out: &out)
                    case .trapdoor:
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: [Box(SIMD3(0, 0, 0), SIMD3(1, 0.1875, 1))], out: &out)
                    case .ladder:
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: [Box(SIMD3(0.08, 0, 0.02), SIMD3(0.92, 1, 0.1))], out: &out)
                    case .small:
                        let h: Float = (def.key == "torch" || def.key == "lantern") ? 0.72 : 0.68
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: [Box(SIMD3(0.375, 0, 0.375), SIMD3(0.625, h, 0.625))], out: &out)
                    case .wire:
                        addCustom(def: def, variant: variant, snapshot: snapshot, x: wx, y: wy, z: wz, boxes: [Box(SIMD3(0, 0, 0.42), SIMD3(1, 0.07, 0.58))], out: &out)
                    default: break
                    }
                }
            }
        }
        }
        return out
    }

    private static func connectsFence(_ id: BlockID) -> Bool {
        let d = catalog.trait(id)
        return d.solid && !d.liquid && d.shape != .fence || d.shape == .fence
    }

    // MARK: Greedy cube mesher

    private struct LayerBounds {
        var minX = 32, maxX = -1, minY = 32, maxY = -1, minZ = 32, maxZ = -1
        var isEmpty: Bool { maxX < minX }
        mutating func add(_ x: Int, _ y: Int, _ z: Int) {
            if x < minX { minX = x }; if x > maxX { maxX = x }
            if y < minY { minY = y }; if y > maxY { maxY = y }
            if z < minZ { minZ = z }; if z > maxZ { maxZ = z }
        }
    }

    private static func greedyLayer(face: BlockFace, layer: RenderLayer, bounds: LayerBounds, ox: Int, oy: Int, oz: Int, snapshot: MeshSnapshot, out: inout MeshBuffer) {
        let traits = catalog.traits
        let blocks = snapshot.blocks
        let right: SIMD3<Int>
        let up: SIMD3<Int>
        // Ranges of s (slice axis), u and v (mask axes) restricted to this layer's bounds.
        let s0: Int, s1: Int, u0: Int, u1: Int, v0: Int, v1: Int
        switch face {
        case .posX:
            right = SIMD3(0, 0, -1); up = SIMD3(0, 1, 0)
            s0 = bounds.minX; s1 = bounds.maxX; v0 = bounds.minY; v1 = bounds.maxY; u0 = 31 - bounds.maxZ; u1 = 31 - bounds.minZ
        case .negX:
            right = SIMD3(0, 0, 1); up = SIMD3(0, 1, 0)
            s0 = bounds.minX; s1 = bounds.maxX; v0 = bounds.minY; v1 = bounds.maxY; u0 = bounds.minZ; u1 = bounds.maxZ
        case .posY:
            right = SIMD3(1, 0, 0); up = SIMD3(0, 0, -1)
            s0 = bounds.minY; s1 = bounds.maxY; u0 = bounds.minX; u1 = bounds.maxX; v0 = 31 - bounds.maxZ; v1 = 31 - bounds.minZ
        case .negY:
            right = SIMD3(1, 0, 0); up = SIMD3(0, 0, 1)
            s0 = bounds.minY; s1 = bounds.maxY; u0 = bounds.minX; u1 = bounds.maxX; v0 = bounds.minZ; v1 = bounds.maxZ
        case .posZ:
            right = SIMD3(1, 0, 0); up = SIMD3(0, 1, 0)
            s0 = bounds.minZ; s1 = bounds.maxZ; u0 = bounds.minX; u1 = bounds.maxX; v0 = bounds.minY; v1 = bounds.maxY
        case .negZ:
            right = SIMD3(-1, 0, 0); up = SIMD3(0, 1, 0)
            s0 = bounds.minZ; s1 = bounds.maxZ; u0 = 31 - bounds.maxX; u1 = 31 - bounds.minX; v0 = bounds.minY; v1 = bounds.maxY
        }
        let nx = face.normalInt.x, ny = face.normalInt.y, nz = face.normalInt.z

        for s in s0...s1 {
            var mask = [MaskCell?](repeating: nil, count: 1024)
            for v in v0...v1 {
                for u in u0...u1 {
                    let bx: Int, by: Int, bz: Int
                    switch face {
                    case .posX: bx = s; by = v; bz = 31 - u
                    case .negX: bx = s; by = v; bz = u
                    case .posY: bx = u; by = s; bz = 31 - v
                    case .negY: bx = u; by = s; bz = v
                    case .posZ: bx = u; by = v; bz = s
                    case .negZ: bx = 31 - u; by = v; bz = s
                    }
                    let id = blocks[((by + 1) * 34 + (bz + 1)) * 34 + (bx + 1)]
                    if id == B.air { continue }
                    let t = traits[Int(id)]
                    guard t.shape == .cube, t.layer == layer else { continue }
                    let wx = ox + bx, wy = oy + by, wz = oz + bz
                    let nxw = wx + nx, nyw = wy + ny, nzw = wz + nz
                    let neighborID = snapshot.block(nxw, nyw, nzw)
                    // Hidden faces: same transparent block next door or an opaque full cube.
                    if neighborID == id && layer != .opaque { continue }
                    if traits[Int(neighborID)].opaqueCube { continue }

                    let light = snapshot.lightAt(nxw, nyw, nzw)
                    let bl = Int(light.block & 15), sl = Int(light.sky & 15)
                    let ao = ambientOcclusion(wx: wx, wy: wy, wz: wz, n: face.normalInt, right: right, up: up, snapshot: snapshot)
                    let variant = Int(MathUtil.hash(wx, wy, wz, seed: snapshot.seed &+ 771) % 3)
                    let def = catalog[id]
                    let tile = atlas.tileIndex(block: def, face: textureFace(for: face), variant: variant)
                    mask[v * 32 + u] = MaskCell(tile: UInt16(tile), blockLight: UInt8(bl), skyLight: UInt8(sl), ao: ao, anim: 0, face: UInt8(face.rawValue))
                }
            }
            // Greedy rectangle extraction.
            var used = [Bool](repeating: false, count: 1024)
            for v in v0...v1 {
                var u = u0
                while u <= u1 {
                    let idx = v * 32 + u
                    guard !used[idx], let cell = mask[idx] else { u += 1; continue }
                    var w = 1
                    while u + w <= u1 {
                        let j = v * 32 + u + w
                        if used[j] || mask[j] != cell { break }
                        w += 1
                    }
                    var h = 1
                    heightLoop: while v + h <= v1 {
                        for k in 0..<w {
                            let j = (v + h) * 32 + u + k
                            if used[j] || mask[j] != cell { break heightLoop }
                        }
                        h += 1
                    }
                    for hh in 0..<h { for ww in 0..<w { used[(v + hh) * 32 + u + ww] = true } }
                    let origin = planeOrigin(face: face, s: s, u: u, v: v, w: w, h: h)
                    let r = SIMD3<Float>(Float(right.x), Float(right.y), Float(right.z))
                    let uVec = SIMD3<Float>(Float(up.x), Float(up.y), Float(up.z))
                    appendQuad(to: &out, origin: origin, right: r, up: uVec, width: Float(w), height: Float(h), face: face, tile: Int(cell.tile), blockLight: Int(cell.blockLight), skyLight: Int(cell.skyLight), aoTuple: cell.ao, anim: 0)
                    u += w
                }
            }
        }
    }

    private static func textureFace(for face: BlockFace) -> BlockFace {
        switch face {
        case .posX, .negX: return face
        case .posY: return .posY
        case .negY: return .negY
        case .negZ: return .negZ
        case .posZ: return .posZ
        }
    }

    private static func planeOrigin(face: BlockFace, s: Int, u: Int, v: Int, w: Int, h: Int) -> SIMD3<Float> {
        _ = (w, h)
        switch face {
        case .posX: return SIMD3(Float(s + 1), Float(v), Float(32 - u))
        case .negX: return SIMD3(Float(s), Float(v), Float(u))
        case .posY: return SIMD3(Float(u), Float(s + 1), Float(32 - v))
        case .negY: return SIMD3(Float(u), Float(s), Float(v))
        case .posZ: return SIMD3(Float(u), Float(v), Float(s + 1))
        case .negZ: return SIMD3(Float(32 - u), Float(v), Float(s))
        }
    }

    private static func ambientOcclusion(wx: Int, wy: Int, wz: Int, n: SIMD3<Int>, right: SIMD3<Int>, up: SIMD3<Int>, snapshot: MeshSnapshot) -> UInt8 {
        let front = SIMD3(wx + n.x, wy + n.y, wz + n.z)
        func occ(_ p: SIMD3<Int>) -> Bool { snapshot.isOpaqueFullCube(p.x, p.y, p.z) }
        func offset(_ base: SIMD3<Int>, _ dir: SIMD3<Int>, _ amount: Int) -> SIMD3<Int> {
            SIMD3(base.x + dir.x * amount, base.y + dir.y * amount, base.z + dir.z * amount)
        }
        func corner(_ cu: Int, _ cv: Int) -> Int {
            let su = cu == 1 ? 1 : -1, sv = cv == 1 ? 1 : -1
            let side1 = offset(front, right, su)
            let side2 = offset(front, up, sv)
            let corner = offset(side1, up, sv)
            let a = occ(side1), b = occ(side2), c = occ(corner)
            if a && b { return 0 }
            return 3 - ((a ? 1 : 0) + (b ? 1 : 0) + (c ? 1 : 0))
        }
        let bl = corner(0, 0), br = corner(1, 0), tr = corner(1, 1), tl = corner(0, 1)
        return UInt8(bl | (br << 2) | (tr << 4) | (tl << 6))
    }

    private static func appendQuad(to out: inout MeshBuffer, origin: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>, width: Float, height: Float, face: BlockFace, tile: Int, blockLight: Int, skyLight: Int, aoTuple: UInt8, anim: Int) {
        let w = right * width
        let h = up * height
        let positions = [origin, origin + w, origin + w + h, origin + h]
        let base = UInt32(out.vertices.count)
        let sizeField = UInt32(UInt32(clamping: Int(width.rounded())) | (UInt32(clamping: Int(height.rounded())) << 16))
        for i in 0..<4 {
            let ao = Int((aoTuple >> (i * 2)) & 3)
            let data = PackedVertex.pack(face: face.rawValue, corner: i, tile: tile, blockLight: blockLight, skyLight: skyLight, ao: ao, anim: anim)
            out.vertices.append(PackedVertex(x: positions[i].x, y: positions[i].y, z: positions[i].z, data: data, size: sizeField))
        }
        out.indices.append(contentsOf: [base, base + 1, base + 2, base, base + 2, base + 3])
    }

    // MARK: Custom shapes

    private struct Box {
        var min: SIMD3<Float>
        var max: SIMD3<Float>
        init(_ min: SIMD3<Float>, _ max: SIMD3<Float>) { self.min = min; self.max = max }
    }

    private static func buffer(for layer: RenderLayer, in out: inout ChunkMeshData) -> MeshBuffer {
        switch layer {
        case .cutout: return MeshBuffer()
        default: return MeshBuffer()
        }
    }

    private static func addCustom(def: BlockDefinition, variant: Int, snapshot: MeshSnapshot, x: Int, y: Int, z: Int, boxes: [Box], out: inout ChunkMeshData) {
        var buf = MeshBuffer()
        let lx = Float(x), ly = Float(y), lz = Float(z)
        for box in boxes {
            for face in BlockFace.allCases {
                // Skip faces that are flush with the block boundary and covered by an opaque cube.
                let onBoundary: Bool
                switch face {
                case .posX: onBoundary = box.max.x >= 1
                case .negX: onBoundary = box.min.x <= 0
                case .posY: onBoundary = box.max.y >= 1
                case .negY: onBoundary = box.min.y <= 0
                case .posZ: onBoundary = box.max.z >= 1
                case .negZ: onBoundary = box.min.z <= 0
                }
                if onBoundary && snapshot.isOpaqueFullCube(x + face.normalInt.x, y + face.normalInt.y, z + face.normalInt.z) { continue }
                let tile: Int
                if def.key == "ladder" {
                    tile = atlas.tileIndex(key: def.primaryTextureKey, variant: variant)
                } else {
                    tile = atlas.tileIndex(block: def, face: face, variant: variant)
                }
                let (origin, right, up) = boxFace(face: face, box: box, base: SIMD3(lx, ly, lz))
                let light = snapshot.lightAt(x + face.normalInt.x, y + face.normalInt.y, z + face.normalInt.z)
                appendQuad(to: &buf, origin: origin, right: right, up: up, width: 1, height: 1, face: face, tile: tile, blockLight: Int(light.block), skyLight: Int(light.sky), aoTuple: 0xFF, anim: 0)
            }
        }
        switch def.layer {
        case .opaque: out.opaque.append(buf)
        case .cutout: out.cutout.append(buf)
        case .translucent: out.translucent.append(buf)
        case .none: break
        }
    }

    private static func boxFace(face: BlockFace, box: Box, base: SIMD3<Float>) -> (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) {
        let x0 = base.x + box.min.x, y0 = base.y + box.min.y, z0 = base.z + box.min.z
        let x1 = base.x + box.max.x, y1 = base.y + box.max.y, z1 = base.z + box.max.z
        switch face {
        case .posX: return (SIMD3(x1, y0, z1), SIMD3(0, 0, -1), SIMD3(0, 1, 0))
        case .negX: return (SIMD3(x0, y0, z0), SIMD3(0, 0, 1), SIMD3(0, 1, 0))
        case .posY: return (SIMD3(x0, y1, z1), SIMD3(1, 0, 0), SIMD3(0, 0, -1))
        case .negY: return (SIMD3(x0, y0, z0), SIMD3(1, 0, 0), SIMD3(0, 0, 1))
        case .posZ: return (SIMD3(x0, y0, z1), SIMD3(1, 0, 0), SIMD3(0, 1, 0))
        case .negZ: return (SIMD3(x1, y0, z0), SIMD3(-1, 0, 0), SIMD3(0, 1, 0))
        }
    }

    private static func addCross(def: BlockDefinition, x: Int, y: Int, z: Int, variant: Int, snapshot: MeshSnapshot, out: inout ChunkMeshData) {
        var buf = MeshBuffer()
        let tile = atlas.tileIndex(key: def.primaryTextureKey)
        let h: Float = def.key == "tall_grass" || def.key == "glowcap" ? 0.82 : (def.key.hasPrefix("moonwheat") || def.key.hasPrefix("sunroot") ? 0.9 : 0.95)
        let light = snapshot.lightAt(x, y, z)
        let bx = Float(x), by = Float(y), bz = Float(z)
        let planes: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
            (SIMD3(0.12, 0, 0.12), SIMD3(0.76, 0, 0.76), SIMD3(0, h, 0)),
            (SIMD3(0.88, 0, 0.12), SIMD3(-0.76, 0, 0.76), SIMD3(0, h, 0)),
        ]
        for (o, r, u) in planes {
            let origin = SIMD3(bx, by, bz) + o
            appendQuad(to: &buf, origin: origin, right: r, up: u, width: 1, height: 1, face: .posZ, tile: tile, blockLight: Int(light.block), skyLight: Int(light.sky), aoTuple: 0xFF, anim: 0)
        }
        // Crossed plants render without face culling, so one winding is enough.
        switch def.layer {
        case .opaque: out.opaque.append(buf)
        case .cutout: out.cutout.append(buf)
        case .translucent: out.translucent.append(buf)
        case .none: break
        }
    }

    private static func addLiquid(def: BlockDefinition, x: Int, y: Int, z: Int, snapshot: MeshSnapshot, out: inout ChunkMeshData) {
        let above = snapshot.block(x, y + 1, z)
        let sameAbove = above == def.id
        let top: Float = sameAbove ? 1.0 : 0.875
        let isWater = def.key == "water"
        let baseTile = isWater ? atlas.fluidBaseIndex : atlas.lavaBaseIndex
        let anim = isWater ? 1 : 2
        var buf = MeshBuffer()
        let bx = Float(x), by = Float(y), bz = Float(z)
        let light = snapshot.lightAt(x, y, z)
        for face in BlockFace.allCases {
            if face == .posY && sameAbove { continue }
            let neighbor = snapshot.block(x + face.normalInt.x, y + face.normalInt.y, z + face.normalInt.z)
            if neighbor == def.id { continue }
            if catalog.trait(neighbor).opaqueCube { continue }
            let origin: SIMD3<Float>
            let right: SIMD3<Float>
            let up: SIMD3<Float>
            let y1 = top
            switch face {
            case .posX: origin = SIMD3(bx + 1, by, bz + 1); right = SIMD3(0, 0, -1); up = SIMD3(0, y1, 0)
            case .negX: origin = SIMD3(bx, by, bz); right = SIMD3(0, 0, 1); up = SIMD3(0, y1, 0)
            case .posY: origin = SIMD3(bx, by + y1, bz + 1); right = SIMD3(1, 0, 0); up = SIMD3(0, 0, -1)
            case .negY: origin = SIMD3(bx, by, bz); right = SIMD3(1, 0, 0); up = SIMD3(0, 0, 1)
            case .posZ: origin = SIMD3(bx, by, bz + 1); right = SIMD3(1, 0, 0); up = SIMD3(0, y1, 0)
            case .negZ: origin = SIMD3(bx + 1, by, bz); right = SIMD3(-1, 0, 0); up = SIMD3(0, y1, 0)
            }
            appendQuad(to: &buf, origin: origin, right: right, up: up, width: 1, height: 1, face: face, tile: baseTile, blockLight: Int(max(light.block, def.light)), skyLight: Int(light.sky), aoTuple: 0xFF, anim: anim)
        }
        out.translucent.append(buf)
    }
}
