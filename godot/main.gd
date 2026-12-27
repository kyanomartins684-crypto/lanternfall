extends Node3D

var world
var sun
var env
var time := 0.25
var autosave := 0.0

func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)

	env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("87C4F5")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.4
	add_child(env)

	world = preload("res://world.gd").new()
	add_child(world)
	world.generate(2)

	var player := preload("res://player.gd").new()
	player.world = world
	player.position = Vector3(0.5, 30, 0.5)
	add_child(player)

	var hud := preload("res://hud.gd").new()
	hud.player = player
	add_child(hud)

	for i in 6:
		var mob := preload("res://mob.gd").new()
		mob.position = Vector3(i * 3 - 8, 30, -6)
		add_child(mob)

func _process(delta: float) -> void:
	time = fmod(time + delta / 1200.0, 1.0)
	var daylight := clampf(sin(time * TAU) + 0.3, 0.05, 1.0)
	sun.rotation_degrees.x = -time * 360.0
	sun.light_energy = daylight
	env.environment.background_color = Color("101836").lerp(Color("87C4F5"), daylight)
	autosave += delta
	if autosave > 30.0:
		autosave = 0.0
		world.save_world()

func _notification(what: int) -> void:
	if world and (what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED):
		world.save_world()
