import Foundation
import SwiftUI
import Metal
import GameController
import simd
import LanternCore

#if os(macOS)
import AppKit
#endif

enum AppScreen { case title, playing }

enum GamePanel: Equatable {
    case none, inventory, craft, journal, pause, debug, trade(EntityKind)
}

final class GameModel: ObservableObject {
    static let shared = GameModel()

    // Navigation and world management
    @Published var ready = false
    @Published var screen: AppScreen = .title
    @Published var panel: GamePanel = .none
    @Published var worlds: [SavedWorldInfo] = []
    @Published var statusMessage: String = ""
    @Published var lastSavedText: String = ""
    @Published var currentWorldName: String = ""
    var renderer: Renderer?
    private(set) var engine: GameEngine?
    private let session = WorldSession(store: SaveStore.shared)

    // Settings
    @Published var lookSensitivity: Double = 1.0
    @Published var touchControls: Bool = true
    @Published var showDebugHUD: Bool = false
    @Published var musicVolume: Double = 0.7
    @Published var sfxVolume: Double = 0.9
    @Published var musicEnabled: Bool = true
    @Published var sfxEnabled: Bool = true
    @Published var invertLook: Bool = false
    @Published var controls: ControlSettings = .defaults
    @Published var avatar: AvatarStyle = AvatarStyle()
    @Published var showControlHint: Bool = false

    // HUD
    @Published var fps: Double = 0
    @Published var visibleChunks = 0
    @Published var drawCalls = 0
    @Published var health: Float = 100
    @Published var stamina: Float = 100
    @Published var hunger: Float = 100
    @Published var breath: Float = 100
    @Published var selectedQuick = 0
    @Published var quickSlots: [ItemStack] = Array(repeating: .empty, count: Inventory.quickCount)
    @Published var clockText = ""
    @Published var dayText = ""
    @Published var weatherText = ""
    @Published var biomeText = ""
    @Published var progressText = ""
    @Published var modeText = ""
    @Published var bossName = ""
    @Published var bossHealth: Float = 0
    @Published var bossPhase = 1
    @Published var miningProgress: Float = 0
    @Published var toasts: [String] = []
    @Published var subtitles: [String] = []
    @Published var debugText = ""
    @Published var isCreative = false
    @Published var isFlying = false
    @Published var thirdPersonCamera = false
    @Published var daylight: Float = 1.0
    @Published var playerPosition = SIMD3<Float>.zero
    @Published var weatherPhase: Weather = .clear
    @Published var activeTradeRole: EntityKind? = nil

    // Input state
    private var touchMove = CGSize.zero
    private var pendingLook = SIMD2<Float>.zero
    private var pendingScroll = 0
    private var pendingUse = 0
    private var touchPrimaryHeld = false
    private var jumpHeld = false
    private var crouchHeld = false
    private var sprintHeld = false
    private var glideHeld = false
    private var previousKeys: Set<Int> = []
    private var previousControllerActions: Set<ControllerAction> = []
    private var mouseMonitor: Any?
    private var keyMonitor: Any?
    private var hudTimer: Float = 0
    private var controllerObservers: [NSObjectProtocol] = []
    private let audio = ProceduralAudio()
    private let audioSettingsStore = AudioSettingsStore()
    private let controlsStore = ControlSettingsStore()
    private var started = false

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "lf.lookSensitivity") != nil { lookSensitivity = defaults.double(forKey: "lf.lookSensitivity") }
        if defaults.object(forKey: "lf.touchControls") != nil { touchControls = defaults.bool(forKey: "lf.touchControls") }
        if defaults.object(forKey: "lf.musicEnabled") != nil { musicEnabled = defaults.bool(forKey: "lf.musicEnabled") }
        if defaults.object(forKey: "lf.sfxEnabled") != nil { sfxEnabled = defaults.bool(forKey: "lf.sfxEnabled") }
        if defaults.object(forKey: "lf.invertLook") != nil { invertLook = defaults.bool(forKey: "lf.invertLook") }
        if !UserDefaults.standard.bool(forKey: "lf.hasSeenControlHint") { showControlHint = true }
#if os(macOS)
        touchControls = defaults.object(forKey: "lf.touchControls") != nil ? defaults.bool(forKey: "lf.touchControls") : false
#else
        touchControls = defaults.object(forKey: "lf.touchControls") != nil ? defaults.bool(forKey: "lf.touchControls") : true
#endif
        showDebugHUD = defaults.bool(forKey: "lf.showDebugHUD")
        let audioSettings = audioSettingsStore.load()
        musicVolume = audioSettings.musicVolume
        sfxVolume = audioSettings.sfxVolume
        audio.setVolumes(music: musicEnabled ? Float(musicVolume) : 0, sfx: sfxEnabled ? Float(sfxVolume) : 0)
        controls = controlsStore.load()
        if let data = defaults.data(forKey: "lf.avatar"), let saved = try? JSONDecoder().decode(AvatarStyle.self, from: data) {
            avatar = saved
        }
    }

    func start() {
        guard !started else { return }
        started = true
        refreshWorlds()
        registerControllers()
        // Start audio on the title screen too, so menu clicks and the ambient music loop play there.
        audio.start()
#if os(macOS)
        installMouseMonitor()
#endif
        ready = true
    }

    func refreshWorlds() {
        worlds = session.worlds()
    }

    // MARK: Settings

    func setTouchControls(_ on: Bool) {
        touchControls = on
        UserDefaults.standard.set(on, forKey: "lf.touchControls")
    }

    func setSensitivity(_ value: Double) {
        lookSensitivity = min(2.5, max(0.3, value))
        UserDefaults.standard.set(lookSensitivity, forKey: "lf.lookSensitivity")
    }

    func setMusicVolume(_ value: Double) {
        let settings = AudioSettings(musicVolume: value, sfxVolume: sfxVolume)
        musicVolume = settings.musicVolume
        audioSettingsStore.save(AudioSettings(musicVolume: musicVolume, sfxVolume: sfxVolume))
        audio.setVolumes(music: musicEnabled ? Float(musicVolume) : 0, sfx: sfxEnabled ? Float(sfxVolume) : 0)
    }

    func setSfxVolume(_ value: Double) {
        let settings = AudioSettings(musicVolume: musicVolume, sfxVolume: value)
        sfxVolume = settings.sfxVolume
        audioSettingsStore.save(AudioSettings(musicVolume: musicVolume, sfxVolume: sfxVolume))
        audio.setVolumes(music: musicEnabled ? Float(musicVolume) : 0, sfx: sfxEnabled ? Float(sfxVolume) : 0)
    }

    func setMusicEnabled(_ on: Bool) {
        musicEnabled = on
        UserDefaults.standard.set(on, forKey: "lf.musicEnabled")
        audio.setVolumes(music: on ? Float(musicVolume) : 0, sfx: sfxEnabled ? Float(sfxVolume) : 0)
    }

    func setSfxEnabled(_ on: Bool) {
        sfxEnabled = on
        UserDefaults.standard.set(on, forKey: "lf.sfxEnabled")
        audio.setVolumes(music: musicEnabled ? Float(musicVolume) : 0, sfx: on ? Float(sfxVolume) : 0)
    }

    func setInvertLook(_ on: Bool) {
        invertLook = on
        UserDefaults.standard.set(on, forKey: "lf.invertLook")
    }

    func dismissControlHint() {
        showControlHint = false
        UserDefaults.standard.set(true, forKey: "lf.hasSeenControlHint")
    }

    // MARK: Control remapping

    func setTouchLeftHanded(_ on: Bool) {
        controls.touchLeftHanded = on
        controlsStore.save(controls)
    }

    func assignTouchAction(_ action: TouchAction, to slot: TouchSlot) {
        controls.touch.assign(action, to: slot)
        controlsStore.save(controls)
    }

    func assignControllerButton(_ button: ControllerButton, to action: ControllerAction) {
        controls.controller.assign(button, to: action)
        controlsStore.save(controls)
    }

    func resetControls() {
        controls = .defaults
        controlsStore.save(controls)
    }

    // MARK: Avatar

    /// Applies an avatar look to the player, the running world and saved settings.
    func setAvatar(_ style: AvatarStyle) {
        avatar = style
        engine?.player.avatar = style
        if let data = try? JSONEncoder().encode(style) { UserDefaults.standard.set(data, forKey: "lf.avatar") }
    }

    func randomizeAvatar() {
        setAvatar(AvatarStyle.random())
    }

    /// Plays the short menu click. Call from buttons before their action.
    func uiClick() {
        audio.handle("click")
    }

    func setDebugHUD(_ on: Bool) {
        showDebugHUD = on
        UserDefaults.standard.set(on, forKey: "lf.showDebugHUD")
    }

    // MARK: World lifecycle

    func createWorld(name: String, seedText: String, mode: GameMode, difficulty: GameDifficulty) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let worldName = trimmed.isEmpty ? "Untitled World" : trimmed
        let seed: Int64
        let seedTrim = seedText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Int64(seedTrim) { seed = value }
        else if seedTrim.isEmpty { seed = Int64.random(in: 1...999_999) }
        else {
            var hash: UInt64 = 1469598103934665603
            for byte in seedTrim.utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
            seed = Int64(bitPattern: hash & 0x7FFF_FFFF_FFFF_FFFF)
        }
        statusMessage = "Shaping the world…"
        // Terrain setup takes a moment; build the engine off the main thread so the title
        // screen keeps drawing and does not freeze on older phones.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let newEngine = GameEngine(seed: seed, name: worldName, mode: mode, difficulty: difficulty)
            DispatchQueue.main.async {
                guard let self = self, self.screen == .title else { return }
                self.session.beginNewWorld()
                self.startPlaying(engine: newEngine)
                self.statusMessage = ""
                // Save the new world immediately so it appears on the title screen.
                self.saveCurrent(silent: true)
            }
        }
    }

    func loadWorld(_ info: SavedWorldInfo) {
        statusMessage = "Loading \(info.name)…"
        guard let loaded = session.loadWorld(id: info.id) else {
            statusMessage = "That world could not be loaded."
            return
        }
        startPlaying(engine: loaded)
        statusMessage = ""
    }

    func deleteWorld(_ info: SavedWorldInfo) {
        session.deleteWorld(id: info.id)
        refreshWorlds()
    }

    private func startPlaying(engine newEngine: GameEngine) {
        guard let device = MTLCreateSystemDefaultDevice() else {
            statusMessage = "Metal is not available on this Mac."
            return
        }
        engine?.paused = true
        renderer?.onFrame = nil
        newEngine.player.avatar = avatar
        newEngine.onSave = { [weak self] in
            DispatchQueue.main.async { self?.saveCurrent(silent: true) }
        }
        guard let newRenderer = Renderer(device: device, engine: newEngine) else {
            statusMessage = "Metal setup failed on this Mac. The game could not start its renderer."
            newEngine.paused = true
            return
        }
        engine = newEngine
        session.adopt(engine: newEngine, id: session.currentSaveID)
        currentWorldName = newEngine.name
        newRenderer.onFrame = { [weak self] dt in self?.tick(dt) }
        newRenderer.onStats = { [weak self] fps, chunks, calls in
            DispatchQueue.main.async {
                self?.fps = fps
                self?.visibleChunks = chunks
                self?.drawCalls = calls
            }
        }
        renderer = newRenderer
        audio.start()
        audio.setVolumes(music: musicEnabled ? Float(musicVolume) : 0, sfx: sfxEnabled ? Float(sfxVolume) : 0)
        panel = .none
        screen = .playing
        previousKeys = []
        previousControllerActions = []
        pendingLook = .zero
        pendingScroll = 0
        pendingUse = 0
        touchPrimaryHeld = false
        lastSavedText = ""
        refreshHUD(force: true)
#if os(macOS)
        DispatchQueue.main.async {
            NSApp.windows.forEach { $0.acceptsMouseMovedEvents = true }
            self.updateMouseCapture()
        }
#endif
    }

    func saveCurrent(silent: Bool = false) {
        guard let engine = engine else { return }
        if session.engine !== engine { session.adopt(engine: engine, id: session.currentSaveID) }
        _ = session.saveCurrent(silent: silent)
        lastSavedText = session.lastSavedText
        refreshWorlds()
    }

    func quitToTitle(save: Bool) {
        if let engine = engine, session.engine !== engine { session.adopt(engine: engine, id: session.currentSaveID) }
        _ = session.quitToTitle(save: save)
        if !session.lastSavedText.isEmpty { lastSavedText = session.lastSavedText }
        engine?.onSave = nil
        engine?.paused = true
        // Keep the audio engine and background music running so the title screen stays alive.
        renderer?.onFrame = nil
#if os(macOS)
        setMouseCaptured(false)
#endif
        engine = nil
        renderer = nil
        panel = .none
        screen = .title
        previousKeys = []
        refreshWorlds()
    }

    func pauseGame() {
        guard screen == .playing else { return }
        engine?.paused = true
        engine?.primaryUp()
        touchPrimaryHeld = false
        panel = .pause
    }

    func resumeGame() {
        engine?.paused = false
        panel = .none
    }

    func openPanel(_ p: GamePanel) {
        guard screen == .playing else { return }
        engine?.paused = p != .none
        if p != .none { engine?.primaryUp() }
        pendingLook = .zero
        panel = p
#if os(macOS)
        updateMouseCapture()
#endif
    }

    func closePanel() {
        guard screen == .playing else { return }
        panel = .none
#if os(macOS)
        updateMouseCapture()
#endif
        engine?.paused = false
        previousKeys = []
    }

    func togglePause() {
        if panel == .pause || panel == .inventory || panel == .craft || panel == .journal || panel == .debug || activeTradeRole != nil || panel != .none {
            activeTradeRole = nil
            closePanel()
        } else {
            pauseGame()
        }
    }

    // MARK: Input from views

    func setTouchMove(_ translation: CGSize) {
        let maxLen: CGFloat = 52
        touchMove = CGSize(width: max(-1, min(1, translation.width / maxLen)), height: max(-1, min(1, -translation.height / maxLen)))
    }

    func addTouchLook(dx: CGFloat, dy: CGFloat) {
        let invert: Float = invertLook ? -1 : 1
        pendingLook.x -= Float(dx) * 0.0062 * Float(lookSensitivity)
        pendingLook.y += Float(dy) * 0.0062 * Float(lookSensitivity) * invert
    }

    func setTouchPrimary(_ down: Bool) {
        touchPrimaryHeld = down
    }

    func requestUse() {
        pendingUse += 1
    }

    func setJumpHeld(_ down: Bool) { jumpHeld = down }
    func setCrouchHeld(_ down: Bool) { crouchHeld = down }
    func setSprintHeld(_ down: Bool) { sprintHeld = down }
    func setGlideHeld(_ down: Bool) { glideHeld = down }

    func selectQuick(_ index: Int) {
        engine?.selectQuick(index)
        refreshHUD(force: true)
    }

    // MARK: Frame update

    private func tick(_ dt: Float) {
        guard screen == .playing, let engine = engine, let renderer = renderer else { return }
        let unpaused = panel == .none && !engine.paused

        var input = PlayerInput()
        var primaryActive = false
        var edgeUse = false
        var keyboardLook = SIMD2<Float>.zero

        if unpaused {
            input.move = SIMD2<Float>(Float(touchMove.width), Float(touchMove.height))
            input.jump = jumpHeld
            input.crouch = crouchHeld
            input.sprint = sprintHeld
            input.glide = glideHeld
            input.look = pendingLook

            // Hardware keyboard (iPad and Mac).
            if let kb = GCKeyboard.coalesced?.keyboardInput {
                func down(_ code: GCKeyCode) -> Bool { kb.button(forKeyCode: code)?.isPressed ?? false }
                var mx: Float = 0, mz: Float = 0
                if down(.keyW) { mz += 1 }
                if down(.keyS) { mz -= 1 }
                if down(.keyA) { mx -= 1 }
                if down(.keyD) { mx += 1 }
                if mz != 0 || mx != 0 { input.move = SIMD2<Float>(mx, mz) }
                if down(.spacebar) { input.jump = true }
                if down(.leftShift) { input.sprint = true }
                if down(.leftControl) || down(.rightControl) { input.crouch = true }
                if down(.keyF) { primaryActive = true }
                if down(.leftArrow) { keyboardLook.x += 2.2 * dt }
                if down(.rightArrow) { keyboardLook.x -= 2.2 * dt }
                if down(.upArrow) { keyboardLook.y -= 1.8 * dt }
                if down(.downArrow) { keyboardLook.y += 1.8 * dt }

                let tracked: [GCKeyCode] = [.keyE, .keyR, .keyQ, .one, .two, .three, .four, .five, .six, .seven, .eight, .nine,
                                            .keyB, .keyC, .keyM, .keyP, .keyJ, .keyG, .keyH, .keyT, .keyV]
                var held = Set<Int>()
                for c in tracked where down(c) { held.insert(c.rawValue) }
                let edges = held.subtracting(previousKeys)
                previousKeys = held
                if edges.contains(GCKeyCode.keyE.rawValue) || edges.contains(GCKeyCode.keyR.rawValue) { edgeUse = true }
                if edges.contains(GCKeyCode.keyQ.rawValue) { engine.eatSelected() }
                if edges.contains(GCKeyCode.one.rawValue) { engine.selectQuick(0) }
                if edges.contains(GCKeyCode.two.rawValue) { engine.selectQuick(1) }
                if edges.contains(GCKeyCode.three.rawValue) { engine.selectQuick(2) }
                if edges.contains(GCKeyCode.four.rawValue) { engine.selectQuick(3) }
                if edges.contains(GCKeyCode.five.rawValue) { engine.selectQuick(4) }
                if edges.contains(GCKeyCode.six.rawValue) { engine.selectQuick(5) }
                if edges.contains(GCKeyCode.seven.rawValue) { engine.selectQuick(6) }
                if edges.contains(GCKeyCode.eight.rawValue) { engine.selectQuick(7) }
                if edges.contains(GCKeyCode.nine.rawValue) { engine.selectQuick(8) }
                if edges.contains(GCKeyCode.keyB.rawValue) { openPanel(.inventory) }
                if edges.contains(GCKeyCode.keyC.rawValue) { openPanel(.craft) }
                if edges.contains(GCKeyCode.keyM.rawValue) { openPanel(.journal) }
                if edges.contains(GCKeyCode.keyP.rawValue) { pauseGame() }
                if edges.contains(GCKeyCode.keyJ.rawValue) { setDebugHUD(!showDebugHUD) }
                if edges.contains(GCKeyCode.keyG.rawValue) { _ = engine.collectSoulLantern() }
                if edges.contains(GCKeyCode.keyT.rawValue) { engine.toggleCreativeFlight() }
                if edges.contains(GCKeyCode.keyV.rawValue) { toggleCameraMode() }
            } else {
                previousKeys = []
            }

            // Game controller, using the remapped buttons from Control Settings.
            if let gp = GCController.current?.extendedGamepad {
                let lx = gp.leftThumbstick.xAxis.value, ly = gp.leftThumbstick.yAxis.value
                if abs(lx) > 0.18 || abs(ly) > 0.18 { input.move = SIMD2<Float>(lx, ly) }
                let rx = gp.rightThumbstick.xAxis.value, ry = gp.rightThumbstick.yAxis.value
                let invert: Float = invertLook ? -1 : 1
                if abs(rx) > 0.16 { keyboardLook.x -= rx * 2.6 * dt * Float(lookSensitivity) }
                if abs(ry) > 0.16 { keyboardLook.y -= ry * 2.0 * dt * Float(lookSensitivity) * invert }
                let bindings = controls.controller
                func pressed(_ button: ControllerButton) -> Bool {
                    switch button {
                    case .buttonA: return gp.buttonA.isPressed
                    case .buttonB: return gp.buttonB.isPressed
                    case .buttonX: return gp.buttonX.isPressed
                    case .buttonY: return gp.buttonY.isPressed
                    case .leftShoulder: return gp.leftShoulder.isPressed
                    case .rightShoulder: return gp.rightShoulder.isPressed
                    case .leftTrigger: return gp.leftTrigger.value > 0.35
                    case .rightTrigger: return gp.rightTrigger.value > 0.35
                    case .dpadUp: return gp.dpad.up.isPressed
                    case .dpadDown: return gp.dpad.down.isPressed
                    case .dpadLeft: return gp.dpad.left.isPressed
                    case .dpadRight: return gp.dpad.right.isPressed
                    }
                }
                if pressed(bindings.button(for: .jump)) { input.jump = true }
                if pressed(bindings.button(for: .sneak)) { input.crouch = true }
                if pressed(bindings.button(for: .sprint)) { input.sprint = true }
                if pressed(bindings.button(for: .glide)) { input.glide = true }
                if pressed(bindings.button(for: .attack)) { primaryActive = true }
                var heldActions = Set<ControllerAction>()
                for action in ControllerAction.allCases where pressed(bindings.button(for: action)) {
                    heldActions.insert(action)
                }
                let edges = heldActions.subtracting(previousControllerActions)
                previousControllerActions = heldActions
                if edges.contains(.use) { edgeUse = true }
                if edges.contains(.eat) { engine.eatSelected() }
                if edges.contains(.quickNext) { engine.scrollSelection(1) }
                if edges.contains(.quickPrev) { engine.scrollSelection(-1) }
            } else {
                previousControllerActions = []
            }

            input.look += keyboardLook
            input.move.x = max(-1, min(1, input.move.x))
            input.move.y = max(-1, min(1, input.move.y))
            pendingLook = .zero
            if pendingScroll != 0 {
                engine.scrollSelection(pendingScroll > 0 ? 1 : (pendingScroll < 0 ? -1 : 0))
                pendingScroll = 0
            }
            _ = renderer
        } else {
            pendingLook = .zero
            pendingScroll = 0
            pendingUse = 0
            previousKeys = []
            previousControllerActions = []
            touchMove = .zero
        }

        engine.update(input, dt: dt)

        if unpaused {
            if edgeUse || pendingUse > 0 {
                pendingUse = 0
                engine.useAction()
            }
            if primaryActive {
                // Continuous attack or mining while the button is held.
                if let _ = engine.entityTarget() {
                    engine.primaryDown()
                } else if !engine.primaryHeld {
                    engine.primaryDown()
                }
            } else if engine.primaryHeld {
                engine.primaryUp()
            }
        }
        pendingUse = 0

        for event in engine.drainEvents() {
            audio.handle(event)
            if event.hasPrefix("openTrade:") {
                let role = String(event.dropFirst("openTrade:".count))
                if let kind = EntityKind(rawValue: role), kind.isVillager {
                    activeTradeRole = kind
                    engine.paused = true
                    panel = .trade(kind)
                }
            }
        }

        // Refresh the SwiftUI HUD five times per second instead of every 0.08 s. Re-publishing
        // twenty values re-lays out the HUD each time; 5 Hz is smooth for bars and clocks.
        hudTimer += dt
        if hudTimer >= 0.2 {
            hudTimer = 0
            refreshHUD(force: false)
        }
    }

    private func refreshHUD(force: Bool) {
        guard let engine = engine else { return }
        health = engine.player.health
        stamina = engine.player.stamina
        hunger = engine.player.hunger
        breath = engine.player.breath
        selectedQuick = engine.inventory.selected
        quickSlots = engine.inventory.quickSnapshot()
        let ds = engine.dayState
        let totalMinutes = Int(((engine.time.truncatingRemainder(dividingBy: 1) * 24 + 6).truncatingRemainder(dividingBy: 24)) * 60)
        clockText = String(format: "%02d:%02d", totalMinutes / 60, totalMinutes % 60)
        dayText = "Day \(Int(engine.time) + 1) · \(ds.phase.rawValue)"
        weatherText = engine.weather.title
        biomeText = engine.world.generator.biome(at: Int(engine.player.position.x), z: Int(engine.player.position.z)).title
        progressText = engine.progressSummary
        modeText = engine.mode.title
        miningProgress = engine.miningProgress
        isCreative = engine.mode == .creative
        isFlying = engine.player.flying
        thirdPersonCamera = engine.player.cameraMode == .thirdPerson
        daylight = ds.daylight
        playerPosition = engine.player.position
        weatherPhase = engine.weather
        toasts = engine.toasts
        subtitles = Array(engine.subtitles.suffix(2))
        if let bossID = engine.activeBossID, let boss = engine.entities.first(where: { $0.id == bossID }) {
            bossName = boss.kind.title
            bossHealth = max(0, boss.health / boss.maxHealth)
            bossPhase = boss.bossPhase
        } else {
            bossName = ""
            bossHealth = 0
        }
        let p = engine.player.position
        let light = engine.world.light(Int(floor(p.x)), Int(floor(p.y + 1)), Int(floor(p.z)))
        debugText = String(format: "FPS %.0f · chunks %d · draws %d\nSeed %lld · %@\nXYZ %.1f %.1f %.1f\nLight sky %d / block %d\nEntities %d · chunks explored %d\nTime %.3f · weather %@", fps, visibleChunks, drawCalls, engine.world.seed, engine.mode.title, p.x, p.y, p.z, Int(light.sky), Int(light.block), engine.entities.count, engine.exploredChunks.count, engine.time, engine.weather.title)
    }

    // MARK: Inventory/crafting convenience

    func eatSelected() {
        engine?.eatSelected()
        refreshHUD(force: true)
    }

    func equipSlot(_ slotIndex: Int) {
        engine?.equip(slotIndex: slotIndex)
        refreshHUD(force: true)
    }

    func moveSlotToQuick(_ slotIndex: Int) {
        guard let engine = engine else { return }
        if let def = engine.inventory.slots[safe: slotIndex]?.definition, (def.kind == .armor || def.kind == .charm) {
            engine.equip(slotIndex: slotIndex)
        } else {
            engine.moveSlotToQuick(slotIndex, quickIndex: engine.inventory.selected)
        }
        refreshHUD(force: true)
    }

    func selectQuickFromUI(_ quickIndex: Int) {
        engine?.selectQuick(quickIndex)
        refreshHUD(force: true)
    }

    func unequipSlot(_ slotIndex: Int) {
        engine?.unequip(armorIndex: slotIndex)
        refreshHUD(force: true)
    }

    func craft(_ recipeID: String) {
        engine?.craft(recipeID: recipeID)
        refreshHUD(force: true)
    }

    func trade(_ offer: TradeOffer) {
        engine?.trade(offer)
        refreshHUD(force: true)
    }

    // MARK: Debug commands

    func debugSetTime(_ value: Double) {
        engine?.time = value
        refreshHUD(force: true)
    }

    func debugHeal() {
        engine?.player.health = 100
        engine?.player.hunger = 100
        engine?.player.stamina = 100
        engine?.player.breath = 100
        engine?.toast("Debug: health and stamina restored.")
        refreshHUD(force: true)
    }

    func debugTeleportSpawn() {
        guard let engine = engine else { return }
        engine.player.position = engine.world.spawnPoint
        engine.player.velocity = .zero
        engine.toast("Debug: returned to spawn.")
        refreshHUD(force: true)
    }

    func debugToggleFly() {
        guard let engine = engine else { return }
        engine.player.flying.toggle()
        if engine.player.flying { engine.player.velocity.y = 0 }
        engine.toast("Debug: flight \(engine.player.flying ? "on" : "off").")
        refreshHUD(force: true)
    }

    func debugGiveKit() {
        guard let engine = engine else { return }
        for (item, count) in [("block:umbrellawood_planks", 64), ("block:torch", 32), ("block:lumen_lamp", 16), ("block:workbench", 1), ("block:forge", 1), ("block:kiln", 1), ("pick_iron", 1), ("sword_iron", 1), ("glowcap_stew", 5), ("lumen_shard", 10), ("copper_coin", 30)] {
            _ = engine.inventory.add(item, count: count)
        }
        engine.toast("Debug kit added.")
        refreshHUD(force: true)
    }

    func debugSetMode(_ mode: GameMode) {
        guard let engine = engine else { return }
        engine.mode = mode
        engine.player.flying = mode == .creative
        engine.toast("Debug: mode \(mode.title).")
        refreshHUD(force: true)
    }

    // MARK: Controllers and mouse

    private func registerControllers() {
        let center = NotificationCenter.default
        controllerObservers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { _ in
            GCController.startWirelessControllerDiscovery(completionHandler: nil)
        })
        center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { _ in }
        GCController.startWirelessControllerDiscovery(completionHandler: nil)
        controllerObservers.append(center.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { _ in })
    }

#if os(macOS)
    private var mouseCaptured = false

    private func setMouseCaptured(_ captured: Bool) {
        guard mouseCaptured != captured else { return }
        mouseCaptured = captured
        NSCursor.setHiddenUntilMouseMoves(captured)
        if captured {
            NSCursor.hide()
            CGAssociateMouseAndMouseCursorPosition(0)
        } else {
            CGAssociateMouseAndMouseCursorPosition(1)
            NSCursor.unhide()
        }
    }

    private func updateMouseCapture() {
        let shouldCapture = screen == .playing && panel == .none && !touchControls
        setMouseCaptured(shouldCapture)
    }

    private func installMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .leftMouseUp, .rightMouseDown, .scrollWheel, .keyDown, .keyUp]) { [weak self] event in
            guard let self = self else { return event }
            if event.type == .keyDown && event.keyCode == 53 { // Escape releases mouse capture.
                if self.mouseCaptured { self.setMouseCaptured(false); return event }
            }
            guard self.screen == .playing, self.panel == .none, self.engine != nil else { return event }
            switch event.type {
            case .mouseMoved:
                guard self.mouseCaptured else { return event }
                let s = Float(self.lookSensitivity) * 0.0032
                let invert: Float = self.invertLook ? -1 : 1
                self.pendingLook.x -= Float(event.deltaX) * s
                self.pendingLook.y -= Float(event.deltaY) * s * invert
            case .leftMouseDown:
                if !self.mouseCaptured {
                    self.setMouseCaptured(true)
                    return nil
                }
                self.touchPrimaryHeld = true
                return nil
            case .leftMouseUp:
                self.touchPrimaryHeld = false
            case .rightMouseDown:
                self.pendingUse += 1
                return nil
            case .scrollWheel:
                let d = event.scrollingDeltaY
                if abs(d) > 0.1 { self.pendingScroll += d > 0 ? -1 : 1 }
            default: break
            }
            return event
        }
    }
#endif
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

extension GameEngine {
    /// Debug-only creative flight toggle. In survival this simply reports that it is unavailable.
    func toggleCreativeFlight() {
        guard mode == .creative else { toast("Creative mode is needed for free flight."); return }
        player.flying.toggle()
        if player.flying { player.velocity.y = 0 }
    }
}

extension GameModel {
    func toggleCameraMode() {
        guard let engine = engine else { return }
        engine.player.cameraMode = (engine.player.cameraMode == .firstPerson) ? .thirdPerson : .firstPerson
        thirdPersonCamera = engine.player.cameraMode == .thirdPerson
        refreshHUD(force: true)
    }
}
