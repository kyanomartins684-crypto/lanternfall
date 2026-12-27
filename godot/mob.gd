extends CharacterBody3D

# Puffram: a passive woolly animal that wanders and hops.
var direction := Vector3.ZERO
var timer := 0.0

func _ready() -> void:
	add_part(Vector3(0.8, 0.7, 1.0), Vector3(0, 0.55, 0), Color("F5F0E6"))
	add_part(Vector3(0.45, 0.45, 0.4), Vector3(0, 0.85, -0.6), Color("5A4636"))
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 0.9, 0.9)
	shape.shape = box
	shape.position.y = 0.45
	add_child(shape)

func add_part(size: Vector3, offset: Vector3, color: Color) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	part.mesh = mesh
	part.position = offset
	add_child(part)

func _physics_process(delta: float) -> void:
	timer -= delta
	if timer <= 0.0:
		timer = randf_range(2.0, 5.0)
		direction = Vector3.ZERO
		if randf() < 0.7:
			direction = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			rotation.y = atan2(-direction.x, -direction.z)
	velocity.x = direction.x * 1.2
	velocity.z = direction.z * 1.2
	if not is_on_floor():
		velocity.y -= 30.0 * delta
	elif is_on_wall():
		velocity.y = 8.7
	move_and_slide()
