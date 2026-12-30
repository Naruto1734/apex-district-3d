extends Node3D
## Camera controller with four modes: CHASE, SEAT, RIGHT and LEFT.
##
## Each mode has a Marker3D anchor attached to the car. The camera smoothly
## moves to the active anchor and smooths its look point, so switching modes
## never snaps. Exterior modes clamp against walls with a short raycast, and
## Seat mode hides the cabin box that would block the view.

signal mode_changed(mode: int)

enum Mode { CHASE, SEAT, RIGHT, LEFT }
const MODE_NAMES: Array = ["CHASE", "SEAT", "RIGHT", "LEFT"]
const ANCHOR_NAMES: Array = ["CamChase", "CamSeat", "CamRight", "CamLeft"]

var target: Node3D
var camera: Camera3D
var mode: int = Mode.CHASE

var _anchors: Array = []
var _anchors_ready := false
var _initialized := false
var _look_point := Vector3.ZERO
var _fov := 70.0
var _base_fov := 70.0
var _roll := 0.0
var _clear_from := Vector3.ZERO


func _ready() -> void:
	# The rig owns the camera, so the camera stays centred on the rig.
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.15
	camera.far = 300.0
	camera.current = true
	add_child(camera)
	mode = clampi(int(Settings.camera_mode), 0, MODE_NAMES.size() - 1)


## Graphics preset hook: how far the camera can see.
func set_view_distance(far_distance: float) -> void:
	if camera != null:
		camera.far = clampf(far_distance, 120.0, 2500.0)

## Ultra High: subtle velocity-mapped FOV at high speed.
func set_speed_fov(speed_kmh: float) -> void:
	if camera == null:
		return
	var target_fov := _base_fov + clampf((speed_kmh - 80.0) * 0.08, 0.0, 8.0)
	camera.fov = lerpf(camera.fov, target_fov, 0.05)


func mode_name() -> String:
	return String(MODE_NAMES[clampi(mode, 0, MODE_NAMES.size() - 1)])


## Cycle CHASE -> SEAT -> RIGHT -> LEFT -> CHASE. Returns the new mode.
func cycle_mode() -> int:
	set_mode((mode + 1) % MODE_NAMES.size())
	return mode


func set_mode(new_mode: int) -> void:
	mode = clampi(new_mode, 0, MODE_NAMES.size() - 1)
	Settings.set_camera_mode(mode)
	_apply_cabin()
	mode_changed.emit(mode)


func _apply_cabin() -> void:
	if target != null and target.has_method("set_cabin_hidden"):
		target.set_cabin_hidden(mode == Mode.SEAT)


## Create the four Marker3D anchors as children of the car once.
func _ensure_anchors() -> void:
	if _anchors_ready or target == null:
		return
	_anchors.clear()
	for anchor_name in ANCHOR_NAMES:
		var marker := Marker3D.new()
		marker.name = anchor_name
		target.add_child(marker)
		_anchors.append(marker)
	_anchors_ready = true
	_apply_cabin()


func _physics_process(delta: float) -> void:
	if target == null:
		return
	_ensure_anchors()
	if _anchors.size() < 4:
		return

	var car_basis: Basis = target.global_transform.basis
	var car_pos: Vector3 = target.global_position
	var forward := -car_basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		return
	forward = forward.normalized()
	var right := car_basis.x
	right.y = 0.0
	if right.length() < 0.01:
		right = forward.cross(Vector3.UP)
	right = right.normalized()
	var up := Vector3.UP

	# 0 at rest, 1 near top speed. The car exposes speed_kmh.
	var speed_factor: float = clampf(float(target.get("speed_kmh")) / 140.0, 0.0, 1.0)
	var stats: Dictionary = {}
	var stats_value = target.get("stats")
	if typeof(stats_value) == TYPE_DICTIONARY:
		stats = stats_value
	var body_size: Vector3 = stats.get("body_size", Vector3(1.9, 0.85, 4.2))
	var cabin_z: float = float(stats.get("cabin_z", -0.15))
	var cabin_size: Vector3 = stats.get("cabin_size", Vector3(1.5, 0.5, 1.9))
	var body_top: float = 0.30 + body_size.y * 0.5
	var steer: float = Controls.steer if bool(target.get("controls_enabled")) else 0.0
	var brake: float = Controls.brake if bool(target.get("controls_enabled")) else 0.0

	# --- Desired anchor positions, look points and FOV per mode ---
	var chase_pos: Vector3 = car_pos - forward * (7.0 + 3.5 * speed_factor) + up * (2.7 + 0.5 * speed_factor)
	var chase_look: Vector3 = car_pos + forward * 4.0 + up * 1.0

	# Driver eye at the windshield base, high enough to see over the hood.
	var eye_local := Vector3(-0.30, body_top + 0.55, cabin_z - cabin_size.z * 0.30)
	var seat_pos: Vector3 = car_pos + car_basis * eye_local
	var seat_look: Vector3 = seat_pos + (-car_basis.z) * 16.0 + car_basis.y * (-0.35)
	seat_look += car_basis.x * (steer * 1.6)
	if brake > 0.5:
		seat_look += car_basis.y * (-0.4)

	var side_dist: float = 6.8 + 1.0 * speed_factor
	var right_pos: Vector3 = car_pos + right * side_dist - forward * 1.4 + up * (1.9 + 0.2 * speed_factor)
	var left_pos: Vector3 = car_pos - right * side_dist - forward * 1.4 + up * (1.9 + 0.2 * speed_factor)
	var side_look: Vector3 = car_pos + forward * 1.2 + up * 0.9

	var desired := chase_pos
	var look := chase_look
	var fov_goal := 70.0 + 8.0 * speed_factor
	match mode:
		Mode.SEAT:
			desired = seat_pos
			look = seat_look
			fov_goal = 76.0 + 8.0 * speed_factor
		Mode.RIGHT:
			desired = right_pos
			look = side_look
			fov_goal = 64.0 + 6.0 * speed_factor
		Mode.LEFT:
			desired = left_pos
			look = side_look
			fov_goal = 64.0 + 6.0 * speed_factor

	# Nitro widens the view a little for a stronger sense of speed.
	var nitro_on: bool = bool(target.get("nitro_boosting"))
	if nitro_on:
		fov_goal += 5.0

	# Update the Marker3D anchors attached to the car.
	var positions: Array = [chase_pos, seat_pos, right_pos, left_pos]
	for i in _anchors.size():
		(_anchors[i] as Marker3D).global_position = positions[i]

	# Every camera clamps against buildings and walls, so the lens never sits
	# inside a building. Seat mode uses a smaller clearance because the eye
	# sits close to the car body.
	_clear_from = car_pos + up * 1.3
	desired = _clear_point(_clear_from, desired)

	# Smooth move and look point, faster in Seat mode.
	var smoothing: float = 1.0 - exp(-(12.0 if mode == Mode.SEAT else (8.0 if mode == Mode.CHASE else 7.0)) * delta)
	if not _initialized:
		global_position = desired
		_look_point = look
		_fov = fov_goal
		_initialized = true
	else:
		global_position = global_position.lerp(desired, smoothing)
		_look_point = _look_point.lerp(look, smoothing)
	# Final wall clamp on the smoothed position so the lens never clips inside.
	global_position = _clear_point(_clear_from, global_position)

	if global_position.distance_to(_look_point) > 0.05:
		look_at(_look_point, Vector3.UP)

	# Speed-based FOV pull-back.
	_fov = lerpf(_fov, fov_goal, 1.0 - exp(-5.0 * delta))
	if camera != null:
		camera.fov = _fov
		# Slight body lean in Seat mode: roll with steering and nose dip on brake.
		var roll_goal: float = (-steer * 0.028 - (0.015 if brake > 0.5 else 0.0)) if mode == Mode.SEAT else 0.0
		_roll = lerpf(_roll, roll_goal, 1.0 - exp(-6.0 * delta))
		camera.rotation.z = _roll
		# Subtle speed / nitro camera shake (local offset, so the rig stays
		# clean and the shake never feeds back into the smoothing).
		var tt := float(Time.get_ticks_msec()) * 0.001
		var amp: float = (0.006 + 0.022 * speed_factor) * (1.7 if nitro_on else 1.0)
		if mode == Mode.SEAT:
			amp *= 0.55
		var shake := Vector3(sin(tt * 37.0), sin(tt * 43.0 + 1.3) * 0.6, sin(tt * 31.0 + 2.1)) * amp * (0.35 + 0.65 * speed_factor)
		camera.position = shake


## Shorten the camera path if a wall, building or crate is between the car
## and the wanted camera point. A sphere sweep keeps the lens clear of
## corners and never lets the camera end up past a wall. Returns the safe
## point.
func _clear_point(from: Vector3, to: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null:
		return to
	var motion := to - from
	var length := motion.length()
	if length < 0.04:
		return to
	var exclude: Array = []
	if target is PhysicsBody3D:
		exclude.append((target as PhysicsBody3D).get_rid())
	var sphere := SphereShape3D.new()
	sphere.radius = 0.10 if mode == Mode.SEAT else 0.30
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.transform = Transform3D(Basis(), from)
	params.motion = motion
	params.collision_mask = 1
	params.collide_with_bodies = true
	params.collide_with_areas = false
	params.exclude = exclude
	var result := space.cast_motion(params)
	if result.size() == 2 and float(result[0]) < 1.0:
		# result[0] is the safe fraction: stop just before the first touch.
		var safe_distance: float = maxf(length * float(result[0]) - 0.04, 0.0)
		return from + motion.normalized() * safe_distance
	return to
