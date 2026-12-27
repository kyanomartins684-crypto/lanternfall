extends Node3D

const SIZE := 16
const HEIGHT := 32
const COLORS := {1: Color("8A5A35"), 2: Color("5FAE3E"), 3: Color("808488"), 4: Color("6E5236"), 5: Color("3F8F3A"), 6: Color("B08A55")}
const SAVE := "user://world.save"
const FACES := {
	Vector3i(1, 0, 0): [Vector3(1,0,0), Vector3(1,1,0), Vector3(1,1,1), Vector3(1,0,1)],
	Vector3i(-1, 0, 0): [Vector3(0,0,0), Vector3(0,0,1), Vector3(0,1,1), Vector3(0,1,0)],
	Vector3i(0, 1, 0): [Vector3(0,1,0), Vector3(0,1,1), Vector3(1,1,1), Vector3(1,1,0)],
	Vector3i(0, -1, 0): [Vector3(0,0,0), Vector3(1,0,0), Vector3(1,0,1), Vector3(0,0,1)],
	Vector3i(0, 0, 1): [Vector3(0,0,1), Vector3(1,0,1), Vector3(1,1,1), Vector3(0,1,1)],
	Vector3i(0, 0, -1): [Vector3(0,0,0), Vector3(0,1,0), Vector3(1,1,0), Vector3(1,0,0)],
}

var blocks := {}
var chunks := {}

func generate(radius: int) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 1234
	noise.frequency = 0.03
	for x in range(-radius * SIZE, radius * SIZE):
		for z in range(-radius * SIZE, radius * SIZE):
			var top := clampi(12 + int(noise.get_noise_2d(x, z) * 8.0), 1, HEIGHT - 2)
			for y in range(top + 1):
				var id := 3
				if y == top:
					id = 2
				elif y > top - 3:
					id = 1
				blocks[Vector3i(x, y, z)] = id
	for x in range(-radius * SIZE + 4, radius * SIZE - 4, 11):
		for z in range(-radius * SIZE + 4, radius * SIZE - 4, 13):
			add_tree(x, z)
	if FileAccess.file_exists(SAVE):
		blocks = FileAccess.open(SAVE, FileAccess.READ).get_var()
	for cx in range(-radius, radius):
		for cz in range(-radius, radius):
			rebuild(Vector2i(cx, cz))

func add_tree(x: int, z: int) -> void:
	var y := HEIGHT - 1
	while y > 0 and not blocks.has(Vector3i(x, y, z)):
		y -= 1
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			for dy in range(4, 7):
				blocks[Vector3i(x + dx, y + dy, z + dz)] = 5
	for dy in range(1, 6):
		blocks[Vector3i(x, y + dy, z)] = 4

func save_world() -> void:
	FileAccess.open(SAVE, FileAccess.WRITE).store_var(blocks)

func chunk_of(p: Vector3i) -> Vector2i:
	return Vector2i(floori(p.x / float(SIZE)), floori(p.z / float(SIZE)))

func set_block(p: Vector3i, id: int) -> void:
	if p.y < 1 or p.y >= HEIGHT:
		return
	if id == 0:
		blocks.erase(p)
	else:
		blocks[p] = id
	var dirty := {chunk_of(p): true}
	for dir in FACES:
		dirty[chunk_of(p + dir)] = true
	for key in dirty:
		rebuild(key)

func rebuild(key: Vector2i) -> void:
	if chunks.has(key):
		chunks[key].queue_free()
		chunks.erase(key)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for x in range(key.x * SIZE, (key.x + 1) * SIZE):
		for z in range(key.y * SIZE, (key.y + 1) * SIZE):
			for y in range(HEIGHT):
				var p := Vector3i(x, y, z)
				if not blocks.has(p):
					continue
				for dir in FACES:
					if blocks.has(p + dir):
						continue
					var shade := 1.0 if dir.y == 1 else (0.6 if dir.y == -1 else 0.8)
					var c: Color = COLORS[blocks[p]] * shade
					c.a = 1.0
					for i in [0, 1, 2, 0, 2, 3]:
						st.set_color(c)
						st.set_normal(Vector3(dir))
						st.add_vertex(Vector3(p) + FACES[dir][i])
					count += 1
	if count == 0:
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mesh := st.commit()
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = mat
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var tri := mesh.create_trimesh_shape()
	tri.backface_collision = true
	shape.shape = tri
	body.add_child(shape)
	instance.add_child(body)
	add_child(instance)
	chunks[key] = instance
