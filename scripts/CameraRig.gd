extends Node3D
## Chase camera. Pulls back and up a little as the car goes faster.

var target: Node3D
var camera: Camera3D

const BASE_DISTANCE := 7.0
const MAX_PULL := 3.5       # extra distance at top speed
const HEIGHT := 2.7
const LOOK_AHEAD := 4.0


func _ready() -> void:
	# The rig owns the camera, so the camera stays centred on the rig.
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.5
	camera.far = 300.0
	camera.current = true
	add_child(camera)


## Graphics preset hook: how far the camera can see.
func set_view_distance(far_distance: float) -> void:
	if camera != null:
		camera.far = clampf(far_distance, 120.0, 2500.0)


func _physics_process(delta: float) -> void:
	if target == null:
		return

	var car_basis := target.global_transform.basis
	var forward := -car_basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		return
	forward = forward.normalized()

	# 0 at rest, 1 near top speed. The car exposes speed_kmh.
	var speed_factor: float = clampf(float(target.get("speed_kmh")) / 140.0, 0.0, 1.0)
	var distance: float = BASE_DISTANCE + MAX_PULL * speed_factor
	var height: float = HEIGHT + 0.5 * speed_factor

	var goal: Vector3 = target.global_position - forward * distance + Vector3.UP * height
	var smoothing: float = 1.0 - exp(-8.0 * delta)
	global_position = global_position.lerp(goal, smoothing)

	var look_at_point: Vector3 = target.global_position + forward * LOOK_AHEAD + Vector3.UP * 1.0
	look_at(look_at_point, Vector3.UP)
