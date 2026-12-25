extends CanvasLayer
## Mobile HUD: speed, cash, quest line, a compact top bar (GARAGE, CAMERA,
## RADIO, RESET, PAUSE), touch pads and the garage / shop panel.
## All nodes are made in code, so there is no UI scene. There are no desktop
## key hints on screen: the touch pads are the only driving controls shown.

signal pause_pressed
signal reset_pressed

var game = null

var _left_box: VBoxContainer
var _speed_label: Label
var _cash_label: Label
var _status_label: Label
var _quest_label: Label
var _version_label: Label
var _toast_label: Label
var _panel: PanelContainer
var _panel_cash: Label
var _car_buttons: Array = []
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
	# Nitro and damage bars.
	if game != null and game.car != null:
		_nitro_bar.value = game.car.nitro_amount * 100.0
		_damage_bar.value = game.car.damage * 100.0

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
	_left_box.add_child(_nitro_bar)
	_damage_bar = ProgressBar.new()
	_damage_bar.min_value = 0
	_damage_bar.max_value = 100
	_damage_bar.value = 0
	_damage_bar.custom_minimum_size = Vector2(180, 14)
	_damage_bar.show_percentage = false
	_left_box.add_child(_damage_bar)

	_cash_label = _make_label("$0", 30, Color(0.65, 1.0, 0.6))
	_left_box.add_child(_cash_label)

	_quest_label = _make_label("", 22, Color(1.0, 0.82, 0.35))
	_left_box.add_child(_quest_label)

	# Small build tag, so it is clear which alpha is on the phone.
	_version_label = _make_label("ALPHA 2.5", 18, Color(0.62, 0.76, 0.92))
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
	_nitro_button = _make_top_button("NITRO", _on_nitro_pressed)
	_reset_button = _make_top_button("RESET", _on_reset_pressed)
	_pause_button = _make_top_button("PAUSE", func() -> void: pause_pressed.emit())
	_map_button = _make_top_button("MAP", _on_map_pressed)
	_top_buttons = [_pause_button, _reset_button, _nitro_button, _camera_button, _radio_button, _garage_button, _map_button]
	if _nitro_button != null:
		_nitro_button.button_down.connect(func() -> void: Controls.touch_nitro = true)
		_nitro_button.button_up.connect(func() -> void: Controls.touch_nitro = false)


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

	# Right to left: PAUSE, RESET, CAMERA, RADIO, GARAGE.
	var specs: Array = [
		[_pause_button, 116.0], [_reset_button, 112.0], [_nitro_button, 118.0],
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


func _make_top_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 20)
	button.focus_mode = Control.FOCUS_NONE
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


func _on_nitro_pressed() -> void:
	pass


func _on_map_pressed() -> void:
	if _map_panel != null:
		_map_panel.open()


## Short label on the RADIO button ("RADIO", "FM 1", ...).
func set_radio_text(text: String) -> void:
	if _radio_button != null:
		_radio_button.text = text


# ---------------------------------------------------------------- garage UI --

func _build_garage_panel() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -380.0
	_panel.offset_right = 380.0
	_panel.offset_top = -300.0
	_panel.offset_bottom = 300.0
	_panel.visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.96)
	style.border_color = Color(0.45, 0.65, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(22)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)

	column.add_child(_make_label("GARAGE / SHOP    ALPHA 2.5", 30, Color(0.75, 0.9, 1.0)))

	_panel_cash = _make_label("CASH  $0", 24, Color(0.65, 1.0, 0.6))
	column.add_child(_panel_cash)

	column.add_child(_make_label("VEHICLES", 18, Color(0.7, 0.7, 0.75)))
	# The list is scrollable, so all cars still fit on a phone screen.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var car_list := VBoxContainer.new()
	car_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	car_list.add_theme_constant_override("separation", 8)
	scroll.add_child(car_list)

	for i in GameState.cars.size():
		var car_button := Button.new()
		car_button.custom_minimum_size = Vector2(0, 52)
		car_button.add_theme_font_size_override("font_size", 20)
		car_button.pressed.connect(_on_car_pressed.bind(i))
		car_list.add_child(car_button)
		_car_buttons.append(car_button)

	column.add_child(_make_label("UPGRADES", 18, Color(0.7, 0.7, 0.75)))
	var upgrade_row := HBoxContainer.new()
	upgrade_row.add_theme_constant_override("separation", 12)
	column.add_child(upgrade_row)

	_engine_button = Button.new()
	_engine_button.custom_minimum_size = Vector2(0, 56)
	_engine_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_engine_button.add_theme_font_size_override("font_size", 18)
	_engine_button.pressed.connect(_on_upgrade_pressed.bind("engine"))
	upgrade_row.add_child(_engine_button)

	_tire_button = Button.new()
	_tire_button.custom_minimum_size = Vector2(0, 56)
	_tire_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tire_button.add_theme_font_size_override("font_size", 18)
	_tire_button.pressed.connect(_on_upgrade_pressed.bind("tires"))
	upgrade_row.add_child(_tire_button)

	column.add_child(_make_label("PAINT", 18, Color(0.7, 0.7, 0.75)))
	var paint_row := HBoxContainer.new()
	paint_row.add_theme_constant_override("separation", 12)
	column.add_child(paint_row)

	for i in GameState.paint_colors.size():
		var paint_button := Button.new()
		paint_button.custom_minimum_size = Vector2(0, 48)
		paint_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var paint_style := StyleBoxFlat.new()
		paint_style.bg_color = GameState.paint_colors[i]
		paint_style.set_corner_radius_all(8)
		paint_button.add_theme_stylebox_override("normal", paint_style)
		paint_button.add_theme_stylebox_override("hover", paint_style)
		paint_button.add_theme_stylebox_override("pressed", paint_style)
		paint_button.pressed.connect(_on_paint_pressed.bind(i))
		paint_row.add_child(paint_button)

	_message = _make_label("", 18, Color(1.0, 0.85, 0.45))
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_message)

	var close_button := Button.new()
	close_button.text = "DRIVE  >>"
	close_button.custom_minimum_size = Vector2(0, 58)
	close_button.add_theme_font_size_override("font_size", 24)
	close_button.pressed.connect(close_garage)
	column.add_child(close_button)


func refresh() -> void:
	if _panel_cash == null:
		return

	_cash_label.text = "$%s" % _money(GameState.cash)
	_panel_cash.text = "CASH  $%s" % _money(GameState.cash)

	for i in _car_buttons.size():
		var definition: Dictionary = GameState.cars[i]
		var button: Button = _car_buttons[i]
		if i == GameState.current_car:
			button.text = "%s  -  IN USE" % definition.name
		elif GameState.owned.has(i):
			button.text = "%s  -  OWNED  (tap to drive)" % definition.name
		elif int(definition.price) <= 0:
			button.text = "%s  -  FREE" % definition.name
		else:
			button.text = "%s  -  $%s" % [definition.name, _money(int(definition.price))]

	_engine_button.text = "ENGINE BOOST\nLv %d  %s" % [GameState.engine_level, _cost_text(GameState.engine_level)]
	_tire_button.text = "DRIFT TIRES\nLv %d  %s" % [GameState.tire_level, _cost_text(GameState.tire_level)]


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
	if _touch != null:
		_touch.release_all()
		_touch.visible = false
	Controls.clear_touch()
	if game != null and game.car != null:
		game.car.controls_enabled = false
	refresh()


func close_garage() -> void:
	_panel.visible = false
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
