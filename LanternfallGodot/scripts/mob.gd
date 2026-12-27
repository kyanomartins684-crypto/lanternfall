class_name VoxelMob
extends Node3D
## Data-driven mob: model, colours, health, speed, damage, sight and drops come from mobs.json.
## States: idle, wander, flee, chase, attack, return.

var world: VWorld
var key := "puffram"
var def := {}
var home := Vector3.ZERO
var target := Vector3.ZERO
var state := "idle"
var state_time := 0.0
var yaw := 0.0
var health := 10.0
var max_health := 10.0
var speed := 2.0
var damage := 0.0
var sight := 10.0
var attack_range := 1.7
var attack_cooldown := 1.4
var attack_timer := 0.0
var windup := 0.0          # > 0 while the attack warning motion plays
var hurt_timer := 0.0
var leg_pivots: Array = []
var head_pivot: Node3D
var wings: Array = []
var model: Node3D
var body_mat: StandardMaterial3D
var base_y := 0.0
var dead := false
var tamed := false
var persistent := false
var phase := 0.0
var move_speed_now := 0.0
var job := ""              # Tinkerfolk job: farmer (straw cape), fisher (net sash), smith (leather bib)
# Ranged mobs fire a projectile during attack windup instead of only biting.
const RANGED_KEYS := ["rattlebone", "cinderling", "lumenling", "rimewarden", "aether_serpent"]
var ranged := false
var ranged_max := 13.0
var pending_shot := false
var boss_special := false
var boss_phase := 0
var boss_timer := 4.0

func setup(w: VWorld, mob_key: String, pos: Vector3) -> void:
	world = w
	key = mob_key
	def = GData.mob_by_key.get(mob_key, {})
	position = pos
	home = pos
	target = pos
	base_y = pos.y
	max_health = float(def.get("health", 10))
	health = max_health
	speed = float(def.get("speed", 2.0))
	damage = float(def.get("damage", 0.0))
	sight = float(def.get("sight_range", 10.0))
	attack_cooldown = float(def.get("attack_cooldown", 1.5))
	persistent = bool(def.get("boss", false)) or bool(def.get("despawn", true)) == false
	ranged = mob_key in RANGED_KEYS
	if is_boss():
		sight = maxf(sight, 22.0)
		attack_cooldown = maxf(attack_cooldown, 2.2)
	if str(def.get("category", "")) == "trader":
		job = GState.TRADE_JOBS[(absi(int(round(pos.x * 3.0))) + absi(int(round(pos.z * 5.0)))) % GState.TRADE_JOBS.size()]
	_build()

func _colors() -> Array:
	var out: Array = []
	var s := str(def.get("colours", ""))
	var re := RegEx.new()
	re.compile("#[0-9A-Fa-f]{6}")
	for m in re.search_all(s):
		out.append(Color(m.get_string()))
	if out.is_empty():
		out.append(Color(0.7, 0.7, 0.7))
	return out

func _mat(c: Color, emissive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if emissive:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.7
	return m

func _box(size: Vector3, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build() -> void:
	var cols := _colors()
	var main := _mat(cols[0])
	body_mat = main
	var accent := _mat(cols[1] if cols.size() > 1 else cols[0].darkened(0.3))
	# Villager job clothes: farmer straw cape, fisher net sash, smith leather bib.
	if job == "farmer":
		main = _mat(Color("#E3C25A"))
		accent = _mat(Color("#B18A34"))
	elif job == "fisher":
		main = _mat(Color("#2E7F9E"))
		accent = _mat(Color("#E8EEF2"))
	elif job == "smith":
		main = _mat(Color("#7A4A2A"))
		accent = _mat(Color("#4C4E55"))
	var eye := _mat(Color(1.0, 0.85, 0.3) if bool(def.get("boss", false)) or str(def.get("category", "")) == "hostile" else Color(0.08, 0.07, 0.06), true)
	model = Node3D.new()
	add_child(model)
	var parts: Array = def.get("model", {}).get("parts", [])
	var tallest := 0.0
	for p in parts:
		var sz: Array = p["size_px"]
		tallest = maxf(tallest, float(sz[1]) / 16.0)
	var flying: bool = bool(def.get("flies", false)) or bool(def.get("floats", false)) or str(def.get("category", "")) == "fish"
	var body_h: float = maxf(0.25, tallest)
	# The first part is the body; the rest are placed around it.
	for i in parts.size():
		var p: Dictionary = parts[i]
		var sz: Array = p["size_px"]
		var size := Vector3(float(sz[0]) / 16.0, float(sz[1]) / 16.0, float(sz[2]) / 16.0)
		var pname := str(p["name"])
		var mat: Material = main if i % 2 == 0 else accent
		if pname == "eye" or pname.find("glow") >= 0 or pname == "core":
			mat = eye
		if i == 0:
			_box(size, mat, Vector3(0, body_h, 0), model)
		elif pname == "head":
			head_pivot = Node3D.new()
			head_pivot.position = Vector3(0, body_h + size.y * 0.3, -size.z * 0.5 - 0.02)
			model.add_child(head_pivot)
			_box(size, mat, Vector3.ZERO, head_pivot)
			_box(Vector3(size.x * 0.22, size.y * 0.2, 0.03), eye, Vector3(-size.x * 0.25, size.y * 0.1, -size.z * 0.5), head_pivot)
			_box(Vector3(size.x * 0.22, size.y * 0.2, 0.03), eye, Vector3(size.x * 0.25, size.y * 0.1, -size.z * 0.5), head_pivot)
		elif pname.find("leg") >= 0:
			var count := 4 if str(def.get("category", "")) != "trader" else 2
			if count == 4:
				for li in 4:
					var pivot := Node3D.new()
					var sx := -1.0 if li % 2 == 0 else 1.0
					var sz2 := -1.0 if li < 2 else 1.0
					pivot.position = Vector3(sx * 0.22, body_h * 0.55, sz2 * body_h * 0.42 * (float(def.get("model", {}).get("height_px", 24)) / 24.0))
					model.add_child(pivot)
					_box(size, mat, Vector3(0, -size.y * 0.5, 0), pivot)
					leg_pivots.append(pivot)
			else:
				for li in 2:
					var pivot2 := Node3D.new()
					pivot2.position = Vector3(-0.12 if li == 0 else 0.12, body_h + 0.05, 0)
					model.add_child(pivot2)
					_box(Vector3(size.x, size.y, size.x), mat, Vector3(0, -size.y * 0.5, 0), pivot2)
					leg_pivots.append(pivot2)
				_box(Vector3(size.x * 2.2, tallest * 0.7, size.x * 1.3), mat, Vector3(0, body_h + size.y * 0.6, 0), model)
		elif pname.find("wing") >= 0:
			for side in [-1.0, 1.0]:
				var wp := Node3D.new()
				wp.position = Vector3(side * 0.08, body_h + body_h * 0.35, 0)
				model.add_child(wp)
				_box(size, mat, Vector3(side * size.x * 0.5, 0, 0), wp)
				wings.append(wp)
		elif pname.find("tail") >= 0:
			var tp := Node3D.new()
			tp.position = Vector3(0, body_h + 0.05, body_h * 0.5)
			model.add_child(tp)
			_box(Vector3(size.x, size.y, size.z), mat, Vector3(0, 0, size.z * 0.5), tp)
			leg_pivots.append(tp)
		elif pname == "antler" or pname == "horn" or pname == "ear" or pname == "antenna":
			for side in [-1.0, 1.0]:
				_box(Vector3(maxf(size.x, 0.05), maxf(size.y, 0.06), maxf(size.z, 0.05)), accent, Vector3(side * 0.14, body_h + tallest * 0.95, -body_h * 0.2), model)
		else:
			_box(size, mat, Vector3(0, body_h + size.y * 0.55, 0), model)
	model.position.y = 0.72 if flying else 0.0
	# health bar for damaged hostile mobs
	phase = randf() * TAU

func center() -> Vector3:
	return global_position + Vector3(0, 0.6, 0)

func is_hostile() -> bool:
	return str(def.get("category", "")) in ["hostile", "boss"] and not tamed

func is_boss() -> bool:
	return bool(def.get("boss", false))

## Boss phases: 0 (above 66% health), 1 (above 33%), 2 (below 33%). Each phase is faster and
## uses its special more often. Rootwarden pulses roots around itself; the others fire a fan.
func _boss_tick(dt: float, _player_pos: Vector3, player_alive: bool, dist: float) -> void:
	if not player_alive:
		return
	var ratio := health / maxf(1.0, max_health)
	var ph := 0 if ratio > 0.66 else (1 if ratio > 0.33 else 2)
	if ph != boss_phase:
		boss_phase = ph
		speed *= 1.15
		attack_cooldown = maxf(0.8, attack_cooldown * 0.82)
		boss_timer = 1.5
	if dist > 28.0:
		return
	boss_timer -= dt
	if boss_timer <= 0.0:
		boss_timer = 6.5 - float(boss_phase) * 1.3
		if key == "rootwarden":
			if dist < 7.0 and damage > 0.0:
				_hit_player(dist)
		else:
			boss_special = true

func _set_state(s: String) -> void:
	if state != s:
		state = s
		state_time = 0.0

func tick(dt: float, player_pos: Vector3, player_alive: bool) -> void:
	if world == null or dead:
		return
	state_time += dt
	attack_timer = maxf(0.0, attack_timer - dt)
	hurt_timer = maxf(0.0, hurt_timer - dt)
	var pos := global_position
	var to_player := player_pos - pos
	to_player.y = 0.0
	var dist := to_player.length()
	var hostile := is_hostile()
	var can_see: bool = hostile and player_alive and dist < sight and not bool(def.get("cave", false))
	if windup > 0.0:
		windup -= dt
		phase += dt * 14.0
		if windup <= 0.0 and player_alive:
			if ranged and dist >= attack_range and dist <= ranged_max + 2.0:
				pending_shot = true
				state_time = 0.0
			elif dist < attack_range + 0.5:
				state_time = 0.0
				if damage > 0.0:
					_hit_player(dist)
		_animate(dt, 0.0)
		return
	match state:
		"idle":
			if can_see:
				_set_state("chase")
			elif state_time > 2.0 + float(int(hash(key)) % 3):
				_pick_wander()
				_set_state("wander")
		"wander":
			if can_see:
				_set_state("chase")
			elif _move_toward(target, speed * 0.5, dt):
				_set_state("idle")
			elif state_time > 8.0:
				_set_state("idle")
		"flee":
			if _move_toward(target, speed * 1.3, dt) or state_time > 4.0:
				_set_state("wander")
				_pick_wander()
		"return":
			if _move_toward(home, speed * 0.8, dt) or state_time > 12.0:
				_set_state("idle")
		"chase":
			if not can_see:
				_set_state("return")
			elif ranged and dist > attack_range and dist <= ranged_max:
				if attack_timer <= 0.0 and damage > 0.0:
					windup = 0.45
					attack_timer = attack_cooldown
				if dist > ranged_max * 0.75:
					_move_toward(player_pos, speed * 0.6, dt)
			elif dist < attack_range:
				if attack_timer <= 0.0 and damage > 0.0:
					windup = 0.35
					attack_timer = attack_cooldown
			else:
				_move_toward(player_pos, speed, dt)
		"attack":
			_set_state("chase")
	if is_boss():
		_boss_tick(dt, player_pos, player_alive, dist)
	# despawn if very far (not bosses or tamed)
	if not persistent and dist > 128.0 and state != "chase":
		queue_free()
	_animate(dt, move_speed_now)

func _hit_player(_dist: float) -> void:
	if not is_inside_tree():
		return
	var main = get_tree().current_scene
	if main == null or not main.has_method("on_mob_hit_player"):
		for n in get_tree().root.get_children():
			if n.has_method("on_mob_hit_player"):
				main = n
				break
	if main != null and main.has_method("on_mob_hit_player"):
		main.on_mob_hit_player(self)

func _pick_wander() -> void:
	var ang := randf() * TAU
	var d := 3.0 + randf() * 6.0
	target = home + Vector3(cos(ang) * d, 0, sin(ang) * d)

func _move_toward(t: Vector3, spd: float, dt: float) -> bool:
	var pos := global_position
	var to := Vector3(t.x - pos.x, 0.0, t.z - pos.z)
	var d := to.length()
	if d < 0.5:
		move_speed_now = 0.0
		return true
	to /= d
	if str(def.get("category", "")) == "fish" or bool(def.get("swims", false)):
		# stay in the water: turn around at the shore
		var ax := pos.x + to.x * spd * dt * 2.0
		var az := pos.z + to.z * spd * dt * 2.0
		if world.is_liquid_at(int(floor(ax)), int(floor(pos.y)), int(floor(az))) == "":
			move_speed_now = 0.0
			return true
		position.x = ax
		position.z = az
		move_speed_now = spd
		yaw = atan2(-to.x, -to.z)
		rotation.y = lerp_angle(rotation.y, yaw, clampf(dt * 6.0, 0.0, 1.0))
		return false
	var nx := pos.x + to.x * spd * dt
	var nz := pos.z + to.z * spd * dt
	var tx := int(floor(nx))
	var tz := int(floor(nz))
	var gy := world.top_solid_y(tx, tz)
	var here_y := int(floor(pos.y + 0.1))
	var liquid := world.is_liquid_at(tx, gy, tz)
	# do not walk into water or off a big drop
	if (liquid != "" and not bool(def.get("aquatic", false))) or absi(gy - (here_y - 1)) > 1 and gy > here_y:
		move_speed_now = 0.0
		return true
	if gy > here_y and not bool(def.get("flies", false)) and not bool(def.get("floats", false)):
		# step up one block only
		if gy - here_y > 1:
			move_speed_now = 0.0
			return true
	position.x = nx
	position.z = nz
	var target_y := float(gy + 1)
	if bool(def.get("flies", false)) or bool(def.get("floats", false)):
		target_y += 1.2 + sin(phase * 0.8) * 0.15
	elif str(def.get("category", "")) == "fish":
		target_y = float(gy) + 0.4
	else:
		target_y = float(gy + 1)
	position.y = lerpf(position.y, target_y, clampf(dt * 9.0, 0.0, 1.0))
	move_speed_now = spd
	yaw = atan2(-to.x, -to.z)
	rotation.y = lerp_angle(rotation.y, yaw, clampf(dt * 7.0, 0.0, 1.0))
	return false

func _animate(dt: float, moving: float) -> void:
	if model == null:
		return
	phase += dt * (2.0 + moving * 2.6)
	# legs / tails
	for i in leg_pivots.size():
		var pv: Node3D = leg_pivots[i]
		if i < leg_pivots.size() and pv == null:
			continue
		if pv.position.z > 0.2 and pv.position.y < 0.3:
			pv.rotation.y = sin(phase * 1.6) * 0.5      # tail
		else:
			var dirn := 1.0 if i % 2 == 0 else -1.0
			pv.rotation.x = lerpf(pv.rotation.x, sin(phase) * 0.6 * dirn * clampf(moving, 0.0, 1.5), clampf(dt * 10.0, 0.0, 1.0))
	for w in wings:
		var side := -1.0 if w.position.x < 0.0 else 1.0
		w.rotation.z = side * (0.35 + sin(phase * 2.2) * 0.55)
	if head_pivot != null:
		head_pivot.position.y += (-windup * 0.04 - head_pivot.position.y) * clampf(dt * 10.0, 0.0, 1.0)
		head_pivot.rotation.x = -0.25 if windup > 0.0 else sin(phase * 0.5) * 0.06
	model.position.y += sin(phase * 0.7) * dt * 0.04
	if hurt_timer > 0.0:
		model.rotation.z = sin(phase * 30.0) * 0.08
	else:
		model.rotation.z = 0.0
	if windup > 0.0:
		model.position.x = sin(phase * 16.0) * 0.10
	else:
		model.position.x = 0.0
	if dead:
		model.rotation.x = -PI * 0.5

## Returns the drops Array when this hit kills the mob, else an empty Array.
func take_damage(amount: float, from_pos: Vector3) -> Array:
	if dead:
		return []
	health -= amount
	hurt_timer = 0.3
	if health <= 0.0:
		dead = true
		state = "defeat"
		var drops: Array = []
		for d in def.get("drops", []):
			if float(d.get("chance", 1.0)) >= 1.0 or randf() < float(d.get("chance", 1.0)):
				drops.append({"key": str(d["item"]), "count": int(d.get("count", 1))})
		return drops
	var away := global_position - from_pos
	away.y = 0.0
	if away.length() > 0.01:
		away = away.normalized()
	if is_hostile():
		_set_state("chase")
	else:
		target = home + away * 8.0
		_set_state("flee")
	return []
