struct Chunk {
    static let width = 16
    static let height = 32
    private var blocks = [Block](repeating: .air,
                                 count: Chunk.width * Chunk.width * Chunk.height)

    subscript(x x: Int, y y: Int, z z: Int) -> Block {
        get { contains(x, y, z) ? blocks[index(x, y, z)] : .air }
        set { if contains(x, y, z) { blocks[index(x, y, z)] = newValue } }
    }

    private func contains(_ x: Int, _ y: Int, _ z: Int) -> Bool {
        (0..<Chunk.width).contains(x) &&
        (0..<Chunk.height).contains(y) &&
        (0..<Chunk.width).contains(z)
    }

    private func index(_ x: Int, _ y: Int, _ z: Int) -> Int {
        x + Chunk.width * (z + Chunk.width * y)
    }
}
