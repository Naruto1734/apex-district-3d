extends CanvasLayer
## Mobile HUD: speed, cash, quest line, a compact top bar (GARAGE, CAMERA,
## RADIO, RESET, PAUSE), a dedicated hold-to-boost NITRO button with its own
## charge meter, touch pads and the garage / shop modal.
## All nodes are made in code, so there is no UI scene. There are no desktop
## key hints on screen: the touch pads are the only driving controls shown.

signal pause_pressed
signal reset_pressed

const UI_ACCENT := Color(0.36, 0.68, 0.98)
const UI_TEXT := Color(0.86, 0.89, 0.93)
const UI_MUTED := Color(0.56, 0.62, 0.70)
const UI_PANEL_BG := Color(0.052, 0.068, 0.094, 0.95)
const UI_CARD_BG := Color(0.082, 0.104, 0.136, 0.96)
const UI_CARD_HOVER := Color(0.112, 0.146, 0.190, 0.98)
const UI_BORDER := Color(0.22, 0.28, 0.36, 0.95)
const PAINT_NAMES: Array = ["FACTORY", "CRIMSON RED", "COBALT BLUE", "SIGNAL YELLOW"]

var game = null

var _left_box: VBoxContainer
var _speed_label: Label
var _cash_label: Label
var _status_label: Label
var _quest_label: Label
var _version_label: Label
var _toast_label: Label
var _panel: PanelContainer
var _garage_backdrop: ColorRect
var _panel_cash: Label
var _owned_label: Label
var _paint_label: Label
var _car_buttons: Array = []
var _paint_buttons: Array = []
var _engine_button: Button
var _tire_button: Button
var _message: Label
var _touch: Control
var _garage_button: Button
var _camera_button: Button
var _radio_button: Button
var _pause_button: Button
var _reset_button: Button
var _nitro_button: Button
var _nitro_label: Label
var _nitro_track: ColorRect
var _nitro_fill: ColorRect
var _nitro_shown := -1.0
var _nitro_boost_shown := false
var _nitro_bar: ProgressBar
var _damage_bar: ProgressBar
var _debug_label: Label
var _toast_time := 0.0
var _map_button: Button
var _map_panel = null
var _top_buttons: Array = []
var _last_speed := -1
var _last_status := ""


func _ready() -> void:
	_build_hud()
	_build_garage_panel()
	_build_touch_pads()

	GameState.cash_changed.connect(func(_value: int) -> void: refresh())
	GameState.garage_changed.connect(refresh)
	_map_panel = preload("res://scripts/MapPanel.gd").new()
	_map_panel.game = game
	add_child(_map_panel)
	if not get_viewport().size_changed.is_connected(_layout_safe):
		get_viewport().size_changed.connect(_layout_safe)
	_layout_safe()
	refresh()


func _process(delta: float) -> void:
	# While the lobby hides the HUD, do no label work at all.
	if not visible:
		return
	if game != null and game.car != null:
		# Only rewrite a label when its text really changes. Text shaping every
		# frame is costly on an older phone, and speed stays on the same number
		# for many frames at a time.
		var speed_now := int(game.car.speed_kmh)
		if speed_now != _last_speed:
			_last_speed = speed_now
			_speed_label.text = "%d km/h" % speed_now
		if _panel.visible == false:
			var status_now: String = game.get_status_text()
			if status_now != _last_status:
				_last_status = status_now
				_status_label.text = status_now
	# Nitro and damage bars, and the NITRO button charge meter.
	if game != null and game.car != null:
		_nitro_bar.value = game.car.nitro_amount * 100.0
		_damage_bar.value = game.car.damage * 100.0
		_refresh_nitro_button()

	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			_toast_label.text = ""

	if _debug_label.visible and game != null and game.car != null:
		var pos: Vector3 = game.car.global_position
		var render_scale: float = float(game.get_render_scale()) if game.has_method("get_render_scale") else 1.0
		_debug_label.text = "DEBUG  %d FPS  SCALE %.2f   X %.1f  Z %.1f   Y %.1f   NPC %d   TIME %s" % [
			Engine.get_frames_per_second(), render_scale, pos.x, pos.z, pos.y, game.get_active_npc_count(),
			game.get_time_text() if game.has_method("get_time_text") else "--:--",
		]


# --------------------------------------------------------------------- HUD --

func _build_hud() -> void:
	# Left column: speed, cash, quest, build tag and the hidden debug line.
	_left_box = VBoxContainer.new()
	_left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_box.add_theme_constant_override("separation", 2)
	add_child(_left_box)

	_speed_label = _make_label("0 km/h", 54, Color(1, 1, 1))
	_left_box.add_child(_speed_label)

	# Nitro and damage bars.
	_nitro_bar = ProgressBar.new()
	_nitro_bar.min_value = 0
	_nitro_bar.max_value = 100
	_nitro_bar.value = 100
	_nitro_bar.custom_minimum_size = Vector2(180, 14)
	_nitro_bar.show_percentage = false
	_nitro_bar.add_theme_stylebox_override("background", _style_box(Color(0.03, 0.05, 0.08, 0.85), Color(0.20, 0.28, 0.38, 0.8), 1, 4, 1, 1))
	_nitro_bar.add_theme_stylebox_override("fill", _style_box(Color(0.26, 0.78, 1.0, 0.95), Color(0.26, 0.78, 1.0, 0.95), 0, 4, 1, 1))
	_left_box.add_child(_nitro_bar)
	_damage_bar = ProgressBar.new()
	_damage_bar.min_value = 0
	_damage_bar.max_value = 100
	_damage_bar.value = 0
	_damage_bar.custom_minimum_size = Vector2(180, 14)
	_damage_bar.show_percentage = false
	_damage_bar.add_theme_stylebox_override("background", _style_box(Color(0.03, 0.05, 0.08, 0.85), Color(0.20, 0.28, 0.38, 0.8), 1, 4, 1, 1))
	_damage_bar.add_theme_stylebox_override("fill", _style_box(Color(0.95, 0.42, 0.30, 0.95), Color(0.95, 0.42, 0.30, 0.95), 0, 4, 1, 1))
	_left_box.add_child(_damage_bar)

	_cash_label = _make_label("$0", 30, Color(0.65, 1.0, 0.6))
	_left_box.add_child(_cash_label)

	_quest_label = _make_label("", 22, Color(1.0, 0.82, 0.35))
	_left_box.add_child(_quest_label)

	# Small build tag, so it is clear which alpha is on the phone.
	_version_label = _make_label("ALPHA 2.6", 18, Color(0.62, 0.76, 0.92))
	_left_box.add_child(_version_label)

	# Hidden debug line for the Developer panel.
	_debug_label = _make_label("", 16, Color(0.65, 1.0, 0.75))
	_debug_label.visible = false
	_left_box.add_child(_debug_label)

	_status_label = _make_label("", 24, Color(1.0, 0.9, 0.55))
	_status_label.anchor_left = 0.5
	_status_label.anchor_right = 0.5
	_status_label.offset_left = -380.0
	_status_label.offset_right = 380.0
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status_label)

	_toast_label = _make_label("", 26, Color(0.7, 1.0, 0.75))
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 1.0
	_toast_label.anchor_bottom = 1.0
	_toast_label.offset_left = -430.0
	_toast_label.offset_right = 430.0
	_toast_label.offset_top = -330.0
	_toast_label.offset_bottom = -290.0
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_toast_label)

	# Compact top bar, kept away from the driving pads at the bottom.
	_garage_button = _make_top_button("GARAGE", toggle_garage)
	_camera_button = _make_top_button("CAMERA", _on_camera_pressed)
	_radio_button = _make_top_button("RADIO", _on_radio_pressed)
	_reset_button = _make_top_button("RESET", _on_reset_pressed)
	_pause_button = _make_top_button("PAUSE", func() -> void: pause_pressed.emit())
	_map_button = _make_top_button("MAP", _on_map_pressed)

	# Dedicated hold-to-boost NITRO button with a visible charge meter. It sits
	# below the top bar, apart from PAUSE and RESET, so a thumb cannot hit those
	# by mistake while boosting.
	_build_nitro_button()
	_top_buttons = [_pause_button, _reset_button, _camera_button, _radio_button, _garage_button, _map_button, _nitro_button]


func _build_nitro_button() -> void:
	_nitro_button = Button.new()
	_nitro_button.name = "NitroButton"
	_nitro_button.text = ""
	_nitro_button.focus_mode = Control.FOCUS_NONE
	_nitro_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_nitro_button.add_theme_stylebox_override("normal", _style_box(Color(0.05, 0.16, 0.28, 0.88), Color(0.26, 0.72, 1.0, 0.85), 1, 14, 10, 8))
	_nitro_button.add_theme_stylebox_override("hover", _style_box(Color(0.07, 0.22, 0.38, 0.92), Color(0.42, 0.82, 1.0, 0.95), 1, 14, 10, 8))
	_nitro_button.add_theme_stylebox_override("pressed", _style_box(Color(0.10, 0.34, 0.60, 0.96), Color(0.72, 0.93, 1.0, 1.0), 2, 14, 10, 8))
	_nitro_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	add_child(_nitro_button)

	_nitro_label = _make_label("NITRO", 21, Color(0.88, 0.96, 1.0))
	_nitro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nitro_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_nitro_label.anchor_left = 0.0
	_nitro_label.anchor_right = 1.0
	_nitro_label.anchor_top = 0.0
	_nitro_label.anchor_bottom = 0.0
	_nitro_label.offset_left = 0.0
	_nitro_label.offset_right = 0.0
	_nitro_label.offset_top = 2.0
	_nitro_label.offset_bottom = 38.0
	_nitro_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nitro_label.add_theme_constant_override("outline_size", 3)
	_nitro_button.add_child(_nitro_label)

	_nitro_track = ColorRect.new()
	_nitro_track.name = "NitroMeterTrack"
	_nitro_track.color = Color(0.025, 0.04, 0.065, 0.92)
	_nitro_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nitro_track.anchor_left = 0.0
	_nitro_track.anchor_right = 1.0
	_nitro_track.anchor_top = 1.0
	_nitro_track.anchor_bottom = 1.0
	_nitro_track.offset_left = 12.0
	_nitro_track.offset_right = -12.0
	_nitro_track.offset_top = -25.0
	_nitro_track.offset_bottom = -13.0
	_nitro_button.add_child(_nitro_track)

	_nitro_fill = ColorRect.new()
	_nitro_fill.name = "NitroMeterFill"
	_nitro_fill.color = Color(0.26, 0.78, 1.0, 0.95)
	_nitro_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nitro_fill.anchor_left = 0.0
	_nitro_fill.anchor_right = 1.0
	_nitro_fill.anchor_top = 0.0
	_nitro_fill.anchor_bottom = 1.0
	_nitro_fill.offset_left = 0.0
	_nitro_fill.offset_right = 0.0
	_nitro_fill.offset_top = 0.0
	_nitro_fill.offset_bottom = 0.0
	_nitro_track.add_child(_nitro_fill)

	_nitro_button.button_down.connect(_on_nitro_button_down)
	_nitro_button.button_up.connect(_on_nitro_button_up)


func _refresh_nitro_button() -> void:
	if _nitro_button == null or _nitro_fill == null or game == null or game.car == null:
		return
	var amount: float = clampf(float(game.car.nitro_amount), 0.0, 1.0)
	var boosting: bool = bool(game.car.nitro_boosting)
	if absf(amount - _nitro_shown) <= 0.003 and boosting == _nitro_boost_shown:
		return
	_nitro_shown = amount
	_nitro_boost_shown = boosting
	_nitro_fill.anchor_right = amount
	_nitro_fill.visible = amount > 0.005
	if boosting:
		_nitro_fill.color = Color(1.0, 0.70, 0.20, 1.0)
		_nitro_label.text = "BOOST"
		_nitro_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.66))
	elif amount <= 0.02:
		_nitro_fill.color = Color(0.90, 0.26, 0.22, 0.95)
		_nitro_label.text = "EMPTY"
		_nitro_label.add_theme_color_override("font_color", Color(1.0, 0.68, 0.62))
	else:
		_nitro_fill.color = Color(0.26, 0.78, 1.0, 0.95)
		_nitro_label.text = "NITRO"
		_nitro_label.add_theme_color_override("font_color", Color(0.88, 0.96, 1.0))


func _on_nitro_button_down() -> void:
	if game != null and game.car != null and bool(game.car.controls_enabled):
		Controls.touch_nitro = true


func _on_nitro_button_up() -> void:
	Controls.touch_nitro = false


func _release_nitro() -> void:
	Controls.touch_nitro = false


func _build_touch_pads() -> void:
	_touch = preload("res://scripts/TouchControls.gd").new()
	add_child(_touch)


## Safe-area insets in canvas units: left, right, top and bottom.
func _safe_insets() -> Dictionary:
	var vp := get_viewport()
	var w: float = vp.get_visible_rect().size.x
	var h: float = vp.get_visible_rect().size.y
	var insets := {"left": 24.0, "right": 24.0, "top": 18.0, "bottom": 18.0}
	var win := DisplayServer.window_get_size()
	if win.x > 0 and win.y > 0 and w > 0.0 and h > 0.0:
		var safe := DisplayServer.get_display_safe_area()
		if safe.size.x > 0 and safe.size.y > 0:
			var sx := w / float(win.x)
			var sy := h / float(win.y)
			insets.left = maxf(float(insets.left), float(safe.position.x) * sx + 14.0)
			insets.right = maxf(float(insets.right), float(win.x - safe.end.x) * sx + 14.0)
			insets.top = maxf(float(insets.top), float(safe.position.y) * sy + 12.0)
			insets.bottom = maxf(float(insets.bottom), float(win.y - safe.end.y) * sy + 14.0)
	return insets


## Place the top bar and labels inside the screen safe area (notch, rounded
## corners) and keep the bar clear of the driving pads.
func _layout_safe() -> void:
	if _left_box == null:
		return
	var insets := _safe_insets()
	_left_box.position = Vector2(float(insets.left), float(insets.top))
	if _status_label != null:
		_status_label.offset_top = float(insets.top) + 76.0
		_status_label.offset_bottom = float(insets.top) + 112.0
	if _toast_label != null:
		_toast_label.offset_top = -float(insets.bottom) - 330.0
		_toast_label.offset_bottom = -float(insets.bottom) - 290.0

	# Right to left: PAUSE, RESET, CAMERA, RADIO, GARAGE, MAP.
	var specs: Array = [
		[_pause_button, 116.0], [_reset_button, 112.0],
		[_camera_button, 132.0], [_radio_button, 126.0], [_garage_button, 124.0],
		[_map_button, 100.0],
	]
	var gap := 10.0
	var x: float = -float(insets.right)
	for entry in specs:
		var button: Button = entry[0]
		if button == null:
			continue
		var width: float = float(entry[1])
		x -= width
		button.anchor_left = 1.0
		button.anchor_right = 1.0
		button.anchor_top = 0.0
		button.anchor_bottom = 0.0
		button.offset_left = x
		button.offset_right = x + width
		button.offset_top = float(insets.top)
		button.offset_bottom = float(insets.top) + 66.0
		x -= gap

	# NITRO sits on its own row below PAUSE / RESET, separated from both.
	if _nitro_button != null:
		var nitro_w := 172.0
		var nitro_top: float = float(insets.top) + 66.0 + 20.0
		_nitro_button.anchor_left = 1.0
		_nitro_button.anchor_right = 1.0
		_nitro_button.anchor_top = 0.0
		_nitro_button.anchor_bottom = 0.0
		_nitro_button.offset_left = -float(insets.right) - nitro_w
		_nitro_button.offset_right = -float(insets.right)
		_nitro_button.offset_top = nitro_top
		_nitro_button.offset_bottom = nitro_top + 84.0


func _make_top_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 20)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", _style_box(Color(0.055, 0.075, 0.105, 0.86), Color(0.24, 0.34, 0.46, 0.85), 1, 12, 10, 8))
	button.add_theme_stylebox_override("hover", _style_box(Color(0.085, 0.115, 0.16, 0.92), Color(0.42, 0.68, 0.96, 0.95), 1, 12, 10, 8))
	button.add_theme_stylebox_override("pressed", _style_box(Color(0.10, 0.28, 0.46, 0.96), Color(0.62, 0.86, 1.0, 1.0), 2, 12, 10, 8))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", Color(0.88, 0.92, 0.97))
	button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	button.add_theme_color_override("font_pressed_color", Color(0.97, 0.99, 1.0))
	button.pressed.connect(callback)
	add_child(button)
	return button


func _on_camera_pressed() -> void:
	if game != null and game.has_method("cycle_camera"):
		game.cycle_camera()


func _on_radio_pressed() -> void:
	if game != null and game.has_method("cycle_radio"):
		game.cycle_radio()


func _on_reset_pressed() -> void:
	reset_pressed.emit()


func _on_map_pressed() -> void:
	if _map_panel != null:
		_map_panel.open()


## Short label on the RADIO button ("RADIO", "FM 1", ...).
func set_radio_text(text: String) -> void:
	if _radio_button != null:
		_radio_button.text = text


# ---------------------------------------------------------------- garage UI --

func _style_box(bg: Color, border: Color, width: int = 1, radius: int = 10, pad_h: int = 14, pad_v: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	return sb


## Dark-glass / metallic theme shared by every control in the garage modal.
func _build_garage_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 18
	th.set_stylebox("normal", "Button", _style_box(UI_CARD_BG, UI_BORDER, 1, 10, 14, 10))
	th.set_stylebox("hover", "Button", _style_box(UI_CARD_HOVER, UI_ACCENT, 1, 10, 14, 10))
	th.set_stylebox("pressed", "Button", _style_box(Color(0.09, 0.25, 0.42, 0.98), Color(0.64, 0.87, 1.0), 2, 10, 14, 10))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_stylebox("disabled", "Button", _style_box(Color(0.07, 0.08, 0.10, 0.75), Color(0.17, 0.19, 0.23, 0.70), 1, 10, 14, 10))
	th.set_color("font_color", "Button", UI_TEXT)
	th.set_color("font_hover_color", "Button", Color(1, 1, 1))
	th.set_color("font_pressed_color", "Button", Color(0.97, 0.99, 1.0))
	th.set_color("font_focus_color", "Button", Color(1, 1, 1))
	th.set_color("font_disabled_color", "Button", UI_MUTED)
	th.set_font_size("font_size", "Button", 19)
	th.set_color("font_color", "Label", UI_TEXT)
	th.set_stylebox("panel", "PanelContainer", _style_box(UI_PANEL_BG, Color(0.26, 0.40, 0.60, 0.85), 1, 18, 22, 20))
	var sep := StyleBoxLine.new()
	sep.color = Color(0.28, 0.36, 0.46, 0.65)
	sep.thickness = 1
	th.set_stylebox("separator", "HSeparator", sep)
	return th


func _section_row(column: VBoxContainer, title: String, trailing: String = "") -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var lbl := _make_label(title, 16, UI_ACCENT.lightened(0.28))
	lbl.add_theme_constant_override("outline_size", 0)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var tail := _make_label(trailing, 15, UI_MUTED)
	tail.add_theme_constant_override("outline_size", 0)
	tail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(tail)
	return tail


func _build_garage_panel() -> void:
	# Dim backdrop: makes the modal read as a focused panel and blocks taps to
	# the world behind it.
	_garage_backdrop = ColorRect.new()
	_garage_backdrop.color = Color(0.015, 0.022, 0.036, 0.68)
	_garage_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_garage_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_garage_backdrop.visible = false
	add_child(_garage_backdrop)

	_panel = PanelContainer.new()
	_panel.theme = _build_garage_theme()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -390.0
	_panel.offset_right = 390.0
	_panel.offset_top = -322.0
	_panel.offset_bottom = 322.0
	_panel.visible = false
	var panel_style := _style_box(UI_PANEL_BG, Color(0.26, 0.40, 0.60, 0.85), 1, 18, 22, 20)
	panel_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	panel_style.shadow_size = 22
	panel_style.shadow_offset = Vector2(0.0, 10.0)
	_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)

	# Header: title left, cash right.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var title := _make_label("GARAGE / SHOP", 30, Color(0.90, 0.95, 1.0))
	title.add_theme_constant_override("outline_size", 0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_panel_cash = _make_label("CASH  $0", 23, Color(0.62, 1.0, 0.72))
	_panel_cash.add_theme_constant_override("outline_size", 0)
	header.add_child(_panel_cash)
	column.add_child(HSeparator.new())

	# Vehicles.
	_owned_label = _section_row(column, "VEHICLES", "")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 186)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_theme_stylebox_override("panel", _style_box(Color(0.030, 0.042, 0.060, 0.88), Color(0.15, 0.20, 0.27, 0.85), 1, 12, 8, 8))
	column.add_child(scroll)

	var car_list := VBoxContainer.new()
	car_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	car_list.add_theme_constant_override("separation", 6)
	scroll.add_child(car_list)

	for i in GameState.cars.size():
		var car_button := Button.new()
		car_button.custom_minimum_size = Vector2(0, 50)
		car_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		car_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		car_button.focus_mode = Control.FOCUS_NONE
		car_button.add_theme_font_size_override("font_size", 18)
		car_button.pressed.connect(_on_car_pressed.bind(i))
		car_list.add_child(car_button)
		_car_buttons.append(car_button)

	# Upgrades.
	_section_row(column, "UPGRADES", "TUNE FOR CASH")
	var upgrade_row := HBoxContainer.new()
	upgrade_row.add_theme_constant_override("separation", 12)
	column.add_child(upgrade_row)

	_engine_button = Button.new()
	_engine_button.custom_minimum_size = Vector2(0, 64)
	_engine_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_engine_button.focus_mode = Control.FOCUS_NONE
	_engine_button.add_theme_font_size_override("font_size", 17)
	_engine_button.pressed.connect(_on_upgrade_pressed.bind("engine"))
	upgrade_row.add_child(_engine_button)

	_tire_button = Button.new()
	_tire_button.custom_minimum_size = Vector2(0, 64)
	_tire_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tire_button.focus_mode = Control.FOCUS_NONE
	_tire_button.add_theme_font_size_override("font_size", 17)
	_tire_button.pressed.connect(_on_upgrade_pressed.bind("tires"))
	upgrade_row.add_child(_tire_button)

	# Paint chips.
	_paint_label = _section_row(column, "PAINT", "ACTIVE: FACTORY")
	var paint_row := HBoxContainer.new()
	paint_row.add_theme_constant_override("separation", 10)
	column.add_child(paint_row)

	for i in GameState.paint_colors.size():
		var paint_button := Button.new()
		paint_button.custom_minimum_size = Vector2(0, 50)
		paint_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		paint_button.focus_mode = Control.FOCUS_NONE
		paint_button.pressed.connect(_on_paint_pressed.bind(i))
		paint_row.add_child(paint_button)
		_paint_buttons.append(paint_button)

	_message = _make_label("", 18, Color(1.0, 0.85, 0.45))
	_message.add_theme_constant_override("outline_size", 0)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(0, 24)
	column.add_child(_message)

	var close_button := Button.new()
	close_button.text = "DRIVE  >>"
	close_button.custom_minimum_size = Vector2(0, 56)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_size_override("font_size", 24)
	close_button.add_theme_stylebox_override("normal", _style_box(Color(0.10, 0.30, 0.52, 0.98), Color(0.45, 0.75, 1.0, 0.95), 1, 12, 16, 10))
	close_button.add_theme_stylebox_override("hover", _style_box(Color(0.14, 0.38, 0.64, 1.0), Color(0.68, 0.90, 1.0, 1.0), 1, 12, 16, 10))
	close_button.add_theme_stylebox_override("pressed", _style_box(Color(0.08, 0.24, 0.42, 1.0), Color(0.80, 0.94, 1.0, 1.0), 2, 12, 16, 10))
	close_button.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0))
	close_button.pressed.connect(close_garage)
	column.add_child(close_button)


func _apply_row_style(button: Button, bg: Color, border: Color, left_width: int, font_color: Color) -> void:
	var normal := _style_box(bg, border, 1, 10, 16, 8)
	normal.border_width_left = left_width
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.08)
	hover.border_color = border.lightened(0.15)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", font_color)
	button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	button.add_theme_color_override("font_pressed_color", Color(1, 1, 1))


func _style_upgrade(button: Button, level: int) -> void:
	var maxed: bool = level >= GameState.MAX_LEVEL
	var accent := Color(0.32, 0.84, 0.60, 0.95) if maxed else Color(0.93, 0.74, 0.30, 0.85)
	var bg := Color(0.068, 0.128, 0.128, 0.96) if maxed else UI_CARD_BG
	_apply_row_style(button, bg, accent, 4, Color(0.86, 0.96, 0.90) if maxed else UI_TEXT)


func refresh() -> void:
	if _panel_cash == null:
		return

	_cash_label.text = "$%s" % _money(GameState.cash)
	_panel_cash.text = "CASH  $%s" % _money(GameState.cash)
	if _owned_label != null:
		_owned_label.text = "%d / %d OWNED" % [GameState.owned.size(), GameState.cars.size()]

	for i in _car_buttons.size():
		var definition: Dictionary = GameState.cars[i]
		var button: Button = _car_buttons[i]
		var car_title: String = String(definition.name)
		if i == GameState.current_car:
			button.text = "%s    IN USE" % car_title
			_apply_row_style(button, Color(0.085, 0.22, 0.38, 0.98), Color(0.40, 0.72, 1.0, 0.95), 6, Color(0.94, 0.98, 1.0))
		elif GameState.owned.has(i):
			button.text = "%s    OWNED - TAP TO DRIVE" % car_title
			_apply_row_style(button, Color(0.070, 0.130, 0.146, 0.96), Color(0.30, 0.80, 0.60, 0.90), 5, Color(0.78, 0.94, 0.88))
		elif int(definition.price) <= 0:
			button.text = "%s    FREE" % car_title
			_apply_row_style(button, UI_CARD_BG, UI_BORDER, 4, UI_TEXT)
		else:
			var price: int = int(definition.price)
			button.text = "%s    $%s" % [car_title, _money(price)]
			if GameState.cash >= price:
				_apply_row_style(button, UI_CARD_BG, Color(0.55, 0.46, 0.24, 0.90), 4, UI_TEXT)
			else:
				_apply_row_style(button, Color(0.064, 0.078, 0.100, 0.94), Color(0.19, 0.23, 0.29, 0.90), 4, UI_MUTED)

	_engine_button.text = "ENGINE BOOST\nLV %d / %d   %s" % [GameState.engine_level, GameState.MAX_LEVEL, _cost_text(GameState.engine_level)]
	_tire_button.text = "DRIFT TIRES\nLV %d / %d   %s" % [GameState.tire_level, GameState.MAX_LEVEL, _cost_text(GameState.tire_level)]
	_style_upgrade(_engine_button, GameState.engine_level)
	_style_upgrade(_tire_button, GameState.tire_level)

	# Paint chips: colour swatch, active chip gets a bright frame and glow.
	for i in _paint_buttons.size():
		var chip: Button = _paint_buttons[i]
		var col: Color = GameState.paint_colors[i]
		var active: bool = i == GameState.paint
		var chip_bg := col if i > 0 else Color(0.56, 0.59, 0.64)
		var normal := _style_box(chip_bg, Color(1, 1, 1, 0.95) if active else Color(0.02, 0.03, 0.05, 0.78), 3 if active else 1, 10, 4, 4)
		var hover := _style_box(chip_bg.lightened(0.12), Color(1, 1, 1, 1.0) if active else Color(0.85, 0.90, 0.96, 0.85), 3 if active else 1, 10, 4, 4)
		var pressed := _style_box(chip_bg.darkened(0.08), Color(1, 1, 1, 1.0), 3, 10, 4, 4)
		if active:
			normal.shadow_color = Color(0.40, 0.74, 1.0, 0.45)
			normal.shadow_size = 8
		chip.add_theme_stylebox_override("normal", normal)
		chip.add_theme_stylebox_override("hover", hover)
		chip.add_theme_stylebox_override("pressed", pressed)
		chip.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if _paint_label != null:
		_paint_label.text = "ACTIVE: %s" % String(PAINT_NAMES[clampi(GameState.paint, 0, PAINT_NAMES.size() - 1)])


# ---------------------------------------------------------------- handlers --

func _on_car_pressed(index: int) -> void:
	_message.text = GameState.select_car(index)
	refresh()


func _on_upgrade_pressed(kind: String) -> void:
	_message.text = GameState.buy_upgrade(kind)
	refresh()


func _on_paint_pressed(index: int) -> void:
	GameState.set_paint(index)
	refresh()


func toggle_garage() -> void:
	if _panel.visible:
		close_garage()
	else:
		open_garage()


func open_garage() -> void:
	_panel.visible = true
	if _garage_backdrop != null:
		_garage_backdrop.visible = true
	_release_nitro()
	if _touch != null:
		_touch.release_all()
		_touch.visible = false
	Controls.clear_touch()
	if game != null and game.car != null:
		game.car.controls_enabled = false
	refresh()


func close_garage() -> void:
	_panel.visible = false
	if _garage_backdrop != null:
		_garage_backdrop.visible = false
	if _touch != null:
		_touch.release_all()
		_touch.visible = _top_buttons.is_empty() or _pause_button == null or _pause_button.visible
	_message.text = ""
	if game != null and game.car != null:
		game.car.controls_enabled = true


## Called by the quest script each time the goal or the progress changes.
func set_quest_text(text: String) -> void:
	if _quest_label != null:
		_quest_label.text = text


func show_toast(text: String, seconds: float = 2.5) -> void:
	_toast_label.text = text
	_toast_time = seconds


## Hide the driving buttons and pads while a menu is open.
func set_driving_ui_visible(on: bool) -> void:
	if not on:
		_release_nitro()
	if _touch != null:
		if not on:
			_touch.release_all()
		_touch.visible = on
	for button in _top_buttons:
		if button != null:
			(button as Button).visible = on


## Developer helper: show frame rate and car position.
func set_debug_visible(on: bool) -> void:
	if _debug_label != null:
		_debug_label.visible = on


# ----------------------------------------------------------------- helpers --

func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	return label


func _cost_text(level: int) -> String:
	if level >= GameState.MAX_LEVEL:
		return "MAX"
	return "$%s" % _money(GameState.upgrade_cost(level))


## 12345 -> "12,345"
func _money(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if value < 0 else "") + out
