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
	# Run 13: boss health bar and realm name in the HUD (same rules as the Swift HUD).
	var ppos: Vector3 = main.player.global_position
	var hm: VoxelMob = main.spawn_boss("rootwarden", ppos + Vector3(3.0, 0.5, 0.0))
	await process_frame
	main._update_hud()
	if not (main.ui.boss_box.visible and main.ui.boss_label.text == "ROOTWARDEN"):
		print("SMOKE FAIL boss bar does not show the nearest boss name") ; quit(1) ; return
	var full_w: float = main.ui.boss_fill.size.x
	hm.health = hm.max_health * 0.25
	main._update_hud()
	if not (main.ui.boss_fill.size.x < full_w * 0.3):
		print("SMOKE FAIL boss bar fill does not follow live boss health") ; quit(1) ; return
	hm.dead = true
	main._update_hud()
	if main.ui.boss_box.visible:
		print("SMOKE FAIL boss bar stays visible with no boss near") ; quit(1) ; return
	main.mobs.erase(hm)
	hm.queue_free()
	main._change_realm("lumen_deeps")
	await process_frame
	main._update_hud()
	if not main.ui.info_label.text.begins_with("Realm: Lumen Deeps"):
		print("SMOKE FAIL realm name missing in Lumen Deeps: ", main.ui.info_label.text) ; quit(1) ; return
	main._change_realm("")
	main._update_hud()
	if main.ui.info_label.text.begins_with("Realm:"):
		print("SMOKE FAIL realm line stays in the overworld") ; quit(1) ; return
	print("SMOKE boss bar and realm HUD OK")
	print("SMOKE workbench=", main.state.count("workbench"), " chunks=", main.world.chunks.size(), " OK")
	quit(0)
