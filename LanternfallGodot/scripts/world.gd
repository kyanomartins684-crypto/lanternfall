class_name VWorld
extends Node3D
## Seeded voxel world generated from LanternfallShared/data blocks + biomes.
## Chunks are 16 x 16 x 256 columns. All noise is a fixed integer hash so the
## same seed gives the same world every run (phase 4 test checks a seed vector).

const CHUNK := 16
const HEIGHT := 256
const SEA := 62
const FACE_SHADE := [0.82, 0.82, 1.0, 0.55, 0.72, 0.72]
const FACE_DATA := [
	{"n": Vector3(1, 0, 0), "c": [[Vector3(1, 0, 1), 0.0, 1.0], [Vector3(1, 0, 0), 1.0, 1.0], [Vector3(1, 1, 0), 1.0, 0.0], [Vector3(1, 1, 1), 0.0, 0.0]]},
	{"n": Vector3(-1, 0, 0), "c": [[Vector3(0, 0, 0), 0.0, 1.0], [Vector3(0, 0, 1), 1.0, 1.0], [Vector3(0, 1, 1), 1.0, 0.0], [Vector3(0, 1, 0), 0.0, 0.0]]},
	{"n": Vector3(0, 1, 0), "c": [[Vector3(0, 1, 0), 0.0, 1.0], [Vector3(1, 1, 0), 1.0, 1.0], [Vector3(1, 1, 1), 1.0, 0.0], [Vector3(0, 1, 1), 0.0, 0.0]]},
	{"n": Vector3(0, -1, 0), "c": [[Vector3(0, 0, 0), 0.0, 1.0], [Vector3(1, 0, 0), 1.0, 1.0], [Vector3(1, 0, 1), 1.0, 0.0], [Vector3(0, 0, 1), 0.0, 0.0]]},
	{"n": Vector3(0, 0, 1), "c": [[Vector3(0, 0, 1), 0.0, 1.0], [Vector3(1, 0, 1), 1.0, 1.0], [Vector3(1, 1, 1), 1.0, 0.0], [Vector3(0, 1, 1), 0.0, 0.0]]},
	{"n": Vector3(0, 0, -1), "c": [[Vector3(1, 0, 0), 0.0, 1.0], [Vector3(0, 0, 0), 1.0, 1.0], [Vector3(0, 1, 0), 1.0, 0.0], [Vector3(1, 1, 0), 0.0, 0.0]]},
]
const ORES := [
	["coal_ore", 3, 200, 0.010], ["copper_ore", 8, 160, 0.007], ["iron_ore", 12, 120, 0.006],
	["silver_ore", 20, 64, 0.004], ["gold_ore", 8, 40, 0.003], ["azurite_ore", 4, 28, 0.0025],
	["garnet_ore", 4, 22, 0.002], ["cinderite_ore", 4, 34, 0.0025],
]
const TREE_DENSITY := {"amber_meadows": 0.005, "umbrella_woods": 0.035, "glass_dunes": 0.007, "frostspine": 0.022,
	"mistfen": 0.014, "goldturf_wilds": 0.026, "tidewake_sea": 0.0, "cinder_reach": 0.012}

var seed_value := 1337
var chunks := {}
var tops := {}
var meshes := {}
var dirty := {}
var lights := {}           # Vector2i -> Array of [wx, wy, wz, level]
var changes := {}          # Vector3i -> key (player edits, for saving)
var opaque_mat: StandardMaterial3D
var trans_mat: StandardMaterial3D
var _bcache := {}
var _hmap := {}            # Vector2i -> PackedInt32Array(256) column heights
var _light_count := 0
var uv_lut: Array = []     # id -> [Rect2 x 6]
var trans_lut: Array = []
var solid_lut: Array = []
var liquid_lut: Array = []
var _id_air := 0
var render_radius := 3
var daylight_tint := Color(1, 1, 1)

func _ready() -> void:
	_init_materials()

func _init_materials() -> void:
	GData.ensure_loaded()
	GTextures.ensure_built()
	if opaque_mat == null:
		opaque_mat = StandardMaterial3D.new()
		opaque_mat.albedo_texture = GTextures.tex
		opaque_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		opaque_mat.vertex_color_use_as_albedo = true
		opaque_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		opaque_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		trans_mat = StandardMaterial3D.new()
		trans_mat.albedo_texture = GTextures.tex
		trans_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		trans_mat.vertex_color_use_as_albedo = true
		trans_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		trans_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		trans_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if uv_lut.is_empty():
		uv_lut.append([])
		trans_lut.append(false)
		solid_lut.append(false)
		liquid_lut.append(false)
		for b in GData.blocks:
			var key: String = str(b["key"])
			var faces: Array = []
			for f in 6:
				# FACE_DATA order is +X, -X, +Y, -Y, +Z, -Z; textures are top (0), side (1), bottom (2).
				var tf := 0 if f == 2 else (2 if f == 3 else 1)
				faces.append(GTextures.uv_rect(key, tf))
			uv_lut.append(faces)
			trans_lut.append(bool(b.get("transparent", false)))
			solid_lut.append(bool(b.get("solid", true)))
			liquid_lut.append(bool(b.get("liquid", false)))

func set_daylight(tint: Color) -> void:
	daylight_tint = tint
	if opaque_mat != null:
		opaque_mat.albedo_color = tint
	if trans_mat != null:
		trans_mat.albedo_color = tint

# --- deterministic noise (shared algorithm, pinned by tests) ---------------

static func _h2(s: int, x: int, z: int) -> float:
	var h: int = (x * 374761393 + z * 668265263 + s * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0xffffff) / 16777215.0

static func _h3(s: int, x: int, y: int, z: int) -> float:
	var h: int = (x * 374761393 + y * 1274126177 + z * 668265263 + s * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0xffffff) / 16777215.0

static func _n2(s: int, x: float, z: float) -> float:
	var xi := int(floor(x))
	var zi := int(floor(z))
	var fx := x - xi
	var fz := z - zi
	var u := fx * fx * (3.0 - 2.0 * fx)
	var v := fz * fz * (3.0 - 2.0 * fz)
	var a := _h2(s, xi, zi)
	var b := _h2(s, xi + 1, zi)
	var c := _h2(s, xi, zi + 1)
	var d := _h2(s, xi + 1, zi + 1)
	return lerpf(lerpf(a, b, u), lerpf(c, d, u), v) * 2.0 - 1.0

static func _fbm2(s: int, x: float, z: float, oct: int) -> float:
	var total := 0.0
	var amp := 1.0
	var norm := 0.0
	var fx := x
	var fz := z
	for i in oct:
		total += _n2(s + i * 17, fx, fz) * amp
		norm += amp
		amp *= 0.5
		fx *= 2.0
		fz *= 2.0
	return total / norm

static func _n3(s: int, x: float, y: float, z: float) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var zi := int(floor(z))
	var fx := x - xi
	var fy := y - yi
	var fz := z - zi
	var u := fx * fx * (3.0 - 2.0 * fx)
	var v := fy * fy * (3.0 - 2.0 * fy)
	var w := fz * fz * (3.0 - 2.0 * fz)
	var c000 := _h3(s, xi, yi, zi)
	var c100 := _h3(s, xi + 1, yi, zi)
	var c010 := _h3(s, xi, yi + 1, zi)
	var c110 := _h3(s, xi + 1, yi + 1, zi)
	var c001 := _h3(s, xi, yi, zi + 1)
	var c101 := _h3(s, xi + 1, yi, zi + 1)
	var c011 := _h3(s, xi, yi + 1, zi + 1)
	var c111 := _h3(s, xi + 1, yi + 1, zi + 1)
	var x00 := lerpf(c000, c100, u)
	var x10 := lerpf(c010, c110, u)
	var x01 := lerpf(c001, c101, u)
	var x11 := lerpf(c011, c111, u)
	return lerpf(lerpf(x00, x10, v), lerpf(x01, x11, v), w) * 2.0 - 1.0

# --- biomes and terrain ---------------------------------------------------

func _pick_biome(temp: float, moist: float, cont: float, volc: float) -> String:
	if cont < -0.24:
		return "tidewake_sea"
	if temp > 0.30 and volc > 0.40:
		return "cinder_reach"
	if temp < -0.26:
		return "frostspine"
	if temp > 0.26 and moist < -0.04:
		return "glass_dunes"
	if temp > 0.14 and moist > 0.28:
		return "goldturf_wilds"
	if moist > 0.30:
		return "mistfen"
	if moist > 0.02:
		return "umbrella_woods"
	return "amber_meadows"

func biome_at(wx: int, wz: int) -> String:
	var cell := Vector2i(wx >> 3, wz >> 3)
	if _bcache.has(cell):
		return _bcache[cell]
	var cx := float(cell.x * 8 + 4)
	var cz := float(cell.y * 8 + 4)
	var temp := _fbm2(seed_value + 11, cx * 0.0030, cz * 0.0030, 2)
	var moist := _fbm2(seed_value + 23, cx * 0.0035, cz * 0.0035, 2)
	var cont := _fbm2(seed_value + 37, cx * 0.0018, cz * 0.0018, 2)
	var volc := _n2(seed_value + 51, cx * 0.005, cz * 0.005)
	var b := _pick_biome(temp, moist, cont, volc)
	_bcache[cell] = b
	return b

func _raw_height(wx: int, wz: int, bkey: String) -> float:
	var b: Dictionary = GData.biome(bkey)
	var hd: Dictionary = b.get("height", {})
	var base := float(hd.get("base", 64))
	var amp := float(hd.get("amplitude", 10))
	var rough := float(hd.get("roughness", 0.5))
	var n := _fbm2(seed_value + 71, wx * 0.0075, wz * 0.0075, 3)
	var d := _n2(seed_value + 83, wx * 0.035, wz * 0.035)
	var h := base + amp * n + amp * 0.28 * rough * d
	if bkey == "tidewake_sea":
		h = minf(h, SEA - 5.0 + n * 3.0)
	return clampf(h, 4.0, 170.0)

func height_at(wx: int, wz: int) -> int:
	var center := biome_at(wx, wz)
	var acc := _raw_height(wx, wz, center) * 2.0
	var weight := 2.0
	for off in [Vector2i(8, 0), Vector2i(-8, 0), Vector2i(0, 8), Vector2i(0, -8)]:
		var b := biome_at(wx + off.x, wz + off.y)
		acc += _raw_height(wx + off.x, wz + off.y, b)
		weight += 1.0
	return clampi(int(round(acc / weight)), 4, HEIGHT - 40)

func top_biome_at(wx: int, wz: int) -> String:
	# the blended, deepest biome decides the surface near borders
	var center := biome_at(wx, wz)
	if biome_at(wx + 8, wz) == center and biome_at(wx - 8, wz) == center and biome_at(wx, wz + 8) == center and biome_at(wx, wz - 8) == center:
		return center
	return biome_at(wx, wz)

## True when the tree rule of generate_chunk plants a tree at this column.
func tree_at(wx: int, wz: int) -> bool:
	var bkey := biome_at(wx, wz)
	var b: Dictionary = GData.biome(bkey)
	var dens := float(TREE_DENSITY.get(bkey, 0.0))
	if dens <= 0.0:
		return false
	var trees: Array = b.get("trees", [])
	if trees.size() == 0:
		return false
	if _h2(seed_value + 201, wx, wz) >= dens:
		return false
	var species := str(trees[int(_h2(seed_value + 211, wx, wz) * 0.999 * trees.size()) % trees.size()])
	if not GData.blocks_by_key.has(species + "_log"):
		return false
	var lx := wx & 15
	var lz := wz & 15
	if lx < 2 or lx > 13 or lz < 2 or lz > 13:
		return false
	return height_at(wx, wz) > SEA + 1

## Nearest tree trunk column to (wx, wz) within max_r blocks, or Vector2i(9999, 9999).
## Only looks at columns that generate_chunk can actually plant trees on.
func tree_within(wx: int, wz: int, max_r: int) -> Vector2i:
	var best := Vector2i(9999, 9999)
	var best_d := 999999
	var c0 := Vector2i(wx >> 4, wz >> 4)
	var rc := int(ceil(float(max_r) / 16.0)) + 1
	for cz in range(-rc, rc + 1):
		for cx in range(-rc, rc + 1):
			var ox := (c0.x + cx) * 16
			var oz := (c0.y + cz) * 16
			for lz in range(2, 14):
				for lx in range(2, 14):
					var tx := ox + lx
					var tz := oz + lz
					var ddx := tx - wx
					var ddz := tz - wz
					var d := ddx * ddx + ddz * ddz
					if d > max_r * max_r or d >= best_d or d < 9:
						continue
					if tree_at(tx, tz):
						best_d = d
						best = Vector2i(tx, tz)
	return best

## Tree trunk position near (wx, wz), or Vector3.ZERO when there is none.
func nearest_tree(wx: int, wz: int, max_r: int = 16) -> Vector3:
	var t := tree_within(wx, wz, max_r)
	if t.x == 9999:
		return Vector3.ZERO
	return Vector3(t.x + 0.5, float(height_at(t.x, t.y) + 1), t.y + 0.5)

## Dry land: not sea biome, above sea level.
func is_dry_land(wx: int, wz: int) -> bool:
	if biome_at(wx, wz) == "tidewake_sea":
		return false
	if height_at(wx, wz) <= SEA + 2:
		return false
	return true

func _flat_dry(wx: int, wz: int, h: int) -> bool:
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if biome_at(wx + dx, wz + dz) == "tidewake_sea":
				return false
			var hh := height_at(wx + dx, wz + dz)
			if hh <= SEA + 1 or absi(hh - h) > 1:
				return false
	return true

func _spawn_candidates(r: int, step: int) -> Array:
	if r == 0:
		return [Vector2i(0, 0)]
	var out: Array = []
	for t in range(-r, r + 1, step):
		out.append(Vector2i(t, -r))
		out.append(Vector2i(t, r))
		out.append(Vector2i(-r, t))
		out.append(Vector2i(r, t))
	return out

## Walks the world outward from the origin in rings and returns the first dry land column
## with grass, dirt and trees within 12 blocks. Never returns a water column.
func find_spawn() -> Vector3:
	# 1) grass biomes with trees (amber meadows, umbrella woods, goldturf wilds)
	var p := _find_spawn_in(["amber_meadows", "umbrella_woods", "goldturf_wilds"], 1200)
	if p != Vector3.ZERO:
		return p
	# 2) any biome with trees (snow, fen, dunes)
	p = _find_spawn_in(["frostspine", "mistfen", "glass_dunes"], 900)
	if p != Vector3.ZERO:
		return p
	# 3) any flat dry land
	var land_only := Vector3.ZERO
	for r in range(0, 600, 8):
		for q in _spawn_candidates(r, 8 if r > 0 else 1):
			if biome_at(q.x, q.y) == "tidewake_sea":
				continue
			var h := height_at(q.x, q.y)
			if h > SEA + 2 and h < HEIGHT - 40 and _flat_dry(q.x, q.y, h):
				return Vector3(q.x + 0.5, float(h + 1), q.y + 0.5)
	push_warning("find_spawn: no dry land in 600 blocks; using origin")
	return Vector3(0.5, float(height_at(0, 0) + 1), 0.5)

func _find_spawn_in(biomes_ok: Array, max_r: int) -> Vector3:
	for r in range(0, max_r + 1, 8):
		for q in _spawn_candidates(r, 8 if r > 0 else 1):
			var bkey := biome_at(q.x, q.y)
			if not (bkey in biomes_ok):
				continue
			var h := height_at(q.x, q.y)
			if h <= SEA + 2 or h >= HEIGHT - 40:
				continue
			if not _flat_dry(q.x, q.y, h) or tree_at(q.x, q.y):
				continue
			# a tree 7..14 blocks away: close enough to see clearly, far enough to fit the whole tree in view
			var t := tree_within(q.x, q.y, 14)
			if t.x == 9999:
				continue
			if Vector2(t.x - q.x, t.y - q.y).length() < 7.0:
				continue
			return Vector3(q.x + 0.5, float(h + 1), q.y + 0.5)
	return Vector3.ZERO

# --- chunk data -----------------------------------------------------------

func chunk_of(x: int, z: int) -> Vector2i:
	return Vector2i(x >> 4, z >> 4)

func reset(new_seed: int) -> void:
	for m in meshes.values():
		if is_instance_valid(m):
			m.queue_free()
	meshes.clear()
	chunks.clear()
	tops.clear()
	dirty.clear()
	lights.clear()
	_hmap.clear()
	_light_count = 0
	changes.clear()
	_bcache.clear()
	seed_value = new_seed

func key_id(key: String) -> int:
	return int(GData.block_id.get(key, 0))

func id_key(id: int) -> String:
	if id <= 0 or id >= GData.block_by_id.size():
		return ""
	return str(GData.block_by_id[id]["key"])

func _idx(lx: int, y: int, lz: int) -> int:
	return (y * CHUNK + lz) * CHUNK + lx

func get_id(wx: int, wy: int, wz: int) -> int:
	if wy < 0:
		return key_id("understone")
	if wy >= HEIGHT:
		return 0
	var c := Vector2i(wx >> 4, wz >> 4)
	if not chunks.has(c):
		return 0
	return int(chunks[c][_idx(wx & 15, wy, wz & 15)])

func get_block_key(wx: int, wy: int, wz: int) -> String:
	return id_key(get_id(wx, wy, wz))

func set_block(wx: int, wy: int, wz: int, key: String, record := true) -> void:
	if wy < 0 or wy >= HEIGHT:
		return
	var c := Vector2i(wx >> 4, wz >> 4)
	if not chunks.has(c):
		generate_chunk(c)
	var arr: PackedByteArray = chunks[c]
	var id := key_id(key)
	arr[_idx(wx & 15, wy, wz & 15)] = id
	chunks[c] = arr
	if wy + 1 > int(tops.get(c, 0)):
		tops[c] = wy + 1
	if record:
		changes[Vector3i(wx, wy, wz)] = key
	_update_light_list(c, wx, wy, wz, key)
	_mark_dirty(c, wx, wy, wz)

func _update_light_list(c: Vector2i, wx: int, wy: int, wz: int, key: String) -> void:
	var lvl := int(GData.blocks_by_key.get(key, {}).get("light", 0))
	var arr: Array = lights.get(c, [])
	# remove old entry at this position
	for i in range(arr.size() - 1, -1, -1):
		if arr[i][0] == wx and arr[i][1] == wy and arr[i][2] == wz:
			arr.remove_at(i)
	if lvl > 0:
		arr.append([wx, wy, wz, lvl])
	lights[c] = arr

func _count_lights() -> int:
	var n := 0
	for arr in lights.values():
		n += arr.size()
	return n

func _mark_dirty(c: Vector2i, wx: int, wy: int, wz: int) -> void:
	dirty[c] = true
	var lx := wx & 15
	var lz := wz & 15
	if lx == 0:
		dirty[Vector2i(c.x - 1, c.y)] = true
	elif lx == 15:
		dirty[Vector2i(c.x + 1, c.y)] = true
	if lz == 0:
		dirty[Vector2i(c.x, c.y - 1)] = true
	elif lz == 15:
		dirty[Vector2i(c.x, c.y + 1)] = true

func _ore_at(wx: int, wy: int, wz: int, bkey: String) -> String:
	var r := _h3(seed_value + 131, wx, wy, wz)
	var depth_bonus := 1.0 + maxf(0.0, 70.0 - float(wy)) * 0.012
	var acc := 0.0
	for o in ORES:
		var okey: String = o[0]
		var lo: int = o[1]
		var hi: int = o[2]
		var p: float = o[3]
		if wy < lo or wy > hi:
			continue
		if okey == "cinderite_ore":
			p *= 4.0 if bkey == "cinder_reach" else 0.5
		elif okey in ["azurite_ore", "garnet_ore", "silver_ore"]:
			p *= depth_bonus
		acc += p
		if r < acc:
			return okey
	return ""

func generate_chunk(c: Vector2i) -> void:
	var arr := PackedByteArray()
	arr.resize(CHUNK * CHUNK * HEIGHT)
	arr.fill(0)
	var ox := c.x * CHUNK
	var oz := c.y * CHUNK
	var hcol := PackedInt32Array()
	hcol.resize(CHUNK * CHUNK)
	var bcol: Array = []
	var top_y := 0
	for lz in CHUNK:
		for lx in CHUNK:
			var wx := ox + lx
			var wz := oz + lz
			var bkey := biome_at(wx, wz)
			var h := height_at(wx, wz)
			hcol[lz * CHUNK + lx] = h
			bcol.append(bkey)
			var b: Dictionary = GData.biome(bkey)
			var surf: Dictionary = b.get("surface", {})
			var top_key := str(surf.get("top", "mossturf"))
			var fill_key := str(surf.get("filler", "loam"))
			var stone_key := str(surf.get("stone", "slate"))
			var deep_key := str(surf.get("deep", "deeprock"))
			var cold := bkey == "frostspine"
			var under_sea := h < SEA
			var top_id := key_id(top_key)
			if under_sea:
				top_id = key_id("pale_sand") if bkey != "mistfen" else key_id("clay")
			var fill_id := key_id(fill_key)
			var stone_id := key_id(stone_key)
			var deep_id := key_id(deep_key)
			if top_id <= 0:
				top_id = key_id("mossturf")
			if fill_id <= 0:
				fill_id = key_id("loam")
			if stone_id <= 0:
				stone_id = key_id("slate")
			if deep_id <= 0:
				deep_id = key_id("deeprock")
			var fill_depth := 3 if not cold else 2
			var cave_top := mini(h - 6, 180)
			for y in range(0, h + 1):
				var id := stone_id
				if y == 0 or (y <= 2 and _h3(seed_value + 7, wx, y, wz) < 0.7):
					id = key_id("understone")
				elif y == h:
					id = top_id
				elif y >= h - fill_depth:
					id = fill_id
				elif y < h - fill_depth - 14:
					id = deep_id
				if y > 1 and y < cave_top and id != key_id("understone"):
					# caves: 3D noise cheese and worm tunnels
					var cn := _n3(seed_value + 101, wx * 0.055, y * 0.085, wz * 0.055)
					if absf(cn) < 0.075:
						id = 0
					elif y < 120 and y > 8:
						var w1 := _n3(seed_value + 113, wx * 0.045, y * 0.06, wz * 0.045)
						var w2 := _n3(seed_value + 127, wx * 0.045, y * 0.06, wz * 0.045)
						if absf(w1) < 0.030 and absf(w2) < 0.030:
							id = 0
				if id == stone_id or id == deep_id:
					var ore := _ore_at(wx, y, wz, bkey)
					if ore != "":
						id = key_id(ore)
				if y <= 9 and id == 0:
					id = key_id("lava") if bkey == "cinder_reach" else 0
				if id != 0:
					arr[_idx(lx, y, lz)] = id
					if y > top_y and id != 0:
						top_y = y
			# water fills to sea level
			for y in range(h + 1, SEA + 1):
				arr[_idx(lx, y, lz)] = key_id("water")
				if y > top_y:
					top_y = y
	# trees and plants (kept 2 blocks inside the chunk so chunks stay independent)
	for lz in range(2, CHUNK - 2):
		for lx in range(2, CHUNK - 2):
			var wx := ox + lx
			var wz := oz + lz
			var h: int = hcol[lz * CHUNK + lx]
			if h <= SEA + 1 or h >= HEIGHT - 30:
				continue
			var bkey: String = bcol[lz * CHUNK + lx]
			var b: Dictionary = GData.biome(bkey)
			var r := _h2(seed_value + 201, wx, wz)
			if r < float(TREE_DENSITY.get(bkey, 0.0)):
				var trees: Array = b.get("trees", [])
				if trees.size() > 0:
					var species := str(trees[int(_h2(seed_value + 211, wx, wz) * 0.999 * trees.size()) % trees.size()])
					if GData.blocks_by_key.has(species + "_log"):
						_place_tree(arr, lx, h, lz, species, wx, wz)
						continue
			# plants on the surface
			var plants: Array = b.get("plants", [])
			if plants.size() > 0 and _h2(seed_value + 223, wx, wz) < 0.07:
				for i in plants.size():
					var pk := str(plants[(int(_h2(seed_value + 229, wx, wz) * 99.0) + i) % plants.size()])
					if pk == "amberberry_bush" or pk == "fern":
						pk = "tall_grass"
					if GData.blocks_by_key.has(pk):
						var pi := _idx(lx, h + 1, lz)
						if arr[pi] == 0:
							arr[pi] = key_id(pk)
							if h + 1 > top_y:
								top_y = h + 1
						break
	chunks[c] = arr
	tops[c] = top_y + 1
	_hmap[c] = hcol
	lights[c] = []

func _place_tree(arr: PackedByteArray, lx: int, h: int, lz: int, species: String, wx: int, wz: int) -> void:
	var th := 4 + int(_h2(seed_value + 233, wx, wz) * 3.99)
	if h + th + 3 >= HEIGHT:
		return
	var log_id := key_id(species + "_log")
	var leaf_id := key_id(species + "_leaves")
	if lx < 2 or lx > CHUNK - 3 or lz < 2 or lz > CHUNK - 3:
		return
	for ty in range(1, th + 1):
		arr[_idx(lx, h + ty, lz)] = log_id
	var top := h + th
	for dy in range(-2, 3):
		# Minecraft-style oak crown: two wide leafy layers, two 3x3 plus layers, one plus-shaped cap.
		var rad := 2 if dy <= -1 else 1
		for dx in range(-rad, rad + 1):
			for dz in range(-rad, rad + 1):
				if rad == 2 and absi(dx) == 2 and absi(dz) == 2:
					continue
				if rad == 1 and absi(dx) == 1 and absi(dz) == 1:
					continue
				var tx := lx + dx
				var tz := lz + dz
				var yy := top + dy
				if tx < 0 or tx >= CHUNK or tz < 0 or tz >= CHUNK or yy < 0 or yy >= HEIGHT:
					continue
				var i := _idx(tx, yy, tz)
				if arr[i] == 0:
					arr[i] = leaf_id

func ensure_chunk(c: Vector2i) -> void:
	if not chunks.has(c):
		generate_chunk(c)

# --- light ---------------------------------------------------------------

func light_at(wx: int, wy: int, wz: int) -> int:
	var c := Vector2i(wx >> 4, wz >> 4)
	var h: int
	if _hmap.has(c):
		h = _hmap[c][(wz & 15) * CHUNK + (wx & 15)]
	else:
		h = height_at(wx, wz)
	var sky := 15
	if wy < h:
		sky = maxi(2, 15 - (h - wy) * 4)
	var best := 0
	if _light_count > 0:
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var arr: Array = lights.get(Vector2i(c.x + dx, c.y + dz), [])
				for l in arr:
					var d: int = absi(int(l[0]) - wx) + absi(int(l[1]) - wy) + absi(int(l[2]) - wz)
					var lv: int = int(l[3]) - d
					if lv > best:
						best = lv
	if wy < 12:
		best = maxi(best, 9)
	return clampi(maxi(sky, best), 0, 15)

# --- meshing -------------------------------------------------------------

func _is_transparent(key: String) -> bool:
	return bool(GData.blocks_by_key.get(key, {}).get("transparent", false))

func build_mesh(c: Vector2i) -> void:
	if not chunks.has(c):
		return
	var old: MeshInstance3D = meshes.get(c)
	if old != null and is_instance_valid(old):
		old.queue_free()
	meshes.erase(c)
	_light_count = _count_lights()
	var arr: PackedByteArray = chunks[c]
	var ox := c.x * CHUNK
	var oz := c.y * CHUNK
	var v := [[], [], [], [], []]   # verts, norms, uvs, cols, inds
	var tv := [[], [], [], [], []]
	var top := mini(int(tops.get(c, HEIGHT)), HEIGHT - 1)
	var n_lights := _light_count
	for lx in CHUNK:
		var wx := ox + lx
		for lz in CHUNK:
			var wz := oz + lz
			for y in range(0, top + 1):
				var id: int = arr[_idx(lx, y, lz)]
				if id == 0:
					continue
				var transparent: bool = trans_lut[id]
				var liquid: bool = liquid_lut[id]
				var target = tv if transparent else v
				# Water top sits a little below a full block (like Minecraft) when it is open to the air.
				var water_top := 1.0
				if liquid:
					var above_id: int = 0
					if y + 1 < HEIGHT:
						above_id = int(arr[_idx(lx, y + 1, lz)])
					if above_id != id:
						water_top = 0.88
				var shade_boost := 1.0
				if id == key_id("lumen_crystal") or id == key_id("lumen_soil") or id == key_id("glowcap") or id == key_id("starstone") or id == key_id("ember_crust"):
					shade_boost = 1.6
				for f in 6:
					var face: Dictionary = FACE_DATA[f]
					var n: Vector3 = face["n"]
					var nx := wx + int(n.x)
					var ny := y + int(n.y)
					var nz := wz + int(n.z)
					var nb_id: int = 0
					if ny >= 0 and ny < HEIGHT:
						if nx >> 4 == c.x and nz >> 4 == c.y:
							nb_id = int(arr[_idx(nx & 15, ny, nz & 15)])
						else:
							nb_id = get_id(nx, ny, nz)
					var nb_trans: bool = trans_lut[nb_id]
					var nb_solid: bool = solid_lut[nb_id]
					if liquid:
						if nb_id == id or (nb_solid and not nb_trans):
							continue
					elif transparent:
						if nb_id == id or (nb_solid and not nb_trans):
							continue
					else:
						if nb_id != 0 and not nb_trans:
							continue
					var uv: Rect2 = uv_lut[id][f]
					var lv := 15
					if ny < HEIGHT and ny > 0:
						if n_lights > 0 or ny < int(_hmap[c][(nz & 15) * CHUNK + (nx & 15)]):
							lv = light_at(nx, ny, nz)
					elif ny <= 0:
						lv = 9
					var br: float = clampf(0.10 + 0.90 * float(lv) / 15.0, 0.0, 1.35) * float(FACE_SHADE[f]) * shade_boost
					br = clampf(br, 0.06, 1.15)
					var col := Color(br, br, br, 1.0)
					var base: int = target[0].size()
					var u0 := uv.position.x
					var v0 := uv.position.y
					var u1 := u0 + uv.size.x
					var v1 := v0 + uv.size.y
					for corner in face["c"]:
						var cy: float = float(y) + float(corner[0].y)
						if liquid and float(corner[0].y) > 0.5:
							cy = float(y) + water_top + _water_wave(float(wx) + float(corner[0].x), float(wz) + float(corner[0].z))
						target[0].append(Vector3(float(wx) + float(corner[0].x), cy, float(wz) + float(corner[0].z)))
						target[1].append(n)
						target[2].append(Vector2(u1 if corner[1] > 0.5 else u0, v1 if corner[2] > 0.5 else v0))
						target[3].append(col)
					target[4].append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	if v[0].is_empty() and tv[0].is_empty():
		return
	var mesh := ArrayMesh.new()
	if not v[0].is_empty():
		_commit_surface(mesh, v, opaque_mat)
	if not tv[0].is_empty():
		_commit_surface(mesh, tv, trans_mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	meshes[c] = mi
	add_child(mi)

## Gentle continuous wave of the water surface, a function of world x/z so neighbouring
## top quads and side rims share the same height and leave no gaps.
func _water_wave(x: float, z: float) -> float:
	return 0.03 * sin(x * 0.95) + 0.02 * cos(z * 1.15)

func _commit_surface(mesh: ArrayMesh, s: Array, mat: Material) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(s[0])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array(s[1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array(s[2])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray(s[3])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(s[4])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

## Builds up to `budget` chunks (data + mesh) near pos, nearest first. Returns count built.
func update_around(pos: Vector3, budget: int) -> int:
	var pc := Vector2i(int(floor(pos.x)) >> 4, int(floor(pos.z)) >> 4)
	var built := 0
	var r := render_radius
	# rebuild dirty chunks first (max 2 per call)
	var dirty_done := 0
	for c in dirty.keys():
		if dirty_done >= 2:
			break
		if absi(c.x - pc.x) <= r + 1 and absi(c.y - pc.y) <= r + 1 and chunks.has(c):
			build_mesh(c)
			dirty.erase(c)
			dirty_done += 1
	for rad in range(0, r + 1):
		if built >= budget:
			break
		for dx in range(-rad, rad + 1):
			for dz in range(-rad, rad + 1):
				if built >= budget:
					break
				if absi(dx) != rad and absi(dz) != rad:
					continue
				var c := Vector2i(pc.x + dx, pc.y + dz)
				if not chunks.has(c) or not meshes.has(c) or dirty.has(c):
					ensure_chunk(c)
					# neighbors must exist for face culling
					build_mesh(c)
					built += 1
	# unload far chunks
	for c in chunks.keys():
		if absi(c.x - pc.x) > r + 2 or absi(c.y - pc.y) > r + 2:
			chunks.erase(c)
			tops.erase(c)
			_hmap.erase(c)
			lights.erase(c)
			dirty.erase(c)
			var m: MeshInstance3D = meshes.get(c)
			if m != null and is_instance_valid(m):
				m.queue_free()
			meshes.erase(c)
	return built

# --- queries -------------------------------------------------------------

func top_solid_y(wx: int, wz: int) -> int:
	var c := chunk_of(wx, wz)
	if not chunks.has(c):
		return height_at(wx, wz)
	var top := mini(int(tops.get(c, 0)), HEIGHT - 1)
	for y in range(top, -1, -1):
		var id := int(chunks[c][_idx(wx & 15, y, wz & 15)])
		if id == 0:
			continue
		var def: Dictionary = GData.block_by_id[id]
		if bool(def.get("solid", true)) and not bool(def.get("liquid", false)):
			return y
	return 0

func is_solid_at(wx: int, wy: int, wz: int) -> bool:
	if wy < 0:
		return true
	if wy >= HEIGHT:
		return false
	var id := get_id(wx, wy, wz)
	if id == 0:
		return false
	var def: Dictionary = GData.block_by_id[id]
	return bool(def.get("solid", true))

func is_liquid_at(wx: int, wy: int, wz: int) -> String:
	var id := get_id(wx, wy, wz)
	if id == 0:
		return ""
	var def: Dictionary = GData.block_by_id[id]
	if bool(def.get("liquid", false)):
		return str(def["key"])
	return ""

## DDA raycast over blocks. Returns {} or {hit: Vector3i, prev: Vector3i, key: String, id: int}.
func raycast(origin: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	var d := dir.normalized()
	var x := int(floor(origin.x))
	var y := int(floor(origin.y))
	var z := int(floor(origin.z))
	var step_x := 1 if d.x > 0.0 else -1
	var step_y := 1 if d.y > 0.0 else -1
	var step_z := 1 if d.z > 0.0 else -1
	var t_delta_x := absf(1.0 / d.x) if absf(d.x) > 0.00001 else 1e9
	var t_delta_y := absf(1.0 / d.y) if absf(d.y) > 0.00001 else 1e9
	var t_delta_z := absf(1.0 / d.z) if absf(d.z) > 0.00001 else 1e9
	var t_max_x := ((float(x) + (1.0 if d.x > 0.0 else 0.0)) - origin.x) / d.x if absf(d.x) > 0.00001 else 1e9
	var t_max_y := ((float(y) + (1.0 if d.y > 0.0 else 0.0)) - origin.y) / d.y if absf(d.y) > 0.00001 else 1e9
	var t_max_z := ((float(z) + (1.0 if d.z > 0.0 else 0.0)) - origin.z) / d.z if absf(d.z) > 0.00001 else 1e9
	var px := x
	var py := y
	var pz := z
	var t := 0.0
	for i in 200:
		if t > max_dist:
			break
		if y >= 0 and y < HEIGHT:
			var id := get_id(x, y, z)
			if id != 0:
				var def: Dictionary = GData.block_by_id[id]
				if not bool(def.get("liquid", false)):
					return {"hit": Vector3i(x, y, z), "prev": Vector3i(px, py, pz), "key": str(def["key"]), "id": id}
		px = x
		py = y
		pz = z
		if t_max_x < t_max_y and t_max_x < t_max_z:
			x += step_x
			t = t_max_x
			t_max_x += t_delta_x
		elif t_max_y < t_max_z:
			y += step_y
			t = t_max_y
			t_max_y += t_delta_y
		else:
			z += step_z
			t = t_max_z
			t_max_z += t_delta_z
	return {}

func changes_list() -> Array:
	var out: Array = []
	for k in changes.keys():
		out.append([k.x, k.y, k.z, changes[k]])
	return out

func apply_changes(list: Array) -> void:
	for e in list:
		if e.size() >= 4:
			var key := str(e[3])
			if GData.blocks_by_key.has(key):
				set_block(int(e[0]), int(e[1]), int(e[2]), key, true)

func set_block_no_record(wx: int, wy: int, wz: int, key: String) -> void:
	set_block(wx, wy, wz, key, false)
