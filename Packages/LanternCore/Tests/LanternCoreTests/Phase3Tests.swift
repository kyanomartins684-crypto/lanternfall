import XCTest
@testable import LanternCore
import simd

final class Phase3Tests: XCTestCase {
    private func makeTempDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("lantern-test-\(UUID().uuidString)", isDirectory: true)
    }

    // MARK: 1. Control remapping

    func testControlRemappingSwapsAndPersists() {
        let suiteName = "lf.controls.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { XCTFail("No defaults suite"); return }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ControlSettingsStore(defaults: defaults)
        XCTAssertEqual(store.load(), .defaults, "Fresh installs use the default layout")
        XCTAssertEqual(store.load().touch.action(for: .large), .mine)
        XCTAssertEqual(store.load().controller.button(for: .jump), .buttonA)
        XCTAssertEqual(store.load().controller.button(for: .attack), .rightTrigger)
        XCTAssertEqual(store.load().controller.button(for: .quickNext), .buttonX)

        var settings = store.load()
        // Touch remap: give Mine to the top small button; Jump moves to the large button.
        settings.touch.assign(.mine, to: .smallTop)
        XCTAssertEqual(settings.touch.action(for: .smallTop), .mine)
        XCTAssertEqual(settings.touch.action(for: .large), .jump)
        XCTAssertTrue(settings.touch.isValid)
        XCTAssertEqual(Set(TouchSlot.allCases.map { settings.touch.action(for: $0) }).count, 6)

        // Controller remap: give Jump to Y; Eat moves to A.
        settings.controller.assign(.buttonY, to: .jump)
        XCTAssertEqual(settings.controller.button(for: .jump), .buttonY)
        XCTAssertEqual(settings.controller.button(for: .eat), .buttonA)
        XCTAssertEqual(settings.controller.action(for: .buttonY), .jump)
        XCTAssertTrue(settings.controller.isValid)
        settings.touchLeftHanded = true
        store.save(settings)

        // A new store instance reads the saved choices, as after an app restart.
        let reloaded = ControlSettingsStore(defaults: UserDefaults(suiteName: suiteName)!).load()
        XCTAssertEqual(reloaded, settings)
        XCTAssertTrue(reloaded.touchLeftHanded)
        XCTAssertEqual(reloaded.touch.action(for: .smallTop), .mine)
        XCTAssertEqual(reloaded.touch.action(for: .large), .jump)
        XCTAssertEqual(reloaded.controller.button(for: .jump), .buttonY)
        XCTAssertEqual(reloaded.controller.button(for: .eat), .buttonA)

        // Reset returns to defaults.
        ControlSettingsStore(defaults: UserDefaults(suiteName: suiteName)!).reset()
        XCTAssertEqual(ControlSettingsStore(defaults: UserDefaults(suiteName: suiteName)!).load(), .defaults)

        // Corrupt saved data falls back to defaults instead of crashing.
        defaults.set(Data("not json".utf8), forKey: ControlSettingsStore.key)
        XCTAssertEqual(store.load(), .defaults)
    }

    // MARK: 2. Audio settings and music loop

    func testMusicLoopAndVolumeSlidersPersist() {
        let suiteName = "lf.audio.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { XCTFail("No defaults suite"); return }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AudioSettingsStore(defaults: defaults)
        let initial = store.load()
        XCTAssertEqual(initial.musicVolume, 0.7, accuracy: 0.0001)
        XCTAssertEqual(initial.sfxVolume, 0.9, accuracy: 0.0001)

        let tuned = AudioSettings(musicVolume: 0.35, sfxVolume: 0.55)
        store.save(tuned)
        let reloaded = AudioSettingsStore(defaults: UserDefaults(suiteName: suiteName)!).load()
        XCTAssertEqual(reloaded.musicVolume, 0.35, accuracy: 0.0001)
        XCTAssertEqual(reloaded.sfxVolume, 0.55, accuracy: 0.0001)

        // Slider values outside 0...1 are clamped.
        store.save(AudioSettings(musicVolume: 1.7, sfxVolume: -0.4))
        let clamped = AudioSettingsStore(defaults: UserDefaults(suiteName: suiteName)!).load()
        XCTAssertEqual(clamped.musicVolume, 1.0, accuracy: 0.0001)
        XCTAssertEqual(clamped.sfxVolume, 0.0, accuracy: 0.0001)
        XCTAssertEqual(AudioSettings(musicVolume: -2, sfxVolume: 3), AudioSettings(musicVolume: 0, sfxVolume: 1))

        // Four-chord background loop: four distinct roots, eight seconds each, wraps every 32 s.
        XCTAssertEqual(MusicLoop.chordRoots.count, 4)
        XCTAssertEqual(Set(MusicLoop.chordRoots).count, 4)
        XCTAssertEqual(MusicLoop.secondsPerChord, 8)
        XCTAssertEqual(MusicLoop.loopSeconds, 32)
        for i in 0..<4 {
            XCTAssertEqual(MusicLoop.chordIndex(at: Float(i) * 8), i)
            XCTAssertEqual(MusicLoop.rootFrequency(at: Float(i) * 8), MusicLoop.chordRoots[i])
        }
        XCTAssertEqual(MusicLoop.chordIndex(at: 7.9), 0)
        XCTAssertEqual(MusicLoop.chordIndex(at: 8.0), 1)
        XCTAssertEqual(MusicLoop.chordIndex(at: 16.0), 2)
        XCTAssertEqual(MusicLoop.chordIndex(at: 24.0), 3)
        XCTAssertEqual(MusicLoop.chordIndex(at: 31.9), 3)
        XCTAssertEqual(MusicLoop.chordIndex(at: 32.0), 0, "The chord loop restarts after four chords")
        XCTAssertEqual(MusicLoop.chordIndex(at: 72.0), 1)
        XCTAssertEqual(MusicLoop.chordIndex(at: -5.0), 0)
    }

    // MARK: 3. App-level save path

    func testAppSavePathSurvivesQuitAndReopen() {
        let dir = makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }

        // First app run: create a world through the session used by GameModel, save, edit, quit.
        let session = WorldSession(store: SaveStore(directory: dir))
        let engine = GameEngine(seed: 4242, name: "Session Save", mode: .survival, difficulty: .hard)
        engine.paused = true
        let y = engine.world.spawnHeight + 1
        engine.world.setBlock(2, y, 2, B.torch)
        engine.player.position = SIMD3(2.5, Float(y) + 1.0, 2.5)
        XCTAssertEqual(engine.inventory.add("moonbread", count: 2), 0)
        engine.time = 0.37
        session.beginNewWorld()
        session.adopt(engine: engine, id: nil)
        XCTAssertTrue(session.saveCurrent(silent: true), "First save creates the world file")
        guard let id = session.currentSaveID else { XCTFail("No save ID after save"); return }
        XCTAssertEqual(session.worlds().count, 1)
        XCTAssertEqual(session.worlds().first?.name, "Session Save")

        // Autosave/later edit, then quit to title with save.
        engine.world.setBlock(4, y, 2, B.lantern)
        XCTAssertTrue(session.quitToTitle(save: true))
        XCTAssertNil(session.engine, "Quit closes the active engine")
        XCTAssertNil(session.currentSaveID)

        // Second app run: fresh store and session on the same folder, as after relaunch.
        let reopened = WorldSession(store: SaveStore(directory: dir))
        XCTAssertEqual(reopened.worlds().map(\.id), [id])
        guard let loaded = reopened.loadWorld(id: id) else {
            XCTFail("Saved world could not be reopened")
            return
        }
        XCTAssertEqual(reopened.currentSaveID, id)
        XCTAssertEqual(loaded.name, "Session Save")
        XCTAssertEqual(loaded.world.seed, 4242)
        XCTAssertEqual(loaded.difficulty, .hard)
        XCTAssertEqual(loaded.world.block(2, y, 2), B.torch)
        XCTAssertEqual(loaded.world.block(4, y, 2), B.lantern, "The edit saved at quit survives reopen")
        XCTAssertEqual(loaded.inventory.count(of: "moonbread"), 2)
        XCTAssertEqual(loaded.player.position.x, 2.5, accuracy: 0.001)
        XCTAssertEqual(loaded.player.position.z, 2.5, accuracy: 0.001)
        XCTAssertEqual(loaded.time, 0.37, accuracy: 0.0001)

        // Saving the reopened world again keeps one file and the same ID.
        loaded.paused = true
        XCTAssertTrue(reopened.saveCurrent(silent: true))
        XCTAssertEqual(reopened.worlds().count, 1)
        XCTAssertEqual(reopened.currentSaveID, id)
    }

    // MARK: 4. Survival: inventory and crafting

    func testInventoryStackingMovingAndToolDurability() {
        var inv = Inventory()
        XCTAssertEqual(inv.add("flint_arrow", count: 130), 0)
        XCTAssertEqual(inv.count(of: "flint_arrow"), 130)
        XCTAssertEqual(inv.slots.filter { !$0.isEmpty }.count, 3, "130 arrows fill two 64 stacks and a 2 stack")
        XCTAssertTrue(inv.remove("flint_arrow", count: 1))
        XCTAssertEqual(inv.count(of: "flint_arrow"), 129)
        XCTAssertTrue(inv.consume("flint_arrow", count: 65))
        XCTAssertEqual(inv.count(of: "flint_arrow"), 64)
        XCTAssertFalse(inv.remove("flint_arrow", count: 999))
        XCTAssertEqual(inv.count(of: "flint_arrow"), 64, "A failed remove does not change the inventory")

        XCTAssertEqual(inv.add("blade_iron", count: 1, durability: 10), 0)
        guard let bladeSlot = inv.slots.firstIndex(where: { $0.item == "blade_iron" }) else {
            XCTFail("Blade not in inventory")
            return
        }
        inv.selected = bladeSlot
        XCTAssertFalse(inv.damageSelectedTool(2), "A tool that still has durability returns false")
        XCTAssertEqual(inv.selectedStack.durability, 8)
        XCTAssertTrue(inv.damageSelectedTool(20), "Breaking a tool returns true")
        XCTAssertTrue(inv.selectedStack.isEmpty)

        // Moving a backpack item to a quick slot updates the selected slot and keeps the count.
        let engine = GameEngine(seed: 12345, mode: .survival)
        engine.paused = true
        XCTAssertEqual(engine.inventory.add("block:slate", count: 5), 0)
        guard let backgroundSlot = engine.inventory.slots.firstIndex(where: { $0.item == "block:slate" }) else {
            XCTFail("Slate not in inventory")
            return
        }
        engine.moveSlotToQuick(backgroundSlot, quickIndex: 6)
        XCTAssertEqual(engine.inventory.selected, 6)
        XCTAssertEqual(engine.inventory.selectedStack.item, "block:slate")
        XCTAssertEqual(engine.inventory.count(of: "block:slate"), 5)
        engine.scrollSelection(1)
        XCTAssertEqual(engine.inventory.selected, 7)
        engine.scrollSelection(1)
        XCTAssertEqual(engine.inventory.selected, 8)
        engine.scrollSelection(1)
        XCTAssertEqual(engine.inventory.selected, 0, "Quick slots wrap around")
    }

    func testCraftingNeedsStationMaterialsAndUnlocks() {
        let engine = GameEngine(seed: 12345, mode: .survival)
        engine.paused = true
        // Hand recipe: one log becomes four planks.
        XCTAssertEqual(engine.inventory.add("block:umbrellawood_log", count: 2), 0)
        let logsBefore = engine.inventory.count(of: "block:umbrellawood_log")
        let planksBefore = engine.inventory.count(of: "block:umbrellawood_planks")
        XCTAssertTrue(engine.craft(recipeID: "planks_umbrellawood"))
        XCTAssertEqual(engine.inventory.count(of: "block:umbrellawood_log"), logsBefore - 1)
        XCTAssertEqual(engine.inventory.count(of: "block:umbrellawood_planks"), planksBefore + 4)

        // Workbench recipe refused without a nearby workbench.
        XCTAssertFalse(engine.availableStations().contains(.workbench))
        let sticksBefore = engine.inventory.count(of: "stick")
        XCTAssertEqual(engine.inventory.add("stick", count: 7), 0)
        XCTAssertFalse(engine.craft(recipeID: "ladder"), "A workbench recipe fails while no workbench is near")
        XCTAssertEqual(engine.inventory.count(of: "stick"), sticksBefore + 7)

        // Place a workbench next to the player and craft again.
        let px = Int(floor(engine.player.position.x))
        let py = Int(floor(engine.player.position.y))
        let pz = Int(floor(engine.player.position.z))
        engine.world.setBlock(px + 2, py, pz, B.workbench)
        XCTAssertTrue(engine.availableStations().contains(.workbench))
        XCTAssertTrue(engine.craft(recipeID: "ladder"))
        XCTAssertEqual(engine.inventory.count(of: "stick"), sticksBefore)
        XCTAssertEqual(engine.inventory.count(of: "block:ladder"), 3)

        // Missing materials are refused and change nothing.
        _ = engine.inventory.remove("block:umbrellawood_log", count: engine.inventory.count(of: "block:umbrellawood_log"))
        let planksNow = engine.inventory.count(of: "block:umbrellawood_planks")
        XCTAssertFalse(engine.craft(recipeID: "planks_umbrellawood"))
        XCTAssertEqual(engine.inventory.count(of: "block:umbrellawood_planks"), planksNow)

        // Locked recipes appear in search only after their unlock item is owned or unlocked.
        guard let locked = RecipeCatalog.shared.recipes.first(where: { recipe in
            guard let unlock = recipe.unlock, !unlock.isEmpty else { return false }
            return !engine.unlockedRecipes.contains(unlock)
        }) else {
            XCTFail("Expected at least one recipe whose unlock item is not owned yet")
            return
        }
        XCTAssertFalse(engine.unlockedRecipes.contains(locked.unlock!))
        let beforeUnlock = RecipeCatalog.shared.search("", unlocked: engine.unlockedRecipes)
        XCTAssertFalse(beforeUnlock.contains { $0.id == locked.id })
        var unlocked = engine.unlockedRecipes
        unlocked.insert(locked.unlock!)
        let afterUnlock = RecipeCatalog.shared.search("", unlocked: unlocked)
        XCTAssertTrue(afterUnlock.contains { $0.id == locked.id })
        XCTAssertTrue(RecipeCatalog.shared.search("plank", unlocked: unlocked).allSatisfy {
            $0.output.item.lowercased().contains("plank")
                || ItemCatalog.shared.name($0.output.item).lowercased().contains("plank")
                || $0.station.rawValue.contains("plank")
        })
    }

    // MARK: 4. Survival: health and hunger

    func testHealthRegenStarvationAndArmor() {
        let engine = GameEngine(seed: 12345, mode: .survival)
        engine.paused = true
        engine.player.flying = true
        XCTAssertEqual(engine.difficulty, .normal)

        engine.player.health = 100
        engine.damagePlayer(10, source: "test", ignoreArmor: true)
        XCTAssertEqual(engine.player.health, 90, accuracy: 0.01)

        // Armor reduces incoming damage.
        engine.inventory.armor[1] = ItemStack(item: "iron_chest", count: 1)
        let armor = Float(engine.inventory.armorValue)
        XCTAssertGreaterThan(armor, 0)
        engine.player.health = 100
        engine.damagePlayer(10, source: "test")
        let expected = 10 * max(0.15, 1.0 - armor * 0.032)
        XCTAssertEqual(engine.player.health, 100 - expected, accuracy: 0.05)

        // Hunger drains over time. With food in the body, health regenerates slowly.
        engine.player.health = 50
        engine.player.hunger = 90
        engine.paused = false
        engine.update(PlayerInput(), dt: 1.0)
        engine.paused = true
        XCTAssertGreaterThan(engine.player.health, 50, "Health regenerates when hunger is above 35")
        XCTAssertLessThan(engine.player.hunger, 90, "Hunger drains during play")

        // With zero hunger there is no regeneration, and starvation hurts.
        engine.player.health = 50
        engine.player.hunger = 0
        engine.paused = false
        engine.update(PlayerInput(), dt: 1.0)
        engine.paused = true
        XCTAssertLessThan(engine.player.health, 50, "Starvation damages the player")
        XCTAssertGreaterThan(engine.player.health, 0)
    }

    // MARK: 4. Survival: weapons and creatures

    func testWeaponDurabilityAmmoShieldAndCreatureAttack() {
        let engine = GameEngine(seed: 12345, mode: .survival)
        engine.paused = true
        // A hostile creature in front of the player is used as the weapon target.
        let target = GameEntity(kind: .mirejaw, position: engine.player.position + SIMD3(0, 0, 1.4), health: EntityKind.mirejaw.maxHealth)
        engine.entities.append(target)
        let targetID = target.id
        let startHealth = target.health

        // Melee weapon: iron blade hits for 18 and loses 2 durability.
        XCTAssertEqual(engine.inventory.add("blade_iron", count: 1, durability: 100), 0)
        guard let bladeSlot = engine.inventory.slots.firstIndex(where: { $0.item == "blade_iron" }) else {
            XCTFail("Blade missing")
            return
        }
        engine.moveSlotToQuick(bladeSlot, quickIndex: 7)
        engine.selectQuick(7)
        engine.attack(targetID: targetID)
        guard let afterHit = engine.entities.firstIndex(where: { $0.id == targetID }) else {
            XCTFail("Target vanished")
            return
        }
        XCTAssertEqual(startHealth - engine.entities[afterHit].health, 18, accuracy: 0.01)
        XCTAssertEqual(engine.inventory.selectedStack.durability, 98, "A weapon loses durability when it hits a hostile creature")

        // Attack cooldown blocks an immediate second hit.
        let healthAfterFirst = engine.entities[afterHit].health
        engine.attack(targetID: targetID)
        XCTAssertEqual(engine.entities[afterHit].health, healthAfterFirst)

        // Bow needs ammunition; with an arrow it deals its damage and uses one arrow.
        XCTAssertEqual(engine.inventory.add("shortbow_wood", count: 1, durability: 100), 0)
        guard let bowSlot = engine.inventory.slots.firstIndex(where: { $0.item == "shortbow_wood" }) else {
            XCTFail("Bow missing")
            return
        }
        engine.moveSlotToQuick(bowSlot, quickIndex: 6)
        engine.selectQuick(6)
        engine.elapsed += 2.0
        engine.attack(targetID: targetID)
        guard let afterNoAmmo = engine.entities.firstIndex(where: { $0.id == targetID }) else {
            XCTFail("Target vanished after no-ammo attempt")
            return
        }
        XCTAssertEqual(engine.entities[afterNoAmmo].health, healthAfterFirst, "A bow without arrows does not fire")
        XCTAssertEqual(engine.inventory.add("flare_arrow", count: 2), 0)
        engine.elapsed += 2.0
        engine.attack(targetID: targetID)
        guard let afterBow = engine.entities.firstIndex(where: { $0.id == targetID }) else {
            XCTFail("Target vanished after bow hit")
            return
        }
        XCTAssertEqual(healthAfterFirst - engine.entities[afterBow].health, 7, accuracy: 0.01)
        XCTAssertEqual(engine.inventory.count(of: "flare_arrow"), 1)

        // A raised shield cuts damage to 30% and is consumed.
        XCTAssertEqual(engine.inventory.add("shield_wood", count: 1), 0)
        guard let shieldSlot = engine.inventory.slots.firstIndex(where: { $0.item == "shield_wood" }) else {
            XCTFail("Shield missing")
            return
        }
        engine.moveSlotToQuick(shieldSlot, quickIndex: 5)
        engine.selectQuick(5)
        engine.player.health = 100
        engine.player.shieldBlockTimer = 1.0
        engine.damagePlayer(10, source: "test")
        XCTAssertEqual(engine.player.health, 97, accuracy: 0.01)
        XCTAssertEqual(engine.player.shieldBlockTimer, 0)

        // The same mirejaw, now winding up next to the player, hurts the player.
        guard let mawIndex = engine.entities.firstIndex(where: { $0.id == targetID }) else {
            XCTFail("Mirejaw vanished")
            return
        }
        engine.entities[mawIndex].position = engine.player.position + SIMD3(0, 0, 1.4)
        engine.entities[mawIndex].state = .windup
        engine.entities[mawIndex].stateTimer = 0
        engine.entities[mawIndex].attackTimer = 0
        engine.player.health = 100
        engine.player.hunger = 100
        engine.player.flying = true
        engine.time = 0.1 // daytime: no new night spawns during this step
        engine.paused = false
        engine.update(PlayerInput(), dt: 0.05)
        engine.paused = true
        XCTAssertLessThan(engine.player.health, 100, "A mirejaw attack damages the player")
        XCTAssertEqual(engine.player.health, 89, accuracy: 0.25)
    }

    // MARK: Mesh winding

    func testMeshWindingNormalsPointOutward() {
        let world = World(seed: 42)
        let data = world.buildMesh(ChunkCoordinate(x: 0, y: 2, z: 0))
        var checked = 0
        let buffer = data.opaque
        let verts = buffer.vertices
        let inds = buffer.indices
        var i = 0
        while i + 2 < inds.count {
            let i0 = Int(inds[i]), i1 = Int(inds[i + 1]), i2 = Int(inds[i + 2])
            let p0 = SIMD3<Float>(verts[i0].x, verts[i0].y, verts[i0].z)
            let p1 = SIMD3<Float>(verts[i1].x, verts[i1].y, verts[i1].z)
            let p2 = SIMD3<Float>(verts[i2].x, verts[i2].y, verts[i2].z)
            let face = BlockFace(rawValue: verts[i0].face) ?? .posX
            let normal = face.normal
            let cross = simd_cross(p1 - p0, p2 - p0)
            XCTAssertGreaterThanOrEqual(simd_dot(cross, normal), -0.001, "Winding must point outward")
            checked += 1
            i += 3
        }
        XCTAssertGreaterThan(checked, 100, "Expected terrain triangles")
    }

    // MARK: Avatar editor data

    func testAvatarStyleSavesAndLoadsWithPlayer() throws {
        var player = PlayerState(position: SIMD3(1, 70, 2), fallStartY: 70)
        XCTAssertEqual(player.avatar, AvatarStyle(), "Default avatar look")
        let style = AvatarStyle(skinTone: 5, hairColor: 4, hairStyle: 2, shirtColor: 5, trouserColor: 6, face: 3)
        player.avatar = style
        let data = try JSONEncoder().encode(player)
        let decoded = try JSONDecoder().decode(PlayerState.self, from: data)
        XCTAssertEqual(decoded.avatar, style, "Avatar look survives a save round trip")
        // Older saves without an avatar field fall back to the default look.
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        json.removeValue(forKey: "avatar")
        let legacy = try JSONDecoder().decode(PlayerState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(legacy.avatar, AvatarStyle())
        // Palette lookups clamp out-of-range indexes and return the chosen colours.
        XCTAssertEqual(AvatarStyle(skinTone: 99).skin, AvatarStyle.skinTones.last!)
        XCTAssertEqual(AvatarStyle(shirtColor: -3).shirt, AvatarStyle.shirtColors.first!)
        XCTAssertEqual(style.skin, AvatarStyle.skinTones[5])
        XCTAssertEqual(style.hair, AvatarStyle.hairColors[4])
        XCTAssertEqual(style.trouser, AvatarStyle.trouserColors[6])
    }
}
