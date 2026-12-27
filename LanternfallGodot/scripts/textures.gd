class_name GTextures
extends RefCounted
## Code-drawn 16x16 textures for every block and item, packed into one atlas.
## Colours come from the shared JSON (main, 2 darker, 2 lighter; light from top left).

const T := 16
const COLS := 32
const OUTLINE := Color(0.10, 0.08, 0.07, 1.0)

static var image: Image
static var tex: ImageTexture
static var tiles := {}      # block key -> [top_idx, side_idx, bottom_idx]; item key -> idx
static var built := false
static var atlas_w := 0
static var atlas_h := 0

static func ensure_built() -> void:
	if built:
		return
	built = true
	GData.ensure_loaded()
	var total: int = GData.blocks.size() * 3 + GData.items.size()
	var rows: int = int(ceil(float(total) / float(COLS)))
	atlas_w = COLS * T
	atlas_h = rows * T
	image = Image.create(atlas_w, atlas_h, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var idx := 0
	var shared := _shared_block_atlas()
	if shared != null:
		image.blit_rect(shared, Rect2i(0, 0, mini(shared.get_width(), atlas_w), mini(shared.get_height(), atlas_h)), Vector2i(0, 0))
	for b in GData.blocks:
		var base := idx
		idx += 3
		if shared == null:
			var mode := _block_mode(b)
			for face in 3:
				_paint_block(base + face, b["key"], b["colors"], mode, face)
		tiles[b["key"]] = [base, base + 1, base + 2]
	for it in GData.items:
		if shared == null:
			_paint_item(idx, it["key"], it["colors"])
		tiles[it["key"]] = idx
		idx += 1
	tex = ImageTexture.create_from_image(image)

# Shared Minecraft-style pixel-art atlas from tools/make_pixel_textures.py (same output as the Swift atlas).
static func _shared_block_atlas() -> Image:
	var p := "res://assets/blocks_atlas.png"
	var im := Image.new()
	var err := ERR_FILE_NOT_FOUND
	if FileAccess.file_exists(p):
		var raw := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(raw):
			err = im.load(raw)
		else:
			var f := FileAccess.open(p, FileAccess.READ)
			if f != null:
				err = im.load_png_from_buffer(f.get_buffer(f.get_length()))
	if err != OK:
		return null
	if im.get_format() != Image.FORMAT_RGBA8:
		im.convert(Image.FORMAT_RGBA8)
	return im

static func tile_of(key: String, face := 1) -> int:
	ensure_built()
	if not tiles.has(key):
		return 0
	var t = tiles[key]
	if t is Array:
		return int(t[clampi(face, 0, 2)])
	return int(t)

static func uv_rect(key: String, face := 1) -> Rect2:
	ensure_built()
	var ti := tile_of(key, face)
	var col := ti % COLS
	var row := int(ti / COLS)
	return Rect2(float(col * T) / float(atlas_w), float(row * T) / float(atlas_h), float(T) / float(atlas_w), float(T) / float(atlas_h))

# --- palette helpers -----------------------------------------------------

static func _pal(cols: Dictionary) -> Array:
	return [Color(str(cols.get("deep_shadow", "#333333"))), Color(str(cols.get("shadow", "#555555"))),
		Color(str(cols.get("main", "#888888"))), Color(str(cols.get("light", "#AAAAAA"))),
		Color(str(cols.get("highlight", "#CCCCCC")))]

static func _ramp(p: Array, v: float) -> Color:
	v = clampf(v, 0.0, 0.999)
	return p[int(v * 5.0)]

static func _block_mode(b: Dictionary) -> String:
	var k: String = str(b["key"])
	var txt: String = str(b.get("texture", "")).to_lower()
	var use: String = str(b.get("use", "")).to_lower()
	if k == "water" or k == "lava":
		return "liquid"
	if k.ends_with("_log"):
		return "logs"
	if k.ends_with("_leaves"):
		return "leaves"
	if k.ends_with("_planks") or k.ends_with("_stairs") or k.ends_with("_slab") or k.ends_with("_door") or k.ends_with("_fence") or k in ["workbench", "bookcase", "storage_crate", "loom", "sign"]:
		return "planks"
	if k.ends_with("_bricks") or k.ends_with("_wall"):
		return "bricks"
	if k.ends_with("_ore"):
		return "ore"
	if k.ends_with("_cloth"):
		return "cloth"
	if k == "glass" or k.ends_with("_glass"):
		return "glass"
	if k.ends_with("_sapling") or k in ["emberthorn", "reedstalk", "tall_grass", "sunbloom", "emberbell", "skybell", "glowcap", "russcap", "fenlily", "hanging_vines", "silkweb", "lumen_crystal"]:
		return "plant"
	if k in ["torch", "lantern", "lumen_lamp"]:
		return "lamp"
	if k in ["cut_slate", "cut_deeprock", "cut_pale_sandstone", "cut_chalkstone", "cut_basalt", "cut_lumenrock", "copper_block", "iron_block", "silver_block", "gold_block", "azurite_block", "garnet_block", "aether_portal_core", "lumen_portal_core"]:
		return "metal"
	if k in ["bedroll", "hay_bale", "blast_keg", "ladder", "rail", "booster_rail", "copper_wire", "lever", "push_button", "pressure_plate", "piston", "timer_box", "flask_stand", "rune_altar", "anvil", "kiln", "stew_cauldron"]:
		return "panel"
	if k in ["slate", "deeprock", "basalt", "pebblebed", "mossy_pebblebed", "understone", "starstone", "lumenrock", "cloudstone", "pale_sandstone", "chalkstone"] or txt.find("rock") >= 0 or use.find("rock") >= 0:
		return "rock"
	if k in ["pale_sand", "rust_sand", "gravelbed", "clay", "fen_mud", "snowpack", "rime_ice", "loam", "tilled_loam", "trail_earth", "mossturf", "aether_turf", "cinder_rock", "lumen_soil"]:
		return "ground"
	return "noise"

# --- tile painters -------------------------------------------------------

static func _paint_block(tile: int, key: String, cols: Dictionary, mode: String, face: int) -> void:
	var ox := (tile % COLS) * T
	var oy := int(tile / COLS) * T
	var p := _pal(cols)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + face * 7919
	match mode:
		"logs":
			if face == 0:
				_log_top(ox, oy, p)
			else:
				_bark(ox, oy, p, key)
		"planks":
			_planks(ox, oy, p, rng)
		"leaves":
			# Minecraft-style green canopy: the shared data reuses the log colours for leaves,
			# so paint leaves with their own green ramp (listed in TODO.md for the shared data).
			var lp := [Color("#1F4A18"), Color("#2B6B20"), Color("#3E8F2E"), Color("#57B33C"), Color("#7AD150")]
			_noise(ox, oy, lp, key, face, 0.16, 0.95)
			_leaves_detail(ox, oy, lp, rng)
		"bricks":
			_bricks(ox, oy, p, rng)
		"ore":
			_noise(ox, oy, p, key, face, 0.0, 0.85)
			_ore(ox, oy, p, rng)
		"cloth":
			_cloth(ox, oy, p)
		"glass":
			_glass(ox, oy, p, rng)
		"liquid":
			_liquid(ox, oy, p, key == "lava")
		"plant":
			_plant(ox, oy, p, rng, key)
		"lamp":
			_lamp(ox, oy, p)
		"metal":
			_metal(ox, oy, p, rng, key)
		"rock":
			_noise(ox, oy, p, key, face, 0.0, 0.85)
			_rock_detail(ox, oy, p, rng)
		"ground":
			_noise(ox, oy, p, key, face, 0.0, 0.95)
			_ground_detail(ox, oy, p, rng, key, face)
		"panel":
			_noise(ox, oy, p, key, face, 0.0, 0.80)
			_panel_detail(ox, oy, p, key, face)
		_:
			_noise(ox, oy, p, key, face, 0.0, 0.95)

static func _noise(ox: int, oy: int, p: Array, key: String, face: int, hole_chance: float, top_bias: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + face * 31
	var grid := PackedFloat32Array()
	grid.resize(16)
	for i in 16:
		grid[i] = rng.randf()
	for y in T:
		for x in T:
			var gx := float(x) / 4.0
			var gy := float(y) / 4.0
			var x0 := int(gx) & 3
			var y0 := int(gy) & 3
			var fx: float = gx - floorf(gx)
			var fy: float = gy - floorf(gy)
			var u: float = fx * fx * (3.0 - 2.0 * fx)
			var v: float = fy * fy * (3.0 - 2.0 * fy)
			var g00: float = grid[y0 * 4 + x0]
			var g10: float = grid[y0 * 4 + ((x0 + 1) & 3)]
			var g01: float = grid[((y0 + 1) & 3) * 4 + x0]
			var g11: float = grid[((y0 + 1) & 3) * 4 + ((x0 + 1) & 3)]
			var n: float = lerpf(lerpf(g00, g10, u), lerpf(g01, g11, u), v)
			var val: float = 0.5 + (n - 0.5) * 1.05 * top_bias + 0.10 * (1.0 - (float(x) + float(y)) / 30.0) + (rng.randf() - 0.5) * 0.26
			var c: Color = _ramp(p, val)
			if hole_chance > 0.0 and rng.randf() < hole_chance:
				c.a = 0.0
			image.set_pixel(ox + x, oy + y, c)

static func _px(ox: int, oy: int, x: int, y: int, c: Color) -> void:
	if x >= 0 and x < T and y >= 0 and y < T:
		image.set_pixel(ox + x, oy + y, c)

static func _log_top(ox: int, oy: int, p: Array) -> void:
	for y in T:
		for x in T:
			var d := Vector2(x - 7.5, y - 7.5).length()
			var ring := int(d) % 3
			var c: Color = p[2]
			if d > 7.2:
				c = p[1] if (x + y) % 3 != 0 else p[0]
			elif ring == 0:
				c = p[1]
			elif ring == 1:
				c = p[3]
			if x > 8 and y > 8:
				c = c.darkened(0.10)
			image.set_pixel(ox + x, oy + y, c)
	_px(ox, oy, 7, 7, p[0])
	_px(ox, oy, 8, 8, p[0])

static func _bark(ox: int, oy: int, p: Array, key: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key) + 5
	var col_shift := []
	for x in T:
		col_shift.append(rng.randf_range(-0.22, 0.22))
	for y in T:
		for x in T:
			var val := 0.52 + float(col_shift[x]) + 0.16 * (1.0 - float(x) / 15.0) + (rng.randf() - 0.5) * 0.10
			if x % 5 == 0 and rng.randf() < 0.5:
				val -= 0.18
			image.set_pixel(ox + x, oy + y, _ramp(p, val))

static func _planks(ox: int, oy: int, p: Array, rng: RandomNumberGenerator) -> void:
	for y in T:
		for x in T:
			var band := int(y / 4)
			var val := 0.50 + float((band * 37) % 5) * 0.04 + (1.0 - float(x) / 15.0) * 0.14
			if y % 4 == 0:
				val = 0.08
			elif y % 4 == 3:
				val = 0.28
			elif (x + band * 5) % 11 == 0:
				val = 0.24
			val += (rng.randf() - 0.5) * 0.14
			image.set_pixel(ox + x, oy + y, _ramp(p, val))
	for y in T:
		_px(ox, oy, 0, y, p[1])
		_px(ox, oy, 15, y, p[0])

static func _leaves_detail(ox: int, oy: int, p: Array, rng: RandomNumberGenerator) -> void:
	for i in 26:
		var x := rng.randi_range(0, 15)
		var y := rng.randi_range(0, 15)
		var cur: Color = image.get_pixel(ox + x, oy + y)
		if cur.a > 0.0:
			image.set_pixel(ox + x, oy + y, p[4] if rng.randf() < 0.45 else p[0])

static func _bricks(ox: int, oy: int, p: Array, rng: RandomNumberGenerator) -> void:
	for y in T:
		for x in T:
			var row := int(y / 4)
			var offset := 4 if row % 2 == 1 else 0
			var bx := (x + offset) % 8
			var by := y % 4
			var val := 0.50 + (1.0 - float(x) / 15.0) * 0.12 + (rng.randf() - 0.5) * 0.14
			if by == 0 or bx == 0:
				val = 0.12
			elif by == 1:
				val += 0.16
			elif by == 3:
				val -= 0.14
			image.set_pixel(ox + x, oy + y, _ramp(p, val))

static func _ore(ox: int, oy: int, p: Array, rng: RandomNumberGenerator) -> void:
	for i in 6:
		var cx := rng.randi_range(1, 13)
		var cy := rng.randi_range(1, 12)
		for dy in 2:
			for dx in 2:
				if rng.randf() < 0.8:
					_px(ox, oy, cx + dx, cy + dy, p[4] if rng.randf() < 0.3 else p[3])
		_px(ox, oy, cx, cy + 2, p[1])

static func _cloth(ox: int, oy: int, p: Array) -> void:
	for y in T:
		for x in T:
			var weave := (x + y) % 4
			var val := 0.50 + (1.0 - float(x) / 15.0) * 0.12
			if weave == 0:
				val -= 0.20
			elif weave == 1:
				val += 0.14
			if x % 8 == 0 and y % 8 == 0:
				val = 0.2
			image.set_pixel(ox + x, oy + y, _ramp(p, val))

static func _glass(ox: int, oy: int, p: Array, rng: RandomNumberGenerator) -> void:
	for y in T:
		for x in T:
			var edge := x == 0 or y == 0 or x == 15 or y == 15
			var c: Color
			if edge:
				c = p[4] if (x + y) < 15 else p[1]
				c.a = 0.95
			else:
				var streak := (x - y == 3 or x - y == 4 or x - y == -5)
				c = p[3] if streak else p[2]
				c.a = 0.85 if streak else 0.30 + rng.randf() * 0.08
			image.set_pixel(ox + x, oy + y, c)

static func _liquid(ox: int, oy: int, p: Array, hot: bool) -> void:
	for y in T:
		for x in T:
			var wave := sin(float(x) * TAU / 8.0 + float(y) * (0.9 if hot else 0.45)) * 0.5 + 0.5
			var val := 0.30 + wave * 0.42 + (1.0 - float(y) / 15.0) * 0.12
			if hot and (x * 7 + y * 3) % 11 == 0:
				val = 0.95
			var c: Color = _ramp(p, val)
			c.a = 0.92 if hot else 0.78
			image.set_pixel(ox + x, oy + y, c)

static func _plant(ox: int, oy: int, p: Array, rng: RandomNumberGenerator, key: String) -> void:
	for y in T:
		for x in T:
			image.set_pixel(ox + x, oy + y, Color(0, 0, 0, 0))
	if key == "tall_grass" or key == "reedstalk":
		for i in 9:
			var bx := 1 + i * 1.7
			var h := rng.randi_range(6, 13)
			for y in h:
				if rng.randf() < 0.15 and y > 2:
					continue
				var px := clampi(int(bx + sin(y * 0.5) * 1.2), 0, 15)
				image.set_pixel(ox + px, oy + 15 - y, p[3] if y > h - 4 else (p[2] if rng.randf() < 0.7 else p[1]))
	elif key == "hanging_vines" or key == "silkweb":
		for i in 5:
			var bx := 2 + i * 3
			for y in rng.randi_range(8, 15):
				_px(ox, oy, bx + (1 if (y % 4 == 2) else 0), y, p[3] if y < 5 else p[2])
			_px(ox, oy, bx, 0, p[4])
		if key == "silkweb":
			for i in 3:
				_px(ox, oy, 4 + i * 4, 3 + i, p[4])
				_px(ox, oy, 10 - i * 3, 6 + i, p[3])
	elif key == "lumen_crystal":
		_crystal(ox, oy, p, rng)
	elif key == "emberthorn":
		for y in range(4, 16):
			_px(ox, oy, 7, y, p[2])
			_px(ox, oy, 8, y, p[1])
			if y % 3 == 0:
				_px(ox, oy, 5, y, p[3])
				_px(ox, oy, 10, y - 1, p[3])
				_px(ox, oy, 4, y, p[1])
				_px(ox, oy, 11, y - 1, p[1])
		_px(ox, oy, 7, 2, p[4])
	elif key == "glowcap" or key == "russcap":
		for x in range(4, 12):
			_px(ox, oy, x, 6, p[4] if x < 8 else p[3])
			_px(ox, oy, x, 7, p[2])
		for y in range(7, 14):
			_px(ox, oy, 7, y, p[1])
			_px(ox, oy, 8, y, p[1])
		_px(ox, oy, 5, 7, p[3])
		_px(ox, oy, 10, 7, p[1])
	elif key == "fenlily":
		for a in 16:
			var ang := float(a) * TAU / 16.0
			for r in range(2, 7):
				_px(ox, oy, 7 + int(round(cos(ang) * r)), 8 + int(round(sin(ang) * r * 0.7)), p[3] if r < 5 else p[1])
		_px(ox, oy, 7, 8, p[4])
	else:
		for y in range(7, 16):
			_px(ox, oy, 7, y, p[1])
			_px(ox, oy, 8, y, p[2])
		_px(ox, oy, 5, 11, p[2])
		_px(ox, oy, 10, 12, p[2])
		if key.ends_with("_sapling"):
			for dy in 3:
				for dx in range(-2, 3):
					if abs(dx) + dy <= 3:
						_px(ox, oy, 7 + dx, 8 - dy, p[3] if (dx + dy) % 2 == 0 else p[2])
		else:
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if abs(dx) + abs(dy) <= 3:
						_px(ox, oy, 7 + dx, 5 + dy, p[4] if (dx + dy) < 0 else (p[3] if abs(dx) + abs(dy) < 3 else p[2]))
			_px(ox, oy, 7, 5, p[0])

static func _crystal(ox: int, oy: int, p: Array, rng: RandomNumberGenerator) -> void:
	for i in 4:
		var cx := 3 + i * 3
		var h := rng.randi_range(6, 11)
		for y in h:
			var w := 1 if y > int(h * 0.6) else 0
			for dx in range(-w, w + 1):
				_px(ox, oy, cx + dx, 15 - y, p[3] if dx < 0 else p[2])
		_px(ox, oy, cx, 15 - h, p[4])
		_px(ox, oy, cx - 1, 14, p[4])

static func _lamp(ox: int, oy: int, p: Array) -> void:
	for y in T:
		for x in T:
			image.set_pixel(ox + x, oy + y, Color(0, 0, 0, 0))
	for y in range(3, 13):
		for x in range(5, 11):
			var d := absf(x - 7.5) + absf(y - 7.5) * 0.5
			image.set_pixel(ox + x, oy + y, p[4] if d < 2.0 else (p[3] if d < 3.6 else p[2]))
	for y in range(13, 16):
		_px(ox, oy, 7, y, p[1])
		_px(ox, oy, 8, y, p[0])
	_px(ox, oy, 7, 2, p[1])
	_px(ox, oy, 8, 2, p[1])

static func _metal(ox: int, oy: int, p: Array, rng: RandomNumberGenerator, key: String) -> void:
	for y in T:
		for x in T:
			var val := 0.50 + (1.0 - (float(x) + float(y)) / 30.0) * 0.30 + (rng.randf() - 0.5) * 0.08
			if x == 0 or y == 0:
				val = 0.90
			elif x == 15 or y == 15:
				val = 0.10
			elif x == 1 or y == 1:
				val = 0.72
			elif x == 14 or y == 14:
				val = 0.26
			image.set_pixel(ox + x, oy + y, _ramp(p, val))
	if key.find("portal") >= 0:
		for y in range(3, 13):
			for x in range(3, 13):
				var d := Vector2(x - 7.5, y - 7.5).length()
				if d < 5.0:
					image.set_pixel(ox + x, oy + y, p[4] if d < 2.2 else (p[3] if int(d * 2.0) % 2 == 0 else p[0]))

static func _rock_detail(ox: int, oy: int, p: Array, rng: RandomNumberGenerator) -> void:
	for i in 7:
		var x := rng.randi_range(1, 14)
		var y := rng.randi_range(1, 14)
		var cur := image.get_pixel(ox + x, oy + y)
		if cur.a > 0.0:
			image.set_pixel(ox + x, oy + y, p[0] if rng.randf() < 0.55 else p[4])

static func _ground_detail(ox: int, oy: int, p: Array, rng: RandomNumberGenerator, key: String, face: int) -> void:
	if key == "mossturf" or key == "aether_turf":
		if face == 1:
			for x in T:
				var depth := 3 + ((hash(key + str(x)) & 0x7fffffff) % 3)
				for y in T:
					if y > depth:
						var c: Color = p[1].lerp(p[0], float(y - depth) / 12.0)
						c = c.lerp(Color(0.45, 0.33, 0.22), 0.55)
						c.a = 1.0
						image.set_pixel(ox + x, oy + y, c)
		for i in 16:
			var x := rng.randi_range(0, 15)
			var y := rng.randi_range(0, 15)
			var cur := image.get_pixel(ox + x, oy + y)
			if cur.a > 0.0:
				image.set_pixel(ox + x, oy + y, p[4])
	elif key == "snowpack" or key == "rime_ice":
		for i in 10:
			image.set_pixel(ox + rng.randi_range(0, 15), oy + rng.randi_range(0, 15), p[4] if rng.randf() < 0.6 else p[3])
	elif key == "loam" or key == "tilled_loam" or key == "trail_earth" or key == "fen_mud" or key == "lumen_soil":
		if key == "tilled_loam":
			for x in T:
				image.set_pixel(ox + x, oy + 3, p[0])
				image.set_pixel(ox + x, oy + 9, p[0])
		for i in 14:
			image.set_pixel(ox + rng.randi_range(0, 15), oy + rng.randi_range(0, 15), p[0] if rng.randf() < 0.5 else p[4])
	else:
		for i in 8:
			image.set_pixel(ox + rng.randi_range(0, 15), oy + rng.randi_range(0, 15), p[4] if rng.randf() < 0.5 else p[1])
		if key == "cinder_rock":
			for i in 5:
				image.set_pixel(ox + rng.randi_range(0, 15), oy + rng.randi_range(0, 15), Color(1.0, 0.55, 0.15))

static func _panel_detail(ox: int, oy: int, p: Array, key: String, face: int) -> void:
	for i in T:
		_px(ox, oy, i, 0, p[3])
		_px(ox, oy, 0, i, p[3])
		_px(ox, oy, i, 15, p[0])
		_px(ox, oy, 15, i, p[0])
	if face == 0 or face == 2:
		return
	var sym: Color = p[4]
	if key in ["kiln", "stew_cauldron", "flask_stand", "anvil", "piston"]:
		for y in range(5, 12):
			for x in range(4, 12):
				if absf(x - 7.5) + absf(y - 8.0) < 3.6:
					_px(ox, oy, x, y, sym if y < 8 else p[1])
	elif key in ["bedroll", "hay_bale", "blast_keg"]:
		for y in range(5, 11):
			_px(ox, oy, 4, y, sym)
			_px(ox, oy, 11, y, sym)
			_px(ox, oy, 7, y, p[1])
	elif key in ["rail", "booster_rail", "ladder"]:
		for y in range(2, 14):
			_px(ox, oy, 3, y, p[1])
			_px(ox, oy, 12, y, p[1])
			if y % 3 == 0:
				for x in range(3, 13):
					_px(ox, oy, x, y, p[3])
	else:
		for y in range(4, 12):
			for x in range(4, 12):
				if y == 4 or y == 11 or x == 4 or x == 11:
					_px(ox, oy, x, y, p[1])
		_px(ox, oy, 10, 8, sym)

# --- item icons ----------------------------------------------------------

static func _paint_item(tile: int, key: String, cols: Dictionary) -> void:
	var ox := (tile % COLS) * T
	var oy := int(tile / COLS) * T
	var p := _pal(cols)
	var buf: Array = []
	buf.resize(T * T)
	for i in T * T:
		buf[i] = Color(0, 0, 0, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var cat := ""
	if key.ends_with("_dye"):
		cat = "dye"
	elif key.ends_with("_potion") or key in ["poison_flask", "stamina_tonic", "empty_flask"]:
		cat = "bottle"
	elif key.ends_with("_hood") or key.ends_with("_coat") or key.ends_with("_leggings") or key.ends_with("_boots"):
		cat = key.split("_")[-1]
	elif key.ends_with("_pickaxe") or key.ends_with("_axe") or key.ends_with("_shovel") or key.ends_with("_hoe") or key.ends_with("_sword") or key.ends_with("_spear"):
		cat = key.split("_")[-1]
	elif key in ["stick", "bone", "fishing_rod", "lead_rope", "torch"]:
		cat = "stick"
	elif key in ["arrow", "fire_arrow", "name_tag", "grapple_hook"]:
		cat = "arrow"
	elif key == "bow":
		cat = "bow"
	elif key == "shield":
		cat = "shield"
	elif key in ["water_pail", "lava_pail", "empty_pail", "milk_flask"]:
		cat = "pail"
	elif key in ["bread", "cookie", "cheese", "pumpkin_pie", "roast_meat", "roast_fowl", "cooked_glimmerfish", "glowcap_stew", "garden_stew", "raw_meat", "raw_fowl", "glimmerfish", "glow_eel", "apple", "amberberry", "pumpkin", "sunroot", "potato", "baked_potato", "emberbeet", "dewmelon_slice", "egg", "honey", "moonwheat", "sugar"]:
		cat = "food"
	elif key in ["boat", "rail_cart", "glider_wings", "saddle", "compass", "clock", "spyglass", "shears", "flint", "fire_striker"]:
		cat = "gear"
	elif key in ["book", "paper", "map"]:
		cat = "sheet"
	elif key == "starfall_blade":
		cat = "sword"
	match cat:
		"dye":
			_pile(buf, p, rng)
		"bottle":
			_bottle(buf, p, key == "empty_flask")
		"pickaxe", "axe", "shovel", "hoe", "sword", "spear":
			_tool_diag(buf, p, cat)
		"hood", "coat", "leggings", "boots":
			_armor(buf, p, cat)
		"stick":
			_diag(buf, 3, 12, 12, 3, p[2], 1)
			_px_buf(buf, 12, 3, p[4])
			_px_buf(buf, 13, 2, p[4])
		"arrow":
			_diag(buf, 3, 12, 12, 3, p[2], 1)
			_px_buf(buf, 12, 3, p[4])
			_px_buf(buf, 11, 3, p[3])
			_px_buf(buf, 12, 4, p[3])
			_px_buf(buf, 3, 12, p[4])
			_px_buf(buf, 4, 11, p[3])
		"bow":
			for a in range(-60, 61, 6):
				var ang := deg_to_rad(float(a) - 30.0)
				_px_buf(buf, 8 + int(round(cos(ang) * 7.0)), 8 + int(round(sin(ang) * 7.0)), p[2])
			for y in range(2, 14):
				_px_buf(buf, 6, y, p[4])
		"shield":
			for y in range(2, 14):
				for x in range(3, 13):
					var edge := y == 2 or y == 13 or x == 3 or x == 12
					if not edge and y > 11 and absf(x - 7.5) > 13 - y:
						continue
					_px_buf(buf, x, y, p[3] if edge else p[2])
			for i in 6:
				_px_buf(buf, 7, 4 + i, p[4])
				_px_buf(buf, 8, 4 + i, p[4])
		"pail":
			for y in range(5, 13):
				for x in range(4, 12):
					if y == 5 and (x <= 5 or x >= 10):
						continue
					_px_buf(buf, x, y, p[3] if x < 8 else p[1])
			for x in range(5, 11):
				_px_buf(buf, x, 5, p[4])
		"food":
			for y in range(4, 13):
				for x in range(3, 13):
					if Vector2(x - 7.5, y - 8.0).length() < 4.8:
						var val := 0.55 + (1.0 - (float(x) + float(y)) / 26.0) * 0.30 + (rng.randf() - 0.5) * 0.18
						_px_buf(buf, x, y, _ramp(p, val))
			_px_buf(buf, 6, 5, p[4])
			_px_buf(buf, 7, 5, p[4])
		"gear":
			for y in range(3, 13):
				for x in range(3, 13):
					var d := maxf(absf(x - 7.5), absf(y - 7.5))
					if d < 4.6:
						_px_buf(buf, x, y, p[4] if (x - y) < 0 and d > 3.0 else (p[3] if d > 2.6 else p[2]))
		"sheet":
			for y in range(3, 13):
				for x in range(4, 12):
					_px_buf(buf, x, y, p[4] if y == 4 or y == 12 else p[3])
			for y in range(6, 11, 2):
				for x in range(5, 11):
					_px_buf(buf, x, y, p[1])
		_:
			var is_gem: bool = key in ["azurite", "garnet", "cinderite", "lumen_shard", "lumen_prism", "ember_core", "flint", "coal"]
			if is_gem:
				for y in T:
					for x in T:
						var w := 6.0 - absf(y - 7.5) * 0.85
						if w > 0.0 and absf(x - 7.5) <= w:
							var val := 0.55 + (1.0 - (float(x) + float(y)) / 28.0) * 0.30
							if (x + y) % 5 == 0:
								val -= 0.25
							_px_buf(buf, x, y, _ramp(p, val))
			else:
				for y in range(4, 13):
					for x in range(3, 13):
						if Vector2((x - 7.5) * 0.8, (y - 8.5)).length() < 4.6 + rng.randf_range(-0.6, 0.6):
							var val := 0.50 + (1.0 - (float(x) + float(y)) / 26.0) * 0.28 + (rng.randf() - 0.5) * 0.22
							_px_buf(buf, x, y, _ramp(p, val))
	# 1 pixel dark outline around the filled shape
	for y in T:
		for x in T:
			if buf[y * T + x].a <= 0.0:
				var near := false
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and nx < T and ny >= 0 and ny < T and buf[ny * T + nx].a > 0.0:
						near = true
						break
				if near:
					buf[y * T + x] = OUTLINE
	for y in T:
		for x in T:
			image.set_pixel(ox + x, oy + y, buf[y * T + x])

static func _px_buf(buf: Array, x: int, y: int, c: Color) -> void:
	if x >= 0 and x < T and y >= 0 and y < T:
		buf[y * T + x] = c

static func _diag(buf: Array, x0: int, y0: int, x1: int, y1: int, c: Color, thick: int) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	for i in range(steps + 1):
		var t := float(i) / float(maxi(steps, 1))
		var x := int(round(lerpf(x0, x1, t)))
		var y := int(round(lerpf(y0, y1, t)))
		_px_buf(buf, x, y, c)
		if thick > 0:
			_px_buf(buf, x + 1, y, c)

static func _pile(buf: Array, p: Array, rng: RandomNumberGenerator) -> void:
	for y in range(7, 14):
		for x in range(2, 14):
			var w := float(y - 7) * 1.3 + 1.0
			if absf(x - 7.5) <= w:
				var val := 0.55 + (1.0 - (float(x) + float(y)) / 24.0) * 0.25 + (rng.randf() - 0.5) * 0.25
				_px_buf(buf, x, y, _ramp(p, val))

static func _bottle(buf: Array, p: Array, empty: bool) -> void:
	for y in range(6, 14):
		for x in range(5, 11):
			if y == 6 and (x <= 5 or x >= 10):
				continue
			if y >= 13 and (x == 5 or x == 10):
				continue
			var liquid := y >= 8
			var c: Color = p[4] if x < 8 else p[2]
			if liquid and not empty:
				c = _ramp(p, 0.62 - float(y - 8) * 0.05)
			elif liquid:
				c = p[3] if x < 8 else p[1]
			_px_buf(buf, x, y, c)
	for y in range(3, 6):
		_px_buf(buf, 7, y, p[4])
		_px_buf(buf, 8, y, p[1])
	_px_buf(buf, 7, 2, Color(0.55, 0.38, 0.22))
	_px_buf(buf, 8, 2, Color(0.45, 0.30, 0.17))

static func _tool_diag(buf: Array, p: Array, kind: String) -> void:
	var handle := Color(0.55, 0.38, 0.22)
	var handle_hi := Color(0.72, 0.53, 0.32)
	_diag(buf, 3, 13, 10, 9, handle, 1)
	_diag(buf, 3, 12, 10, 8, handle_hi, 0)
	match kind:
		"pick":
			_diag(buf, 6, 4, 12, 4, p[3], 1)
			_diag(buf, 11, 2, 13, 6, p[3], 1)
			_diag(buf, 7, 5, 11, 5, p[2], 0)
		"axe":
			for y in range(3, 8):
				for x in range(9, 14):
					if not (x == 13 and y == 7) and not (x == 9 and y == 3):
						_px_buf(buf, x, y, p[3] if (x + y) % 4 != 0 else p[2])
		"shovel":
			for y in range(2, 7):
				for x in range(9, 14):
					if absf(x - 11.0) + absf(y - 4.0) < 3.4:
						_px_buf(buf, x, y, p[3] if y < 4 else p[2])
		"hoe":
			_diag(buf, 8, 3, 13, 4, p[3], 1)
			_px_buf(buf, 13, 5, p[2])
		"sword":
			_diag(buf, 5, 11, 13, 3, p[3], 1)
			_diag(buf, 5, 10, 13, 2, p[4], 0)
			_diag(buf, 4, 9, 6, 11, p[1], 1)
			_px_buf(buf, 13, 2, p[4])
		"spear":
			_diag(buf, 2, 14, 12, 4, handle, 0)
			_diag(buf, 2, 13, 11, 4, handle_hi, 0)
			_diag(buf, 11, 4, 14, 2, p[4], 1)
			_px_buf(buf, 13, 1, p[3])

static func _armor(buf: Array, p: Array, kind: String) -> void:
	match kind:
		"hood":
			for y in range(3, 13):
				for x in range(4, 12):
					if y < 5 and (x == 4 or x == 11):
						continue
					if y >= 11 and (x < 6 or x > 9):
						continue
					_px_buf(buf, x, y, p[4] if (x - y) < 0 and y < 8 else (p[2] if y < 10 else p[1]))
			for y in range(6, 10):
				for x in range(6, 10):
					_px_buf(buf, x, y, Color(0.12, 0.10, 0.10))
		"coat":
			for y in range(3, 13):
				for x in range(3, 13):
					if y < 6 and (x == 3 or x == 4 or x == 11 or x == 12):
						continue
					_px_buf(buf, x, y, p[4] if (x - y) < 1 and y < 7 else (p[2] if y < 11 else p[1]))
			for y in range(4, 12):
				_px_buf(buf, 7, y, p[0])
		"leggings":
			for y in range(3, 5):
				for x in range(4, 12):
					_px_buf(buf, x, y, p[3])
			for y in range(5, 14):
				for x in range(4, 12):
					if x == 7 or x == 8:
						continue
					_px_buf(buf, x, y, p[2] if x < 8 else p[1])
		"boots":
			for y in range(6, 13):
				for x in range(4, 12):
					if y >= 9 and x >= 9:
						continue
					_px_buf(buf, x, y, p[3] if x < 7 else p[2])
			for x in range(4, 13):
				_px_buf(buf, x, 13, p[1])
