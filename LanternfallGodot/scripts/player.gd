class_name GPlayer
extends Node3D
## The Explorer: kinematic AABB movement against the voxel world, camera, body model and animation.
## Movement numbers follow DESIGN.md section 11 (walk 4.3, sprint 5.6, sneak 1.3, swim 2.2,
## jump 1.25 blocks, gravity 30, coyote 0.1 s, jump buffer 0.12 s, sneak edge stop, fall damage above 3).

const HALF_W := 0.3
const HEIGHT := 1.8
const EYE := 1.62
const WALK := 4.3
const SPRINT := 5.6
const SNEAK := 1.3
const SWIM := 2.2
const JUMP_HEIGHT := 1.25
const GRAVITY := 30.0
const COYOTE := 0.1
const JUMP_BUFFER := 0.12
const FALL_SAFE := 3.0
const AUTOSTEP := 0.6
const JUMP_V := 8.660254
const WALK_CYCLE := 0.8
const SPRINT_CYCLE := 0.5
const WALK_ANGLE := 35.0
const SPRINT_ANGLE := 55.0

var world: VWorld
var state: GState
var cam: Camera3D
var yaw := 0.0
var pitch := 0.0
var vel := Vector3.ZERO
var on_ground := false
var sneaking := false
var sprinting := false
var in_water := false
var in_lava := false
var head_underwater := false
var feet_in_water := false
var fall_start_y := 0.0
var has_fall_start := false
var coyote := 0.0
var jump_buffer := 0.0
var jump_held := false
var kb_jump_held := false
var walk_phase := 0.0
var move_amount := 0.0
var camera_mode := 0        # 0 first person, 1 third person back, 2 third person front
var cam_dist := 4.0
var sensitivity := 0.003
var base_fov := 75.0
var invert_y := false
var reduced_shake := false
var fall_damage_event := 0.0
var shake := 0.0
var swing := 0.0
var hurt_time := 0.0
var land_time := 0.0
var eating_time := 0.0
var bow_time := 0.0
var last_speed := 0.0

# --- model parts
var model: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var head: Node3D
var torso: Node3D
var cape: Node3D
var held: MeshInstance3D
var held_mat: StandardMaterial3D
var mats: Array = []

func setup(w: VWorld, st: GState) -> void:
	world = w
	state = st
	_build_model()
	cam = Camera3D.new()
	cam.fov = base_fov
	cam.near = 0.05
	cam.far = 400.0
	add_child(cam)
	cam.current = true

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mats.append(m)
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

func _build_model() -> void:
	model = Node3D.new()
	add_child(model)
	var cloak := _mat(Color("#1F8A8A"))
	var tunic := _mat(Color("#C9A063"))
	var boots := _mat(Color("#5A3B28"))
	var skin := _mat(Color("#C68E63"))
	var hair := _mat(Color("#3B2A1E"))
	# legs: pivot at the hip (y = 0.72)
	leg_l = Node3D.new()
	leg_l.position = Vector3(-0.13, 0.72, 0)
	model.add_child(leg_l)
	_box(Vector3(0.22, 0.5, 0.24), tunic, Vector3(0, -0.25, 0), leg_l)
	_box(Vector3(0.24, 0.24, 0.30), boots, Vector3(0, -0.60, 0.02), leg_l)
	leg_r = Node3D.new()
	leg_r.position = Vector3(0.13, 0.72, 0)
	model.add_child(leg_r)
	_box(Vector3(0.22, 0.5, 0.24), tunic, Vector3(0, -0.25, 0), leg_r)
	_box(Vector3(0.24, 0.24, 0.30), boots, Vector3(0, -0.60, 0.02), leg_r)
	# torso
	torso = Node3D.new()
	torso.position = Vector3(0, 0.72, 0)
	model.add_child(torso)
	_box(Vector3(0.5, 0.62, 0.3), tunic, Vector3(0, 0.31, 0), torso)
	_box(Vector3(0.54, 0.08, 0.34), boots, Vector3(0, 0.06, 0), torso)          # belt
	_box(Vector3(0.16, 0.16, 0.1), boots, Vector3(0.2, 0.06, 0.2), torso)       # satchel
	# short hooded cloak on the back
	cape = Node3D.new()
	cape.position = Vector3(0, 0.6, -0.16)
	torso.add_child(cape)
	_box(Vector3(0.56, 0.72, 0.06), cloak, Vector3(0, -0.28, -0.02), cape)
	# arms: pivot at the shoulder (y = 1.28)
	arm_l = Node3D.new()
	arm_l.position = Vector3(-0.33, 1.28, 0)
	model.add_child(arm_l)
	_box(Vector3(0.18, 0.46, 0.2), cloak, Vector3(0, -0.23, 0), arm_l)
	_box(Vector3(0.2, 0.16, 0.22), skin, Vector3(0, -0.52, 0), arm_l)           # glove
	arm_r = Node3D.new()
	arm_r.position = Vector3(0.33, 1.28, 0)
	model.add_child(arm_r)
	_box(Vector3(0.18, 0.46, 0.2), cloak, Vector3(0, -0.23, 0), arm_r)
	_box(Vector3(0.2, 0.16, 0.22), skin, Vector3(0, -0.52, 0), arm_r)
	# head with hood (pivot at the neck y = 1.34)
	head = Node3D.new()
	head.position = Vector3(0, 1.34, 0)
	model.add_child(head)
	_box(Vector3(0.48, 0.46, 0.46), skin, Vector3(0, 0.23, 0), head)
	_box(Vector3(0.52, 0.16, 0.5), cloak, Vector3(0, 0.42, -0.02), head)        # hood top
	_box(Vector3(0.52, 0.42, 0.12), cloak, Vector3(0, 0.22, -0.22), head)       # hood back
	_box(Vector3(0.5, 0.06, 0.06), hair, Vector3(0, 0.36, 0.21), head)          # fringe
	_box(Vector3(0.06, 0.06, 0.03), _mat(Color("#1B1B22")), Vector3(-0.11, 0.25, 0.235), head)
	_box(Vector3(0.06, 0.06, 0.03), _mat(Color("#1B1B22")), Vector3(0.11, 0.25, 0.235), head)
	# held item in the right hand
	held_mat = _mat(Color(0.8, 0.8, 0.8))
	held = _box(Vector3(0.14, 0.42, 0.14), held_mat, Vector3(0, -0.66, 0.1), arm_r)
	held.visible = false

func refresh_held() -> void:
	if held == null or state == null:
		return
	var key := state.selected_key()
	if key == "":
		held.visible = false
		return
	held.visible = model.visible
	held_mat.albedo_color = GData.main_color(key)

func refresh_armor() -> void:
	# armor changes the look of the four body parts
	if state == null or torso == null:
		return
	var pieces := {"hood": [head, 1], "coat": [torso, 1], "leggings": [leg_l, 0], "boots": [leg_r, 0]}
	for piece in ["hood", "coat", "leggings", "boots"]:
		var key: String = state.armor.get(piece, "")
		if key != "":
			var c: Color = GData.main_color(key)
			if piece == "coat":
				_color_children(torso, c, 1)
			elif piece == "hood":
				_color_children(head, c, 0)
			elif piece == "leggings":
				_color_legs(c, 0)
			elif piece == "boots":
				_color_legs(c, 1)

func _color_children(parent: Node3D, c: Color, skip_first_torso := 0) -> void:
	# recolour the cloth parts with the armor colour
	for i in parent.get_child_count():
		var ch := parent.get_child(i)
		if ch is MeshInstance3D:
			if parent == torso and (i == 1 or i == 2 or i == 4):
				continue
			if parent == head and i >= 3:
				continue
			var m: StandardMaterial3D = ch.material_override
			if m != null:
				m.albedo_color = c

func _color_legs(c: Color, which: int) -> void:
	# which 0 = leggings (upper leg box), 1 = boots (lower leg box)
	for leg in [leg_l, leg_r]:
		if leg.get_child_count() > which:
			var ch: MeshInstance3D = leg.get_child(which)
			var m: StandardMaterial3D = ch.material_override
			if m != null:
				m.albedo_color = c

# --- input helpers -------------------------------------------------------

func look(dx: float, dy: float) -> void:
	yaw -= dx * sensitivity
	pitch -= dy * sensitivity * (-1.0 if invert_y else 1.0)
	pitch = clampf(pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	rotation.y = yaw

func request_jump() -> void:
	jump_buffer = JUMP_BUFFER

func look_dir() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)).normalized()

func eye_position() -> Vector3:
	return global_position + Vector3(0, EYE - (0.15 if sneaking else 0.0), 0)

func head_world() -> Vector3:
	return global_position + Vector3(0, EYE - (0.15 if sneaking else 0.0), 0)

# --- collision -----------------------------------------------------------

func collides(p: Vector3) -> bool:
	if world == null:
		return false
	var minx := int(floor(p.x - HALF_W))
	var maxx := int(floor(p.x + HALF_W))
	var miny := int(floor(p.y + 0.02))
	var maxy := int(floor(p.y + HEIGHT - 0.02))
	var minz := int(floor(p.z - HALF_W))
	var maxz := int(floor(p.z + HALF_W))
	for x in range(minx, maxx + 1):
		for z in range(minz, maxz + 1):
			for y in range(miny, maxy + 1):
				if world.is_solid_at(x, y, z):
					return true
	return false

## require_all = true: every column under the player must have ground (used for the sneak edge stop).
func has_ground_below(p: Vector3, require_all := false) -> bool:
	if world == null:
		return true
	var y := int(floor(p.y - 0.08))
	for x in range(int(floor(p.x - HALF_W)), int(floor(p.x + HALF_W)) + 1):
		for z in range(int(floor(p.z - HALF_W)), int(floor(p.z + HALF_W)) + 1):
			if world.is_solid_at(x, y, z):
				if not require_all:
					return true
			elif require_all:
				return false
	return require_all

func _liquid_flags() -> void:
	var p := global_position
	var feet := world.is_liquid_at(int(floor(p.x)), int(floor(p.y + 0.2)), int(floor(p.z)))
	var chest := world.is_liquid_at(int(floor(p.x)), int(floor(p.y + 1.0)), int(floor(p.z)))
	var headk := world.is_liquid_at(int(floor(p.x)), int(floor(p.y + EYE)), int(floor(p.z)))
	feet_in_water = feet != ""
	in_water = feet != "" and (chest != "" or feet == "water")
	in_lava = feet == "lava" or chest == "lava"
	head_underwater = headk == "water"

# --- main physics step ---------------------------------------------------

## input_move: x = strafe (+right), y = forward (+away from camera)
func update(dt: float, input_move: Vector2, want_sprint: bool, want_sneak: bool, active := true) -> void:
	if world == null:
		return
	swing = maxf(0.0, swing - dt)
	eating_time = maxf(0.0, eating_time - dt)
	hurt_time = maxf(0.0, hurt_time - dt)
	land_time = maxf(0.0, land_time - dt)
	shake = maxf(0.0, shake - dt * 2.5)
	if state.dead:
		_update_model(dt)
		_update_camera(dt)
		return
	_liquid_flags()
	var move := input_move
	if not active:
		move = Vector2.ZERO
	if move.length() > 1.0:
		move = move.normalized()
	sneaking = want_sneak and not in_water
	var moving_fwd := move.y > 0.2
	sprinting = want_sprint and moving_fwd and not sneaking and not in_water and (state.stamina > 0.0 or state.is_creative())
	var speed := WALK
	if in_water:
		speed = state.speed_multiplier(SWIM)
	elif sneaking:
		speed = SNEAK
	elif sprinting:
		speed = state.speed_multiplier(SPRINT)
	else:
		speed = state.speed_multiplier(WALK)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var wish := (right * move.x + fwd * move.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var target := wish * speed
	# horizontal acceleration
	var accel := 14.0 if on_ground else 3.5
	if in_water:
		accel = 6.0
	vel.x = lerpf(vel.x, target.x, clampf(accel * dt, 0.0, 1.0))
	vel.z = lerpf(vel.z, target.z, clampf(accel * dt, 0.0, 1.0))
	jump_buffer = maxf(0.0, jump_buffer - dt)
	if in_water:
		vel.y -= 9.0 * dt
		if jump_buffer > 0.0 or jump_held or kb_jump_held:
			vel.y = SWIM
			jump_buffer = 0.0
		vel.y = clampf(vel.y, -3.0, SWIM)
		coyote = 0.0
	else:
		vel.y -= GRAVITY * dt
		if jump_buffer > 0.0 and (on_ground or coyote > 0.0):
			vel.y = state.jump_impulse(JUMP_V)
			jump_buffer = 0.0
			coyote = 0.0
			on_ground = false
			has_fall_start = true
			fall_start_y = global_position.y
			land_time = 0.0
		if on_ground:
			coyote = COYOTE
		else:
			coyote = maxf(0.0, coyote - dt)
		vel.y = maxf(vel.y, -60.0)
	var pos := global_position
	var was_grounded := on_ground
	# X axis
	var nx := pos.x + vel.x * dt
	if collides(Vector3(nx, pos.y, pos.z)) or (sneaking and on_ground and not has_ground_below(Vector3(nx, pos.y, pos.z), true)):
		vel.x = 0.0
	else:
		pos.x = nx
	# Z axis
	var nz := pos.z + vel.z * dt
	if collides(Vector3(pos.x, pos.y, nz)) or (sneaking and on_ground and not has_ground_below(Vector3(pos.x, pos.y, nz), true)):
		vel.z = 0.0
	else:
		pos.z = nz
	# Y axis
	var ny := pos.y + vel.y * dt
	if collides(Vector3(pos.x, ny, pos.z)):
		if vel.y <= 0.0:
			# landed
			if not was_grounded and has_fall_start:
				var dist: float = fall_start_y - pos.y
				var fdmg := roundf(dist - FALL_SAFE)
				if dist > FALL_SAFE and fdmg >= 1.0:
					fall_damage_event += fdmg
					land_time = 0.25
				elif dist > 0.8:
					land_time = 0.15
			has_fall_start = false
			on_ground = true
		vel.y = 0.0
	else:
		pos.y = ny
		on_ground = has_ground_below(pos)
		if on_ground and not was_grounded and has_fall_start:
			var dist2: float = fall_start_y - pos.y
			var fdmg2 := roundf(dist2 - FALL_SAFE)
			if dist2 > FALL_SAFE and fdmg2 >= 1.0:
				fall_damage_event += fdmg2
				land_time = 0.25
			has_fall_start = false
		if not on_ground and was_grounded:
			has_fall_start = true
			fall_start_y = pos.y
	global_position = pos
	last_speed = Vector2(vel.x, vel.z).length()
	move_amount = lerpf(move_amount, 1.0 if (last_speed > 0.4 and on_ground) else 0.0, clampf(dt * 10.0, 0.0, 1.0))
	if in_water:
		move_amount = lerpf(move_amount, 0.0, clampf(dt * 8.0, 0.0, 1.0))
	_update_model(dt)
	_update_camera(dt)

func _update_camera(dt: float) -> void:
	if cam == null:
		return
	rotation.y = yaw
	var eye := Vector3(0, EYE - (0.15 if sneaking else 0.0), 0)
	cam.fov = lerpf(cam.fov, base_fov + (6.0 if sprinting else 0.0), clampf(dt * 8.0, 0.0, 1.0))
	if camera_mode == 0:
		cam.position = eye
		cam.rotation = Vector3(pitch, 0, 0)
	else:
		# pull the camera in so it never clips through a block
		var back := Vector3(0, 0, 1 if camera_mode == 1 else -1)
		var dir_world := (global_transform.basis * Vector3(0, 0, 1 if camera_mode == 1 else -1)).normalized()
		var eye_world := global_transform * eye
		var dist := cam_dist
		var hit := world.raycast(eye_world, dir_world, cam_dist + 0.3) if world != null else {}
		if not hit.is_empty():
			var hd: float = eye_world.distance_to(Vector3(hit["hit"]) + Vector3(0.5, 0.5, 0.5))
			dist = clampf(hd - 0.35, 1.2, cam_dist)
		cam.position = eye + back * dist
		cam.rotation = Vector3(pitch, PI if camera_mode == 2 else 0.0, 0)
	# camera shake when hurt or landing (reduced shake option scales it down)
	var sh := 0.0
	if not reduced_shake:
		sh = shake * 0.05
	if sh > 0.0:
		cam.position += Vector3(sin(Time.get_ticks_msec() * 0.05), cos(Time.get_ticks_msec() * 0.043), 0.0) * sh

func _update_model(dt: float) -> void:
	if model == null:
		return
	var first_person := camera_mode == 0
	model.visible = not first_person and not state.dead
	if held != null:
		held.visible = model.visible and state.selected_key() != ""
	# walk / sprint cycle: 0.8 s walk at 35 degrees, 0.5 s sprint at 55 degrees
	var cycle := SPRINT_CYCLE if sprinting else WALK_CYCLE
	var angle := SPRINT_ANGLE if sprinting else WALK_ANGLE
	if last_speed > 0.4 and on_ground:
		var rate := clampf(last_speed / WALK, 0.5, 1.4)
		walk_phase += dt * TAU / cycle * rate
	var sw := sin(walk_phase) * deg_to_rad(angle) * move_amount
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	arm_l.rotation.x = -sw * 0.9
	arm_r.rotation.x = sw * 0.9
	# idle breathing + blink
	var t := Time.get_ticks_msec() * 0.001
	torso.position.y = 0.72 + sin(t * TAU / 3.2) * 0.012
	head.rotation.x = -pitch * 0.35 + sin(t * 0.7) * 0.015
	cape.rotation.x = 0.12 + absf(sw) * 0.5 + (0.25 if sprinting else 0.0) + sin(t * 1.7) * 0.05
	# jump pose, land squash, sneak, swim, hurt, mine/place swing, attack, eat, bow
	if not on_ground and not in_water:
		leg_l.rotation.x = deg_to_rad(-22.0)
		leg_r.rotation.x = deg_to_rad(18.0)
		arm_l.rotation.x = deg_to_rad(-100.0) * clampf(-vel.y / 9.0 + 0.4, 0.0, 1.0) * 0.4
	if in_water:
		leg_l.rotation.x = sin(t * 4.0) * 0.5
		leg_r.rotation.x = -sin(t * 4.0) * 0.5
		arm_l.rotation.x = -sin(t * 4.0) * 0.9 - 0.4
		arm_r.rotation.x = sin(t * 4.0) * 0.9 - 0.4
		model.position.y = sin(t * 2.0) * 0.04
	else:
		model.position.y = 0.0
	var target_scale := Vector3.ONE
	if land_time > 0.0:
		target_scale = Vector3(1.12, 0.84, 1.12)
	if sneaking:
		model.scale = Vector3(1.0, 0.82, 1.0)
	else:
		model.scale = model.scale.lerp(target_scale, clampf(dt * 18.0, 0.0, 1.0))
	if swing > 0.0:
		arm_r.rotation.x = -deg_to_rad(75.0) * sin(clampf(swing / 0.25, 0.0, 1.0) * PI)
	if eating_time > 0.0:
		arm_r.rotation.x = -deg_to_rad(70.0) + sin(t * 18.0) * 0.15
	if bow_time > 0.0:
		arm_l.rotation.x = -deg_to_rad(80.0)
		arm_r.rotation.x = -deg_to_rad(80.0)
	if state.dead:
		model.rotation.x = -PI * 0.5
	else:
		model.rotation.x = 0.0
	if hurt_time > 0.0:
		model.position.x = sin(t * 70.0) * 0.03
	else:
		model.position.x = 0.0

func third_person_toggle() -> void:
	camera_mode = (camera_mode + 1) % 3
