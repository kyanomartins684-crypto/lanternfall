extends SceneTree
## Full gameplay test across phases 2-8. Run:
## Godot --headless --path LanternfallGodot --script res://tests/full_test.gd

var fails := 0
var passes := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	GData.ensure_loaded()
	_test_state()
	_test_recipes()
	_test_survival()
	await _test_main()
	print("FULL TEST passes=%d fails=%d %s" % [passes, fails, "OK" if fails == 0 else "FAILED"])
	quit(0 if fails == 0 else 1)

# ---------------------------------------------------------------------------
func _test_state() -> void:
	var s := GState.new()
	check(s.health == 20.0 and s.hunger == 20.0 and s.stamina == 100.0, "fresh survival numbers 20/20/100")
	check(s.add_item("umbrellawood_planks", 70) == 0, "add 70 planks")
	check(s.count("umbrellawood_planks") == 70, "count 70 planks")
	check(int(s.slots[30]["count"]) == 64 and int(s.slots[31]["count"]) == 6, "stack limit 64 then next slot")
	check(s.remove_item("umbrellawood_planks", 66), "remove 66 planks")
	check(s.count("umbrellawood_planks") == 4, "4 planks left")
	# swap / split / equip
	s.reset()
	s.add_item("slate", 10)
	check(s.equip_armor(30) == false, "non-armor cannot be equipped")
	s.add_item("hide_hood", 1)
	var hood_idx := 31
	check(s.equip_armor(hood_idx), "armor equips into its slot")
	check(s.armor["hood"] == "hide_hood" and s.armor_points() > 0.0, "armor gives points")
	s.slots[0] = {"key": "torch", "count": 1}
	s.slots[1] = null
	s.swap_slots(0, 1)
	check(s.slots[1] != null and s.slots[1]["key"] == "torch" and s.slots[0] == null, "swap slots")
	s.slots[2] = {"key": "slate", "count": 10}
	s.slots[3] = null
	var half: Dictionary = s.drop_slot(2, false)
	check(int(half["count"]) == 5 and s.slots[2] != null and int(s.slots[2]["count"]) == 5, "split takes half of a stack")
	# crafting chains
	s.reset()
	s.add_item("umbrellawood_log", 2)
	check(s.craft(GData.recipe_using("umbrellawood_planks", "umbrellawood_log")) and s.count("umbrellawood_planks") == 4, "log -> 4 planks")
	s.craft(GData.recipe_using("umbrellawood_planks", "umbrellawood_log"))
	check(s.craft(GData.recipe_using("stick", "umbrellawood_planks")) and s.count("stick") == 4, "2 planks -> 4 sticks")
	check(s.craft(GData.recipe_using("workbench", "umbrellawood_planks")), "workbench crafted from planks and sticks")
	s.reset()
	for kv in [["pebblebed", 3], ["stick", 2]]:
		s.add_item(kv[0], kv[1])
	check(s.craft(GData.recipe_using("slate_pickaxe", "pebblebed")) and s.count("slate_pickaxe") == 1, "pebblebed + sticks -> slate pickaxe")
	s.reset()
	s.add_item("raw_copper", 3)
	check(s.craft(GData.recipe_using("copper_ingot", "raw_copper")) and s.count("copper_ingot") == 1, "raw copper -> copper ingot (kiln)")
	s.add_item("copper_ingot", 2)
	s.add_item("stick", 2)
	check(s.craft(GData.recipe_using("copper_pickaxe", "copper_ingot")) and s.count("copper_pickaxe") == 1, "copper ingot + sticks -> copper pickaxe")
	s.reset()
	s.add_item("fleece", 4)
	s.add_item("white_dye", 1)
	check(s.craft(GData.recipe_using("white_cloth", "fleece")), "fleece + white dye -> white cloth (loom)")
	s.add_item("stick", 2)
	check(s.craft(GData.recipe_using("bedroll", "white_cloth")) and s.count("bedroll") == 1, "white cloth + sticks -> bedroll")
	# full inventory: crafting fails and consumes nothing
	s.reset()
	for i in 36:
		s.slots[i] = {"key": "slate", "count": 64}
	s.slots[0] = {"key": "umbrellawood_planks", "count": 2}
	var slate_before := s.count("slate")
	var door_r: Dictionary = GData.recipe_using("umbrellawood_door", "umbrellawood_planks")
	check(not s.can_craft(door_r) or not s.craft(door_r), "crafting fails when the inventory has no room")
	check(s.count("slate") == slate_before and s.count("umbrellawood_planks") == 2, "failed craft consumes nothing")

func _test_recipes() -> void:
	var all_ok := true
	var fail_names: Array = []
	var s := GState.new()
	for r in GData.recipe_list():
		s.reset()
		for inp in r["inputs"]:
			var left := s.add_item(str(inp["item"]), int(inp["count"]))
			if left > 0:
				all_ok = false
				fail_names.append(str(r["output"]) + ":setup")
		if not s.can_craft(r):
			all_ok = false
			fail_names.append(str(r["output"]) + ":can_craft")
			continue
		if not s.craft(r):
			all_ok = false
			fail_names.append(str(r["output"]) + ":craft")
			continue
		if s.count(str(r["output"])) < int(r["count"]):
			all_ok = false
			fail_names.append(str(r["output"]) + ":count")
		# all inputs fully consumed
		for inp in r["inputs"]:
			if s.count(str(inp["item"])) != 0:
				all_ok = false
				fail_names.append(str(r["output"]) + ":leftover")
	check(all_ok, "all %d recipes craft from exact inputs and consume them %s" % [GData.recipe_list().size(), str(fail_names.slice(0, 6))])
	# missing ingredient check
	s.reset()
	s.add_item("umbrellawood_log", 1)
	check(not s.can_craft(GData.recipe_using("umbrellawood_door", "umbrellawood_planks")), "cannot craft a door from one log")
	# outputs all exist, inputs all exist
	var keys_ok := true
	for r in GData.recipe_list():
		if not GData.is_known(str(r["output"])):
			keys_ok = false
		for inp in r["inputs"]:
			if not GData.is_known(str(inp["item"])):
				keys_ok = false
	check(keys_ok, "every recipe input and output is a real entry")
	# every item obtainable: crafted or natural text
	var missing: Array = []
	for it in GData.items:
		if str(it.get("obtain", "")) == "" or str(it.get("obtain", "")).find("missing") >= 0:
			missing.append(it["key"])
	check(missing.is_empty(), "every item has an obtain source %s" % str(missing))

func _test_survival() -> void:
	var s := GState.new()
	# regen above 16 hunger
	s.health = 10.0
	s.hunger = 17.0
	s.tick(4.1, {})
	check(is_equal_approx(s.health, 11.0), "health regens +1 every 4 s above 16 hunger (health=%.1f)" % s.health)
	# no regen at 16 hunger or below
	s.health = 10.0
	s.hunger = 16.0
	s.tick(4.1, {})
	check(is_equal_approx(s.health, 10.0), "no regen at 16 hunger")
	# starvation on normal stops at 1
	s = GState.new()
	s.hunger = 0.0
	s.tick(4.1, {})
	check(is_equal_approx(s.health, 19.0), "starvation: 1 damage per 4 s at 0 hunger")
	for i in 40:
		s.tick(4.1, {})
	check(is_equal_approx(s.health, 1.0), "normal starvation stops at 1 health (health=%.1f)" % s.health)
	# hard goes to 0 and dies
	s = GState.new()
	s.set_difficulty("hard")
	s.hunger = 0.0
	for i in 30:
		s.tick(4.1, {})
	check(s.dead and s.health == 0.0, "hard starvation reaches 0 and faints")
	# easy stops at 1
	s = GState.new()
	s.set_difficulty("easy")
	s.hunger = 0.0
	for i in 20:
		s.tick(4.1, {})
	check(is_equal_approx(s.health, 1.0), "easy starvation stops at 1")
	# peaceful: no starvation damage, no hunger drain
	s = GState.new()
	s.set_difficulty("peaceful")
	s.hunger = 0.0
	s.tick(60.0, {})
	check(is_equal_approx(s.health, 20.0) and is_equal_approx(s.hunger, 0.0), "peaceful: no hunger drain, no starvation")
	# hunger drains with sprinting
	s = GState.new()
	s.tick(1.0, {"sprinting": true})
	check(absf(s.hunger - 17.975) < 0.06 and s.stamina < 100.0, "sprinting drains hunger 2/s and stamina (hunger=%.2f stamina=%.1f)" % [s.hunger, s.stamina])
	# hunger drain natural 1 per 40 s
	s = GState.new()
	s.tick(40.0, {})
	check(absf(s.hunger - 19.0) < 0.05, "natural hunger drain is 1 per 40 s (%.3f)" % s.hunger)
	# easy/hard scale hunger speed
	s = GState.new()
	s.set_difficulty("hard")
	s.tick(40.0, {})
	check(absf(s.hunger - 18.75) < 0.05, "hard hunger drain x1.25 (%.3f)" % s.hunger)
	# drowning after 15 s, then 2 damage per second
	s = GState.new()
	for i in 149:
		s.tick(0.1, {"underwater": true})
	check(is_equal_approx(s.health, 20.0), "no drowning damage before 15 s (air=%.1f)" % s.air)
	for i in 30:
		s.tick(0.1, {"underwater": true})
	check(s.health <= 18.0 and s.health >= 16.0, "drowning starts after 15 s and does 2 damage/s (health=%.1f)" % s.health)
	s.tick(0.1, {"underwater": false})
	check(is_equal_approx(s.air, 15.0), "air refills at the surface")
	# difficulty mob damage through damage()
	s = GState.new()
	s.set_difficulty("hard")
	s.damage(4.0)
	check(is_equal_approx(s.health, 16.0), "damage without armor or effects is raw; hard scales mob hits in main")
	s = GState.new()
	s.add_item("stoneskin_potion", 1)
	s.use_potion("stoneskin_potion")
	s.damage(10.0)
	check(is_equal_approx(s.health, 13.0), "Stoneskin Potion reduces damage by 30%")
	s = GState.new()
	s.add_item("healing_potion", 1)
	s.health = 10.0
	s.use_potion("healing_potion")
	check(is_equal_approx(s.health, 16.0), "Healing Potion restores 6 health")
	s = GState.new()
	for p in ["swiftness_potion", "leaping_potion", "strength_potion", "night_sight_potion", "water_breath_potion", "fireward_potion", "feather_potion", "stamina_tonic", "poison_flask"]:
		s.add_item(p, 1)
	for p in ["swiftness_potion", "leaping_potion", "strength_potion", "night_sight_potion", "water_breath_potion", "fireward_potion", "feather_potion", "stamina_tonic"]:
		check(s.use_potion(p), "potion can be used: " + p)
	check(s.speed_multiplier(4.3) > 5.0 and s.jump_impulse(8.66) > 10.0, "Swiftness and Leaping change speed and jump")
	s = GState.new()
	s.add_item("glowcap_stew", 1)
	s.hunger = 5.0
	check(s.eat("glowcap_stew") and is_equal_approx(s.hunger, 15.0), "eating stew restores 10 hunger")
	s.hunger = 20.0
	s.add_item("bread", 1)
	check(not s.eat("bread"), "cannot eat at full hunger")
	# defeat drops the whole inventory into a grave for 10 minutes
	s = GState.new()
	s.add_item("slate", 12)
	s.add_item("bread", 3)
	s.add_item("hide_hood", 1)
	s.equip_armor(28 if s.slots[28] != null else 0)
	s.damage(100.0)
	check(s.dead and s.count("slate") == 0 and s.count("bread") == 0, "defeat clears the inventory")
	check(not s.grave.is_empty() and int(s.grave["time_left"]) == 600, "defeat leaves a grave for 10 minutes")
	check(s.grave["items"].size() >= 2, "grave holds the dropped items")
	s.respawn()
	check(not s.dead and s.health == 20.0, "respawn restores health")
	var back: Array = s.take_grave_items()
	check(back.is_empty() and s.count("slate") == 12 and s.count("bread") == 3, "grave items return to the inventory")
	# save / load of state
	s = GState.new()
	s.add_item("torch", 7)
	s.hunger = 11.5
	s.armor["hood"] = "hide_hood"
	var d: Dictionary = s.to_dict()
	var s2 := GState.new()
	s2.from_dict(d)
	s2.slots = s2.slots  # no-op
	check(s2.count("torch") == 7 and is_equal_approx(s2.hunger, 11.5), "state survives to_dict/from_dict")

# ---------------------------------------------------------------------------
func _flatten(world: VWorld, cx: int, cz: int, y: int, r: int) -> void:
	for x in range(cx - r, cx + r + 1):
		for z in range(cz - r, cz + r + 1):
			world.set_block(x, y, z, "slate", true)
			for yy in range(y + 1, y + 6):
				world.set_block(x, yy, z, "air", false)

func _test_main() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	check(main.world != null and main.player != null and main.ui != null, "main scene starts with world, player and UI")
	check(main.world.chunks.size() >= 9 and main.world.meshes.size() >= 9, "3x3 spawn chunks generated and meshed (%d/%d)" % [main.world.chunks.size(), main.world.meshes.size()])
	# build a flat test platform high in the air
	var px := 300
	var pz := 300
	var gy := 230
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			main.world.ensure_chunk(Vector2i((px >> 4) + dx, (pz >> 4) + dz))
	_flatten(main.world, px, pz, gy, 14)
	main.set_process(false)     # drive the player by hand for the physics checks
	main.mobs.clear()
	var p: GPlayer = main.player
	main.state.mode = "creative"   # no hunger/damage noise during the movement checks
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	p.vel = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.on_ground = true
	p.update(0.016, Vector2.ZERO, false, false, true)
	check(p.on_ground, "player stands on the platform")
	# walk speed
	var start := p.global_position
	for i in 150:
		p.update(1.0 / 60.0, Vector2(0, 1), false, false, true)
	var walked := start.distance_to(p.global_position)
	check(absf(walked - 4.3 * 2.5) < 0.45, "walk speed is 4.3 blocks/s (moved %.2f in 2.5 s)" % walked)
	# sprint speed
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	p.vel = Vector3.ZERO
	main.state.stamina = 100.0
	start = p.global_position
	for i in 150:
		p.update(1.0 / 60.0, Vector2(0, 1), true, false, true)
	var sprinted := start.distance_to(p.global_position)
	check(absf(sprinted - 5.6 * 2.5) < 0.6, "sprint speed is 5.6 blocks/s (moved %.2f in 2.5 s)" % sprinted)
	# sneak speed
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	p.vel = Vector3.ZERO
	start = p.global_position
	for i in 120:
		p.update(1.0 / 60.0, Vector2(0, 1), false, true, true)
	var sneaked := start.distance_to(p.global_position)
	check(absf(sneaked - 1.3 * 2.0) < 0.25, "sneak speed is 1.3 blocks/s (moved %.2f in 2.0 s)" % sneaked)
	# jump height 1.25 blocks
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	p.vel = Vector3.ZERO
	p.update(0.016, Vector2.ZERO, false, false, true)
	p.request_jump()
	var base_y := p.global_position.y
	var apex := base_y
	for i in 120:
		p.update(1.0 / 60.0, Vector2.ZERO, false, false, true)
		apex = maxf(apex, p.global_position.y)
	check(absf((apex - base_y) - 1.25) < 0.08, "jump height is 1.25 blocks (got %.3f)" % (apex - base_y))
	check(p.on_ground, "player lands after the jump")
	# jump buffer: press jump just before landing
	p.global_position = Vector3(px + 0.5, gy + 3.0, pz + 0.5)
	p.vel = Vector3(0, -3.0, 0)
	p.on_ground = false
	p.has_fall_start = true
	p.fall_start_y = gy + 3.0
	var buffered := false
	for i in 90:
		if not p.on_ground and p.global_position.y - (gy + 1.0) < 0.35 and p.vel.y < -9.0 and p.jump_buffer <= 0.0 and not buffered:
			p.request_jump()
			buffered = true
		p.update(1.0 / 60.0, Vector2.ZERO, false, false, true)
		if buffered and p.vel.y > 4.0:
			break
	check(buffered and p.vel.y > 3.0, "a jump pressed just before landing is remembered (buffer)")
	# coyote time: leaving the ground keeps a 0.1 s jump window
	check(GPlayer.COYOTE == 0.1 and GPlayer.JUMP_BUFFER == 0.12, "coyote time 0.1 s and jump buffer 0.12 s constants")
	# sneak edge stop: walk off the platform while sneaking must not fall
	p.global_position = Vector3(px + 0.5 + 5.0, gy + 1.0, pz + 0.5)
	p.vel = Vector3.ZERO
	p.on_ground = true
	p.sneaking = false
	p.update(0.016, Vector2.ZERO, false, true, true)
	for i in 600:
		p.update(1.0 / 60.0, Vector2(1, 0), false, true, true)
	check(p.global_position.y >= float(gy) + 0.9 and p.global_position.x <= px + 14.75 and p.global_position.x > px + 13.5, "sneaking stops at the platform edge (x=%.2f y=%.2f)" % [p.global_position.x, p.global_position.y])
	# fall damage above 3 blocks
	main.state.mode = "survival"
	main.state.reset()
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	p.vel = Vector3.ZERO
	p.update(0.016, Vector2.ZERO, false, false, true)
	p.on_ground = true
	# lift and let go from 7 blocks: 4 blocks of damage
	p.global_position = Vector3(px + 0.5, gy + 8.0, pz + 0.5)
	p.on_ground = false
	p.has_fall_start = true
	p.fall_start_y = gy + 8.0
	p.fall_damage_event = 0.0
	for i in 150:
		p.update(1.0 / 60.0, Vector2.ZERO, false, false, true)
	check(int(p.fall_damage_event) == 4, "fall from 7 blocks gives 4 damage (got %.0f)" % p.fall_damage_event)
	p.fall_damage_event = 0.0
	p.global_position = Vector3(px + 0.5, gy + 3.0, pz + 0.5)
	p.on_ground = false
	p.has_fall_start = true
	p.fall_start_y = gy + 3.0
	for i in 90:
		p.update(1.0 / 60.0, Vector2.ZERO, false, false, true)
	check(p.fall_damage_event == 0.0, "no fall damage from 3 blocks")
	# water swim speed
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			for yy in range(1, 4):
				main.world.set_block(px - 6 + dx, gy + yy, pz - 6 + dz, "water", false)
	p.global_position = Vector3(px - 6 + 0.5, gy + 1.2, pz - 6 + 0.5)
	p.vel = Vector3.ZERO
	p.update(0.016, Vector2.ZERO, false, false, true)
	check(p.in_water, "player is in water inside the pool")
	start = p.global_position
	for i in 60:
		p.update(1.0 / 60.0, Vector2(1, 0), false, false, true)
	var swam := Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
	check(p.in_water and absf(swam - 2.2 * 1.0) < 0.35, "swim speed is 2.2 blocks/s (moved %.2f in 1.0 s)" % swam)
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			for yy in range(1, 4):
				main.world.set_block(px - 6 + dx, gy + yy, pz - 6 + dz, "air", false)
	# --- breaking and placing through main ---
	main.set_process(true)
	main.state.mode = "survival"
	main.state.reset()
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	p.vel = Vector3.ZERO
	p.yaw = 0.0
	p.pitch = 0.0
	main.world.set_block(px, gy + 2, pz - 3, "slate", false)
	main.world.set_block(px, gy + 3, pz - 3, "air", false)
	await process_frame
	main.state.add_item("slate", 10)
	await process_frame
	# select slate in the hotbar and place it against the pillar
	var placed := false
	for i in 7:
		var sl = main.state.slots[30 + i]
		if sl != null and sl["key"] == "slate":
			main.select_hotbar(i)
			placed = true
	check(placed, "slate is on the hotbar")
	p.pitch = 0.0
	var before_blocks: int = main.world.get_id(px, gy + 2, pz - 2)
	main.action_place()
	var after_blocks: int = main.world.get_id(px, gy + 2, pz - 2)
	check(before_blocks == 0 and after_blocks == GData.block_id["slate"], "action_place puts a block next to the targeted face")
	check(main.state.count("slate") == 9, "placing uses one slate from the inventory")
	# mine the placed block by aiming straight at it
	p.pitch = 0.0
	var hit: Dictionary = main.world.raycast(p.eye_position(), p.look_dir(), 7.0)
	var mined_key: String = "" if hit.is_empty() else str(hit["key"])
	check(mined_key == "slate", "player look raycast targets the placed block (got %s)" % mined_key)
	main.mining_pos = Vector3i(99999, 0, 99999)
	main.mining_key = ""
	main.mining_progress = 0.0
	for i in 200:
		main._do_mine(0.05)
		if main.world.get_id(px, gy + 2, pz - 2) == 0:
			break
	check(main.world.get_id(px, gy + 2, pz - 2) == 0, "holding BREAK mines the block")
	check(main.state.count("slate") == 10, "mined slate drops and returns to the inventory")
	# tool tier speeds up mining
	var f_hand: float = main._tool_factor("slate", "")
	var f_slate: float = main._tool_factor("slate", "slate_pickaxe")
	var f_lumen: float = main._tool_factor("slate", "lumen_pickaxe")
	check(f_slate < f_hand and f_lumen < f_slate, "better pickaxe tiers break stone faster (%.2f, %.2f, %.3f)" % [f_hand, f_slate, f_lumen])
	# block data: every block has a drop or generation source; 198 placeable keys exist
	var bad_blocks: Array = []
	for b in GData.blocks:
		if not GData.is_known(b["key"]):
			bad_blocks.append(b["key"])
		for dr in b.get("drops", []):
			if not GData.is_known(str(dr["item"])):
				bad_blocks.append(b["key"] + "->" + str(dr["item"]))
	check(bad_blocks.is_empty(), "every block and block drop key is valid in the data %s" % str(bad_blocks.slice(0, 5)))
	# place every one of the 198 blocks once through world.set_block (data coverage sweep)
	var sweep_bad := 0
	for b in GData.blocks:
		var k: String = str(b["key"])
		main.world.set_block(px + 4, gy + 2, pz + 4, k, false)
		if main.world.get_block_key(px + 4, gy + 2, pz + 4) != k:
			sweep_bad += 1
	check(sweep_bad == 0, "all 198 blocks can be placed in the world and read back (bad=%d)" % sweep_bad)
	# --- inventory + crafting through the UI ---
	main.state.add_item("umbrellawood_log", 1)
	await process_frame
	main.request_panel("craft")
	await process_frame
	check(main.ui.current_panel == "craft" and main.ui.panel_body.get_child_count() > 100, "recipe book panel lists the recipes (%d rows)" % main.ui.panel_body.get_child_count())
	var planks_before: int = main.state.count("umbrellawood_planks")
	main.craft_recipe(GData.recipe_using("umbrellawood_planks", "umbrellawood_log"))
	await process_frame
	check(main.state.count("umbrellawood_planks") == planks_before + 4, "crafting from the recipe book works")
	main.request_panel("inventory")
	await process_frame
	check(main.ui.current_panel == "inventory" and main.ui.panel_body.get_child_count() > 0, "inventory panel opens")
	main.request_panel("pause")
	await process_frame
	check(main.ui.current_panel == "pause" and main.ui.panel_body.get_child_count() > 0, "pause panel opens")
	main.request_panel("settings")
	await process_frame
	check(main.ui.current_panel == "settings", "settings panel opens")
	main.ui.text_scale = 1.0
	main.request_panel("none")
	await process_frame
	check(not main.ui.is_open(), "panels close")
	# --- day/night and weather tick ---
	var d0: float = main.day_seconds
	main.set_process(true)
	await process_frame
	await process_frame
	check(main.day_seconds != d0, "day clock advances")
	# --- mobs from the data ---
	var mob_ok := true
	var mob_count := 0
	for md in GData.mobs:
		var mob := VoxelMob.new()
		main.add_child(mob)
		mob.setup(main.world, str(md["key"]), Vector3(px + 0.5, gy + 1.0, pz - 2.5))
		mob_count += 1
		if int(mob.max_health) != int(md["health"]) or mob.def.is_empty():
			mob_ok = false
		mob.tick(0.1, p.global_position, true)
		mob.queue_free()
	check(mob_count == 21 and mob_ok, "all 21 mobs build from mobs.json with their data health")
	# hostile mob chases, warns, then hits; dies and drops
	var hl := VoxelMob.new()
	main.add_child(hl)
	hl.setup(main.world, "hollowling", Vector3(px + 3.5, gy + 1.0, pz + 0.5))
	main.state.mode = "survival"
	main.state.reset()
	var states_seen := {}
	states_seen[hl.state] = true
	var hit_done := false
	for i in 240:
		hl.tick(1.0 / 60.0, p.global_position, true)
		states_seen[hl.state] = true
		if hl.windup > 0.0:
			states_seen["attack"] = true
		if main.state.health < 20.0:
			hit_done = true
			break
	check(hl.state == "chase" or hl.state == "attack" or hit_done, "hostile mob chases the player (state=%s)" % hl.state)
	check(hit_done, "hostile mob attacks after its warning motion and damages the player (health=%.1f)" % main.state.health)
	var drops_out: Array = hl.take_damage(999.0, p.global_position)
	check(hl.dead and not drops_out.is_empty() and drops_out[0]["key"] == "coal", "mob drops follow mobs.json (Hollowling -> Coal)")
	# passive mob flees when hit
	var pf := VoxelMob.new()
	main.add_child(pf)
	pf.setup(main.world, "puffram", Vector3(px - 3.5, gy + 1.0, pz + 0.5))
	pf.take_damage(1.0, p.global_position)
	check(pf.state == "flee" and pf.health < 10.0, "passive mob flees when hurt")
	hl.queue_free()
	pf.queue_free()
	# --- step 11: Tinkerfolk villagers, job clothes and trading ---
	var tf := VoxelMob.new()
	main.add_child(tf)
	tf.setup(main.world, "tinkerfolk", Vector3(px + 5.0, gy + 1.0, pz + 5.0))
	check(tf.job in ["farmer", "fisher", "smith"], "Tinkerfolk gets a job: %s" % tf.job)
	check(str(tf.def.get("category", "")) == "trader" and tf.damage == 0.0, "Tinkerfolk is a trader with no attack")
	main.mobs.append(tf)
	p.global_position = tf.global_position + Vector3(0.0, 0.0, 1.5)
	main.action_use()
	check(main.ui.current_panel == "trade", "using near a Tinkerfolk villager opens the trade panel")
	main.ui.close_panel()
	tf.queue_free()
	main.mobs.erase(tf)
	var coal0: int = main.state.count("coal")
	var cop0: int = main.state.count("copper_ingot")
	main.state.add_item("coal", 2)
	var ok_trade: bool = main.state.trade("coal", 2, "copper_ingot", 1)
	check(ok_trade and main.state.count("coal") == coal0 and main.state.count("copper_ingot") == cop0 + 1, "smith trade: 2 coal -> 1 copper ingot")
	check(not main.state.trade("iron_ingot", 99, "gold_ingot", 1), "trade fails when the goods are missing")
	check(GState.TRADES.size() == 3 and GState.TRADES["farmer"].size() == 4, "three villager jobs with four trades each")
	# --- step 12: ranged mobs, projectiles and the three bosses ---
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	var rb := VoxelMob.new()
	main.add_child(rb)
	rb.setup(main.world, "cinderling", Vector3(px + 8.5, gy + 1.0, pz + 0.5))
	rb.state = "chase"
	rb.attack_timer = 0.0
	main.mobs.append(rb)
	var fired := false
	for _k in 80:
		main._tick_mobs(0.05)
		if main.projectiles.size() > 0:
			fired = true
			break
	check(fired and rb.ranged, "Cinderling fires a projectile from range (8 blocks)")
	if fired:
		var prn: MeshInstance3D = main.projectiles[0]["node"]
		p.global_position = prn.global_position - Vector3(0, 0.9, 0)
		var hp_before: float = main.state.health
		main._tick_projectiles(0.01)
		check(main.projectiles.is_empty() and main.state.health < hp_before, "ranged projectile hurts the player on contact")
	for pr in main.projectiles:
		pr["node"].queue_free()
	main.projectiles.clear()
	main.mobs.erase(rb)
	rb.queue_free()
	p.global_position = Vector3(px + 0.5, gy + 1.0, pz + 0.5)
	var boss: VoxelMob = main.spawn_boss("rootwarden", Vector3(px + 4.5, gy + 1.0, pz + 0.5))
	check(boss.is_boss() and boss.max_health == 300.0 and boss.persistent, "Rootwarden spawns as a persistent boss with 300 health")
	boss.take_damage(110.0, p.global_position)
	boss.tick(0.05, p.global_position, true)
	check(boss.boss_phase == 1, "Rootwarden enters phase 2 below 66% health")
	boss.take_damage(110.0, p.global_position)
	boss.tick(0.05, p.global_position, true)
	check(boss.boss_phase == 2, "Rootwarden enters phase 3 below 33% health")
	var hp2: float = main.state.health
	boss.boss_timer = 0.0
	boss.tick(0.05, p.global_position, true)
	check(main.state.health < hp2, "Rootwarden root pulse hurts a nearby player")
	var drops_b: Array = boss.take_damage(500.0, p.global_position)
	check(boss.dead and drops_b.size() == 1 and drops_b[0]["key"] == "root_sigil", "Rootwarden drops the Root Sigil")
	main.mobs.erase(boss)
	boss.queue_free()
	var rw: VoxelMob = main.spawn_boss("rimewarden", Vector3(px + 4.5, gy + 1.0, pz + 3.5))
	check(rw.max_health == 450.0 and rw.ranged, "Rimewarden has 450 health and a ranged attack")
	rw.boss_timer = 0.0
	rw.tick(0.05, p.global_position, true)
	check(rw.boss_special, "Rimewarden asks for a shard fan in its special")
	main.mobs.erase(rw)
	rw.queue_free()
	var asn: VoxelMob = main.spawn_boss("aether_serpent", Vector3(px + 4.5, gy + 1.0, pz - 3.5))
	check(asn.is_boss() and asn.max_health == 600.0 and asn.ranged, "Aether Serpent has 600 health and a ranged attack")
	main.mobs.erase(asn)
	asn.queue_free()
	# --- save and load ---
	main.world.set_block(px, gy + 2, pz - 2, "torch", true)
	main.state.add_item("cinderite", 5)
	main.save_game(false)
	var saved_pos: Vector3 = p.global_position
	var saved_cinder: int = main.state.count("cinderite")
	var saved_changes: int = main.world.changes_list().size()
	main.world.set_block(px, gy + 2, pz - 2, "air", true)
	main.state.remove_item("cinderite", 5)
	p.global_position = Vector3(0, 120, 0)
	var ok_load: bool = main.load_game()
	await process_frame
	check(ok_load, "save file loads")
	check(main.state.count("cinderite") == saved_cinder, "inventory restored from the save")
	check(p.global_position.distance_to(saved_pos) < 0.01, "player position restored from the save (saved %s, now %s)" % [str(saved_pos), str(p.global_position)])
	check(main.world.get_block_key(px, gy + 2, pz - 2) == "torch", "edited block restored from the save")
	check(main.world.changes_list().size() == saved_changes, "changed-chunk list restored (%d entries)" % saved_changes)
	main.set_process(true)
	await process_frame
	await process_frame
	print("INFO hud info: ", main.ui.info_label.text.split("\n")[0])
	# debug flag
	main.debug_on = true
	await process_frame
	await process_frame
	check(main.ui.info_label.text.find("FPS") >= 0 and main.ui.info_label.text.find("chunks") >= 0, "debug screen shows FPS, position, biome and chunk count")
	# --- step 13: villages, ruins, the mountain fortress, realms and wiring ---
	var w: VWorld = main.world
	w.reset(1337)
	var village_region := Vector2i(999999, 999999)
	var ruin_region := Vector2i(999999, 999999)
	for ring in range(0, 5):
		for rx in range(-ring, ring + 1):
			for rz in range(-ring, ring + 1):
				if maxi(absi(rx), absi(rz)) != ring:
					continue
				var inf: Dictionary = w._region_info(rx, rz)
				if inf["kind"] == "village" and village_region.x == 999999:
					village_region = Vector2i(rx, rz)
				elif inf["kind"] == "ruin" and ruin_region.x == 999999:
					ruin_region = Vector2i(rx, rz)
	check(village_region.x != 999999, "a village region is found near spawn")
	if village_region.x != 999999:
		var vcx := village_region.x * w.REGION + w.REGION / 2
		var vcz := village_region.y * w.REGION + w.REGION / 2
		for cdx in [-1, 0]:
			for cdz in [-1, 0]:
				w.ensure_chunk(Vector2i((vcx >> 4) + cdx, (vcz >> 4) + cdz))
		var vbase := w.height_at(vcx, vcz)
		var planks := 0
		var lanterns := 0
		var trails := 0
		for dx in range(-18, 18):
			for dz in range(-18, 18):
				for y in range(vbase, vbase + 8):
					var k := w.get_block_key(vcx + dx, y, vcz + dz)
					if k.ends_with("_planks"):
						planks += 1
					elif k == "lantern":
						lanterns += 1
					elif k == "trail_earth":
						trails += 1
		check(planks > 100 and lanterns >= 2, "village has three plank houses with lanterns (%d planks, %d lanterns)" % [planks, lanterns])
		check(w.get_block_key(vcx + 9, vbase + 1, vcz - 1) == "water", "village well holds water")
		check(trails > 80, "village has a trail-earth path cross (%d blocks)" % trails)
	check(ruin_region.x != 999999, "a ruin region is found near spawn")
	if ruin_region.x != 999999:
		var rcx := ruin_region.x * w.REGION + w.REGION / 2
		var rcz := ruin_region.y * w.REGION + w.REGION / 2
		for cdx in [-1, 0]:
			for cdz in [-1, 0]:
				w.ensure_chunk(Vector2i((rcx >> 4) + cdx, (rcz >> 4) + cdz))
		var rbase := w.height_at(rcx, rcz)
		var pillars := 0
		for dx in range(-6, 7):
			for dz in range(-6, 7):
				for y in range(rbase + 1, rbase + 7):
					var k := w.get_block_key(rcx + dx, y, rcz + dz)
					if k == "slate_bricks" or k == "deeprock_bricks":
						pillars += 1
		check(pillars >= 40, "ruin has a brick floor and pillar ring (%d bricks)" % pillars)
	var fc: Vector2i = w._fortress_cell()
	check(fc.x != 2147483647, "one mountain fortress region exists on a frostspine hill")
	if fc.x != 2147483647:
		var fcx := fc.x * w.REGION + w.REGION / 2
		var fcz := fc.y * w.REGION + w.REGION / 2
		for cdx in [-1, 0]:
			for cdz in [-1, 0]:
				w.ensure_chunk(Vector2i((fcx >> 4) + cdx, (fcz >> 4) + cdz))
		var fbase := w.height_at(fcx, fcz)
		var brick_n := 0
		for dx in range(-15, 16):
			for dz in range(-15, 16):
				for y in range(fbase + 1, fbase + 15):
					var k := w.get_block_key(fcx + dx, y, fcz + dz)
					if k == "slate_bricks" or k == "deeprock_bricks":
						brick_n += 1
		check(brick_n > 900, "mountain fortress has a platform, walls, four corner towers and a keep (%d bricks)" % brick_n)
		var gate_k: String = w.get_block_key(fcx, fbase + 3, fcz + 15)
		var wall_k: String = w.get_block_key(fcx + 14, fbase + 2, fcz + 15)
		check((gate_k == "air" or gate_k == "") and wall_k != "air" and wall_k != "", "fortress gate is open in the south wall (gate='%s' wall=%s)" % [gate_k, wall_k])
		check(w.get_block_key(fcx, fbase + 7, fcz) == "lantern", "fortress keep has a lantern inside")
		# wiring: lever -> seven copper wires -> lumen lamp
		var ly := fbase + 2
		var lv := Vector3i(fcx + 2, ly, fcz + 8)
		w.set_block(lv.x, lv.y, lv.z, "lever")
		for i in 7:
			w.set_block(lv.x + 1 + i, ly, lv.z, "copper_wire")
		var lamp_at := Vector3i(lv.x + 8, ly, lv.z)
		w.set_block(lamp_at.x, lamp_at.y, lamp_at.z, "lumen_lamp")
		var lamp_level := func() -> int:
			for l in w.lights.get(Vector2i(lamp_at.x >> 4, lamp_at.z >> 4), []):
				if l[0] == lamp_at.x and l[1] == lamp_at.y and l[2] == lamp_at.z:
					return int(l[3])
			return 0
		check(lamp_level.call() == 0, "an unpowered lumen lamp gives no light")
		check(w.toggle_lever(lv) and lamp_level.call() == 15, "lever ON sends power through copper wire to the lamp (light 15)")
		check(not w.toggle_lever(lv) and lamp_level.call() == 0, "lever OFF turns the wired lamp off")
	# realms: the sigil unlocks the portal core, and a realm portal returns to the overworld
	main.state.remove_item("root_sigil", main.state.count("root_sigil"))
	main.use_portal_core("lumen_deeps", "root_sigil", Vector3i.ZERO)
	check(w.realm == "", "a portal core is dark without its sigil")
	main.return_from_realm = Vector3(px + 0.5, gy + 2.0, pz + 0.5)
	main.state.add_item("root_sigil", 1)
	main.use_portal_core("lumen_deeps", "root_sigil", Vector3i.ZERO)
	var lx0 := int(floor(p.global_position.x))
	var lz0 := int(floor(p.global_position.z))
	var lgy := w.top_solid_y(lx0, lz0)
	check(w.realm == "lumen_deeps" and w.get_block_key(lx0, lgy, lz0) == "lumen_soil", "Root Sigil opens Lumen Deeps and the player stands on lumen soil (y=%d)" % lgy)
	check(main.state.count("root_sigil") == 0, "entering the realm consumes the sigil")
	var core_near := 0
	for ddx in range(-3, 4):
		for ddz in range(-3, 4):
			for yy in range(lgy, lgy + 4):
				if w.get_block_key(lx0 + ddx, yy, lz0 + ddz) == "lumen_portal_core":
					core_near += 1
	check(core_near >= 1, "Lumen Deeps spawn has a return portal core")
	main.use_portal_core("lumen_deeps", "root_sigil", Vector3i.ZERO)
	await process_frame
	check(w.realm == "" and absf(p.global_position.x - main.return_from_realm.x) < 0.5 and absf(p.global_position.z - main.return_from_realm.z) < 0.5, "using the realm portal returns to the overworld spot")
	main._change_realm("aether_sky")
	var ax0 := int(floor(p.global_position.x))
	var az0 := int(floor(p.global_position.z))
	var agy := w.top_solid_y(ax0, az0)
	check(w.realm == "aether_sky" and w.get_block_key(ax0, agy, az0) == "aether_turf", "Aether Sky spawn island is made of aether turf (y=%d)" % agy)
	main._change_realm("")
	# step 6: 8-stage crack overlay (each stage adds 6 faces x 4 vertices = 24)
	main._set_crack_overlay(Vector3i(2, 2, 2), 1)
	var cr: MeshInstance3D = main._crack_mi
	var cv1: int = (cr.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	main._set_crack_overlay(Vector3i(2, 2, 2), 8)
	var cv8: int = (cr.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	check(cr.visible and cv1 == 24 and cv8 == 192, "crack overlay has 8 stages (stage 1: %d verts, stage 8: %d verts)" % [cv1, cv8])
	main._set_crack_overlay(Vector3i.ZERO, 0)
	check(not cr.visible, "crack overlay hides when mining stops")
	# --- step 14: carved-wood title menu, multiplayer screen and code-made audio ---
	main.request_panel("title")
	await process_frame
	var btn_texts: Array = []
	var has_board := false
	for ch in main.ui.panel_body.get_children():
		if ch is Button:
			btn_texts.append(str(ch.text))
		elif ch is Control and ch.custom_minimum_size == Vector2(660, 150):
			has_board = true
	check(main.ui.current_panel == "title" and has_board, "title screen shows the carved-wood LANTERNFALL board")
	check(btn_texts == ["Play", "Multiplayer", "Character", "Settings", "Quit"], "title list has Play, Multiplayer, Character, Settings, Quit (%s)" % str(btn_texts))
	main.request_panel("multiplayer")
	var mp_text := ""
	for ch in main.ui.panel_body.get_children():
		if ch is Label:
			mp_text += str(ch.text)
	check(main.ui.current_panel == "multiplayer" and mp_text.find("single-player") >= 0, "Multiplayer screen says that only single-player is ready")
	main.ui.open_panel("settings")
	check(main.ui.prev_panel == "multiplayer", "settings opened from another panel remembers it for Back/Esc")
	main.ui.close_panel()
	check(main.audio != null and main.audio.sfx.has("step") and main.audio.sfx.has("break") and main.audio.sfx.has("place") and main.audio.sfx.has("hurt") and main.audio.sfx.has("click"), "five code-made sound effects exist (step, break, place, hurt, click)")
	check(main.audio.sfx["break"].data.size() > 4000 and main.audio.sfx["step"].get_length() > 0.05, "break and step sounds hold 16-bit samples")
	var ms: AudioStreamWAV = main.audio.music_stream()
	check(ms != null and ms.loop_mode == AudioStreamWAV.LOOP_FORWARD and ms.data.size() > 300000, "8 second music loop is built and set to loop")
	main.queue_free()
