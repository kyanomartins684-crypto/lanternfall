extends SceneTree
## Core data / texture / world checks. Run:
## Godot --headless --path LanternfallGodot --script res://tests/core_test.gd

var fails := 0

func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		fails += 1
		print("FAIL ", msg)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	GData.ensure_loaded()
	check(GData.blocks.size() == 198, "198 blocks loaded")
	check(GData.items.size() == 167, "167 items loaded")
	check(GData.recipes.size() == 260, "260 recipes loaded")
	check(GData.mobs.size() == 21, "21 mobs loaded")
	check(GData.biomes.size() == 8, "8 biomes loaded")
	check(GData.realms.size() == 2, "2 realms loaded")
	# shared copy equals the shared folder
	for f in ["blocks.json", "items.json", "recipes.json", "mobs.json", "biomes.json"]:
		var a := FileAccess.get_file_as_string("res://data/" + f)
		var b := FileAccess.get_file_as_string("../LanternfallShared/data/" + f)
		check(a.length() > 100 and a == b, "res://data/" + f + " equals LanternfallShared/data")
	# texture atlas
	GTextures.ensure_built()
	var total: int = GData.blocks.size() * 3 + GData.items.size()
	check(GTextures.atlas_w == 512 and GTextures.atlas_h >= 384, "atlas size %dx%d" % [GTextures.atlas_w, GTextures.atlas_h])
	var missing := 0
	for b in GData.blocks:
		if not GTextures.tiles.has(b["key"]):
			missing += 1
	for it in GData.items:
		if not GTextures.tiles.has(it["key"]):
			missing += 1
	check(missing == 0, "every block and item has atlas tiles")
	# check every tile has data (no fully blank block tile)
	var blank := 0
	for b in GData.blocks:
		var ti: int = GTextures.tile_of(b["key"], 1)
		var ox: int = (ti % GTextures.COLS) * GTextures.T
		var oy: int = int(ti / GTextures.COLS) * GTextures.T
		var has_px := false
		for y in 16:
			for x in 16:
				if GTextures.image.get_pixel(ox + x, oy + y).a > 0.05:
					has_px = true
					break
			if has_px:
				break
		if not has_px:
			blank += 1
	check(blank == 0, "no blank block textures (blank=%d)" % blank)
	# every item icon comes from the shared atlas with a 1 px dark outline
	var icons_bad := 0
	var icons_no_outline := 0
	for it in GData.items:
		var ti: int = int(GTextures.tiles.get(it["key"], -1))
		if ti < GData.blocks.size() * 3 or ti >= GData.blocks.size() * 3 + GData.items.size():
			icons_bad += 1
			continue
		var ox := (ti % GTextures.COLS) * GTextures.T
		var oy := int(ti / GTextures.COLS) * GTextures.T
		var filled := 0
		var outline := 0
		for y in 16:
			for x in 16:
				var c := GTextures.image.get_pixel(ox + x, oy + y)
				if c.a > 0.5:
					filled += 1
					if c.r < 0.13 and c.g < 0.10 and c.b < 0.09:
						outline += 1
		if filled < 8:
			icons_bad += 1
		if outline < 4:
			icons_no_outline += 1
	check(icons_bad == 0, "every item icon tile is painted in the shared atlas (bad=%d)" % icons_bad)
	check(icons_no_outline == 0, "every item icon has a dark outline (missing=%d)" % icons_no_outline)
	var shared_png := FileAccess.get_file_as_bytes("res://assets/blocks_atlas.png")
	var src_png := FileAccess.get_file_as_bytes("../LanternfallShared/textures/blocks_atlas.png")
	check(shared_png.size() > 1000 and shared_png == src_png, "res://assets/blocks_atlas.png equals LanternfallShared/textures/blocks_atlas.png")
	check(total == 761, "761 tiles used")
	# world determinism and content
	var w1 := VWorld.new()
	root.add_child(w1)
	w1._init_materials()
	w1.reset(4242)
	var t0 := Time.get_ticks_msec()
	w1.ensure_chunk(Vector2i(0, 0))
	var dt := Time.get_ticks_msec() - t0
	print("INFO one chunk generated in ", dt, " ms")
	var sig1 := ""
	for i in 16:
		var wx := -300 + i * 41
		var wz := -250 + i * 37
		sig1 += "%s:%d;" % [w1.biome_at(wx, wz), w1.height_at(wx, wz)]
	print("SEEDVEC ", sig1)
	var w2 := VWorld.new()
	root.add_child(w2)
	w2._init_materials()
	w2.reset(4242)
	var sig2 := ""
	for i in 16:
		var wx := -300 + i * 41
		var wz := -250 + i * 37
		sig2 += "%s:%d;" % [w2.biome_at(wx, wz), w2.height_at(wx, wz)]
	check(sig1 == sig2, "same seed gives same biome/height vector")
	var biomes_seen := {}
	for wx in range(-1200, 1201, 40):
		for wz in range(-1200, 1201, 40):
			biomes_seen[w1.biome_at(wx, wz)] = true
	check(biomes_seen.size() == 8, "all 8 biomes appear in a 2400 block square (%d)" % biomes_seen.size())
	# block edit
	w1.ensure_chunk(Vector2i(0, 0))
	w1.set_block(3, 80, 3, "torch")
	check(w1.get_block_key(3, 80, 3) == "torch", "set_block and get_block_key work")
	# step 7: caves and ores exist underground
	var cave_air := 0
	var ore_blocks := 0
	var c2: PackedByteArray = w1.chunks[Vector2i(0, 0)]
	var h2: PackedInt32Array = w1._hmap[Vector2i(0, 0)]
	for lz in 16:
		for lx in 16:
			var hh: int = h2[lz * 16 + lx]
			for y in range(3, mini(hh - 6, 100)):
				var bid: int = c2[(y * 16 + lz) * 16 + lx]
				if bid == 0:
					cave_air += 1
				elif w1.id_key(bid).ends_with("_ore"):
					ore_blocks += 1
	check(cave_air > 0, "caves are carved under the surface (air=%d)" % cave_air)
	check(ore_blocks > 0, "ore blocks generate underground (ores=%d)" % ore_blocks)
	check(w1.changes_list().size() == 1, "changed block recorded for saving")
	var hit: Dictionary = w1.raycast(Vector3(3.5, 84.0, 3.5), Vector3(0, -1, 0), 8.0)
	check(not hit.is_empty() and int(hit["hit"].y) == 80, "raycast finds placed torch block")
	t0 = Time.get_ticks_msec()
	w1.build_mesh(Vector2i(0, 0))
	print("INFO one chunk meshed in ", Time.get_ticks_msec() - t0, " ms; surfaces=", w1.meshes[Vector2i(0, 0)].mesh.get_surface_count())
	check(w1.meshes.has(Vector2i(0, 0)), "chunk mesh built")
	# light check
	var lt := w1.light_at(4, 81, 4)
	check(lt >= 12, "torch lights its neighbour (light=%d)" % lt)
	# step 4: only visible faces are drawn (two touching blocks -> 10 quads, not 12)
	var w3 := VWorld.new()
	root.add_child(w3)
	w3._init_materials()
	w3.reset(4242)
	var cc := Vector2i(0, 0)
	w3.ensure_chunk(cc)
	var arr3: PackedByteArray = w3.chunks[cc]
	arr3.fill(0)
	w3.chunks[cc] = arr3
	w3.tops[cc] = 4
	w3.set_block(2, 2, 2, "slate")
	w3.set_block(3, 2, 2, "slate")
	w3.build_mesh(cc)
	var quads := 0
	var mi3: MeshInstance3D = w3.meshes[cc]
	for s in mi3.mesh.get_surface_count():
		var va: PackedVector3Array = mi3.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		quads += va.size() / 4
	check(quads == 10, "two touching blocks draw 10 faces, not 12 (quads=%d)" % quads)
	print("CORE TEST ", "OK" if fails == 0 else "FAILED (%d)" % fails)
	quit(0 if fails == 0 else 1)
