extends Node3D
## Places every coin pickup and pays cash for each one it receives.
##
## All coin visuals (gold disc, rim, glow ring, light column) are four
## MultiMeshes, so the 27 coins cost four draw calls. The Coin nodes only
## keep the pickup areas and respawn timers.

signal coin_collected(value: int)

var car: Node3D = null
var spots: Array = []

var _coins: Array = []
var _positions: Array = []
var _phases: Array = []
var _shown: Array = []
var _coin_mm: MultiMeshInstance3D
var _rim_mm: MultiMeshInstance3D
var _ring_mm: MultiMeshInstance3D
var _beam_mm: MultiMeshInstance3D
var _time := 0.0
var _spin := 0.0
var _beams_visible := true


func _ready() -> void:
	for spot in spots:
		var coin := preload("res://scripts/Coin.gd").new()
		coin.position = spot
		coin.car = car
		add_child(coin)
		coin.collected.connect(_on_collected)
		_coins.append(coin)
		_positions.append(spot)
		_phases.append(coin.phase)
		_shown.append(false)
	_build_visuals()
	if _coin_mm != null:
		_update_visuals()


func _build_visuals() -> void:
	var count := _positions.size()
	if count == 0:
		return

	# The coin itself: a thick gold disc with a raised rim.
	var coin_mesh := CylinderMesh.new()
	coin_mesh.top_radius = 0.7
	coin_mesh.bottom_radius = 0.7
	coin_mesh.height = 0.16
	coin_mesh.radial_segments = 20
	var money_mat := StandardMaterial3D.new()
	money_mat.albedo_color = Color(1.0, 0.80, 0.18)
	money_mat.metallic = 0.90
	money_mat.roughness = 0.22
	money_mat.emission_enabled = true
	money_mat.emission = Color(1.0, 0.72, 0.12)
	money_mat.emission_energy_multiplier = 0.9
	_coin_mm = _make_multimesh(coin_mesh, money_mat, count, "CoinDiscs")

	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = 0.60
	rim_mesh.outer_radius = 0.72
	rim_mesh.rings = 20
	rim_mesh.ring_segments = 6
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(1.0, 0.94, 0.62)
	rim_mat.metallic = 1.0
	rim_mat.roughness = 0.12
	_rim_mm = _make_multimesh(rim_mesh, rim_mat, count, "CoinRims")

	# A soft glow ring on the ground, plus a thin light column.
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 1.25
	ring_mesh.bottom_radius = 1.25
	ring_mesh.height = 0.04
	ring_mesh.radial_segments = 20
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1.0, 0.84, 0.25, 0.30)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mm = _make_multimesh(ring_mesh, ring_mat, count, "CoinGlowRings")

	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.22
	beam_mesh.bottom_radius = 0.55
	beam_mesh.height = 4.2
	beam_mesh.radial_segments = 8
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.albedo_color = Color(1.0, 0.80, 0.25, 0.16)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mm = _make_multimesh(beam_mesh, beam_mat, count, "CoinLightColumns")
	_beam_mm.visible = _beams_visible


func _make_multimesh(mesh: Mesh, material: Material, count: int, node_name: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _process(delta: float) -> void:
	if _coin_mm == null:
		return
	_time += delta
	_spin += delta * 2.4
	_update_visuals()


## Bob and spin the visible coins. A collected coin is moved far below the
## ground, so it stays hidden until it comes back.
func _update_visuals() -> void:
	var coin_turn := Basis(Vector3.BACK, PI * 0.5)
	for i in _coins.size():
		var coin = _coins[i]
		var on: bool = coin.is_available()
		var p: Vector3 = _positions[i]
		if on != bool(_shown[i]):
			_shown[i] = on
			if on:
				_ring_mm.multimesh.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0.0, 0.26, 0.0)))
				_beam_mm.multimesh.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0.0, 1.4, 0.0)))
			else:
				var hidden := Transform3D(Basis(), p + Vector3(0.0, -500.0, 0.0))
				_coin_mm.multimesh.set_instance_transform(i, hidden)
				_rim_mm.multimesh.set_instance_transform(i, hidden)
				_ring_mm.multimesh.set_instance_transform(i, hidden)
				_beam_mm.multimesh.set_instance_transform(i, hidden)
				continue
		if not on:
			continue
		var phase: float = float(_phases[i])
		var bob: float = sin((_time + phase) * 1.6) * 0.16
		var spin := Basis(Vector3.UP, _spin + phase)
		var center := p + Vector3(0.0, 1.0 + bob, 0.0)
		var disc := Transform3D(spin * coin_turn, center)
		_coin_mm.multimesh.set_instance_transform(i, disc)
		_rim_mm.multimesh.set_instance_transform(i, disc)


func _on_collected(value: int) -> void:
	GameState.add_cash(value)
	coin_collected.emit(value)


## Graphics preset hook: hide the coin light columns on Low.
func set_beams_visible(on: bool) -> void:
	_beams_visible = on
	if _beam_mm != null:
		_beam_mm.visible = on
