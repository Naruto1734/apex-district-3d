extends Area3D
## One coin pickup.
##
## The car drives through it, gets cash, and the coin comes back after a short
## wait so the player always has something to collect.

signal collected(value: int)

const VALUE := 25
const RESPAWN_SECONDS := 6.0

var car: Node3D = null

var _pivot: Node3D
var _beam: MeshInstance3D
var _shape: CollisionShape3D
var _wait := 0.0
var _bob := 0.0
var _ready_to_take := true


func _ready() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = 1.8
	_shape = CollisionShape3D.new()
	_shape.shape = sphere
	_shape.position.y = 1.0
	add_child(_shape)

	body_entered.connect(_on_body_entered)
	_build_visual()
	# Each coin starts its bob at a different point, so a row of coins moves in
	# a wave instead of all at once.
	_bob = randf() * TAU


func _build_visual() -> void:
	_pivot = Node3D.new()
	_pivot.position.y = 1.0
	add_child(_pivot)

	# The coin itself: a thick gold disc with a raised rim.
	var coin := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.7
	mesh.bottom_radius = 0.7
	mesh.height = 0.16
	mesh.radial_segments = 20
	coin.mesh = mesh
	# Stand the disc up on its edge, so the spin is visible.
	coin.rotation.z = PI * 0.5
	coin.material_override = _money_material()
	_pivot.add_child(coin)

	var rim := MeshInstance3D.new()
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.60
	rim_mesh.outer_radius = 0.72
	rim_mesh.rings = 20
	rim_mesh.ring_segments = 6
	rim.mesh = rim_mesh
	rim.rotation.z = PI * 0.5
	rim.material_override = _rim_material()
	_pivot.add_child(rim)

	# A soft glow ring on the ground, plus a thin light column, so a coin is easy
	# to spot from the far side of the lot. Both are unshaded and cheap.
	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 1.25
	ring_mesh.bottom_radius = 1.25
	ring_mesh.height = 0.04
	ring_mesh.radial_segments = 20
	ring.mesh = ring_mesh
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.84, 0.25, 0.30)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = ring_mat
	ring.position.y = -0.94
	add_child(ring)

	var beam := MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.22
	beam_mesh.bottom_radius = 0.55
	beam_mesh.height = 4.2
	beam_mesh.radial_segments = 8
	beam.mesh = beam_mesh
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(1.0, 0.80, 0.25, 0.16)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = beam_mat
	beam.position.y = 1.2
	add_child(beam)
	_beam = beam


## The light column is the first thing the Low graphics preset turns off.
func set_beam_visible(on: bool) -> void:
	if _beam != null:
		_beam.visible = on


func _money_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.80, 0.18)
	material.metallic = 0.90
	material.roughness = 0.22
	material.emission_enabled = true
	material.emission = Color(1.0, 0.72, 0.12)
	material.emission_energy_multiplier = 0.9
	return material


func _rim_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.94, 0.62)
	material.metallic = 1.0
	material.roughness = 0.12
	return material


func _process(delta: float) -> void:
	if not _ready_to_take:
		_wait -= delta
		if _wait <= 0.0:
			_restore()
			return
	# Bob and spin. The rise is small, so the pickup still feels reachable.
	_bob += delta
	_pivot.rotate_y(delta * 2.4)
	_pivot.position.y = 1.0 + sin(_bob * 1.6) * 0.16


func _on_body_entered(body: Node3D) -> void:
	if not _ready_to_take or car == null or body != car:
		return
	_ready_to_take = false
	visible = false
	# Keep the hidden coin cheap while it waits to come back.
	_wait = RESPAWN_SECONDS
	collected.emit(VALUE)


func _restore() -> void:
	_ready_to_take = true
	visible = true
