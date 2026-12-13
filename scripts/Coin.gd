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
var _shape: CollisionShape3D
var _wait := 0.0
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


func _build_visual() -> void:
	_pivot = Node3D.new()
	_pivot.position.y = 1.0
	add_child(_pivot)

	var coin := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.7
	mesh.bottom_radius = 0.7
	mesh.height = 0.14
	mesh.radial_segments = 16
	coin.mesh = mesh
	# Stand the disc up on its edge, so the spin is visible.
	coin.rotation.z = PI * 0.5
	coin.material_override = _money_material()
	_pivot.add_child(coin)

	# A soft glow ring under the coin makes it easy to spot from the car.
	var ring := MeshInstance3D.new()
	var ring_mesh := BoxMesh.new()
	ring_mesh.size = Vector3(2.0, 0.04, 2.0)
	ring.mesh = ring_mesh
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.85, 0.25, 0.25)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.8, 0.2)
	ring_mat.emission_energy_multiplier = 0.5
	ring.material_override = ring_mat
	ring.position.y = -0.9
	add_child(ring)


func _money_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.82, 0.2)
	material.metallic = 0.85
	material.roughness = 0.25
	material.emission_enabled = true
	material.emission = Color(1.0, 0.75, 0.15)
	material.emission_energy_multiplier = 0.8
	return material


func _process(delta: float) -> void:
	if not _ready_to_take:
		_wait -= delta
		if _wait <= 0.0:
			_restore()
			return
	# Bob and spin.
	_pivot.rotate_y(delta * 2.2)


func _on_body_entered(body: Node3D) -> void:
	if not _ready_to_take or car == null or body != car:
		return
	_ready_to_take = false
	visible = false
	_wait = RESPAWN_SECONDS
	collected.emit(VALUE)


func _restore() -> void:
	_ready_to_take = true
	visible = true
