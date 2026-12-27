extends CanvasLayer

const NAMES := {1: "Loam", 2: "Meadow Turf", 3: "Greystone", 4: "Oakwild Log", 5: "Oakwild Leaves", 6: "Oakwild Planks"}

var player
var info := Label.new()
var buttons := {}
var move_finger := -1
var jump_finger := -1
var move_start := Vector2.ZERO

func _ready() -> void:
	info.position = Vector2(20, 20)
	add_child(info)
	var size := get_viewport().get_visible_rect().size
	var cross := Label.new()
	cross.text = "+"
	cross.position = size / 2 - Vector2(5, 12)
	add_child(cross)
	var names := ["Jump", "Mine", "Place", "Next", "Craft"]
	for i in names.size():
		var button := Button.new()
		button.text = names[i]
		button.size = Vector2(110, 70)
		button.position = Vector2(size.x - 130, size.y - 90 - i * 80)
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.visible = DisplayServer.is_touchscreen_available()
		add_child(button)
		buttons[names[i]] = button

func _process(_delta: float) -> void:
	info.text = "%s x%d   (C or Craft: 1 Log into 4 Planks)" % [NAMES[player.selected], player.inventory[player.selected]]

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			press(event)
		elif event.index == move_finger:
			move_finger = -1
			player.touch_move = Vector2.ZERO
		elif event.index == jump_finger:
			jump_finger = -1
			player.touch_jump = false
	elif event is InputEventScreenDrag:
		if event.index == move_finger:
			player.touch_move = ((event.position - move_start) / 80.0).limit_length(1.0)
		else:
			player.look(event.relative)

func press(event: InputEventScreenTouch) -> void:
	for key in buttons:
		if buttons[key].get_global_rect().has_point(event.position):
			match key:
				"Jump":
					jump_finger = event.index
					player.touch_jump = true
				"Mine":
					player.edit(false)
				"Place":
					player.edit(true)
				"Next":
					player.selected = player.selected % 6 + 1
				"Craft":
					player.craft_planks()
			return
	if event.position.x < get_viewport().get_visible_rect().size.x / 2:
		move_finger = event.index
		move_start = event.position
