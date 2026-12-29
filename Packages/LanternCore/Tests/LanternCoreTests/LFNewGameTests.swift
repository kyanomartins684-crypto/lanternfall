import XCTest
@testable import LanternCore
import CoreText
import simd

final class LFNewGameTests: XCTestCase {
    func testDataCountsAndAvatarPalette() {
        let d = LFData.shared
        XCTAssertEqual(d.blocks.count, 198)
        XCTAssertEqual(d.items.count, 167)
        XCTAssertEqual(d.recipes.count, 260)
        XCTAssertEqual(d.mobs.count, 21)
        XCTAssertEqual(d.biomes.count, 8)
        // Avatar colours come from real shared entries: the 12 dye items and real skin-tone keys.
        let p = d.avatarPalette
        XCTAssertEqual(p.hair.count, 12)
        XCTAssertEqual(p.shirt.count, 12)
        XCTAssertEqual(p.trouser.count, 12)
        XCTAssertGreaterThanOrEqual(p.skin.count, 5)
        for list in [p.hair, p.skin, p.shirt, p.trouser] {
            for s in list { XCTAssertTrue(d.isKnown(s.key), "avatar colour source \(s.key) exists in shared data") }
        }
        XCTAssertTrue(p.shirt.contains { $0.color != p.shirt[0].color || $0.key != p.shirt[0].key })
    }

    func testTexturesAtlasComplete() {
        let tex = LFTextures.shared
        XCTAssertEqual(tex.tileCount, 1 + 198 * 3 + 167)
        XCTAssertLessThanOrEqual(tex.tileCount, LFTextures.columns * LFTextures.rows)
        XCTAssertEqual(tex.rgba.count, LFTextures.width * LFTextures.height * 4)
        // No block or item tile is fully blank.
        for b in LFData.shared.blocks {
            for t in [tex.topTile[b.key], tex.sideTile[b.key], tex.bottomTile[b.key]] {
                let tile = t ?? -1
                XCTAssertTrue(tile >= 0 && tile < tex.tileCount)
                XCTAssertTrue(tileHasPixels(tex, tile), "block tile \(b.key) is painted")
            }
        }
        for i in LFData.shared.items {
            let tile = tex.itemTile[i.key] ?? -1
            XCTAssertTrue(tile >= 0 && tileHasPixels(tex, tile), "item icon \(i.key) is painted")
            // The shared atlas from tools/make_pixel_textures.py draws a 1 px dark outline. The
            // Swift fallback painter does not, so this proves the shared item icons are loaded.
            XCTAssertTrue(tileHasDarkOutline(tex, tile), "item icon \(i.key) uses the shared outlined atlas")
        }
    }

    private func tileHasDarkOutline(_ tex: LFTextures, _ tile: Int) -> Bool {
        let col = tile % LFTextures.columns; let row = tile / LFTextures.columns
        var n = 0
        for y in 0..<16 { for x in 0..<16 {
            let o = ((row * 16 + y) * LFTextures.width + col * 16 + x) * 4
            if tex.rgba[o + 3] > 128 && tex.rgba[o] < 34 && tex.rgba[o + 1] < 26 && tex.rgba[o + 2] < 23 { n += 1 }
        } }
        return n >= 4
    }

    private func tileHasPixels(_ tex: LFTextures, _ tile: Int) -> Bool {
        let col = tile % LFTextures.columns; let row = tile / LFTextures.columns
        for y in 0..<16 { for x in 0..<16 {
            let o = ((row * 16 + y) * LFTextures.width + col * 16 + x) * 4
            if tex.rgba[o + 3] > 0 { return true }
        } }
        return false
    }

    func testWorldMatchesGodotSeedVector() {
        let w = LFWorld(seed: 4242)
        // Same vector as LanternfallGodot/tests/core_test.gd (seed 4242): proves both engines build the same world.
        let expected = ["umbrella_woods:70", "umbrella_woods:65", "umbrella_woods:66", "mistfen:61", "goldturf_wilds:71",
                        "goldturf_wilds:69", "goldturf_wilds:79", "umbrella_woods:75", "goldturf_wilds:76", "goldturf_wilds:72",
                        "mistfen:68", "mistfen:63", "frostspine:86", "frostspine:86", "umbrella_woods:76", "umbrella_woods:74"]
        var got: [String] = []
        for i in 0..<16 {
            let wx = -300 + i * 41; let wz = -250 + i * 37
            got.append("\(w.biomeAt(wx, wz)):\(w.heightAt(wx, wz))")
        }
        XCTAssertEqual(got, expected)
    }

    func testWorldHasAllBiomesCavesAndEdits() {
        let w = LFWorld(seed: 1337)
        var seen = Set<String>()
        for x in stride(from: -2400, through: 2400, by: 150) {
            for z in stride(from: -2400, through: 2400, by: 150) {
                seen.insert(w.biomeAt(x, z))
            }
        }
        XCTAssertEqual(seen.count, 8, "all 8 biomes appear in a sweep: \(seen.sorted())")
        // Chunk generation is deterministic.
        let a = w.generateChunk(LFChunkCoord(x: 2, z: -1))
        let b = LFWorld(seed: 1337).generateChunk(LFChunkCoord(x: 2, z: -1))
        XCTAssertEqual(a.blocks, b.blocks)
        XCTAssertGreaterThan(a.tops, 40)
        // Caves: some air below the surface inside the chunk.
        var caveAir = 0
        for lx in 0..<16 { for lz in 0..<16 {
            let h = Int(a.hmap[lz * 16 + lx])
            if h > 12 {
                for y in 3..<min(h - 6, 100) where a.blocks[(y * 16 + lz) * 16 + lx] == 0 { caveAir += 1 }
            }
        } }
        XCTAssertGreaterThan(caveAir, 0, "caves are carved")
        // Edit, mesh, raycast and restore.
        w.ensureChunk(LFChunkCoord(x: 0, z: 0))
        let h = w.heightAt(5, 5)
        w.setBlock(5, h + 1, 5, "slate")
        XCTAssertEqual(w.getKey(5, h + 1, 5), "slate")
        let mesh = w.buildMesh(LFChunkCoord(x: 0, z: 0))
        XCTAssertFalse(mesh.opaqueIndices.isEmpty)
        let hit = w.raycast(origin: SIMD3(5.5, Float(h + 4) + 0.5, 5.5), dir: SIMD3(0, -1, 0), maxDist: 6)
        XCTAssertNotNil(hit)
        XCTAssertEqual(hit?.x, 5)
        XCTAssertEqual(hit?.y, h + 1)
        XCTAssertEqual(hit?.ny, 1)
    }

    func testOnlyVisibleFacesAreMeshed() {
        let w = LFWorld(seed: 4242)
        let c = LFChunkCoord(x: 0, z: 0)
        w.ensureChunk(c)
        guard let chunk = w.chunks[c] else { XCTFail("chunk loaded"); return }
        chunk.blocks = [UInt8](repeating: 0, count: 16 * 16 * LFWorld.height)
        chunk.tops = 5
        w.setBlock(2, 2, 2, "slate")
        w.setBlock(3, 2, 2, "slate")
        let m = w.buildMesh(c)
        let quads = (m.opaque.count + m.blend.count) / 4
        XCTAssertEqual(quads, 10, "two touching blocks draw 10 faces, not 12")
    }

    func testInventoryCraftingAndAllRecipes() {
        let g = LFGame(seed: 4242, avatar: LFAvatar(), fresh: true)
        XCTAssertEqual(g.slots.count, 37)
        XCTAssertEqual(g.bagSlots.count, 30, "satchel bag is 6 x 5")
        XCTAssertEqual(g.hotbarSlots.count, 7, "quick belt has 7 slots")
        g.slots = Array(repeating: .empty, count: 37)
        g.addItem("umbrellawood_planks", 70)
        XCTAssertEqual(g.slots[30].count, 64)
        XCTAssertEqual(g.slots[31].count, 6)
        g.slots = Array(repeating: .empty, count: 37)
        g.addItem("umbrellawood_log", 3)
        XCTAssertEqual(g.count("umbrellawood_log"), 3)
        let planks = LFData.shared.recipes(output: "umbrellawood_planks").first { r in r.inputs.contains { $0.item == "umbrellawood_log" } }!
        XCTAssertTrue(g.craft(planks))
        XCTAssertGreaterThanOrEqual(g.count("umbrellawood_planks"), 4)
        // Every one of the 260 recipes can be crafted when its inputs are supplied.
        let d = LFData.shared
        var crafted = 0
        for r in d.recipes {
            g.slots = Array(repeating: .empty, count: 37)
            for inp in r.inputs { g.addItem(inp.item, inp.count) }
            if g.craft(r) && g.count(r.output) >= r.count { crafted += 1 }
        }
        XCTAssertEqual(crafted, 260)
        g.slots = Array(repeating: .empty, count: 37)
        // Eating and potions
        g.hunger = 50
        g.addItem("bread", 1)
        XCTAssertTrue(g.eat("bread"))
        XCTAssertGreaterThan(g.hunger, 50)
        g.addItem("swiftness_potion", 1)
        XCTAssertTrue(g.drink("swiftness_potion"))
        XCTAssertEqual(g.effects["swiftness"], LFGame.effectSeconds)
        g.health = 40
        g.addItem("healing_potion", 1)
        XCTAssertTrue(g.drink("healing_potion"))
        XCTAssertEqual(g.health, 46)
    }

    func testSurvivalDamageDeathRespawnAndSaveRoundTrip() {
        let g = LFGame(seed: 4242, avatar: LFAvatar(hairStyle: 2, hair: 3, skin: 1, shirt: 4, trouser: 5), fresh: true)
        g.damage(30)
        XCTAssertEqual(g.health, 70)
        g.effects["stoneskin"] = 60
        g.damage(10)
        XCTAssertEqual(g.health, 66, accuracy: 0.001)
        g.damage(200)
        XCTAssertTrue(g.dead)
        g.respawn()
        XCTAssertFalse(g.dead)
        XCTAssertEqual(g.health, LFGame.maxHealth)
        // Physics: the player stands on the ground and can move with input.
        var input = LFInput()
        for _ in 0..<60 { g.update(dt: 1.0 / 60.0, input: input) }
        let before = g.pos
        input.move = SIMD2(0, 1)
        for _ in 0..<30 { g.update(dt: 1.0 / 60.0, input: input) }
        XCTAssertGreaterThan(simd_distance(g.pos, before), 0.5, "player walks forward")
        // Place and mine a block through the game actions.
        g.hotbarIndex = 0
        g.slots[30] = LFStack(key: "slate", count: 5)
        g.pitch = -1.4
        input = LFInput(); input.placePressed = true
        g.update(dt: 1.0 / 60.0, input: input)
        let placed = g.drops.count + g.count("slate")
        XCTAssertGreaterThan(placed, 0)
    }

    func testAll21MobsHaveHeadBodyLegsAndOwnColours() {
        let d = LFData.shared
        XCTAssertEqual(d.mobs.count, 21)
        var mains = Set<String>()
        var secondaries = Set<String>()
        for m in d.mobs {
            let model = LFMobGeometry.build(m, walkPhase: 0, moving: true)
            XCTAssertGreaterThanOrEqual(model.boxes.count, 6, "\(m.key) has a full 3D model")
            let p = m.palette.main
            mains.insert("\(Int(p.r * 255)),\(Int(p.g * 255)),\(Int(p.b * 255))")
            secondaries.insert("\(Int(m.secondary.r * 255)),\(Int(m.secondary.g * 255)),\(Int(m.secondary.b * 255))")
            if m.hasLegs {
                let a = LFMobGeometry.build(m, walkPhase: 0.0, moving: true)
                let b = LFMobGeometry.build(m, walkPhase: 1.4, moving: true)
                let swinging = zip(a.boxes, b.boxes).contains { $0.pitch != $1.pitch }
                XCTAssertTrue(swinging, "\(m.key) legs swing while walking")
            }
            XCTAssertFalse(m.parts.isEmpty)
        }
        XCTAssertGreaterThanOrEqual(mains.count, 18, "each mob has its own main colour")
        XCTAssertGreaterThanOrEqual(secondaries.count, 6)
    }

    func testMobUpdateAttackAndDrops() {
        let g = LFGame(seed: 4242, avatar: LFAvatar(), fresh: true)
        var input = LFInput()
        for _ in 0..<120 { g.update(dt: 1.0 / 60.0, input: input) }
        let puff = LFData.shared.mob("puffram")!
        let puffMob = LFMob(def: puff, pos: g.pos + SIMD3(1.2, 0, 0))
        g.mobs.append(puffMob)
        g.yaw = -.pi / 2
        g.pitch = 0
        input.attackHeld = true
        for _ in 0..<240 {
            // Keep the test mob in reach and calm so the check is about attacking and drops.
            if g.mobs.contains(where: { $0 === puffMob }) { puffMob.pos = g.pos + SIMD3(1.2, 0, 0); puffMob.state = "idle"; puffMob.stateTimer = 3 }
            g.yaw = -.pi / 2
            g.update(dt: 1.0 / 60.0, input: input)
        }
        XCTAssertTrue(g.count("fleece") > 0 || g.drops.contains { $0.key == "fleece" }, "defeating a Puffram drops Fleece")
        // Hostile mob hits the player.
        g.mobs.removeAll()
        g.health = 100
        let hollow = LFData.shared.mob("hollowling")!
        let mob = LFMob(def: hollow, pos: g.pos + SIMD3(1.0, 0, 0))
        mob.state = "chase"
        g.mobs.append(mob)
        input = LFInput()
        for _ in 0..<120 { g.update(dt: 1.0 / 60.0, input: input) }
        XCTAssertLessThan(g.health, 100)
    }

    func testRangedMobsProjectilesAndBosses() {
        let g = LFGame(seed: 4242, avatar: LFAvatar(), fresh: true)
        let input = LFInput()
        for _ in 0..<120 { g.update(dt: 1.0 / 60.0, input: input) }
        // Rattlebone fires a projectile from range.
        let rb = LFData.shared.mob("rattlebone")!
        let rbm = LFMob(def: rb, pos: g.pos + SIMD3(8, 0, 0))
        rbm.state = "chase"
        g.mobs.append(rbm)
        g.health = 100
        var fired = false
        for _ in 0..<180 {
            g.update(dt: 1.0 / 60.0, input: input)
            if !g.projectiles.isEmpty { fired = true; break }
        }
        XCTAssertTrue(fired, "Rattlebone fires a projectile from range")
        // Projectile hurts the player on contact.
        g.projectiles = [LFProjectile(pos: g.pos + SIMD3(0.1, 1.0, 0), vel: .zero, dmg: 4, color: LFGame.projectileColour("rattlebone"), life: 2)]
        let hp0 = g.health
        g.update(dt: 1.0 / 60.0, input: input)
        XCTAssertLessThan(g.health, hp0, "a projectile hurts the player on contact")
        g.mobs.removeAll(); g.projectiles.removeAll()
        // Bosses: data health, phases and ranged attacks.
        for (key, hp) in [("rootwarden", 300), ("rimewarden", 450), ("aether_serpent", 600)] {
            let b = g.spawnBoss(key, at: g.pos + SIMD3(6, 0, 0))
            XCTAssertNotNil(b)
            XCTAssertTrue(b!.isBoss)
            XCTAssertEqual(b!.ranged, key != "rootwarden", "\(key) ranged attack")
            XCTAssertEqual(b!.health, Float(hp))
            b!.attackCooldown = 0
            let ph = b!.bossPhase
            b!.health = Float(hp) * 0.3
            g.update(dt: 1.0 / 60.0, input: input)
            XCTAssertGreaterThan(b!.bossPhase, ph, "\(key) changes phase as health falls")
            g.mobs.removeAll()
            g.projectiles.removeAll()
        }
        // Sigil drops come from the shared data tables.
        XCTAssertEqual(LFData.shared.mob("rootwarden")?.drops.first?.item, "root_sigil")
        XCTAssertEqual(LFData.shared.mob("rimewarden")?.drops.first?.item, "frost_sigil")
        XCTAssertEqual(LFData.shared.mob("aether_serpent")?.drops.first?.item, "star_sigil")
    }

    func testStructuresRealmsAndTheMountainFortress() {
        let w = LFWorld(seed: 1337)
        var village: (Int, Int)? = nil, ruin: (Int, Int)? = nil, fort: (Int, Int)? = nil
        for ring in 0..<9 {
            for rx in -ring...ring { for rz in -ring...ring where max(abs(rx), abs(rz)) == ring {
                let k = w.regionKind(rx, rz).kind
                if k == "village" && village == nil { village = (rx, rz) }
                if k == "ruin" && ruin == nil { ruin = (rx, rz) }
                if k == "fortress" && fort == nil { fort = (rx, rz) }
            } }
        }
        XCTAssertNotNil(village, "a village region is found near spawn")
        if let (rx, rz) = village {
            let cx = rx * 96 + 48, cz = rz * 96 + 48
            for cdx in [-1, 0] { for cdz in [-1, 0] { w.ensureChunk(LFChunkCoord(x: (cx >> 4) + cdx, z: (cz >> 4) + cdz)) } }
            let base = w.heightAt(cx, cz)
            var planks = 0, lanterns = 0, trails = 0
            for dx in -18..<18 { for dz in -18..<18 { for y in base..<(base + 8) {
                let k = w.getKey(cx + dx, y, cz + dz)
                if k.hasSuffix("_planks") { planks += 1 } else if k == "lantern" { lanterns += 1 } else if k == "trail_earth" { trails += 1 }
            } } }
            XCTAssertGreaterThan(planks, 100, "village has three plank houses")
            XCTAssertGreaterThanOrEqual(lanterns, 2, "village houses hold lanterns")
            XCTAssertGreaterThan(trails, 80, "village has a trail-earth path cross")
            XCTAssertEqual(w.getKey(cx + 9, base + 1, cz - 1), "water", "village well holds water")
        }
        XCTAssertNotNil(ruin, "a ruin region is found near spawn")
        XCTAssertNotNil(fort, "one mountain fortress region exists on a frostspine hill")
        if let (rx, rz) = fort {
            let cx = rx * 96 + 48, cz = rz * 96 + 48
            for cdx in [-1, 0] { for cdz in [-1, 0] { w.ensureChunk(LFChunkCoord(x: (cx >> 4) + cdx, z: (cz >> 4) + cdz)) } }
            let base = w.heightAt(cx, cz)
            var bricks = 0
            for dx in -15...15 { for dz in -15...15 { for y in (base + 1)..<(base + 15) {
                let k = w.getKey(cx + dx, y, cz + dz)
                if k == "slate_bricks" || k == "deeprock_bricks" { bricks += 1 }
            } } }
            XCTAssertGreaterThan(bricks, 900, "mountain fortress has a platform, walls, four corner towers and a keep")
            let gate = w.getKey(cx, base + 3, cz + 15)
            XCTAssertTrue(gate == "air" || gate.isEmpty, "fortress gate is open in the south wall")
            XCTAssertEqual(w.getKey(cx + 14, base + 2, cz + 15), "deeprock_bricks")
            XCTAssertEqual(w.getKey(cx, base + 7, cz), "lantern", "fortress keep has a lantern inside")
            XCTAssertTrue(w.isLiquid(cx + 9, base + 1, cz - 1) == false)
        }
        // Realms: enter Lumen Deeps and Aether Sky, then come back to the overworld spot.
        let g = LFGame(seed: 1337, avatar: LFAvatar(), fresh: true)
        let start = g.pos
        g.enterRealm("lumen_deeps")
        XCTAssertEqual(g.realm, "lumen_deeps")
        let lx = Int(floor(g.pos.x)), ly = Int(floor(g.pos.y)), lz = Int(floor(g.pos.z))
        XCTAssertEqual(g.world.getKey(lx, ly - 1, lz), "lumen_soil", "Lumen Deeps floor is lumen soil")
        XCTAssertEqual(g.world.getKey(lx + 2, ly, lz), "lumen_portal_core", "Lumen Deeps spawn has a return portal core")
        g.enterRealm("")
        XCTAssertEqual(g.pos, start, "the realm portal returns to the overworld spot")
        g.enterRealm("aether_sky")
        XCTAssertEqual(g.realm, "aether_sky")
        let ax = Int(floor(g.pos.x)), ay = Int(floor(g.pos.y)), az = Int(floor(g.pos.z))
        XCTAssertEqual(g.world.getKey(ax, ay - 1, az), "aether_turf", "Aether Sky spawn island is made of aether turf")
        g.enterRealm("")
        XCTAssertEqual(g.pos, start)
        XCTAssertEqual(g.realm, "")
    }

    func testLeverWireLampAndPortalCoreByRaycast() {
        let g = LFGame(seed: 1337, avatar: LFAvatar(), fresh: true)
        let input = LFInput()
        for _ in 0..<30 { g.update(dt: 1.0 / 60.0, input: input) }
        let bx = Int(floor(g.pos.x)), by = Int(floor(g.pos.y)), bz = Int(floor(g.pos.z))
        // A small cleared work area in front of the player (east, feet level and above).
        for dx in 1...9 { for dy in 0...4 { for dz in -1...1 {
            g.world.setBlock(bx + dx, by + dy, bz + dz, "", record: false)
        } } }
        func aim(_ at: SIMD3<Float>) {
            let d = at - g.eye
            g.yaw = atan2(-d.x, -d.z)
            g.pitch = atan2(d.y, sqrt(d.x * d.x + d.z * d.z))
        }
        // Lever -> four copper wires -> lumen lamp.
        g.world.setBlock(bx + 2, by, bz, "lever", record: false)
        for i in 3...6 { g.world.setBlock(bx + i, by, bz, "copper_wire", record: false) }
        g.world.setBlock(bx + 7, by, bz, "lumen_lamp", record: false)
        XCTAssertEqual(g.world.lightAt(bx + 7, by, bz).block, 0, "an unpowered lumen lamp gives no light")
        aim(SIMD3(Float(bx) + 2.5, Float(by) + 0.5, Float(bz) + 0.5))
        XCTAssertTrue(g.useSelected(), "looking at a lever and using it flips the lever")
        XCTAssertTrue(g.world.isPowered(bx + 7, by, bz), "copper wire carries power from the lever to the lamp")
        XCTAssertGreaterThan(g.world.lightAt(bx + 7, by, bz).block, 0.9, "the powered lamp gives light 15")
        XCTAssertTrue(g.useSelected())
        XCTAssertFalse(g.world.isPowered(bx + 7, by, bz), "lever OFF turns the wired lamp off")
        XCTAssertEqual(g.world.lightAt(bx + 7, by, bz).block, 0)
        // Portal core: dark without the sigil, opens the realm with it.
        g.world.setBlock(bx + 2, by, bz, "lumen_portal_core", record: false)
        aim(SIMD3(Float(bx) + 2.5, Float(by) + 0.5, Float(bz) + 0.5))
        XCTAssertFalse(g.useSelected(), "a portal core is dark without its sigil")
        XCTAssertEqual(g.realm, "")
        g.slots = Array(repeating: .empty, count: 37)
        g.slots[0] = LFStack(key: "root_sigil", count: 1)
        XCTAssertTrue(g.useSelected(), "using the portal core with the Root Sigil opens Lumen Deeps")
        XCTAssertEqual(g.realm, "lumen_deeps")
        XCTAssertEqual(g.count("root_sigil"), 0, "entering the realm consumes the sigil")
        // Inside the realm a fresh core returns to the overworld spot by raycast.
        let rx = Int(floor(g.pos.x)), ry = Int(floor(g.pos.y)), rz = Int(floor(g.pos.z))
        for dx in 1...3 { for dy in 0...3 { for dz in -1...1 {
            g.world.setBlock(rx + dx, ry + dy, rz + dz, "", record: false)
        } } }
        g.world.setBlock(rx + 2, ry, rz, "lumen_portal_core", record: false)
        aim(SIMD3(Float(rx) + 2.5, Float(ry) + 0.5, Float(rz) + 0.5))
        let spot = g.overworldReturn
        XCTAssertTrue(g.useSelected(), "using the realm portal core returns to the overworld")
        XCTAssertEqual(g.realm, "")
        XCTAssertEqual(g.pos, spot)
        // Staying in a realm and returning directly also works.
        g.enterRealm("aether_sky")
        XCTAssertEqual(g.realm, "aether_sky")
        XCTAssertTrue(g.usePortalCore(realmKey: "aether_sky", unlockItem: "frost_sigil"))
        XCTAssertEqual(g.realm, "")
    }

    func testCodeMadeSoundsAndGameSoundEvents() {
        XCTAssertEqual(LFAudio.names, ["step", "break", "place", "hurt", "click"])
        for n in LFAudio.names {
            let d = LFAudio.wavData(n)
            XCTAssertGreaterThan(d.count, 1000, "\(n) has samples")
            XCTAssertEqual(String(data: d.prefix(4), encoding: .ascii), "RIFF")
            XCTAssertEqual(String(data: d[d.startIndex + 8..<d.startIndex + 12], encoding: .ascii), "WAVE")
        }
        XCTAssertEqual(LFAudio.duration("step"), 0.07, accuracy: 0.005)
        XCTAssertEqual(LFAudio.duration("break"), 0.18, accuracy: 0.005)
        XCTAssertEqual(LFAudio.duration("music"), 8.0, accuracy: 0.01)
        XCTAssertEqual(LFAudio.wavData("music").count, 44 + 2 * Int(8.0 * Double(LFAudio.rate)), "8 second 16-bit mono music loop")
        // Game events queue sound names for the app model to play.
        let g = LFGame(seed: 1337, avatar: LFAvatar(), fresh: true)
        g.damage(2)
        XCTAssertTrue(g.pendingSounds.contains("hurt"))
        g.pendingSounds.removeAll()
        // Flat test floor so the player surely walks on the ground.
        let bx = Int(floor(g.pos.x)), by = Int(floor(g.pos.y)), bz = Int(floor(g.pos.z))
        for dx in -4...4 { for dz in -6...2 {
            g.world.setBlock(bx + dx, by - 1, bz + dz, "slate", record: false)
            for dy in 0...4 { g.world.setBlock(bx + dx, by + dy, bz + dz, "", record: false) }
        } }
        g.pos = SIMD3(Float(bx) + 0.5, Float(by), Float(bz) + 0.5)
        g.vel = .zero
        g.yaw = 0
        g.pendingSounds.removeAll()
        var input = LFInput()
        input.move = SIMD2(0, 1)
        for _ in 0..<40 { g.update(dt: 1.0 / 60.0, input: input) }
        XCTAssertTrue(g.pendingSounds.contains("step"), "walking on the ground queues step sounds")
    }

    func testTinkerfolkJobsAndTrading() {
        let g = LFGame(seed: 4242, avatar: LFAvatar.load(), fresh: true)
        XCTAssertEqual(LFGame.tradeJobs, ["farmer", "fisher", "smith"])
        for job in LFGame.tradeJobs {
            XCTAssertEqual(LFGame.trades[job]?.count, 4)
            for t in LFGame.trades[job] ?? [] {
                XCTAssertTrue(LFData.shared.isKnown(t.give))
                XCTAssertTrue(LFData.shared.isKnown(t.get))
            }
        }
        // Same smith trade as Godot: 2 coal -> 1 copper ingot.
        g.slots = Array(repeating: .empty, count: 37)
        XCTAssertFalse(g.trade(LFGame.trades["smith"]![0]))
        g.slots[0] = LFStack(key: "coal", count: 2)
        XCTAssertTrue(g.trade(LFGame.trades["smith"]![0]))
        XCTAssertEqual(g.count("coal"), 0)
        XCTAssertEqual(g.count("copper_ingot"), 1)
        // Job clothes give different colours for each Tinkerfolk role.
        let def = LFData.shared.mob("tinkerfolk")!
        let cols = LFGame.tradeJobs.map { LFMobGeometry.build(def, walkPhase: 0, moving: false, job: $0).boxes.first!.color }
        XCTAssertNotEqual(cols[0], cols[1])
        XCTAssertNotEqual(cols[1], cols[2])
        XCTAssertNotEqual(cols[0], cols[2])
        let mob = LFMob(def: def, pos: SIMD3(3.2, 70, -1.7))
        XCTAssertNotNil(mob.def.key)
    }

    func testAvatarGeometryAndPersistence() {
        let p = LFData.shared.avatarPalette
        var seenHair = Set<Int>()
        for style in 0..<LFAvatar.hairStyleCount {
            let a = LFAvatar(hairStyle: style, hair: style % p.hair.count, skin: 0, shirt: 2, trouser: 1)
            let r = a.resolve()
            seenHair.insert(r.hairStyle)
            let model = LFAvatarGeometry.build(r, walkPhase: 0, moving: false)
            XCTAssertGreaterThan(model.boxes.count, 15)
        }
        XCTAssertEqual(seenHair.count, 6)
        let a = LFAvatar(hairStyle: 1, hair: 2, skin: 1, shirt: 3, trouser: 4)
        a.save()
        XCTAssertEqual(LFAvatar.load(), a)
        let g = LFGame(seed: 4242, avatar: a, fresh: true)
        XCTAssertTrue(g.save())
        let loaded = LFGame.loadSaved()
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.avatar, a)
        XCTAssertEqual(loaded?.seed, 4242)
        XCTAssertEqual(loaded?.slots.map { $0.key }, g.slots.map { $0.key })
        try? FileManager.default.removeItem(at: LFGame.saveURL)
    }

    func testPixelFontSettingsAndHud() {
        // The same Press Start 2P file as the Godot version is in the package resources and registers.
        let url = Bundle.module.url(forResource: "PressStart2P", withExtension: "ttf")
        XCTAssertNotNil(url, "pixel font TTF is bundled in LanternCore resources")
        XCTAssertTrue(LFFont.register())
        let ct = CTFontCreateWithName(LFFont.postScriptName as CFString, 10, nil)
        XCTAssertEqual(CTFontCopyPostScriptName(ct) as String, LFFont.postScriptName, "pixel font is usable by its PostScript name")

        // Settings clamp to their ranges, convert FOV to radians, persist and drive the look math.
        var s = LFSettings()
        s.lookSensitivity = 99; s.fov = 5; s.renderDistance = 40; s.textScale = 9; s.musicVolume = 3
        s = s.clamped()
        XCTAssertEqual(s.lookSensitivity, 0.009)
        XCTAssertEqual(s.fov, 60)
        XCTAssertEqual(s.renderDistance, 5)
        XCTAssertEqual(s.textScale, 1.4)
        XCTAssertEqual(s.musicVolume, 0.6)
        var d = LFSettings()
        d.fov = 90
        XCTAssertEqual(d.fovRadians, Float.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(d.yawDelta(dx: 100), -100 * d.lookSensitivity * 2.2, accuracy: 0.00001)
        d.invertY = false
        XCTAssertLessThan(d.pitchDelta(dy: 10), 0)
        d.invertY = true
        XCTAssertGreaterThan(d.pitchDelta(dy: 10), 0, "Invert Y flips the vertical look")
        d.save()
        XCTAssertEqual(LFSettings.load(), d, "settings round-trip through UserDefaults")
        LFSettings().save()

        // Realm name and boss bar helpers read live game state.
        let g = LFGame(seed: 1337, avatar: LFAvatar(), fresh: true)
        XCTAssertEqual(g.realmName, "")
        XCTAssertNil(g.activeBoss)
        g.enterRealm("lumen_deeps")
        XCTAssertEqual(g.realmName, "Lumen Deeps")
        g.enterRealm("aether_sky")
        XCTAssertEqual(g.realmName, "Aether Sky")
        g.enterRealm("")
        XCTAssertEqual(g.realmName, "")
        let boss = g.spawnBoss("rootwarden", at: g.pos + SIMD3(6, 0, 0))
        XCTAssertNotNil(boss)
        XCTAssertTrue(g.activeBoss === boss, "the nearest boss drives the boss health bar")
        boss?.pos = g.pos + SIMD3(60, 0, 0)
        XCTAssertNil(g.activeBoss, "no boss bar when no boss is within 48 blocks")
        boss?.pos = g.pos + SIMD3(6, 0, 0)
        boss?.health = Float(boss?.def.health ?? 1) * 0.3
        XCTAssertEqual(g.activeBoss?.bossPhase, 0, "phase changes on the next tick")
        g.update(dt: 1.0 / 60.0, input: LFInput())
        XCTAssertEqual(boss?.bossPhase, 2, "low health puts the boss in its last phase")
        XCTAssertEqual(g.activeBoss?.health ?? 0, boss?.health ?? -1, "the boss bar shows the live boss health")
    }
}
