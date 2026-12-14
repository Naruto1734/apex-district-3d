extends Area3D
## Drift Zone challenge.
##
## While the car is inside the zone and sliding with throttle or handbrake, drift
## points build up from sideways speed. Leaving the zone turns the points into
## test cash. Points are temporary: they only exist inside the zone.

signal awarded(amount: int, points: float)

const POINTS_PER_SLIP := 12.0   # points per (m/s of sideways speed) per second
const CASH_PER_POINT := 2.0

var zone_size := Vector3(44.0, 12.0, 34.0)
var car: Node3D = null

var inside := false
var points := 0.0


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = zone_size
	shape.shape = box
	shape.position.y = zone_size.y * 0.5
	add_child(shape)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_build_visuals()


## A flat glowing patch so the player can see the zone from the road.
func _build_visuals() -> void:
	var patch := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(zone_size.x, 0.05, zone_size.z)
	patch.mesh = mesh
	var material := StandardMaterial3D.new()
	# A light orange tint, not a solid slab: the road under it must still read.
	material.albedo_color = Color(1.0, 0.58, 0.12, 0.10)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color(1.0, 0.52, 0.10)
	material.emission_energy_multiplier = 0.22
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	patch.material_override = material
	patch.position.y = 0.06
	add_child(patch)

	# Bright border bars: the zone edge is clear even on a dark phone screen.
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color(1.0, 0.62, 0.15)
	edge.emission_enabled = true
	edge.emission = Color(1.0, 0.55, 0.1)
	edge.emission_energy_multiplier = 0.75
	for side in [-1.0, 1.0]:
		var bar_x := MeshInstance3D.new()
		var mesh_x := BoxMesh.new()
		mesh_x.size = Vector3(zone_size.x, 0.06, 0.5)
		bar_x.mesh = mesh_x
		bar_x.material_override = edge
		bar_x.position = Vector3(0.0, 0.08, side * zone_size.z * 0.5)
		add_child(bar_x)

		var bar_z := MeshInstance3D.new()
		var mesh_z := BoxMesh.new()
		mesh_z.size = Vector3(0.5, 0.06, zone_size.z)
		bar_z.mesh = mesh_z
		bar_z.material_override = edge
		bar_z.position = Vector3(side * zone_size.x * 0.5, 0.08, 0.0)
		add_child(bar_z)

	var label := Label3D.new()
	label.text = "DRIFT ZONE"
	label.font_size = 96
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 0.75, 0.35)
	label.position = Vector3(0.0, 5.0, 0.0)
	add_child(label)


func _process(delta: float) -> void:
	if not inside or car == null:
		return
	# Drift points need a slide plus throttle or handbrake.
	var driving_input := Controls.throttle > 0.0 or Controls.handbrake
	if car.is_drifting and driving_input:
		points += car.slip_speed * POINTS_PER_SLIP * delta


## Text for the HUD. Empty when the car is outside.
func get_status() -> String:
	if not inside:
		return ""
	return "DRIFT ZONE   %d pts" % int(points)


func _on_body_entered(body: Node3D) -> void:
	if car == null or body != car:
		return
	inside = true
	points = 0.0


func _on_body_exited(body: Node3D) -> void:
	if car == null or body != car:
		return
	inside = false
	var earned := points
	var cash := int(earned * CASH_PER_POINT)
	points = 0.0
	if cash > 0:
		GameState.add_cash(cash)
		awarded.emit(cash, earned)
