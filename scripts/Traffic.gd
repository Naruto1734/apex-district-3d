extends Node3D
## Lightweight NPC traffic.
##
## A small pool of kinematic cars follows lane loops (city loop, highway, the two
## avenues and the drift park ring). Cars spawn on a lane near the player and
## despawn when they get too far, so the CPU and RAM cost stays low on phones.
## The pool size is fixed; graphics presets only change how many are active.

const MAX_POOL := 10
const CAR_COLORS: Array[Color] = [
	Color(0.80, 0.82, 0.86),
	Color(0.16, 0.20, 0.28),
	Color(0.72, 0.14, 0.12),
	Color(0.14, 0.36, 0.66),
	Color(0.86, 0.72, 0.16),
	Color(0.30, 0.42, 0.36),
	Color(0.46, 0.47, 0.50),
	Color(0.60, 0.30, 0.10),
]

const TEX = preload("res://scripts/TextureLibrary.gd")

var player: Node3D = null
var lanes: Array = []          # [{points: PackedVector2Array, speed, kind}]
var max_active := 4
var despawn_distance := 260.0
var spawn_min := 45.0
var spawn_max := 200.0

var _pool: Array = []          # [{body, lane, dist, cruise, active}]
var _rng := RandomNumberGenerator.new()
var _lanes_built := false


func _ready() -> void:
	_rng.seed = 7731
	_build_lanes()
	_build_pool()


## Pre-compute segment lengths for every lane so sampling is cheap.
func _build_lanes() -> void:
	for lane in lanes:
		var pts: PackedVector2Array = lane.points
		var lengths := PackedFloat32Array()
		var total := 0.0
		var count := pts.size()
		for i in count:
			var d: float = pts[i].distance_to(pts[(i + 1) % count])
			lengths.append(d)
			total += d
		lane["lengths"] = lengths
		lane["total"] = total
	_lanes_built = true


## Graphics preset hook: how many NPC cars stay active.
func set_quality(preset: int) -> void:
	match preset:
		0:
			max_active = 2
			despawn_distance = 160.0
		1:
			max_active = 4
			despawn_distance = 260.0
		2:
			max_active = 7
			despawn_distance = 380.0
		_:
			max_active = 10
			despawn_distance = 500.0
	max_active = mini(max_active, MAX_POOL)
	spawn_max = despawn_distance * 0.78


func active_count() -> int:
	var count := 0
	for item in _pool:
		if bool(item.active):
			count += 1
	return count


## Point and direction on a lane at `distance` metres (wraps round the loop).
func _sample(lane: Dictionary, distance: float) -> Dictionary:
	var pts: PackedVector2Array = lane.points
	var lengths: PackedFloat32Array = lane.lengths
	var total: float = lane.total
	if total <= 0.01 or pts.size() < 2:
		return {"pos": Vector2.ZERO, "dir": Vector2.RIGHT}
	var d := fposmod(distance, total)
	var index := 0
	var count := pts.size()
	while index < count and d > lengths[index]:
		d -= lengths[index]
		index += 1
	index = mini(index, count - 1)
	var a: Vector2 = pts[index]
	var b: Vector2 = pts[(index + 1) % count]
	var segment: float = maxf(lengths[index], 0.001)
	return {"pos": a.lerp(b, clampf(d / segment, 0.0, 1.0)), "dir": (b - a).normalized()}


func _build_pool() -> void:
	for i in MAX_POOL:
		var body := CharacterBody3D.new()
		body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
		body.collision_layer = 0
		body.collision_mask = 1
		body.visible = false
		body.position = Vector3(0.0, -50.0, 0.0)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.9, 1.3, 4.2)
		shape.shape = box
		shape.position.y = 0.65
		body.add_child(shape)
		_build_car_visual(body, i)
		add_child(body)
		_pool.append({"body": body, "lane": 0, "dist": 0.0, "cruise": 11.0, "active": false})


## Cheap shared-style NPC car: textured body, dark glass cabin, two wheel
## blocks and lamp strips. About six small meshes, all from shared textures.
func _build_car_visual(body: CharacterBody3D, index: int) -> void:
	var colour: Color = CAR_COLORS[index % CAR_COLORS.size()]
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.albedo_texture = TEX.car_panels()
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	paint.roughness = 0.35
	paint.metallic = 0.45

	var chassis := MeshInstance3D.new()
	var chassis_mesh := BoxMesh.new()
	chassis_mesh.size = Vector3(1.9, 0.72, 4.2)
	chassis.mesh = chassis_mesh
	chassis.material_override = paint
	chassis.position.y = 0.62
	body.add_child(chassis)

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.42, 0.50, 0.62)
	glass.albedo_texture = TEX.car_glass()
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	glass.roughness = 0.2
	glass.metallic = 0.4
	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.55, 0.52, 1.95)
	cabin.mesh = cabin_mesh
	cabin.material_override = glass
	cabin.position = Vector3(0.0, 1.18, 0.12)
	body.add_child(cabin)

	# Wheels as two dark axle blocks: cheap and readable from the chase camera.
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.07, 0.07, 0.08)
	rubber.roughness = 0.9
	for z in [-1.32, 1.34]:
		var axle := MeshInstance3D.new()
		var axle_mesh := BoxMesh.new()
		axle_mesh.size = Vector3(1.94, 0.62, 0.62)
		axle.mesh = axle_mesh
		axle.material_override = rubber
		axle.position = Vector3(0.0, 0.32, z)
		body.add_child(axle)

	# Front lamps (white) and rear lamps (red) show which way the car faces.
	var lamp_front := StandardMaterial3D.new()
	lamp_front.albedo_color = Color(1.0, 0.96, 0.80)
	lamp_front.emission_enabled = true
	lamp_front.emission = Color(1.0, 0.94, 0.75)
	lamp_front.emission_energy_multiplier = 1.4
	var front := MeshInstance3D.new()
	var front_mesh := BoxMesh.new()
	front_mesh.size = Vector3(1.30, 0.12, 0.06)
	front.mesh = front_mesh
	front.material_override = lamp_front
	front.position = Vector3(0.0, 0.66, -2.11)
	body.add_child(front)

	var lamp_rear := StandardMaterial3D.new()
	lamp_rear.albedo_color = Color(0.55, 0.06, 0.05)
	lamp_rear.emission_enabled = true
	lamp_rear.emission = Color(1.0, 0.12, 0.08)
	lamp_rear.emission_energy_multiplier = 0.8
	var rear := MeshInstance3D.new()
	var rear_mesh := BoxMesh.new()
	rear_mesh.size = Vector3(1.36, 0.12, 0.06)
	rear.mesh = rear_mesh
	rear.material_override = lamp_rear
	rear.position = Vector3(0.0, 0.68, 2.11)
	body.add_child(rear)


func _physics_process(delta: float) -> void:
	if not _lanes_built or player == null or lanes.is_empty():
		return
	var player_pos: Vector3 = player.global_position
	var player_xz := Vector2(player_pos.x, player_pos.z)
	var active := 0

	# Drop cars that are over the preset limit or too far from the player.
	for i in _pool.size():
		var item: Dictionary = _pool[i]
		if not bool(item.active):
			continue
		var body: CharacterBody3D = item.body
		var dx: float = body.global_position.x - player_pos.x
		var dz: float = body.global_position.z - player_pos.z
		if i >= max_active or dx * dx + dz * dz > despawn_distance * despawn_distance:
			_deactivate(item)
			continue
		active += 1

	# Fill empty slots with cars placed on a lane near the player.
	var index := 0
	while active < max_active and index < _pool.size():
		var item: Dictionary = _pool[index]
		index += 1
		if bool(item.active):
			continue
		if _activate(item, player_xz):
			active += 1

	for item in _pool:
		if bool(item.active):
			_drive(item, delta)


func _activate(item: Dictionary, player_xz: Vector2) -> bool:
	var choices: Array = []
	for lane_index in lanes.size():
		var lane: Dictionary = lanes[lane_index]
		for trial in 10:
			var d: float = _rng.randf() * float(lane.total)
			var point: Vector2 = _sample(lane, d).pos
			var distance: float = point.distance_to(player_xz)
			if distance < spawn_min or distance > spawn_max:
				continue
			if _too_close(point, 12.0):
				continue
			choices.append({"lane": lane_index, "dist": d})
			break
	if choices.is_empty():
		return false

	var pick: Dictionary = choices[_rng.randi_range(0, choices.size() - 1)]
	var lane_data: Dictionary = lanes[int(pick.lane)]
	var sample: Dictionary = _sample(lane_data, float(pick.dist))
	var body: CharacterBody3D = item.body
	var point: Vector2 = sample.pos
	var dir: Vector2 = sample.dir
	body.global_position = Vector3(point.x, 0.0, point.y)
	body.rotation.y = atan2(-dir.x, -dir.y)
	body.velocity = Vector3.ZERO
	body.visible = true
	body.collision_layer = 1
	body.collision_mask = 1
	item.lane = int(pick.lane)
	item.dist = float(pick.dist)
	item.cruise = float(lane_data.speed) * _rng.randf_range(0.82, 1.12)
	item.active = true
	return true


func _too_close(point: Vector2, radius: float) -> bool:
	for item in _pool:
		if not bool(item.active):
			continue
		var body: CharacterBody3D = item.body
		if Vector2(body.global_position.x, body.global_position.z).distance_to(point) < radius:
			return true
	return false


func _deactivate(item: Dictionary) -> void:
	item.active = false
	var body: CharacterBody3D = item.body
	if body != null:
		body.visible = false
		body.velocity = Vector3.ZERO
		# A hidden car must not block the player.
		body.collision_layer = 0
		body.collision_mask = 0


func _drive(item: Dictionary, delta: float) -> void:
	var body: CharacterBody3D = item.body
	var lane: Dictionary = lanes[int(item.lane)]
	var total: float = lane.total
	var speed: float = float(item.cruise)
	var forward: Vector3 = -body.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()

	# Look ahead: stop and wait if a car or the player is in the way, so a
	# stopped player is never bumped by traffic.
	var space := get_world_3d().direct_space_state
	if space != null:
		var from: Vector3 = body.global_position + Vector3(0.0, 0.7, 0.0) + forward * 2.6
		var to: Vector3 = from + forward * 8.5
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, [body.get_rid()])
		if not space.intersect_ray(query).is_empty():
			speed = 0.0

	# Steer toward a point a little further along the lane.
	var ahead: Dictionary = _sample(lane, float(item.dist) + 6.0)
	var to_dir: Vector2 = ahead.pos - Vector2(body.global_position.x, body.global_position.z)
	if to_dir.length() > 0.2:
		to_dir = to_dir.normalized()
		var target_yaw := atan2(-to_dir.x, -to_dir.y)
		body.rotation.y = lerp_angle(body.rotation.y, target_yaw, clampf(6.0 * delta, 0.0, 1.0))

	var before := body.global_position
	body.velocity = forward * speed
	body.move_and_slide()
	# Lane progress only advances by the distance actually driven, so a blocked
	# car waits instead of sliding off its lane.
	var moved := Vector2(body.global_position.x - before.x, body.global_position.z - before.z).length()
	item.dist = fposmod(float(item.dist) + moved, total)
