import Foundation
import SwiftUI
import Metal
import MetalKit
import QuartzCore
import simd
#if os(macOS)
import AppKit
#else
import UIKit
#endif

public var lfTraceOn = false
public func lfLog(_ s: String) {
    guard lfTraceOn else { return }
    let path = "/tmp/lf_trace.log"
    if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
    if let h = FileHandle(forWritingAtPath: path) {
        h.seekToEndOfFile(); h.write((s + "\n").data(using: .utf8)!); h.closeFile()
    }
}

public enum LFScreen: Equatable { case title, playing }
public enum LFPanel: Equatable { case none, inventory, craft, avatar, pause, trade, settings }

/// Observable game model for the new Swift/Metal Lanternfall game (same content as the Godot version).
@MainActor
public final class LFAppModel: ObservableObject {
    public static let shared = LFAppModel()

    @Published public var screen: LFScreen = .title
    @Published public var panel: LFPanel = .none
    @Published public var refresh: Int = 0
    @Published public var avatar: LFAvatar = LFAvatar.load()
    @Published public var hasSave: Bool = LFGame.hasSave()
    @Published public var invSelection: Int? = nil
    @Published public var craftShowAll: Bool = false

    public private(set) var game: LFGame?
    /// World shown behind the title board; its camera turns slowly while the title is open.
    public private(set) var titleGame: LFGame?
    public private(set) var renderer: LFRenderer?
    public private(set) var rendererError: String?

    // Input state
    public var moveVector = SIMD2<Float>.zero
    public var jumpTouch = false
    public var sprintTouch = false
    public var sneakTouch = false
    public var attackTouch = false
    public var mouseAttack = false
    private var placePulse = false
    private var keys: Set<UInt16> = []
    /// Player settings (look, field of view, render distance, text size, invert Y, music).
    @Published public var settings: LFSettings = LFSettings.load()

    private var timer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var saveTimer: Float = 0
    private var started = false
    private var keyMonitor: Any?
    private var shotRequested = false
    private var shotDone = false
    private var shotTimer: Float = 0
    /// Launch argument `-lfshot <png path>` captures a frame once the world runs; `-lfexit` quits after it.
    public var shotPath: String?
    public var exitAfterShot = false

    private init() {
        // Start the game loop at launch, not in a view callback, so it runs even while no window is shown.
        LFFont.register()
        startTimer()
        installKeyboard()
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "-lfshot"), idx + 1 < args.count { shotPath = args[idx + 1] }
        exitAfterShot = args.contains("-lfexit")
        if let idx = args.firstIndex(of: "-lfavatar"), idx + 1 < args.count {
            let c = args[idx + 1].split(separator: ",").compactMap { Int($0) }
            if c.count == 5 { avatar = LFAvatar.clamped(LFAvatar(hairStyle: c[0], hair: c[1], skin: c[2], shirt: c[3], trouser: c[4]), LFData.shared.avatarPalette) }
        }
        if args.contains("-lfnew") {
            if let idx = args.firstIndex(of: "-lfseed"), idx + 1 < args.count, let s = Int64(args[idx + 1]) {
                game = LFGame(seed: s, avatar: avatar)
                beginPlaying()
            } else {
                newGame()
            }
            if let idx = args.firstIndex(of: "-lfpose"), idx + 1 < args.count {
                let p = args[idx + 1].split(separator: ",").compactMap { Float($0) }
                if p.count >= 5, let g = game {
                    g.pos = SIMD3(p[0], p[1], p[2]); g.yaw = p[3]; g.pitch = p[4]
                    g.loadArea(center: g.pos, radius: 2)
                }
            }
            if shotPath != nil, let g = game {
                g.avatar = avatar
                let demo: [(String, Float, Float)] = [("puffram", 1.9, -4.2), ("sunfowl", -1.9, -3.4), ("amberhart", 3.8, -7.5)]
                for (key, dx, dz) in demo {
                    if let def = LFData.shared.mob(key) {
                        let m = LFMob(def: def, pos: g.pos + SIMD3(dx, 0, dz))
                        m.state = "idle"; m.stateTimer = 30; m.walkPhase = 1.1
                        g.mobs.append(m)
                    }
                }
            }
        }
    }

    // MARK: Lifecycle

    public func start() {
        guard !started else { return }
        started = true
        ensureRenderer()
        if titleGame == nil {
            let tg = LFGame(seed: 1337, avatar: avatar)
            tg.pitch = -0.05
            titleGame = tg
        }
        if screen == .title { renderer?.game = titleGame }
        applySettings()
        lfLog("start titleWorld=\(titleGame != nil) renderer=\(renderer != nil) err=\(rendererError ?? "none")")
        // The title view is built before the renderer exists: tell it to show the world now.
        objectWillChange.send()
        applyAudioSettings()
    }

    private func ensureRenderer() {
        if renderer == nil {
            if let dev = MTLCreateSystemDefaultDevice(), let r = LFRenderer(device: dev) {
                renderer = r
            } else {
                rendererError = "Metal is not available on this device."
            }
        }
    }

    /// Changes settings from the Settings panel, saves them and applies them to the live game.
    public func setSettings(_ change: (inout LFSettings) -> Void) {
        var s = settings
        change(&s)
        settings = s.clamped()
        settings.save()
        applySettings()
    }

    /// Pushes the saved settings into the renderer, the games and the audio.
    public func applySettings() {
        renderer?.fov = settings.fovRadians
        titleGame?.renderRadius = settings.renderDistance
        game?.renderRadius = settings.renderDistance
        applyAudioSettings()
    }

    /// Starts or stops the code-made music loop and applies its volume.
    public func applyAudioSettings() {
        if settings.musicOn {
            LFAudio.shared.startMusic(volume: settings.musicVolume)
        } else {
            LFAudio.shared.stopMusic()
        }
    }

    public func playClick() {
        LFAudio.shared.play("click")
    }

    public func quitApp() {
        #if os(macOS)
        NSApp.terminate(nil)
        #endif
    }

    /// Builds the proof screenshots: Metal world frame + SwiftUI HUD, and the avatar editor panel.
    private func finishShot() {
        guard let path = shotPath else { return }
        let worldPath = path + ".world.png"
        defer { try? FileManager.default.removeItem(atPath: worldPath) }
        guard let world = LFShotComposer.loadCG(worldPath) else { lfLog("finishShot: no world frame at \(worldPath)"); return }
        let size = CGSize(width: world.width, height: world.height)
        let hud = LFShotComposer.compose(world: world, overlay: AnyView(LFHudLayer(model: self)), size: size)
        lfLog("finishShot hud=\(hud != nil) write=\(hud.map { LFShotComposer.write($0, to: path) } ?? false)")
        let editorView = AnyView(
            ZStack {
                Color.black.opacity(0.6)
                LFAvatarEditorContent(model: self, onDone: nil)
                    .padding(16)
                    .background(Color(red: 0.1, green: 0.12, blue: 0.15).opacity(0.97))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.2), lineWidth: 1))
                    .frame(maxWidth: 720, maxHeight: 560)
                    .padding(18)
            }
        )
        let editor = LFShotComposer.compose(world: world, overlay: editorView, size: size)
        let editorPath = path.replacingOccurrences(of: ".png", with: "_avatar.png")
        lfLog("finishShot editor=\(editor != nil) write=\(editor.map { LFShotComposer.write($0, to: editorPath) } ?? false) -> \(editorPath)")
    }

    private func startTimer() {
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func newGame() {
        playClick()
        lfLog("newGame enter")
        let seed = Int64.random(in: 1000...999_999)
        game = LFGame(seed: seed, avatar: avatar)
        lfLog("LFGame created pos=\(game?.pos ?? .zero) chunks=\(game?.world.chunks.count ?? 0)")
        beginPlaying()
    }

    public func continueGame() {
        playClick()
        guard let g = LFGame.loadSaved() else { hasSave = false; return }
        game = g
        avatar = g.avatar
        beginPlaying()
    }

    private func beginPlaying() {
        ensureRenderer()
        lfLog("beginPlaying renderer=\(renderer != nil) err=\(rendererError ?? "none")")
        renderer?.game = game
        panel = .none
        invSelection = nil
        screen = .playing
        lastTick = CACurrentMediaTime()
        saveTimer = 0
        touchReset()
        applySettings()
        objectWillChange.send()
    }

    private func touchReset() {
        moveVector = .zero; jumpTouch = false; sprintTouch = false; sneakTouch = false; attackTouch = false; mouseAttack = false
    }

    public func saveNow() {
        guard let g = game else { return }
        g.avatar = avatar
        g.save()
        hasSave = LFGame.hasSave()
    }

    public func quitToTitle() {
        saveNow()
        game = nil
        renderer?.game = titleGame
        touchReset()
        panel = .none
        screen = .title
        lastTick = CACurrentMediaTime()
    }

    // MARK: Tick

    private func tick() {
        if refresh < 3 { lfLog("tick refresh=\(refresh) screen=\(screen) game=\(game != nil)") }
        let now = CACurrentMediaTime()
        let dt = Float(min(0.1, max(0, now - lastTick)))
        if screen == .title {
            // Same as the Godot title: the camera turns slowly around the world behind the board.
            if let tg = titleGame {
                tg.yaw += dt * 0.10
                tg.pitch = -0.05
            }
            lastTick = now
            return
        }
        guard screen == .playing, let g = game else { return }
        lastTick = now
        if g.dead {
            panel = .none
            refresh &+= 1
            return
        }
        if panel == .none {
            var input = LFInput()
            var mv = moveVector
            if keys.contains(13) { mv.y += 1 }
            if keys.contains(1) { mv.y -= 1 }
            if keys.contains(2) { mv.x += 1 }
            if keys.contains(0) { mv.x -= 1 }
            if simd_length(mv) > 1 { mv = simd_normalize(mv) }
            input.move = mv
            input.jump = jumpTouch || keys.contains(49)
            input.sneak = sneakTouch || keys.contains(59) || keys.contains(62)
            input.sprint = sprintTouch || keys.contains(56) || keys.contains(60)
            input.attackHeld = attackTouch || mouseAttack || keys.contains(8)
            input.placePressed = placePulse
            placePulse = false
            g.update(dt: dt, input: input)
            if !g.pendingSounds.isEmpty {
                for s in g.pendingSounds { LFAudio.shared.play(s) }
                g.pendingSounds.removeAll()
            }
            saveTimer += dt
            if saveTimer >= 20 { saveTimer = 0; g.save(); hasSave = true }
        } else {
            placePulse = false
        }
        // Screenshot helper for automated runs: LF_SHOT=<png path> captures a frame 2.2 s after the world starts.
        if shotPath != nil, !shotRequested, g.playTime > 2.2 {
            shotRequested = true
            #if os(macOS)
            if let r = renderer {
                let worldPath = shotPath! + ".world.png"
                let ok = r.renderOffscreen(g, width: 1280, height: 800, to: worldPath)
                shotDone = true
                if ok { finishShot() }
                if exitAfterShot { NSApp.terminate(nil) }
            } else {
                shotTimer = 99
            }
            #else
            renderer?.capturePath = shotPath! + ".world.png"
            #endif
        }
        if shotRequested && !shotDone {
            shotTimer += dt
            if renderer?.captured == true || shotTimer > 8 {
                shotDone = true
                finishShot()
                if exitAfterShot {
                    #if os(macOS)
                    NSApp.terminate(nil)
                    #endif
                }
            }
        }
        refresh &+= 1
    }

    // MARK: Input

    public func look(dx: Float, dy: Float) {
        guard screen == .playing, panel == .none, let g = game, !g.dead else { return }
        g.yaw += settings.yawDelta(dx: dx)
        g.pitch = min(max(g.pitch + settings.pitchDelta(dy: dy), -1.45), 1.45)
    }

    public func selectHotbar(_ i: Int) {
        guard let g = game else { return }
        g.hotbarIndex = min(max(i, 0), 6)
        refresh &+= 1
    }

    public func placeTapped() { placePulse = true }

    /// Barks with a Tinkerfolk from the trade panel.
    public func trade(_ t: LFGame.LFTrade) {
        guard let g = game, g.trade(t) else { return }
        refresh &+= 1
    }

    public func togglePanel(_ p: LFPanel) {
        playClick()
        panel = (panel == p) ? .none : p
        invSelection = nil
        mouseAttack = false
        attackTouch = false
        refresh &+= 1
    }

    public func respawn() {
        game?.respawn()
        panel = .none
        refresh &+= 1
    }

    public func setAvatar(_ a: LFAvatar) {
        let clamped = LFAvatar.clamped(a, LFData.shared.avatarPalette)
        avatar = clamped
        clamped.save()
        game?.avatar = clamped
        refresh &+= 1
    }

    public func toggleCamera() {
        guard let g = game else { return }
        g.thirdPerson.toggle()
        refresh &+= 1
    }

    public func tapSlot(_ i: Int) {
        guard let g = game else { return }
        if let a = invSelection {
            g.moveSlot(a, i)
            invSelection = nil
        } else if !g.slots[i].isEmpty {
            invSelection = i
        }
        refresh &+= 1
    }

    private func installKeyboard() {
        #if os(macOS)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
            guard let self = self else { return e }
            if e.modifierFlags.contains(.command) { return e }
            let handled = self.handleKey(code: e.keyCode, down: e.type == .keyDown, repeatKey: e.isARepeat)
            return handled ? nil : e
        }
        #endif
    }

    private func handleKey(code: UInt16, down: Bool, repeatKey: Bool) -> Bool {
        guard screen == .playing else { return false }
        if down {
            if repeatKey { return true }
            keys.insert(code)
            if let g = game {
                switch code {
                case 18: g.hotbarIndex = 0
                case 19: g.hotbarIndex = 1
                case 20: g.hotbarIndex = 2
                case 21: g.hotbarIndex = 3
                case 23: g.hotbarIndex = 4
                case 22: g.hotbarIndex = 5
                case 26: g.hotbarIndex = 6
                case 14: togglePanel(.inventory)          // E
                case 48: togglePanel(.craft)              // Tab
                case 53:                                  // Esc
                    if panel == .none { togglePanel(.pause) } else { panel = .none }
                case 96: toggleCamera()                   // F5
                case 11: togglePanel(.avatar)             // B
                case 17: togglePanel(.trade)              // T
                default: break
                }
            }
            refresh &+= 1
            return true
        } else {
            keys.remove(code)
            return true
        }
    }

    public var keysHelp: String {
        "WASD move · Space jump · Shift sprint · Ctrl sneak · mouse drag look · left click mine · right click place · C mine · 1-9 hotbar · E bag · Tab craft · B avatar · F5 camera · Esc pause"
    }
}
