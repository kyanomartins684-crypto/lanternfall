extends SceneTree
# Renders the main scene for a moment and saves a PNG (UI look check).
# Run (with a display): Godot --path LanternfallGodot --resolution 1280x720 --script res://tests/ui_shot.gd
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.is_mobile = true
	var path := "/tmp/lf_godot_ui.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			path = a.substr(6)
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("UI SHOT saved ", path, " size=", img.get_size(), " spawn=", main.player.global_position, " biome=", main.world.biome_at(int(floor(main.player.global_position.x)), int(floor(main.player.global_position.z))), " meshes=", main.world.meshes.size())
	quit(0)
