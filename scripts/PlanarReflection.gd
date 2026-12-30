extends Node3D
## Real planar reflection for the sea / reservoir plane.
##
## A second camera is mirrored across the water surface (y = WATER_Y) and
## renders the world into a half-resolution SubViewport. The water shader
## samples that texture at the water pixel's screen UV. The water mesh is moved
## to render layer 2 and left out of the mirror camera so it never reflects
## itself.
##
## Desktop only: the second scene render doubles draw work, so phones skip it.

const C = preload("res://scripts/world/MapConfig.gd")

var main_camera: Camera3D = null
var world = null
var water: MeshInstance3D = null
var viewport: SubViewport = null
var mirror_camera: Camera3D = null
var enabled := false

var _mat: ShaderMaterial = null
var _check_timer := 0.0
var _water_visible := true


func setup(p_world, p_water: MeshInstance3D, p_camera: Camera3D) -> void:
	world = p_world
	water = p_water
	main_camera = p_camera
	if water != null:
		water.layers = 2
		var wm = water.mesh.material
		if wm is ShaderMaterial:
			_mat = wm
	viewport = SubViewport.new()
	viewport.name = "ReflectionViewport"
	viewport.own_world_3d = false
	viewport.transparent_bg = false
	viewport.handle_input_locally = false
	viewport.gui_disable_input = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	mirror_camera = Camera3D.new()
	mirror_camera.name = "ReflectionCamera"
	# Everything except layer 2 (water).
	mirror_camera.cull_mask = 0xFFFFF & ~(1 << 1)
	mirror_camera.current = true
	viewport.add_child(mirror_camera)
	_resize()
	if _mat != null:
		_mat.set_shader_parameter("reflection_tex", viewport.get_texture())
		_mat.set_shader_parameter("reflection_enabled", 0.0)


## Called from Game._apply_graphics. Phones keep this off.
func set_enabled(on: bool) -> void:
	enabled = on
	_check_timer = 0.0
	_water_visible = true
	if not on:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _mat != null:
			_mat.set_shader_parameter("reflection_enabled", 0.0)
	else:
		_resize()
		_update_camera()


func _resize() -> void:
	if viewport == null:
		return
	var win := get_viewport().get_visible_rect().size
	var w: int = maxi(320, int(win.x * 0.5))
	var h: int = maxi(180, int(win.y * 0.5))
	var target := Vector2i(w, h)
	if viewport.size != target:
		viewport.size = target


func _process(delta: float) -> void:
	if not enabled or main_camera == null or world == null:
		return
	_resize()
	_update_camera()
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.15
		_water_visible = _is_water_in_view()
		var mode: int = SubViewport.UPDATE_ALWAYS if _water_visible else SubViewport.UPDATE_DISABLED
		if viewport.render_target_update_mode != mode:
			viewport.render_target_update_mode = mode
		if _mat != null:
			_mat.set_shader_parameter("reflection_enabled", 1.0 if _water_visible else 0.0)


func _update_camera() -> void:
	if mirror_camera == null or main_camera == null:
		return
	var t: Transform3D = main_camera.global_transform
	var p: Vector3 = t.origin
	var plane_y: float = C.WATER_Y
	# Mirror the camera across the water plane: position Y flips, pitch flips,
	# yaw stays and roll flips. The camera stays upright, and the water shader
	# samples the result with a flipped V so the reflection comes out correct.
	var e: Vector3 = t.basis.get_euler()
	var mp := Vector3(p.x, 2.0 * plane_y - p.y, p.z)
	mirror_camera.global_transform = Transform3D(Basis.from_euler(Vector3(-e.x, e.y, -e.z)), mp)
	mirror_camera.fov = main_camera.fov
	mirror_camera.near = main_camera.near
	mirror_camera.far = main_camera.far
	mirror_camera.projection = main_camera.projection
	mirror_camera.keep_aspect = main_camera.keep_aspect


## Cheap visibility test: cast a coarse grid of camera rays onto the water
## plane and check whether the terrain below those hits is under water (or
## outside the map, where the sea is). Skips the second scene render when no
## water can be seen.
func _is_water_in_view() -> bool:
	var p: Vector3 = main_camera.global_position
	# From under the water surface the opaque water mesh is back-face culled,
	# so there is nothing to reflect.
	if p.y <= C.WATER_Y + 0.05:
		return false
	var win: Vector2 = get_viewport().get_visible_rect().size
	# Only reflect water that is near enough to show a clear mirror image.
	# At very grazing angles (far sea strip on the horizon) the effect is not
	# visible and the second scene render would be wasted.
	var far: float = minf(main_camera.far, 700.0)
	for sy in [0.40, 0.50, 0.60, 0.72, 0.84, 0.95]:
		for sx in [0.08, 0.26, 0.50, 0.74, 0.92]:
			var dir: Vector3 = main_camera.project_ray_normal(Vector2(sx * win.x, sy * win.y))
			# Ignore near-horizontal rays: a thin far water strip at grazing
			# angle shows no readable mirror image, so it is not worth a render.
			if dir.y > -0.02:
				continue
			var t: float = (C.WATER_Y - p.y) / dir.y
			if t <= 0.0 or t > far:
				continue
			# If terrain rises above the ray before it reaches the water plane,
			# the water is hidden behind ground and does not need a reflection.
			var blocked := false
			for k in [0.3, 0.55, 0.8]:
				var m: Vector3 = p + dir * (t * float(k))
				if world.height_at(m.x, m.z) > m.y - 0.15:
					blocked = true
					break
			if blocked:
				continue
			var q: Vector3 = p + dir * t
			if absf(q.x) > C.WORLD_HALF or absf(q.z) > C.WORLD_HALF:
				return true
			if world.height_at(q.x, q.z) < C.WATER_Y - 0.02:
				return true
	return false
