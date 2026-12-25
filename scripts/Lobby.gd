extends CanvasLayer
## Start lobby: PLAY, MODES, OPTIONS and QUIT.
##
## The lobby opens at launch over the paused game, and again from the Pause
## menu (LOBBY / MAIN MENU) or when a timed mode ends. It shows the current
## car, cash, selected mode and the last mode result. Process mode is ALWAYS,
## so it keeps working while the game tree is paused.

signal start_requested(mode: int)

var game = null

var _root: Control
var _main_panel: PanelContainer
var _modes_panel: PanelContainer
var _options_panel: PanelContainer

var _result_label: Label
var _info_label: Label
var _mode_summary: Label
var _start_button: Button
var _mode_buttons: Array = []
var _mode_detail: Label
var _modes_start_button: Button

var _music_check: CheckButton
var _volume_slider: HSlider
var _volume_label: Label
var _radio_check: CheckButton
var _radio_slider: HSlider
var _radio_label: Label
var _graphics_buttons: Array = []
var _graphics_label: Label
var _account_status: Label
var _acct_delete_btn: Button
var _acct_logout_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 9
	_build()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_P:
			# ESC goes back to the lobby main page, never straight into play.
			if _modes_panel.visible or _options_panel.visible:
				_show_main()
				get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ public ---

## Show the lobby main page. The result line is empty for a normal open, or
## the score text from a timed mode that just ended.
func open(result_text: String = "") -> void:
	_result_label.text = result_text
	_result_label.visible = result_text != ""
	_show_main()
	_refresh()
	visible = true


func close() -> void:
	visible = false
	_result_label.visible = false
	_result_label.text = ""


# ------------------------------------------------------------------- build ---

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_root)

	# Dark overlay: the city stays visible behind the lobby, without the HUD.
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.76)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)

	_build_main_panel()
	_build_modes_panel()
	_build_options_panel()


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
	style.bg_color = Color(0.06, 0.07, 0.11, 0.98)
	style.border_color = Color(0.45, 0.65, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(20)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _make_theme()
	_root.add_child(panel)
	return panel


## One theme for every lobby panel, so buttons, checks and sliders match the
## Pause menu and stay easy to tap on a phone screen.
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
	theme.set_color("font_color", "CheckButton", Color(0.90, 0.93, 1.0))
	theme.set_font_size("font_size", "CheckButton", 20)
	return theme


func _build_main_panel() -> void:
	_main_panel = _make_panel(Vector2(800, 600))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_main_panel.add_child(column)

	column.add_child(_make_label("APEX DISTRICT 3D", 46, Color(0.80, 0.92, 1.0)))
	column.add_child(_make_label("START LOBBY   ALPHA 2.5", 18, Color(0.62, 0.76, 0.92)))

	_result_label = _make_label("", 20, Color(1.0, 0.82, 0.35))
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_label.visible = false
	column.add_child(_result_label)

	_info_label = _make_label("", 19, Color(0.72, 0.86, 0.74))
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_info_label)

	_mode_summary = _make_label("", 19, Color(0.86, 0.89, 0.96))
	_mode_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_mode_summary)

	column.add_child(_spacer(4))
	_start_button = _make_button("START", _on_start_pressed, true, 66.0, 26)
	column.add_child(_start_button)
	column.add_child(_make_button("MODES", _show_modes))
	column.add_child(_make_button("OPTIONS", _show_options))
	column.add_child(_make_button("QUIT GAME", _on_quit_pressed, false, 50.0, 20))


func _build_modes_panel() -> void:
	_modes_panel = _make_panel(Vector2(840, 670))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_modes_panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	scroll.add_child(column)

	column.add_child(_make_label("GAME MODES", 36, Color(0.78, 0.90, 1.0)))
	column.add_child(_make_label("Pick a mode, then start. You can change it before every run.", 18, Color(0.72, 0.76, 0.84)))
	column.add_child(_spacer(4))

	for index in Settings.MODE_NAMES.size():
		var button := _make_button(String(Settings.MODE_NAMES[index]), _on_mode_pressed.bind(index), false, 62.0, 22)
		column.add_child(button)
		_mode_buttons.append(button)

	_mode_detail = _make_label("", 19, Color(0.82, 0.90, 1.0))
	_mode_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_mode_detail)
	column.add_child(_spacer(4))
	_modes_start_button = _make_button("START", _on_start_pressed, true, 62.0, 24)
	column.add_child(_modes_start_button)
	column.add_child(_make_button("BACK", _show_main))


func _build_options_panel() -> void:
	_options_panel = _make_panel(Vector2(840, 670))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_options_panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)

	column.add_child(_make_label("OPTIONS", 36, Color(0.78, 0.90, 1.0)))

	# Music and car audio.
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

	# Car radio.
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
		button.focus_mode = Control.FOCUS_NONE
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
	_account_status = _make_label("Guest Mode — Saved Locally", 17, Color(0.72, 0.82, 0.92))
	_account_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_account_status)
	var account_row := HBoxContainer.new()
	account_row.add_theme_constant_override("separation", 10)
	column.add_child(account_row)
	for entry in [["LOG IN", _on_account_login], ["CREATE ACCOUNT", _on_account_create], ["LOGIN WITH GOOGLE", _on_account_google]]:
		var b := Button.new()
		b.text = String(entry[0])
		b.custom_minimum_size = Vector2(0, 50)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(entry[1])
		account_row.add_child(b)
	_acct_delete_btn = Button.new()
	_acct_delete_btn.text = "DELETE ACCOUNT"
	_acct_delete_btn.custom_minimum_size = Vector2(0, 50)
	_acct_delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_acct_delete_btn.pressed.connect(_on_account_delete)
	column.add_child(_acct_delete_btn)
	_acct_logout_btn = Button.new()
	_acct_logout_btn.text = "LOG OUT"
	_acct_logout_btn.custom_minimum_size = Vector2(0, 50)
	_acct_logout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_acct_logout_btn.pressed.connect(_on_account_logout)
	column.add_child(_acct_logout_btn)

	column.add_child(_make_label("Player codes and the Developer panel are in the Pause menu.", 16, Color(0.62, 0.66, 0.74)))
	column.add_child(_spacer(4))
	column.add_child(_make_button("BACK", _show_main))


# ------------------------------------------------------------------ panels ---

func _show_main() -> void:
	_main_panel.visible = true
	_modes_panel.visible = false
	_options_panel.visible = false


func _show_modes() -> void:
	_main_panel.visible = false
	_modes_panel.visible = true
	_options_panel.visible = false
	_refresh_modes()


func _show_options() -> void:
	_main_panel.visible = false
	_modes_panel.visible = false
	_options_panel.visible = true
	_refresh_options()


# ---------------------------------------------------------------- refresh ---

func _refresh() -> void:
	var car_name := "Car"
	if GameState.cars.size() > 0:
		var car_index := clampi(GameState.current_car, 0, GameState.cars.size() - 1)
		car_name = String(GameState.cars[car_index].name)
	_info_label.text = "CAR:  %s      CASH:  $%s" % [car_name, _money(GameState.cash)]

	var mode := clampi(int(Settings.game_mode), 0, Settings.MODE_NAMES.size() - 1)
	_mode_summary.text = "MODE:  %s\n%s" % [Settings.MODE_NAMES[mode], Settings.MODE_NOTES[mode]]
	_start_button.text = "START  %s" % Settings.MODE_NAMES[mode]
	_modes_start_button.text = "START  %s" % Settings.MODE_NAMES[mode]

	for index in _mode_buttons.size():
		var button: Button = _mode_buttons[index]
		button.text = String(Settings.MODE_NAMES[index])
		if index == mode:
			button.text += "   -   SELECTED"
	_mode_detail.text = "%s:  %s" % [Settings.MODE_NAMES[mode], Settings.MODE_NOTES[mode]]

	_refresh_options()


func _refresh_options() -> void:
	_music_check.set_pressed_no_signal(Settings.music_enabled)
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
	var current := clampi(int(Settings.graphics), 0, names.size() - 1)
	for index in _graphics_buttons.size():
		var button: Button = _graphics_buttons[index]
		button.text = names[index].to_upper() if index == current else names[index]
	var text := "Now: %s.  %s" % [names[current], notes[current]]
	if Settings.is_mobile():
		text += "  Phone mode: MSAA off, resolution adjusts to hold 60 FPS."
	elif current == 2:
		text += "  MSAA 2x."
	elif current == 3:
		text += "  MSAA 4x."
	elif current == 4:
		text += "  Ultra High."
	var gm := get_node_or_null("/root/GraphicsManager")
	if gm != null and current == 4 and gm.has_method("ultra_high_lock_reason"):
		var reason := String(gm.ultra_high_lock_reason())
		if reason != "":
			text += "  " + reason
	_graphics_label.text = text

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


func _refresh_modes() -> void:
	_refresh()


# ---------------------------------------------------------------- handlers ---

func _on_start_pressed() -> void:
	start_requested.emit(clampi(int(Settings.game_mode), 0, Settings.MODE_NAMES.size() - 1))


func _on_mode_pressed(index: int) -> void:
	Settings.set_game_mode(index)
	_refresh()


func _on_quit_pressed() -> void:
	get_tree().quit()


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
	if index < 4:
		var gm2 := get_node_or_null("/root/GraphicsManager")
		if gm2 != null and gm2.has_method("apply_tier"):
			gm2.apply_tier(index)
	_refresh_options()


# ----------------------------------------------------------------- helpers ---

func _login_panel() -> Node:
	if game != null and game.get("login_panel") != null:
		return game.login_panel
	return get_node_or_null("/root/LoginPanel")


func _on_account_login() -> void:
	var lp = _login_panel()
	if lp != null and lp.has_method("open_account"):
		lp.open_account()
		if lp.has_signal("account_changed") and not lp.account_changed.is_connected(_refresh_options):
			lp.account_changed.connect(_refresh_options)
	_refresh_options()


func _on_account_create() -> void:
	_on_account_login()


func _on_account_google() -> void:
	var lp = _login_panel()
	if lp != null and lp.has_method("request_google"):
		lp.request_google()
		if lp.has_signal("account_changed") and not lp.account_changed.is_connected(_refresh_options):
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


func _make_label(text: String, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	label.add_theme_constant_override("outline_size", 3)
	return label


func _make_button(text: String, callback: Callable, accent: bool = false, height: float = 56.0, font_size: int = 22) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, height)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)

	var normal := StyleBoxFlat.new()
	normal.set_corner_radius_all(10)
	normal.set_border_width_all(1)
	if accent:
		normal.bg_color = Color(0.12, 0.38, 0.26)
		normal.border_color = Color(0.36, 0.86, 0.56)
	else:
		normal.bg_color = Color(0.13, 0.16, 0.22)
		normal.border_color = Color(0.30, 0.42, 0.58)
	button.add_theme_stylebox_override("normal", normal)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.17, 0.50, 0.33) if accent else Color(0.20, 0.26, 0.36)
	hover.border_color = Color(0.55, 0.95, 0.70) if accent else Color(0.45, 0.62, 0.85)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.22, 0.62, 0.40) if accent else Color(0.28, 0.40, 0.58)
	button.add_theme_stylebox_override("pressed", pressed)

	button.pressed.connect(callback)
	return button


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer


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
