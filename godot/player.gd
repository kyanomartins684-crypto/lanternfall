extends CharacterBody3D

const SPEED := 4.3
const JUMP := 8.7
const GRAVITY := 30.0

var world
var camera := Camera3D.new()
var selected := 1
var inventory := {1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0}
var touch_move := Vector2.ZERO
var touch_jump := false

func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	camera.position.y = 1.6
	add_child(camera)
	camera.make_current()
	if not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func look(relative: Vector2) -> void:
	rotate_y(-relative.x * 0.003)
	camera.rotation.x = clampf(camera.rotation.x - relative.y * 0.003, -1.5, 1.5)

func craft_planks() -> void:
	if inventory[4] > 0:
		inventory[4] -= 1
		inventory[6] += 4

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if event.button_index == MOUSE_BUTTON_LEFT:
			edit(false)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			edit(true)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode >= KEY_1 and event.keycode <= KEY_6:
			selected = event.keycode - KEY_1 + 1
		elif event.keycode == KEY_C:
			craft_planks()

func edit(place: bool) -> void:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * 5.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var side := 0.5 if place else -0.5
	var p := Vector3i((hit.position + hit.normal * side).floor())
	if place:
		var player_box := AABB(global_position - Vector3(0.3, 0, 0.3), Vector3(0.6, 1.8, 0.6))
		if player_box.intersects(AABB(Vector3(p), Vector3.ONE)):
			return
	if p.y < 1 or p.y >= world.HEIGHT:
		return
	if place:
		if inventory[selected] == 0 or world.blocks.has(p):
			return
		inventory[selected] -= 1
	elif world.blocks.has(p):
		inventory[world.blocks[p]] += 1
	world.set_block(p, selected if place else 0)

func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	input.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	input.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	input = (input + touch_move).limit_length(1.0)
	var move := transform.basis * Vector3(input.x, 0, input.y)
	velocity.x = move.x * SPEED
	velocity.z = move.z * SPEED
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_physical_key_pressed(KEY_SPACE) or touch_jump:
		velocity.y = JUMP
	move_and_slide()
	if global_position.y < -10:
		global_position = Vector3(0.5, 30, 0.5)
		velocity = Vector3.ZERO
