extends SceneTree
# Renders the main scene from a chosen camera pose (wide look check: grass, trees, sun, clouds, water shore).
# Run: Godot --path LanternfallGodot --resolution 1280x720 --script res://tests/water_shot.gd -- --out=/tmp/lf_water.png --x=-13.5 --z=-178.5 --yaw=1.57 --pitch=-0.06 --day=450
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var path := "/tmp/lf_godot_water.png"
	var px := -13.5
	var pz := -178.5
	var yaw := 1.57
	var pitch := -0.06
	var day := 450.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): path = a.substr(6)
		elif a.begins_with("--x="): px = float(a.substr(4))
		elif a.begins_with("--z="): pz = float(a.substr(4))
		elif a.begins_with("--yaw="): yaw = float(a.substr(6))
		elif a.begins_with("--pitch="): pitch = float(a.substr(8))
		elif a.begins_with("--day="): day = float(a.substr(6))
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.is_mobile = false
	main.autosave_enabled = false
	var gy: int = main.world.top_solid_y(int(floor(px)), int(floor(pz)))
	if gy < 0:
		gy = main.world.height_at(int(floor(px)), int(floor(pz)))
	# let the chunks around the new pose build
	main.player.global_position = Vector3(px, float(gy) + 1.05, pz)
	main.player.yaw = yaw
	main.player.pitch = pitch
	main.day_seconds = day
	for i in 30:
		await process_frame
	# hold the pose for the capture frame (stray mouse motion at window start must not turn the camera)
	main.player.global_position = Vector3(px, float(gy) + 1.05, pz)
	main.player.yaw = yaw
	main.player.pitch = pitch
	main.day_seconds = day
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	var f := FileAccess.open("/tmp/ws_done.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("ok yaw=%f pitch=%f pos=%s size=%s\n" % [main.player.yaw, main.player.pitch, str(main.player.global_position), str(img.get_size())])
		f.close()
	quit(0)
