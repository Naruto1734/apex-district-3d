extends RigidBody3D
## Arcade car controller for touch screens.
##
## There is no vehicle scene: the collision shape, sculpted body, wheels and
## audio are built from code so the project has no binary 3D assets.
##
## Physics: a RigidBody3D with forces applied in _integrate_forces.
##   - engine / brake force along the car's forward axis
##   - lateral grip that simply removes sideways speed (less grip = drift)
##   - steering done by blending the body's Y angular velocity
## This gives a forgiving RWD/AWD-ish feel and strong handbrake drifts.
##
## Visuals: scripts/CarModel.gd builds a sculpted low-poly body per car (body
## shell, dark glass, roof, carbon splitter/skirts/diffuser/mirrors/wing,
## exhausts and separate low-beam, high-beam, brake and reverse lenses).
## This file adds the clear-coat paint material, open-spoke wheels with
## treaded tyres, ventilated brake rotors and coloured calipers, drift smoke,
## the night headlight beam, nitro, damage and the audio controller.

signal flip_hint

var stats: Dictionary = {}
var controls_enabled := true
var is_upright := true

# Read by the HUD, the camera and the challenges.
var speed_kmh := 0.0
var slip_speed := 0.0    # sideways speed in m/s
var is_drifting := false
var _drift_time := 0.0
var _was_drifting := false
var wheelspin := 0.0     # 0..1, rear wheel slip feedback

# Nitro boost: meter 0..1, drains while boosting, recharges while not.
var nitro_amount := 1.0
var nitro_boosting := false
# Car damage: 0 = none, 1 = wrecked. Lowers speed and accel; repaired on reset.
var damage := 0.0
var rain_wet := false

const WHEEL_RADIUS := 0.40
const BODY_Y := 0.30
const REVERSE_HOLD_SECONDS := 0.45  # brake must be held this long before reverse
const STOP_SPEED := 0.9            # below this the car parks, it does not creep

const TEX = preload("res://scripts/TextureLibrary.gd")
const CAR_MODEL = preload("res://scripts/CarModel.gd")
const WMAT = preload("res://scripts/world/WorldMaterials.gd")

var _wheels: Array = []            # wheel spin nodes (all four)
var _front_hubs: Array = []        # steering nodes (front only)
var _hub_info: Array = []          # {hub, side, front}: moved when the car changes
var _smoke: Array = []
var _smoke_amount := 14
var _exhaust: CPUParticles3D = null
var _contact_shadow: MeshInstance3D = null
var _brake_materials: Array = []   # brake lamp materials, brightened on brake
var _reverse_materials: Array = [] # reverse lamp materials, lit in reverse
var _front_lamp_mats: Array = []   # low-beam lens materials
var _high_beam_mats: Array = []    # high-beam lens materials
var _rim_material: StandardMaterial3D
var _rotor_material: StandardMaterial3D
var _caliper_material: StandardMaterial3D
var _wheel_blur_mat: StandardMaterial3D = null
var _wheel_blur_nodes: Array = []
var _wheel_ground_y: PackedFloat32Array = PackedFloat32Array([-1.0e9, -1.0e9, -1.0e9, -1.0e9])
var _wheel_ground_ok: Array = [false, false, false, false]
var _rim_nodes: Array = []
var _model_root: Node3D
var _model_info: Dictionary = {}
var _model_index := -1
var _glass_nodes: Array = []
var _shape: CollisionShape3D
var _paint: StandardMaterial3D
var _grounded := false
var _spin := 0.0
var _steer_angle := 0.0
var _reverse_hold := 0.0
var _spawn := Transform3D()
var _last_safe := Transform3D()
var _safe_timer := 0.0
var _stuck_timer := 0.0
var _last_pos := Vector3()
var _flipped_time := 0.0
var _flip_prompted := false
var _cabin_hidden := false
var _beam: SpotLight3D
var _night_factor := 0.0
var world = null
var game = null
var _beam_range := 28.0
var audio = null


func _ready() -> void:
	mass = 1100.0
	gravity_scale = 1.0
	linear_damp = 0.05
	angular_damp = 2.0
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = true
	# Forces are applied every physics step, so the body must never sleep.
	can_sleep = false
	# Low centre of mass: less flipping, more stable drifts.
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.35, 0.0)

	stats = GameState.get_stats()
	_build_collision()
	_build_body()
	_build_wheels()
	apply_state()

	_spawn = global_transform
	_last_safe = _spawn
	GameState.garage_changed.connect(apply_state)

	# Car sound controller: engine, brake cue and tyre screech.
	audio = preload("res://scripts/CarAudioController.gd").new()
	audio.car = self
	add_child(audio)


# --------------------------------------------------------------- building ---

func _build_collision() -> void:
	# Our own grip model replaces contact friction, so keep it near zero.
	# Without this the chassis force fights the ground contact and cannot move.
	var material := PhysicsMaterial.new()
	material.friction = 0.02
	material.rough = false
	material.bounce = 0.0
	physics_material_override = material

	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Slimmer, slightly raised chassis box: its underside clears kerbs and small
	# road lips so the car never catches on a kerb edge. Ride height comes from
	# the wheel probes and the ground clamp, which follow the road collider.
	box.size = Vector3(1.84, 0.62, 4.15)
	_shape.shape = box
	_shape.position = Vector3(0.0, 0.09, 0.0)
	add_child(_shape)


func _build_body() -> void:
	# Clear-coat metallic paint. The roughness map holds 0.52..1.0 values and
	# the material uses 0.28, so the final gloss stays in the 0.14..0.28 range
	# the spec asks for. The normal map adds subtle orange peel and recessed
	# panel seams, tiled in object space by triplanar mapping on the sculpted
	# body meshes (no UV stretching on the lofts).
	_paint = StandardMaterial3D.new()
	_paint.albedo_color = Color(0.8, 0.8, 0.85)
	_paint.metallic = 0.88
	_paint.metallic_specular = 0.55
	_paint.roughness = 0.28
	_paint.roughness_texture = TEX.car_paint_roughness()
	_paint.normal_enabled = true
	_paint.normal_texture = TEX.car_paint_normal()
	_paint.normal_scale = 0.45
	_paint.uv1_triplanar = true
	_paint.uv1_scale = Vector3(0.5, 0.5, 0.5)
	_paint.uv1_triplanar_sharpness = 4.0
	_paint.clearcoat_enabled = true
	_paint.clearcoat = 1.0
	_paint.clearcoat_roughness = 0.04
	_paint.rim_enabled = true
	_paint.rim = 0.22
	_paint.rim_tint = 0.35
	_paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	# Single short-range headlight beam, enabled only at night.
	_beam = SpotLight3D.new()
	_beam.position = Vector3(0.0, 0.42, -2.05)
	_beam.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
	_beam.light_color = Color(1.0, 0.95, 0.82)
	_beam.light_energy = 0.0
	_beam.spot_range = _beam_range
	_beam.spot_angle = 30.0
	_beam.spot_angle_attenuation = 0.8
	_beam.shadow_enabled = false
	_beam.visible = false
	add_child(_beam)

	# Exhaust puffs: a small trail behind the tail under throttle.
	_exhaust = CPUParticles3D.new()
	_exhaust.name = "Exhaust"
	_exhaust.emitting = false
	_exhaust.amount = 18
	_exhaust.lifetime = 0.7
	_exhaust.local_coords = false
	_exhaust.position = Vector3(0.0, -0.10, 2.12)
	_exhaust.direction = Vector3(0.0, 0.25, 1.0)
	_exhaust.spread = 18.0
	_exhaust.initial_velocity_min = 0.5
	_exhaust.initial_velocity_max = 1.3
	_exhaust.gravity = Vector3(0.0, 0.35, 0.0)
	_exhaust.scale_amount_min = 0.22
	_exhaust.scale_amount_max = 0.55
	var egrow := Curve.new()
	egrow.add_point(Vector2(0.0, 0.6))
	egrow.add_point(Vector2(1.0, 1.9))
	_exhaust.scale_amount_curve = egrow
	var efade := Gradient.new()
	efade.set_color(0, Color(0.62, 0.63, 0.66, 0.36))
	efade.set_color(1, Color(0.55, 0.58, 0.62, 0.0))
	_exhaust.color_ramp = efade
	var emesh := QuadMesh.new()
	emesh.size = Vector2(0.55, 0.55)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	emat.albedo_color = Color(0.62, 0.63, 0.66, 0.34)
	emat.albedo_texture = TEX.smoke()
	emat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	emesh.material = emat
	_exhaust.mesh = emesh
	add_child(_exhaust)

	# Soft contact-AO blob on the ground under the car (works on every tier).
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "ContactShadow"
	var cqm := QuadMesh.new()
	cqm.size = Vector2(1.0, 1.0)
	cqm.material = WMAT.contact_shadow_material()
	_contact_shadow.mesh = cqm
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow.top_level = true
	add_child(_contact_shadow)


func _build_wheels() -> void:
	var tyre := StandardMaterial3D.new()
	# Dark rubber with a treaded albedo and roughness map.
	tyre.albedo_color = Color(0.085, 0.085, 0.095)
	tyre.albedo_texture = TEX.tyre()
	tyre.roughness_texture = TEX.tyre()
	tyre.roughness = 0.88
	tyre.metallic = 0.0
	tyre.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Alloy rim: open spokes and rim ring, tinted per car in apply_state().
	_rim_material = StandardMaterial3D.new()
	_rim_material.albedo_color = Color(0.85, 0.87, 0.90)
	_rim_material.metallic = 0.88
	_rim_material.roughness = 0.28
	_rim_material.metallic_specular = 0.6
	_rim_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Ventilated brake rotor: drilled, machined disc on the spinning hub.
	_rotor_material = StandardMaterial3D.new()
	_rotor_material.albedo_color = Color(1.0, 1.0, 1.0)
	_rotor_material.albedo_texture = TEX.brake_rotor()
	_rotor_material.metallic = 0.85
	_rotor_material.roughness = 0.34
	_rotor_material.metallic_specular = 0.5
	_rotor_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	# Coloured caliper, fixed to the steering hub behind the spokes.
	_caliper_material = StandardMaterial3D.new()
	_caliper_material.albedo_color = Color(0.85, 0.12, 0.10)
	_caliper_material.metallic = 0.6
	_caliper_material.roughness = 0.32

	# Per-object motion blur: radial streak disc over each wheel, faded in
	# with wheel speed so fast spokes turn into a soft spinning blur.
	_wheel_blur_mat = StandardMaterial3D.new()
	_wheel_blur_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wheel_blur_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wheel_blur_mat.albedo_color = Color(0.86, 0.88, 0.92, 0.0)
	_wheel_blur_mat.albedo_texture = TEX.wheel_blur()
	_wheel_blur_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wheel_blur_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_wheel_blur_mat.disable_receive_shadows = true

	var tyre_mesh := _tyre_mesh()
	var spec: Dictionary = CAR_MODEL.spec(clampi(GameState.current_car, 0, 7))
	var rim_mesh := _rim_mesh(int(spec.get("spokes", 5)))
	var rotor_mesh := CylinderMesh.new()
	rotor_mesh.top_radius = 0.205
	rotor_mesh.bottom_radius = 0.205
	rotor_mesh.height = 0.035
	rotor_mesh.radial_segments = 18

	var positions := [
		Vector3(-0.95, 0.0, -1.35),  # front left
		Vector3(0.95, 0.0, -1.35),   # front right
		Vector3(-0.95, 0.0, 1.38),   # rear left
		Vector3(0.95, 0.0, 1.38),    # rear right
	]

	for i in positions.size():
		var is_front: bool = i < 2
		var side: float = -1.0 if i == 0 or i == 2 else 1.0

		# Steering node (front wheels only).
		var hub := Node3D.new()
		hub.position = positions[i]
		add_child(hub)
		if is_front:
			_front_hubs.append(hub)
		_hub_info.append({"hub": hub, "side": side, "front": is_front, "idx": i})

		# Spin node: tyre, rim, rotor.
		var spin_node := Node3D.new()
		hub.add_child(spin_node)
		_wheels.append(spin_node)

		var wheel := MeshInstance3D.new()
		wheel.mesh = tyre_mesh
		wheel.material_override = tyre
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin_node.add_child(wheel)

		var rim := MeshInstance3D.new()
		rim.mesh = rim_mesh
		rim.material_override = _rim_material
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin_node.add_child(rim)
		_rim_nodes.append(rim)

		var blur := MeshInstance3D.new()
		var blur_quad := QuadMesh.new()
		blur_quad.size = Vector2(0.62, 0.62)
		blur.mesh = blur_quad
		blur.material_override = _wheel_blur_mat
		blur.position = Vector3(side * 0.152, 0.0, 0.0)
		blur.rotation.y = PI * 0.5
		blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blur.visible = false
		spin_node.add_child(blur)
		_wheel_blur_nodes.append(blur)

		var rotor := MeshInstance3D.new()
		rotor.mesh = rotor_mesh
		rotor.material_override = _rotor_material
		rotor.rotation.z = PI * 0.5  # lay the disc on the wheel axle
		rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin_node.add_child(rotor)

		# Coloured caliper behind the spokes, on the non-spinning hub.
		var caliper := MeshInstance3D.new()
		var caliper_mesh := BoxMesh.new()
		caliper_mesh.size = Vector3(0.22, 0.115, 0.17)
		caliper.mesh = caliper_mesh
		caliper.material_override = _caliper_material
		caliper.position = Vector3(0.0, 0.135, 0.03)
		caliper.rotation.x = -0.35
		caliper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hub.add_child(caliper)

		# Tyre smoke, rear wheels only.
		if not is_front:
			var smoke := CPUParticles3D.new()
			smoke.emitting = false
			smoke.amount = 14
			smoke.lifetime = 0.8
			smoke.local_coords = false
			smoke.direction = Vector3.UP
			smoke.spread = 40.0
			smoke.initial_velocity_min = 0.6
			smoke.initial_velocity_max = 2.2
			smoke.gravity = Vector3(0.0, 0.5, 0.0)
			smoke.scale_amount_min = 0.5
			smoke.scale_amount_max = 1.4
			# Puffs grow as they age and fade out, so a drift leaves a soft cloud.
			var grow := Curve.new()
			grow.add_point(Vector2(0.0, 0.6))
			grow.add_point(Vector2(0.5, 1.2))
			grow.add_point(Vector2(1.0, 2.0))
			smoke.scale_amount_curve = grow
			var fade := Gradient.new()
			fade.set_color(0, Color(0.94, 0.94, 0.96, 0.45))
			fade.set_color(1, Color(0.78, 0.80, 0.84, 0.0))
			smoke.color_ramp = fade

			var particle_mesh := QuadMesh.new()
			particle_mesh.size = Vector2(0.8, 0.8)
			var smoke_mat := StandardMaterial3D.new()
			smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smoke_mat.albedo_color = Color(0.92, 0.92, 0.94, 0.40)
			smoke_mat.albedo_texture = TEX.smoke()
			smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			particle_mesh.material = smoke_mat
			smoke.mesh = particle_mesh

			smoke.position = Vector3(0.0, -WHEEL_RADIUS, 0.0)
			hub.add_child(smoke)
			_smoke.append(smoke)


## Treaded tyre mesh: an open cylinder wall (tread) plus two sidewall rings.
## The wheel is hollow, so the brake rotor and caliper show through the spokes.
func _tyre_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 20
	var half_w := 0.135
	var outer := WHEEL_RADIUS
	var inner := 0.25
	# Tread band with UVs that repeat the tread texture around the wheel.
	for i in segments:
		var u0 := float(i) / float(segments)
		var u1 := float(i + 1) / float(segments)
		var a0 := TAU * u0
		var a1 := TAU * u1
		var n0 := Vector3(0.0, cos(a0), sin(a0))
		var n1 := Vector3(0.0, cos(a1), sin(a1))
		var p00 := n0 * outer + Vector3(-half_w, 0.0, 0.0)
		var p01 := n0 * outer + Vector3(half_w, 0.0, 0.0)
		var p10 := n1 * outer + Vector3(-half_w, 0.0, 0.0)
		var p11 := n1 * outer + Vector3(half_w, 0.0, 0.0)
		_tyre_tri(st, p00, p10, p11, n0, Vector2(u0 * 6.0, 0.0), Vector2(u1 * 6.0, 0.0), Vector2(u1 * 6.0, 1.0))
		_tyre_tri(st, p00, p11, p01, n0, Vector2(u0 * 6.0, 0.0), Vector2(u1 * 6.0, 1.0), Vector2(u0 * 6.0, 1.0))
	# Sidewall rings on both sides (plain rubber UV spot).
	for side in [-1.0, 1.0]:
		var x: float = float(side) * half_w
		for i in segments:
			var a0 := TAU * float(i) / float(segments)
			var a1 := TAU * float(i + 1) / float(segments)
			var i0 := Vector3(x, cos(a0) * inner, sin(a0) * inner)
			var i1 := Vector3(x, cos(a1) * inner, sin(a1) * inner)
			var o0 := Vector3(x, cos(a0) * outer, sin(a0) * outer)
			var o1 := Vector3(x, cos(a1) * outer, sin(a1) * outer)
			var n := Vector3(float(side), 0.0, 0.0)
			_tyre_tri(st, i0, o0, o1, n, Vector2(0.05, 0.5), Vector2(0.05, 0.5), Vector2(0.05, 0.5))
			_tyre_tri(st, i0, o1, i1, n, Vector2(0.05, 0.5), Vector2(0.05, 0.5), Vector2(0.05, 0.5))
	return st.commit()


func _tyre_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	# Front-facing in Godot means (b - a) x (c - a) points against the normal,
	# so swap b and c when the winding points outward.
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var t := b
		b = c
		c = t
		var tu := ub
		ub = uc
		uc = tu
	for item in [[a, ua], [b, ub], [c, uc]]:
		st.set_normal(normal)
		st.set_uv(item[1])
		st.add_vertex(item[0])


## Open-spoke alloy rim face on both sides, plus nothing in the middle: the
## rotor sits inside the hollow tyre and shows through the gaps.
func _rim_mesh(spokes: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 18
	var face_x := 0.146
	var ring_in := 0.21
	var ring_out := 0.26
	var hub_r := 0.07
	for side in [-1.0, 1.0]:
		var x: float = float(side) * face_x
		var normal := Vector3(float(side), 0.0, 0.0)
		# Outer rim ring (annulus).
		for i in segments:
			var a0 := TAU * float(i) / float(segments)
			var a1 := TAU * float(i + 1) / float(segments)
			var i0 := Vector3(x, cos(a0) * ring_in, sin(a0) * ring_in)
			var i1 := Vector3(x, cos(a1) * ring_in, sin(a1) * ring_in)
			var o0 := Vector3(x, cos(a0) * ring_out, sin(a0) * ring_out)
			var o1 := Vector3(x, cos(a1) * ring_out, sin(a1) * ring_out)
			_tyre_tri(st, i0, o0, o1, normal, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			_tyre_tri(st, i0, o1, i1, normal, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		# Hub disc.
		var centre := Vector3(x, 0.0, 0.0)
		for i in segments:
			var a0 := TAU * float(i) / float(segments)
			var a1 := TAU * float(i + 1) / float(segments)
			var h0 := Vector3(x, cos(a0) * hub_r, sin(a0) * hub_r)
			var h1 := Vector3(x, cos(a1) * hub_r, sin(a1) * hub_r)
			_tyre_tri(st, centre, h0, h1, normal, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		# Spokes from the hub out to the ring.
		for k in spokes:
			var ang := TAU * float(k) / float(spokes)
			var dir := Vector2(cos(ang), sin(ang))
			var tan := Vector2(-sin(ang), cos(ang))
			var r0 := 0.055
			var r1 := 0.215
			var w0 := 0.026
			var w1 := 0.034
			var p0 := Vector3(x, dir.x * r0 + tan.x * w0, dir.y * r0 + tan.y * w0)
			var p1 := Vector3(x, dir.x * r1 + tan.x * w1, dir.y * r1 + tan.y * w1)
			var p2 := Vector3(x, dir.x * r1 - tan.x * w1, dir.y * r1 - tan.y * w1)
			var p3 := Vector3(x, dir.x * r0 - tan.x * w0, dir.y * r0 - tan.y * w0)
			_tyre_tri(st, p0, p1, p2, normal, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
			_tyre_tri(st, p0, p2, p3, normal, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	return st.commit()


func _apply_wheel_style(index: int) -> void:
	var spec: Dictionary = CAR_MODEL.spec(index)
	var mesh := _rim_mesh(int(spec.get("spokes", 5)))
	for node in _rim_nodes:
		(node as MeshInstance3D).mesh = mesh
	_caliper_material.albedo_color = spec.get("caliper", Color(0.85, 0.12, 0.10))


## Re-read cash, upgrades, paint and car choice. Called when the garage changes.
func apply_state() -> void:
	stats = GameState.get_stats()
	var index := clampi(GameState.current_car, 0, GameState.cars.size() - 1)
	var spec: Dictionary = CAR_MODEL.spec(index)
	var size: Vector3 = stats.body_size
	if _shape != null and _shape.shape is BoxShape3D:
		_shape.shape.size = Vector3(size.x, 0.8, size.z)

	# Paint: factory colour, or the garage paint when one is chosen.
	if _paint != null:
		_paint.albedo_color = stats.get("color", Color(0.8, 0.8, 0.85))

	# Rebuild the sculpted body only when the car changes.
	if _model_root == null or index != _model_index:
		if _model_root != null:
			_model_root.queue_free()
		_model_info = CAR_MODEL.build(index, _paint)
		_model_root = _model_info.root
		_model_index = index
		add_child(_model_root)
		_glass_nodes = _model_info.glass
		_brake_materials = _model_info.brake
		_reverse_materials = _model_info.reverse
		_front_lamp_mats = _model_info.low
		_high_beam_mats = _model_info.high
		_apply_wheel_style(index)
	for node in _glass_nodes:
		(node as Node3D).visible = not _cabin_hidden
	set_night(_night_factor)

	var body: Array = spec.body
	var nose_z := float(body[0][0])
	# Headlight beam sits just behind the nose.
	if _beam != null:
		_beam.position = Vector3(0.0, 0.42, nose_z - 0.02)
		_beam.spot_range = _beam_range

	# Wheels: hub positions from the model spec, rim colour from the roster.
	for info in _hub_info:
		var hub: Node3D = info.hub
		var x: float = float(info.side) * float(spec.wheel_x)
		var z: float = float(spec.axle_front) if bool(info.front) else float(spec.axle_rear)
		hub.position = Vector3(x, 0.0, z)
	if _rim_material != null:
		_rim_material.albedo_color = stats.get("rim", Color(0.85, 0.87, 0.90))


## Collision damage: only hard impacts on walls, crates, traffic and hard
## landings add damage. A smooth drive onto a stunt ramp has a tiny contact
## impulse, so ramps do not hurt the car. Repaired on reset.
func _apply_contact_damage(state: PhysicsDirectBodyState3D) -> void:
	var contacts: int = state.get_contact_count()
	if contacts <= 0:
		return
	var worst := 0.0
	for i in contacts:
		# Impulse / mass is the speed change the contact caused, in m/s.
		var change: float = state.get_contact_impulse(i).length() / maxf(mass, 1.0)
		if change > 8.0:
			worst = maxf(worst, clampf((change - 8.0) / 40.0, 0.0, 0.25))
	if worst > 0.0:
		damage = clampf(damage + worst, 0.0, 1.0)


## Graphics preset hook: length of the short-range headlight beam.
func set_beam_range(range_m: float) -> void:
	_beam_range = maxf(range_m, 8.0)
	if _beam != null:
		_beam.spot_range = _beam_range


## Day-night hook: low beams always glow, high beams and the beam come on at
## night. Each lamp group uses its own lens material and emission mask.
func set_night(factor: float) -> void:
	_night_factor = clampf(factor, 0.0, 1.0)
	if _beam != null:
		_beam.visible = _night_factor > 0.05
		_beam.light_energy = 2.6 * _night_factor
		_beam.spot_range = _beam_range
	for mat in _front_lamp_mats:
		var lamp_mat := mat as StandardMaterial3D
		if lamp_mat != null:
			lamp_mat.emission_energy_multiplier = 0.85 + 2.0 * _night_factor
	for mat in _high_beam_mats:
		var high_mat := mat as StandardMaterial3D
		if high_mat != null:
			high_mat.emission_energy_multiplier = 2.8 * _night_factor


## Graphics preset hook: fewer smoke puffs on low settings (0 turns smoke off).
func set_smoke_quality(amount: int) -> void:
	_smoke_amount = maxi(amount, 0)
	for smoke in _smoke:
		var particles := smoke as CPUParticles3D
		if particles != null:
			particles.amount = maxi(_smoke_amount, 1)
			if _smoke_amount <= 0:
				particles.emitting = false
	if _exhaust != null:
		_exhaust.amount = maxi(int(float(_smoke_amount) * 1.5), 1)
		if _smoke_amount <= 0:
			_exhaust.emitting = false


# ---------------------------------------------------------------- physics ---

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var delta: float = state.step
	var basis := state.transform.basis

	var forward := -basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := basis.x
	right.y = 0.0
	right = right.normalized()

	var velocity := state.linear_velocity
	var forward_speed := velocity.dot(forward)
	var lateral_speed := velocity.dot(right)

	_grounded = _probe_wheels(state)

	# Ground clamp: never let the chassis sink below the terrain surface. Use the
	# physics collider under the car (raycast) so the car sits on the actual
	# ground, not on a high-res height spike at a cliff edge.
	var gh: float = -1e9
	var space_state := state.get_space_state()
	if space_state != null:
		var from := state.transform.origin + Vector3(0.0, 5.0, 0.0)
		var to := state.transform.origin + Vector3(0.0, -50.0, 0.0)
		var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
		var hit := space_state.intersect_ray(q)
		if not hit.is_empty():
			gh = float(hit.position.y)
	if gh < -1e8 and world != null and world.has_method("height_at"):
		# Fallback to the world height field when no collider is hit.
		gh = float(world.height_at(state.transform.origin.x, state.transform.origin.z))
	if gh > -1e8:
		if state.transform.origin.y < gh + 0.35:
			state.transform.origin.y = gh + 0.4
			if state.linear_velocity.y < 0.0:
				state.linear_velocity.y = 0.0

	var throttle: float = Controls.throttle if controls_enabled else 0.0
	var brake: float = Controls.brake if controls_enabled else 0.0
	var steer_in: float = Controls.steer if controls_enabled else 0.0
	var handbrake: bool = Controls.handbrake and controls_enabled

	# Upside-down check: on its roof the car gets no drive, steering, brake or
	# drift force. It only scrubs off sliding and spin, so it cannot drive on
	# its roof. Reset or the auto-flip puts it back on its wheels.
	var upright: bool = global_transform.basis.y.y > 0.35
	is_upright = upright
	if not upright:
		throttle = 0.0
		brake = 0.0
		steer_in = 0.0
		handbrake = false
		is_drifting = false
		slip_speed = absf(lateral_speed)
		wheelspin = 0.0
		var flat_velocity := Vector3(velocity.x, 0.0, velocity.z)
		state.linear_velocity -= flat_velocity * clampf(2.4 * delta, 0.0, 1.0)
		state.angular_velocity = state.angular_velocity.lerp(Vector3.ZERO, clampf(1.6 * delta, 0.0, 1.0))
		return

	_apply_contact_damage(state)
	slip_speed = absf(lateral_speed)
	is_drifting = _grounded and slip_speed > 2.5 and absf(forward_speed) > 5.0

	if _grounded:
		# --- Longitudinal force: throttle, brake, reverse ---
		# Damage lowers top speed and accel. Nitro raises them while the meter lasts.
		var damage_factor: float = clampf(damage, 0.0, 1.0)
		var top_speed: float = stats.top_speed * (1.0 - damage_factor * 0.4)
		var accel_mult: float = 1.0 - damage_factor * 0.3
		nitro_boosting = Controls.nitro and nitro_amount > 0.01 and throttle > 0.0
		if nitro_boosting:
			top_speed *= 1.35
			accel_mult *= 1.8
		var drive := 0.0
		var holding_still := false
		if throttle > 0.0:
			drive += stats.accel * accel_mult * throttle
			_reverse_hold = 0.0
		if brake > 0.0:
			if forward_speed > 0.6:
				# Brake hard until the car has almost stopped.
				drive -= stats.accel * 2.2 * brake
				_reverse_hold = 0.0
			else:
				# Hold the car still for a moment before it reverses, so tapping
				# BRAKE stops the car instead of rolling it backwards.
				_reverse_hold += delta
				if _reverse_hold < REVERSE_HOLD_SECONDS:
					holding_still = true
				else:
					drive -= stats.accel * 0.8 * brake      # reverse
		else:
			_reverse_hold = 0.0
		# A held brake keeps the stopped car stopped.
		if holding_still:
			state.linear_velocity -= forward * forward_speed * clampf(16.0 * delta, 0.0, 1.0)
		# Simple speed limiter instead of drag.
		if drive > 0.0 and forward_speed > top_speed:
			drive = 0.0
		if drive < 0.0 and forward_speed < -stats.reverse_speed:
			drive = 0.0
		state.apply_central_force(forward * drive * mass)

		# --- Lateral grip: remove sideways speed ---
		var grip: float = stats.drift_grip if handbrake else stats.grip
		# Wet road: less grip in the rain.
		if rain_wet:
			grip *= 0.72
		# Drivetrain feel (approximation): a RWD car loses rear grip under power,
		# so it steps out and rotates more than an AWD car.
		var rear_drive: bool = String(stats.drivetrain) == "RWD" and throttle > 0.0
		if rear_drive:
			grip *= 0.72
		# A hard slide loses some grip, so drifts build up instead of snapping back.
		if slip_speed > 4.0:
			grip *= clampf(4.0 / slip_speed, 0.35, 1.0)
		state.linear_velocity -= right * lateral_speed * clampf(grip * delta, 0.0, 1.0)

		# --- Steering: blend Y angular velocity toward the wanted yaw rate ---
		# A positive Y rotation turns the car to its left, so negate the input.
		var authority := clampf(absf(forward_speed) / 5.0, 0.0, 1.0)
		var yaw: float = -steer_in * stats.turn_rate * authority
		if forward_speed < 0.0:
			yaw = -yaw  # reverse steering feels natural
		if handbrake:
			yaw *= 1.5
		elif rear_drive:
			yaw *= 1.12
		var angular := state.angular_velocity
		angular.y = lerpf(angular.y, yaw, clampf(7.0 * delta, 0.0, 1.0))
		state.angular_velocity = angular

		# --- Rolling drag when coasting: the car comes to a full stop ---
		if throttle <= 0.0 and brake <= 0.0:
			state.linear_velocity -= forward * forward_speed * clampf(2.4 * delta, 0.0, 1.0)
			if absf(forward_speed) < STOP_SPEED:
				state.linear_velocity -= forward * forward_speed
		if handbrake:
			# The handbrake also scrubs speed, so it can stop the car completely.
			state.linear_velocity -= forward * forward_speed * clampf(1.0 * delta, 0.0, 1.0)

		# --- Downforce keeps the car planted at speed ---
		state.apply_central_force(Vector3.DOWN * mass * 30.0 * clampf(absf(forward_speed) / 25.0, 0.0, 1.0))

	# --- Nitro meter: drain while boosting, recharge otherwise ---
	if nitro_boosting and _grounded:
		nitro_amount = maxf(0.0, nitro_amount - 0.45 * delta)
	else:
		nitro_amount = minf(1.0, nitro_amount + 0.12 * delta)
	if nitro_amount <= 0.0:
		nitro_boosting = false

	# --- Wheelspin / slip feedback for the particles ---
	var speed_ratio := clampf(absf(forward_speed) / (stats.top_speed * 0.8), 0.0, 1.0)
	var spin_input: float = throttle * 0.7
	if handbrake:
		spin_input = 1.0
	wheelspin = clampf(spin_input * (1.0 - speed_ratio) + slip_speed * 0.06, 0.0, 1.0)


## Cast a short ray under each wheel anchor (the fixed body-space mount, not
## the IK-shifted hub) and store the hit height for the visual suspension.
## True if at least one wheel touches a collider.
func _probe_wheels(state: PhysicsDirectBodyState3D) -> bool:
	var space := state.get_space_state()
	var grounded := false
	for i in _hub_info.size():
		var info: Dictionary = _hub_info[i]
		var hub: Node3D = info.hub
		var anchor: Vector3 = state.transform * Vector3(hub.position.x, 0.0, hub.position.z)
		var from: Vector3 = anchor + Vector3.UP * 0.65
		var to: Vector3 = anchor + Vector3.DOWN * 0.95
		var query := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			_wheel_ground_ok[i] = false
		else:
			_wheel_ground_ok[i] = true
			_wheel_ground_y[i] = float(hit.position.y)
			grounded = true
	return grounded


# --------------------------------------------------------------- per frame --

func _physics_process(delta: float) -> void:
	speed_kmh = linear_velocity.length() * 3.6

	# Wheel visuals: roll with speed, extra spin when slipping.
	var rolling := linear_velocity.dot(-global_transform.basis.z)
	_spin += (rolling / WHEEL_RADIUS + wheelspin * 18.0) * delta
	for wheel in _wheels:
		wheel.rotation.x = -_spin

	# Front wheels steer visually (negated, same reason as the yaw above).
	_steer_angle = lerpf(_steer_angle, -Controls.steer * 0.5, clampf(10.0 * delta, 0.0, 1.0))
	for hub in _front_hubs:
		hub.rotation.y = _steer_angle

	# Per-object wheel motion blur fades in with rolling speed and slip.
	if _wheel_blur_mat != null:
		var blur_a: float = clampf((absf(rolling) - 4.0) / 22.0 + wheelspin * 0.35, 0.0, 0.42)
		_wheel_blur_mat.albedo_color.a = blur_a
		var blur_on := blur_a > 0.015
		for bn in _wheel_blur_nodes:
			(bn as MeshInstance3D).visible = blur_on

	# Inverse kinematics: short-travel visual suspension. Each wheel hub moves
	# up or down so the tyre meets the collider surface (road crown, kerb ramp
	# or sidewalk) under it. Big drops are rejected so wheels never snap to the
	# terrain under a bridge deck.
	for info in _hub_info:
		var hub: Node3D = info.hub
		var idx: int = int(info.get("idx", 0))
		var target_y := 0.0
		if idx < _wheel_ground_ok.size() and bool(_wheel_ground_ok[idx]):
			var anchor: Vector3 = global_transform * Vector3(hub.position.x, 0.0, hub.position.z)
			var diff: float = (float(_wheel_ground_y[idx]) + WHEEL_RADIUS) - anchor.y
			if absf(diff) < 0.75:
				target_y = clampf(diff / maxf(global_transform.basis.y.y, 0.5), -0.16, 0.16)
		hub.position.y = lerpf(hub.position.y, target_y, clampf(12.0 * delta, 0.0, 1.0))

	var smoking: bool = _smoke_amount > 0 and (wheelspin > 0.35 or slip_speed > 4.0)
	for smoke in _smoke:
		smoke.emitting = smoking and _grounded
	if _exhaust != null:
		_exhaust.emitting = controls_enabled and _grounded and Controls.throttle > 0.15

	_update_lamps(rolling)

	_update_flip_state(delta)

	# Stuck recovery: if the car cannot make progress for a while while the
	# throttle is held, lift it clear of whatever it is wedged against.
	if controls_enabled:
		var trying: bool = Controls.throttle > 0.0
		if trying and _grounded and speed_kmh < 2.0:
			if global_position.distance_to(_last_pos) < 0.4:
				_stuck_timer += delta
			else:
				_stuck_timer = 0.0
			if _stuck_timer > 1.0:
				global_position.y += 2.0
				linear_velocity = Vector3.ZERO
				angular_velocity = Vector3.ZERO
				_stuck_timer = 0.0
				_last_safe = global_transform
		else:
			_stuck_timer = 0.0

	# Drift reward: anywhere in the world, a real drift pays 50-500 coins.
	if is_drifting:
		_drift_time += delta
	else:
		if _was_drifting and _drift_time >= 0.5:
			var reward := randi_range(50, 500)
			GameState.add_cash(reward)
			if game != null and game.hud != null:
				game.hud.show_toast("DRIFT  +$%d" % reward, 1.6)
		_drift_time = 0.0
	_was_drifting = is_drifting

	_last_pos = global_position

	# Ground contact shadow follows the car's XZ position on the terrain.
	if _contact_shadow != null:
		var gy: float = global_position.y - 0.42
		if world != null and world.has_method("height_at"):
			gy = float(world.height_at(global_position.x, global_position.z))
		var sb := Basis(Vector3.UP, rotation.y) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(2.2, 4.9, 1.0))
		_contact_shadow.global_transform = Transform3D(sb, Vector3(global_position.x, gy + 0.06, global_position.z))

	# Safety net if the car leaves the map.
	if global_position.y < -12.0:
		respawn()


## Stuck-on-roof handling: after 2 seconds flipped and nearly stopped, ask the
## HUD for a "Tap Reset" hint. After 3.4 seconds, flip the car back upright.
func _update_flip_state(delta: float) -> void:
	var upright: bool = global_transform.basis.y.y > 0.35
	is_upright = upright
	if upright:
		_flipped_time = 0.0
		_flip_prompted = false
		_safe_timer += delta
		if _grounded and _safe_timer >= 0.4:
			_safe_timer = 0.0
			_last_safe = global_transform
		return
	if linear_velocity.length() < 2.0:
		_flipped_time += delta
	else:
		_flipped_time = maxf(_flipped_time - delta, 0.0)
	if _flipped_time >= 2.0 and not _flip_prompted:
		_flip_prompted = true
		flip_hint.emit()
	if _flipped_time >= 3.4:
		flip_upright()


## Rear lamp feedback: brake lenses go bright red on brake or handbrake, the
## separate reverse lenses go white in reverse, and the tail lamps stay dim.
func _update_lamps(forward_speed: float) -> void:
	var braking := controls_enabled and (Controls.brake > 0.0 or Controls.handbrake)
	var reversing := braking and forward_speed < -0.3
	for material in _brake_materials:
		var mat := material as StandardMaterial3D
		if mat == null:
			continue
		if braking and not reversing:
			mat.emission_energy_multiplier = 2.2
			mat.albedo_color = Color(0.72, 0.06, 0.05)
		else:
			mat.emission_energy_multiplier = 0.5
			mat.albedo_color = Color(0.52, 0.06, 0.045)
	for material in _reverse_materials:
		var mat := material as StandardMaterial3D
		if mat == null:
			continue
		mat.emission_energy_multiplier = 2.4 if reversing else 0.06


## Yaw angle from a basis (heading around Y), so a reset keeps the direction
## the car is facing while making it fully upright.
func _yaw_from_basis(basis: Basis) -> float:
	var forward := -basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		forward = basis.x
		forward.y = 0.0
	if forward.length() < 0.01:
		return 0.0
	forward = forward.normalized()
	return atan2(-forward.x, -forward.z)


## Put the flipped car back on its wheels in place, lifted clear of the floor.
func flip_upright() -> void:
	var yaw := _yaw_from_basis(global_transform.basis)
	var pos := global_position
	pos.y = maxf(pos.y, 0.0) + 1.3
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	_flipped_time = 0.0
	_flip_prompted = false
	_reverse_hold = 0.0
	_steer_angle = 0.0
	_apply_touch_cleanup()


func _apply_touch_cleanup() -> void:
	slip_speed = 0.0
	wheelspin = 0.0
	is_drifting = false
	for smoke in _smoke:
		var particles := smoke as CPUParticles3D
		if particles != null:
			particles.emitting = false


## Seat camera hook: hide the glass canopy in Seat mode so the lens is clear.
func set_cabin_hidden(hidden: bool) -> void:
	if _cabin_hidden == hidden:
		return
	_cabin_hidden = hidden
	for node in _glass_nodes:
		(node as Node3D).visible = not hidden


## True if a small sphere above `pos` is free of buildings, crates and walls.
func _position_clear(pos: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var sphere := SphereShape3D.new()
	sphere.radius = 0.85
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = sphere
	params.transform = Transform3D(Basis(), pos + Vector3(0.0, 1.3, 0.0))
	params.collision_mask = 1
	params.collide_with_bodies = true
	params.collide_with_areas = false
	params.exclude = [get_rid()]
	return space.intersect_shape(params, 1).is_empty()


## Put the car back at its start point, upright, still and ready to drive.
## The lobby calls this when a game mode starts.
func start_at_spawn() -> void:
	global_transform = _spawn
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	_spin = 0.0
	_reverse_hold = 0.0
	_steer_angle = 0.0
	_flipped_time = 0.0
	_flip_prompted = false
	_safe_timer = 0.0
	is_upright = true
	_last_safe = _spawn
	damage = 0.0
	nitro_amount = 1.0
	_apply_touch_cleanup()
	if audio != null and audio.has_method("restart_engine"):
		audio.restart_engine()


func respawn() -> void:
	var yaw := _yaw_from_basis(global_transform.basis)
	var pos := global_position
	# 6 km x 6 km world: only the outer rim (2760 m..3000 m of sea) counts as
	# out of bounds. The old 2 km map limit (+-990 m) would respawn the car in
	# the middle of the city.
	var out_of_bounds: bool = pos.y < -3.0 or absf(pos.x) > 2960.0 or absf(pos.z) > 2960.0
	# If the car sits inside a building or wall, fall back to the last safe spot.
	if not out_of_bounds and not _position_clear(pos):
		out_of_bounds = true
	if out_of_bounds:
		if _last_safe != Transform3D():
			pos = _last_safe.origin
			yaw = _yaw_from_basis(_last_safe.basis)
		else:
			pos = _spawn.origin
			yaw = _yaw_from_basis(_spawn.basis)
	pos.y = maxf(pos.y, 0.0) + 1.3
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	_spin = 0.0
	_reverse_hold = 0.0
	_steer_angle = 0.0
	_flipped_time = 0.0
	_flip_prompted = false
	_safe_timer = 0.0
	is_upright = true
	damage = 0.0
	nitro_amount = 1.0
	_apply_touch_cleanup()
	if audio != null and audio.has_method("restart_engine"):
		audio.restart_engine()
