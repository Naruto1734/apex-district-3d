extends CanvasLayer
## Test HUD: speed, cash, challenge status, Garage button, touch pads and the
## buy / upgrade panel. All nodes are made in code, so there is no UI scene.

signal pause_pressed
signal reset_pressed

var game = null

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
var _pause_button: Button
var _reset_button: Button
var _debug_label: Label
var _toast_time := 0.0


func _ready() -> void:
	_build_hud()
	_build_garage_panel()
	_build_touch_pads()

	GameState.cash_changed.connect(func(_value: int) -> void: refresh())
	GameState.garage_changed.connect(refresh)
	refresh()


func _process(delta: float) -> void:
	if game != null and game.car != null:
		_speed_label.text = "%d km/h" % int(game.car.speed_kmh)
		if _panel.visible == false:
			_status_label.text = game.get_status_text()

	if _toast_time > 0.0:
		_toast_time -= delta
		if _toast_time <= 0.0:
			_toast_label.text = ""

	if _debug_label.visible and game != null and game.car != null:
		var pos: Vector3 = game.car.global_position
		_debug_label.text = "DEBUG  %d FPS   X %.1f  Z %.1f   Y %.1f   NPC %d" % [
			Engine.get_frames_per_second(), pos.x, pos.z, pos.y, game.get_active_npc_count(),
		]


# --------------------------------------------------------------------- HUD --

func _build_hud() -> void:
	_speed_label = _make_label("0 km/h", 54, Color(1, 1, 1))
	_speed_label.position = Vector2(24, 8)
	add_child(_speed_label)

	_cash_label = _make_label("$0", 30, Color(0.65, 1.0, 0.6))
	_cash_label.position = Vector2(26, 72)
	add_child(_cash_label)

	_status_label = _make_label("", 24, Color(1.0, 0.9, 0.55))
	_status_label.anchor_left = 0.5
	_status_label.anchor_right = 0.5
	_status_label.offset_left = -430.0
	_status_label.offset_right = 430.0
	_status_label.offset_top = 20.0
	_status_label.offset_bottom = 56.0
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status_label)

	# Coin quest line, under the cash counter.
	_quest_label = _make_label("", 22, Color(1.0, 0.82, 0.35))
	_quest_label.position = Vector2(26, 112)
	add_child(_quest_label)

	# Small build tag, so it is clear which alpha is on the phone.
	_version_label = _make_label("ALPHA 1.4", 18, Color(0.62, 0.76, 0.92))
	_version_label.position = Vector2(26, 148)
	add_child(_version_label)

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

	_garage_button = Button.new()
	_garage_button.text = "GARAGE"
	_garage_button.anchor_left = 1.0
	_garage_button.anchor_right = 1.0
	_garage_button.offset_left = -176.0
	_garage_button.offset_right = -24.0
	_garage_button.offset_top = 18.0
	_garage_button.offset_bottom = 74.0
	_garage_button.add_theme_font_size_override("font_size", 24)
	_garage_button.pressed.connect(toggle_garage)
	add_child(_garage_button)

	# Pause button next to the garage button. It must be big enough for a thumb.
	_pause_button = Button.new()
	_pause_button.text = "PAUSE"
	_pause_button.anchor_left = 1.0
	_pause_button.anchor_right = 1.0
	_pause_button.offset_left = -304.0
	_pause_button.offset_right = -190.0
	_pause_button.offset_top = 18.0
	_pause_button.offset_bottom = 74.0
	_pause_button.add_theme_font_size_override("font_size", 22)
	_pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	add_child(_pause_button)

	# Reset button, so a stuck car never traps the player.
	_reset_button = Button.new()
	_reset_button.text = "RESET CAR"
	_reset_button.position = Vector2(24, 182)
	_reset_button.custom_minimum_size = Vector2(150, 46)
	_reset_button.add_theme_font_size_override("font_size", 20)
	_reset_button.pressed.connect(func() -> void: reset_pressed.emit())
	add_child(_reset_button)

	# Hidden debug line for the Developer panel.
	_debug_label = _make_label("", 16, Color(0.65, 1.0, 0.75))
	_debug_label.position = Vector2(26, 240)
	_debug_label.visible = false
	add_child(_debug_label)


func _build_touch_pads() -> void:
	_touch = preload("res://scripts/TouchControls.gd").new()
	add_child(_touch)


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

	column.add_child(_make_label("GARAGE / SHOP    ALPHA 1.4", 30, Color(0.75, 0.9, 1.0)))

	_panel_cash = _make_label("CASH  $0", 24, Color(0.65, 1.0, 0.6))
	column.add_child(_panel_cash)

	column.add_child(_make_label("VEHICLES", 18, Color(0.7, 0.7, 0.75)))
	# The list is scrollable, so seven cars still fit on a phone screen.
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
	_touch.visible = false
	Controls.clear_touch()
	if game != null and game.car != null:
		game.car.controls_enabled = false
	refresh()


func close_garage() -> void:
	_panel.visible = false
	_touch.visible = true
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
		_touch.visible = on
	if _garage_button != null:
		_garage_button.visible = on
	if _pause_button != null:
		_pause_button.visible = on
	if _reset_button != null:
		_reset_button.visible = on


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
