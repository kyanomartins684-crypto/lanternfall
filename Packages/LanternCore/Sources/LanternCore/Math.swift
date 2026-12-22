import Foundation
import simd

public struct Position: Hashable, Codable, Sendable {
    public var x: Int
    public var y: Int
    public var z: Int

    public init(_ x: Int, _ y: Int, _ z: Int) {
        self.x = x; self.y = y; self.z = z
    }
    public init(_ v: SIMD3<Int>) { self.init(v.x, v.y, v.z) }

    public var vector: SIMD3<Int> { SIMD3(x, y, z) }
    public var center: SIMD3<Float> { SIMD3(Float(x) + 0.5, Float(y) + 0.5, Float(z) + 0.5) }

    public func offset(_ dx: Int, _ dy: Int, _ dz: Int) -> Position {
        Position(x + dx, y + dy, z + dz)
    }
    public func chunkCoordinate(chunkSize: Int = 32) -> ChunkCoordinate {
        ChunkCoordinate(x: floorDiv(x, chunkSize), y: floorDiv(y, chunkSize), z: floorDiv(z, chunkSize))
    }
}

public struct ChunkCoordinate: Hashable, Codable, Sendable {
    public var x: Int
    public var y: Int
    public var z: Int
    public init(x: Int, y: Int, z: Int) { self.x = x; self.y = y; self.z = z }
}

public func floorDiv(_ a: Int, _ b: Int) -> Int {
    let q = a / b
    let r = a % b
    return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
}

public func floorMod(_ a: Int, _ b: Int) -> Int {
    let r = a % b
    return r < 0 ? r + b : r
}

public func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
public func clamp01(_ v: Float) -> Float { min(max(v, 0), 1) }
public func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
public func smoothstep(_ t: Float) -> Float { let c = clamp01(t); return c * c * (3 - 2 * c) }

public struct AABB: Equatable, Sendable {
    public var min: SIMD3<Float>
    public var max: SIMD3<Float>
    public init(min: SIMD3<Float>, max: SIMD3<Float>) { self.min = min; self.max = max }
    public init(center: SIMD3<Float>, size: SIMD3<Float>) {
        let h = size * 0.5
        self.init(min: center - h, max: center + h)
    }
    public func intersects(_ other: AABB) -> Bool {
        min.x < other.max.x && max.x > other.min.x &&
        min.y < other.max.y && max.y > other.min.y &&
        min.z < other.max.z && max.z > other.min.z
    }
    public func shifted(_ v: SIMD3<Float>) -> AABB { AABB(min: min + v, max: max + v) }
    public func expanded(by v: Float) -> AABB { AABB(min: min - SIMD3(repeating: v), max: max + SIMD3(repeating: v)) }
}

public enum MathUtil {
    public static func distanceXZ(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        let d = a - b
        return sqrt(d.x * d.x + d.z * d.z)
    }

    public static func hash(_ x: Int, _ y: Int, _ z: Int, seed: Int) -> UInt64 {
        var h = UInt64(bitPattern: Int64(seed)) &+ 0x9E3779B97F4A7C15
        h ^= UInt64(bitPattern: Int64(x)) &* 0xBF58476D1CE4E5B9
        h = (h ^ (h >> 30)) &* 0x94D049BB133111EB
        h ^= UInt64(bitPattern: Int64(y)) &* 0x94D049BB133111EB
        h = (h ^ (h >> 27)) &* 0xBF58476D1CE4E5B9
        h ^= UInt64(bitPattern: Int64(z)) &* 0xD6E8FEB86659FD93
        h = (h ^ (h >> 31)) &* 0x94D049BB133111EB
        return h ^ (h >> 32)
    }

    public static func rand(_ x: Int, _ y: Int, _ z: Int, seed: Int) -> Float {
        Float(hash(x, y, z, seed: seed) & 0xFFFFFF) / Float(0x1000000)
    }

    public static func randInt(_ x: Int, _ y: Int, _ z: Int, seed: Int, _ range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(hash(x, y, z, seed: seed) % span)
    }

    public static func yawDirection(yaw: Float, pitch: Float) -> SIMD3<Float> {
        let cp = cos(pitch)
        return SIMD3(sin(yaw) * cp, sin(pitch), -cos(yaw) * cp)
    }

    public static func yawPitch(from direction: SIMD3<Float>) -> (yaw: Float, pitch: Float) {
        let d = simd_normalize(direction)
        return (atan2(d.x, -d.z), asin(clamp(d.y, -1, 1)))
    }
}

public struct Matrix4 {
    public static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let y = 1 / tan(fovY * 0.5)
        let x = y / aspect
        let z = far / (near - far)
        return simd_float4x4(columns: (
            SIMD4(x, 0, 0, 0),
            SIMD4(0, y, 0, 0),
            SIMD4(0, 0, z, -1),
            SIMD4(0, 0, z * near, 0)
        ))
    }

    public static func lookAt(eye: SIMD3<Float>, center: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let f = simd_normalize(center - eye)
        let s = simd_normalize(simd_cross(f, up))
        let u = simd_cross(s, f)
        return simd_float4x4(columns: (
            SIMD4(s.x, u.x, -f.x, 0),
            SIMD4(s.y, u.y, -f.y, 0),
            SIMD4(s.z, u.z, -f.z, 0),
            SIMD4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)
        ))
    }

    public static func rotationX(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (
            SIMD4(1, 0, 0, 0), SIMD4(0, c, s, 0), SIMD4(0, -s, c, 0), SIMD4(0, 0, 0, 1)
        ))
    }
    public static func rotationY(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (
            SIMD4(c, 0, -s, 0), SIMD4(0, 1, 0, 0), SIMD4(s, 0, c, 0), SIMD4(0, 0, 0, 1)
        ))
    }
    public static func rotationZ(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (
            SIMD4(c, s, 0, 0), SIMD4(-s, c, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1)
        ))
    }
    public static func translation(_ v: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(1,0,0,0), SIMD4(0,1,0,0), SIMD4(0,0,1,0), SIMD4(v.x, v.y, v.z, 1)))
    }
    public static func scale(_ v: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(columns: (SIMD4(v.x,0,0,0), SIMD4(0,v.y,0,0), SIMD4(0,0,v.z,0), SIMD4(0,0,0,1)))
    }
}

/// Small deterministic PRNG used by content generation. It is not for cryptography.
public struct SplitMix64: RandomNumberGenerator {
    public var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    public mutating func nextFloat() -> Float {
        Float(next() & 0xFFFFFF) / Float(0x1000000)
    }
    public mutating func range(_ r: ClosedRange<Int>) -> Int {
        r.lowerBound + Int(next() % UInt64(r.upperBound - r.lowerBound + 1))
    }
}
