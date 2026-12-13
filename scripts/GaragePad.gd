extends Area3D
## Garage / Shop trigger pad.
##
## Drive onto the pad to open the buy & upgrade menu. The pad re-arms after the
## car leaves, so it does not spam the menu.

signal activated

const PAD_SIZE := Vector3(14.0, 1.2, 14.0)

var car: Node3D = null
var _armed := true


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = PAD_SIZE
	shape.shape = box
	shape.position.y = 0.6
	add_child(shape)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	_build_visuals()


func _on_body_entered(body: Node3D) -> void:
	if car == null or body != car or not _armed:
		return
	_armed = false
	activated.emit()


func _on_body_exited(body: Node3D) -> void:
	if car != null and body == car:
		_armed = true


func _build_visuals() -> void:
	# Flat glowing tile.
	var tile := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(PAD_SIZE.x, 0.08, PAD_SIZE.z)
	tile.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.9, 0.55)
	material.emission_enabled = true
	material.emission = Color(0.2, 0.9, 0.55)
	material.emission_energy_multiplier = 0.8
	tile.material_override = material
	tile.position.y = 0.06
	add_child(tile)

	# Four corner posts so the pad is easy to find.
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var post_mesh := BoxMesh.new()
			post_mesh.size = Vector3(0.3, 3.0, 0.3)
			post.mesh = post_mesh
			var post_material := StandardMaterial3D.new()
			post_material.albedo_color = Color(0.2, 0.9, 0.55)
			post_material.emission_enabled = true
			post_material.emission = Color(0.2, 0.9, 0.55)
			post_material.emission_energy_multiplier = 1.2
			post.material_override = post_material
			post.position = Vector3(x * PAD_SIZE.x * 0.5, 1.5, z * PAD_SIZE.z * 0.5)
			add_child(post)

	var label := Label3D.new()
	label.text = "GARAGE / SHOP"
	label.font_size = 96
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.5, 1.0, 0.7)
	label.position = Vector3(0.0, 4.0, 0.0)
	add_child(label)
