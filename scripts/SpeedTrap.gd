extends Node3D
## Speed Trap challenge.
##
## Two invisible gates sit across one straight. The first gate starts the run.
## While the run is active the car's top speed is recorded. The second gate pays
## test cash in tiers, then the trap re-arms.

signal awarded(amount: int, top_kmh: float)

## Tiers are ordered high to low. A stock Sedan can just reach the top tier.
const TIERS := [
	{"min_kmh": 110.0, "cash": 1500},
	{"min_kmh": 90.0, "cash": 1000},
	{"min_kmh": 65.0, "cash": 500},
]

var gate_x := 0.0
var gate_width := 13.0
var entry_z := -16.0
var exit_z := 16.0
var car: Node3D = null

var running := false
var top_kmh := 0.0

var _gates: Array = []


func _ready() -> void:
	_build_gate(entry_z, 0)
	_build_gate(exit_z, 1)
	_build_visuals()


func _process(delta: float) -> void:
	if not running or car == null:
		return
	top_kmh = maxf(top_kmh, car.speed_kmh)
	# Keep the gate glow alive while the run lasts.
	for gate in _gates:
		gate.rotation.y += delta * 0.5


## Text for the HUD. Empty when the trap is idle.
func get_status() -> String:
	if not running:
		return ""
	return "SPEED TRAP   %d km/h" % int(top_kmh)


func _build_gate(z: float, index: int) -> void:
	var area := Area3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(gate_width + 2.0, 6.0, 2.5)
	shape.shape = box
	area.add_child(shape)
	area.position = Vector3(gate_x, 3.0, z)
	area.body_entered.connect(_on_body_entered.bind(index))
	_gates.append(area)
	add_child(area)


func _on_body_entered(body: Node3D, index: int) -> void:
	if car == null or body != car:
		return
	if index == 0 and not running:
		running = true
		top_kmh = 0.0
	elif index == 1 and running:
		_finish()


func _finish() -> void:
	running = false
	var cash := 0
	for tier in TIERS:
		if top_kmh >= float(tier.min_kmh):
			cash = int(tier.cash)
			break
	if cash > 0:
		GameState.add_cash(cash)
	awarded.emit(cash, top_kmh)


func _build_visuals() -> void:
	# Gate posts on both sides of the road, joined by a top bar, so each gate is
	# a clean frame that reads from a long way down the straight.
	var blue := Color(0.25, 0.6, 1.0)
	var white := Color(0.92, 0.96, 1.0)
	for z in [entry_z, exit_z]:
		for side in [-1.0, 1.0]:
			_visual_box(
				Vector3(gate_x + side * (gate_width * 0.5 + 1.0), 2.5, z),
				Vector3(0.4, 5.0, 0.4),
				blue,
				true
			)
		# Crossbar over the road.
		_visual_box(
			Vector3(gate_x, 5.1, z),
			Vector3(gate_width + 2.4, 0.32, 0.5),
			blue,
			true
		)
		# Bright centre lamp on the crossbar.
		_visual_box(
			Vector3(gate_x, 5.1, z - 0.3),
			Vector3(1.1, 0.5, 0.18),
			white,
			true
		)

	# Painted start and finish lines across the road: white on the inside of each
	# gate, so the speed run has a clear start and end.
	for z in [entry_z, exit_z]:
		_visual_box(
			Vector3(gate_x, 0.115, z),
			Vector3(gate_width - 0.4, 0.02, 0.55),
			white,
			false
		)

	var label := Label3D.new()
	label.text = "SPEED TRAP"
	label.font_size = 96
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.55, 0.8, 1.0)
	label.position = Vector3(gate_x, 6.0, entry_z)
	add_child(label)


func _visual_box(pos: Vector3, size: Vector3, colour: Color, emissive: bool) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	if emissive:
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = 1.2
	mesh_instance.material_override = material
	mesh_instance.position = pos
	add_child(mesh_instance)
	return mesh_instance
