extends Node
## Extra screen and world effects that sit on top of the core game:
##  - post-process pass: heat haze, speed motion blur, god rays with Poisson
##    scatter, cinematic colour grade (desktop only)
##  - ambient dust motes / night fireflies that follow the player
##  - low ground mist billboards (volumetric fog stand-in on Compatibility)
##  - two volumetric smoke plumes above the Sector 04 factory chimneys
##  - water ripple-strength / rain-ripple uniforms
##
## Bloom (emissive / HDR) is done by the Environment glow pass in Game.gd.

const TEX = preload("res://scripts/TextureLibrary.gd")

var game = null
var car = null
var _post_layer: CanvasLayer
var _post_rect: ColorRect
var _post_mat: ShaderMaterial
var _dust: CPUParticles3D
var _post_on := false
var _blur_on := false
var _dust_on := false
var _godrays_on := false
var _haze_on := false
var _fog_on := false
var _plumes_on := false
var _ripple_scale := 1.0
var _time := 0.0

var _fog_group: Node3D
var _fog_mat: StandardMaterial3D
var _fog_quads: Array = []
var _plumes: Array = []
var _water_mat: ShaderMaterial = null
var _smoke_tex: Texture2D = null


func setup(p_game, p_car) -> void:
	game = p_game
	car = p_car
	_smoke_tex = TEX.smoke()
	_build_post()
	_build_dust()
	_build_fog_banks()
	_build_smoke_plumes()
	if game != null and game.world != null and game.world.water != null:
		var wm = game.world.water.mesh.material
		if wm is ShaderMaterial:
			_water_mat = wm


func _build_post() -> void:
	_post_layer = CanvasLayer.new()
	_post_layer.name = "PostFXLayer"
	_post_layer.layer = 0
	add_child(_post_layer)
	_post_rect = ColorRect.new()
	_post_rect.name = "PostFX"
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = preload("res://shaders/post_fx.gdshader")
	_post_rect.material = _post_mat
	_post_layer.add_child(_post_rect)
	_post_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post_rect.visible = false


func _soft_smoke_material(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = colour
	mat.albedo_texture = _smoke_tex
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.disable_receive_shadows = true
	mat.disable_fog = true
	mat.vertex_color_use_as_albedo = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return mat


func _build_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.name = "AmbientDust"
	_dust.emitting = false
	_dust.amount = 64
	_dust.lifetime = 8.0
	_dust.preprocess = 4.0
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(24.0, 7.0, 24.0)
	_dust.direction = Vector3(0.0, 1.0, 0.0)
	_dust.spread = 180.0
	_dust.gravity = Vector3(0.25, 0.05, 0.12)
	_dust.initial_velocity_min = 0.05
	_dust.initial_velocity_max = 0.25
	_dust.scale_amount_min = 0.07
	_dust.scale_amount_max = 0.20
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.93, 0.80, 0.0))
	fade.set_color(1, Color(1.0, 0.93, 0.80, 0.0))
	fade.add_point(0.2, Color(1.0, 0.93, 0.80, 0.55))
	fade.add_point(0.8, Color(1.0, 0.93, 0.80, 0.55))
	_dust.color_ramp = fade
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.albedo_texture = _smoke_tex
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	mesh.material = mat
	_dust.mesh = mesh
	add_child(_dust)


## Low ground mist layer: a ring of large soft alpha billboards around the
## camera. This is the Compatibility stand-in for volumetric fog.
func _build_fog_banks() -> void:
	_fog_group = Node3D.new()
	_fog_group.name = "GroundMist"
	_fog_group.visible = false
	add_child(_fog_group)
	_fog_mat = _soft_smoke_material(Color(0.82, 0.88, 0.96, 0.085))
	var offsets: Array = [
		Vector3(-26.0, 0.0, -34.0), Vector3(22.0, 0.0, -48.0),
		Vector3(-44.0, 0.0, 8.0), Vector3(38.0, 0.0, 14.0),
		Vector3(-18.0, 0.0, 46.0), Vector3(28.0, 0.0, 54.0),
		Vector3(-58.0, 0.0, -20.0), Vector3(62.0, 0.0, -8.0),
	]
	for i in offsets.size():
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		mi.mesh = qm
		mi.material_override = _fog_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		_fog_group.add_child(mi)
		_fog_quads.append({
			"node": mi,
			"offset": offsets[i],
			"width": 34.0 + float((i * 7) % 23),
			"height": 11.0 + float((i * 5) % 9),
			"phase": float(i) * 1.37,
		})


## Two volumetric smoke columns from the Sector 04 factory chimney tops
## (factory at -390, -1000 with chimneys at local x = -16 and 18, z = -8,
## height 25 m above the 10 m industrial ground).
func _build_smoke_plumes() -> void:
	var spots: Array = [
		Vector3(-406.0, 35.4, -1008.0),
		Vector3(-372.0, 35.4, -1008.0),
	]
	for pos in spots:
		var p := CPUParticles3D.new()
		p.name = "SmokePlume"
		p.emitting = false
		p.amount = 30
		p.lifetime = 9.0
		p.preprocess = 5.0
		p.local_coords = false
		p.position = pos
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.9, 0.25, 0.9)
		p.direction = Vector3(0.22, 1.0, 0.10)
		p.spread = 9.0
		p.initial_velocity_min = 1.1
		p.initial_velocity_max = 2.1
		p.gravity = Vector3(0.45, 0.18, 0.14)
		p.scale_amount_min = 2.8
		p.scale_amount_max = 4.4
		var grow := Curve.new()
		grow.add_point(Vector2(0.0, 0.55))
		grow.add_point(Vector2(0.45, 1.35))
		grow.add_point(Vector2(1.0, 2.4))
		p.scale_amount_curve = grow
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.76, 0.78, 0.82, 0.0))
		ramp.set_color(1, Color(0.62, 0.65, 0.70, 0.0))
		ramp.add_point(0.10, Color(0.78, 0.80, 0.84, 0.34))
		ramp.add_point(0.55, Color(0.68, 0.71, 0.76, 0.20))
		p.color_ramp = ramp
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		qm.material = _soft_smoke_material(Color(1.0, 1.0, 1.0, 0.85))
		p.mesh = qm
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visible = false
		add_child(p)
		_plumes.append(p)


## Called from Game._apply_graphics whenever the quality preset changes.
func apply_quality(preset: int, quality: Dictionary) -> void:
	var mobile := Settings.is_mobile()
	_post_on = bool(quality.get("post", false)) and not mobile
	_blur_on = bool(quality.get("motion_blur", false)) and not mobile
	_dust_on = bool(quality.get("particles", false))
	_godrays_on = bool(quality.get("godrays", false)) and not mobile
	_haze_on = bool(quality.get("heat_haze", false)) and not mobile
	_fog_on = bool(quality.get("fog_banks", false)) and (not mobile or preset >= 2)
	_plumes_on = bool(quality.get("smoke_plumes", false)) and (not mobile or preset >= 2)
	_ripple_scale = float(quality.get("ripple", 1.0))
	if mobile:
		_ripple_scale *= 0.65
	_post_rect.visible = _post_on
	_dust.emitting = _dust_on
	if _fog_group != null:
		_fog_group.visible = _fog_on
	for p in _plumes:
		(p as CPUParticles3D).emitting = _plumes_on
		(p as CPUParticles3D).visible = false
	if _water_mat != null:
		_water_mat.set_shader_parameter("ripple_strength", _ripple_scale)
	if _post_on:
		_post_mat.set_shader_parameter("grade_strength", float(quality.get("grade", 0.75)))
		_post_mat.set_shader_parameter("vignette_strength", float(quality.get("vignette", 0.34)))
		_post_mat.set_shader_parameter("blur_strength", 0.0)
		_post_mat.set_shader_parameter("haze_strength", 0.0)
		_post_mat.set_shader_parameter("godray_strength", 0.0)
		_post_mat.set_shader_parameter("poisson_strength", 1.0)
	else:
		_post_mat.set_shader_parameter("grade_strength", 0.0)
		_post_mat.set_shader_parameter("blur_strength", 0.0)
		_post_mat.set_shader_parameter("haze_strength", 0.0)
		_post_mat.set_shader_parameter("godray_strength", 0.0)


func _process(delta: float) -> void:
	_time += delta
	if car == null or not is_instance_valid(car):
		return
	var pos: Vector3 = car.global_position
	var world = null
	if game != null:
		world = game.world
	if _dust_on:
		_dust.global_position = pos + Vector3(0.0, 4.5, 0.0)
		# Firefly glow at night, warm dust during the day.
		var night := 0.0
		if game != null and game.day_night != null:
			night = float(game.day_night.night_factor)
		_dust.color = Color(1.0, 0.93, 0.80).lerp(Color(0.85, 1.0, 0.45), night)
	if _fog_on and world != null and _fog_group != null:
		var night_f := 0.0
		if game.day_night != null:
			night_f = float(game.day_night.night_factor)
		_fog_mat.albedo_color = Color(0.82, 0.88, 0.96).lerp(Color(0.30, 0.36, 0.50), night_f)
		_fog_mat.albedo_color.a = 0.085 * (1.0 - night_f * 0.45)
		for item in _fog_quads:
			var node: MeshInstance3D = item.node
			var off: Vector3 = item.offset
			var ph: float = float(item.phase)
			var drift := _time * 0.55 + ph
			var x: float = pos.x + off.x + sin(drift * 0.21 + ph) * 5.0
			var z: float = pos.z + off.z + cos(drift * 0.17 + ph * 1.7) * 5.0
			var gy: float = 0.0
			if world.has_method("height_at"):
				gy = maxf(float(world.height_at(x, z)), 0.0)
			var h: float = float(item.height)
			node.scale = Vector3(float(item.width), h, 1.0)
			node.global_position = Vector3(x, gy + h * 0.30, z)
			node.visible = true
	if not _fog_on and _fog_group != null:
		for item in _fog_quads:
			(item.node as MeshInstance3D).visible = false
	if _plumes_on:
		for p in _plumes:
			var node: CPUParticles3D = p
			node.visible = node.global_position.distance_to(pos) < 1200.0
	if _water_mat != null and game != null and game.has_method("is_raining"):
		_water_mat.set_shader_parameter("rain_ripples", 1.0 if game.is_raining() else 0.0)
	if not _post_on:
		return
	var night := 0.0
	if game.day_night != null:
		night = float(game.day_night.night_factor)
	# Speed motion blur.
	var strength := 0.0
	if _blur_on:
		var speed: float = absf(float(car.get("speed_kmh")))
		strength = clampf((speed - 45.0) / 190.0, 0.0, 1.0)
		if bool(car.get("nitro_boosting")):
			strength = minf(1.0, strength + 0.18)
	_post_mat.set_shader_parameter("blur_strength", strength)
	# Heat haze: strongest on hot sunny roads, off at night and in rain.
	var rain := false
	if game.has_method("is_raining"):
		rain = bool(game.is_raining())
	var sun_elev := 0.5
	var sun_col := Color(1.0, 0.88, 0.66)
	if game != null and game.day_night != null:
		sun_elev = float(game.day_night.sun_direction.y)
		if game.sun != null:
			sun_col = game.sun.light_color
	var haze := 0.0
	if _haze_on and not rain:
		haze = smoothstep(-0.04, 0.22, sun_elev) * (0.60 + 0.30 * clampf(sun_elev, 0.0, 1.0))
	_post_mat.set_shader_parameter("haze_strength", haze)
	# God rays: sun must be ahead of the camera and near the horizon.
	var gr := 0.0
	var sun_screen := Vector2(0.5, 0.2)
	if _godrays_on and not rain and game != null and game.camera_rig != null and game.camera_rig.camera != null:
		var cam: Camera3D = game.camera_rig.camera
		var to_sun: Vector3 = game.day_night.sun_direction if game.day_night != null else Vector3.UP
		var fwd: Vector3 = -cam.global_transform.basis.z
		var facing: float = fwd.dot(to_sun)
		if facing > 0.08 and to_sun.y > -0.02:
			var vsize: Vector2 = get_viewport().get_visible_rect().size
			var scr: Vector2 = cam.unproject_position(cam.global_position + to_sun * 2000.0)
			sun_screen = Vector2(scr.x / maxf(vsize.x, 1.0), scr.y / maxf(vsize.y, 1.0))
			if sun_screen.x > -0.08 and sun_screen.x < 1.08 and sun_screen.y > -0.12 and sun_screen.y < 1.12:
				var low := 1.0 - smoothstep(0.26, 0.72, clampf(sun_elev, 0.0, 1.0))
				gr = low * clampf((facing - 0.08) / 0.45, 0.0, 1.0) * 0.62 * (1.0 - night * 0.85)
	_post_mat.set_shader_parameter("sun_screen", sun_screen)
	_post_mat.set_shader_parameter("godray_color", sun_col)
	_post_mat.set_shader_parameter("godray_strength", gr)
