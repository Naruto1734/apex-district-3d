extends Node3D
## Main scene script: builds the world, the car, the camera and the HUD,
## then connects the challenges to the HUD.

var world: Node3D
var car: Node3D
var camera_rig: Node3D
var hud: CanvasLayer
var coin_field: Node3D
var quests: Node
var pause_menu = null

var environment: Environment
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D


func _ready() -> void:
	Settings.graphics_changed.connect(_apply_graphics)
	_build_environment()

	world = preload("res://scripts/World.gd").new()
	add_child(world)

	_spawn_car()
	_build_camera()
	_build_hud()
	_build_pause_menu()
	_build_coins()
	_build_quests()
	_wire_challenges()
	_apply_graphics()
	apply_debug_info()


func _build_environment() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.20, 0.40, 0.70)
	sky_material.sky_horizon_color = Color(0.74, 0.80, 0.88)
	sky_material.ground_horizon_color = Color(0.38, 0.38, 0.41)
	sky_material.ground_bottom_color = Color(0.10, 0.10, 0.11)
	# A soft sun disc in the sky gives the light a visible direction.
	sky_material.sun_angle_max = 14.0
	sky_material.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_material

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Low ambient keeps the asphalt dark; a light sky washes everything out.
	environment.ambient_light_energy = 0.26
	environment.ambient_light_sky_contribution = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.02

	# Light distance fog: the far city fades into the sky. This adds real depth
	# for almost no GPU cost (it is per-pixel, not a pass over the scene).
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.72, 0.80)
	environment.fog_light_energy = 0.55
	environment.fog_density = 0.0038
	environment.fog_sun_scatter = 0.15
	environment.fog_aerial_perspective = 0.35
	environment.fog_sky_affect = 0.35

	# A small contrast and saturation lift: colour reads on a phone screen. The
	# Compatibility renderer ignores this if adjustment is not supported.
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.05
	environment.adjustment_saturation = 1.12

	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.40
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	add_child(sun)

	# A weak fill light from the opposite side softens the shadows without a
	# second shadow map, so the cost stays low on mobile.
	fill_light = DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-30.0, -145.0, 0.0)
	fill_light.light_energy = 0.28
	fill_light.light_color = Color(0.62, 0.74, 1.0)
	fill_light.shadow_enabled = false
	add_child(fill_light)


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
	hud.pause_pressed.connect(_on_pause_pressed)
	hud.reset_pressed.connect(reset_car)


func _build_pause_menu() -> void:
	pause_menu = preload("res://scripts/PauseMenu.gd").new()
	pause_menu.game = self
	add_child(pause_menu)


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
		elif event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_P:
			if pause_menu != null:
				pause_menu.open()


# --------------------------------------------------------------- pause -----

func _on_pause_pressed() -> void:
	if pause_menu != null:
		pause_menu.open()


## Called by the pause menu before the tree is paused.
func on_pause_opened() -> void:
	Controls.clear_touch()
	if hud != null:
		hud.close_garage()
		hud.set_driving_ui_visible(false)
	if car != null:
		car.controls_enabled = false


## Called by the pause menu after the tree is unpaused.
func on_pause_closed() -> void:
	if car != null:
		car.controls_enabled = true
	if hud != null:
		hud.set_driving_ui_visible(true)


## Put the car back on the start position. Used by the HUD and pause menu.
func reset_car() -> void:
	if car != null:
		car.respawn()
		hud.show_toast("CAR RESET", 1.4)


func on_reward_applied() -> void:
	if hud != null:
		hud.refresh()


func apply_debug_info() -> void:
	if hud != null:
		hud.set_debug_visible(Settings.debug_info)


## Quality preset from Options. Low drops shadows and fog, High adds 2x MSAA.
func _apply_graphics() -> void:
	var preset := int(Settings.graphics)
	if sun != null:
		sun.shadow_enabled = preset >= 1
		sun.directional_shadow_max_distance = 70.0 + preset * 30.0
		sun.shadow_blur = 0.8 + preset * 0.6
	if fill_light != null:
		fill_light.visible = preset >= 1
	if environment != null:
		environment.fog_enabled = preset >= 1
		environment.fog_density = 0.0026 + preset * 0.0007
		environment.adjustment_enabled = preset >= 1
		environment.ambient_light_energy = 0.16 + preset * 0.04
	var viewport := get_viewport()
	if viewport != null:
		viewport.msaa_3d = Viewport.MSAA_2X if preset >= 2 else Viewport.MSAA_DISABLED
	if coin_field != null:
		coin_field.set_beams_visible(preset >= 1)


func _money(value: int) -> String:
	return str(value)
