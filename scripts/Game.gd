extends Node3D
## Main scene script: builds the world, the car, the camera and the HUD,
## then connects the challenges to the HUD.

var world: Node3D
var car: Node3D
var camera_rig: Node3D
var hud: CanvasLayer
var coin_field: Node3D
var quests: Node


func _ready() -> void:
	_build_environment()

	world = preload("res://scripts/World.gd").new()
	add_child(world)

	_spawn_car()
	_build_camera()
	_build_hud()
	_build_coins()
	_build_quests()
	_wire_challenges()


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.24, 0.42, 0.68)
	sky_material.sky_horizon_color = Color(0.72, 0.76, 0.82)
	sky_material.ground_horizon_color = Color(0.35, 0.35, 0.38)
	sky_material.ground_bottom_color = Color(0.12, 0.12, 0.13)

	var sky := Sky.new()
	sky.sky_material = sky_material

	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Low ambient keeps the asphalt dark; a light sky washes everything out.
	environment.ambient_light_energy = 0.22
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	add_child(sun)


func _spawn_car() -> void:
	car = preload("res://scripts/Car.gd").new()
	car.position = world.car_spawn
	car.rotation.y = world.car_heading
	add_child(car)

	# Give the challenges something to check against.
	world.speed_trap.car = car
	world.drift_zone.car = car
	world.garage_pad.car = car


func _build_camera() -> void:
	camera_rig = preload("res://scripts/CameraRig.gd").new()
	add_child(camera_rig)
	camera_rig.target = car
	camera_rig.global_position = car.global_position + Vector3(0.0, 3.2, 8.0)


func _build_hud() -> void:
	hud = preload("res://scripts/HUD.gd").new()
	hud.game = self
	add_child(hud)


func _build_coins() -> void:
	coin_field = preload("res://scripts/CoinField.gd").new()
	coin_field.spots = world.coin_spots()
	coin_field.car = car
	world.add_child(coin_field)


func _build_quests() -> void:
	quests = preload("res://scripts/Quests.gd").new()
	add_child(quests)


func _wire_challenges() -> void:
	world.speed_trap.awarded.connect(_on_speed_trap_awarded)
	world.drift_zone.awarded.connect(_on_drift_awarded)
	world.garage_pad.activated.connect(hud.open_garage)
	coin_field.coin_collected.connect(_on_coin_collected)
	quests.changed.connect(hud.set_quest_text)
	quests.completed.connect(_on_quest_completed)
	quests.start()


func _on_coin_collected(_value: int) -> void:
	quests.on_coin()


func _on_quest_completed(title: String, reward: int) -> void:
	hud.show_toast("QUEST DONE   %s   +$%s" % [title, _money(reward)], 3.0)


func _on_speed_trap_awarded(amount: int, top_kmh: float) -> void:
	quests.on_speed(top_kmh)
	if amount > 0:
		hud.show_toast("SPEED TRAP  %d km/h   +$%s" % [int(top_kmh), _money(amount)])
	else:
		hud.show_toast("SPEED TRAP  %d km/h   - too slow for cash" % int(top_kmh))


func _on_drift_awarded(amount: int, points: float) -> void:
	quests.on_drift(points)
	if amount > 0:
		hud.show_toast("DRIFT CASH   +$%s" % _money(amount))
	else:
		hud.show_toast("DRIFT ZONE   no points")


## Short text for the top of the HUD.
func get_status_text() -> String:
	var parts: Array[String] = []
	var drift: String = world.drift_zone.get_status()
	if drift != "":
		parts.append(drift)
	var trap: String = world.speed_trap.get_status()
	if trap != "":
		parts.append(trap)
	if parts.is_empty():
		return "GAS to go  |  BRAKE to stop  |  G = garage  |  R = reset"
	return "   |   ".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	# G toggles the garage on desktop too.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_G:
			hud.toggle_garage()


func _money(value: int) -> String:
	return str(value)
