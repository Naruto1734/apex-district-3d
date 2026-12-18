extends Control
## On-screen driving pads for mobile, drawn in code and handled with multi-touch.
##
## Left thumb: LEFT / RIGHT steering (auto-centers on release).
## Right thumb: GAS, BRAKE/REVERSE and DRIFT (handbrake), all separate pads so
## GAS + DRIFT or BRAKE + steer can be held at the same time.
## Pads follow the screen safe area, so they stay clear of the iPhone notch
## and Android rounded corners.

const MIN_RADIUS := 54.0
const MAX_RADIUS := 86.0

# touch index -> pad id
var _active := {}


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		release_all()
		queue_redraw()
	elif what == NOTIFICATION_PAUSED or what == NOTIFICATION_VISIBILITY_CHANGED \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()


## Clear every held pad and let go of the controls. Called on focus loss, pause
## and when a menu opens, so no pedal or steering pad can stay stuck down.
func release_all() -> void:
	Controls.clear_touch()
	if _active.is_empty():
		return
	_active.clear()
	_apply()
	queue_redraw()


## Safe-area insets in canvas units: left, right and bottom.
func _safe_insets() -> Dictionary:
	var w: float = size.x
	var h: float = size.y
	var left := 22.0
	var right := 22.0
	var bottom := 18.0
	var win := DisplayServer.window_get_size()
	if win.x > 0 and win.y > 0 and w > 0.0 and h > 0.0:
		var safe := DisplayServer.get_display_safe_area()
		if safe.size.x > 0 and safe.size.y > 0:
			var sx := w / float(win.x)
			var sy := h / float(win.y)
			left = maxf(left, float(safe.position.x) * sx + 14.0)
			right = maxf(right, float(win.x - safe.end.x) * sx + 14.0)
			bottom = maxf(bottom, float(win.y - safe.end.y) * sy + 14.0)
	return {"left": left, "right": right, "bottom": bottom}


## Returns pad_id -> {center, radius, label, color}
func _pads() -> Dictionary:
	var w: float = size.x
	var h: float = size.y
	var insets := _safe_insets()
	var left_in: float = float(insets.left)
	var right_in: float = float(insets.right)
	var bottom_in: float = float(insets.bottom)

	var radius := clampf(minf(w, h) * 0.112, MIN_RADIUS, MAX_RADIUS)
	var gas_radius := radius + 14.0
	var gap := radius * 0.32

	# Right thumb: GAS bottom-right, BRAKE left of it, DRIFT above BRAKE.
	var gas_x: float = w - right_in - 20.0 - gas_radius
	var gas_y: float = h - bottom_in - 18.0 - gas_radius
	var brake_x: float = gas_x - gas_radius - gap - radius
	var drift_radius := radius - 8.0
	var drift_x: float = brake_x
	var drift_y: float = gas_y - radius - gap - drift_radius

	# Left thumb: large LEFT / RIGHT steering pads.
	var left_x: float = left_in + 20.0 + radius
	var right_x: float = left_x + radius * 2.0 + gap

	return {
		"left": {"center": Vector2(left_x, gas_y), "radius": radius, "label": "LEFT", "color": Color(0.15, 0.45, 0.9)},
		"right": {"center": Vector2(right_x, gas_y), "radius": radius, "label": "RIGHT", "color": Color(0.15, 0.45, 0.9)},
		"throttle": {"center": Vector2(gas_x, gas_y), "radius": gas_radius, "label": "GAS", "color": Color(0.15, 0.75, 0.35)},
		"brake": {"center": Vector2(brake_x, gas_y), "radius": radius, "label": "BRAKE", "color": Color(0.85, 0.35, 0.2)},
		"handbrake": {"center": Vector2(drift_x, drift_y), "radius": drift_radius, "label": "DRIFT", "color": Color(0.8, 0.7, 0.15)},
	}


func _pad_at(point: Vector2) -> String:
	var pads := _pads()
	for id in pads:
		var pad: Dictionary = pads[id]
		if point.distance_to(pad.center) <= float(pad.radius):
			return id
	return ""


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not event.pressed:
			# Always accept a release, even if the pads were hidden meanwhile.
			if _active.has(event.index):
				_active.erase(event.index)
				_apply()
				queue_redraw()
			return
		if not visible:
			return
		var pad := _pad_at(event.position)
		if pad != "":
			_active[event.index] = pad
			_apply()
			queue_redraw()

	elif event is InputEventScreenDrag:
		if not visible:
			return
		var held: String = str(_active.get(event.index, ""))
		if held == "left" or held == "right":
			# Let a sliding finger switch between the two steering pads.
			var other := _pad_at(event.position)
			if other == "left" or other == "right":
				_active[event.index] = other
				_apply()
				queue_redraw()


func _apply() -> void:
	Controls.touch_steer_left = false
	Controls.touch_steer_right = false
	Controls.touch_throttle = false
	Controls.touch_brake = false
	Controls.touch_handbrake = false

	for index in _active:
		match _active[index]:
			"left":
				Controls.touch_steer_left = true
			"right":
				Controls.touch_steer_right = true
			"throttle":
				Controls.touch_throttle = true
			"brake":
				Controls.touch_brake = true
			"handbrake":
				Controls.touch_handbrake = true


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var pads := _pads()

	for id in pads:
		var pad: Dictionary = pads[id]
		var center: Vector2 = pad.center
		var radius: float = pad.radius
		var pressed := _active.values().has(id)

		var fill: Color = pad.color
		fill.a = 0.62 if pressed else 0.26
		draw_circle(center, radius, fill)

		var edge: Color = pad.color
		edge.a = 1.0 if pressed else 0.58
		draw_arc(center, radius, 0.0, TAU, 40, edge, 3.0, true)

		# A second ring shows that the pad is held down.
		if pressed:
			var inner: Color = pad.color
			inner = inner.lightened(0.35)
			inner.a = 0.75
			draw_arc(center, radius - 9.0, 0.0, TAU, 36, inner, 2.0, true)

		var text: String = pad.label
		var font_size := int(clampf(radius * 0.30, 16.0, 26.0))
		var text_colour := Color(1, 1, 1, 1.0 if pressed else 0.9)
		draw_string(font, center + Vector2(-radius, font_size * 0.35), text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, font_size, text_colour)
