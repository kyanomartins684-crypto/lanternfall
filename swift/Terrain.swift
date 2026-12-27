import Foundation

enum Terrain {
    static func makeChunk(chunkX: Int, chunkZ: Int) -> Chunk {
        var chunk = Chunk()
        for x in 0..<Chunk.width {
            for z in 0..<Chunk.width {
                let wx = Double(chunkX * Chunk.width + x)
                let wz = Double(chunkZ * Chunk.width + z)
                let top = 12 + Int(sin(wx * 0.12) * 3 + cos(wz * 0.09) * 3)
                for y in 0...top {
                    let block: Block = y == top ? .meadowTurf : (y > top - 3 ? .loam : .greystone)
                    chunk[x: x, y: y, z: z] = block
                }
            }
        }
        return chunk
    }
}
