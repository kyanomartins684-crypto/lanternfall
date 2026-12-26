extends SceneTree
# Headless check: the spawn point must be dry land with trees near it.
# Run: Godot --headless --path LanternfallGodot --script res://tests/spawn_check.gd

func _initialize() -> void:
	GData.ensure_loaded()
	GTextures.ensure_built()
	var w := VWorld.new()
	w.seed_value = 1337
	for s in [1337, 4242, 7, 99, 123456]:
		var t0 := Time.get_ticks_msec()
		w.seed_value = s
		w._bcache.clear()
		var sp: Vector3 = w.find_spawn()
		var wx := int(floor(sp.x))
		var wz := int(floor(sp.z))
		var b := w.biome_at(wx, wz)
		var h := w.height_at(wx, wz)
		var tree: Vector3 = w.nearest_tree(wx, wz, 16)
		var dt := Time.get_ticks_msec() - t0
		var ok := b != "tidewake_sea" and h > VWorld.SEA + 2 and tree != Vector3.ZERO and absi(int(round(sp.y)) - (h + 1)) == 0
		print("%s seed=%d spawn=(%.1f, %.1f, %.1f) biome=%s height=%d sea=%d tree_dist=%.1f dist_from_origin=%.0f ms=%d" % ["PASS" if ok else "FAIL", s, sp.x, sp.y, sp.z, b, h, VWorld.SEA, Vector2(tree.x - sp.x, tree.z - sp.z).length(), sp.length(), dt])
		if not ok:
			quit(1)
			return
	print("SPAWN CHECK OK")
	quit(0)
