extends SceneTree
# Headless UI smoke test for the new panels.
# Run: Godot --headless --path LanternfallGodot --script res://tests/ui_smoke.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main = scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.state.add_item("umbrellawood_log", 2)
	main.state.add_item("umbrellawood_planks", 8)
	main.state.add_item("stick", 4)
	for p in ["inventory", "craft", "pause", "settings"]:
		main.request_panel(p)
		await process_frame
		await process_frame
		print("SMOKE panel ", p, " body children=", main.ui.panel_body.get_child_count())
	main.request_panel("inventory")
	await process_frame
	main.ui.on_slot_pressed(27)
	await process_frame
	main.ui.on_slot_pressed(0)
	await process_frame
	main.request_panel("craft")
	await process_frame
	main.ui.open_panel("craft")
	main.craft_recipe(GData.recipe_using("workbench", "umbrellawood_planks"))
	await process_frame
	main.request_panel("none")
	await process_frame
	main.save_game(false)
	await process_frame
	print("SMOKE workbench=", main.state.count("workbench"), " chunks=", main.world.chunks.size(), " OK")
	quit(0)
