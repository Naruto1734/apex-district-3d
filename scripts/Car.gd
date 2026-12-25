extends RigidBody3D
## Arcade car controller for touch screens.
##
## There is no vehicle scene: the collision shape, body and wheels are built
## from code so the project has no binary assets.
##
## Physics: a RigidBody3D with forces applied in _integrate_forces.
##   - engine / brake force along the car's forward axis
##   - lateral grip that simply removes sideways speed (less grip = drift)
##   - steering done by blending the body's Y angular velocity
## This gives a forgiving RWD/AWD-ish feel and strong handbrake drifts.

signal flip_hint

var stats: Dictionary = {}
var controls_enabled := true
var is_upright := true

# Read by the HUD, the camera and the challenges.
var speed_kmh := 0.0
var slip_speed := 0.0    # sideways speed in m/s
var is_drifting := false
var wheelspin := 0.0     # 0..1, rear wheel slip feedback

# Nitro boost: meter 0..1, drains while boosting, recharges while not.
var nitro_amount := 1.0
var nitro_boosting := false
# Car damage: 0 = none, 1 = wrecked. Lowers speed and accel; repaired on reset.
var damage := 0.0
var rain_wet := false

const WHEEL_RADIUS := 0.40
const BODY_Y := 0.30                # chassis lift so the wheels show below the body
const REVERSE_HOLD_SECONDS := 0.45  # brake must be held this long before reverse
const STOP_SPEED := 0.9            # below this the car parks, it does not creep

# The Lamborghini (car 7) gets its own low-poly wedge body built in
# _build_lambo(). The other cars share the generic box body and decals.

var _wheels: Array = []        # wheel spin nodes (all four)
var _front_hubs: Array = []    # steering nodes (front only)
var _hub_info: Array = []      # {hub, side, front}: moved when the car body changes
var _smoke: Array = []
var _smoke_amount := 14
var _brake_materials: Array = []  # rear lamp materials, brightened on brake
var _cabin: MeshInstance3D
var _cabin_mesh: BoxMesh
var _stripe: MeshInstance3D
var _stripe_mesh: BoxMesh
var _spoiler: MeshInstance3D
var _spoiler_mesh: BoxMesh
var _front_lamps: Array = []
var _rear_lamps: Array = []
var _rim_material: StandardMaterial3D
var _lambo_root: Node3D

const TEX = preload("res://scripts/TextureLibrary.gd")
var _shape: CollisionShape3D
var _body_mesh: MeshInstance3D
var _paint: StandardMaterial3D
var _grounded := false
var _spin := 0.0
var _steer_angle := 0.0
var _reverse_hold := 0.0
var _spawn := Transform3D()
var _last_safe := Transform3D()
var _safe_timer := 0.0
var _flipped_time := 0.0
var _flip_prompted := false
var _cabin_hidden := false

# Per-car decals: one 512 x 512 atlas gives each car its own front, rear and
# side design. They use alpha where the garage paint shows through, so paint
# only changes body colour. Lamps, grilles, trim and rims are never tinted.
var _decal_material: StandardMaterial3D
var _decal_front: MeshInstance3D
var _decal_rear: MeshInstance3D
var _decal_left: MeshInstance3D
var _decal_right: MeshInstance3D
var _front_lamp_mats: Array = []
var _beam: SpotLight3D
var _night_factor := 0.0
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
	box.size = Vector3(1.9, 0.8, 4.2)
	_shape.shape = box
	add_child(_shape)


func _build_body() -> void:
	_paint = StandardMaterial3D.new()
	_paint.albedo_color = Color(0.8, 0.8, 0.85)
	# PBR car paint: clearcoat metallic with orange-peel normal and roughness variation.
	_paint.metallic = 0.9
	_paint.roughness = 0.22
	_paint.metallic_specular = 0.5
	_paint.clearcoat = 1.0
	_paint.clearcoat_roughness = 0.05
	_paint.rim_enabled = true
	_paint.rim = 0.28
	_paint.rim_tint = 0.45
	_paint.albedo_texture = TEX.car_panels()
	_paint.normal_texture = TEX.car_paint_normal()
	_paint.normal_scale = 0.6
	_paint.roughness_texture = TEX.car_paint_roughness()
	_paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	# Decal material shared by all four body decals. The atlas changes with
	# the current car in apply_state().
	_decal_material = StandardMaterial3D.new()
	_decal_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_decal_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_decal_material.roughness = 0.32
	_decal_material.metallic = 0.15
	_decal_material.metallic_specular = 0.5
	_decal_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_decal_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_decal_material.render_priority = 1

	_decal_front = _make_decal_node()
	_decal_rear = _make_decal_node()
	_decal_rear.rotation.y = PI
	_decal_right = _make_decal_node()
	_decal_right.rotation.y = -PI * 0.5
	_decal_left = _make_decal_node()
	_decal_left.rotation.y = PI * 0.5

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

	# Chassis.
	_body_mesh = MeshInstance3D.new()
	var chassis := BoxMesh.new()
	chassis.size = Vector3(1.9, 0.75, 4.2)
	_body_mesh.mesh = chassis
	_body_mesh.material_override = _paint
	_body_mesh.position.y = BODY_Y
	add_child(_body_mesh)

	# Cabin with a glass texture: tint, sky reflection and a dark frame.
	_cabin = MeshInstance3D.new()
	_cabin_mesh = BoxMesh.new()
	_cabin_mesh.size = Vector3(1.55, 0.55, 1.9)
	_cabin.mesh = _cabin_mesh
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.72, 0.80, 0.92)
	glass.albedo_texture = TEX.car_glass()
	glass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	glass.metallic = 0.1
	glass.roughness = 0.05
	glass.rim_enabled = true
	glass.rim = 0.75
	glass.rim_tint = 0.5
	_cabin.material_override = glass
	_cabin.position = Vector3(0.0, 0.62, -0.15)
	add_child(_cabin)

	# Two front headlights, only for orientation while driving.
	for side in [-1.0, 1.0]:
		var light := MeshInstance3D.new()
		var light_mesh := BoxMesh.new()
		light_mesh.size = Vector3(0.35, 0.14, 0.08)
		light.mesh = light_mesh
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color(1.0, 0.97, 0.86)
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.95, 0.7)
		glow.emission_energy_multiplier = 0.7
		glow.emission_texture = TEX.light_mask_head()
		light.material_override = glow
		light.position = Vector3(side * 0.62, 0.05, -2.08)
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(light)
		_front_lamp_mats.append(glow)
		_front_lamps.append({"node": light, "side": side})

	# Two rear lamps. They glow dim red, go bright red on BRAKE, and turn white
	# when the car reverses, so the driver always sees what the car is doing.
	for side in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		var lamp_mesh := BoxMesh.new()
		lamp_mesh.size = Vector3(0.52, 0.18, 0.08)
		lamp.mesh = lamp_mesh
		var lamp_mat := StandardMaterial3D.new()
		lamp_mat.albedo_color = Color(0.45, 0.06, 0.05)
		lamp_mat.roughness = 0.35
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color(1.0, 0.12, 0.08)
		lamp_mat.emission_energy_multiplier = 0.45
		lamp_mat.emission_texture = TEX.light_mask_tail()
		lamp.material_override = lamp_mat
		lamp.position = Vector3(side * 0.62, 0.10, 2.12)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lamp)
		_brake_materials.append(lamp_mat)
		_rear_lamps.append({"node": lamp, "side": side})

	# Racing stripe along the hood and trunk. The colour comes from the car.
	_stripe = MeshInstance3D.new()
	_stripe_mesh = BoxMesh.new()
	_stripe_mesh.size = Vector3(0.34, 0.02, 4.2)
	_stripe.mesh = _stripe_mesh
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.roughness = 0.35
	stripe_mat.metallic = 0.3
	_stripe.material_override = stripe_mat
	_stripe.position = Vector3(0.0, 0.44, 0.0)
	_stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stripe)

	# Low lip spoiler on the trunk, shown only on cars that have one.
	_spoiler = MeshInstance3D.new()
	_spoiler_mesh = BoxMesh.new()
	_spoiler_mesh.size = Vector3(1.6, 0.10, 0.36)
	_spoiler.mesh = _spoiler_mesh
	var spoiler_mat := StandardMaterial3D.new()
	spoiler_mat.albedo_color = Color(0.09, 0.09, 0.11)
	spoiler_mat.albedo_texture = TEX.carbon_fiber()
	spoiler_mat.normal_texture = TEX.carbon_fiber_normal()
	spoiler_mat.roughness_texture = TEX.carbon_fiber_roughness()
	spoiler_mat.uv1_scale = Vector3(3.0, 3.0, 1.0)
	spoiler_mat.roughness = 0.45
	_spoiler.material_override = spoiler_mat
	_spoiler.position = Vector3(0.0, 0.95, 1.9)
	_spoiler.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spoiler)

	_build_lambo()


## Low-poly Lamborghini Aventador body: a wedge lofted from cross sections
## along the car length, a dark glass cabin, side intake scoops, front
## splitter, rear diffuser and a rear wing. Wheels, physics and camera stay
## on the shared car, so handling is unchanged.
func _build_lambo() -> void:
	_lambo_root = Node3D.new()
	_lambo_root.visible = false
	add_child(_lambo_root)

	# Solid glossy yellow paint. The garage paint does not change it.
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(1.0, 0.80, 0.04)
	body_mat.metallic = 0.4
	body_mat.roughness = 0.25
	body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Flat panels: skip received shadows to avoid self-shadow dither noise.
	# The body still casts its shadow on the road.
	body_mat.disable_receive_shadows = true

	# Dark glass for the windows.
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.05, 0.07, 0.10, 0.6)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.1
	glass_mat.metallic = 0.2
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Matte dark trim for intakes, splitter, diffuser and wing.
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.035, 0.035, 0.04)
	trim_mat.albedo_texture = TEX.carbon_fiber()
	trim_mat.normal_texture = TEX.carbon_fiber_normal()
	trim_mat.roughness_texture = TEX.carbon_fiber_roughness()
	trim_mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	trim_mat.roughness = 0.65
	trim_mat.metallic = 0.1
	trim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	trim_mat.disable_receive_shadows = true

	# Body wedge: [z, top y, top half-width, bottom half-width, bottom y].
	# The nose is at -Z, the tail at +Z. The ground is at y = -0.40.
	# The sides are vertical (same top and bottom half-width) so the flat
	# panels stay free of shadow acne.
	var body_slices: Array = [
		[-2.36, -0.08, 0.64, 0.64, -0.16],
		[-2.05, 0.02, 0.86, 0.86, -0.24],
		[-1.40, 0.14, 1.00, 1.00, -0.27],
		[-1.00, 0.26, 1.00, 1.00, -0.28],
		[-0.55, 0.33, 1.00, 1.00, -0.28],
		[0.35, 0.38, 1.00, 1.00, -0.28],
		[1.10, 0.43, 1.00, 1.00, -0.26],
		[1.95, 0.50, 1.00, 1.00, -0.18],
		[2.36, 0.42, 0.98, 0.98, -0.08],
	]
	_add_lambo_mesh(_lambo_root, _loft_mesh(body_slices), body_mat)

	# Glass cabin: angled windshield, flat low roof, sloped rear engine deck.
	var glass_slices: Array = [
		[-1.05, 0.28, 0.85, 0.85, 0.18],
		[-0.55, 0.52, 0.74, 0.90, 0.18],
		[-0.18, 0.72, 0.62, 0.92, 0.18],
		[0.62, 0.72, 0.60, 0.92, 0.18],
		[1.05, 0.61, 0.66, 0.90, 0.18],
		[1.62, 0.49, 0.76, 0.88, 0.18],
	]
	# Glass does not cast shadows (less self-shadow noise on the body).
	var glass_node := _add_lambo_mesh(_lambo_root, _loft_mesh(glass_slices), glass_mat)
	glass_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Dark cabin floor just above the body top, so the yellow body does not
	# show through the translucent glass. z and y follow the body top line.
	var floor_slices: Array = [
		[-1.02, 0.28], [-0.55, 0.35], [0.35, 0.40], [1.10, 0.45], [1.58, 0.50],
	]
	var cabin_floor: Array = []
	for i in floor_slices.size() - 1:
		var fa: Array = floor_slices[i]
		var fb: Array = floor_slices[i + 1]
		var faz := float(fa[0])
		var fay := float(fa[1])
		var fbz := float(fb[0])
		var fby := float(fb[1])
		var f_inside := Vector3(0.0, minf(fay, fby) - 0.15, (faz + fbz) * 0.5)
		cabin_floor.append([
			Vector3(-0.84, fay, faz), Vector3(0.84, fay, faz),
			Vector3(0.84, fby, fbz), Vector3(-0.84, fby, fbz), f_inside,
		])
	_add_lambo_mesh(_lambo_root, _quads_mesh(cabin_floor), trim_mat)

	# Yellow roof panel on top of the glass roof.
	_add_lambo_box(_lambo_root, Vector3(1.26, 0.03, 0.80), Vector3(0.0, 0.725, 0.22), body_mat)

	# Side intake scoops behind the doors, one on each side.
	var intake_quads: Array = []
	for side in [-1.0, 1.0]:
		var x: float = side * 1.035
		intake_quads.append([
			Vector3(x, -0.10, 0.38), Vector3(x, 0.24, 0.38),
			Vector3(x, 0.36, 1.18), Vector3(x, -0.12, 1.18),
			Vector3(0.0, 0.10, 0.78),
		])
	_add_lambo_mesh(_lambo_root, _quads_mesh(intake_quads), trim_mat)

	# Front splitter, rear diffuser with fins, rear wing on two posts.
	_add_lambo_box(_lambo_root, Vector3(1.62, 0.035, 0.40), Vector3(0.0, -0.27, -2.22), trim_mat)
	_add_lambo_box(_lambo_root, Vector3(1.52, 0.14, 0.20), Vector3(0.0, -0.12, 2.30), trim_mat)
	for fx in [-0.55, -0.18, 0.18, 0.55]:
		_add_lambo_box(_lambo_root, Vector3(0.03, 0.16, 0.28), Vector3(fx, -0.13, 2.34), trim_mat)
	for side in [-1.0, 1.0]:
		_add_lambo_box(_lambo_root, Vector3(0.05, 0.20, 0.12), Vector3(side * 0.60, 0.54, 2.14), trim_mat)
	_add_lambo_box(_lambo_root, Vector3(1.74, 0.04, 0.38), Vector3(0.0, 0.66, 2.20), trim_mat, -0.08)

	# Headlight and tail light bars. They join the shared lamp lists, so the
	# night beam and the brake glow still work.
	for side in [-1.0, 1.0]:
		var head_mat := StandardMaterial3D.new()
		head_mat.albedo_color = Color(1.0, 0.97, 0.86)
		head_mat.emission_enabled = true
		head_mat.emission = Color(1.0, 0.95, 0.7)
		head_mat.emission_energy_multiplier = 0.7
		head_mat.emission_texture = TEX.light_mask_head()
		var head := _add_lambo_box(_lambo_root, Vector3(0.30, 0.035, 0.14), Vector3(side * 0.56, 0.035, -2.02), head_mat, -0.30)
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_front_lamp_mats.append(head_mat)

		var tail_mat := StandardMaterial3D.new()
		tail_mat.albedo_color = Color(0.45, 0.06, 0.05)
		tail_mat.roughness = 0.35
		tail_mat.emission_enabled = true
		tail_mat.emission = Color(1.0, 0.12, 0.08)
		tail_mat.emission_energy_multiplier = 0.45
		tail_mat.emission_texture = TEX.light_mask_tail()
		var tail := _add_lambo_box(_lambo_root, Vector3(0.40, 0.06, 0.03), Vector3(side * 0.50, 0.30, 2.36), tail_mat)
		tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_brake_materials.append(tail_mat)


func _build_wheels() -> void:
	var tyre := StandardMaterial3D.new()
	# Dark rubber with a tread texture. The texture is small and shared by all
	# four wheels.
	tyre.albedo_color = Color(0.10, 0.10, 0.11)
	tyre.albedo_texture = TEX.tyre()
	tyre.roughness_texture = TEX.tyre()
	tyre.roughness = 0.9

	# Light metal rim with a five-spoke texture on the cylinder caps.
	_rim_material = StandardMaterial3D.new()
	_rim_material.albedo_color = Color(0.85, 0.87, 0.90)
	_rim_material.albedo_texture = TEX.rim()
	_rim_material.roughness_texture = TEX.rim()
	_rim_material.metallic = 0.85
	_rim_material.roughness = 0.3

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
		_hub_info.append({"hub": hub, "side": side, "front": is_front})

		# Spin node.
		var spin_node := Node3D.new()
		hub.add_child(spin_node)
		_wheels.append(spin_node)

		var wheel := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = WHEEL_RADIUS
		cylinder.bottom_radius = WHEEL_RADIUS
		cylinder.height = 0.28
		cylinder.radial_segments = 16
		wheel.mesh = cylinder
		wheel.material_override = tyre
		wheel.rotation.z = PI * 0.5  # lay the cylinder on its side
		wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin_node.add_child(wheel)

		# Rim disc, slightly wider than the tyre so the spokes show on both sides.
		var rim := MeshInstance3D.new()
		var rim_mesh := CylinderMesh.new()
		rim_mesh.top_radius = 0.26
		rim_mesh.bottom_radius = 0.26
		rim_mesh.height = 0.30
		rim_mesh.radial_segments = 16
		rim.mesh = rim_mesh
		rim.material_override = _rim_material
		rim.rotation.z = PI * 0.5
		rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin_node.add_child(rim)

		# Colored brake caliper visible behind the spokes.
		var caliper := MeshInstance3D.new()
		var caliper_mesh := BoxMesh.new()
		caliper_mesh.size = Vector3(0.12, 0.18, 0.16)
		caliper.mesh = caliper_mesh
		var caliper_mat := StandardMaterial3D.new()
		caliper_mat.albedo_color = Color(0.85, 0.12, 0.10)
		caliper_mat.metallic = 0.6
		caliper_mat.roughness = 0.35
		caliper.material_override = caliper_mat
		caliper.position = Vector3(0.0, -0.05, 0.0)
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


## One MeshInstance3D for a body decal, with the shared decal material.
func _make_decal_node() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.material_override = _decal_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = true
	add_child(node)
	return node


## Flat quad in local XY, facing -Z, with UVs inside one atlas quadrant.
func _decal_quad_mesh(rect: Rect2, w: float, h: float) -> ArrayMesh:
	var hw := w * 0.5
	var hh := h * 0.5
	var u0 := rect.position.x
	var v0 := rect.position.y
	var u1 := rect.end.x
	var v1 := rect.end.y
	var verts := PackedVector3Array([
		Vector3(-hw, hh, 0.0), Vector3(hw, hh, 0.0), Vector3(hw, -hh, 0.0),
		Vector3(-hw, hh, 0.0), Vector3(hw, -hh, 0.0), Vector3(-hw, -hh, 0.0),
	])
	var uvs := PackedVector2Array([
		Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1),
		Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1),
	])
	var normals := PackedVector3Array([
		Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1),
		Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1),
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Append one flat-shaded quad (a, b, c, d) to a SurfaceTool. The normal
## faces away from `inside`, so each face is lit on its outer side.
func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3) -> void:
	# Right-hand normal of the vertex order a, b, c.
	var n := (b - a).cross(c - a).normalized()
	var n_out: bool = n.dot((a + b + c + d) * 0.25 - inside) > 0.0
	if n_out:
		# The order is counter-clockwise seen from outside. Godot draws
		# clockwise faces as front faces, so swap two corners.
		var t := b
		b = d
		d = t
	else:
		n = -n
	for p in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.add_vertex(p)


## Build one flat-shaded mesh from a list of [a, b, c, d, inside] quads.
func _quads_mesh(quads: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in quads:
		_add_quad(st, q[0], q[1], q[2], q[3], q[4])
	return st.commit()


## Loft a closed low-poly hull from cross sections [z, top y, top half-width,
## bottom half-width, bottom y]. Each slice is a trapezoid; neighbours are
## joined by flat quads, plus a front cap and a rear cap.
func _loft_mesh(slices: Array) -> ArrayMesh:
	var quads: Array = []
	for i in slices.size() - 1:
		var a: Array = slices[i]
		var b: Array = slices[i + 1]
		var az := float(a[0])
		var ay_t := float(a[1])
		var aw_t := float(a[2])
		var aw_b := float(a[3])
		var ay_b := float(a[4])
		var bz := float(b[0])
		var by_t := float(b[1])
		var bw_t := float(b[2])
		var bw_b := float(b[3])
		var by_b := float(b[4])
		var a_tl := Vector3(-aw_t, ay_t, az)
		var a_tr := Vector3(aw_t, ay_t, az)
		var a_br := Vector3(aw_b, ay_b, az)
		var a_bl := Vector3(-aw_b, ay_b, az)
		var b_tl := Vector3(-bw_t, by_t, bz)
		var b_tr := Vector3(bw_t, by_t, bz)
		var b_br := Vector3(bw_b, by_b, bz)
		var b_bl := Vector3(-bw_b, by_b, bz)
		var inside := Vector3(0.0, (ay_t + ay_b + by_t + by_b) * 0.25, (az + bz) * 0.5)
		quads.append([a_tl, a_tr, b_tr, b_tl, inside])  # top
		quads.append([a_br, a_bl, b_bl, b_br, inside])  # bottom
		quads.append([a_bl, a_tl, b_tl, b_bl, inside])  # left (-X)
		quads.append([a_tr, a_br, b_br, b_tr, inside])  # right (+X)
	# Front and rear caps.
	var f: Array = slices[0]
	var fz := float(f[0])
	var f_t := float(f[1])
	var f_wt := float(f[2])
	var f_wb := float(f[3])
	var f_b := float(f[4])
	var f_inside := Vector3(0.0, (f_t + f_b) * 0.5, fz + 0.3)
	quads.append([Vector3(-f_wt, f_t, fz), Vector3(-f_wb, f_b, fz), Vector3(f_wb, f_b, fz), Vector3(f_wt, f_t, fz), f_inside])
	var l: Array = slices[slices.size() - 1]
	var lz := float(l[0])
	var l_t := float(l[1])
	var l_wt := float(l[2])
	var l_wb := float(l[3])
	var l_b := float(l[4])
	var l_inside := Vector3(0.0, (l_t + l_b) * 0.5, lz - 0.3)
	quads.append([Vector3(l_wt, l_t, lz), Vector3(l_wb, l_b, lz), Vector3(-l_wb, l_b, lz), Vector3(-l_wt, l_t, lz), l_inside])
	return _quads_mesh(quads)


## Add a flat-shaded mesh to the Lamborghini body group.
func _add_lambo_mesh(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	return node


## Add a simple box part to the Lamborghini body group.
func _add_lambo_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_x: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.material_override = mat
	node.position = pos
	node.rotation.x = rot_x
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	return node


## Re-read cash upgrades and paint. Called when the garage changes something.
func apply_state() -> void:
	stats = GameState.get_stats()
	var index := clampi(GameState.current_car, 0, GameState.cars.size() - 1)
	var size: Vector3 = stats.body_size
	if _shape != null and _shape.shape is BoxShape3D:
		_shape.shape.size = Vector3(size.x, 0.8, size.z)
	if _body_mesh != null:
		_body_mesh.material_override.albedo_color = stats.color
		var mesh := _body_mesh.mesh as BoxMesh
		if mesh != null:
			mesh.size = Vector3(size.x, size.y, size.z)
		_body_mesh.position.y = BODY_Y
	var top: float = BODY_Y + size.y * 0.5

	# Per-car decal atlas and mesh sizes. Paint only touches the body above.
	if _decal_material != null:
		var atlas: ImageTexture = TEX.car_atlas(index)
		_decal_material.albedo_texture = atlas
		var face_h: float = size.y * 0.94
		if _decal_front != null:
			_decal_front.mesh = _decal_quad_mesh(TEX.car_quadrant(index, "front"), size.x * 0.99, face_h)
			_decal_front.position = Vector3(0.0, BODY_Y, -(size.z * 0.5 + 0.008))
		if _decal_rear != null:
			_decal_rear.mesh = _decal_quad_mesh(TEX.car_quadrant(index, "rear"), size.x * 0.99, face_h)
			_decal_rear.position = Vector3(0.0, BODY_Y, size.z * 0.5 + 0.008)
		if _decal_right != null:
			_decal_right.mesh = _decal_quad_mesh(TEX.car_quadrant(index, "side"), size.z * 0.99, face_h)
			_decal_right.position = Vector3(size.x * 0.5 + 0.008, BODY_Y, 0.0)
		if _decal_left != null:
			_decal_left.mesh = _decal_quad_mesh(TEX.car_quadrant(index, "side"), size.z * 0.99, face_h)
			_decal_left.position = Vector3(-(size.x * 0.5 + 0.008), BODY_Y, 0.0)

	# Cabin shape and position give each car its own silhouette.
	var cabin_size: Vector3 = stats.get("cabin_size", Vector3(1.55, 0.55, 1.9))
	if _cabin_mesh != null:
		_cabin_mesh.size = cabin_size
		_cabin.position = Vector3(0.0, top + cabin_size.y * 0.5 - 0.06, float(stats.get("cabin_z", -0.15)))

	if _stripe_mesh != null:
		_stripe_mesh.size = Vector3(maxf(0.28, size.x * 0.17), 0.02, size.z - 0.10)
		_stripe.position = Vector3(0.0, top + 0.008, 0.0)
		var stripe_mat := _stripe.material_override as StandardMaterial3D
		if stripe_mat != null:
			stripe_mat.albedo_color = stats.get("stripe", Color(0.95, 0.95, 0.97))

	if _spoiler != null:
		_spoiler.visible = bool(stats.get("spoiler", false))
		_spoiler_mesh.size = Vector3(size.x * 0.86, 0.10, 0.36)
		_spoiler.position = Vector3(0.0, top + 0.06, size.z * 0.5 - 0.22)

	for info in _front_lamps:
		var node: MeshInstance3D = info.node
		node.position = Vector3(float(info.side) * (size.x * 0.5 - 0.30), top - 0.24, -(size.z * 0.5 + 0.01))
	for info in _rear_lamps:
		var node: MeshInstance3D = info.node
		node.position = Vector3(float(info.side) * (size.x * 0.5 - 0.32), top - 0.22, size.z * 0.5 + 0.01)

	for info in _hub_info:
		var hub: Node3D = info.hub
		var x: float = float(info.side) * (size.x * 0.5 - 0.03)
		var z: float = -(size.z * 0.5 - 0.72) if bool(info.front) else (size.z * 0.5 - 0.72)
		hub.position = Vector3(x, 0.0, z)

	if _rim_material != null:
		_rim_material.albedo_texture = TEX.car_rim(index)
		_rim_material.albedo_color = stats.get("rim", Color(0.85, 0.87, 0.90))

	# The Lamborghini has its own wedge body; hide the generic box parts for it.
	var is_photo := String(stats.get("custom_body", "")) != ""
	if _lambo_root != null:
		_lambo_root.visible = is_photo
	if _body_mesh != null:
		_body_mesh.visible = not is_photo
	if _cabin != null:
		_cabin.visible = (not is_photo) and not _cabin_hidden
	if _stripe != null:
		_stripe.visible = not is_photo
	if _spoiler != null:
		_spoiler.visible = (not is_photo) and bool(stats.get("spoiler", false))
	if _decal_front != null:
		_decal_front.visible = not is_photo
	if _decal_rear != null:
		_decal_rear.visible = not is_photo
	if _decal_left != null:
		_decal_left.visible = not is_photo
	if _decal_right != null:
		_decal_right.visible = not is_photo
	for info in _front_lamps:
		(info.node as Node3D).visible = not is_photo
	for info in _rear_lamps:
		(info.node as Node3D).visible = not is_photo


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


## Day-night hook: glow the headlights and turn on one short-range beam.
func set_night(factor: float) -> void:
	_night_factor = clampf(factor, 0.0, 1.0)
	if _beam != null:
		_beam.visible = _night_factor > 0.05
		_beam.light_energy = 2.6 * _night_factor
		_beam.spot_range = _beam_range
	for mat in _front_lamp_mats:
		var lamp_mat := mat as StandardMaterial3D
		if lamp_mat != null:
			lamp_mat.emission_energy_multiplier = 0.7 + 2.8 * _night_factor


## Graphics preset hook: fewer smoke puffs on low settings (0 turns smoke off).
func set_smoke_quality(amount: int) -> void:
	_smoke_amount = maxi(amount, 0)
	for smoke in _smoke:
		var particles := smoke as CPUParticles3D
		if particles != null:
			particles.amount = maxi(_smoke_amount, 1)
			if _smoke_amount <= 0:
				particles.emitting = false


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


## Cast a short ray under each wheel. True if at least one wheel touches ground.
func _probe_wheels(state: PhysicsDirectBodyState3D) -> bool:
	var space := state.get_space_state()
	for wheel in _wheels:
		var from: Vector3 = wheel.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.95, 1, [get_rid()])
		# One wheel on the ground is enough, so stop at the first hit and save
		# up to three raycasts every physics step on a phone.
		if not space.intersect_ray(query).is_empty():
			return true
	return false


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

	var smoking: bool = _smoke_amount > 0 and (wheelspin > 0.35 or slip_speed > 4.0)
	for smoke in _smoke:
		smoke.emitting = smoking and _grounded

	_update_lamps(rolling)

	_update_flip_state(delta)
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
		if _grounded and _safe_timer >= 0.4 and global_position.y < 12.0:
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


## Rear lamp feedback: red on brake or handbrake, white on reverse, dim otherwise.
func _update_lamps(forward_speed: float) -> void:
	var braking := controls_enabled and (Controls.brake > 0.0 or Controls.handbrake)
	var reversing := braking and forward_speed < -0.3
	for material in _brake_materials:
		var mat := material as StandardMaterial3D
		if mat == null:
			continue
		if reversing:
			mat.emission = Color(0.95, 0.96, 1.0)
			mat.emission_energy_multiplier = 2.2
			mat.albedo_color = Color(0.85, 0.86, 0.90)
		elif braking and forward_speed >= 0.2:
			mat.emission = Color(1.0, 0.10, 0.06)
			mat.emission_energy_multiplier = 2.1
			mat.albedo_color = Color(0.55, 0.05, 0.04)
		else:
			mat.emission = Color(1.0, 0.12, 0.08)
			mat.emission_energy_multiplier = 0.45
			mat.albedo_color = Color(0.45, 0.06, 0.05)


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


## Seat camera hook: hide the cabin box in Seat mode so the lens is clear.
func set_cabin_hidden(hidden: bool) -> void:
	if _cabin_hidden == hidden:
		return
	_cabin_hidden = hidden
	if _cabin != null:
		_cabin.visible = (not hidden) and String(stats.get("custom_body", "")) == ""


## Clean reset. Keeps the current road position when it is safe, or moves to
## the last safe spot / spawn when stuck or out of bounds. The car always ends
## upright (yaw only), lifted about 1.3 m above the floor, with zero speed.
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
	var out_of_bounds: bool = pos.y < -3.0 or absf(pos.x) > 990.0 or absf(pos.z) > 990.0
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
