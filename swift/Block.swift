enum Block: UInt8, Codable {
    case air, loam, meadowTurf, greystone
    var isSolid: Bool { self != .air }
}
