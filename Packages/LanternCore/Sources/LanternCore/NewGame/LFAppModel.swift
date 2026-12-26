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

public enum LFScreen: Equatable { case title, playing }
public enum LFPanel: Equatable { case none, inventory, craft, avatar, pause }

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
    public var lookSensitivity: Float = 0.0042

    private var timer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var saveTimer: Float = 0
    private var started = false
    private var keyMonitor: Any?

    private init() {}

    // MARK: Lifecycle

    public func start() {
        guard !started else { return }
        started = true
        startTimer()
        installKeyboard()
        // Used for automated screenshots: `-lfnew` starts a new world at once.
        if CommandLine.arguments.contains("-lfnew") { newGame() }
    }

    private func startTimer() {
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    public func newGame() {
        let seed = Int64.random(in: 1000...999_999)
        game = LFGame(seed: seed, avatar: avatar)
        beginPlaying()
    }

    public func continueGame() {
        guard let g = LFGame.loadSaved() else { hasSave = false; return }
        game = g
        avatar = g.avatar
        beginPlaying()
    }

    private func beginPlaying() {
        if renderer == nil {
            if let dev = MTLCreateSystemDefaultDevice(), let r = LFRenderer(device: dev) {
                renderer = r
            } else {
                rendererError = "Metal is not available on this device."
            }
        }
        renderer?.game = game
        panel = .none
        invSelection = nil
        screen = .playing
        lastTick = CACurrentMediaTime()
        saveTimer = 0
        touchReset()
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
        renderer?.game = nil
        touchReset()
        panel = .none
        screen = .title
    }

    // MARK: Tick

    private func tick() {
        guard screen == .playing, let g = game else { return }
        let now = CACurrentMediaTime()
        let dt = Float(min(0.1, max(0, now - lastTick)))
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
            saveTimer += dt
            if saveTimer >= 20 { saveTimer = 0; g.save(); hasSave = true }
        } else {
            placePulse = false
        }
        refresh &+= 1
    }

    // MARK: Input

    public func look(dx: Float, dy: Float) {
        guard screen == .playing, panel == .none, let g = game, !g.dead else { return }
        g.yaw -= dx * lookSensitivity * 2.2
        g.pitch = min(max(g.pitch - dy * lookSensitivity * 2.2, -1.45), 1.45)
    }

    public func selectHotbar(_ i: Int) {
        guard let g = game else { return }
        g.hotbarIndex = min(max(i, 0), 8)
        refresh &+= 1
    }

    public func placeTapped() { placePulse = true }

    public func togglePanel(_ p: LFPanel) {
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
                case 28: g.hotbarIndex = 7
                case 25: g.hotbarIndex = 8
                case 14: togglePanel(.inventory)          // E
                case 48: togglePanel(.craft)              // Tab
                case 53:                                  // Esc
                    if panel == .none { togglePanel(.pause) } else { panel = .none }
                case 96: toggleCamera()                   // F5
                case 11: togglePanel(.avatar)             // B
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
