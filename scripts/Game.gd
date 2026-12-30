extends Node3D
## Main scene script: builds the world, the car, the camera and the HUD,
## then connects the challenges to the HUD.

var world: Node3D
var car: Node3D
var camera_rig: Node3D
var hud: CanvasLayer
var coin_field: Node3D
var quests: Node
var traffic: Node3D
var radio: Node
var pause_menu = null
var lobby = null
var login_panel = null

var environment: Environment
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D
var day_night: Node
var _sky_material: ShaderMaterial
var graphics_extras = null
var planar_reflection = null

# Phone auto resolution: starts at the preset scale and steps down when the
# frame rate drops, then steps back up when there is headroom again.
var _preset_scale := 0.8
var _ultra_high_rollback_timer := 0.0
var _min_scale := 0.52
var _current_scale := 0.8
var _adapt_timer := 0.0
var _adapt_frames := 0
var _adapt_cooldown := 0.0

# Game modes picked in the lobby: 0 = Free Roam, 1 = Speed Run, 2 = Drift Attack, 3 = Race.
const WMAT = preload("res://scripts/world/WorldMaterials.gd")
const SPEED_RUN_TIME := 60.0
const DRIFT_ATTACK_TIME := 60.0
const RACE_LAPS := 3
const SPEED_RUN_TARGET := 110.0
const SPEED_RUN_BONUS := 15.0
const DRIFT_POINTS_PER_SLIP := 12.0
var _mode := 0
var _mode_running := false
var _mode_time_left := 0.0
var _mode_runs := 0
var _mode_best := 0.0
var _mode_score := 0.0
var _race_lap := 0
var _race_checkpoint := 0
var _race_lap_start := 0.0
var _race_best_lap := 0.0
var _race_running := false

# Weather.
var _rain := false
var _rain_particles: CPUParticles3D

# Four graphics presets: LOW, MID, HIGH, ULTRA. Each one applies at once.
# scale = 3D render scale, msaa = 0 off / 1 = 2x / 2 = 4x (desktop only,
# phones always run MSAA off), far = camera view distance, fog = exponential
# fog density, cascades = shadow split count, lod = prop LOD bias (higher =
# props drop sooner), density = world prop/building fill (0..1), smoke = drift
# puffs. Shadow ranges, fog, LOD and density are trimmed for phone GPUs.
const GRAPHICS_PRESETS := [
	{"scale": 0.65, "msaa": 0, "shadows": false, "shadow_distance": 0.0, "shadow_blur": 1.0, "cascades": 2, "far": 900.0, "fog": 0.0060, "lod": 2.0, "density": 0.35, "smoke": 4, "beams": false, "fill": false, "ambient": 0.22, "beam_range": 20.0, "post": false, "motion_blur": false, "grade": 0.0, "vignette": 0.0, "planar": false, "light_cones": false, "particles": false, "wind": 0.5, "clouds": 0.0, "atmosphere": 0.5, "bloom": false, "glow": 0.0, "fog_banks": false, "smoke_plumes": false, "godrays": false, "heat_haze": false, "ripple": 0.4},
	{"scale": 0.80, "msaa": 0, "shadows": true, "shadow_distance": 60.0, "shadow_blur": 2.2, "cascades": 2, "far": 1300.0, "fog": 0.0035, "lod": 1.5, "density": 0.60, "smoke": 10, "beams": true, "fill": true, "ambient": 0.24, "beam_range": 24.0, "post": true, "motion_blur": true, "grade": 0.72, "vignette": 0.28, "planar": true, "light_cones": true, "particles": true, "wind": 0.9, "clouds": 0.36, "atmosphere": 0.8, "bloom": true, "glow": 0.55, "fog_banks": true, "smoke_plumes": true, "godrays": true, "heat_haze": true, "ripple": 1.0},
	{"scale": 1.00, "msaa": 1, "shadows": true, "shadow_distance": 110.0, "shadow_blur": 1.4, "cascades": 4, "far": 1700.0, "fog": 0.0020, "lod": 1.1, "density": 0.85, "smoke": 20, "beams": true, "fill": true, "ambient": 0.26, "beam_range": 34.0, "post": true, "motion_blur": true, "grade": 0.80, "vignette": 0.32, "planar": true, "light_cones": true, "particles": true, "wind": 1.0, "clouds": 0.44, "atmosphere": 0.9, "bloom": true, "glow": 0.68, "fog_banks": true, "smoke_plumes": true, "godrays": true, "heat_haze": true, "ripple": 1.0},
	{"scale": 1.00, "msaa": 2, "shadows": true, "shadow_distance": 200.0, "shadow_blur": 1.0, "cascades": 4, "far": 2300.0, "fog": 0.0013, "lod": 0.8, "density": 1.0, "smoke": 28, "beams": true, "fill": true, "ambient": 0.28, "beam_range": 40.0, "post": true, "motion_blur": true, "grade": 0.86, "vignette": 0.36, "planar": true, "light_cones": true, "particles": true, "wind": 1.1, "clouds": 0.52, "atmosphere": 1.0, "bloom": true, "glow": 0.78, "fog_banks": true, "smoke_plumes": true, "godrays": true, "heat_haze": true, "ripple": 1.0},
	{"scale": 1.00, "msaa": 2, "shadows": true, "shadow_distance": 320.0, "shadow_blur": 0.8, "cascades": 4, "far": 4000.0, "fog": 0.0008, "lod": 0.5, "density": 1.0, "smoke": 48, "beams": true, "fill": true, "ambient": 0.30, "beam_range": 60.0, "ultra_high": true, "post": true, "motion_blur": true, "grade": 0.92, "vignette": 0.40, "planar": true, "light_cones": true, "particles": true, "wind": 1.25, "clouds": 0.60, "atmosphere": 1.1, "bloom": true, "glow": 0.88, "fog_banks": true, "smoke_plumes": true, "godrays": true, "heat_haze": true, "ripple": 1.0},
]


func _ready() -> void:
	if Settings.is_mobile():
		# Cap the phone at 60 FPS, even on 90/120 Hz screens, to save battery
		# and heat. A 1024 px shadow map is enough for the short phone shadows.
		Engine.max_fps = 60
		RenderingServer.directional_shadow_atlas_set_size(1024, false)
	Settings.graphics_changed.connect(_apply_graphics)
	_build_environment()

	world = preload("res://scripts/World.gd").new()
	add_child(world)

	_spawn_car()
	_build_traffic()
	_build_camera()
	_build_visual_extras()
	_build_radio()
	_build_hud()
	_build_pause_menu()
	_build_lobby()
	_build_login()
	_build_coins()
	_build_quests()
	_build_day_night()
	_build_rain()
	_wire_challenges()
	_wire_race_checkpoints()
	_wire_new_features()
	_apply_graphics()
	# Re-apply the full persisted graphics tier (pipeline, shaders, probe) on boot.
	var _gm = get_node_or_null("/root/GraphicsManager")
	if _gm != null and _gm.has_method("apply_tier"):
		_gm.apply_tier(Settings.graphics)
	apply_debug_info()
	set_rain(Settings.rain_enabled)
	# Start in the lobby (guest mode by default). Login is optional via Settings.
	get_tree().paused = true
	if lobby != null:
		lobby.open()


func _build_environment() -> void:
	# Lightweight sky shader: gradient, glowing sun, moon and faint stars.
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = preload("res://scripts/daynight_sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128 if not Settings.is_mobile() else Sky.RADIANCE_SIZE_64

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	# Low ambient keeps the asphalt dark; a light sky washes everything out.
	environment.ambient_light_energy = 0.26
	environment.ambient_light_sky_contribution = 0.85
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 0.90
	environment.tonemap_white = 4.0

	# Light distance fog: the far city fades into the sky. This adds real depth
	# for almost no GPU cost (it is per-pixel, not a pass over the scene).
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.66, 0.72, 0.80)
	environment.fog_light_energy = 0.55
	environment.fog_density = 0.0038
	environment.fog_sun_scatter = 0.15
	environment.fog_aerial_perspective = 0.35
	environment.fog_sky_affect = 0.35
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL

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

	# Bounced fill light: one extra non-shadowed DirectionalLight3D aimed
	# upward and warm, so undersides and shaded faces pick up ground bounce.
	# It is still the only fill light, and only the sun casts shadows.
	fill_light = DirectionalLight3D.new()
	fill_light.name = "BounceLight"
	fill_light.rotation_degrees = Vector3(104.0, 28.0, 0.0)
	fill_light.light_color = Color(1.0, 0.82, 0.64)
	fill_light.light_energy = 0.28
	fill_light.light_specular = 0.0
	fill_light.shadow_enabled = false
	fill_light.visible = false
	add_child(fill_light)


func _spawn_car() -> void:
	car = preload("res://scripts/Car.gd").new()
	car.world = world
	car.game = self
	car.position = world.car_spawn
	car.rotation.y = world.car_heading
	add_child(car)

	# Give the challenges and the chunk streamer something to check against.
	world.car = car
	world.speed_trap.car = car
	world.garage_pad.car = car


func _build_traffic() -> void:
	traffic = preload("res://scripts/Traffic.gd").new()
	traffic.player = car
	traffic.lanes = world.traffic_lanes()
	traffic.ground = Callable(world, "height_at")
	add_child(traffic)


## Number of NPC cars driving right now. Shown in the debug info line.
func get_active_npc_count() -> int:
	if traffic != null and traffic.has_method("active_count"):
		return int(traffic.active_count())
	return 0


func _build_day_night() -> void:
	day_night = preload("res://scripts/DayNight.gd").new()
	day_night.environment = environment
	day_night.sun = sun
	day_night.fill_light = fill_light
	day_night.world = world
	day_night.car = car
	day_night.sky_material = _sky_material
	add_child(day_night)


## Developer panel: jump the clock to an hour (0..24).
func set_time_of_day(hours: float) -> void:
	if day_night != null:
		day_night.set_time(hours)


func get_time_hours() -> float:
	if day_night != null:
		return float(day_night.hour)
	return 0.0


## "HH:MM" for the HUD debug line and the Developer panel.
func get_time_text() -> String:
	var hours := get_time_hours()
	var h := int(hours)
	var m := int((hours - float(h)) * 60.0)
	return "%02d:%02d" % [h, m]


func _build_camera() -> void:
	camera_rig = preload("res://scripts/CameraRig.gd").new()
	add_child(camera_rig)
	camera_rig.target = car
	camera_rig.global_position = car.global_position + Vector3(0.0, 3.2, 8.0)


## Post FX (motion blur + colour grade), ambient dust and water planar
## reflections. Built after the camera so they can bind to it.
func _build_visual_extras() -> void:
	graphics_extras = preload("res://scripts/GraphicsExtras.gd").new()
	graphics_extras.name = "GraphicsExtras"
	add_child(graphics_extras)
	graphics_extras.setup(self, car)
	planar_reflection = preload("res://scripts/PlanarReflection.gd").new()
	planar_reflection.name = "PlanarReflection"
	add_child(planar_reflection)
	var cam: Camera3D = null
	if camera_rig != null:
		cam = camera_rig.camera as Camera3D
	planar_reflection.setup(world, world.water, cam)


func _build_radio() -> void:
	radio = preload("res://scripts/CarRadio.gd").new()
	add_child(radio)


## Connect camera mode, radio station and flip hint to the HUD.
func _wire_new_features() -> void:
	if camera_rig != null and camera_rig.has_signal("mode_changed"):
		camera_rig.mode_changed.connect(_on_camera_mode_changed)
	if radio != null and radio.has_signal("station_changed"):
		radio.station_changed.connect(_on_radio_station_changed)
		if hud != null:
			hud.set_radio_text(radio.button_text())
	if car != null and car.has_signal("flip_hint"):
		car.flip_hint.connect(_on_car_flip_hint)


func _on_camera_mode_changed(_mode: int) -> void:
	if hud != null and camera_rig != null:
		hud.show_toast("CAMERA: %s" % camera_rig.mode_name(), 1.6)


func _on_radio_station_changed(text: String) -> void:
	if hud != null:
		hud.show_toast("RADIO: %s" % text, 2.2)
		if radio != null:
			hud.set_radio_text(radio.button_text())


func _on_car_flip_hint() -> void:
	if hud != null:
		hud.show_toast("CAR FLIPPED - TAP RESET", 2.2)


## Cycle camera mode: Chase -> Seat -> Right -> Left.
func cycle_camera() -> void:
	if camera_rig != null and camera_rig.has_method("cycle_mode"):
		camera_rig.cycle_mode()


## Cycle radio stations: OFF -> FM 1 -> FM 2 -> FM 3 -> OFF.
func cycle_radio() -> void:
	if radio != null and radio.has_method("next_station"):
		radio.next_station()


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


func _build_lobby() -> void:
	lobby = preload("res://scripts/Lobby.gd").new()
	lobby.game = self
	add_child(lobby)
	lobby.start_requested.connect(_on_lobby_start_requested)


func _build_login() -> void:
	login_panel = preload("res://scripts/LoginPanel.gd").new()
	login_panel.game = self
	add_child(login_panel)
	login_panel.login_success.connect(_on_login_success)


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
	# Speed Run mode: every pass at the target speed adds time to the clock.
	if _mode == 1 and _mode_running:
		_mode_best = maxf(_mode_best, top_kmh)
		if top_kmh >= SPEED_RUN_TARGET:
			_mode_runs += 1
			_mode_time_left += SPEED_RUN_BONUS
			hud.show_toast("SPEED RUN  +%d s   RUNS %d" % [int(SPEED_RUN_BONUS), _mode_runs], 2.0)


func _on_drift_awarded(amount: int, points: float) -> void:
	quests.on_drift(points)
	if amount > 0:
		hud.show_toast("DRIFT CASH   +$%s" % _money(amount))
	else:
		hud.show_toast("DRIFT ZONE   no points")


## Short text for the top of the HUD.
func get_status_text() -> String:
	if _mode == 1 and _mode_running:
		return "SPEED RUN   %d s left   RUNS %d   BEST %d km/h" % [int(ceil(_mode_time_left)), _mode_runs, int(round(_mode_best))]
	if _mode == 2 and _mode_running:
		return "DRIFT ATTACK   %d s left   SCORE %d pts" % [int(ceil(_mode_time_left)), int(_mode_score)]
	if _mode == 3 and _mode_running:
		var best := "--" if _race_best_lap <= 0.0 else "%.2f" % _race_best_lap
		return "RACE   LAP %d/%d   CP %d/4   BEST %s s" % [_race_lap + 1, RACE_LAPS, _race_checkpoint, best]
	var parts: Array[String] = []
	var trap: String = world.speed_trap.get_status()
	if trap != "":
		parts.append(trap)
	if parts.is_empty():
		# No desktop key hints on the mobile HUD.
		return "SPEED TRAP   |   DRIFT FOR CASH   |   GARAGE PAD TO TUNE"
	return "   |   ".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	# No driving shortcuts while the lobby or the pause menu is open.
	if (lobby != null and lobby.visible) or (pause_menu != null and pause_menu.visible):
		return
	# Optional keyboard shortcuts (not shown on the mobile HUD).
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_G:
				hud.toggle_garage()
			KEY_R:
				reset_car()
			KEY_C:
				cycle_camera()
			KEY_M:
				cycle_radio()
			KEY_ESCAPE, KEY_P:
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
	# If phones drop resolution while paused, let them settle again after resume.
	_adapt_timer = 0.0
	_adapt_frames = 0


# ---------------------------------------------------------------- lobby -----

## Open the start lobby: the world pauses behind the menu. The optional result
## line shows the score from a timed mode that just ended.
func open_lobby(result_text: String = "") -> void:
	_mode_running = false
	if pause_menu != null and pause_menu.visible:
		pause_menu.close()
	Controls.clear_touch()
	if hud != null:
		hud.close_garage()
		hud.set_driving_ui_visible(false)
		hud.visible = false
	if car != null:
		car.controls_enabled = false
	if not get_tree().paused:
		get_tree().paused = true
	if lobby != null:
		lobby.open(result_text)


## Lobby START button: close the lobby, put the car at the start point and run
## the selected mode.
func _on_login_success(_account: String) -> void:
	if login_panel != null:
		login_panel.close()
	open_lobby()


func _on_lobby_start_requested(mode_index: int) -> void:
	Settings.set_game_mode(mode_index)
	get_tree().paused = false
	if lobby != null:
		lobby.close()
	if hud != null:
		hud.visible = true
		hud.set_driving_ui_visible(true)
	if car != null:
		car.controls_enabled = true
	_start_mode(int(Settings.game_mode))


## Start a mode fresh: resets the timer, score and car position.
func _start_mode(mode_index: int) -> void:
	_mode = clampi(mode_index, 0, Settings.MODE_NAMES.size() - 1)
	_mode_running = false
	_mode_time_left = 0.0
	_mode_runs = 0
	_mode_best = 0.0
	_mode_score = 0.0
	_race_lap = 0
	_race_checkpoint = 0
	_race_best_lap = 0.0
	if _mode == 1:
		_mode_running = true
		_mode_time_left = SPEED_RUN_TIME
	elif _mode == 2:
		_mode_running = true
		_mode_time_left = DRIFT_ATTACK_TIME
	elif _mode == 3:
		_mode_running = true
		_race_lap_start = Time.get_ticks_msec() / 1000.0
	if car != null and car.has_method("start_at_spawn"):
		car.start_at_spawn()
	_adapt_timer = 0.0
	_adapt_frames = 0
	if hud != null:
		hud.show_toast("MODE: %s" % Settings.MODE_NAMES[_mode], 2.0)


## One tick of a timed mode. Speed Run only counts the clock here; Speed Trap
## passes add time in _on_speed_trap_awarded. Drift Attack counts slides.
func _tick_mode(delta: float) -> void:
	if _mode == 2 and car != null:
		var driving: bool = Controls.throttle > 0.0 or Controls.handbrake
		if bool(car.is_drifting) and driving:
			_mode_score += float(car.slip_speed) * DRIFT_POINTS_PER_SLIP * delta
	if _mode == 1 or _mode == 2:
		_mode_time_left -= delta
		if _mode_time_left <= 0.0:
			_mode_time_left = 0.0
			_finish_mode()
			return


func _finish_mode() -> void:
	_mode_running = false
	var result := ""
	if _mode == 1:
		result = "SPEED RUN RESULT:  %d runs  -  best %d km/h" % [_mode_runs, int(round(_mode_best))]
	elif _mode == 2:
		result = "DRIFT ATTACK RESULT:  %d pts" % int(_mode_score)
	elif _mode == 3:
		result = "RACE RESULT:  %d laps  -  best lap %.2f s" % [RACE_LAPS, _race_best_lap]
	open_lobby(result)


func current_mode() -> int:
	return _mode


func is_mode_running() -> bool:
	return _mode_running


func get_mode_time_left() -> float:
	return _mode_time_left


## Phone frame-rate guard: lower the 3D resolution when the game cannot hold
## about 50 FPS, and raise it again when the phone keeps up. Desktop is left
## at the exact preset scale.
func _process(delta: float) -> void:
	if _mode_running and not get_tree().paused:
		_tick_mode(delta)
	# Ultra High: subtle velocity-mapped FOV at high speed.
	if Settings.graphics == 4 and camera_rig != null and camera_rig.has_method("set_speed_fov") and car != null:
		camera_rig.set_speed_fov(float(car.speed_kmh))
	# Auto-rollback Ultra High on sustained low FPS / throttling.
	if Settings.graphics == 4 and not get_tree().paused:
		var fps_now := Engine.get_frames_per_second()
		if fps_now > 0.0 and fps_now < 30.0:
			_ultra_high_rollback_timer += delta
		else:
			_ultra_high_rollback_timer = 0.0
		if _ultra_high_rollback_timer >= 5.0:
			_ultra_high_rollback_timer = 0.0
			Settings.set_graphics(2)
			var gm := get_node_or_null("/root/GraphicsManager")
			if gm != null and gm.has_method("apply_tier"):
				gm.apply_tier(2)
			_apply_graphics()
			if hud != null:
				hud.show_toast("Rolled back to HIGH due to performance")
	if not Settings.is_mobile() or get_tree().paused:
		return
	_adapt_timer += delta
	_adapt_frames += 1
	_adapt_cooldown = maxf(_adapt_cooldown - delta, 0.0)
	if _adapt_timer < 1.5:
		return
	var fps: float = float(_adapt_frames) / _adapt_timer
	_adapt_timer = 0.0
	_adapt_frames = 0
	if _adapt_cooldown > 0.0:
		return
	var target := _current_scale
	if fps < 50.0:
		target = maxf(_min_scale, _current_scale - 0.08)
		_adapt_cooldown = 2.5
	elif fps > 59.0 and _current_scale < _preset_scale:
		target = minf(_preset_scale, _current_scale + 0.04)
		_adapt_cooldown = 4.0
	if not is_equal_approx(target, _current_scale):
		_current_scale = target
		var viewport := get_viewport()
		if viewport != null:
			viewport.scaling_3d_scale = _current_scale


## Actual 3D render scale now, including the phone frame-rate guard.
func get_render_scale() -> float:
	return _current_scale


## Reset the car from the HUD button, the Pause menu or the R key.
## Always unpauses the tree first, restores the driving UI and puts the car
## upright above the road with zero speed.
func reset_car() -> void:
	if get_tree().paused:
		get_tree().paused = false
	if pause_menu != null and pause_menu.visible:
		pause_menu.close()
	if hud != null:
		if hud.get("_panel") != null and hud._panel.visible:
			hud.close_garage()
		hud.set_driving_ui_visible(true)
	if car != null:
		car.controls_enabled = true
		if car.has_method("respawn"):
			car.respawn()
	if hud != null:
		hud.show_toast("CAR RESET", 1.4)


func on_reward_applied() -> void:
	if hud != null:
		hud.refresh()


func apply_debug_info() -> void:
	if hud != null:
		hud.set_debug_visible(Settings.debug_info)


## Quality preset from Options: LOW, MID, HIGH or ULTRA. Applies at once.
func _apply_graphics() -> void:
	var preset := clampi(int(Settings.graphics), 0, GRAPHICS_PRESETS.size() - 1)
	var quality: Dictionary = GRAPHICS_PRESETS[preset]
	var mobile := Settings.is_mobile()
	var post_grade: bool = bool(quality.get("post", false)) and not mobile
	_preset_scale = clampf(float(quality.scale), 0.3, 1.0)
	_min_scale = maxf(0.45, _preset_scale * 0.65)
	_current_scale = _preset_scale
	_adapt_timer = 0.0
	_adapt_frames = 0
	_adapt_cooldown = 1.5
	if sun != null:
		if bool(quality.shadows):
			sun.directional_shadow_max_distance = float(quality.shadow_distance)
			sun.shadow_blur = float(quality.shadow_blur)
			var cascades: int = int(quality.get("cascades", 2))
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if cascades >= 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = 0.08
			sun.directional_shadow_split_2 = 0.22
			sun.directional_shadow_split_3 = 0.48
			sun.directional_shadow_blend_splits = true
	if fill_light != null:
		fill_light.visible = bool(quality.fill)
	if environment != null:
		# Fog stays on for every preset; LOW just uses a tight fog that hides
		# the far world and saves fill rate. DayNight blends the fog colour.
		# Rain adds denser fog, and this must hold after a preset change.
		environment.fog_enabled = true
		environment.fog_density = maxf(float(quality.fog), 0.012) if _rain else float(quality.fog)
		environment.adjustment_enabled = not post_grade
		var ultra_high := bool(quality.get("ultra_high", false))
		# Ultra High only: volumetric horizon fog + SSR where supported.
		var forward_plus: bool = RenderingServer.get_current_rendering_method() != "gl_compatibility"
		environment.volumetric_fog_enabled = ultra_high and forward_plus
		environment.ssr_enabled = ultra_high and forward_plus
		# Emissive / HDR bloom through the Environment glow pass (desktop tiers).
		environment.glow_enabled = bool(quality.get("bloom", false)) and not mobile
		if environment.glow_enabled:
			environment.glow_intensity = float(quality.get("glow", 0.6))
			environment.glow_strength = 0.95
			environment.glow_bloom = 0.12
			environment.glow_hdr_threshold = 1.15
			environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	if day_night != null:
		day_night.set_shadow_allowed(bool(quality.shadows))
		day_night.set_base_ambient(float(quality.ambient))
		var clouds := float(quality.get("clouds", 0.0))
		var atmosphere := float(quality.get("atmosphere", 0.8))
		if mobile:
			clouds = 0.0 if preset < 2 else clouds * 0.45
			atmosphere *= 0.75
		day_night.set_sky_extras(clouds, atmosphere)
	WMAT.set_wind_strength(float(quality.get("wind", 1.0)))
	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = _current_scale
		# MSAA stays off on phones: it costs a lot of fill rate on mobile GPUs
		# and some mobile GL drivers fail on 4x MSAA and show a black screen.
		# The phone frame-rate guard changes the resolution instead.
		var msaa: int = int(quality.msaa)
		if Settings.is_mobile():
			msaa = 0
		viewport.msaa_3d = msaa
	if camera_rig != null and camera_rig.has_method("set_view_distance"):
		camera_rig.set_view_distance(float(quality.far))
	if coin_field != null:
		coin_field.set_beams_visible(bool(quality.beams))
	if car != null:
		if car.has_method("set_smoke_quality"):
			car.set_smoke_quality(int(quality.smoke))
		if car.has_method("set_beam_range"):
			car.set_beam_range(float(quality.get("beam_range", 28.0)))
	if traffic != null and traffic.has_method("set_quality"):
		traffic.set_quality(preset)
	if world != null and world.has_method("set_quality"):
		world.set_quality(preset, quality)
	if graphics_extras != null:
		graphics_extras.apply_quality(preset, quality)
	if planar_reflection != null:
		planar_reflection.set_enabled(bool(quality.get("planar", false)) and not mobile)


func _money(value: int) -> String:
	return str(value)


## Build a simple rain particle system (hidden until it rains).
func _build_rain() -> void:
	_rain_particles = CPUParticles3D.new()
	_rain_particles.emitting = false
	_rain_particles.amount = 1200
	_rain_particles.lifetime = 1.6
	_rain_particles.local_coords = false
	_rain_particles.direction = Vector3(0.0, -1.0, 0.0)
	_rain_particles.spread = 8.0
	_rain_particles.initial_velocity_min = 18.0
	_rain_particles.initial_velocity_max = 26.0
	_rain_particles.gravity = Vector3(0.0, -9.8, 0.0)
	_rain_particles.scale_amount_min = 0.02
	_rain_particles.scale_amount_max = 0.04
	_rain_particles.position = Vector3(0.0, 40.0, 0.0)
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.06, 0.35)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.78, 0.95, 0.55)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mesh.material = mat
	_rain_particles.mesh = mesh
	add_child(_rain_particles)


## Connect the race checkpoint areas to the car.
func _wire_race_checkpoints() -> void:
	for entry in world.race_checkpoints:
		var area: Area3D = entry.area
		if area != null:
			area.body_entered.connect(_on_race_checkpoint_entered.bind(int(entry.index)))


func _on_race_checkpoint_entered(body: Node3D, index: int) -> void:
	if body != car:
		return
	if _mode != 3 or not _mode_running:
		return
	if index == _race_checkpoint:
		_race_checkpoint += 1
		if _race_checkpoint >= 4:
			_race_checkpoint = 0
			_race_lap += 1
			var lap_time := (Time.get_ticks_msec() / 1000.0) - _race_lap_start
			if _race_best_lap <= 0.0 or lap_time < _race_best_lap:
				_race_best_lap = lap_time
			_race_lap_start = Time.get_ticks_msec() / 1000.0
			if hud != null:
				hud.show_toast("LAP %d  %.2f s" % [_race_lap, lap_time], 2.0)
			if _race_lap >= RACE_LAPS:
				_finish_mode()


## Toggle rain. Darkens the sky and fog slightly and wets the road (less grip).
func set_rain(on: bool) -> void:
	_rain = on
	Settings.set_rain(on)
	if _rain_particles != null:
		_rain_particles.emitting = on
	# DayNight sets sun and ambient every frame, so rain goes through it.
	if day_night != null and day_night.has_method("set_rain"):
		day_night.set_rain(on)
	if environment != null:
		if on:
			environment.fog_density = maxf(environment.fog_density, 0.012)
		else:
			_apply_graphics()
	if car != null:
		car.rain_wet = on
	WMAT.set_road_wetness(1.0 if on else 0.0)


func is_raining() -> bool:
	return _rain
