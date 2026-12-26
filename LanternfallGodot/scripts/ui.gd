class_name GUI
extends CanvasLayer
## HUD, touch controls, inventory, recipe book, pause/settings and defeat screens.

var main
var state: GState
var hud: Control
var panel_layer: Control
var death_layer: Control
var crosshair: Label
var info_label: Label
var target_label: Label
var hotbar_box: HBoxContainer
var slot_nodes: Array = []
var bar_health: ProgressBar
var bar_hunger: ProgressBar
var bar_stamina: ProgressBar
var bar_air: ProgressBar
var joy_pad: Control
var joy_knob: Panel
var joy := Vector2.ZERO
var touch_sneak := false
var touch_break := false
var touch_use := false
var touch_sprint := false
var current_panel := ""
var inv_selected := -1
var craft_scroll: ScrollContainer
var craft_list: VBoxContainer
var panel_title: Label
var panel_body: VBoxContainer
var text_scale := 1.0
var dbg := false

func setup(m) -> void:
	main = m
	state = m.state
	layer = 10
	_build_hud()
	_build_panel_layer()
	_build_death_layer()

# --- helpers -------------------------------------------------------------

func icon_rect(key: String) -> Rect2:
	var ti := GTextures.tile_of(key, 1)
	var col := ti % GTextures.COLS
	var row := int(ti / GTextures.COLS)
	return Rect2(float(col * GTextures.T), float(row * GTextures.T), float(GTextures.T), float(GTextures.T))

func _atlas(key: String) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = GTextures.tex
	at.region = icon_rect(key)
	return at

func _icon(key: String, sz := 40.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = _atlas(key)
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func _style(bg: Color, border: Color, bw := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _btn(text: String, cb: Callable, sz := Vector2(96, 52), fsize := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", int(fsize * text_scale))
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b

# --- HUD -----------------------------------------------------------------

func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	crosshair = Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_size_override("font_size", 28)
	crosshair.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	crosshair.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	crosshair.add_theme_constant_override("outline_size", 4)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.position = Vector2(-8, -20)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(crosshair)
	info_label = Label.new()
	info_label.position = Vector2(12, 10)
	info_label.add_theme_font_size_override("font_size", 15)
	info_label.add_theme_color_override("font_color", Color(1, 1, 1))
	info_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	info_label.add_theme_constant_override("outline_size", 4)
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(info_label)
	target_label = Label.new()
	target_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	target_label.position = Vector2(-200, -190)
	target_label.size = Vector2(400, 26)
	target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_label.add_theme_font_size_override("font_size", 15)
	target_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	target_label.add_theme_constant_override("outline_size", 4)
	hud.add_child(target_label)
	# bars bottom-left
	var bars := VBoxContainer.new()
	bars.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bars.position = Vector2(14, -170)
	bars.custom_minimum_size = Vector2(180, 100)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bars)
	bar_health = _bar(Color(0.85, 0.2, 0.25), "Health")
	bars.add_child(bar_health)
	bar_hunger = _bar(Color(0.85, 0.55, 0.2), "Hunger")
	bars.add_child(bar_hunger)
	bar_stamina = _bar(Color(0.3, 0.8, 0.45), "Stamina")
	bars.add_child(bar_stamina)
	bar_air = _bar(Color(0.3, 0.65, 0.95), "Air")
	bars.add_child(bar_air)
	# hotbar bottom-center
	hotbar_box = HBoxContainer.new()
	hotbar_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hotbar_box.position = Vector2(-248, -78)
	hotbar_box.add_theme_constant_override("separation", 4)
	hud.add_child(hotbar_box)
	for i in 9:
		var slot := _make_hotbar_slot(i)
		hotbar_box.add_child(slot)
		slot_nodes.append(slot)
	# touch controls
	_build_touch_controls()

func _bar(col: Color, tip: String) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = 20.0
	pb.value = 20.0
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(180, 16)
	pb.tooltip_text = tip
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = col
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	pb.add_theme_stylebox_override("fill", fill)
	pb.add_theme_stylebox_override("background", bg)
	return pb

func _make_hotbar_slot(i: int) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(52, 52)
	pc.set_meta("slot", 27 + i)
	pc.add_theme_stylebox_override("panel", _style(Color(0.08, 0.1, 0.14, 0.72), Color(0.75, 0.8, 0.85, 0.6)))
	var v := Control.new()
	v.custom_minimum_size = Vector2(40, 44)
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.add_child(v)
	var ic := TextureRect.new()
	ic.name = "icon"
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var cnt := Label.new()
	cnt.name = "count"
	cnt.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	cnt.position = Vector2(22, 22)
	cnt.size = Vector2(26, 22)
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cnt.add_theme_font_size_override("font_size", 13)
	cnt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	cnt.add_theme_constant_override("outline_size", 3)
	cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(cnt)
	var idx: int = i
	pc.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			main.select_hotbar(idx)
		elif ev is InputEventScreenTouch and ev.pressed:
			main.select_hotbar(idx))
	return pc

func refresh_hotbar() -> void:
	for i in slot_nodes.size():
		var pc: PanelContainer = slot_nodes[i]
		var s = state.slots[27 + i]
		var v: Control = pc.get_child(0)
		var ic: TextureRect = v.get_node("icon")
		var cnt: Label = v.get_node("count")
		if s == null:
			ic.visible = false
			cnt.text = ""
		else:
			ic.visible = true
			ic.texture = _atlas(str(s["key"]))
			cnt.text = str(int(s["count"])) if int(s["count"]) > 1 else ""
		var sel: bool = i == state.hotbar_index
		pc.add_theme_stylebox_override("panel", _style(Color(0.10, 0.14, 0.2, 0.80), Color(1.0, 0.85, 0.35) if sel else Color(0.75, 0.8, 0.85, 0.5), 3 if sel else 2))

func set_target_text(t: String) -> void:
	target_label.text = t

func set_info_text(t: String) -> void:
	info_label.text = t

func refresh_bars() -> void:
	bar_health.max_value = GState.MAX_HEALTH
	bar_health.value = state.health
	bar_hunger.max_value = GState.MAX_HUNGER
	bar_hunger.value = state.hunger
	bar_stamina.max_value = GState.MAX_STAMINA
	bar_stamina.value = state.stamina
	bar_air.max_value = GState.DROWN_SECONDS
	bar_air.value = state.air
	if state.air >= GState.DROWN_SECONDS - 0.01 and not state.is_creative():
		bar_air.modulate = Color(1, 1, 1, 0.35)
	else:
		bar_air.modulate = Color(1, 1, 1, 1)

# --- touch controls ------------------------------------------------------

func _build_touch_controls() -> void:
	var touch := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	# joystick pad bottom-left (always shown; works with touch and mouse drag)
	joy_pad = Control.new()
	joy_pad.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	joy_pad.position = Vector2(20, -220)
	joy_pad.custom_minimum_size = Vector2(150, 150)
	joy_pad.size = Vector2(150, 150)
	joy_pad.mouse_filter = Control.MOUSE_FILTER_STOP
	joy_pad.gui_input.connect(_on_joy_input)
	var bgp := Panel.new()
	bgp.add_theme_stylebox_override("panel", _style(Color(0.1, 0.12, 0.16, 0.35), Color(1, 1, 1, 0.35), 2))
	bgp.set_anchors_preset(Control.PRESET_FULL_RECT)
	bgp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_pad.add_child(bgp)
	joy_knob = Panel.new()
	joy_knob.add_theme_stylebox_override("panel", _style(Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.9), 2))
	joy_knob.position = Vector2(45, 45)
	joy_knob.size = Vector2(60, 60)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_pad.add_child(joy_knob)
	hud.add_child(joy_pad)
	joy_pad.set_anchor(SIDE_BOTTOM, 1.0)
	joy_pad.position = Vector2(20, -220)
	# right side buttons
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	col.position = Vector2(-330, -230)
	col.size = Vector2(330, 220)
	hud.add_child(col)
	var r1 := HBoxContainer.new()
	r1.alignment = BoxContainer.ALIGNMENT_END
	r1.add_theme_constant_override("separation", 8)
	col.add_child(r1)
	var b_sneak := _btn("SNEAK", _toggle_sneak, Vector2(104, 62), 15)
	r1.add_child(b_sneak)
	var b_use := _btn("USE", _press_use, Vector2(96, 62), 15)
	b_use.button_down.connect(func(): touch_use = true)
	b_use.button_up.connect(func(): touch_use = false)
	r1.add_child(b_use)
	var b_jump := _btn("JUMP", _press_jump, Vector2(104, 62), 16)
	b_jump.button_down.connect(func(): main.player.jump_held = true; main.player.request_jump())
	b_jump.button_up.connect(func(): main.player.jump_held = false)
	r1.add_child(b_jump)
	var r2 := HBoxContainer.new()
	r2.alignment = BoxContainer.ALIGNMENT_END
	r2.add_theme_constant_override("separation", 8)
	col.add_child(r2)
	var b_sprint := _btn("SPRINT", _toggle_sprint, Vector2(104, 62), 15)
	r2.add_child(b_sprint)
	var b_place := _btn("PLACE", _press_place, Vector2(96, 62), 15)
	r2.add_child(b_place)
	var b_break := _btn("BREAK", func(): pass, Vector2(104, 62), 16)
	b_break.button_down.connect(func(): touch_break = true)
	b_break.button_up.connect(func(): touch_break = false)
	r2.add_child(b_break)
	# top-right menu buttons
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top.position = Vector2(-360, 8)
	top.size = Vector2(352, 46)
	hud.add_child(top)
	top.add_child(_btn("BAG", func(): open_panel("inventory"), Vector2(78, 44), 14))
	top.add_child(_btn("CRAFT", func(): open_panel("craft"), Vector2(84, 44), 14))
	top.add_child(_btn("MENU", func(): open_panel("pause"), Vector2(84, 44), 14))
	top.add_child(_btn("DEBUG", func(): toggle_debug(), Vector2(88, 44), 14))
	if not touch:
		# keyboard and mouse is the main input: keep the touch buttons visible but smaller hint
		pass

func _toggle_sneak() -> void:
	touch_sneak = not touch_sneak

func _toggle_sprint() -> void:
	touch_sprint = not touch_sprint

func _press_jump() -> void:
	main.player.jump_held = true
	main.player.request_jump()

func _press_use() -> void:
	main.action_use()

func _press_place() -> void:
	main.action_place()

var _joy_touch := -1
var _joy_mouse := false

func _on_joy_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_joy_touch = ev.index
			_joy_update(ev.position)
		elif ev.index == _joy_touch:
			_joy_touch = -1
			_set_joy(Vector2.ZERO)
	elif ev is InputEventScreenDrag and ev.index == _joy_touch:
		_joy_update(ev.position)
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_joy_mouse = ev.pressed
		if not ev.pressed:
			_set_joy(Vector2.ZERO)
		else:
			_joy_update(ev.position)
	elif ev is InputEventMouseMotion and _joy_mouse:
		_joy_update(ev.position)

func _joy_update(local_pos: Vector2) -> void:
	var c := joy_pad.size * 0.5
	var v := (local_pos - c) / (c.x - 12.0)
	v = v.limit_length(1.0)
	# small dead zone
	if v.length() < 0.15:
		v = Vector2.ZERO
	_set_joy(v)

func _set_joy(v: Vector2) -> void:
	joy = v
	if joy_knob != null:
		joy_knob.position = joy_pad.size * 0.5 - joy_knob.size * 0.5 + v * (joy_pad.size.x * 0.5 - 34.0)

# --- panels --------------------------------------------------------------

func _build_panel_layer() -> void:
	panel_layer = Control.new()
	panel_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	panel_layer.visible = false
	add_child(panel_layer)
	panel_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	panel_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_layer.add_child(center)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _style(Color(0.10, 0.12, 0.17, 0.97), Color(0.75, 0.8, 0.9, 0.8), 2))
	frame.custom_minimum_size = Vector2(760, 560)
	center.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	frame.add_child(v)
	panel_title = Label.new()
	panel_title.add_theme_font_size_override("font_size", 24)
	panel_title.text = "Inventory"
	v.add_child(panel_title)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(740, 490)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	craft_scroll = sc
	panel_body = VBoxContainer.new()
	panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel_body.add_theme_constant_override("separation", 6)
	sc.add_child(panel_body)

func _build_death_layer() -> void:
	death_layer = Control.new()
	death_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_layer.visible = false
	death_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(death_layer)
	var dim := ColorRect.new()
	dim.color = Color(0.25, 0.02, 0.03, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_layer.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	center.add_child(v)
	var l := Label.new()
	l.text = "You fainted!"
	l.add_theme_font_size_override("font_size", 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var l2 := Label.new()
	l2.text = "Your items stay at the marked spot for 10 minutes."
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l2.add_theme_font_size_override("font_size", 18)
	v.add_child(l2)
	v.add_child(_btn("Respawn", func(): main.respawn_player(), Vector2(240, 60), 22))

func is_open() -> bool:
	return current_panel != ""

func open_panel(name: String) -> void:
	if name == "none" or name == "":
		close_panel()
		return
	current_panel = name
	inv_selected = -1
	panel_layer.visible = true
	_rebuild_panel()
	main.on_panel_changed()

func close_panel() -> void:
	current_panel = ""
	panel_layer.visible = false
	main.on_panel_changed()

func refresh_panel() -> void:
	if current_panel != "":
		_rebuild_panel()

func _clear_body() -> void:
	for c in panel_body.get_children():
		panel_body.remove_child(c)
		c.queue_free()

func _rebuild_panel() -> void:
	_clear_body()
	match current_panel:
		"inventory":
			_build_inventory()
		"craft":
			_build_craft()
		"pause":
			_build_pause()
		"settings":
			_build_settings()

func _item_button(slot_idx: int, s, selected: bool, sz := 56.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(sz, sz)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style(Color(0.16, 0.19, 0.25), Color(1.0, 0.85, 0.35) if selected else Color(0.5, 0.55, 0.62), 3 if selected else 1))
	b.add_theme_stylebox_override("hover", _style(Color(0.20, 0.24, 0.31), Color(0.9, 0.9, 0.9), 2))
	b.add_theme_stylebox_override("pressed", _style(Color(0.24, 0.28, 0.36), Color(1.0, 0.85, 0.35), 2))
	if s != null:
		var ic := _icon(str(s["key"]), sz - 10.0)
		ic.position = Vector2(5, 2)
		ic.size = Vector2(sz - 10.0, sz - 16.0)
		b.add_child(ic)
		var cnt := Label.new()
		cnt.text = str(int(s["count"])) if int(s["count"]) > 1 else ""
		cnt.position = Vector2(sz - 26.0, sz - 24.0)
		cnt.size = Vector2(24, 20)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cnt.add_theme_font_size_override("font_size", 13)
		cnt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		cnt.add_theme_constant_override("outline_size", 3)
		b.add_child(cnt)
	else:
		var l := Label.new()
		l.text = "-"
		l.modulate = Color(1, 1, 1, 0.18)
		l.set_anchors_preset(Control.PRESET_CENTER)
		b.add_child(l)
	var idx := slot_idx
	b.pressed.connect(func(): on_slot_pressed(idx))
	return b

func _build_inventory() -> void:
	panel_title.text = "Inventory  (slots %d/36)" % _used_slots()
	var grid := GridContainer.new()
	grid.columns = 9
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	panel_body.add_child(grid)
	for i in 27:
		grid.add_child(_item_button(i, state.slots[i], inv_selected == i))
	var hb_space := Control.new()
	hb_space.custom_minimum_size = Vector2(10, 8)
	panel_body.add_child(hb_space)
	var hgrid := GridContainer.new()
	hgrid.columns = 9
	hgrid.add_theme_constant_override("h_separation", 4)
	hgrid.add_theme_constant_override("v_separation", 4)
	panel_body.add_child(hgrid)
	for i in 9:
		hgrid.add_child(_item_button(27 + i, state.slots[27 + i], inv_selected == 27 + i))
	# armor + off hand
	var eq := HBoxContainer.new()
	eq.add_theme_constant_override("separation", 10)
	panel_body.add_child(eq)
	var eq_lbl := Label.new()
	eq_lbl.text = "Armor and off hand:"
	eq_lbl.add_theme_font_size_override("font_size", 15)
	eq.add_child(eq_lbl)
	for piece in GState.ARMOR_SLOTS:
		var k: String = state.armor[piece]
		var b := Button.new()
		b.custom_minimum_size = Vector2(56, 56)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = piece.capitalize()
		b.add_theme_stylebox_override("normal", _style(Color(0.13, 0.16, 0.2), Color(0.45, 0.5, 0.56), 1))
		if k != "":
			var ic := _icon(k, 44.0)
			ic.position = Vector2(6, 4)
			ic.size = Vector2(44, 44)
			b.add_child(ic)
		else:
			var l := Label.new()
			l.text = piece.substr(0, 4).to_upper()
			l.modulate = Color(1, 1, 1, 0.35)
			l.position = Vector2(8, 18)
			l.add_theme_font_size_override("font_size", 12)
			b.add_child(l)
		eq.add_child(b)
	var ob := Button.new()
	ob.custom_minimum_size = Vector2(56, 56)
	ob.focus_mode = Control.FOCUS_NONE
	ob.add_theme_stylebox_override("normal", _style(Color(0.13, 0.16, 0.2), Color(0.45, 0.5, 0.56), 1))
	if state.offhand != "":
		var oic := _icon(state.offhand, 44.0)
		oic.position = Vector2(6, 4)
		oic.size = Vector2(44, 44)
		ob.add_child(oic)
	else:
		var ol := Label.new()
		ol.text = "OFF"
		ol.modulate = Color(1, 1, 1, 0.35)
		ol.position = Vector2(14, 18)
		ol.add_theme_font_size_override("font_size", 12)
		ob.add_child(ol)
	eq.add_child(ob)
	# selection info and actions
	var sel_lbl := Label.new()
	sel_lbl.add_theme_font_size_override("font_size", 15)
	if inv_selected >= 0 and state.slots[inv_selected] != null:
		var sk := str(state.slots[inv_selected]["key"])
		var info: Dictionary = GData.entry.get(sk, {})
		sel_lbl.text = "%s: %s  (%s)" % [GData.name_of(sk), str(info.get("use", "")), GData.recipe_list().size() > 0 and str(info.get("obtain", "")) or ""]
	else:
		sel_lbl.text = "Tap an item, then tap another slot to swap. Or use an action below."
	panel_body.add_child(sel_lbl)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 6)
	panel_body.add_child(acts)
	acts.add_child(_btn("Eat / Use", func(): _inv_action("use"), Vector2(112, 46), 14))
	acts.add_child(_btn("Equip armor", func(): _inv_action("equip"), Vector2(120, 46), 14))
	acts.add_child(_btn("Off hand", func(): _inv_action("offhand"), Vector2(104, 46), 14))
	acts.add_child(_btn("Split half", func(): _inv_action("split"), Vector2(104, 46), 14))
	acts.add_child(_btn("Drop", func(): _inv_action("drop"), Vector2(84, 46), 14))
	acts.add_child(_btn("Close", func(): close_panel(), Vector2(88, 46), 14))

func _used_slots() -> int:
	var n := 0
	for s in state.slots:
		if s != null:
			n += 1
	return n

func on_slot_pressed(idx: int) -> void:
	if inv_selected < 0:
		if state.slots[idx] != null:
			inv_selected = idx
	elif inv_selected == idx:
		inv_selected = -1
	else:
		state.swap_slots(inv_selected, idx)
		inv_selected = -1
	main.on_inventory_changed()
	refresh_panel()

func _inv_action(what: String) -> void:
	if inv_selected < 0 or state.slots[inv_selected] == null:
		return
	var s = state.slots[inv_selected]
	var key := str(s["key"])
	match what:
		"use":
			if GState.FOOD.has(key):
				if state.eat(key):
					main.player.eating_time = 0.8
			elif key.ends_with("_potion") or key in ["poison_flask", "stamina_tonic"]:
				if key == "poison_flask":
					main.show_toast("Poison Flask is thrown, not drunk.")
				elif state.use_potion(key):
					pass
			elif key == "milk_flask":
				if state.hunger < GState.MAX_HUNGER:
					state.remove_item(key, 1)
					state.hunger = minf(GState.MAX_HUNGER, state.hunger + 6.0)
			elif key == "water_pail":
				state.remove_item(key, 1)
				state.add_item("empty_pail", 1)
				state.air = GState.DROWN_SECONDS
			else:
				main.show_toast("Use " + GData.name_of(key) + " from the hotbar.")
		"equip":
			if not state.equip_armor(inv_selected):
				main.show_toast("Only armor goes in armor slots.")
		"offhand":
			state.set_offhand(inv_selected)
		"split":
			var out: Dictionary = state.drop_slot(inv_selected, false)
			if not out.is_empty():
				state.add_item(str(out["key"]), int(out["count"]))
		"drop":
			var out2: Dictionary = state.drop_slot(inv_selected, true)
			if not out2.is_empty():
				main.drop_item_near(str(out2["key"]), int(out2["count"]))
				inv_selected = -1
	inv_selected = -1 if state.slots[inv_selected] == null else inv_selected
	if inv_selected >= 36:
		inv_selected = -1
	main.on_inventory_changed()
	refresh_panel()

func _build_craft() -> void:
	var craftable := 0
	var recipes: Array = GData.recipe_list()
	for r in recipes:
		if state.can_craft(r):
			craftable += 1
	panel_title.text = "Recipe book  (%d of %d craftable now)" % [craftable, recipes.size()]
	# craftable first
	var sorted: Array = recipes.duplicate()
	sorted.sort_custom(func(a, b): return (1 if state.can_craft(a) else 0) > (1 if state.can_craft(b) else 0))
	for r in sorted:
		var ok: bool = state.can_craft(r)
		var txt := "%s x%d  <-  %s" % [GData.name_of(str(r["output"])), int(r["count"]), GData.recipe_text(r)]
		if not ok:
			txt += "   [need " + state.missing_text(r) + "]"
		var b := _btn(txt, func(): main.craft_recipe(r), Vector2(720, 40), 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not ok
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel_body.add_child(b)
	var close := _btn("Close", func(): close_panel(), Vector2(120, 46), 15)
	panel_body.add_child(close)

func _build_pause() -> void:
	panel_title.text = "Menu"
	var l := Label.new()
	l.text = "Seed %d   |   Mode: %s   |   Difficulty: %s" % [main.world.seed_value, state.mode, state.difficulty]
	l.add_theme_font_size_override("font_size", 17)
	panel_body.add_child(l)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	panel_body.add_child(row1)
	row1.add_child(_btn("Resume", func(): close_panel(), Vector2(130, 54), 17))
	row1.add_child(_btn("Settings", func(): open_panel("settings"), Vector2(130, 54), 17))
	row1.add_child(_btn("Save now", func(): main.save_game(true), Vector2(130, 54), 17))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	panel_body.add_child(row2)
	row2.add_child(_btn("Mode: " + state.mode.capitalize(), func():
		state.mode = "creative" if state.mode == "survival" else "survival"
		refresh_panel(), Vector2(200, 50), 15))
	row2.add_child(_btn("Difficulty: " + state.difficulty.capitalize(), func():
		var order := ["peaceful", "easy", "normal", "hard"]
		state.difficulty = order[(order.find(state.difficulty) + 1) % order.size()]
		refresh_panel(), Vector2(210, 50), 15))
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	panel_body.add_child(row3)
	row3.add_child(_btn("New world (random seed)", func(): main.new_world(-1), Vector2(280, 50), 15))
	row3.add_child(_btn("Respawn here", func(): main.respawn_player(), Vector2(180, 50), 15))
	var help := Label.new()
	help.add_theme_font_size_override("font_size", 14)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(700, 0)
	help.text = "Keys: WASD move, Space jump, Shift sneak, Ctrl sprint, E bag, C craft, Esc menu, 1-9 hotbar, Q drop, F5 camera, F3 debug, Tab sprint. Mouse: left mine/attack, right place/use. Touch: left stick, drag right to look, buttons BREAK (hold), PLACE, USE, JUMP, SNEAK, SPRINT."
	panel_body.add_child(help)

func _build_settings() -> void:
	panel_title.text = "Settings"
	var p = main.player
	var s1 := _slider("Look sensitivity", 0.5, 6.0, p.sensitivity * 1000.0, func(v): p.sensitivity = v / 1000.0)
	panel_body.add_child(s1)
	panel_body.add_child(_slider("Field of view", 60.0, 110.0, p.base_fov, func(v): p.base_fov = v))
	panel_body.add_child(_slider("Render distance (chunks)", 1.0, 5.0, float(main.world.render_radius), func(v): main.world.render_radius = int(v)))
	panel_body.add_child(_slider("Text size", 0.8, 1.4, text_scale, func(v):
		text_scale = v
		main.apply_text_scale()))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel_body.add_child(row)
	row.add_child(_btn("Invert Y: " + ("on" if p.invert_y else "off"), func():
		p.invert_y = not p.invert_y
		refresh_panel(), Vector2(180, 46), 15))
	row.add_child(_btn("Reduced shake: " + ("on" if p.reduced_shake else "off"), func():
		p.reduced_shake = not p.reduced_shake
		refresh_panel(), Vector2(220, 46), 15))
	row.add_child(_btn("Back", func(): open_panel("pause"), Vector2(110, 46), 15))

func _slider(label: String, lo: float, hi: float, val: float, cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(240, 0)
	l.add_theme_font_size_override("font_size", 16)
	row.add_child(l)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05 if hi < 20.0 else 1.0
	sl.value = val
	sl.custom_minimum_size = Vector2(320, 32)
	sl.value_changed.connect(cb)
	row.add_child(sl)
	return row

func toggle_debug() -> void:
	dbg = not dbg
	main.debug_on = dbg

func show_death() -> void:
	death_layer.visible = true
	panel_layer.visible = false
	current_panel = ""

func hide_death() -> void:
	death_layer.visible = false

func apply_text_scale() -> void:
	pass
