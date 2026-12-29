import SwiftUI
import MetalKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import simd
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// MARK: - Helpers

public extension Color {
    init(lf c: LFColor) {
        self.init(.sRGB, red: Double(max(0, min(1, c.r))), green: Double(max(0, min(1, c.g))), blue: Double(max(0, min(1, c.b))), opacity: Double(max(0, min(1, c.a))))
    }
}

/// Cached 16x16 icons cut from the shared atlas (LFTexTextures) for SwiftUI.
public final class LFIconCache {
    public static let shared = LFIconCache()
    private var cache: [String: CGImage] = [:]
    public func icon(_ key: String) -> CGImage? {
        if let c = cache[key] { return c }
        let tex = LFTextures.shared
        let tile = tex.itemTile[key] ?? tex.sideTile[key] ?? tex.topTile[key] ?? 0
        let col = tile % LFTextures.columns
        let row = tile / LFTextures.columns
        var bytes = [UInt8](repeating: 0, count: 16 * 16 * 4)
        tex.rgba.withUnsafeBufferPointer { src in
            for y in 0..<16 {
                for x in 0..<16 {
                    let s = ((row * 16 + y) * LFTextures.width + col * 16 + x) * 4
                    let d = (y * 16 + x) * 4
                    bytes[d] = src[s]; bytes[d + 1] = src[s + 1]; bytes[d + 2] = src[s + 2]; bytes[d + 3] = src[s + 3]
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        guard let img = CGImage(width: 16, height: 16, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 64, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        cache[key] = img
        return img
    }
}

public struct LFIcon: View {
    let key: String
    public init(key: String) { self.key = key }
    public var body: some View {
        if let cg = LFIconCache.shared.icon(key) {
            Image(decorative: cg, scale: 1).interpolation(.none).resizable()
        } else {
            Rectangle().fill(Color.gray.opacity(0.4))
        }
    }
}

/// Pixel face of the player avatar, used on the title, in the avatar editor and on the hotbar.
public struct LFAvatarPortrait: View {
    let resolved: LFResolvedAvatar
    public init(_ resolved: LFResolvedAvatar) { self.resolved = resolved }
    public var body: some View {
        Canvas { ctx, size in
            let w = size.width; let h = size.height
            func r(_ x: CGFloat, _ y: CGFloat, _ rw: CGFloat, _ rh: CGFloat, _ c: Color) {
                ctx.fill(Path(CGRect(x: x * w, y: y * h, width: rw * w, height: rh * h)), with: .color(c))
            }
            let skin = Color(lf: resolved.skin)
            let dark = Color(red: 0.1, green: 0.08, blue: 0.08)
            let hair = Color(lf: resolved.hair)
            let shirt = Color(lf: resolved.shirt)
            // Shoulders and neck
            r(0, 0.82, 1, 0.18, shirt)
            r(0.38, 0.72, 0.24, 0.14, Color(lf: resolved.skin.scaled(0.88)))
            // Head
            r(0.2, 0.2, 0.6, 0.6, skin)
            r(0.16, 0.24, 0.04, 0.14, Color(lf: resolved.skin.scaled(0.9)))
            r(0.8, 0.24, 0.04, 0.14, Color(lf: resolved.skin.scaled(0.9)))
            // Hair
            switch resolved.hairStyle {
            case 0:
                r(0.16, 0.12, 0.68, 0.17, hair); r(0.16, 0.24, 0.08, 0.3, hair); r(0.76, 0.24, 0.08, 0.3, hair)
            case 1:
                r(0.16, 0.12, 0.68, 0.17, hair); r(0.12, 0.22, 0.1, 0.68, hair); r(0.78, 0.22, 0.1, 0.68, hair)
            case 2:
                r(0.16, 0.14, 0.68, 0.15, hair); r(0.36, 0.0, 0.28, 0.18, hair); r(0.16, 0.24, 0.07, 0.2, hair); r(0.77, 0.24, 0.07, 0.2, hair)
            case 3:
                r(0.16, 0.18, 0.68, 0.12, hair)
                ctx.fill(Path { p in
                    p.move(to: CGPoint(x: 0.2 * w, y: 0.2 * h)); p.addLine(to: CGPoint(x: 0.3 * w, y: 0.02 * h)); p.addLine(to: CGPoint(x: 0.4 * w, y: 0.2 * h))
                    p.move(to: CGPoint(x: 0.4 * w, y: 0.18 * h)); p.addLine(to: CGPoint(x: 0.52 * w, y: 0.0)); p.addLine(to: CGPoint(x: 0.62 * w, y: 0.18 * h))
                    p.move(to: CGPoint(x: 0.6 * w, y: 0.2 * h)); p.addLine(to: CGPoint(x: 0.72 * w, y: 0.03 * h)); p.addLine(to: CGPoint(x: 0.82 * w, y: 0.2 * h))
                }, with: .color(hair))
            case 4:
                r(0.14, 0.1, 0.72, 0.18, hair); r(0.1, 0.26, 0.8, 0.06, Color(lf: resolved.hair.scaled(0.8)))
            default:
                r(0.2, 0.3, 0.04, 0.12, hair); r(0.76, 0.3, 0.04, 0.12, hair)
            }
            // Eyes and mouth
            r(0.32, 0.46, 0.09, 0.08, dark); r(0.59, 0.46, 0.09, 0.08, dark)
            r(0.42, 0.66, 0.16, 0.035, Color(red: 0.45, green: 0.25, blue: 0.25))
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.35), lineWidth: 1))
    }
}

// MARK: - Metal view with look / click input

#if os(iOS)
final class LFLookMTKView: MTKView {
    weak var model: LFAppModel?
    private var lastTouch: [ObjectIdentifier: CGPoint] = [:]

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { lastTouch[ObjectIdentifier(t)] = t.location(in: self) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            let id = ObjectIdentifier(t)
            if let prev = lastTouch[id] {
                let d = CGPoint(x: p.x - prev.x, y: p.y - prev.y)
                Task { @MainActor in self.model?.look(dx: Float(d.x), dy: Float(d.y)) }
            }
            lastTouch[id] = p
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { lastTouch.removeValue(forKey: ObjectIdentifier(t)) }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { lastTouch.removeValue(forKey: ObjectIdentifier(t)) }
    }
}

struct LFWorldView: UIViewRepresentable {
    let model: LFAppModel
    let renderer: LFRenderer?

    func makeUIView(context: Context) -> LFLookMTKView {
        let v = LFLookMTKView(frame: .zero, device: renderer?.device)
        v.model = model
        v.delegate = renderer
        v.colorPixelFormat = .bgra8Unorm_srgb
        v.depthStencilPixelFormat = .depth32Float
        v.clearColor = MTLClearColor(red: 0.35, green: 0.6, blue: 0.85, alpha: 1)
        v.preferredFramesPerSecond = 60
        v.isMultipleTouchEnabled = true
        v.framebufferOnly = false
        v.autoResizeDrawable = true
        v.isPaused = false
        return v
    }
    func updateUIView(_ view: LFLookMTKView, context: Context) {}
}
#else
final class LFMacMTKView: MTKView {
    weak var model: LFAppModel?

    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        Task { @MainActor in self.model?.mouseAttack = true }
    }
    override func mouseUp(with event: NSEvent) {
        Task { @MainActor in self.model?.mouseAttack = false }
    }
    override func mouseDragged(with event: NSEvent) {
        Task { @MainActor in self.model?.look(dx: Float(event.deltaX), dy: Float(event.deltaY)) }
    }
    override func rightMouseDown(with event: NSEvent) {
        Task { @MainActor in self.model?.placeTapped() }
    }
    override func scrollWheel(with event: NSEvent) {
        guard abs(event.scrollingDeltaY) > 1 else { return }
        Task { @MainActor in
            guard let g = self.model?.game else { return }
            let step = event.scrollingDeltaY > 0 ? -1 : 1
            self.model?.selectHotbar((g.hotbarIndex + step + 7) % 7)
        }
    }
}

struct LFWorldView: NSViewRepresentable {
    let model: LFAppModel
    let renderer: LFRenderer?

    func makeNSView(context: Context) -> LFMacMTKView {
        let v = LFMacMTKView(frame: .zero, device: renderer?.device)
        v.model = model
        v.delegate = renderer
        v.colorPixelFormat = .bgra8Unorm_srgb
        v.depthStencilPixelFormat = .depth32Float
        v.clearColor = MTLClearColor(red: 0.35, green: 0.6, blue: 0.85, alpha: 1)
        v.preferredFramesPerSecond = 60
        v.framebufferOnly = false
        v.autoResizeDrawable = true
        v.isPaused = false
        return v
    }
    func updateNSView(_ view: LFMacMTKView, context: Context) {}
}
#endif

// MARK: - Root, title, game screen

public struct LFGameRootView: View {
    @ObservedObject var model: LFAppModel
    public init(model: LFAppModel) { self.model = model }

    public var body: some View {
        ZStack {
            if model.screen == .title {
                LFTitleView(model: model)
            } else {
                LFGameView(model: model)
            }
        }
        .background(Color.black)
        .environment(\.lfTextScale, CGFloat(model.settings.textScale))
        .onAppear { model.start() }
    }
}

/// Original carved-wood title board: pixel-art letters cut into a plank board (same art as Godot).
struct LFTitleBoard: View {
    static let glyphs: [Character: [String]] = [
        "L": ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
        "A": [".XXX.", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
        "N": ["X...X", "XX..X", "X.X.X", "X.X.X", "X..XX", "X...X", "X...X"],
        "T": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "..X.."],
        "E": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "XXXXX"],
        "R": ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
        "F": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "X...."],
    ]

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 660.0
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: Color) {
                ctx.fill(Path(CGRect(x: x * s, y: y * s, width: w * s, height: h * s)), with: .color(c))
            }
            rect(0, 0, 660, 150, Color(red: 0.17, green: 0.10, blue: 0.05))
            rect(4, 4, 652, 142, Color(red: 0.45, green: 0.29, blue: 0.15))
            for row in 0..<4 {
                let y = 8 + CGFloat(row) * 134.0 / 4.0
                rect(4, y, 652, 2, Color(red: 0.30, green: 0.19, blue: 0.10))
                rect(4, y + 2, 652, 2, Color(red: 0.55, green: 0.37, blue: 0.20))
            }
            // Wood grain streaks with the same seed as the Godot title board.
            var st: UInt64 = 77
            func rnd() -> CGFloat {
                st = st &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(st >> 40) / CGFloat(1 << 24)
            }
            for _ in 0..<26 {
                let gx = 12 + rnd() * (660 - 72)
                let gy = 10 + rnd() * 128
                rect(gx, gy, 18 + rnd() * 32, 2, Color(red: 0.38, green: 0.24, blue: 0.12).opacity(0.6))
            }
            let word = Array("LANTERNFALL")
            let px: CGFloat = 9
            let letterW = 5 * px + px * 1.2
            let total = letterW * CGFloat(word.count) - px * 1.2
            let x0 = (660 - total) / 2
            let y0 = (150 - 7 * px) / 2
            for (li, ch) in word.enumerated() {
                guard let rows = LFTitleBoard.glyphs[ch] else { continue }
                for (ry, line) in rows.enumerated() {
                    for (cx, c) in line.enumerated() where c == "X" {
                        let rx = x0 + CGFloat(li) * letterW + CGFloat(cx) * px
                        let ry2 = y0 + CGFloat(ry) * px
                        rect(rx, ry2 + 3, px, px, Color(red: 0.16, green: 0.09, blue: 0.04))
                        rect(rx, ry2, px, px, Color(red: 0.87, green: 0.68, blue: 0.37))
                        rect(rx, ry2, px, 2.5, Color(red: 0.97, green: 0.86, blue: 0.62))
                        rect(rx, ry2 + px - 2, px, 2, Color(red: 0.64, green: 0.43, blue: 0.21))
                    }
                }
            }
        }
        .aspectRatio(660.0 / 150.0, contentMode: .fit)
    }
}

struct LFTitleMenuButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).lfFont(10).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 0, x: 1, y: 1)
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(Color(red: 0.42, green: 0.42, blue: 0.42).opacity(0.92))
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.08, green: 0.08, blue: 0.08), lineWidth: 3))
        }.buttonStyle(.plain)
    }
}

public struct LFTitleView: View {
    @ObservedObject var model: LFAppModel
    private let data = LFData.shared
    @State private var sub: String? = nil

    public init(model: LFAppModel) { self.model = model }

    public var body: some View {
        ZStack {
            // Slowly turning world behind the board (same as the Godot title screen).
            if let r = model.renderer, model.titleGame != nil {
                LFWorldView(model: model, renderer: r).ignoresSafeArea()
            } else {
                LinearGradient(colors: [Color(lf: data.biomes[0].fogDay), Color(lf: data.biomes[6].colour).opacity(0.8), Color(red: 0.05, green: 0.08, blue: 0.1)],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
            Color.black.opacity(0.16).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 12) {
                    LFTitleBoard()
                        .frame(maxWidth: 620)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(red: 0.17, green: 0.10, blue: 0.05), lineWidth: 4))
                    Text("A lantern-lit voxel adventure")
                        .lfFont(8)
                        .foregroundStyle(Color(red: 0.95, green: 0.86, blue: 0.66))
                    VStack(spacing: 10) {
                        LFTitleMenuButton(title: "Play") {
                            model.playClick()
                            if model.hasSave { model.continueGame() } else { model.newGame() }
                        }
                        LFTitleMenuButton(title: "Multiplayer") { model.playClick(); sub = sub == "multiplayer" ? nil : "multiplayer" }
                        LFTitleMenuButton(title: "Character") { model.playClick(); sub = sub == "character" ? nil : "character" }
                        LFTitleMenuButton(title: "Settings") { model.playClick(); sub = sub == "settings" ? nil : "settings" }
                        LFTitleMenuButton(title: "Quit") { model.playClick(); model.quitApp() }
                    }.frame(maxWidth: 340)
                    if sub == "multiplayer" {
                        Text("Online play and split-screen co-op are not ready in this build.\nThis build is single-player only: your world saves on this device.")
                            .lfFont(8).foregroundStyle(.white).multilineTextAlignment(.center)
                            .padding(14).frame(maxWidth: 460)
                            .background(Color(red: 0.25, green: 0.17, blue: 0.10).opacity(0.95))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.07, green: 0.045, blue: 0.03), lineWidth: 3))
                    }
                    if sub == "character" {
                        VStack(spacing: 10) {
                            HStack(spacing: 14) {
                                LFAvatarPortrait(model.avatar.resolve()).frame(width: 76, height: 76)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Your explorer").lfFont(10).foregroundStyle(.white)
                                    Text(LFAvatar.hairStyleNames[model.avatar.resolve().hairStyle] + " hair").lfFont(7).foregroundStyle(.white.opacity(0.85))
                                }
                            }
                            LFAvatarEditor(model: model, onDone: { sub = nil }).frame(maxWidth: 520)
                        }
                        .padding(14)
                        .background(Color(red: 0.14, green: 0.10, blue: 0.07).opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.07, green: 0.045, blue: 0.03), lineWidth: 3))
                    }
                    if sub == "settings" {
                        LFSettingsForm(model: model)
                            .padding(14).frame(maxWidth: 460)
                        .background(Color(red: 0.25, green: 0.17, blue: 0.10).opacity(0.95))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.07, green: 0.045, blue: 0.03), lineWidth: 3))
                    }
                    Text("\(data.blocks.count) blocks · \(data.items.count) items · \(data.recipes.count) recipes · \(data.mobs.count) mobs · \(data.biomes.count) biomes")
                        .lfFont(6).foregroundStyle(.white.opacity(0.9)).multilineTextAlignment(.center)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.4)).clipShape(Capsule())
                    Text(model.keysHelp).lfFont(6).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.35)).clipShape(Capsule())
                }.padding(24).frame(maxWidth: .infinity)
            }
        }
    }
}

struct LFBigButton: View {
    let title: String
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).lfFont(9).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 0, x: 1, y: 1).frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(color).clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).stroke(.white.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

public struct LFGameView: View {
    @ObservedObject var model: LFAppModel
    public init(model: LFAppModel) { self.model = model }

    public var body: some View {
        ZStack {
            if let r = model.renderer {
                LFWorldView(model: model, renderer: r).ignoresSafeArea()
            } else {
                Color.black
                Text(model.rendererError ?? "Loading Metal…").foregroundStyle(.white)
            }
            if model.panel == .none && model.game?.dead != true {
                LFHudLayer(model: model)
            }
            if let g = model.game, g.dead {
                LFDeathOverlay(model: model)
            } else if model.panel != .none {
                LFOverlayPanel(model: model)
            }
        }
        .onChange(of: model.screen) { _, _ in }
    }
}

// MARK: - HUD

struct LFHudLayer: View {
    @ObservedObject var model: LFAppModel

    var body: some View {
        let _ = model.refresh
        GeometryReader { geo in
            if let g = model.game {
                ZStack {
                    // Top left: round health ring with stamina arc, lantern food meter, day and biome
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .center, spacing: 10) {
                            LFVitalDial(health: g.health, hunger: g.hunger, stamina: g.stamina)
                            if g.air < LFGame.drownSeconds - 0.05 && g.air < LFGame.drownSeconds {
                                // Air bubbles appear only when the player is underwater or low on air.
                                HStack(spacing: 2) {
                                    ForEach(0..<5, id: \.self) { i in
                                        Circle().fill(Color.cyan.opacity(g.air / LFGame.drownSeconds > Float(i) / 5.0 ? 0.9 : 0.18))
                                            .frame(width: 9, height: 9)
                                    }
                                }
                            }
                        }
                        HStack(spacing: 6) {
                            Text("Day \(g.day)  \(g.clockText)").lfFont(7).foregroundStyle(.white)
                            Text(g.currentBiome.name).lfFont(7).foregroundStyle(.white.opacity(0.9))
                        }
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.35)).clipShape(Capsule())
                        if !g.realmName.isEmpty {
                            Text("Realm: " + g.realmName).lfFont(7)
                                .foregroundStyle(Color(red: 0.98, green: 0.86, blue: 0.55))
                                .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.45)).clipShape(Capsule())
                        }
                        if !g.effects.isEmpty {
                            Text(g.effects.map { "\($0.key) \(Int($0.value))s" }.sorted().joined(separator: " · "))
                                .lfFont(6).foregroundStyle(.yellow).padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.35)).clipShape(Capsule())
                        }
                        Text("Swift/Metal · \(Int(model.renderer?.fps ?? 0)) fps · chunks \(model.renderer?.visibleChunks ?? 0) · \(g.selectedStack.isEmpty ? "" : LFData.shared.name(g.selectedKey))")
                            .lfFont(6).foregroundStyle(.white.opacity(0.7))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(10)

                    // Top-right buttons
                    HStack(spacing: 8) {
                        LFMiniButton(title: "Bag") { model.togglePanel(.inventory) }
                        LFMiniButton(title: "Craft") { model.togglePanel(.craft) }
                        LFMiniButton(title: "Trade") { model.togglePanel(.trade) }
                        LFMiniButton(title: "Avatar") { model.togglePanel(.avatar) }
                        LFMiniButton(title: "Pause") { model.togglePanel(.pause) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(10)

                    // Boss health bar: name and health of the nearest boss within 48 blocks.
                    if let boss = g.activeBoss {
                        VStack(spacing: 4) {
                            Text(boss.def.name.uppercased()).lfFont(8).foregroundStyle(.white)
                                .shadow(color: .black.opacity(0.8), radius: 0, x: 1, y: 1)
                            ZStack(alignment: .leading) {
                                Rectangle().fill(Color.black.opacity(0.65))
                                Rectangle().fill(Color(red: 0.80, green: 0.18, blue: 0.16))
                                    .frame(width: 240 * CGFloat(min(1, max(0, boss.health / Float(max(1, boss.def.health))))))
                            }
                            .frame(width: 240, height: 10)
                            .overlay(Rectangle().stroke(Color.black.opacity(0.85), lineWidth: 2))
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.black.opacity(0.3)).clipShape(RoundedRectangle(cornerRadius: 4))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 10)
                    }

                    // Crosshair
                    Text("+").lfFont(12).foregroundStyle(.white.opacity(0.85))
                        .shadow(radius: 1)

                    // Target label
                    if let hit = g.target {
                        VStack {
                            let key = LFData.shared.blockKey(hit.id)
                            Text(LFData.shared.name(key) + (g.mineProgress > 0 ? String(format: "  %d%%", Int(g.mineProgress * 100)) : ""))
                                .lfFont(7).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 4)
                                .background(.black.opacity(0.45)).clipShape(Capsule()).padding(.top, 46)
                            Spacer()
                        }
                    }

                    // Toast messages and hotbar (bottom)
                    VStack(spacing: 6) {
                        ForEach(Array(g.toasts.enumerated()), id: \.offset) { _, t in
                            Text(t.text).lfFont(7).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 4)
                                .background(.black.opacity(0.5)).clipShape(Capsule())
                        }
                        // Curved quick belt: 7 slots, the two end slots sit lower than the centre.
                        HStack(alignment: .bottom, spacing: 3) {
                            LFAvatarPortrait(g.avatar.resolve()).frame(width: 46, height: 46)
                            ForEach(0..<7, id: \.self) { i in
                                LFHotbarSlot(stack: g.hotbarSlots[i], selected: g.hotbarIndex == i) { model.selectHotbar(i) }
                                    .offset(y: CGFloat(abs(i - 3) * abs(i - 3)) * 0.8)
                            }
                        }.padding(6).background(.black.opacity(0.4)).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 12)

                    // Touch controls (iOS only)
                    #if os(iOS)
                    LFJoystick { v in model.moveVector = v }
                        .frame(width: 130, height: 130)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(.leading, 18).padding(.bottom, 92)
                    LFTouchButtons(model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(.trailing, 14).padding(.bottom, 92)
                    #endif
                }
            }
        }
    }
}

/// Tinkerfolk barter panel: three jobs, each with its own trades (same tables as Godot `GState.TRADES`).
struct LFTradePanel: View {
    @ObservedObject var model: LFAppModel
    var body: some View {
        let _ = model.refresh
        VStack(spacing: 8) {
            LFPanelHeader(title: "Tinkerfolk trades · talk to a villager or press T") { model.panel = .none }
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(LFGame.tradeJobs, id: \.self) { job in
                        Text(LFGame.tradeJobNames[job] ?? job).lfFont(9)
                            .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.64)).padding(.top, 4)
                        ForEach(Array((LFGame.trades[job] ?? []).enumerated()), id: \.offset) { _, t in
                            let have = model.game?.count(t.give) ?? 0
                            Button {
                                model.trade(t)
                            } label: {
                                Text("Give \(t.giveN) \(LFData.shared.name(t.give))  ->  get \(t.getN) \(LFData.shared.name(t.get))   (you have \(have))")
                                    .lfFont(7).frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10).padding(.vertical, 7)
                                    .background(Color(red: 0.24, green: 0.17, blue: 0.11).opacity(have >= t.giveN ? 0.95 : 0.45))
                                    .foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 6))
                            }.buttonStyle(.plain).disabled(have < t.giveN)
                        }
                    }
                }
            }
        }
        .padding(16).frame(maxWidth: 760, maxHeight: 560)
        .background(Color(red: 0.36, green: 0.25, blue: 0.15)).clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(red: 0.22, green: 0.15, blue: 0.09), lineWidth: 4))
    }
}

/// Original top-left vital dial: a round health ring, an outer stamina arc and a lantern-shaped
/// food meter that fills from the bottom (same layout as Godot `GUI.VitalDial`).
struct LFVitalDial: View {
    let health: Float
    let hunger: Float
    let stamina: Float

    var body: some View {
        let hp = CGFloat(min(1, max(0, health / LFGame.maxHealth)))
        let st = CGFloat(min(1, max(0, stamina / LFGame.maxStamina)))
        let hg = CGFloat(min(1, max(0, hunger / LFGame.maxHunger)))
        HStack(alignment: .center, spacing: 8) {
            ZStack {
                Circle().stroke(Color.black.opacity(0.55), lineWidth: 8).frame(width: 40, height: 40)
                Circle().trim(from: 0, to: hp).stroke(Color(red: 0.88, green: 0.24, blue: 0.24), lineWidth: 7)
                    .rotationEffect(.degrees(-90)).frame(width: 40, height: 40)
                Circle().stroke(Color.black.opacity(0.35), lineWidth: 2).frame(width: 51, height: 51)
                Circle().trim(from: 0, to: st).stroke(Color(red: 0.58, green: 0.88, blue: 0.20), lineWidth: 3.5)
                    .rotationEffect(.degrees(108)).frame(width: 51, height: 51)
                Text("♥").font(.system(size: 17)).foregroundStyle(Color(red: 0.95, green: 0.32, blue: 0.32))
            }.frame(width: 56, height: 56)
            // Lantern food meter.
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2).fill(Color.black.opacity(0.65)).frame(width: 18, height: 26)
                RoundedRectangle(cornerRadius: 2).fill(Color(red: 0.98, green: 0.74, blue: 0.28))
                    .frame(width: 14, height: max(1, 22 * hg)).offset(y: -2)
                VStack(spacing: 0) {
                    Capsule().fill(Color(red: 0.85, green: 0.72, blue: 0.35)).frame(width: 11, height: 5)
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 0.26, green: 0.19, blue: 0.10)).frame(width: 22, height: 4)
                    Spacer()
                    RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 0.26, green: 0.19, blue: 0.10)).frame(width: 24, height: 4)
                }.frame(width: 24, height: 36)
            }.frame(width: 24, height: 36)
        }
    }
}

struct LFStatBar: View {
    let label: String
    let value: Float
    let max: Float
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Text(label).lfFont(6).foregroundStyle(.white).frame(width: 52, alignment: .leading)
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.4))
                Capsule().fill(color).frame(width: 110 * CGFloat(min(1, Swift.max(0, value / max))))
            }.frame(width: 110, height: 9)
            Text("\(Int(value))").lfFont(6).foregroundStyle(.white)
        }.padding(.horizontal, 6).padding(.vertical, 2).background(.black.opacity(0.3)).clipShape(Capsule())
    }
}

struct LFHotbarSlot: View {
    let stack: LFStack
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 6).fill(.black.opacity(0.45))
                if !stack.isEmpty {
                    LFIcon(key: stack.key).padding(5)
                    if stack.count > 1 {
                        Text("\(stack.count)").lfFont(7).foregroundStyle(.white).padding(1)
                            .background(.black.opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: 3)).padding(2)
                    }
                }
            }
            .frame(width: 42, height: 42)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected ? Color.yellow : Color.white.opacity(0.25), lineWidth: selected ? 2.5 : 1))
        }.buttonStyle(.plain)
    }
}

struct LFJoystick: View {
    let onChange: (SIMD2<Float>) -> Void
    @State private var offset = CGSize.zero
    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.3)).overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 2))
            Circle().fill(.white.opacity(0.55)).frame(width: 52, height: 52).offset(offset)
        }
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { v in
            let limit: CGFloat = 40
            var dx = v.translation.width; var dy = v.translation.height
            let len = sqrt(dx * dx + dy * dy)
            if len > limit { dx = dx / len * limit; dy = dy / len * limit }
            offset = CGSize(width: dx, height: dy)
            onChange(SIMD2(Float(dx / limit), Float(-dy / limit)))
        }.onEnded { _ in
            offset = .zero
            onChange(.zero)
        })
    }
}

#if os(iOS)
struct LFTouchButtons: View {
    @ObservedObject var model: LFAppModel
    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            HStack(spacing: 10) {
                LFHoldButton(title: "Mine", active: model.attackTouch) { down in model.attackTouch = down }
                LFHoldButton(title: "Jump", active: model.jumpTouch) { down in model.jumpTouch = down }
            }
            HStack(spacing: 10) {
                LFToggleButton(title: "Sneak", active: model.sneakTouch) { model.sneakTouch.toggle() }
                LFToggleButton(title: "Sprint", active: model.sprintTouch) { model.sprintTouch.toggle() }
                Button(action: { model.placeTapped() }) {
                    Text("Place").lfFont(7).foregroundStyle(.white).frame(width: 60, height: 60)
                        .background(.black.opacity(0.45)).clipShape(Circle()).overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1.5))
                }.buttonStyle(.plain)
            }
        }
    }
}

struct LFHoldButton: View {
    let title: String
    let active: Bool
    let onChange: (Bool) -> Void
    var body: some View {
        Text(title).lfFont(7).foregroundStyle(.white).frame(width: 68, height: 68)
            .background(active ? Color.white.opacity(0.35) : Color.black.opacity(0.45)).clipShape(Circle())
            .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1.5))
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in onChange(true) }.onEnded { _ in onChange(false) })
    }
}

struct LFToggleButton: View {
    let title: String
    let active: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).lfFont(7).foregroundStyle(.white).frame(width: 60, height: 60)
                .background(active ? Color.yellow.opacity(0.45) : Color.black.opacity(0.45)).clipShape(Circle())
                .overlay(Circle().stroke(active ? Color.yellow : Color.white.opacity(0.4), lineWidth: 1.5))
        }.buttonStyle(.plain)
    }
}
#endif

struct LFDeathOverlay: View {
    @ObservedObject var model: LFAppModel
    var body: some View {
        ZStack {
            Color.red.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("You fell").lfFont(16).foregroundStyle(.white)
                Text("The world keeps your bag. Respawn at the start point.").lfFont(7).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
                LFBigButton(title: "Respawn", color: .red) { model.respawn() }.frame(maxWidth: 240)
            }.padding(24).background(.black.opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }
}

// MARK: - Panels

struct LFOverlayPanel: View {
    @ObservedObject var model: LFAppModel
    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { model.panel = .none }
            Group {
                switch model.panel {
                case .inventory: LFInventoryPanel(model: model)
                case .craft: LFCraftPanel(model: model)
                case .trade: LFTradePanel(model: model)
                case .avatar: LFAvatarEditor(model: model, onDone: { model.panel = .none })
                case .pause: LFPausePanel(model: model)
                case .settings: LFSettingsOverlay(model: model)
                case .none: EmptyView()
                }
            }
            .padding(14)
            .background(Color(red: 0.1, green: 0.12, blue: 0.15).opacity(0.96))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.2), lineWidth: 1))
            .frame(maxWidth: 720, maxHeight: 620)
            .padding(18)
        }
    }
}

struct LFPanelHeader: View {
    let title: String
    let onClose: () -> Void
    var body: some View {
        HStack {
            Text(title).lfFont(11).foregroundStyle(.white)
            Spacer()
            Button(action: onClose) { Text("Close").lfFont(7).foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 6).background(.white.opacity(0.18)).clipShape(Capsule()) }.buttonStyle(.plain)
        }
    }
}

struct LFInventoryPanel: View {
    @ObservedObject var model: LFAppModel
    var body: some View {
        let _ = model.refresh
        if let g = model.game {
            VStack(spacing: 10) {
                LFPanelHeader(title: "Satchel · bag \(g.bagSlots.filter { !$0.isEmpty }.count)/30 · belt \(g.hotbarSlots.filter { !$0.isEmpty }.count)/7") { model.panel = .none }
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Bag (6 x 5)").lfFont(7).foregroundStyle(.white.opacity(0.85))
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 5) {
                            ForEach(0..<30, id: \.self) { i in
                                LFPanelSlot(stack: g.slots[i], selected: model.invSelection == i, marked: model.invSelection == i) { model.tapSlot(i) }
                            }
                        }
                        Text("Quick belt (7)").lfFont(7).foregroundStyle(.white.opacity(0.85))
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                            ForEach(30..<37, id: \.self) { i in
                                LFPanelSlot(stack: g.slots[i], selected: g.hotbarIndex == i - 30, marked: model.invSelection == i) { model.tapSlot(i) }
                            }
                        }
                    }
                }
                let infoKey: String = {
                    if let s = model.invSelection, !g.slots[s].isEmpty { return g.slots[s].key }
                    return g.selectedKey
                }()
                if !infoKey.isEmpty, let e = LFData.shared.item(infoKey) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.name + " · " + e.category + (e.tier.map { " · tier \($0)" } ?? "")).lfFont(8).foregroundStyle(.white)
                        Text(e.use).lfFont(7).foregroundStyle(.white.opacity(0.85))
                        Text(e.obtain).lfFont(6).foregroundStyle(.white.opacity(0.6))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                } else if !infoKey.isEmpty, let b = LFData.shared.block(infoKey) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.name + " · " + b.category + " block · hardness \(String(format: "%.1f", b.hardness)) · tool: \(b.tool)").lfFont(8).foregroundStyle(.white)
                        Text(b.use).lfFont(7).foregroundStyle(.white.opacity(0.85))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 10) {
                    Button(action: { _ = model.game?.useSelected(); model.refresh &+= 1 }) {
                        Text("Use / Eat / Drink held item").lfFont(7).foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Color(lf: LFData.shared.biomes[5].colour)).clipShape(Capsule())
                    }.buttonStyle(.plain)
                    if let s = model.invSelection {
                        Button(action: { model.invSelection = nil; model.refresh &+= 1 }) {
                            Text("Clear pick").lfFont(7).foregroundStyle(.white.opacity(0.8)).padding(.horizontal, 10).padding(.vertical, 8).background(.white.opacity(0.15)).clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                    Text("Tap two slots to swap or stack").lfFont(6).foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }
}

struct LFPanelSlot: View {
    let stack: LFStack
    let selected: Bool
    let marked: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 6).fill(marked ? Color.yellow.opacity(0.3) : Color.white.opacity(0.08))
                if !stack.isEmpty {
                    LFIcon(key: stack.key).padding(5)
                    if stack.count > 1 {
                        Text("\(stack.count)").lfFont(7).foregroundStyle(.white).padding(1).background(.black.opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: 3)).padding(2)
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(marked ? Color.yellow : (selected ? Color.white.opacity(0.7) : Color.white.opacity(0.18)), lineWidth: marked ? 2 : 1))
        }.buttonStyle(.plain)
    }
}

struct LFCraftPanel: View {
    @ObservedObject var model: LFAppModel
    var body: some View {
        let _ = model.refresh
        let g = model.game
        let all = LFData.shared.recipes
        let list: [LFRecipe] = {
            guard let g = g else { return [] }
            if model.craftShowAll { return all }
            let keys = Set(g.craftableRecipes().map { $0.id })
            return all.filter { keys.contains($0.id) }
        }()
        VStack(spacing: 8) {
            LFPanelHeader(title: "Craft · \(list.count) of \(all.count) recipes") { model.panel = .none }
            HStack {
                Button(action: { model.craftShowAll.toggle() }) {
                    Text(model.craftShowAll ? "Showing all recipes" : "Showing only recipes you can make now").lfFont(7).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(.white.opacity(0.15)).clipShape(Capsule())
                }.buttonStyle(.plain)
                Spacer()
                Text("Stations are not required to craft (same as the Godot version)").lfFont(6).foregroundStyle(.white.opacity(0.6))
            }
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(list, id: \.id) { r in
                        let can = g?.craftableRecipes().contains(where: { $0.id == r.id }) ?? false
                        HStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.08))
                                LFIcon(key: r.output).padding(4)
                            }.frame(width: 34, height: 34)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(r.count)x \(LFData.shared.name(r.output))").lfFont(7).foregroundStyle(can ? .white : .white.opacity(0.55))
                                Text(r.stationTitle + ": " + r.inputs.map { "\($0.count)x \(LFData.shared.name($0.item))" }.joined(separator: ", "))
                                    .lfFont(6).foregroundStyle(.white.opacity(0.7))
                            }
                            Spacer()
                            Button(action: { if let gg = model.game, gg.craft(r) { model.refresh &+= 1 } }) {
                                Text("Craft").lfFont(7).foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(can ? Color(lf: LFData.shared.biomes[5].colour) : Color.gray.opacity(0.35)).clipShape(Capsule())
                            }.buttonStyle(.plain).disabled(!can)
                        }.padding(.vertical, 2)
                    }
                }
            }
        }
    }
}

public struct LFAvatarEditor: View {
    @ObservedObject var model: LFAppModel
    let onDone: (() -> Void)?

    public init(model: LFAppModel, onDone: (() -> Void)? = nil) { self.model = model; self.onDone = onDone }

    public var body: some View {
        ScrollView { LFAvatarEditorContent(model: model, onDone: onDone) }
    }
}

/// The avatar editor controls without a scroll view (also used for off-screen screenshots).
public struct LFAvatarEditorContent: View {
    @ObservedObject var model: LFAppModel
    let onDone: (() -> Void)?
    private let palette = LFData.shared.avatarPalette

    public init(model: LFAppModel, onDone: (() -> Void)? = nil) { self.model = model; self.onDone = onDone }

    public var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                LFAvatarPortrait(model.avatar.resolve()).frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Avatar Editor").lfFont(12).foregroundStyle(.white)
                    Text("Hair style: \(LFAvatar.hairStyleNames[min(model.avatar.hairStyle, LFAvatar.hairStyleNames.count - 1)])")
                        .lfFont(7).foregroundStyle(.white.opacity(0.9))
                    Text("Hair colour: \(palette.hair[min(model.avatar.hair, palette.hair.count - 1)].name) · Skin: \(palette.skin[min(model.avatar.skin, palette.skin.count - 1)].name)")
                        .lfFont(7).foregroundStyle(.white.opacity(0.9))
                    Text("Shirt: \(palette.shirt[min(model.avatar.shirt, palette.shirt.count - 1)].name) · Trousers: \(palette.trouser[min(model.avatar.trouser, palette.trouser.count - 1)].name)")
                        .lfFont(7).foregroundStyle(.white.opacity(0.9))
                    Text("All colours come from the shared JSON (dye items and skin-tone entries).").lfFont(6).foregroundStyle(.white.opacity(0.6))
                }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Hair style").lfFont(7).foregroundStyle(.white)
                HStack(spacing: 6) {
                    ForEach(0..<LFAvatar.hairStyleCount, id: \.self) { i in
                        Button(action: { var a = model.avatar; a.hairStyle = i; model.setAvatar(a) }) {
                            Text(LFAvatar.hairStyleNames[i])                                .lfFont(7).foregroundStyle(model.avatar.hairStyle == i ? .black : .white)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(model.avatar.hairStyle == i ? Color.yellow : Color.white.opacity(0.15)).clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            LFColorRow(title: "Hair colour", swatches: palette.hair, selected: model.avatar.hair) { i in var a = model.avatar; a.hair = i; model.setAvatar(a) }
            LFColorRow(title: "Skin colour", swatches: palette.skin, selected: model.avatar.skin) { i in var a = model.avatar; a.skin = i; model.setAvatar(a) }
            LFColorRow(title: "Shirt colour", swatches: palette.shirt, selected: model.avatar.shirt) { i in var a = model.avatar; a.shirt = i; model.setAvatar(a) }
            LFColorRow(title: "Trouser colour", swatches: palette.trouser, selected: model.avatar.trouser) { i in var a = model.avatar; a.trouser = i; model.setAvatar(a) }
            if let done = onDone {
                LFBigButton(title: "Done", color: Color(lf: palette.shirt[0].color).opacity(0.9)) { done() }
            }
        }
    }
}

struct LFColorRow: View {
    let title: String
    let swatches: [LFAvatarPalette.Swatch]
    let selected: Int
    let onPick: (Int) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title + (swatches.indices.contains(selected) ? " · " + swatches[selected].name : "")).lfFont(7).foregroundStyle(.white)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 8), count: 12), alignment: .leading, spacing: 8) {
                ForEach(Array(swatches.enumerated()), id: \.offset) { i, s in
                    Button(action: { onPick(i) }) {
                        Circle().fill(Color(lf: s.color)).frame(width: 30, height: 30)
                            .overlay(Circle().stroke(selected == i ? Color.yellow : Color.white.opacity(0.3), lineWidth: selected == i ? 3 : 1))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

/// Settings controls, same fields as the Godot Settings panel: look sensitivity, field of view,
/// render distance, text size, invert Y, music on/off and music volume.
struct LFSettingsForm: View {
    @ObservedObject var model: LFAppModel

    var body: some View {
        let s = model.settings
        VStack(alignment: .leading, spacing: 12) {
            LFSettingSlider(title: "Look sensitivity", value: Double(s.lookSensitivity), range: 0.0015...0.009, format: "%.4f") { v in
                model.setSettings { $0.lookSensitivity = Float(v) }
            }
            LFSettingSlider(title: "Field of view", value: Double(s.fov), range: 60...110, format: "%.0f") { v in
                model.setSettings { $0.fov = Float(v) }
            }
            LFSettingSlider(title: "Render distance (chunks)", value: Double(s.renderDistance), range: 1...5, step: 1, format: "%.0f") { v in
                model.setSettings { $0.renderDistance = Int(v.rounded()) }
            }
            LFSettingSlider(title: "Text size", value: Double(s.textScale), range: 0.8...1.4, format: "%.2f") { v in
                model.setSettings { $0.textScale = Float(v) }
            }
            LFSettingSlider(title: "Music volume", value: Double(s.musicVolume), range: 0...0.6, format: "%.2f") { v in
                model.setSettings { $0.musicVolume = Float(v) }
            }
            HStack(spacing: 10) {
                LFToggleChip(title: "Invert Y: " + (s.invertY ? "on" : "off"), on: s.invertY) {
                    model.setSettings { $0.invertY.toggle() }
                }
                LFToggleChip(title: "Music: " + (s.musicOn ? "on" : "off"), on: s.musicOn) {
                    model.setSettings { $0.musicOn.toggle() }
                }
            }
            Text("Sounds: step, break, place, hurt and menu click are made in code. Settings save on this device.")
                .lfFont(6).foregroundStyle(.white.opacity(0.7)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LFSettingSlider: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    var step: Double? = nil
    let format: String
    let onChange: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title + " · " + String(format: format, value)).lfFont(7).foregroundStyle(.white)
            if let step = step {
                Slider(value: Binding(get: { value }, set: { onChange($0) }), in: range, step: step)
            } else {
                Slider(value: Binding(get: { value }, set: { onChange($0) }), in: range)
            }
        }
    }
}

struct LFToggleChip: View {
    let title: String
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).lfFont(7).foregroundStyle(on ? .black : .white)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(on ? Color.yellow.opacity(0.9) : Color.white.opacity(0.15)).clipShape(Capsule())
        }.buttonStyle(.plain)
    }
}

/// In-game Settings panel, opened from the pause menu. Close goes back to the pause menu.
struct LFSettingsOverlay: View {
    @ObservedObject var model: LFAppModel

    var body: some View {
        VStack(spacing: 10) {
            LFPanelHeader(title: "Settings") { model.panel = .pause }
            ScrollView { LFSettingsForm(model: model) }
        }
    }
}

struct LFPausePanel: View {
    @ObservedObject var model: LFAppModel
    var body: some View {
        VStack(spacing: 12) {
            LFPanelHeader(title: "Paused") { model.panel = .none }
            if let g = model.game {
                Text("Seed \(g.seed) · Day \(g.day) \(g.clockText) · \(g.currentBiome.name)").lfFont(7).foregroundStyle(.white.opacity(0.85))
                Text("\(g.currentBiome.description)").lfFont(6).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center)
            }
            LFBigButton(title: "Resume", color: Color(lf: LFData.shared.biomes[5].colour)) { model.panel = .none }
            LFBigButton(title: "Settings", color: Color(lf: LFData.shared.biomes[1].colour)) { model.panel = .settings }
            LFBigButton(title: "Save and Quit to Title", color: Color(lf: LFData.shared.biomes[6].colour)) { model.quitToTitle() }
            Text(model.keysHelp).lfFont(6).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
            #if os(iOS)
            Text("Touch: left stick moves. Drag the world to look. Buttons: Mine, Place, Jump, Sprint, Sneak. Top right: Bag, Craft, Avatar, Pause.").lfFont(6).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
            #else
            Text("Mac: drag with the left mouse button to look around, hold it to mine, right click to place.").lfFont(6).foregroundStyle(.white.opacity(0.6)).multilineTextAlignment(.center)
            #endif
        }
    }
}

struct LFMiniButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).lfFont(7).foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 7)
                .background(.black.opacity(0.45)).clipShape(Capsule()).overlay(Capsule().stroke(.white.opacity(0.3), lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

// MARK: - Off-screen shot compositing (HUD and panels over a Metal frame)

/// Draws the SwiftUI HUD or a panel over a Metal frame with ImageRenderer, so a screenshot
/// can show the full screen even when no window is visible (for example while the Mac is locked).
@MainActor
public enum LFShotComposer {
    public static func loadCG(_ path: String) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    public static func compose(world: CGImage, overlay: AnyView, size: CGSize) -> CGImage? {
        let r = ImageRenderer(content: overlay.frame(width: size.width, height: size.height))
        r.scale = 1
        r.isOpaque = false
        guard let layer = r.cgImage else { return nil }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let rect = CGRect(origin: .zero, size: size)
        ctx.draw(world, in: rect)
        ctx.draw(layer, in: rect)
        return ctx.makeImage()
    }

    public static func write(_ image: CGImage, to path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest)
    }
}
