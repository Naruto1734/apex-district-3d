extends Control
## On-screen driving pads, drawn in code and handled with multi-touch.
##
## Pads: steer left, steer right, throttle, brake/reverse, handbrake.
## With "emulate_touch_from_mouse" enabled in project.godot, the mouse can press
## them too, which is handy for quick desktop tests.

const PAD_RADIUS := 62.0

# touch index -> pad id
var _active := {}


func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


## Returns pad_id -> {center, radius, label, color}
func _pads() -> Dictionary:
	var w: float = size.x
	var h: float = size.y
	return {
		"left": {"center": Vector2(112.0, h - 108.0), "radius": PAD_RADIUS, "label": "LEFT", "color": Color(0.15, 0.45, 0.9)},
		"right": {"center": Vector2(250.0, h - 108.0), "radius": PAD_RADIUS, "label": "RIGHT", "color": Color(0.15, 0.45, 0.9)},
		"throttle": {"center": Vector2(w - 108.0, h - 108.0), "radius": PAD_RADIUS + 14.0, "label": "GAS", "color": Color(0.15, 0.75, 0.35)},
		"brake": {"center": Vector2(w - 244.0, h - 108.0), "radius": PAD_RADIUS, "label": "BRAKE", "color": Color(0.85, 0.35, 0.2)},
		"handbrake": {"center": Vector2(w - 108.0, h - 246.0), "radius": PAD_RADIUS - 8.0, "label": "DRIFT", "color": Color(0.8, 0.7, 0.15)},
	}


func _pad_at(point: Vector2) -> String:
	var pads := _pads()
	for id in pads:
		var pad: Dictionary = pads[id]
		if point.distance_to(pad.center) <= float(pad.radius):
			return id
	return ""


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			var pad := _pad_at(event.position)
			if pad != "":
				_active[event.index] = pad
				_apply()
				queue_redraw()
		elif _active.has(event.index):
			_active.erase(event.index)
			_apply()
			queue_redraw()

	elif event is InputEventScreenDrag:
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
		fill.a = 0.55 if pressed else 0.28
		draw_circle(center, radius, fill)

		var edge: Color = pad.color
		edge.a = 0.95 if pressed else 0.6
		draw_arc(center, radius, 0.0, TAU, 40, edge, 3.0, true)

		var text: String = pad.label
		draw_string(font, center + Vector2(-radius, 6.0), text, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 18, Color(1, 1, 1, 0.9))
