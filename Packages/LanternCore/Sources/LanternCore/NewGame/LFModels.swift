import Foundation
import simd

/// A box in a model. Models face -Z in local space; `origin` is at the feet.
public struct LFBoxModel: Sendable {
    public struct Box: Sendable {
        public var center: SIMD3<Float>
        public var size: SIMD3<Float>
        public var color: SIMD4<Float>
        public var pivot: SIMD3<Float>
        public var yaw: Float
        public var pitch: Float
        public var roll: Float
        public init(_ center: SIMD3<Float>, _ size: SIMD3<Float>, _ color: LFColor, pivot: SIMD3<Float>? = nil, yaw: Float = 0, pitch: Float = 0, roll: Float = 0) {
            self.center = center; self.size = size; self.color = color.simd; self.pivot = pivot ?? center
            self.yaw = yaw; self.pitch = pitch; self.roll = roll
        }
    }
    public var boxes: [Box] = []
    public init() {}
    public mutating func add(_ b: Box) { boxes.append(b) }
}

/// Builds the 3D player model from the avatar choice: head, body, arms, legs, and the chosen hair style.
public enum LFAvatarGeometry {
    public static func build(_ r: LFResolvedAvatar, walkPhase: Float, moving: Bool, swing: Float = 0) -> LFBoxModel {
        var m = LFBoxModel()
        let skin = r.skin
        let shirt = r.shirt
        let trouser = r.trouser
        let hair = r.hair
        let dark = LFColor(r: 0.12, g: 0.1, b: 0.1)
        let shoe = trouser.mixed(LFColor(r: 0.1, g: 0.08, b: 0.07), 0.6)
        let s = moving ? sin(walkPhase) : 0
        let c = moving ? cos(walkPhase) : 0

        // Legs (pivot at the hip)
        for side in [-1.0, 1.0] as [Float] {
            let px = side * 0.125
            let pitch = s * 0.7 * side
            m.add(.init(SIMD3(px, 0.38, 0), SIMD3(0.235, 0.62, 0.25), trouser, pivot: SIMD3(px, 0.72, 0), pitch: pitch))
            m.add(.init(SIMD3(px, 0.07, -0.03), SIMD3(0.25, 0.14, 0.32), shoe, pivot: SIMD3(px, 0.72, 0), pitch: pitch))
        }
        // Belt and torso
        m.add(.init(SIMD3(0, 0.76, 0), SIMD3(0.52, 0.1, 0.275), shoe.mixed(LFColor(r: 0.25, g: 0.16, b: 0.1), 0.5)))
        m.add(.init(SIMD3(0, 1.1, 0), SIMD3(0.5, 0.62, 0.26), shirt))
        m.add(.init(SIMD3(0, 1.3, 0.005), SIMD3(0.42, 0.1, 0.275), shirt.scaled(1.15)))   // collar
        m.add(.init(SIMD3(0, 1.0, -0.132), SIMD3(0.16, 0.3, 0.02), shirt.scaled(0.85)))  // shirt front
        // Arms (pivot at the shoulder); the right arm swings forward when the player mines or attacks
        for side in [-1.0, 1.0] as [Float] {
            let px = side * 0.36
            var pitch = -s * 0.6 * side
            if side > 0 && swing > 0 { pitch = -0.25 - (1 - swing / 0.25) * 1.1 }
            m.add(.init(SIMD3(px, 1.06, 0), SIMD3(0.19, 0.6, 0.22), shirt, pivot: SIMD3(px, 1.4, 0), pitch: pitch))
            m.add(.init(SIMD3(px, 0.73, 0), SIMD3(0.17, 0.14, 0.19), skin, pivot: SIMD3(px, 1.4, 0), pitch: pitch))
        }
        // Head and face
        m.add(.init(SIMD3(0, 1.66, 0), SIMD3(0.46, 0.46, 0.46), skin))
        m.add(.init(SIMD3(-0.11, 1.69, -0.235), SIMD3(0.085, 0.085, 0.02), dark))
        m.add(.init(SIMD3(0.11, 1.69, -0.235), SIMD3(0.085, 0.085, 0.02), dark))
        m.add(.init(SIMD3(0, 1.57, -0.235), SIMD3(0.16, 0.035, 0.02), skin.mixed(LFColor(r: 0.4, g: 0.2, b: 0.2), 0.5)))
        m.add(.init(SIMD3(-0.235, 1.64, 0), SIMD3(0.04, 0.12, 0.1), skin.scaled(0.9)))
        m.add(.init(SIMD3(0.235, 1.64, 0), SIMD3(0.04, 0.12, 0.1), skin.scaled(0.9)))
        // Hair by style
        switch r.hairStyle {
        case 0: // Short
            m.add(.init(SIMD3(0, 1.9, 0.01), SIMD3(0.5, 0.13, 0.5), hair))
            m.add(.init(SIMD3(0, 1.8, 0.205), SIMD3(0.5, 0.24, 0.09), hair))
            m.add(.init(SIMD3(-0.245, 1.78, 0), SIMD3(0.05, 0.18, 0.46), hair))
            m.add(.init(SIMD3(0.245, 1.78, 0), SIMD3(0.05, 0.18, 0.46), hair))
            m.add(.init(SIMD3(0, 1.87, -0.235), SIMD3(0.46, 0.07, 0.05), hair.scaled(1.12)))
        case 1: // Long
            m.add(.init(SIMD3(0, 1.9, 0.01), SIMD3(0.5, 0.13, 0.5), hair))
            m.add(.init(SIMD3(0, 1.62, 0.235), SIMD3(0.5, 0.56, 0.12), hair))
            m.add(.init(SIMD3(-0.25, 1.56, 0.02), SIMD3(0.055, 0.52, 0.46), hair))
            m.add(.init(SIMD3(0.25, 1.56, 0.02), SIMD3(0.055, 0.52, 0.46), hair))
            m.add(.init(SIMD3(0, 1.87, -0.235), SIMD3(0.46, 0.07, 0.05), hair.scaled(1.12)))
        case 2: // Bun
            m.add(.init(SIMD3(0, 1.9, 0.01), SIMD3(0.5, 0.12, 0.5), hair))
            m.add(.init(SIMD3(0, 1.8, 0.205), SIMD3(0.5, 0.22, 0.09), hair))
            m.add(.init(SIMD3(0, 2.04, 0.08), SIMD3(0.22, 0.22, 0.22), hair))
            m.add(.init(SIMD3(0, 2.03, 0.08), SIMD3(0.3, 0.05, 0.05), hair.scaled(1.15)))
            m.add(.init(SIMD3(0, 1.87, -0.235), SIMD3(0.46, 0.07, 0.05), hair.scaled(1.12)))
        case 3: // Spikes
            m.add(.init(SIMD3(0, 1.88, 0.02), SIMD3(0.49, 0.1, 0.49), hair))
            m.add(.init(SIMD3(-0.15, 1.99, -0.04), SIMD3(0.13, 0.2, 0.14), hair, pivot: SIMD3(-0.15, 1.9, 0), pitch: -0.2))
            m.add(.init(SIMD3(0, 2.02, -0.06), SIMD3(0.14, 0.24, 0.15), hair))
            m.add(.init(SIMD3(0.15, 1.99, -0.02), SIMD3(0.13, 0.2, 0.14), hair, pivot: SIMD3(0.15, 1.9, 0), pitch: -0.25))
            m.add(.init(SIMD3(0, 1.8, 0.215), SIMD3(0.46, 0.18, 0.07), hair))
        case 4: // Cap
            m.add(.init(SIMD3(0, 1.9, 0), SIMD3(0.51, 0.15, 0.51), hair))
            m.add(.init(SIMD3(0, 1.83, -0.34), SIMD3(0.46, 0.05, 0.3), hair.scaled(0.8)))
            m.add(.init(SIMD3(0, 1.8, 0.21), SIMD3(0.44, 0.16, 0.07), hair.scaled(0.7)))
        default: // Bald
            m.add(.init(SIMD3(-0.235, 1.76, 0.05), SIMD3(0.035, 0.12, 0.2), hair))
            m.add(.init(SIMD3(0.235, 1.76, 0.05), SIMD3(0.035, 0.12, 0.2), hair))
        }
        return m
    }
}

/// Builds every one of the 21 mobs from its own `model.parts` sizes and `colours` in mobs.json.
/// Mobs with a `leg` part get four legs that swing while they walk; others bob or flap.
public enum LFMobGeometry {
    static func part(_ d: LFMobDef, _ names: [String]) -> LFMobPart? {
        for n in names { if let p = d.parts.first(where: { $0.name == n }) { return p } }
        return nil
    }
    static func has(_ d: LFMobDef, _ names: [String]) -> Bool {
        d.parts.contains { names.contains($0.name) }
    }

    public static func build(_ d: LFMobDef, walkPhase: Float, moving: Bool, windup: Float = 0, job: String = "") -> LFBoxModel {
        var m = LFBoxModel()
        let p = d.palette
        var main = p.main
        let shadow = p.shadow
        var light = p.light
        var hi = p.highlight
        var sec = d.secondary
        // Tinkerfolk job clothes: farmer straw cape, fisher net sash, smith leather bib.
        if d.key == "tinkerfolk" {
            switch job {
            case "fisher":
                main = LFColor(r: 0.18, g: 0.50, b: 0.62); sec = LFColor(r: 0.91, g: 0.93, b: 0.95)
                light = LFColor(r: 0.35, g: 0.66, b: 0.78); hi = LFColor(r: 0.60, g: 0.82, b: 0.90)
            case "smith":
                main = LFColor(r: 0.48, g: 0.29, b: 0.16); sec = LFColor(r: 0.30, g: 0.31, b: 0.33)
                light = LFColor(r: 0.62, g: 0.42, b: 0.27); hi = LFColor(r: 0.75, g: 0.58, b: 0.40)
            default:
                main = LFColor(r: 0.89, g: 0.76, b: 0.35); sec = LFColor(r: 0.69, g: 0.54, b: 0.20)
                light = LFColor(r: 0.95, g: 0.86, b: 0.55); hi = LFColor(r: 0.98, g: 0.92, b: 0.68)
            }
        }

        let bodyP = part(d, ["body", "torso", "ribs", "core", "segment"])
        let bodySize = bodyP?.size ?? SIMD3(0.62, 0.5, 0.8)
        let headP = part(d, ["head", "hood"])
        let headSize = headP?.size ?? SIMD3(0.4, 0.4, 0.4)
        let legP = part(d, ["leg"])
        let legSize = legP?.size ?? SIMD3(0.16, 0.42, 0.16)
        let hasLegs = legP != nil
        let hasNeck = has(d, ["neck"])
        let bob: Float = moving ? abs(sin(walkPhase * 2)) * 0.03 : 0
        let legH = hasLegs ? legSize.y : 0
        let bodyY = legH + bodySize.y * 0.5 + bob
        let bodyCenter = SIMD3<Float>(0, bodyY, 0)
        let swing = moving ? sin(walkPhase) : 0
        let isFish = d.category == "fish" || has(d, ["segment"]) && !hasLegs
        let floatY: Float = (d.category == "ambient" || isFish) ? 0.35 + sin(walkPhase * 0.8) * 0.08 : 0

        func add(_ c: SIMD3<Float>, _ s: SIMD3<Float>, _ col: LFColor, pivot: SIMD3<Float>? = nil, yaw: Float = 0, pitch: Float = 0, roll: Float = 0) {
            m.add(.init(c + SIMD3(0, floatY, 0), s, col, pivot: pivot.map { $0 + SIMD3(0, floatY, 0) }, yaw: yaw, pitch: pitch, roll: roll))
        }

        // Legs: two pairs, front-left swings with back-right.
        if hasLegs {
            let lx = bodySize.x * 0.32
            let lz = bodySize.z * 0.32
            for (ix, sx) in [(-1.0 as Float), 1.0].enumerated() {
                for (iz, sz) in [(-1.0 as Float), 1.0].enumerated() {
                    let sign: Float = (ix + iz) % 2 == 0 ? 1 : -1
                    let px = sx * lx; let pz = sz * lz
                    let ang = swing * 0.6 * sign
                    add(SIMD3(px, legH * 0.5, pz), SIMD3(legSize.x, legH, legSize.z), shadow.mixed(main, 0.35), pivot: SIMD3(px, legH, pz), pitch: ang)
                    add(SIMD3(px, 0.04, pz - 0.02), SIMD3(legSize.x * 1.1, 0.08, legSize.z * 1.35), p.deepShadow, pivot: SIMD3(px, legH, pz), pitch: ang)
                }
            }
        }

        // Body, belly and back stripe give every mob a rounded, shaded shape.
        add(bodyCenter, bodySize, main)
        add(SIMD3(0, bodyY - bodySize.y * 0.18, -bodySize.z * 0.04), SIMD3(bodySize.x * 0.8, bodySize.y * 0.45, bodySize.z * 0.86), light)
        add(SIMD3(0, bodyY + bodySize.y * 0.5, 0), SIMD3(bodySize.x * 0.55, 0.05, bodySize.z * 0.7), hi)

        // Segments behind the body (serpents and eels)
        if has(d, ["segment"]) {
            for i in 1...4 {
                let off = Float(i) * bodySize.z * 0.85
                let wave = sin(walkPhase * 1.4 - Float(i) * 0.8) * 0.14
                let shrink = 1 - Float(i) * 0.14
                add(SIMD3(wave, bodyY, off), SIMD3(bodySize.x * shrink, bodySize.y * shrink, bodySize.z * 0.9), i % 2 == 0 ? main : shadow, yaw: wave * 1.2)
            }
        }

        // Core and shards (Lumenling, Rimewarden)
        if has(d, ["core"]) {
            add(bodyCenter, SIMD3(bodySize.x * 0.55, bodySize.y * 0.55, bodySize.z * 0.55), d.key == "rimewarden" ? sec : hi)
        }
        if has(d, ["shard"]) {
            for i in 0..<3 {
                let a = walkPhase * 0.9 + Float(i) * 2.1
                let r = max(bodySize.x, bodySize.z) * 0.75
                add(SIMD3(cos(a) * r, bodyY + sin(a * 1.3) * 0.12, sin(a) * r), SIMD3(0.1, 0.22, 0.1), hi, yaw: a, roll: a * 0.6)
            }
        }

        // Moss patch, apron
        if has(d, ["moss_patch"]) {
            add(SIMD3(0, bodyY + bodySize.y * 0.5 + 0.025, 0.05), SIMD3(bodySize.x * 0.75, 0.05, bodySize.z * 0.55), sec)
        }
        if has(d, ["apron"]) {
            add(SIMD3(0, bodyY - bodySize.y * 0.1, -bodySize.z * 0.5 - 0.03), SIMD3(bodySize.x * 0.62, bodySize.y * 0.85, 0.04), sec)
        }

        // Tail
        if has(d, ["tail"]) {
            let ts = part(d, ["tail"])?.size ?? SIMD3(0.14, 0.14, bodySize.z * 0.75)
            let wag = sin(walkPhase * 1.1) * 0.35
            add(SIMD3(0, bodyY + 0.04, bodySize.z * 0.5 + ts.z * 0.45), SIMD3(min(ts.x, 0.26), min(ts.y, 0.3), ts.z), sec, pivot: SIMD3(0, bodyY, bodySize.z * 0.5), yaw: wag)
        }

        // Wings
        if has(d, ["wing"]) {
            let ws = part(d, ["wing"])?.size ?? SIMD3(bodySize.x * 0.9, 0.06, bodySize.z * 0.8)
            let flap = moving ? sin(walkPhase * 2.2) * 0.55 : sin(walkPhase * 1.5) * 0.25
            for side in [-1.0, 1.0] as [Float] {
                let px = side * (bodySize.x * 0.5 + ws.x * 0.45)
                add(SIMD3(px, bodyY + bodySize.y * 0.25, 0.04), SIMD3(ws.x, ws.y, ws.z), d.key == "gloom_moth" ? sec : light,
                    pivot: SIMD3(side * bodySize.x * 0.5, bodyY + bodySize.y * 0.25, 0.04), roll: flap * side)
            }
        }

        // Neck
        var headBaseY = bodyY + bodySize.y * 0.5 + headSize.y * 0.5
        if hasNeck {
            let ns = part(d, ["neck"])?.size ?? SIMD3(0.24, 0.4, 0.24)
            add(SIMD3(0, bodyY + bodySize.y * 0.5 + ns.y * 0.4, -bodySize.z * 0.36), ns, main, pivot: SIMD3(0, bodyY + bodySize.y * 0.5, -bodySize.z * 0.36), pitch: -0.25)
            headBaseY += ns.y * 0.8
        }

        // Head (with a dip while grazing, an attack windup and eyes on the front)
        let headZ = -bodySize.z * 0.5 - headSize.z * 0.30
        let dip: Float = windup > 0 ? -0.35 : (moving ? -0.05 : sin(walkPhase * 0.6) * 0.12)
        let headCenter = SIMD3<Float>(0, headBaseY, headZ)
        let headPivot = SIMD3<Float>(0, headBaseY - headSize.y * 0.5, headZ + headSize.z * 0.4)
        let headCol = d.key == "rimecat" || d.key == "sunfowl" ? main : main.mixed(light, 0.25)
        add(headCenter, headSize, headCol, pivot: headPivot, pitch: dip)
        let frontZ = headZ - headSize.z * 0.5
        let eyeSize: Float = has(d, ["eye"]) ? (part(d, ["eye"])?.size.x ?? 0.12) : 0.085
        let eyeCol = d.key == "hollowling" ? sec : (d.key == "rootwarden" ? sec : (d.key == "rimecat" ? sec : LFColor(r: 0.08, g: 0.07, b: 0.07)))
        for side in [-1.0, 1.0] as [Float] {
            add(SIMD3(side * headSize.x * 0.24, headBaseY + headSize.y * 0.08, frontZ - 0.005), SIMD3(eyeSize, eyeSize, 0.03), eyeCol, pivot: headPivot, pitch: dip)
        }
        if d.key == "rimecat" {
            for side in [-1.0, 1.0] as [Float] {
                add(SIMD3(side * headSize.x * 0.24, headBaseY + headSize.y * 0.08, frontZ - 0.02), SIMD3(eyeSize * 0.45, eyeSize * 0.45, 0.02), LFColor(r: 0.05, g: 0.05, b: 0.1), pivot: headPivot, pitch: dip)
            }
        }

        let headTop = headBaseY + headSize.y * 0.5
        // Ears
        if has(d, ["ear"]) {
            for side in [-1.0, 1.0] as [Float] {
                add(SIMD3(side * headSize.x * 0.3, headTop + 0.08, headZ + 0.02), SIMD3(0.1, 0.18, 0.07), main, pivot: headPivot, pitch: dip, roll: side * 0.15)
                add(SIMD3(side * headSize.x * 0.3, headTop + 0.07, headZ - 0.015), SIMD3(0.055, 0.11, 0.03), sec, pivot: headPivot, pitch: dip)
            }
        }
        // Horns / antlers
        if has(d, ["horn", "antler"]) {
            let hs = (part(d, ["horn", "antler"])?.size ?? SIMD3(0.1, 0.18, 0.1))
            let isAntler = has(d, ["antler"])
            for side in [-1.0, 1.0] as [Float] {
                if isAntler {
                    add(SIMD3(side * (headSize.x * 0.5 + hs.x * 0.32), headTop + hs.y * 0.35, headZ), SIMD3(hs.x, hs.y, hs.z), sec, pivot: SIMD3(side * headSize.x * 0.35, headTop, headZ), roll: side * 0.35)
                } else {
                    add(SIMD3(side * headSize.x * 0.36, headTop + hs.y * 0.4, headZ + 0.02), SIMD3(hs.x, hs.y, hs.z), sec, pivot: SIMD3(side * headSize.x * 0.3, headTop, headZ), roll: side * 0.5)
                }
            }
        }
        // Beak
        if has(d, ["beak"]) {
            add(SIMD3(0, headBaseY - 0.02, frontZ - 0.09), SIMD3(0.12, 0.09, 0.18), sec, pivot: headPivot, pitch: dip)
            add(SIMD3(0, headTop + 0.07, headZ + 0.02), SIMD3(0.07, 0.14, 0.16), sec.scaled(0.85), pivot: headPivot, pitch: dip, roll: 0.2) // comb
        }
        // Crest (Cinderling flame)
        if has(d, ["crest"]) {
            let cs = part(d, ["crest"])?.size ?? SIMD3(0.08, 0.24, 0.26)
            for i in 0..<3 {
                let h = cs.y * (1.0 - Float(i) * 0.22) * (1 + 0.12 * sin(walkPhase * 6 + Float(i)))
                add(SIMD3(0, (headTop) + h * 0.5 + 0.01, headZ + Float(i) * cs.z * 0.55 - cs.z * 0.4), SIMD3(cs.x, h, cs.z * 0.5),
                    i == 1 ? sec : hi, pivot: headPivot, pitch: dip + 0.1 * sin(walkPhase * 5 + Float(i)), roll: 0.1 * sin(walkPhase * 4 + Float(i)))
            }
        }
        // Helmet / hood
        if has(d, ["helmet"]) {
            add(SIMD3(0, headBaseY + headSize.y * 0.2, headZ), SIMD3(headSize.x + 0.06, headSize.y * 0.6, headSize.z + 0.06), sec, pivot: headPivot, pitch: dip)
            add(SIMD3(0, headBaseY + headSize.y * 0.42, headZ + 0.01), SIMD3(0.07, 0.2, headSize.z + 0.08), hi, pivot: headPivot, pitch: dip)
        }
        if has(d, ["hood"]) {
            add(SIMD3(0, headBaseY + headSize.y * 0.45, headZ + 0.03), SIMD3(headSize.x + 0.07, 0.16, headSize.z + 0.07), sec, pivot: headPivot, pitch: dip)
            add(SIMD3(0, headBaseY, headZ + headSize.z * 0.5 + 0.02), SIMD3(headSize.x + 0.07, headSize.y, 0.07), sec.mixed(shadow, 0.3), pivot: headPivot, pitch: dip)
            add(SIMD3(0, headBaseY + 0.02, frontZ - 0.06), SIMD3(headSize.x * 0.8, headSize.y * 0.62, 0.06), sec, pivot: headPivot, pitch: dip)
        }
        // Antennae
        if has(d, ["antenna"]) {
            for side in [-1.0, 1.0] as [Float] {
                add(SIMD3(side * headSize.x * 0.22, headTop + 0.1, headZ - 0.04), SIMD3(0.03, 0.24, 0.03), shadow, pivot: SIMD3(side * headSize.x * 0.22, headTop, headZ - 0.04), pitch: dip - 0.35, roll: side * 0.4)
            }
        }
        // Arms (hostile humanoids and the trader)
        if has(d, ["arm"]) {
            let asz = part(d, ["arm"])?.size ?? SIMD3(0.16, 0.55, 0.18)
            for side in [-1.0, 1.0] as [Float] {
                let px = side * (bodySize.x * 0.5 + asz.x * 0.5)
                let raise: Float = windup > 0 ? -1.3 : (sin(walkPhase) * 0.45 * side)
                add(SIMD3(px, bodyY + bodySize.y * 0.22 - asz.y * 0.25, -bodySize.z * 0.1), SIMD3(asz.x, asz.y, asz.z), d.key == "tinkerfolk" ? sec : shadow.mixed(main, 0.4),
                    pivot: SIMD3(px, bodyY + bodySize.y * 0.42, -bodySize.z * 0.1), pitch: raise + (side > 0 ? -0.15 : 0.05))
            }
        }
        // Glow sac on the back (Lanternfly)
        if has(d, ["glow_sac"]) {
            let gs = part(d, ["glow_sac"])?.size ?? SIMD3(0.3, 0.26, 0.3)
            add(SIMD3(0, bodyY + 0.02, bodySize.z * 0.5 + gs.z * 0.35), gs, hi)
        }
        // Root spikes (Rootwarden)
        if has(d, ["root_spike"]) {
            let rs = part(d, ["root_spike"])?.size ?? SIMD3(0.2, 0.4, 0.2)
            for i in 0..<4 {
                let side: Float = i % 2 == 0 ? -1 : 1
                let back: Float = i < 2 ? -1 : 1
                add(SIMD3(side * (bodySize.x * 0.55), bodyY - bodySize.y * 0.1, back * bodySize.z * 0.3), rs, sec, pitch: back * 0.5, roll: side * 0.7)
            }
        }
        // Fish fins
        if d.category == "fish" {
            add(SIMD3(0, bodyY + bodySize.y * 0.5 + 0.1, 0.05), SIMD3(0.05, 0.24, bodySize.z * 0.45), hi, roll: sin(walkPhase * 2) * 0.25)
        }
        return m
    }
}
