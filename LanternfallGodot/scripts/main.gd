extends Node3D
## Lanternfall main game: world, player, survival, mining/building, mobs, day/night, weather and saves.

const DAY_LEN := 1200.0
const SAVE_PATH := "user://lanternfall_save.json"
const SAVE_VERSION := 2
const SAVE_GAME := "lanternfall-godot"
const MOBILE := true

var world: VWorld
var player: GPlayer
var state: GState
var ui: GUI
var env_node: WorldEnvironment
var env: Environment
var mobs: Array = []
var drops: Array = []            # dropped item entities {key,count,node,t,vel,settled}
var projectiles: Array = []      # ranged mob shots {node,vel,dmg,life}
var return_from_realm := Vector3.ZERO   # overworld spot to come back to from a realm
var audio: Node
var step_audio_t := 0.0
var seed_value := 1337
var day_seconds := 150.0
var weather := "clear"
var weather_timer := 420.0
var debug_on := false
var mine_hold := false
var mining_key := ""
var mining_pos := Vector3i(99999, 0, 99999)
var mining_progress := 0.0
var save_timer := 0.0
var spawn_timer := 2.0
var fps_smooth := 60.0
var hud_timer := 0.0
var toast_text := ""
var toast_time := 0.0
var grave_node: Node3D = null
var _prev_touch_use := false
var _prev_space := false
var _look_touch := -1
var _look_start := Vector2.ZERO
var _look_moved := 0.0
var is_mobile := false
var rng := RandomNumberGenerator.new()
var autosave_enabled := true
var _death_shown := false
var sun_mesh: MeshInstance3D = null
var cloud_root: Node3D = null
var cloud_time := 0.0
var particles: Array = []        # block break particles {node,t,life,vel}
var _crack_mi: MeshInstance3D = null
var _crack_stage := -1
var _crack_cell := Vector3i.ZERO
# 8-stage crack overlay: 8 dark line pieces in face coordinates (u, v, du, dv).
const CRACK_SEGS := [[0.20, 0.36, 0.22, 0.08], [0.36, 0.44, 0.08, 0.18], [0.44, 0.48, 0.22, 0.08], [0.62, 0.40, 0.08, 0.18],
	[0.66, 0.24, 0.18, 0.08], [0.26, 0.62, 0.22, 0.08], [0.50, 0.66, 0.08, 0.18], [0.58, 0.76, 0.24, 0.08]]

func _ready() -> void:
	is_mobile = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	GData.ensure_loaded()
	GTextures.ensure_built()
	rng.randomize()
	# world
	world = VWorld.new()
	world.name = "World"
	add_child(world)
	world._init_materials()
	world.render_radius = 2 if is_mobile else 3
	# environment
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#8EC5F0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.95)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_density = 0.012
	env.fog_sky_affect = 0.0
	env_node = WorldEnvironment.new()
	env_node.environment = env
	add_child(env_node)
	_build_sky()
	_build_crack_overlay()
	# state, player, UI
	state = GState.new()
	player = GPlayer.new()
	player.name = "Player"
	add_child(player)
	player.setup(world, state)
	ui = GUI.new()
	ui.name = "UI"
	add_child(ui)
	ui.setup(self)
	audio = preload("res://scripts/audio.gd").new()
	audio.name = "Audio"
	add_child(audio)
	audio.start_music()
	if not load_game():
		start_new_world(1337)
	# The carved-wood title menu opens over the slowly turning world (not under test scripts).
	if not _is_test_run():
		ui.open_panel("title")
	_set_mouse_capture()
	autosave_enabled = true
	ui.refresh_hotbar()
	ui.refresh_bars()

func _is_test_run() -> bool:
	for a in OS.get_cmdline_args():
		if "tests/" in a:
			return true
	return false

func play_ui_click() -> void:
	if audio != null:
		audio.play_click()

func quit_game() -> void:
	save_game(false)
	get_tree().quit()

func _set_mouse_capture() -> void:
	if is_mobile:
		return
	if ui.is_open():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# --- world lifecycle -----------------------------------------------------

func start_new_world(seed_in: int) -> void:
	seed_value = seed_in if seed_in >= 0 else int(rng.randi() % 2000000)
	world.reset(seed_value)
	for m in mobs:
		if is_instance_valid(m):
			m.queue_free()
	mobs.clear()
	for d in drops:
		if is_instance_valid(d["node"]):
			d["node"].queue_free()
	drops.clear()
	for c in world.changes.keys():
		pass
	weather = "clear"
	weather_timer = 420.0
	# Starter kit: a few blocks, a tool, torches and food, hotbar first like the pocket edition.
	if state.slots[30] == null:
		for kit in [["umbrellawood_planks", 16], ["slate", 16], ["umbrellawood_log", 8], ["stick", 8], ["torch", 8],
				["slate_pickaxe", 1], ["workbench", 1], ["bread", 4]]:
			state.add_item(str(kit[0]), int(kit[1]))
	# Spawn on dry land with trees: the search walks outward from the origin until it finds some.
	var sp := world.find_spawn()
	var sc := Vector2i(int(floor(sp.x)) >> 4, int(floor(sp.z)) >> 4)
	# Build the 3x3 chunks around the spawn chunk before the player lands.
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			world.ensure_chunk(Vector2i(sc.x + dx, sc.y + dz))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			world.build_mesh(Vector2i(sc.x + dx, sc.y + dz))
	player.global_position = sp
	player.vel = Vector3.ZERO
	player.pitch = 0.22   # look slightly up so the tree canopy is in view
	player.rotation.y = 0.0
	# Face the nearest tree so trees stand in front of the player.
	var tree: Vector3 = world.nearest_tree(int(floor(sp.x)), int(floor(sp.z)), 16)
	if tree != Vector3.ZERO:
		var to := tree - sp
		player.yaw = atan2(-to.x, -to.z)
		# tilt up just enough to show the whole tree (trunk and canopy)
		player.pitch = 0.2
	else:
		player.yaw = 0.0
		player.pitch = 0.0
	player.rotation.y = player.yaw
	if player.collides(sp):
		player.global_position.y = float(world.top_solid_y(int(floor(sp.x)), int(floor(sp.z))) + 1)
	print("LANTERNFALL spawn seed=%d pos=(%.1f, %.1f, %.1f) biome=%s tree=%s" % [seed_value, sp.x, sp.y, sp.z, world.biome_at(int(floor(sp.x)), int(floor(sp.z))), str(tree)])
	day_seconds = 150.0
	ui.hide_death()
	_death_shown = false
	grave_node = null

func new_world(seed_in: int) -> void:
	state.reset()
	start_new_world(seed_in)
	ui.close_panel()
	ui.refresh_hotbar()
	ui.refresh_bars()
	show_toast("New world, seed %d" % seed_value)

func respawn_player() -> void:
	state.respawn()
	_death_shown = false
	ui.hide_death()
	var sp := world.find_spawn()
	player.global_position = sp
	player.vel = Vector3.ZERO
	if player.collides(sp):
		player.global_position.y += 2.0
	ui.refresh_bars()
	show_toast("You wake up at the world spawn.")

func save_game(announce := false) -> void:
	var data := {
		"game": SAVE_GAME, "version": SAVE_VERSION, "seed": seed_value,
		"pos": [player.global_position.x, player.global_position.y, player.global_position.z],
		"yaw": player.yaw, "pitch": player.pitch, "time": day_seconds, "weather": weather, "weather_timer": weather_timer,
		"state": state.to_dict(), "changes": world.changes_list(),
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		show_toast("Could not save.")
		return
	f.store_string(JSON.stringify(data))
	f.close()
	if announce:
		show_toast("Game saved.")

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	d = parsed
	# Only load our own save: a save from another build (or a missing position) is ignored.
	if str(d.get("game", "")) != SAVE_GAME or not (d.get("pos", null) is Array) or (d.get("pos", []) as Array).size() < 3:
		return false
	seed_value = int(d.get("seed", 1337))
	world.reset(seed_value)
	var p: Array = d.get("pos", [0.5, 80.0, 0.5])
	var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
	# A saved position over the sea or inside water is not valid: respawn on dry land instead.
	var c := Vector2i(int(floor(pos.x)) >> 4, int(floor(pos.z)) >> 4)
	world.ensure_chunk(c)
	world.apply_changes(d.get("changes", []))
	if not _saved_pos_valid(pos):
		pos = world.find_spawn()
		c = Vector2i(int(floor(pos.x)) >> 4, int(floor(pos.z)) >> 4)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			world.ensure_chunk(Vector2i(c.x + dx, c.y + dz))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			world.build_mesh(Vector2i(c.x + dx, c.y + dz))
	player.global_position = pos
	player.vel = Vector3.ZERO
	player.yaw = float(d.get("yaw", 0.0))
	player.pitch = float(d.get("pitch", 0.0))
	day_seconds = float(d.get("time", 150.0))
	weather = str(d.get("weather", "clear"))
	weather_timer = float(d.get("weather_timer", 420.0))
	state.from_dict(d.get("state", {}))
	player.refresh_held()
	player.refresh_armor()
	if not state.grave.is_empty():
		_place_grave_node()
	ui.hide_death()
	_death_shown = state.dead
	if state.dead:
		ui.show_death()
	return true

var d := {}

## A saved position is valid only when the player stands on solid ground, not in water or over open water.
func _saved_pos_valid(pos: Vector3) -> bool:
	var wx := int(floor(pos.x))
	var wz := int(floor(pos.z))
	var y := int(floor(pos.y))
	for i in 8:
		var id: int = world.get_id(wx, y - i, wz)
		if id == 0:
			continue
		var def: Dictionary = GData.block_by_id[id]
		if bool(def.get("liquid", false)):
			return false
		return true
	if world.is_liquid_at(wx, y, wz) != "":
		return false
	return world.biome_at(wx, wz) != "tidewake_sea"

# --- frame loop ----------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	fps_smooth = lerpf(fps_smooth, 1.0 / maxf(delta, 0.0001), 0.05)
	# the title screen slowly turns the camera around the world
	if ui.current_panel == "title":
		player.yaw += delta * 0.10
		player.pitch = -0.05
	# input to the player
	var blocked: bool = ui.is_open() or state.dead
	var move := Vector2.ZERO
	if not blocked:
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move.y += 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move.y -= 1.0
		var jx: float = ui.joy.x
		var jy: float = -ui.joy.y
		if absf(jx) > 0.01 or absf(jy) > 0.01:
			if absf(jx) > absf(move.x):
				move.x = jx
			if absf(jy) > absf(move.y):
				move.y = jy
	var want_sneak: bool = (Input.is_key_pressed(KEY_SHIFT) or ui.touch_sneak) and not blocked
	var want_sprint: bool = (Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_TAB) or ui.touch_sprint) and not blocked
	var space := Input.is_key_pressed(KEY_SPACE) and not blocked
	if space and not _prev_space:
		player.request_jump()
	_prev_space = space
	player.kb_jump_held = space
	player.update(delta, move, want_sprint, want_sneak, not blocked)
	# footstep sounds while walking on the ground
	if not blocked and player.on_ground and player.move_amount > 0.2:
		step_audio_t -= delta
		if step_audio_t <= 0.0:
			step_audio_t = 0.30 if player.sprinting else 0.42
			audio.play_step()
	else:
		step_audio_t = minf(step_audio_t, 0.12)
	# touch USE button fires once per press
	if ui.touch_use and not _prev_touch_use and not blocked:
		action_use()
	_prev_touch_use = ui.touch_use
	# falling out of the Aether Sky: put the player back on the spawn island and hurt them
	if world.realm == "aether_sky" and player.global_position.y < 30.0 and not state.dead:
		player.global_position = world.realm_spawn()
		player.vel = Vector3.ZERO
		player.has_fall_start = false
		apply_mob_damage(4.0)
		show_toast("You fell out of the sky.")
	# survival
	if not blocked:
		state.tick(delta, {"sprinting": player.sprinting, "underwater": player.head_underwater})
		if player.fall_damage_event > 0.0:
			state.damage(player.fall_damage_event, true)
			player.fall_damage_event = 0.0
			player.shake = 0.6
			player.hurt_time = 0.25
		if player.in_lava:
			state.damage(8.0 * delta, true)
		if state.dead and not _death_shown:
			_on_player_death()
	# mining (hold BREAK or mouse)
	if (mine_hold or ui.touch_break) and not blocked:
		_do_mine(delta)
	else:
		mining_progress = 0.0
		mining_key = ""
		_set_crack_overlay(Vector3i.ZERO, 0)
	# world streaming
	world.update_around(player.global_position, 1 if is_mobile else 2)
	_tick_mobs(delta)
	_tick_projectiles(delta)
	_tick_drops(delta)
	_tick_grave(delta)
	_tick_clock_and_weather(delta)
	_tick_sky(delta)
	save_timer += delta
	if save_timer >= 60.0 and autosave_enabled:
		save_timer = 0.0
		save_game(false)
	# HUD
	hud_timer -= delta
	toast_time = maxf(0.0, toast_time - delta)
	if hud_timer <= 0.0:
		hud_timer = 0.1
		_update_hud()

func _on_player_death() -> void:
	_death_shown = true
	state.grave["pos"] = player.global_position
	_place_grave_node()
	ui.show_death()
	mine_hold = false
	ui.touch_break = false

func _place_grave_node() -> void:
	if grave_node != null and is_instance_valid(grave_node):
		grave_node.queue_free()
	var gp: Vector3 = state.grave.get("pos", player.global_position)
	grave_node = Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 2.2, 0.5)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.8, 0.3)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.75, 0.25)
	mat.emission_energy_multiplier = 1.4
	mi.material_override = mat
	mi.position = Vector3(0, 1.1, 0)
	grave_node.add_child(mi)
	add_child(grave_node)
	grave_node.global_position = gp

func _tick_grave(delta: float) -> void:
	if state.grave.is_empty():
		if grave_node != null and is_instance_valid(grave_node):
			grave_node.queue_free()
			grave_node = null
		return
	if float(state.grave.get("time_left", 0.0)) <= 0.0:
		state.grave = {}
		if grave_node != null and is_instance_valid(grave_node):
			grave_node.queue_free()
			grave_node = null
		show_toast("Your dropped items have gone.")
		return
	if grave_node == null or not is_instance_valid(grave_node):
		_place_grave_node()
	var gp: Vector3 = state.grave.get("pos", player.global_position)
	if not state.dead and player.global_position.distance_to(gp) < 1.8:
		var left: Array = state.take_grave_items()
		if left.is_empty():
			show_toast("You picked up your dropped items.")
		for s in left:
			_spawn_drop(str(s["key"]), int(s["count"]), gp)
		on_inventory_changed()

func _build_sky() -> void:
	# Square sun: bright, unshaded, no fog; placed in the sky along the daytime arc.
	sun_mesh = MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(26, 26, 1.2)
	sun_mesh.mesh = sb
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1.0, 0.96, 0.62)
	sm.disable_fog = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sun_mesh.material_override = sm
	sun_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sun_mesh)
	# Flat white cloud blocks drifting slowly across the sky.
	cloud_root = Node3D.new()
	cloud_root.name = "Clouds"
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(1.0, 1.0, 1.0)
	cm.disable_fog = true
	for i in 24:
		var ci := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(12.0 + fmod(float(i * 31), 14.0), 2.4, 6.0 + fmod(float(i * 17), 8.0))
		ci.mesh = cb
		ci.material_override = cm
		ci.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ci.position = Vector3(fmod(float(i * 7919 + 13), 320.0), 98.0 + fmod(float(i * 5), 5.0), fmod(float(i * 104729 + 41), 140.0) - 70.0)
		cloud_root.add_child(ci)
	add_child(cloud_root)

func _tick_sky(delta: float) -> void:
	if sun_mesh != null:
		var t := day_seconds / DAY_LEN
		sun_mesh.visible = t < 0.52
		if sun_mesh.visible:
			var a := PI * (t / 0.5)
			var dir := Vector3(cos(a), sin(a) * 0.62 + 0.06, 0.35).normalized()
			sun_mesh.global_position = player.global_position + dir * 240.0 + Vector3(0, 0.6, 0)
			sun_mesh.look_at(player.global_position + Vector3(0, 1.6, 0), Vector3.UP)
	if cloud_root != null:
		cloud_time += delta * 1.4
		cloud_root.position = Vector3(player.global_position.x - fposmod(cloud_time, 320.0), 0.0, player.global_position.z)
	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		var node: MeshInstance3D = p["node"]
		var vel: Vector3 = p["vel"]
		vel.y -= 14.0 * delta
		p["vel"] = vel
		var age: float = float(p["t"]) + delta
		p["t"] = age
		var life: float = float(p["life"])
		if age >= life or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			particles.remove_at(i)
			continue
		node.global_position += vel * delta
		node.rotation += Vector3(2.0, 3.0, 1.5) * delta
		var k: float = maxf(0.05, 1.0 - age / life)
		node.scale = Vector3(k, k, k)

func _spawn_break_particles(pos: Vector3, key: String) -> void:
	var cols: Dictionary = GData.entry.get(key, {}).get("colors", {})
	if cols.is_empty():
		return
	var picks: Array = [cols.get("main", "#888888"), cols.get("light", "#AAAAAA"), cols.get("shadow", "#555555"),
		cols.get("main", "#888888"), cols.get("highlight", "#CCCCCC"), cols.get("deep_shadow", "#333333")]
	for i in 10:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var sz := rng.randf_range(0.10, 0.17)
		bm.size = Vector3(sz, sz, sz)
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(str(picks[i % picks.size()]))
		mat.disable_fog = true
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.global_position = pos + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
		particles.append({
			"node": mi, "t": 0.0, "life": rng.randf_range(0.5, 0.75),
			"vel": Vector3(rng.randf_range(-2.6, 2.6), rng.randf_range(1.8, 3.8), rng.randf_range(-2.6, 2.6)),
		})
	if particles.size() > 160:
		for j in range(particles.size() - 160):
			var n0: MeshInstance3D = particles[j]["node"]
			if is_instance_valid(n0):
				n0.queue_free()
		particles = particles.slice(particles.size() - 160)

func _tick_clock_and_weather(delta: float) -> void:
	if not ui.is_open() and not state.dead:
		day_seconds = fmod(day_seconds + delta, DAY_LEN)
		weather_timer -= delta
		if weather_timer <= 0.0:
			weather_timer = rng.randf_range(600.0, 1800.0)
			var roll := rng.randf()
			var bkey := world.biome_at(int(floor(player.global_position.x)), int(floor(player.global_position.z)))
			if roll < 0.45:
				weather = "clear"
			elif roll < 0.80:
				weather = "snow" if bkey in ["frostspine"] else "rain"
			else:
				weather = "storm"
	# sky colour from the time of day
	var t := day_seconds / DAY_LEN
	# keyframes: sunrise peach, noon blue, sunset orange/pink, night navy
	var keys := [
		[0.00, Color(1.00, 0.80, 0.64)], [0.10, Color(1.0, 0.97, 0.92)], [0.42, Color(1.0, 1.0, 1.0)],
		[0.50, Color(1.0, 0.66, 0.42)], [0.55, Color(0.82, 0.52, 0.62)], [0.62, Color(0.24, 0.30, 0.52)],
		[0.92, Color(0.22, 0.28, 0.50)], [1.00, Color(1.00, 0.80, 0.64)],
	]
	var tint := Color(1, 1, 1)
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t >= float(a[0]) and t <= float(b[0]):
			var f: float = (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			tint = (a[1] as Color).lerp(b[1] as Color, f)
			break
	var daylight := clampf((tint.r + tint.g + tint.b) / 3.0, 0.2, 1.0)
	world.set_daylight(tint)
	var bkey2 := world.biome_at(int(floor(player.global_position.x)), int(floor(player.global_position.z)))
	var bdef: Dictionary = GData.biome(bkey2)
	var fogc := Color(str(bdef.get("fog", {}).get("day", "#BFD9EE"))).lerp(Color(str(bdef.get("fog", {}).get("night", "#0F1830"))), clampf(1.0 - (daylight - 0.25) / 0.65, 0.0, 1.0))
	var weather_dark := 1.0
	match weather:
		"rain":
			weather_dark = 0.82
		"storm":
			weather_dark = 0.60
		"snow":
			weather_dark = 0.92
	# blue daytime sky, fading to the biome fog at dawn and dusk
	var day_amt := clampf((daylight - 0.35) / 0.5, 0.0, 1.0)
	fogc = fogc.lerp(Color("#5E9BE6"), day_amt * 0.75)
	env.background_color = fogc * weather_dark
	env.ambient_light_color = Color(0.72, 0.80, 0.95) * weather_dark
	env.ambient_light_energy = lerpf(0.25, 0.7, daylight) * weather_dark
	env.fog_light_color = fogc * weather_dark
	env.fog_density = 0.011 if is_mobile else 0.007
	if weather == "storm":
		env.fog_density *= 1.6

func _update_hud() -> void:
	ui.refresh_bars()
	ui.refresh_hotbar()
	var t := day_seconds / DAY_LEN
	var hour := fmod(t * 24.0 + 6.0, 24.0)
	var hh := int(hour)
	var mm := int((hour - float(hh)) * 60.0)
	var bkey := world.biome_at(int(floor(player.global_position.x)), int(floor(player.global_position.z)))
	var bname := str(GData.biome(bkey).get("name", bkey))
	var realm_name := ""
	if world.realm != "":
		realm_name = world.realm
		for rd in GData.realms:
			if str(rd.get("key", "")) == world.realm:
				realm_name = str(rd.get("name", world.realm))
	var lines := ""
	if debug_on:
		lines += "FPS %d  |  pos %.1f %.1f %.1f\nBiome %s  |  chunks %d (meshes %d)  |  mobs %d\nSeed %d  |  time %02d:%02d  |  weather %s\nMode %s  |  %s  |  day %.0f%%" % [int(fps_smooth), player.global_position.x, player.global_position.y, player.global_position.z, bname, world.chunks.size(), world.meshes.size(), mobs.size(), seed_value, hh, mm, weather, state.mode, state.difficulty, t * 100.0]
	else:
		lines = "%s  |  %02d:%02d  |  %s" % [bname, hh, mm, weather.capitalize()]
	if not state.effects.is_empty():
		var ef: Array = []
		for k in state.effects.keys():
			ef.append("%s %ds" % [str(k).replace("_", " "), int(state.effects[k])])
		lines += "\nEffects: " + ", ".join(ef)
	if not state.grave.is_empty():
		lines += "\nDropped items: %ds left" % int(state.grave.get("time_left", 0.0))
	if realm_name != "":
		lines = "Realm: " + realm_name + "\n" + lines
	ui.set_info_text(lines)
	# boss health bar: nearest living boss within 48 blocks (same rule as Swift activeBoss)
	var boss_mob: VoxelMob = null
	var boss_dist := 48.0
	for m in mobs:
		if m != null and m.is_boss() and not m.dead and m.health > 0.0:
			var bd: float = m.global_position.distance_to(player.global_position)
			if bd < boss_dist:
				boss_dist = bd
				boss_mob = m
	if boss_mob != null:
		ui.set_boss_bar(str(boss_mob.def.get("name", "Boss")).to_upper(), boss_mob.health / maxf(1.0, boss_mob.max_health))
	else:
		ui.set_boss_bar("", 0.0)
	if toast_time > 0.0:
		ui.set_target_text(toast_text)
	elif not mining_key.is_empty():
		ui.set_target_text("%s  %d%%" % [GData.name_of(mining_key), int(mining_progress * 100.0)])
	else:
		ui.set_target_text("")

func show_toast(text: String) -> void:
	toast_text = text
	toast_time = 2.5
	ui.set_target_text(text)

func on_panel_changed() -> void:
	mine_hold = false
	_set_mouse_capture()

func on_inventory_changed() -> void:
	player.refresh_held()
	player.refresh_armor()
	ui.refresh_hotbar()
	ui.refresh_bars()

func apply_text_scale() -> void:
	pass

# --- input ---------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not ui.is_open() and not state.dead:
			player.look(event.relative.x, event.relative.y)
	elif event is InputEventMouseButton:
		if ui.is_open():
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				mine_hold = true
				_try_attack()
			else:
				mine_hold = false
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			action_place()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			select_hotbar((state.hotbar_index + 6) % 7)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			select_hotbar((state.hotbar_index + 1) % 7)
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_on_key(event.keycode)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_look_touch = event.index
			_look_start = event.position
			_look_moved = 0.0
		elif event.index == _look_touch:
			_look_touch = -1
			if _look_moved < 14.0 and not ui.is_open() and not state.dead:
				action_place()
	elif event is InputEventScreenDrag:
		if event.index == _look_touch and not ui.is_open() and not state.dead:
			_look_moved += event.relative.length()
			player.look(event.relative.x, event.relative.y)

func _on_key(k: int) -> void:
	if k >= KEY_1 and k <= KEY_7:
		select_hotbar(k - KEY_1)
		return
	if k == KEY_F3:
		debug_on = not debug_on
		ui.dbg = debug_on
		return
	if ui.is_open():
		if k == KEY_ESCAPE:
			if ui.current_panel == "title":
				return
			if ui.current_panel == "settings":
				ui.open_panel(ui.prev_panel if ui.prev_panel == "title" else "pause")
			elif ui.current_panel == "multiplayer":
				ui.open_panel("title")
			else:
				ui.close_panel()
		return
	match k:
		KEY_ESCAPE:
			ui.open_panel("pause")
		KEY_E:
			ui.open_panel("inventory")
		KEY_C:
			ui.open_panel("craft")
		KEY_T:
			ui.open_panel("trade")
		KEY_F5:
			player.third_person_toggle()
		KEY_Q:
			var out: Dictionary = state.drop_slot(30 + state.hotbar_index, true)
			if not out.is_empty():
				drop_item_near(str(out["key"]), int(out["count"]))
				on_inventory_changed()
		KEY_F2:
			save_game(true)

func select_hotbar(i: int) -> void:
	state.hotbar_index = clampi(i, 0, 6)
	player.refresh_held()
	ui.refresh_hotbar()

# --- player actions ------------------------------------------------------

func _hand_item() -> String:
	var off: String = state.offhand
	var sel: String = state.selected_key()
	# the off hand holds torches or shields when the main hand is not a tool
	if off != "" and (sel == "" or GData.entry.get(sel, {}).get("category", "") in ["food", "potion", "material"]):
		return off
	if sel != "":
		return sel
	return off

func _try_attack() -> void:
	if state.dead or ui.is_open():
		return
	var eye := player.eye_position()
	var dir := player.look_dir()
	var sel: String = state.selected_key()
	var dmg := 2.0
	var info: Dictionary = GData.entry.get(sel, {})
	if str(info.get("category", "")) == "tool" and (sel.ends_with("_sword") or sel.ends_with("_axe") or sel.ends_with("_spear")):
		dmg += float(info.get("tier", 1)) * 1.5
	if state.effects.has("strength"):
		dmg += 3.0
	var best = null
	var best_d := 3.8
	for m in mobs:
		if not is_instance_valid(m) or m.dead:
			continue
		var to: Vector3 = m.center() - eye
		var dist := to.length()
		if dist < best_d and to.normalized().dot(dir) > 0.55:
			best = m
			best_d = dist
	if best != null:
		player.swing = 0.25
		var drops_out: Array = best.take_damage(dmg, player.global_position)
		if not drops_out.is_empty():
			for dtea in drops_out:
				add_or_drop(str(dtea["key"]), int(dtea["count"]), best.center())
			best.queue_free()
			mobs.erase(best)
			show_toast("Defeated " + str(best.def.get("name", best.key)) + " (+%d)" % int(dmg))
		else:
			show_toast("%s  %d/%d" % [str(best.def.get("name", best.key)), int(best.health), int(best.max_health)])

func _tool_factor(block_key: String, hand: String) -> float:
	var need := str(GData.blocks_by_key.get(block_key, {}).get("tool", "any"))
	var info: Dictionary = GData.entry.get(hand, {})
	if str(info.get("category", "")) == "tool" and (need == "any" or str(hand).ends_with("_" + need)):
		return 1.0 / (1.0 + 0.6 * float(info.get("tier", 1)))
	return 1.8

func _build_crack_overlay() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.05, 0.045, 0.04, 0.92)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_crack_mi = MeshInstance3D.new()
	_crack_mi.name = "CrackOverlay"
	_crack_mi.material_override = mat
	_crack_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crack_mi.visible = false
	add_child(_crack_mi)

func _crack_add_quad(verts: PackedVector3Array, inds: PackedInt32Array, base: Vector3, d1: Vector3, d2: Vector3) -> void:
	var b := verts.size()
	verts.append(base)
	verts.append(base + d1)
	verts.append(base + d1 + d2)
	verts.append(base + d2)
	inds.append_array([b, b + 1, b + 2, b, b + 2, b + 3])

## Shows the crack overlay on `cell` up to `stage` (0 = hidden, 1..8 = line pieces shown).
func _set_crack_overlay(cell: Vector3i, stage: int) -> void:
	if _crack_mi == null:
		return
	if stage <= 0:
		if _crack_mi.visible:
			_crack_mi.visible = false
		_crack_stage = -1
		return
	stage = clampi(stage, 1, 8)
	if _crack_mi.visible and _crack_stage == stage and _crack_cell == cell:
		return
	_crack_stage = stage
	_crack_cell = cell
	var verts := PackedVector3Array()
	var inds := PackedInt32Array()
	var eps := 0.006
	var o := Vector3(cell)
	for i in stage:
		var s: Array = CRACK_SEGS[i]
		var u0 := float(s[0])
		var v0 := float(s[1])
		var du := float(s[2])
		var dv := float(s[3])
		_crack_add_quad(verts, inds, o + Vector3(u0, 1.0 + eps, v0), Vector3(du, 0, 0), Vector3(0, 0, dv))
		_crack_add_quad(verts, inds, o + Vector3(u0, -eps, v0), Vector3(du, 0, 0), Vector3(0, 0, dv))
		_crack_add_quad(verts, inds, o + Vector3(1.0 + eps, v0, u0), Vector3(0, dv, 0), Vector3(0, 0, du))
		_crack_add_quad(verts, inds, o + Vector3(-eps, v0, u0), Vector3(0, dv, 0), Vector3(0, 0, du))
		_crack_add_quad(verts, inds, o + Vector3(u0, v0, 1.0 + eps), Vector3(du, 0, 0), Vector3(0, dv, 0))
		_crack_add_quad(verts, inds, o + Vector3(u0, v0, -eps), Vector3(du, 0, 0), Vector3(0, dv, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = inds
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_crack_mi.mesh = mesh
	_crack_mi.visible = true

func _do_mine(dt: float) -> void:
	var hit: Dictionary = world.raycast(player.eye_position(), player.look_dir(), 7.0)
	if hit.is_empty():
		mining_progress = 0.0
		mining_key = ""
		_set_crack_overlay(Vector3i.ZERO, 0)
		return
	var pos: Vector3i = hit["hit"]
	var key: String = hit["key"]
	var def: Dictionary = GData.blocks_by_key.get(key, {})
	var hard = def.get("hardness", 1.0)
	if hard is String:
		if hard == "unbreakable":
			mining_key = key
			mining_progress = 0.0
			_set_crack_overlay(Vector3i.ZERO, 0)
			ui.set_target_text(GData.name_of(key) + " (cannot break)")
			return
		hard = 50.0
	var hand := _hand_item()
	var t: float = float(hard) * _tool_factor(key, hand)
	if state.is_creative():
		t = 0.05
	t = maxf(t, 0.05)
	if pos != mining_pos or key != mining_key:
		mining_pos = pos
		mining_key = key
		mining_progress = 0.0
	mining_progress += dt / t
	if int(mining_progress * 8.0) != int((mining_progress - dt / t) * 8.0):
		player.swing = 0.2
	_set_crack_overlay(mining_pos, clampi(int(mining_progress * 8.0) + 1, 1, 8))
	if mining_progress >= 1.0:
		world.set_block(pos.x, pos.y, pos.z, "air", true)
		audio.play_break()
		_spawn_break_particles(Vector3(pos.x + 0.5, pos.y + 0.5, pos.z + 0.5), key)
		for dtea in def.get("drops", []):
			if float(dtea.get("chance", 1.0)) >= 1.0 or rng.randf() < float(dtea.get("chance", 1.0)):
				add_or_drop(str(dtea["item"]), int(dtea.get("count", 1)), Vector3(pos) + Vector3(0.5, 0.6, 0.5))
		mining_progress = 0.0
		mining_key = ""
		mining_pos = Vector3i(99999, 0, 99999)
		_set_crack_overlay(Vector3i.ZERO, 0)
		if not state.is_creative():
			state.hunger = maxf(0.0, state.hunger - 0.25)
			state.stamina = maxf(0.0, state.stamina - 4.0)

func add_or_drop(key: String, n: int, at: Vector3) -> void:
	var left := state.add_item(key, n)
	if left < n:
		show_toast("+%d %s" % [n - left, GData.name_of(key)])
	if left > 0:
		_spawn_drop(key, left, at)

func _player_blocks_cell(cell: Vector3i) -> bool:
	var p := player.global_position
	return (p.x + 0.3 > float(cell.x) and p.x - 0.3 < float(cell.x + 1) and p.z + 0.3 > float(cell.z) and p.z - 0.3 < float(cell.z + 1) and p.y + 1.8 > float(cell.y) and p.y < float(cell.y + 1))

func action_place() -> void:
	if ui.is_open() or state.dead:
		return
	var sel: String = state.selected_key()
	if sel == "":
		return
	var info: Dictionary = GData.entry.get(sel, {})
	if info.get("kind", "") != "block":
		action_use()
		return
	if bool(info.get("liquid", false)) or str(info.get("hardness", "")) == "unbreakable":
		show_toast(GData.name_of(sel) + " cannot be placed.")
		return
	var hit: Dictionary = world.raycast(player.eye_position(), player.look_dir(), 7.0)
	if hit.is_empty():
		return
	var prev: Vector3i = hit["prev"]
	if world.get_id(prev.x, prev.y, prev.z) != 0:
		return
	if prev.y < 1 or prev.y >= VWorld.HEIGHT:
		return
	if bool(info.get("solid", true)) and _player_blocks_cell(prev):
		return
	# flowers and saplings need ground below
	if sel.ends_with("_sapling") or sel in ["tall_grass", "sunbloom", "emberbell", "skybell", "glowcap", "russcap", "fenlily"]:
		if not world.is_solid_at(prev.x, prev.y - 1, prev.z):
			return
	world.set_block(prev.x, prev.y, prev.z, sel, true)
	audio.play_place()
	player.swing = 0.25
	player.arm_r.rotation.x = -1.2
	if not state.is_creative():
		state.use_selected(1)
	on_inventory_changed()

func action_use() -> void:
	if ui.is_open() or state.dead:
		return
	# Using near a Tinkerfolk villager opens the trade panel.
	for m in mobs:
		if is_instance_valid(m) and not m.dead and m.job != "" and m.global_position.distance_to(player.global_position) < 3.6:
			ui.open_panel("trade")
			return
	# Lever and portal cores are used by looking at the block.
	var hit: Dictionary = world.raycast(player.eye_position(), player.look_dir(), 6.0)
	if not hit.is_empty():
		var hkey := str(hit.get("key", ""))
		if hkey == "lever":
			var on: bool = world.toggle_lever(hit["hit"])
			show_toast("Lever ON: lamps light through copper wire." if on else "Lever OFF.")
			return
		for rd in GData.realms:
			if str(rd.get("portal", "")) == hkey:
				use_portal_core(str(rd.get("key", "")), str(rd.get("unlock_item", "")), hit["hit"])
				return
	var sel: String = state.selected_key()
	if sel == "":
		return
	if GState.FOOD.has(sel):
		if state.eat(sel):
			player.eating_time = 0.8
			on_inventory_changed()
		else:
			show_toast("Not hungry.")
		return
	if state.use_potion(sel):
		show_toast("Used " + GData.name_of(sel))
		on_inventory_changed()
		return
	if sel == "milk_flask" and state.hunger < GState.MAX_HUNGER:
		state.remove_item(sel, 1)
		state.hunger = minf(GState.MAX_HUNGER, state.hunger + 6.0)
		on_inventory_changed()
		return
	show_toast(GData.name_of(sel) + ": " + str(GData.entry.get(sel, {}).get("use", "")))

## Using a portal core: with the realm's sigil it enters the realm; inside a realm it returns to the overworld.
func use_portal_core(realm_key: String, unlock_item: String, _core_cell: Vector3i) -> void:
	if world.realm != "":
		_change_realm("")
		return
	if not state.is_creative():
		if unlock_item == "" or state.count(unlock_item) < 1:
			show_toast("The core is dark. It needs the %s." % GData.name_of(unlock_item))
			return
		state.remove_item(unlock_item, 1)
		on_inventory_changed()
	return_from_realm = player.global_position
	_change_realm(realm_key)

## Swaps the world to a realm (or back to the overworld with ""), clears old mobs and shots,
## and puts the player on safe ground. A return portal core is placed next to the realm spawn.
func _change_realm(realm_key: String) -> void:
	world.enter_realm(realm_key)
	for m in mobs:
		if is_instance_valid(m):
			m.queue_free()
	mobs.clear()
	for pr in projectiles:
		if is_instance_valid(pr["node"]):
			pr["node"].queue_free()
	projectiles.clear()
	if realm_key == "":
		player.global_position = return_from_realm
		player.vel = Vector3.ZERO
		player.has_fall_start = false
		show_toast("Back in the overworld.")
		return
	var spawn := world.realm_spawn()
	player.global_position = spawn
	player.vel = Vector3.ZERO
	player.has_fall_start = false
	var core_key := "lumen_portal_core" if realm_key == "lumen_deeps" else "aether_portal_core"
	var bp := Vector3i(int(floor(spawn.x)) + 2, int(floor(spawn.y)), int(floor(spawn.z)))
	world.set_block(bp.x, bp.y, bp.z, core_key, false)
	var rname := realm_key
	for rd in GData.realms:
		if str(rd.get("key", "")) == realm_key:
			rname = str(rd.get("name", realm_key))
	show_toast("Entered %s. Use the portal core to return." % rname)

func do_trade(give: String, give_n: int, get_key: String, get_n: int) -> void:
	if state.trade(give, give_n, get_key, get_n):
		show_toast("Traded %d %s for %d %s" % [give_n, GData.name_of(give), get_n, GData.name_of(get_key)])
		on_inventory_changed()
		ui.refresh_panel()
	else:
		show_toast("Not enough goods to trade.")

func craft_recipe(r: Dictionary) -> void:
	if state.craft(r):
		player.swing = 0.2
		show_toast("Crafted %s x%d" % [GData.name_of(str(r["output"])), int(r["count"])])
		on_inventory_changed()
		ui.refresh_panel()
	else:
		show_toast("Not enough materials or no room.")

func drop_item_near(key: String, n: int) -> void:
	var dir := player.look_dir()
	dir.y = 0.0
	if dir.length() < 0.01:
		dir = Vector3(0, 0, -1)
	_spawn_drop(key, n, player.global_position + Vector3(0, 1.3, 0) + dir.normalized() * 0.8)

# --- dropped items -------------------------------------------------------

func _spawn_drop(key: String, n: int, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.26, 0.26, 0.26)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = GData.main_color(key)
	mi.material_override = mat
	add_child(mi)
	mi.global_position = at
	var ang := rng.randf() * TAU
	var vel := Vector3(cos(ang) * rng.randf_range(0.6, 1.4), 2.2, sin(ang) * rng.randf_range(0.2, 0.6))
	drops.append({"key": key, "count": n, "node": mi, "t": 0.0, "vel": vel, "settled": false})

func _tick_drops(delta: float) -> void:
	for i in range(drops.size() - 1, -1, -1):
		var d = drops[i]
		var n: MeshInstance3D = d["node"]
		if not is_instance_valid(n):
			drops.remove_at(i)
			continue
		d["t"] = float(d["t"]) + delta
		if not bool(d["settled"]):
			var v: Vector3 = d["vel"]
			v.y -= 18.0 * delta
			var p: Vector3 = n.global_position + v * delta
			var gy := world.top_solid_y(int(floor(p.x)), int(floor(p.z)))
			if p.y <= float(gy + 1.2):
				p.y = float(gy + 1.2)
				d["settled"] = true
			d["vel"] = v
			n.global_position = p
		else:
			n.position.y = float(world.top_solid_y(int(floor(n.position.x)), int(floor(n.position.z))) + 1.2) + sin(float(d["t"]) * 3.0) * 0.08
			n.rotation.y += delta * 2.2
		if float(d["t"]) > 0.6 and not state.dead and n.global_position.distance_to(player.global_position + Vector3(0, 0.9, 0)) < 1.6:
			var left := state.add_item(str(d["key"]), int(d["count"]))
			if left < int(d["count"]):
				show_toast("+%d %s" % [int(d["count"]) - left, GData.name_of(str(d["key"]))])
				on_inventory_changed()
			if left <= 0:
				n.queue_free()
				drops.remove_at(i)
			else:
				d["count"] = left
		elif float(d["t"]) > 180.0:
			n.queue_free()
			drops.remove_at(i)

# --- mobs ----------------------------------------------------------------

func _tick_mobs(delta: float) -> void:
	for i in range(mobs.size() - 1, -1, -1):
		var m = mobs[i]
		if not is_instance_valid(m) or m.is_queued_for_deletion():
			mobs.remove_at(i)
			continue
		if m.dead:
			m.defeat_time = float(m.get_meta("defeat_t", 0.0)) + delta
			m.set_meta("defeat_t", m.defeat_time)
			if m.defeat_time > 0.8:
				m.queue_free()
				mobs.remove_at(i)
			continue
		m.tick(delta, player.global_position, not state.dead)
		if m.pending_shot:
			m.pending_shot = false
			_spawn_projectile(m.center(), player.global_position + Vector3(0, 0.9, 0), m.damage, _projectile_colour(m.key), 16.0)
		if m.boss_special:
			m.boss_special = false
			var base_dir: Vector3 = (player.global_position + Vector3(0, 0.9, 0) - m.center()).normalized()
			var col: Color = _projectile_colour(m.key)
			for k in [-1, 0, 1]:
				var dir: Vector3 = base_dir.rotated(Vector3.UP, float(k) * 0.22)
				_spawn_projectile(m.center(), m.center() + dir * 8.0, m.damage * 0.6, col, 13.0)
		if m.global_position.distance_to(player.global_position) > 140.0 and not m.persistent:
			m.queue_free()
			mobs.remove_at(i)
	# natural spawning
	spawn_timer -= delta
	if spawn_timer > 0.0 or ui.is_open() or state.dead:
		return
	spawn_timer = 2.5
	var cap := 7 if is_mobile else 14
	if mobs.size() >= cap or state.difficulty == "peaceful":
		return
	var pp := player.global_position
	for attempt in 10:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(18.0, 40.0)
		var x := int(floor(pp.x + cos(ang) * dist))
		var z := int(floor(pp.z + sin(ang) * dist))
		var bkey := world.biome_at(x, z)
		var bdef: Dictionary = GData.biome(bkey)
		var t := day_seconds / DAY_LEN
		var is_day := t < 0.53 or t > 0.97
		var sp: Dictionary = bdef.get("spawns", {})
		var list: Array = (sp.get("passive", []) if is_day else sp.get("hostile", [])).duplicate()
		if not is_day and state.difficulty == "peaceful":
			continue
		var gy := world.top_solid_y(x, z)
		var surf_liquid: String = world.is_liquid_at(x, gy, z)
		if surf_liquid != "":
			list = sp.get("water", []).duplicate()
		elif world.get_block_key(x, gy, z) == "water":
			list = sp.get("water", []).duplicate()
		list = list.filter(func(mk): return GData.mob_by_key.has(mk) and str(GData.mob_by_key[mk].get("category", "")) != "boss" and str(GData.mob_by_key[mk].get("category", "")) != "trader")
		if list.is_empty():
			continue
		var mk := str(list[rng.randi() % list.size()])
		var pos := Vector3(x + 0.5, float(gy + 1), z + 0.5)
		if surf_liquid != "":
			pos.y = float(gy) + 0.5
		var mob := VoxelMob.new()
		add_child(mob)
		mob.setup(world, mk, pos)
		mobs.append(mob)
		return

func on_mob_hit_player(mob) -> void:
	apply_mob_damage(float(mob.damage))

## Applies a mob hit (melee, boss pulse or projectile) with the difficulty and stoneskin rules.
func apply_mob_damage(base: float) -> void:
	if state.dead or state.is_creative():
		return
	var dmg := base * float(state.diff().get("mob_damage", 1.0))
	if state.effects.has("stoneskin"):
		dmg *= 0.6
	if dmg <= 0.0:
		return
	state.damage(dmg)
	audio.play_hurt()
	player.hurt_time = 0.25
	player.shake = 0.7
	if state.dead and not _death_shown:
		_on_player_death()

func _projectile_colour(key: String) -> Color:
	match key:
		"cinderling":
			return Color(1.0, 0.45, 0.12)
		"lumenling":
			return Color(0.55, 0.85, 1.0)
		"rimewarden":
			return Color(0.60, 0.90, 1.0)
		"aether_serpent":
			return Color(0.85, 0.70, 1.0)
	return Color(0.92, 0.88, 0.75)

## Spawns a hostile projectile that flies from `from` toward `to` and hurts the player on contact.
func _spawn_projectile(from: Vector3, to: Vector3, dmg: float, col: Color, speed := 16.0) -> Dictionary:
	var dir := to - from
	if dir.length() < 0.01:
		return {}
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 0.24, 0.24)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.6
	mi.material_override = mat
	add_child(mi)
	mi.global_position = from
	var rec := {"node": mi, "vel": dir.normalized() * speed, "dmg": dmg, "life": 4.0}
	projectiles.append(rec)
	return rec

func _tick_projectiles(delta: float) -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var pr = projectiles[i]
		var n: MeshInstance3D = pr["node"]
		if not is_instance_valid(n):
			projectiles.remove_at(i)
			continue
		pr["life"] = float(pr["life"]) - delta
		n.global_position += (pr["vel"] as Vector3) * delta
		n.rotate_y(delta * 6.0)
		var p := n.global_position
		if float(pr["life"]) <= 0.0:
			n.queue_free()
			projectiles.remove_at(i)
			continue
		if not state.dead and p.distance_to(player.global_position + Vector3(0, 0.9, 0)) < 0.8:
			apply_mob_damage(float(pr["dmg"]))
			n.queue_free()
			projectiles.remove_at(i)
			continue
		var bx := int(floor(p.x))
		var by := int(floor(p.y))
		var bz := int(floor(p.z))
		var bk: String = world.get_block_key(bx, by, bz)
		if bk != "air" and bk != "" and world.is_liquid_at(bx, by, bz) == "" and not bk.ends_with("_portal_core"):
			n.queue_free()
			projectiles.remove_at(i)

## Spawns a persistent boss with its data health and sigil drop (used by arenas and tests).
func spawn_boss(key: String, at: Vector3) -> VoxelMob:
	var mob := VoxelMob.new()
	add_child(mob)
	mob.setup(world, key, at)
	mobs.append(mob)
	show_toast(GData.name_of(key) + " awakens!")
	return mob

# --- debug / test helpers ------------------------------------------------

func request_panel(name: String) -> void:
	if name == "none":
		ui.close_panel()
	else:
		ui.open_panel(name)
