extends CanvasLayer
## In-game map. Tap the MAP button to open it full screen. Tap on the map to
## set a destination marker. Pinch (or mouse wheel) zooms in and out, drag pans.

signal closed

var game = null

var _panel: Control
var _map_view: Control
var _close_button: Button
var _dest_label: Label

var _zoom: float = 0.05
var _pan: Vector2 = Vector2.ZERO
var _destination: Vector2 = Vector2.ZERO
var _has_destination: bool = false

# Touch pinch state.
var _pinch_fingers: Dictionary = {}
var _pinch_start_dist: float = 0.0
var _pinch_start_zoom: float = 0.0
var _dragging: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _pan_start: Vector2 = Vector2.ZERO


func _ready() -> void:
	layer = 20
	_build()


func _build() -> void:
	_panel = Control.new()
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.visible = false
	add_child(_panel)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.10, 0.96)
	bg.anchor_left = 0.0
	bg.anchor_top = 0.0
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	_panel.add_child(bg)

	_map_view = Control.new()
	_map_view.anchor_left = 0.0
	_map_view.anchor_top = 0.0
	_map_view.anchor_right = 1.0
	_map_view.anchor_bottom = 1.0
	_map_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_view.draw.connect(_draw_map)
	_map_view.gui_input.connect(_on_map_input)
	_panel.add_child(_map_view)

	_close_button = Button.new()
	_close_button.text = "CLOSE"
	_close_button.anchor_left = 1.0
	_close_button.anchor_right = 1.0
	_close_button.anchor_top = 0.0
	_close_button.anchor_bottom = 0.0
	_close_button.offset_left = -140.0
	_close_button.offset_right = -20.0
	_close_button.offset_top = 20.0
	_close_button.offset_bottom = 70.0
	_close_button.pressed.connect(close)
	_panel.add_child(_close_button)

	_dest_label = Label.new()
	_dest_label.text = "Tap the map to set a destination."
	_dest_label.anchor_left = 0.0
	_dest_label.anchor_top = 1.0
	_dest_label.anchor_right = 1.0
	_dest_label.anchor_bottom = 1.0
	_dest_label.offset_top = -60.0
	_dest_label.offset_bottom = -20.0
	_dest_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_dest_label)


func open() -> void:
	_panel.visible = true
	_map_view.queue_redraw()


func close() -> void:
	_panel.visible = false
	closed.emit()


func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_drag_start = event.position
				_pan_start = _pan
			else:
				# Treat a short click (no drag) as a destination set.
				if (event.position - _drag_start).length() < 8.0:
					_set_destination_from_screen(event.position)
				_dragging = false
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(event.position, 1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(event.position, 0.87)
	elif event is InputEventMouseMotion and _dragging:
		_pan = _pan_start + (event.position - _drag_start)
		_map_view.queue_redraw()
	elif event is InputEventMagnifyGesture:
		_zoom_at(event.position, event.factor)
	elif event is InputEventPanGesture:
		_pan += event.delta * 40.0
		_map_view.queue_redraw()
	elif event is InputEventScreenTouch:
		if event.pressed:
			_pinch_fingers[event.index] = event.position
			if _pinch_fingers.size() == 2:
				var pts := _pinch_fingers.values()
				_pinch_start_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
				_pinch_start_zoom = _zoom
			elif _pinch_fingers.size() == 1:
				_dragging = true
				_drag_start = event.position
				_pan_start = _pan
		else:
			_pinch_fingers.erase(event.index)
			if _pinch_fingers.is_empty():
				_dragging = false
	elif event is InputEventScreenDrag:
		_pinch_fingers[event.index] = event.position
		if _pinch_fingers.size() >= 2:
			var pts := _pinch_fingers.values()
			var dist := (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			if _pinch_start_dist > 0.0:
				_zoom = clampf(_pinch_start_zoom * (dist / _pinch_start_dist), 0.01, 0.4)
				_map_view.queue_redraw()
		elif _dragging:
			_pan = _pan_start + (event.position - _drag_start)
			_map_view.queue_redraw()


func _set_destination_from_screen(screen_pos: Vector2) -> void:
	var world_pos := _screen_to_world(screen_pos)
	_destination = world_pos
	_has_destination = true
	if _dest_label != null:
		_dest_label.text = "Destination: X %.0f  Z %.0f" % [world_pos.x, world_pos.y]
	_map_view.queue_redraw()


func _zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := _screen_to_world(screen_pos)
	_zoom = clampf(_zoom * factor, 0.01, 0.4)
	var after := _screen_to_world(screen_pos)
	_pan += (after - before) * _zoom
	_map_view.queue_redraw()


func _world_to_screen(world_pos: Vector2) -> Vector2:
	var size := _map_view.size
	var center := size * 0.5
	return center + _pan + world_pos * _zoom


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	var size := _map_view.size
	var center := size * 0.5
	return (screen_pos - center - _pan) / _zoom


func _draw_map() -> void:
	if _map_view == null:
		return
	var size := _map_view.size
	# Roads.
	if game != null and game.world != null and game.world.has_method("traffic_lanes"):
		var lanes: Array = game.world.traffic_lanes()
		for lane in lanes:
			if typeof(lane) != TYPE_ARRAY:
				continue
			var pts: Array = lane
			var prev: Vector2 = Vector2.ZERO
			var have_prev := false
			for p in pts:
				var v: Vector3 = p
				var sp := _world_to_screen(Vector2(v.x, v.z))
				if have_prev:
					_map_view.draw_line(prev, sp, Color(0.45, 0.55, 0.85, 0.9), 2.0)
				prev = sp
				have_prev = true
			# close loop
			if pts.size() > 1:
				var first: Vector3 = pts[0]
				var last: Vector3 = pts[pts.size() - 1]
				var sp0 := _world_to_screen(Vector2(first.x, first.z))
				var spl := _world_to_screen(Vector2(last.x, last.z))
				if sp0.distance_to(spl) < 200.0:
					_map_view.draw_line(spl, sp0, Color(0.45, 0.55, 0.85, 0.9), 2.0)

	# Destination marker.
	if _has_destination:
		var dp := _world_to_screen(_destination)
		_map_view.draw_circle(dp, 8.0, Color(1.0, 0.3, 0.3))
		_map_view.draw_line(dp + Vector2(0, -14), dp + Vector2(0, -26), Color(1.0, 0.3, 0.3), 2.0)

	# Car marker.
	if game != null and game.car != null:
		var car_pos: Vector3 = game.car.global_position
		var cp := _world_to_screen(Vector2(car_pos.x, car_pos.z))
		_map_view.draw_circle(cp, 6.0, Color(0.3, 1.0, 0.4))
		# heading arrow
		var heading: float = game.car.rotation.y
		var tip := cp + Vector2(sin(heading), -cos(heading)) * 14.0
		_map_view.draw_line(cp, tip, Color(0.3, 1.0, 0.4), 2.0)
