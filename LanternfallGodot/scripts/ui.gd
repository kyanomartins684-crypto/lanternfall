class_name GUI
extends CanvasLayer
## HUD, touch controls, inventory, recipe book, pause/settings and defeat screens.

## Top-left vital dial: a round health ring, an outer stamina arc and a lantern-shaped food meter.
class VitalDial extends Control:
	var hp := 1.0
	var st := 1.0
	var hg := 1.0

	func _draw() -> void:
		var c := Vector2(32, 34)
		draw_arc(c, 24.0, 0.0, TAU, 40, Color(0.10, 0.08, 0.06, 0.80), 9.0, true)
		draw_arc(c, 24.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(hp, 0.0, 1.0), 40, Color(0.88, 0.24, 0.24), 7.0, true)
		draw_arc(c, 31.0, 0.0, TAU, 40, Color(0.10, 0.10, 0.10, 0.45), 2.5, true)
		draw_arc(c, 31.0, PI * 0.6, PI * 0.6 + PI * 1.8 * clampf(st, 0.0, 1.0), 40, Color(0.58, 0.88, 0.20), 4.0, true)
		# small heart in the centre of the ring
		var red := Color(0.95, 0.32, 0.32)
		draw_circle(c + Vector2(-4, -2), 4.6, red)
		draw_circle(c + Vector2(4, -2), 4.6, red)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-8.2, 0.6), c + Vector2(8.2, 0.6), c + Vector2(0.0, 10.5)]), red)
		# lantern food meter: golden fill rises from the bottom
		var lp := Vector2(84, 14)
		var metal := Color(0.26, 0.19, 0.10)
		draw_arc(lp + Vector2(11, 1), 8.0, PI, TAU, 14, metal, 2.5, true)
		draw_rect(Rect2(lp + Vector2(-1, 1), Vector2(24, 5)), metal)
		draw_rect(Rect2(lp + Vector2(-4, 34), Vector2(30, 4)), metal)
		draw_rect(Rect2(lp + Vector2(0, 6), Vector2(22, 28)), Color(0.16, 0.12, 0.07, 0.85))
		var fh: float = 24.0 * clampf(hg, 0.0, 1.0)
		draw_rect(Rect2(lp + Vector2(2, 32 - fh), Vector2(18, fh)), Color(0.98, 0.74, 0.28))
		draw_rect(Rect2(lp + Vector2(2, 32 - fh), Vector2(5, fh)), Color(1.0, 0.88, 0.50))
		draw_rect(Rect2(lp + Vector2(1, 7), Vector2(20, 2)), Color(0.34, 0.25, 0.13))

var main
var state: GState
var hud: Control
var panel_layer: Control
var death_layer: Control
var crosshair: Label
var info_label: Label
var target_label: Label
var hotbar_box: Control
var inv_tab := "all"
var craft_grid: Array = ["", "", "", ""]
var craft_out_label: Label
var slot_nodes: Array = []
var heart_row: HBoxContainer
var hunger_row: HBoxContainer
var air_row: HBoxContainer
var heart_nodes: Array = []
var hunger_nodes: Array = []
var air_nodes: Array = []
var stamina_bar: ProgressBar
var vital_dial: VitalDial
var crosshair_box: Control
var boss_box: Control
var boss_label: Label
var boss_back: ColorRect
var boss_fill: ColorRect
var top_right: HBoxContainer
var joy_pad: Control
var joy_knob: Control
var joy := Vector2.ZERO
var touch_sneak := false
var touch_break := false
var touch_use := false
var touch_sprint := false
var current_panel := ""
var prev_panel := ""
var panel_dim: ColorRect
var inv_selected := -1
var craft_scroll: ScrollContainer
var craft_list: VBoxContainer
var panel_title: Label
var panel_body: VBoxContainer
var text_scale := 1.0
var dbg := false

static var _pixel: Font
static var _art_cache := {}

# Minecraft-style pixel art icons (drawn from tiny character grids, no image files needed).
const HEART_MASK := [
	".XX...XX.",
	"XXXXXXXXX",
	"XXXXXXXXX",
	"XXXXXXXXX",
	"XXXXXXXXX",
	".XXXXXXX.",
	"..XXXXX..",
	"...XXX...",
	"....X....",
]
const DRUM_MASK := [
	"......hXX",
	"....hhXXX",
	"...hhXXXX",
	"..hhXXXXX",
	"..XXXXXX.",
	".bXXXXX..",
	"b.bXXX...",
	".b.b.....",
	"..b.b....",
]
const UP_ARROW := [
	"...W...",
	"..WWW..",
	".WWWWW.",
	"WWWWWWW",
	"..WWW..",
	"..WWW..",
	"..WWW..",
]
const SPRINT_ARROW := [
	"W...W...",
	"WW..WW..",
	".WW..WW.",
	"..WW..WW",
	".WW..WW.",
	"WW..WW..",
	"W...W...",
]

func setup(m) -> void:
	main = m
	state = m.state
	layer = 10
	_build_hud()
	_build_panel_layer()
	_build_death_layer()

# --- helpers -------------------------------------------------------------

func _font() -> Font:
	if _pixel == null:
		_pixel = load("res://assets/fonts/PressStart2P.ttf")
	return _pixel

func _ui_theme() -> Theme:
	var th := Theme.new()
	th.default_font = _font()
	th.default_font_size = 9
	return th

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

func _style(bg: Color, border: Color, bw := 2, radius := 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _fs(n: int) -> int:
	# Press Start 2P is a wide pixel font: keep sizes small so labels fit.
	return maxi(7, int(round(float(n) * 0.62 * text_scale)))

func _btn(text: String, cb: Callable, sz := Vector2(96, 52), fsize := 15) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = sz
	b.add_theme_font_override("font", _font())
	b.add_theme_font_size_override("font_size", _fs(fsize))
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 0.55))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 0.55))
	b.add_theme_color_override("font_disabled_color", Color(0.62, 0.62, 0.62))
	b.add_theme_stylebox_override("normal", _mc_button(Color(0.42, 0.42, 0.42, 0.92), Color(0.08, 0.08, 0.08), Color(0.70, 0.70, 0.70)))
	b.add_theme_stylebox_override("hover", _mc_button(Color(0.48, 0.48, 0.55, 0.95), Color(0.08, 0.08, 0.08), Color(0.82, 0.82, 0.9)))
	b.add_theme_stylebox_override("pressed", _mc_button(Color(0.34, 0.34, 0.36, 0.95), Color(0.05, 0.05, 0.05), Color(0.55, 0.55, 0.55)))
	b.add_theme_stylebox_override("disabled", _mc_button(Color(0.24, 0.24, 0.24, 0.85), Color(0.08, 0.08, 0.08), Color(0.36, 0.36, 0.36)))
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b

## Minecraft-style raised stone button: flat fill with a light top/left edge.
func _mc_button(fill: Color, dark: Color, light: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = dark
	sb.set_border_width_all(2)
	sb.border_width_top = 2
	sb.border_width_left = 2
	sb.border_color = dark
	sb.set_corner_radius_all(0)
	sb.shadow_color = light
	sb.shadow_size = 0
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _label(text: String, size := 10, col := Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font())
	l.add_theme_font_size_override("font_size", _fs(size))
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0.15, 0.15, 0.15, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l

## Builds a pixel-art icon from rows of characters. palette maps char -> Color.
func _art(rows: Array, pal: Dictionary, scale := 2, outline := true) -> ImageTexture:
	var key := str(rows) + str(pal) + str(scale) + str(outline)
	if _art_cache.has(key):
		return _art_cache[key]
	var h := rows.size()
	var w := 0
	for r in rows:
		w = maxi(w, str(r).length())
	var ox := 1 if outline else 0
	var cw := w + ox * 2
	var chh := h + ox * 2
	var grid := []
	grid.resize(cw * chh)
	for i in cw * chh:
		grid[i] = Color(0, 0, 0, 0)
	for y in h:
		var row: String = rows[y]
		for x in row.length():
			if pal.has(row[x]):
				grid[(y + ox) * cw + (x + ox)] = pal[row[x]]
	if outline:
		for y in chh:
			for x in cw:
				if grid[y * cw + x].a <= 0.0:
					var near := false
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var nx: int = x + d.x
						var ny: int = y + d.y
						if nx >= 0 and nx < cw and ny >= 0 and ny < chh and grid[ny * cw + nx].a > 0.0:
							near = true
							break
					if near:
						grid[y * cw + x] = Color(0.05, 0.03, 0.03, 1.0)
	var im := Image.create(cw, chh, false, Image.FORMAT_RGBA8)
	for y in chh:
		for x in cw:
			im.set_pixel(x, y, grid[y * cw + x])
	if scale > 1:
		im.resize(cw * scale, chh * scale, Image.INTERPOLATE_NEAREST)
	var t := ImageTexture.create_from_image(im)
	_art_cache[key] = t
	return t

func _heart_tex(kind: int) -> ImageTexture:
	# kind: 0 empty, 1 half, 2 full
	var pal := {}
	if kind == 2:
		pal = {"X": Color(0.85, 0.12, 0.14, 1.0)}
	elif kind == 1:
		pal = {"X": Color(0.85, 0.12, 0.14, 1.0)}
	if kind == 0:
		var rows0: Array = []
		for r in HEART_MASK:
			rows0.append(str(r).replace("X", "X"))
		# empty heart: dark container with a slightly lighter rim (drawn by outline)
		var t0 := _art(rows0, {"X": Color(0.16, 0.10, 0.10, 0.92)}, 2, true)
		return t0
	if kind == 1:
		var rows1: Array = []
		for r in HEART_MASK:
			var rr := ""
			for x in str(r).length():
				rr += ("X" if x < 4 else ".")
			rows1.append(rr)
		return _art(rows1, pal, 2, true)
	# full heart: add a small highlight pixel
	var rows2: Array = HEART_MASK.duplicate()
	rows2[1] = "XhXXXXXXX"
	return _art(rows2, {"X": Color(0.85, 0.12, 0.14, 1.0), "h": Color(1.0, 0.55, 0.50, 1.0)}, 2, true)

func _drum_tex(kind: int) -> ImageTexture:
	# kind: 0 empty (dark), 1 half, 2 full
	var base: Dictionary = {"X": Color(0.70, 0.40, 0.16, 1.0), "h": Color(0.88, 0.62, 0.32, 1.0), "b": Color(0.94, 0.90, 0.80, 1.0)}
	if kind == 0:
		return _art(DRUM_MASK, {"X": Color(0.16, 0.12, 0.10, 0.92), "h": Color(0.16, 0.12, 0.10, 0.92), "b": Color(0.16, 0.12, 0.10, 0.92)}, 2, true)
	if kind == 1:
		var rows: Array = []
		for r in DRUM_MASK:
			var rr := ""
			for x in str(r).length():
				rr += (str(r)[x] if x < 4 else ".")
			rows.append(rr)
		return _art(rows, base, 2, true)
	return _art(DRUM_MASK, base, 2, true)

func _arrow_tex(rows: Array, col := Color(1, 1, 1, 0.92)) -> ImageTexture:
	var key := "arrow_" + str(rows) + str(col)
	if _art_cache.has(key):
		return _art_cache[key]
	var t := _art(rows, {"W": col}, 4, true)
	_art_cache[key] = t
	return t

func _bubble_tex(full: bool) -> ImageTexture:
	var rows := [
		"..XXX..",
		".X...X.",
		"X.....X",
		"X.....X",
		"X.....X",
		".X...X.",
		"..XXX..",
	]
	if full:
		return _art(rows, {"X": Color(0.72, 0.86, 1.0, 0.9)}, 2, true)
	return _art(rows, {"X": Color(0.25, 0.35, 0.5, 0.55)}, 2, true)

# --- HUD -----------------------------------------------------------------

func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.theme = _ui_theme()
	add_child(hud)
	# crosshair: a thin white plus like the one in the pocket edition
	crosshair_box = Control.new()
	crosshair_box.size = Vector2(18, 18)
	crosshair_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ch_h := ColorRect.new()
	ch_h.color = Color(1, 1, 1, 0.85)
	ch_h.position = Vector2(1, 8)
	ch_h.size = Vector2(16, 2)
	ch_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_box.add_child(ch_h)
	var ch_v := ColorRect.new()
	ch_v.color = Color(1, 1, 1, 0.85)
	ch_v.position = Vector2(8, 1)
	ch_v.size = Vector2(2, 16)
	ch_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_box.add_child(ch_v)
	hud.add_child(crosshair_box)
	# top-left info line (white pixel text with a drop shadow)
	info_label = _label("", 10)
	info_label.position = Vector2(10, 8)
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(info_label)
	# item name / toast above the hotbar
	target_label = _label("", 10)
	target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target_label.size = Vector2(480, 20)
	target_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(target_label)
	# boss health bar: top centre, shown only when a boss is within 48 blocks
	boss_box = Control.new()
	boss_box.visible = false
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(boss_box)
	boss_label = _label("", 9)
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_label.size = Vector2(260, 16)
	boss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_child(boss_label)
	boss_back = ColorRect.new()
	boss_back.color = Color(0, 0, 0, 0.65)
	boss_back.position = Vector2(10, 20)
	boss_back.size = Vector2(240, 10)
	boss_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_box.add_child(boss_back)
	boss_fill = ColorRect.new()
	boss_fill.color = Color(0.80, 0.18, 0.16, 1.0)
	boss_fill.position = Vector2(2, 2)
	boss_fill.size = Vector2(236, 6)
	boss_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_back.add_child(boss_fill)
	# hearts (health), drumsticks (hunger), bubbles (air) and the stamina bar
	heart_row = HBoxContainer.new()
	heart_row.add_theme_constant_override("separation", 0)
	heart_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(heart_row)
	for i in 10:
		var h := TextureRect.new()
		h.texture = _heart_tex(2)
		h.custom_minimum_size = Vector2(22, 22)
		h.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		heart_row.add_child(h)
		heart_nodes.append(h)
	hunger_row = HBoxContainer.new()
	hunger_row.add_theme_constant_override("separation", 0)
	hunger_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hunger_row)
	for i in 10:
		var d := TextureRect.new()
		d.texture = _drum_tex(2)
		d.custom_minimum_size = Vector2(22, 22)
		d.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		d.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hunger_row.add_child(d)
		hunger_nodes.append(d)
	air_row = HBoxContainer.new()
	air_row.add_theme_constant_override("separation", 0)
	air_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(air_row)
	for i in 10:
		var a := TextureRect.new()
		a.texture = _bubble_tex(true)
		a.custom_minimum_size = Vector2(18, 18)
		a.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		a.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		a.mouse_filter = Control.MOUSE_FILTER_IGNORE
		air_row.add_child(a)
		air_nodes.append(a)
	stamina_bar = ProgressBar.new()
	stamina_bar.max_value = 100.0
	stamina_bar.value = 100.0
	stamina_bar.show_percentage = false
	stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_bg := StyleBoxFlat.new()
	sb_bg.bg_color = Color(0.06, 0.06, 0.06, 0.80)
	sb_bg.set_border_width_all(1)
	sb_bg.border_color = Color(0, 0, 0, 0.9)
	sb_bg.set_corner_radius_all(0)
	var sb_fill := StyleBoxFlat.new()
	sb_fill.bg_color = Color(0.55, 0.86, 0.18, 1.0)
	sb_fill.set_corner_radius_all(0)
	stamina_bar.add_theme_stylebox_override("background", sb_bg)
	stamina_bar.add_theme_stylebox_override("fill", sb_fill)
	hud.add_child(stamina_bar)
	# top-left vital dial replaces the old bottom bars: health ring, stamina arc, lantern food meter
	heart_row.visible = false
	hunger_row.visible = false
	stamina_bar.visible = false
	vital_dial = VitalDial.new()
	vital_dial.position = Vector2(8, 26)
	vital_dial.size = Vector2(128, 60)
	vital_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(vital_dial)
	# quick belt: a curved row of 7 slots, bottom centre
	hotbar_box = Control.new()
	hotbar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hotbar_box)
	for i in 7:
		var slot := _make_hotbar_slot(i)
		hotbar_box.add_child(slot)
		slot_nodes.append(slot)
	# touch controls
	_build_touch_controls()
	hud.resized.connect(_layout_hud)
	_layout_hud()

func _layout_hud() -> void:
	if hud == null:
		return
	var w: float = hud.size.x
	var h: float = hud.size.y
	if w <= 0.0 or h <= 0.0:
		return
	var slot := 44.0
	var hb_w := slot * 7.0
	var hb_x := (w - hb_w) * 0.5
	var hb_y := h - slot - 16.0
	hotbar_box.position = Vector2(hb_x, hb_y)
	hotbar_box.size = Vector2(hb_w, slot + 12.0)
	# curved belt: the two end slots sit 10 px lower than the centre slot
	var curve := [10.0, 5.0, 2.0, 0.0, 2.0, 5.0, 10.0]
	for i in slot_nodes.size():
		var pc: PanelContainer = slot_nodes[i]
		pc.position = Vector2(i * slot, float(curve[clampi(i, 0, 6)]))
		pc.size = Vector2(slot, slot)
	stamina_bar.position = Vector2(hb_x, hb_y - 7.0)
	stamina_bar.size = Vector2(hb_w, 4.0)
	heart_row.position = Vector2(hb_x, hb_y - 32.0)
	hunger_row.position = Vector2(hb_x + hb_w - 10.0 * 22.0, hb_y - 32.0)
	air_row.position = Vector2(hb_x + hb_w - 10.0 * 18.0, hb_y - 52.0)
	target_label.position = Vector2((w - 480.0) * 0.5, hb_y - 60.0)
	crosshair_box.position = Vector2(w * 0.5 - 9.0, h * 0.5 - 9.0)
	info_label.position = Vector2(10, 8)
	vital_dial.position = Vector2(8, 26)
	air_row.position = Vector2(144, 36)
	boss_box.position = Vector2((w - 260.0) * 0.5, 10.0)
	boss_box.size = Vector2(260, 34)

func _make_hotbar_slot(i: int) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(44, 44)
	pc.add_theme_stylebox_override("panel", _slot_style(false))
	pc.set_meta("slot", 30 + i)
	var v := Control.new()
	v.custom_minimum_size = Vector2(40, 40)
	v.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.add_child(v)
	var ic := TextureRect.new()
	ic.name = "icon"
	ic.position = Vector2(4, 4)
	ic.size = Vector2(36, 36)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(ic)
	var cnt := Label.new()
	cnt.name = "count"
	cnt.position = Vector2(18, 22)
	cnt.size = Vector2(26, 16)
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cnt.add_theme_font_override("font", _font())
	cnt.add_theme_font_size_override("font_size", 8)
	cnt.add_theme_color_override("font_color", Color(1, 1, 1))
	cnt.add_theme_color_override("font_shadow_color", Color(0.1, 0.1, 0.1, 1.0))
	cnt.add_theme_constant_override("shadow_offset_x", 1)
	cnt.add_theme_constant_override("shadow_offset_y", 1)
	cnt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(cnt)
	var idx: int = i
	pc.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			main.select_hotbar(idx)
		elif ev is InputEventScreenTouch and ev.pressed:
			main.select_hotbar(idx))
	return pc

func _slot_style(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(0)
	if selected:
		sb.bg_color = Color(0.30, 0.30, 0.30, 0.72)
		sb.border_color = Color(0.96, 0.96, 0.96, 1.0)
		sb.set_border_width_all(3)
	else:
		sb.bg_color = Color(0.08, 0.08, 0.08, 0.62)
		sb.border_color = Color(0.42, 0.42, 0.42, 0.75)
		sb.set_border_width_all(2)
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	return sb

func refresh_hotbar() -> void:
	for i in slot_nodes.size():
		var pc: PanelContainer = slot_nodes[i]
		var s = state.slots[30 + i]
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
		pc.add_theme_stylebox_override("panel", _slot_style(sel))

func set_target_text(t: String) -> void:
	target_label.text = t

func set_info_text(t: String) -> void:
	info_label.text = t

## Boss health bar: pass the boss name and health fraction (0..1), or "" to hide it.
func set_boss_bar(title: String, frac: float) -> void:
	if boss_box == null:
		return
	if title == "":
		boss_box.visible = false
		return
	boss_box.visible = true
	boss_label.text = title
	boss_fill.size = Vector2(maxf(1.0, 236.0 * clampf(frac, 0.0, 1.0)), 6.0)

func refresh_bars() -> void:
	if vital_dial != null:
		vital_dial.hp = state.health / GState.MAX_HEALTH
		vital_dial.st = state.stamina / GState.MAX_STAMINA
		vital_dial.hg = state.hunger / GState.MAX_HUNGER
		vital_dial.queue_redraw()
	var hp := clampf(state.health / 2.0, 0.0, 10.0)
	var hg := clampf(state.hunger / 2.0, 0.0, 10.0)
	for i in 10:
		var kh := 2 if hp - float(i) >= 0.75 else (1 if hp - float(i) >= 0.25 else 0)
		heart_nodes[i].texture = _heart_tex(kh)
		var kg := 2 if hg - float(i) >= 0.75 else (1 if hg - float(i) >= 0.25 else 0)
		hunger_nodes[i].texture = _drum_tex(kg)
	stamina_bar.value = state.stamina
	var bubbles := int(ceil(clampf(state.air / GState.DROWN_SECONDS, 0.0, 1.0) * 10.0))
	var show_air: bool = bubbles < 10 and not state.is_creative()
	air_row.visible = show_air
	if show_air:
		for i in 10:
			air_nodes[i].visible = i < bubbles

# --- touch controls ------------------------------------------------------

func _round_btn(icon: Variant, cb: Callable, d := 50.0, hold_down: Callable = Callable(), hold_up: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = ""
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(d, d)
	b.size = Vector2(d, d)
	var rad := int(d * 0.5)
	b.add_theme_stylebox_override("normal", _round_style(Color(0.55, 0.55, 0.55, 0.30), Color(1, 1, 1, 0.32), rad))
	b.add_theme_stylebox_override("hover", _round_style(Color(0.62, 0.62, 0.62, 0.36), Color(1, 1, 1, 0.40), rad))
	b.add_theme_stylebox_override("pressed", _round_style(Color(0.85, 0.85, 0.85, 0.46), Color(1, 1, 1, 0.70), rad))
	b.add_theme_stylebox_override("focus", _round_style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), rad))
	if icon is String:
		var ic := _icon(icon, d * 0.56)
		ic.position = Vector2(d * 0.22, d * 0.22)
		ic.size = Vector2(d * 0.56, d * 0.56)
		b.add_child(ic)
	elif icon is Texture2D:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.position = Vector2(d * 0.24, d * 0.24)
		tr.size = Vector2(d * 0.52, d * 0.52)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tr)
	b.pressed.connect(cb)
	if hold_down.is_valid():
		b.button_down.connect(hold_down)
	if hold_up.is_valid():
		b.button_up.connect(hold_up)
	return b

func _round_style(bg: Color, border: Color, rad: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(rad)
	return sb

func _place_br(c: Control, x_right: float, y_bottom: float, d: float) -> void:
	c.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	c.position = Vector2(-x_right, -y_bottom)
	c.size = Vector2(d, d)

func _build_touch_controls() -> void:
	# left thumbstick (translucent pixel circles, like the pocket edition)
	joy_pad = Control.new()
	joy_pad.anchor_left = 0.0
	joy_pad.anchor_top = 1.0
	joy_pad.anchor_right = 0.0
	joy_pad.anchor_bottom = 1.0
	joy_pad.position = Vector2(22, -168)
	joy_pad.size = Vector2(140, 140)
	joy_pad.mouse_filter = Control.MOUSE_FILTER_STOP
	joy_pad.gui_input.connect(_on_joy_input)
	var ring := TextureRect.new()
	ring.texture = _circle(140, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.34))
	ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ring.stretch_mode = TextureRect.STRETCH_SCALE
	ring.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_pad.add_child(ring)
	var knob := TextureRect.new()
	knob.texture = _circle(56, Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.72))
	knob.size = Vector2(56, 56)
	knob.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	knob.stretch_mode = TextureRect.STRETCH_SCALE
	knob.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	knob.position = Vector2(42, 42)
	joy_pad.add_child(knob)
	joy_knob = knob
	hud.add_child(joy_pad)
	# right-hand round translucent buttons, small, bottom right
	var down_rows: Array = []
	for i in range(UP_ARROW.size() - 1, -1, -1):
		down_rows.append(UP_ARROW[i])
	var b_break := _round_btn("slate_pickaxe", func(): pass, 50.0,
		func(): touch_break = true, func(): touch_break = false)
	_place_br(b_break, 202, 134, 50)
	hud.add_child(b_break)
	var b_place := _round_btn("umbrellawood_planks", _press_place, 50.0)
	_place_br(b_place, 146, 134, 50)
	hud.add_child(b_place)
	var b_use := _round_btn("bread", _press_use, 50.0,
		func(): touch_use = true, func(): touch_use = false)
	_place_br(b_use, 90, 134, 50)
	hud.add_child(b_use)
	var b_sprint := _round_btn(_arrow_tex(SPRINT_ARROW), _toggle_sprint, 50.0)
	_place_br(b_sprint, 202, 78, 50)
	hud.add_child(b_sprint)
	var b_sneak := _round_btn(_arrow_tex(down_rows), _toggle_sneak, 50.0)
	_place_br(b_sneak, 146, 78, 50)
	hud.add_child(b_sneak)
	var b_jump := _round_btn(_arrow_tex(UP_ARROW), _press_jump, 58.0,
		func(): main.player.jump_held = true; main.player.request_jump(), func(): main.player.jump_held = false)
	_place_br(b_jump, 86, 70, 58)
	hud.add_child(b_jump)
	# top-right small translucent menu buttons
	top_right = HBoxContainer.new()
	top_right.add_theme_constant_override("separation", 4)
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top_right)
	for item in [
		["BAG", func(): open_panel("inventory")],
		["CRAFT", func(): open_panel("craft")],
		["MENU", func(): open_panel("pause")],
		["DBG", func(): toggle_debug()],
	]:
		var mb := Button.new()
		mb.text = item[0]
		mb.focus_mode = Control.FOCUS_NONE
		mb.add_theme_font_override("font", _font())
		mb.add_theme_font_size_override("font_size", 7)
		mb.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
		mb.add_theme_color_override("font_hover_color", Color(1, 1, 0.55))
		mb.add_theme_color_override("font_pressed_color", Color(1, 1, 0.55))
		mb.add_theme_stylebox_override("normal", _style(Color(0.10, 0.10, 0.10, 0.42), Color(1, 1, 1, 0.22), 1, 1))
		mb.add_theme_stylebox_override("hover", _style(Color(0.16, 0.16, 0.16, 0.55), Color(1, 1, 1, 0.40), 1, 1))
		mb.add_theme_stylebox_override("pressed", _style(Color(0.28, 0.28, 0.28, 0.60), Color(1, 1, 1, 0.60), 1, 1))
		mb.custom_minimum_size = Vector2(50, 26)
		mb.pressed.connect(item[1])
		top_right.add_child(mb)
	top_right.position = Vector2(-216, 6)
	top_right.size = Vector2(212, 26)

## Soft round texture drawn at low resolution and scaled up with nearest filtering.
func _circle(d: int, fill: Color, ring: Color) -> ImageTexture:
	var key := "circle_%d_%s_%s" % [d, str(fill), str(ring)]
	if _art_cache.has(key):
		return _art_cache[key]
	var base := 27
	var im := Image.create(base, base, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var c := (base - 1) * 0.5
	for y in base:
		for x in base:
			var dist := Vector2(x - c, y - c).length() / (base * 0.5)
			if dist <= 1.0:
				var col: Color = ring if dist > 0.86 else fill
				col.a = col.a * clampf((1.0 - dist) * base * 0.5, 0.0, 1.0)
				im.set_pixel(x, y, col)
	im.resize(d, d, Image.INTERPOLATE_NEAREST)
	var t := ImageTexture.create_from_image(im)
	_art_cache[key] = t
	return t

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
	if v.length() < 0.15:
		v = Vector2.ZERO
	_set_joy(v)

func _set_joy(v: Vector2) -> void:
	joy = v
	if joy_knob != null:
		joy_knob.position = joy_pad.size * 0.5 - joy_knob.size * 0.5 + v * (joy_pad.size.x * 0.5 - 36.0)

# --- panels --------------------------------------------------------------

func _build_panel_layer() -> void:
	panel_layer = Control.new()
	panel_layer.theme = _ui_theme()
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
	panel_dim = dim
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_layer.add_child(center)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _style(Color(0.25, 0.17, 0.10, 0.97), Color(0.07, 0.045, 0.03), 4, 4))
	frame.custom_minimum_size = Vector2(760, 560)
	center.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	frame.add_child(v)
	panel_title = _label("Satchel", 22)
	panel_title.add_theme_color_override("font_color", Color(0.97, 0.90, 0.73))
	panel_title.text = "Satchel"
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
	death_layer.theme = _ui_theme()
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
	l.add_theme_font_size_override("font_size", _fs(40))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var l2 := Label.new()
	l2.text = "Your items stay at the marked spot for 10 minutes."
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l2.add_theme_font_size_override("font_size", _fs(18))
	v.add_child(l2)
	v.add_child(_btn("Respawn", func(): main.respawn_player(), Vector2(240, 60), 22))

func is_open() -> bool:
	return current_panel != ""

func open_panel(name: String) -> void:
	if name == "none" or name == "":
		close_panel()
		return
	if current_panel != "" and current_panel != name and name != "pause":
		prev_panel = current_panel
	current_panel = name
	if panel_dim != null:
		# the title screen leaves the slowly turning world clearly visible behind the board
		panel_dim.color.a = 0.16 if name == "title" else 0.72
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

## Original carved-wood title board: pixel-art letters cut into a plank board.
class TitleArt extends Control:
	const GLYPHS := {
		"L": ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
		"A": [".XXX.", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
		"N": ["X...X", "XX..X", "X.X.X", "X.X.X", "X..XX", "X...X", "X...X"],
		"T": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "..X.."],
		"E": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "XXXXX"],
		"R": ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
		"F": ["XXXXX", "X....", "X....", "XXXX.", "X....", "X....", "X...."],
	}
	func _init() -> void:
		custom_minimum_size = Vector2(660, 150)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.17, 0.10, 0.05))
		draw_rect(Rect2(4, 4, w - 8, h - 8), Color(0.45, 0.29, 0.15))
		for row in 4:
			var y := 8.0 + float(row) * (h - 16.0) / 4.0
			draw_rect(Rect2(4, y, w - 8, 2), Color(0.30, 0.19, 0.10))
			draw_rect(Rect2(4, y + 2, w - 8, 2), Color(0.55, 0.37, 0.20))
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		for i in 26:
			var gx := rng.randf_range(12.0, w - 60.0)
			var gy := rng.randf_range(10.0, h - 12.0)
			draw_rect(Rect2(gx, gy, rng.randf_range(18.0, 50.0), 2.0), Color(0.38, 0.24, 0.12, 0.6))
		var word := "LANTERNFALL"
		var px := 9.0
		var letter_w := 5.0 * px + px * 1.2
		var total := letter_w * float(word.length()) - px * 1.2
		var x0 := (w - total) * 0.5
		var y0 := (h - 7.0 * px) * 0.5
		for li in word.length():
			var rows: Array = GLYPHS.get(word[li], [])
			for ry in rows.size():
				var line: String = rows[ry]
				for cx in line.length():
					if line[cx] != "X":
						continue
					var rx := x0 + float(li) * letter_w + float(cx) * px
					var ry2 := y0 + float(ry) * px
					draw_rect(Rect2(rx, ry2 + 3.0, px, px), Color(0.16, 0.09, 0.04))
					draw_rect(Rect2(rx, ry2, px, px), Color(0.87, 0.68, 0.37))
					draw_rect(Rect2(rx, ry2, px, 2.5), Color(0.97, 0.86, 0.62))
					draw_rect(Rect2(rx, ry2 + px - 2.0, px, 2.0), Color(0.64, 0.43, 0.21))

func _rebuild_panel() -> void:
	_clear_body()
	match current_panel:
		"title":
			_build_title()
		"multiplayer":
			_build_multiplayer()
		"inventory":
			_build_inventory()
		"craft":
			_build_craft()
		"pause":
			_build_pause()
		"settings":
			_build_settings()
		"trade":
			_build_trade()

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
		cnt.add_theme_font_size_override("font_size", _fs(13))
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

func _inv_tab_match(key: String, tab: String) -> bool:
	if tab == "all":
		return true
	if GData.blocks_by_key.has(key):
		return tab == "blocks" or tab == "materials"
	var cat := str(GData.entry.get(key, {}).get("category", ""))
	match tab:
		"items":
			return true
		"food":
			return cat == "food" or cat == "potion" or cat == "seed"
		"tools":
			return cat == "tool" or cat == "gear"
		"armor":
			return cat == "armor"
		"materials":
			return cat == "material" or cat == "dye"
	return false

func _set_inv_tab(tab: String) -> void:
	inv_tab = tab
	refresh_panel()

func _bag_indices() -> Array:
	var out: Array = []
	for i in GState.MAIN_SLOTS:
		var s = state.slots[i]
		if inv_tab == "all" or s == null or _inv_tab_match(str(s["key"]), inv_tab):
			out.append(i)
	return out

func _gear_slot(piece: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(52, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style(Color(0.30, 0.22, 0.13), Color(0.12, 0.08, 0.05), 2))
	var k: String = state.offhand if piece == "off" else str(state.armor.get(piece, ""))
	if k != "":
		var ic := _icon(k, 40.0)
		ic.position = Vector2(6, 6)
		ic.size = Vector2(40, 40)
		b.add_child(ic)
	else:
		var l := Label.new()
		l.text = ("OFF" if piece == "off" else piece.substr(0, 4).to_upper())
		l.modulate = Color(1.0, 0.92, 0.75, 0.45)
		l.position = Vector2(6, 17)
		l.add_theme_font_size_override("font_size", _fs(11))
		b.add_child(l)
	return b

func _explorer_art() -> TextureRect:
	var rows := [
		"....HHHHHHHH....",
		"...HHHHHHHHHH...",
		"...HHSSSSSSHH...",
		"...HSSSSSSSSH...",
		"...HSEESSEESH...",
		"...HSSSSSSSSH...",
		"....HSSMMSSH....",
		"...CCCCCCCCCC...",
		"..CCCTTTTTTCCC..",
		"..CCCTTTTTTCCC..",
		"..CCTTTTTTTTCC..",
		"...TTTTTTTTTT...",
		"...BBBB..BBBB...",
		"...BBBB..BBBB...",
		"..BBBBB..BBBBB..",
	]
	var pal := {"H": Color("#1F8A8A"), "C": Color("#2AA6A0"), "S": Color("#C68E63"), "E": Color("#1B1B22"), "M": Color("#8A5A3A"), "T": Color("#C9A063"), "B": Color("#5A3B28")}
	var tr := TextureRect.new()
	tr.texture = _art(rows, pal, 5, true)
	tr.custom_minimum_size = Vector2(96, 96)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return tr

func _craft_cell_pressed(ci: int) -> void:
	if inv_selected >= 0 and inv_selected < GState.TOTAL_SLOTS and state.slots[inv_selected] != null:
		craft_grid[ci] = str(state.slots[inv_selected]["key"])
		inv_selected = -1
	elif str(craft_grid[ci]) != "":
		craft_grid[ci] = ""
	main.on_inventory_changed()
	refresh_panel()

func _clear_craft_grid() -> void:
	craft_grid = ["", "", "", ""]
	refresh_panel()

func _craft_from_grid() -> void:
	var want := {}
	for k in craft_grid:
		if str(k) != "":
			want[str(k)] = int(want.get(str(k), 0)) + 1
	if want.is_empty() or craft_out_label == null:
		return
	for r in GData.recipe_list():
		if str(r.get("station", "hand")) != "hand":
			continue
		var got := {}
		for inp in r.get("inputs", []):
			var ik := str(inp.get("item", ""))
			got[ik] = int(got.get(ik, 0)) + int(inp.get("count", 1))
		if got == want:
			if state.craft(r):
				craft_grid = ["", "", "", ""]
				main.on_inventory_changed()
				refresh_panel()
				if craft_out_label != null:
					craft_out_label.text = "Crafted %d x %s" % [int(r.get("count", 1)), GData.name_of(str(r.get("output", "")))]
			else:
				craft_out_label.text = "Missing ingredients or bag full."
			return
	craft_out_label.text = "No 2 x 2 recipe matches these cells."

func _build_inventory() -> void:
	panel_title.text = "Satchel  (bag %d/30, belt %d/7)" % [_used_range(0, 30), _used_range(30, 37)]
	# category tabs
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	panel_body.add_child(tabs)
	for pair in [["all", "All"], ["blocks", "Blocks"], ["items", "Items"], ["food", "Food"], ["tools", "Tools"], ["armor", "Armor"], ["materials", "Materials"]]:
		var tb := _btn(str(pair[1]), func(): _set_inv_tab(str(pair[0])), Vector2(96, 34), 13)
		if inv_tab == str(pair[0]):
			tb.add_theme_stylebox_override("normal", _style(Color(0.48, 0.34, 0.20), Color(1.0, 0.9, 0.62), 2))
		tabs.add_child(tb)
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 16)
	panel_body.add_child(mid)
	# left: 6 x 5 bag grid
	var bag_col := VBoxContainer.new()
	bag_col.add_theme_constant_override("separation", 4)
	mid.add_child(bag_col)
	var bag_lbl := Label.new()
	bag_lbl.text = "Bag (6 x 5)"
	bag_lbl.add_theme_font_size_override("font_size", _fs(14))
	bag_col.add_child(bag_lbl)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	bag_col.add_child(grid)
	for i in _bag_indices():
		grid.add_child(_item_button(i, state.slots[i], inv_selected == i, 52.0))
	# middle: 2 x 2 craft area (hand recipes; the Workbench gives 3 x 3 in the recipe book)
	var craft_col := VBoxContainer.new()
	craft_col.add_theme_constant_override("separation", 4)
	mid.add_child(craft_col)
	var c_lbl := Label.new()
	c_lbl.text = "Craft 2 x 2"
	c_lbl.add_theme_font_size_override("font_size", _fs(14))
	craft_col.add_child(c_lbl)
	var cgrid := GridContainer.new()
	cgrid.columns = 2
	cgrid.add_theme_constant_override("h_separation", 4)
	cgrid.add_theme_constant_override("v_separation", 4)
	craft_col.add_child(cgrid)
	for ci in 4:
		var cb := Button.new()
		cb.custom_minimum_size = Vector2(50, 50)
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_stylebox_override("normal", _style(Color(0.30, 0.22, 0.13), Color(0.12, 0.08, 0.05), 2))
		var ck: String = str(craft_grid[ci])
		if ck != "":
			var cic := _icon(ck, 38.0)
			cic.position = Vector2(6, 6)
			cic.size = Vector2(38, 38)
			cb.add_child(cic)
		var idx_c: int = ci
		cb.pressed.connect(func(): _craft_cell_pressed(idx_c))
		cgrid.add_child(cb)
	craft_out_label = Label.new()
	craft_out_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	craft_out_label.custom_minimum_size = Vector2(150, 0)
	craft_out_label.add_theme_font_size_override("font_size", _fs(12))
	craft_out_label.text = "Tap a bag item, then a cell.\nWorkbench: 3 x 3."
	craft_col.add_child(craft_out_label)
	craft_col.add_child(_btn("Craft", func(): _craft_from_grid(), Vector2(110, 38), 14))
	craft_col.add_child(_btn("Clear", func(): _clear_craft_grid(), Vector2(110, 32), 12))
	# right: Explorer character with gear slots around it
	var eq := VBoxContainer.new()
	eq.add_theme_constant_override("separation", 4)
	mid.add_child(eq)
	var eq_lbl := Label.new()
	eq_lbl.text = "Explorer + gear"
	eq_lbl.add_theme_font_size_override("font_size", _fs(14))
	eq.add_child(eq_lbl)
	var char_row := HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 6)
	eq.add_child(char_row)
	var gl := VBoxContainer.new()
	char_row.add_child(gl)
	gl.add_child(_gear_slot("hood"))
	gl.add_child(_gear_slot("coat"))
	char_row.add_child(_explorer_art())
	var gr := VBoxContainer.new()
	char_row.add_child(gr)
	gr.add_child(_gear_slot("leggings"))
	gr.add_child(_gear_slot("boots"))
	eq.add_child(_gear_slot("off"))
	# quick belt row (7)
	var belt_lbl := Label.new()
	belt_lbl.text = "Quick belt (7)"
	belt_lbl.add_theme_font_size_override("font_size", _fs(14))
	panel_body.add_child(belt_lbl)
	var hgrid := HBoxContainer.new()
	hgrid.add_theme_constant_override("separation", 4)
	panel_body.add_child(hgrid)
	for i in 7:
		hgrid.add_child(_item_button(30 + i, state.slots[30 + i], inv_selected == 30 + i, 52.0))
	# selection info and actions
	var sel_lbl := Label.new()
	sel_lbl.add_theme_font_size_override("font_size", _fs(15))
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

func _used_range(lo: int, hi: int) -> int:
	var n := 0
	for i in range(lo, mini(hi, state.slots.size())):
		if state.slots[i] != null:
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
	if inv_selected >= 0 and (inv_selected >= GState.TOTAL_SLOTS or state.slots[inv_selected] == null):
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

func _build_title() -> void:
	panel_title.text = ""
	var art := TitleArt.new()
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel_body.add_child(art)
	var sub := Label.new()
	sub.text = "A lantern-lit voxel adventure"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(0.95, 0.86, 0.66))
	panel_body.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	panel_body.add_child(gap)
	var items := [
		["Play", func(): main.play_ui_click(); close_panel()],
		["Multiplayer", func(): main.play_ui_click(); open_panel("multiplayer")],
		["Character", func(): main.play_ui_click(); open_panel("inventory")],
		["Settings", func(): main.play_ui_click(); open_panel("settings")],
		["Quit", func(): main.play_ui_click(); main.quit_game()],
	]
	for it in items:
		var b := _btn(str(it[0]), it[1], Vector2(320, 52), 20)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		panel_body.add_child(b)

func _build_multiplayer() -> void:
	panel_title.text = "Multiplayer"
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(700, 0)
	l.add_theme_font_size_override("font_size", 17)
	l.text = "Online play and split-screen co-op are not ready in this build.\nThis build is single-player only: your world saves on this device.\nUse Back to return to the title menu."
	panel_body.add_child(l)
	panel_body.add_child(_btn("Back", func(): main.play_ui_click(); open_panel("title"), Vector2(160, 48), 16))

func _build_trade() -> void:
	panel_title.text = "Tinkerfolk trades  (talk to a villager, or press T)"
	var job_names := {"farmer": "Farmer  (straw cape)", "fisher": "Fisher  (net sash)", "smith": "Smith  (leather bib)"}
	for job in GState.TRADE_JOBS:
		var head := Label.new()
		head.text = job_names.get(job, job)
		head.add_theme_font_size_override("font_size", 16)
		head.add_theme_color_override("font_color", Color("#f3d9a4"))
		panel_body.add_child(head)
		for tr in GState.TRADES.get(job, []):
			var give: String = str(tr[0])
			var give_n: int = int(tr[1])
			var get_key: String = str(tr[2])
			var get_n: int = int(tr[3])
			var have: int = state.count(give)
			var txt := "Give %d %s  ->  get %d %s   (you have %d)" % [give_n, GData.name_of(give), get_n, GData.name_of(get_key), have]
			var b := _btn(txt, func(): main.do_trade(give, give_n, get_key, get_n), Vector2(720, 40), 14)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.disabled = have < give_n
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			panel_body.add_child(b)
	panel_body.add_child(_btn("Close", func(): close_panel(), Vector2(120, 46), 15))

func _build_pause() -> void:
	panel_title.text = "Menu"
	var l := Label.new()
	l.text = "Seed %d   |   Mode: %s   |   Difficulty: %s" % [main.world.seed_value, state.mode, state.difficulty]
	l.add_theme_font_size_override("font_size", _fs(17))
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
	help.add_theme_font_size_override("font_size", _fs(14))
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(700, 0)
	help.text = "Keys: WASD move, Space jump, Shift sneak, Ctrl sprint, E bag, C craft, Esc menu, 1-7 belt, Q drop, F5 camera, F3 debug, Tab sprint. Mouse: left mine/attack, right place/use. Touch: left stick, drag right to look, buttons BREAK (hold), PLACE, USE, JUMP, SNEAK, SPRINT."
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
	l.add_theme_font_size_override("font_size", _fs(16))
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
