extends CanvasLayer
## Pause menu, options and the developer panel.
##
## The game tree is paused while this menu is open. Every node here runs with
## PROCESS_MODE_ALWAYS, so the buttons, sliders and text fields stay usable.

var game = null

var _root: Control
var _main_panel: PanelContainer
var _options_panel: PanelContainer
var _dev_panel: PanelContainer

var _music_check: CheckButton
var _volume_slider: HSlider
var _volume_label: Label
var _radio_check: CheckButton
var _radio_slider: HSlider
var _rain_check: CheckButton
var _radio_label: Label
var _graphics_label: Label
var _code_input: LineEdit
var _code_feedback: Label
var _dev_input: LineEdit
var _dev_feedback: Label
var _dev_open_button: Button
var _dev_state_label: Label
var _dev_panel_feedback: Label
var _debug_button: Button
var _ultra_high_unlock_button: Button
var _cycle_button: Button
var _day_label: Label
var _account_status: Label
var _acct_delete_btn: Button
var _acct_logout_btn: Button

var _graphics_buttons: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_P:
			close()
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ public ---

func open() -> void:
	if visible:
		return
	if game != null:
		game.on_pause_opened()
	_show_main()
	_refresh_options()
	visible = true
	get_tree().paused = true


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	if game != null:
		game.on_pause_closed()


# ------------------------------------------------------------------- build ---

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.06, 0.74)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	_build_main_panel()
	_build_options_panel()
	_build_developer_panel()


func _make_panel(size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -size.x * 0.5
	panel.offset_right = size.x * 0.5
	panel.offset_top = -size.y * 0.5
	panel.offset_bottom = size.y * 0.5
	panel.process_mode = Node.PROCESS_MODE_ALWAYS

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.11, 0.98)
	style.border_color = Color(0.45, 0.65, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _make_theme()
	_root.add_child(panel)
	return panel


## One theme for every panel, so buttons, text fields and sliders are easy to
## see on a phone screen and look the same in both menus.
func _make_theme() -> Theme:
	var theme := Theme.new()

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.15, 0.21)
	normal.border_color = Color(0.32, 0.44, 0.60)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 12
	normal.content_margin_right = 12

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.19, 0.25, 0.35)
	hover.border_color = Color(0.48, 0.65, 0.88)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.28, 0.40, 0.58)

	theme.set_stylebox("normal", "Button", normal)
	theme.set_stylebox("hover", "Button", hover)
	theme.set_stylebox("pressed", "Button", pressed)
	theme.set_stylebox("focus", "Button", hover)
	theme.set_color("font_color", "Button", Color(0.92, 0.95, 1.0))
	theme.set_font_size("font_size", "Button", 20)

	theme.set_stylebox("normal", "LineEdit", normal)
	theme.set_stylebox("focus", "LineEdit", hover)
	theme.set_color("font_color", "LineEdit", Color(0.92, 0.95, 1.0))
	theme.set_color("font_placeholder_color", "LineEdit", Color(0.62, 0.68, 0.78))
	theme.set_font_size("font_size", "LineEdit", 20)

	theme.set_color("font_color", "CheckButton", Color(0.90, 0.93, 1.0))
	theme.set_font_size("font_size", "CheckButton", 20)
	return theme


func _build_main_panel() -> void:
	_main_panel = _make_panel(Vector2(760, 480))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_main_panel.add_child(column)

	column.add_child(_make_label("PAUSED", 40, Color(0.78, 0.90, 1.0)))
	column.add_child(_make_label("Apex District 3D   ALPHA 2.5", 18, Color(0.62, 0.76, 0.92)))
	column.add_child(_spacer(8))

	column.add_child(_make_button("RESUME", close))
	column.add_child(_make_button("RESET CAR", _on_reset))
	column.add_child(_make_button("OPTIONS", _show_options))
	column.add_child(_make_button("LOBBY / MAIN MENU", _on_lobby))


func _build_options_panel() -> void:
	_options_panel = _make_panel(Vector2(820, 660))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_options_panel.add_child(scroll)

	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)

	column.add_child(_make_label("OPTIONS", 34, Color(0.78, 0.90, 1.0)))

	# Music.
	column.add_child(_make_label("MUSIC & AUDIO", 18, Color(0.7, 0.7, 0.75)))
	_music_check = CheckButton.new()
	_music_check.text = "Music & car audio on"
	_music_check.add_theme_font_size_override("font_size", 22)
	_music_check.toggled.connect(_on_music_toggled)
	column.add_child(_music_check)

	_volume_label = _make_label("Volume  45%", 18, Color(0.8, 0.82, 0.88))
	column.add_child(_volume_label)
	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0
	_volume_slider.max_value = 100
	_volume_slider.step = 1
	_volume_slider.custom_minimum_size = Vector2(0, 40)
	_volume_slider.value_changed.connect(_on_volume_changed)
	column.add_child(_volume_slider)

	# Car radio (phonk stations).
	column.add_child(_make_label("CAR RADIO", 18, Color(0.7, 0.7, 0.75)))
	_radio_check = CheckButton.new()
	_radio_check.text = "Radio on"
	_radio_check.add_theme_font_size_override("font_size", 22)
	_radio_check.toggled.connect(_on_radio_toggled)
	column.add_child(_radio_check)
	_radio_label = _make_label("Radio volume  50%", 18, Color(0.8, 0.82, 0.88))
	column.add_child(_radio_label)
	_radio_slider = HSlider.new()
	_radio_slider.min_value = 0
	_radio_slider.max_value = 100
	_radio_slider.step = 1
	_radio_slider.custom_minimum_size = Vector2(0, 40)
	_radio_slider.value_changed.connect(_on_radio_volume_changed)
	column.add_child(_radio_slider)

	# Graphics.
	column.add_child(_make_label("GRAPHICS", 18, Color(0.7, 0.7, 0.75)))
	var graphics_row := HBoxContainer.new()
	graphics_row.add_theme_constant_override("separation", 10)
	column.add_child(graphics_row)
	for index in Settings.GRAPHICS_NAMES.size():
		var button := Button.new()
		button.text = String(Settings.GRAPHICS_NAMES[index])
		button.custom_minimum_size = Vector2(0, 50)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(_on_graphics_pressed.bind(index))
		graphics_row.add_child(button)
		_graphics_buttons.append(button)
	_graphics_label = _make_label("", 17, Color(0.72, 0.82, 0.92))
	_graphics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_graphics_label)

	# Account.
	column.add_child(_make_label("ACCOUNT", 18, Color(0.7, 0.7, 0.75)))
	_account_status = _make_label("Guest Mode — Saved Locally", 18, Color(0.72, 0.82, 0.92))
	_account_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_account_status)
	var account_row := HBoxContainer.new()
	account_row.add_theme_constant_override("separation", 10)
	column.add_child(account_row)
	var btn_login := Button.new()
	btn_login.text = "LOG IN"
	btn_login.custom_minimum_size = Vector2(0, 50)
	btn_login.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_login.pressed.connect(_on_account_login)
	account_row.add_child(btn_login)
	var btn_create := Button.new()
	btn_create.text = "CREATE ACCOUNT"
	btn_create.custom_minimum_size = Vector2(0, 50)
	btn_create.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_create.pressed.connect(_on_account_create)
	account_row.add_child(btn_create)
	var btn_google := Button.new()
	btn_google.text = "LOGIN WITH GOOGLE"
	btn_google.custom_minimum_size = Vector2(0, 50)
	btn_google.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_google.pressed.connect(_on_account_google)
	account_row.add_child(btn_google)
	_acct_delete_btn = _make_button("DELETE ACCOUNT", _on_account_delete)
	column.add_child(_acct_delete_btn)
	_acct_logout_btn = _make_button("LOG OUT", _on_account_logout)
	column.add_child(_acct_logout_btn)

	# Weather.
	column.add_child(_make_label("WEATHER", 18, Color(0.7, 0.7, 0.75)))
	_rain_check = CheckButton.new()
	_rain_check.text = "Rain (wet road, less grip)"
	_rain_check.add_theme_font_size_override("font_size", 22)
	_rain_check.toggled.connect(_on_rain_toggled)
	column.add_child(_rain_check)

	# Player codes.
	column.add_child(_make_label("CODES", 18, Color(0.7, 0.7, 0.75)))
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	column.add_child(code_row)
	_code_input = LineEdit.new()
	_code_input.placeholder_text = "ENTER CODE"
	_code_input.custom_minimum_size = Vector2(0, 50)
	_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_input.add_theme_font_size_override("font_size", 22)
	_code_input.text_submitted.connect(func(_text: String) -> void: _on_apply_code())
	code_row.add_child(_code_input)
	var apply_button := Button.new()
	apply_button.text = "APPLY"
	apply_button.custom_minimum_size = Vector2(130, 50)
	apply_button.add_theme_font_size_override("font_size", 20)
	apply_button.pressed.connect(_on_apply_code)
	code_row.add_child(apply_button)

	_code_feedback = _make_label("", 18, Color(1.0, 0.85, 0.45))
	_code_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_code_feedback)

	# Developer code.
	column.add_child(_make_label("DEVELOPER CODE", 18, Color(0.7, 0.7, 0.75)))
	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 10)
	column.add_child(dev_row)
	_dev_input = LineEdit.new()
	_dev_input.placeholder_text = "DEVELOPER CODE"
	_dev_input.custom_minimum_size = Vector2(0, 50)
	_dev_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dev_input.add_theme_font_size_override("font_size", 18)
	_dev_input.text_submitted.connect(func(_text: String) -> void: _on_unlock_developer())
	dev_row.add_child(_dev_input)
	var unlock_button := Button.new()
	unlock_button.text = "UNLOCK"
	unlock_button.custom_minimum_size = Vector2(130, 50)
	unlock_button.add_theme_font_size_override("font_size", 20)
	unlock_button.pressed.connect(_on_unlock_developer)
	dev_row.add_child(unlock_button)

	_dev_feedback = _make_label("", 18, Color(1.0, 0.85, 0.45))
	_dev_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_dev_feedback)

	_dev_open_button = _make_button("OPEN DEVELOPER PANEL", _show_developer)
	_dev_open_button.visible = false
	column.add_child(_dev_open_button)

	column.add_child(_spacer(6))
	column.add_child(_make_button("BACK", _show_main))


func _build_developer_panel() -> void:
	_dev_panel = _make_panel(Vector2(820, 660))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dev_panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)

	column.add_child(_make_label("DEVELOPER", 34, Color(1.0, 0.75, 0.35)))
	column.add_child(_make_label("Test tools. These change your save file.", 18, Color(0.78, 0.72, 0.66)))
	column.add_child(_spacer(4))

	_dev_state_label = _make_label("", 18, Color(0.72, 0.82, 0.92))
	column.add_child(_dev_state_label)

	column.add_child(_make_button("ADD $10,000 TEST CASH", _on_dev_cash))
	column.add_child(_make_button("UNLOCK ALL 8 CARS", _on_dev_cars))
	column.add_child(_make_button("MAX UPGRADES", _on_dev_upgrades))

	_debug_button = _make_button("DEBUG INFO: OFF", _on_dev_debug)
	column.add_child(_debug_button)

	_ultra_high_unlock_button = _make_button("DEV UNLOCK ULTRA HIGH: OFF", _on_dev_ultra_high_unlock)
	column.add_child(_ultra_high_unlock_button)

	# Day-night test tools.
	column.add_child(_make_label("DAY / NIGHT", 18, Color(0.7, 0.7, 0.75)))
	var day_row := HBoxContainer.new()
	day_row.add_theme_constant_override("separation", 10)
	column.add_child(day_row)
	for entry in [["DAY", 11.0], ["SUNSET", 17.6], ["NIGHT", 23.0]]:
		var day_button := Button.new()
		day_button.text = String(entry[0])
		day_button.custom_minimum_size = Vector2(0, 52)
		day_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		day_button.add_theme_font_size_override("font_size", 20)
		day_button.pressed.connect(_on_dev_day.bind(float(entry[1])))
		day_row.add_child(day_button)
	_cycle_button = _make_button("DAY CYCLE: 1x", _on_dev_cycle_speed)
	column.add_child(_cycle_button)
	column.add_child(_make_button("TOGGLE RAIN", _on_dev_rain))
	_day_label = _make_label("", 18, Color(0.72, 0.82, 0.92))
	column.add_child(_day_label)

	column.add_child(_make_button("RESET SAVE DATA", _on_dev_reset_save))
	_dev_panel_feedback = _make_label("", 18, Color(1.0, 0.85, 0.45))
	_dev_panel_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_dev_panel_feedback)
	column.add_child(_make_button("BACK", _show_options))


# ------------------------------------------------------------------ panels ---

func _show_main() -> void:
	_main_panel.visible = true
	_options_panel.visible = false
	_dev_panel.visible = false


func _show_options() -> void:
	_main_panel.visible = false
	_options_panel.visible = true
	_dev_panel.visible = false
	_refresh_options()


func _show_developer() -> void:
	_main_panel.visible = false
	_options_panel.visible = false
	_dev_panel.visible = true
	_refresh_developer()


func _refresh_options() -> void:
	_music_check.set_pressed_no_signal(Settings.music_enabled)
	if _rain_check != null:
		_rain_check.set_pressed_no_signal(Settings.rain_enabled)
	_volume_slider.set_value_no_signal(Settings.music_volume * 100.0)
	_volume_label.text = "Volume  %d%%" % int(Settings.music_volume * 100.0)
	_radio_check.set_pressed_no_signal(Settings.radio_enabled)
	_radio_slider.set_value_no_signal(Settings.radio_volume * 100.0)
	_radio_label.text = "Radio volume  %d%%" % int(Settings.radio_volume * 100.0)

	var names := ["Low", "Mid", "High", "Ultra", "Ultra High"]
	var notes := [
		"0.65 render scale, no shadows, 900 m view, thin traffic, 2 NPC cars.",
		"0.80 render scale, soft 60 m shadows, 1300 m view, 4 NPC cars.",
		"Full render scale, 110 m cascaded shadows, 1700 m view, 7 NPC cars.",
		"Full render scale, 200 m cascaded shadows, 2300 m view, 10 NPC cars.",
		"Max settings: volumetric fog, SSR, denser props, 4000 m view. Flagship only.",
	]
	# Disable the Ultra High button when the hardware gate locks it.
	var gm := get_node_or_null("/root/GraphicsManager")
	var locked := false
	var reason := ""
	if gm != null and gm.has_method("ultra_high_lock_reason"):
		reason = String(gm.ultra_high_lock_reason())
		locked = reason != ""
	for index in _graphics_buttons.size():
		var button: Button = _graphics_buttons[index]
		button.disabled = (index == 4 and locked)
		button.text = names[index].to_upper() if index == Settings.graphics else names[index]
	_graphics_label.text = "Now: %s.  %s" % [names[Settings.graphics], notes[Settings.graphics]]

	# Account status.
	if _account_status != null:
		var lp = _login_panel()
		if lp != null and lp.has_method("account_status_text"):
			_account_status.text = String(lp.account_status_text())
		else:
			_account_status.text = "Guest Mode — Saved Locally"
	if _acct_delete_btn != null:
		var lp2 = _login_panel()
		var signed := false
		if lp2 != null and lp2.has_method("is_signed_in"):
			signed = bool(lp2.is_signed_in())
		_acct_delete_btn.visible = signed
		_acct_logout_btn.visible = signed
	if Settings.is_mobile():
		_graphics_label.text += "  Phone mode: MSAA off, resolution adjusts to hold 60 FPS."
	elif Settings.graphics == 2:
		_graphics_label.text += "  MSAA 2x."
	elif Settings.graphics == 3:
		_graphics_label.text += "  MSAA 4x."
	elif Settings.graphics == 4:
		_graphics_label.text += "  Ultra High."
	if Settings.graphics == 4 and reason != "":
		_graphics_label.text += "  " + reason

	_dev_open_button.visible = Settings.developer_unlocked
	_dev_input.editable = not Settings.developer_unlocked
	if Settings.developer_unlocked:
		_dev_input.text = ""
		_dev_input.placeholder_text = "DEVELOPER UNLOCKED"
		_dev_feedback.text = "Developer panel is unlocked."


func _refresh_developer() -> void:
	_dev_state_label.text = "Cash $%s    Cars owned %d/%d    Engine Lv %d    Tires Lv %d" % [
		str(GameState.cash), GameState.owned.size(), GameState.cars.size(),
		GameState.engine_level, GameState.tire_level,
	]
	_debug_button.text = "DEBUG INFO: ON" if Settings.debug_info else "DEBUG INFO: OFF"
	var gm := get_node_or_null("/root/GraphicsManager")
	var unlocked := Settings.dev_unlock_ultra_high
	if gm != null:
		unlocked = unlocked or bool(gm.dev_unlock_ultra_high) or bool(gm.DEV_UNLOCK_ULTRA_HIGH)
	_ultra_high_unlock_button.text = "DEV UNLOCK ULTRA HIGH: ON" if unlocked else "DEV UNLOCK ULTRA HIGH: OFF"
	_cycle_button.text = "DAY CYCLE: %s" % Settings.day_speed_name()
	var clock := "--:--"
	if game != null and game.has_method("get_time_text"):
		clock = game.get_time_text()
	_day_label.text = "Time %s    Speed %s (24 h = %d s at 1x)" % [clock, Settings.day_speed_name(), 240]
	_dev_panel_feedback.text = ""


# ---------------------------------------------------------------- handlers ---

func _on_reset() -> void:
	# Always unpause first, then reset the car and restore the driving UI.
	if visible:
		close()
	if get_tree().paused:
		get_tree().paused = false
	if game != null:
		game.reset_car()


## Leave the current drive and open the start lobby (mode and options).
func _on_lobby() -> void:
	if visible:
		close()
	if game != null and game.has_method("open_lobby"):
		game.open_lobby()


func _on_music_toggled(on: bool) -> void:
	Settings.set_music_enabled(on)
	_refresh_options()


func _on_volume_changed(value: float) -> void:
	Settings.set_music_volume(value / 100.0)
	_volume_label.text = "Volume  %d%%" % int(value)


func _on_radio_toggled(on: bool) -> void:
	Settings.set_radio_enabled(on)
	_refresh_options()


func _on_radio_volume_changed(value: float) -> void:
	Settings.set_radio_volume(value / 100.0)
	_radio_label.text = "Radio volume  %d%%" % int(value)


func _on_rain_toggled(on: bool) -> void:
	if game != null and game.has_method("set_rain"):
		game.set_rain(on)
	_refresh_options()


func _on_graphics_pressed(index: int) -> void:
	if index == 4:
		var gm := get_node_or_null("/root/GraphicsManager")
		if gm != null and gm.has_method("request_ultra_high_confirmation"):
			var confirmed: bool = await gm.request_ultra_high_confirmation()
			if not confirmed:
				_refresh_options()
				return
			var bypass := false
			if gm.has_method("is_hardware_capable"):
				bypass = bool(gm.is_hardware_capable()) or bool(gm.dev_unlock_ultra_high) or bool(gm.DEV_UNLOCK_ULTRA_HIGH)
			if gm.has_method("apply_tier"):
				var ok: bool = bool(gm.apply_tier(4, bypass))
				if not ok:
					_refresh_options()
					return
		Settings.set_graphics(4)
		_refresh_options()
		return
	Settings.set_graphics(index)
	var gm2 := get_node_or_null("/root/GraphicsManager")
	if gm2 != null and gm2.has_method("apply_tier"):
		gm2.apply_tier(index)
	_refresh_options()


func _on_apply_code() -> void:
	# The developer code works in this field too, so a wrong field is not an error.
	if not Settings.developer_unlocked and Codes.is_developer_code(_code_input.text):
		Settings.unlock_developer()
		_code_input.text = ""
		_code_feedback.text = "Developer code accepted."
		_refresh_options()
		_show_developer()
		return
	var result := Codes.redeem(_code_input.text)
	_code_feedback.text = String(result.message)
	if bool(result.ok):
		_code_input.text = ""
		if game != null:
			game.on_reward_applied()


func _on_unlock_developer() -> void:
	if Settings.developer_unlocked:
		_dev_feedback.text = "Already unlocked."
		_refresh_options()
		return
	if Codes.is_developer_code(_dev_input.text):
		Settings.unlock_developer()
		_dev_input.text = ""
		_dev_feedback.text = ""
		_refresh_options()
		_show_developer()
	else:
		_dev_feedback.text = "Wrong developer code. Check every character."


func _on_dev_cash() -> void:
	GameState.add_cash(10000)
	_refresh_developer()
	_dev_panel_feedback.text = "Added $10,000."


func _on_dev_cars() -> void:
	GameState.unlock_all_cars()
	_refresh_developer()
	_dev_panel_feedback.text = "All 7 cars are unlocked."


func _on_dev_upgrades() -> void:
	GameState.max_upgrades()
	_refresh_developer()
	_dev_panel_feedback.text = "Engine and tires are at max level."


func _on_dev_debug() -> void:
	Settings.set_debug_info(not Settings.debug_info)
	if game != null:
		game.apply_debug_info()
	_refresh_developer()


func _on_dev_ultra_high_unlock() -> void:
	var gm := get_node_or_null("/root/GraphicsManager")
	var current := Settings.dev_unlock_ultra_high
	if gm != null:
		current = current or bool(gm.dev_unlock_ultra_high)
	var new_value := not current
	Settings.set_dev_unlock_ultra_high(new_value)
	if gm != null and gm.has_method("set_dev_unlock_ultra_high"):
		gm.set_dev_unlock_ultra_high(new_value)
	_refresh_developer()
	_dev_panel_feedback.text = "Ultra High gate: %s." % ("unlocked" if new_value else "locked")


func _on_dev_day(hours: float) -> void:
	if game != null and game.has_method("set_time_of_day"):
		game.set_time_of_day(hours)
	_refresh_developer()
	_dev_panel_feedback.text = "Time set to %s." % (game.get_time_text() if game != null and game.has_method("get_time_text") else "")


func _on_dev_cycle_speed() -> void:
	Settings.set_day_speed_index(Settings.day_speed_index + 1)
	_refresh_developer()
	_dev_panel_feedback.text = "Day cycle speed: %s." % Settings.day_speed_name()


func _on_dev_rain() -> void:
	if game != null and game.has_method("set_rain"):
		game.set_rain(not Settings.rain_enabled)
	_refresh_developer()
	_dev_panel_feedback.text = "Rain: %s" % ("ON" if Settings.rain_enabled else "OFF")


func _login_panel() -> Node:
	if game != null and game.get("login_panel") != null:
		return game.login_panel
	return get_node_or_null("/root/LoginPanel")


func _on_account_login() -> void:
	var lp = _login_panel()
	if lp != null and lp.has_method("open_account"):
		lp.open_account()
		if not lp.account_changed.is_connected(_refresh_options):
			lp.account_changed.connect(_refresh_options)
	_refresh_options()


func _on_account_create() -> void:
	_on_account_login()


func _on_account_google() -> void:
	var lp = _login_panel()
	if lp != null and lp.has_method("request_google"):
		lp.request_google()
		if not lp.account_changed.is_connected(_refresh_options):
			lp.account_changed.connect(_refresh_options)
	_refresh_options()


func _on_account_logout() -> void:
	var lp = _login_panel()
	if lp != null and lp.has_method("logout"):
		lp.logout()
	_refresh_options()


func _on_account_delete() -> void:
	var lp = _login_panel()
	if lp != null and lp.has_method("delete_current"):
		lp.delete_current()
	_refresh_options()


func _on_dev_reset_save() -> void:
	GameState.reset_save()
	_refresh_developer()
	_dev_panel_feedback.text = "Save reset to the starting state."


# ----------------------------------------------------------------- helpers ---

func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	return label


func _make_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 56)
	button.add_theme_font_size_override("font_size", 22)

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.13, 0.16, 0.22)
	normal.border_color = Color(0.30, 0.42, 0.58)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(10)
	button.add_theme_stylebox_override("normal", normal)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.26, 0.36)
	hover.border_color = Color(0.45, 0.62, 0.85)
	button.add_theme_stylebox_override("hover", hover)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.28, 0.40, 0.58)
	button.add_theme_stylebox_override("pressed", pressed)

	button.pressed.connect(callback)
	return button


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer
