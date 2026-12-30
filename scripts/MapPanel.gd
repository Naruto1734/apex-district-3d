extends CanvasLayer
## In-game map. Tap the MAP button to open it full screen.
##
## Rendering: a dedicated SubViewport (own World3D) holds a top-down
## orthographic Camera3D whose cull mask only sees the map visual layer. The
## road network is built once as flat coloured ribbons on that layer and the
## viewport is displayed as the map texture. Crisp 2D pins (car, landmarks,
## destination) are drawn in a canvas overlay on top.
##
## Input: tap to set a destination, drag to pan, pinch or mouse wheel to zoom.

signal closed

const MAP_LAYER := 1 << 19          # visual layer 20: map-only geometry
const CAM_HEIGHT := 800.0
const MIN_SPAN := 260.0
const MAX_SPAN := 6400.0
const DEFAULT_SPAN := 1700.0
const WORLD_MIN := -3040.0
const WORLD_MAX := 3040.0

const LANDMARKS: Array = [
	{"name": "GARAGE", "pos": Vector2(1750.0, 1330.0), "color": Color(1.0, 0.82, 0.30)},
	{"name": "SPEED TRAP", "pos": Vector2(2200.0, 1240.0), "color": Color(0.35, 0.90, 1.0)},
	{"name": "STADIUM", "pos": Vector2(1210.0, 1870.0), "color": Color(0.82, 0.62, 1.0)},
	{"name": "HARBOR", "pos": Vector2(2620.0, 1330.0), "color": Color(0.55, 0.86, 1.0)},
	{"name": "INDUSTRIAL", "pos": Vector2(-130.0, -1000.0), "color": Color(1.0, 0.62, 0.36)},
	{"name": "AIRBASE", "pos": Vector2(-1900.0, 2040.0), "color": Color(0.72, 0.78, 0.88)},
	{"name": "QUARRY", "pos": Vector2(-1242.0, -70.0), "color": Color(1.0, 0.76, 0.52)},
	{"name": "RUINS", "pos": Vector2(-2414.0, 515.0), "color": Color(1.0, 0.70, 0.45)},
]

var game = null

var _panel: Control
var _map_container: SubViewportContainer
var _map_viewport: SubViewport
var _map_root: Node3D
var _map_camera: Camera3D
var _map_mesh_node: MeshInstance3D
var _overlay: Control
var _close_button: Button
var _dest_label: Label
var _zoom_label: Label

var _center: Vector2 = Vector2(1660.0, 1330.0)
var _span: float = DEFAULT_SPAN
var _destination := Vector2.ZERO
var _has_destination: bool = false
var _map_built := false
var _map_has_roads := false
var _home_set := false

# Touch / drag / pinch state.
var _pinch_fingers: Dictionary = {}
var _pinch_start_dist: float = 0.0
var _pinch_start_span: float = DEFAULT_SPAN
var _dragging: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _center_start: Vector2 = Vector2.ZERO
var _drag_moved: float = 0.0


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _process(_delta: float) -> void:
	if _panel != null and _panel.visible and _overlay != null:
		_overlay.queue_redraw()


func _build() -> void:
	_panel = Control.new()
	_panel.name = "MapPanelRoot"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.visible = false
	add_child(_panel)

	var bg := ColorRect.new()
	bg.color = Color(0.030, 0.042, 0.064, 0.98)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(bg)

	# --- SubViewport map render ---------------------------------------------
	_map_container = SubViewportContainer.new()
	_map_container.name = "MapViewportContainer"
	_map_container.stretch = true
	_map_container.stretch_shrink = 1
	_map_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_panel.add_child(_map_container)

	_map_viewport = SubViewport.new()
	_map_viewport.name = "MapViewport"
	_map_viewport.own_world_3d = true
	_map_viewport.transparent_bg = false
	_map_viewport.handle_input_locally = false
	_map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_map_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_map_viewport.size = Vector2i(1280, 720)
	_map_container.add_child(_map_viewport)

	_map_root = Node3D.new()
	_map_root.name = "MapRoot"
	_map_viewport.add_child(_map_root)

	_map_camera = Camera3D.new()
	_map_camera.name = "MapCamera"
	_map_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_map_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_map_camera.size = _span
	_map_camera.near = 1.0
	_map_camera.far = CAM_HEIGHT * 2.0
	_map_camera.cull_mask = MAP_LAYER
	_map_camera.position = Vector3(_center.x, CAM_HEIGHT, _center.y)
	_map_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_map_camera.current = true
	_map_root.add_child(_map_camera)

	# --- 2D overlay: pins, destination, grid, input --------------------------
	_overlay = Control.new()
	_overlay.name = "MapOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.clip_contents = true
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.draw.connect(_draw_overlay)
	_overlay.gui_input.connect(_on_map_input)
	_panel.add_child(_overlay)

	# Top header strip.
	var top_bar := ColorRect.new()
	top_bar.color = Color(0.030, 0.045, 0.070, 0.88)
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 72.0
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(top_bar)

	var title := Label.new()
	title.text = "MAP   NOVA CAPITAL DISTRICT"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("outline_size", 4)
	title.offset_left = 26.0
	title.offset_top = 16.0
	title.offset_right = 720.0
	title.offset_bottom = 56.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(title)

	_zoom_label = Label.new()
	_zoom_label.text = ""
	_zoom_label.add_theme_font_size_override("font_size", 17)
	_zoom_label.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90))
	_zoom_label.offset_left = 26.0
	_zoom_label.offset_top = 48.0
	_zoom_label.offset_right = 760.0
	_zoom_label.offset_bottom = 70.0
	_zoom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_zoom_label)

	_close_button = Button.new()
	_close_button.text = "CLOSE"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.add_theme_font_size_override("font_size", 20)
	_close_button.anchor_left = 1.0
	_close_button.anchor_right = 1.0
	_close_button.anchor_top = 0.0
	_close_button.anchor_bottom = 0.0
	_close_button.offset_left = -156.0
	_close_button.offset_right = -20.0
	_close_button.offset_top = 14.0
	_close_button.offset_bottom = 58.0
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.075, 0.105, 0.145, 0.95)
	normal.border_color = Color(0.38, 0.62, 0.90, 0.85)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(10)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.11, 0.16, 0.22, 0.98)
	hover.border_color = Color(0.62, 0.84, 1.0, 1.0)
	_close_button.add_theme_stylebox_override("normal", normal)
	_close_button.add_theme_stylebox_override("hover", hover)
	_close_button.add_theme_stylebox_override("pressed", hover)
	_close_button.add_theme_color_override("font_color", Color(0.90, 0.95, 1.0))
	_close_button.pressed.connect(close)
	_panel.add_child(_close_button)

	var pill := PanelContainer.new()
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(0.035, 0.052, 0.078, 0.90)
	pill_style.border_color = Color(0.28, 0.40, 0.56, 0.85)
	pill_style.set_border_width_all(1)
	pill_style.set_corner_radius_all(12)
	pill_style.content_margin_left = 18.0
	pill_style.content_margin_right = 18.0
	pill_style.content_margin_top = 8.0
	pill_style.content_margin_bottom = 8.0
	pill.add_theme_stylebox_override("panel", pill_style)
	pill.anchor_left = 0.5
	pill.anchor_right = 0.5
	pill.anchor_top = 1.0
	pill.anchor_bottom = 1.0
	pill.offset_left = -330.0
	pill.offset_right = 330.0
	pill.offset_top = -62.0
	pill.offset_bottom = -16.0
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(pill)

	_dest_label = Label.new()
	_dest_label.text = "TAP THE MAP TO SET A DESTINATION"
	_dest_label.add_theme_font_size_override("font_size", 18)
	_dest_label.add_theme_color_override("font_color", Color(0.90, 0.94, 1.0))
	_dest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dest_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(_dest_label)


# ------------------------------------------------------------- open / close --

func open() -> void:
	_ensure_map()
	if not _home_set:
		_center_on_car_or_home()
		_home_set = true
	_sync_camera()
	_panel.visible = true
	_map_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_update_dest_label()
	_overlay.queue_redraw()


func close() -> void:
	_panel.visible = false
	_map_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_dragging = false
	_pinch_fingers.clear()
	closed.emit()


func _center_on_car_or_home() -> void:
	if game != null and game.car != null:
		var car_pos: Vector3 = game.car.global_position
		_center = Vector2(car_pos.x, car_pos.z)
	else:
		_center = Vector2(1660.0, 1330.0)
	_span = DEFAULT_SPAN


func _sync_camera() -> void:
	if _map_camera != null:
		_map_camera.position = Vector3(_center.x, CAM_HEIGHT, _center.y)
		_map_camera.size = _span
	if _zoom_label != null:
		_zoom_label.text = "TAP: DESTINATION   -   DRAG: PAN   -   PINCH / WHEEL: ZOOM   -   VIEW %.0f m" % _span


# ----------------------------------------------------------- map 3D build --

func _ensure_map() -> void:
	if _map_built and _map_has_roads:
		return
	_build_map_geometry()
	_map_built = true


func _build_map_geometry() -> void:
	for child in _map_root.get_children():
		if child != _map_camera:
			child.queue_free()

	# Ground slab.
	var ground := MeshInstance3D.new()
	ground.name = "MapGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(18000.0, 18000.0)
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.albedo_color = Color(0.070, 0.095, 0.140)
	gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	gmat.disable_fog = true
	plane.material = gmat
	ground.mesh = plane
	ground.position = Vector3(0.0, -8.0, 0.0)
	ground.layers = MAP_LAYER
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_root.add_child(ground)

	# City district highlight.
	var city := MeshInstance3D.new()
	city.name = "MapCityDistrict"
	var cplane := PlaneMesh.new()
	cplane.size = Vector2(1500.0, 1680.0)
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.albedo_color = Color(0.105, 0.140, 0.196)
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cmat.disable_fog = true
	cplane.material = cmat
	city.mesh = cplane
	city.position = Vector3(1660.0, -6.0, 1330.0)
	city.layers = MAP_LAYER
	city.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_root.add_child(city)

	# Water hint: reservoir disc.
	var reservoir := MeshInstance3D.new()
	reservoir.name = "MapReservoir"
	var rmesh := CylinderMesh.new()
	rmesh.top_radius = 300.0
	rmesh.bottom_radius = 300.0
	rmesh.height = 2.0
	rmesh.radial_segments = 32
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.085, 0.215, 0.320)
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.disable_fog = true
	rmesh.material = rmat
	reservoir.mesh = rmesh
	reservoir.position = Vector3(100.0, -5.0, 470.0)
	reservoir.layers = MAP_LAYER
	reservoir.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_root.add_child(reservoir)

	# Road ribbons from the real road network.
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var routes: Array = []
	var world = game.world if game != null else null
	if world != null and world.get("roads") != null:
		routes = world.roads.routes
	_map_has_roads = not routes.is_empty()
	for ri in routes.size():
		var r: Dictionary = routes[ri]
		var pts: PackedVector2Array = r.get("pts", PackedVector2Array())
		var count: int = int(r.get("count", pts.size() - 1))
		if pts.size() < 2 or count < 1:
			continue
		var cls: String = String(r.get("cls", "rural"))
		var width := 17.0
		var col := Color(0.62, 0.70, 0.82)
		match cls:
			"highway":
				width = 32.0
				col = Color(1.0, 0.72, 0.34)
			"avenue":
				width = 24.0
				col = Color(0.84, 0.90, 0.98)
			"runway":
				width = 46.0
				col = Color(0.92, 0.95, 1.0)
			"taxiway":
				width = 22.0
				col = Color(0.70, 0.77, 0.88)
			"dirt":
				width = 15.0
				col = Color(0.80, 0.60, 0.38)
			"rural":
				width = 16.0
				col = Color(0.56, 0.74, 0.62)
			"industrial":
				width = 16.0
				col = Color(0.74, 0.68, 0.58)
			_:
				width = 16.0
				col = Color(0.62, 0.70, 0.82)
		var stride: int = maxi(1, int(ceil(float(count) / 240.0)))
		var base_y: float = 2.0 + float(ri) * 0.04
		var i0 := 0
		for i in range(stride, count + 1, stride):
			_add_ribbon_segment(verts, norms, cols, idx, pts, i0, mini(i, pts.size() - 1), width, base_y, col)
			i0 = i
		if i0 < count:
			_add_ribbon_segment(verts, norms, cols, idx, pts, i0, mini(count, pts.size() - 1), width, base_y, col)

	var mesh := ArrayMesh.new()
	if not verts.is_empty():
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.disable_fog = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		mesh.surface_set_material(0, mat)
	_map_mesh_node = MeshInstance3D.new()
	_map_mesh_node.name = "MapRoads"
	_map_mesh_node.mesh = mesh
	_map_mesh_node.layers = MAP_LAYER
	_map_mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_map_root.add_child(_map_mesh_node)


func _add_ribbon_segment(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array,
		pts: PackedVector2Array, ia: int, ib: int, width: float, y: float, col: Color) -> void:
	if ia < 0 or ib >= pts.size() or ia >= ib:
		return
	var a: Vector2 = pts[ia]
	var b: Vector2 = pts[ib]
	var dir := b - a
	if dir.length() < 0.01:
		return
	dir = dir.normalized()
	var right := Vector2(-dir.y, dir.x) * (width * 0.5)
	var base := verts.size()
	# Winding faces up (+Y). Material is double-sided, so either order is safe.
	verts.append(Vector3(a.x - right.x, y, a.y - right.y))
	verts.append(Vector3(b.x - right.x, y, b.y - right.y))
	verts.append(Vector3(b.x + right.x, y, b.y + right.y))
	verts.append(Vector3(a.x + right.x, y, a.y + right.y))
	for i in 4:
		norms.append(Vector3.UP)
		cols.append(col)
	idx.append(base)
	idx.append(base + 1)
	idx.append(base + 2)
	idx.append(base)
	idx.append(base + 2)
	idx.append(base + 3)


# ------------------------------------------------------------- coordinates --

func _ppm() -> float:
	return maxf(_overlay.size.y, 1.0) / _span


func _clamp_center(c: Vector2) -> Vector2:
	return Vector2(clampf(c.x, WORLD_MIN, WORLD_MAX), clampf(c.y, WORLD_MIN, WORLD_MAX))


func _world_to_screen(world_pos: Vector2) -> Vector2:
	var c := _overlay.size * 0.5
	return c + (world_pos - _center) * _ppm()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	var c := _overlay.size * 0.5
	return _center + (screen_pos - c) / _ppm()


func _pan_to(c: Vector2) -> void:
	_center = _clamp_center(c)
	_sync_camera()
	_overlay.queue_redraw()


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := _screen_to_world(screen_pos)
	_span = clampf(_span / factor, MIN_SPAN, MAX_SPAN)
	_sync_camera()
	var after := _screen_to_world(screen_pos)
	_pan_to(_center + (before - after))


# ----------------------------------------------------------------- input --

func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_drag_start = event.position
				_center_start = _center
				_drag_moved = 0.0
			else:
				if _dragging and _drag_moved < 8.0:
					_set_destination_from_screen(event.position)
				_dragging = false
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom_at(event.position, 1.18)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom_at(event.position, 0.85)
	elif event is InputEventMouseMotion and _dragging:
		var delta_px: Vector2 = event.position - _drag_start
		_drag_moved = maxf(_drag_moved, delta_px.length())
		_pan_to(_center_start - delta_px / _ppm())
	elif event is InputEventMagnifyGesture:
		_zoom_at(event.position, event.factor)
	elif event is InputEventPanGesture:
		_pan_to(_center + event.delta * _span / maxf(_overlay.size.y, 1.0) * 40.0)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_pinch_fingers[event.index] = event.position
			if _pinch_fingers.size() == 1:
				_dragging = true
				_drag_start = event.position
				_center_start = _center
				_drag_moved = 0.0
			elif _pinch_fingers.size() == 2:
				_dragging = false
				var pts := _pinch_fingers.values()
				_pinch_start_dist = maxf((pts[0] as Vector2).distance_to(pts[1] as Vector2), 1.0)
				_pinch_start_span = _span
		else:
			_pinch_fingers.erase(event.index)
			if _pinch_fingers.is_empty():
				if _dragging and _drag_moved < 12.0:
					_set_destination_from_screen(event.position)
				_dragging = false
	elif event is InputEventScreenDrag:
		_pinch_fingers[event.index] = event.position
		if _pinch_fingers.size() >= 2:
			var pts2 := _pinch_fingers.values()
			var dist := maxf((pts2[0] as Vector2).distance_to(pts2[1] as Vector2), 1.0)
			var mid: Vector2 = ((pts2[0] as Vector2) + (pts2[1] as Vector2)) * 0.5
			var before := _screen_to_world(mid)
			_span = clampf(_pinch_start_span * (_pinch_start_dist / dist), MIN_SPAN, MAX_SPAN)
			_sync_camera()
			var after := _screen_to_world(mid)
			_pan_to(_center + (before - after))
		elif _dragging:
			var d2: Vector2 = event.position - _drag_start
			_drag_moved = maxf(_drag_moved, d2.length())
			_pan_to(_center_start - d2 / _ppm())


func _set_destination_from_screen(screen_pos: Vector2) -> void:
	var world_pos := _screen_to_world(screen_pos)
	world_pos.x = clampf(world_pos.x, -3000.0, 3000.0)
	world_pos.y = clampf(world_pos.y, -3000.0, 3000.0)
	_destination = world_pos
	_has_destination = true
	_update_dest_label()
	_overlay.queue_redraw()


func _update_dest_label() -> void:
	if _dest_label == null:
		return
	if not _has_destination:
		_dest_label.text = "TAP THE MAP TO SET A DESTINATION"
		return
	var txt := "DESTINATION   X %.0f   Z %.0f" % [_destination.x, _destination.y]
	if game != null and game.car != null:
		var c: Vector3 = game.car.global_position
		txt += "   -   %.0f m" % Vector2(c.x, c.z).distance_to(_destination)
	_dest_label.text = txt


# --------------------------------------------------------------- overlay --

func _draw_overlay() -> void:
	if _overlay == null or _overlay.size.x <= 1.0:
		return
	var size := _overlay.size
	var ppm := _ppm()
	var half_w: Vector2 = size * 0.5 / ppm
	var view_min: Vector2 = _center - half_w
	var view_max: Vector2 = _center + half_w

	# 500 m grid.
	var step := 500.0
	var gcol := Color(0.55, 0.68, 0.88, 0.075)
	var gx: float = ceil(maxf(view_min.x, -3000.0) / step) * step
	while gx <= minf(view_max.x, 3000.0):
		var sx: float = _world_to_screen(Vector2(gx, _center.y)).x
		_overlay.draw_line(Vector2(sx, 0.0), Vector2(sx, size.y), gcol, 1.0)
		gx += step
	var gz: float = ceil(maxf(view_min.y, -3000.0) / step) * step
	while gz <= minf(view_max.y, 3000.0):
		var sy: float = _world_to_screen(Vector2(_center.x, gz)).y
		_overlay.draw_line(Vector2(0.0, sy), Vector2(size.x, sy), gcol, 1.0)
		gz += step
	# Map border.
	var b0: Vector2 = _world_to_screen(Vector2(-3000.0, -3000.0))
	var b1: Vector2 = _world_to_screen(Vector2(3000.0, 3000.0))
	_overlay.draw_rect(Rect2(b0, b1 - b0), Color(0.42, 0.58, 0.82, 0.55), false, 2.0)

	var font: Font = ThemeDB.fallback_font
	var margin := 60.0
	var view_rect := Rect2(Vector2(-margin, -margin), size + Vector2(margin * 2.0, margin * 2.0))

	# Landmark pins.
	for lm in LANDMARKS:
		var sp := _world_to_screen(lm.pos as Vector2)
		if not view_rect.has_point(sp):
			continue
		var col: Color = lm.color
		_overlay.draw_circle(sp, 7.5, Color(0.02, 0.03, 0.05, 0.92))
		_overlay.draw_circle(sp, 5.0, col)
		var label: String = String(lm.name)
		var lpos := sp + Vector2(10.0, 5.0)
		_overlay.draw_string_outline(font, lpos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, 3, Color(0.02, 0.03, 0.05, 0.92))
		_overlay.draw_string(font, lpos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, Color(0.90, 0.94, 0.99, 0.95))

	# Route line and destination pin.
	var car_screen := Vector2.ZERO
	var have_car := game != null and game.car != null
	if have_car:
		var car_pos: Vector3 = game.car.global_position
		car_screen = _world_to_screen(Vector2(car_pos.x, car_pos.z))
	if _has_destination:
		var dp := _world_to_screen(_destination)
		if have_car:
			_overlay.draw_dashed_line(car_screen, dp, Color(1.0, 0.42, 0.36, 0.55), 2.0, 10.0)
		_overlay.draw_line(dp, dp + Vector2(0.0, -20.0), Color(1.0, 0.42, 0.36, 0.95), 3.0, true)
		_overlay.draw_circle(dp, 10.5, Color(0.06, 0.03, 0.04, 0.95))
		_overlay.draw_circle(dp, 7.5, Color(1.0, 0.36, 0.30))
		_overlay.draw_arc(dp, 7.5, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.95), 1.5, true)
		var dlabel := "DESTINATION"
		var dpos := dp + Vector2(14.0, -22.0)
		_overlay.draw_string_outline(font, dpos, dlabel, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, 3, Color(0.02, 0.03, 0.05, 0.92))
		_overlay.draw_string(font, dpos, dlabel, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color(1.0, 0.62, 0.56, 1.0))

	# Car marker: green arrow pointing along the car heading.
	if have_car:
		var heading: float = float(game.car.rotation.y)
		var fwd := Vector2(-sin(heading), -cos(heading))
		var side := Vector2(-fwd.y, fwd.x)
		var tip := car_screen + fwd * 19.0
		var bl := car_screen - fwd * 10.0 - side * 9.0
		var br := car_screen - fwd * 10.0 + side * 9.0
		var tri := PackedVector2Array([tip, br, bl])
		_overlay.draw_colored_polygon(PackedVector2Array([tip + fwd * 3.0, br - fwd * 2.0 - side * 2.0, bl - fwd * 2.0 + side * 2.0]), Color(0.03, 0.06, 0.04, 0.95))
		_overlay.draw_colored_polygon(tri, Color(0.38, 1.0, 0.55))
		var you_pos := car_screen + Vector2(14.0, 20.0)
		_overlay.draw_string_outline(font, you_pos, "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, 3, Color(0.02, 0.03, 0.05, 0.92))
		_overlay.draw_string(font, you_pos, "YOU", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, Color(0.72, 1.0, 0.80, 1.0))
