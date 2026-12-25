extends CanvasLayer
## Login page. Players can create a local account, log in, delete it or open the
## download page. "Login with Google" uses Firebase when configured
## (see FIREBASE_SETUP.md); otherwise it opens the browser.

signal login_success(account: String)
signal account_changed

var game = null

var _signed_in_user: String = ""
var _suspend_save: bool = false

const ACCOUNTS_PATH := "user://accounts.json"

var _panel: Control
var _email: LineEdit
var _password: LineEdit
var _status: Label

var _accounts: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	_load_accounts()
	_build()
	# Guest mode is the default: keep the login panel hidden until the player opens it.
	if _panel != null:
		_panel.visible = false
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null:
		cloud.auth_succeeded.connect(_on_cloud_auth_succeeded)
		cloud.auth_failed.connect(_on_cloud_auth_failed)
		cloud.sync_failed.connect(_on_cloud_sync_failed)
	# Keep a signed-in local account's progress up to date.
	var gs = get_node_or_null("/root/GameState")
	if gs != null:
		if gs.has_signal("cash_changed") and not gs.cash_changed.is_connected(_on_game_state_changed):
			gs.cash_changed.connect(_on_game_state_changed)
		if gs.has_signal("garage_changed") and not gs.garage_changed.is_connected(_on_game_state_changed):
			gs.garage_changed.connect(_on_game_state_changed)


func _build() -> void:
	_panel = Control.new()
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	add_child(_panel)

	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.08, 1.0)
	bg.anchor_left = 0.0
	bg.anchor_top = 0.0
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	_panel.add_child(bg)

	var column := VBoxContainer.new()
	column.anchor_left = 0.5
	column.anchor_top = 0.5
	column.anchor_right = 0.5
	column.anchor_bottom = 0.5
	column.offset_left = -260.0
	column.offset_right = 260.0
	column.offset_top = -320.0
	column.offset_bottom = 320.0
	column.add_theme_constant_override("separation", 14)
	_panel.add_child(column)

	var title := Label.new()
	title.text = "APEX DISTRICT 3D"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	column.add_child(title)

	var sub := Label.new()
	sub.text = "Log in to save your progress."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(sub)

	_email = LineEdit.new()
	_email.placeholder_text = "Email or username"
	_email.custom_minimum_size = Vector2(0, 52)
	column.add_child(_email)

	_password = LineEdit.new()
	_password.placeholder_text = "Password"
	_password.secret = true
	_password.custom_minimum_size = Vector2(0, 52)
	column.add_child(_password)

	var login_btn := Button.new()
	login_btn.text = "LOG IN"
	login_btn.custom_minimum_size = Vector2(0, 52)
	login_btn.pressed.connect(_on_login)
	column.add_child(login_btn)

	var create_btn := Button.new()
	create_btn.text = "CREATE ACCOUNT"
	create_btn.custom_minimum_size = Vector2(0, 52)
	create_btn.pressed.connect(_on_create)
	column.add_child(create_btn)

	var google_btn := Button.new()
	google_btn.text = "LOGIN WITH GOOGLE"
	google_btn.custom_minimum_size = Vector2(0, 52)
	google_btn.pressed.connect(_on_google)
	column.add_child(google_btn)

	var delete_btn := Button.new()
	delete_btn.text = "DELETE ACCOUNT"
	delete_btn.custom_minimum_size = Vector2(0, 52)
	delete_btn.pressed.connect(_on_delete)
	column.add_child(delete_btn)

	_status = Label.new()
	_status.text = ""
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)


func open() -> void:
	_panel.visible = true


func close() -> void:
	_panel.visible = false


func _on_login() -> void:
	var user := _email.text.strip_edges()
	var passw := _password.text
	if user == "" or passw == "":
		_status.text = "Type email and password."
		return
	if not _accounts.has(user):
		_status.text = "Account not found."
		return
	var entry: Dictionary = _accounts[user]
	if not _verify_password(passw, entry):
		_status.text = "Wrong password."
		return
	# Try cloud sign-in first when Firebase is configured.
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null and cloud.is_configured():
		_status.text = "Signing in to cloud..."
		var cloud_ok: bool = await cloud.sign_in_email(user, passw)
		if cloud_ok:
			cloud.suspend_push()
			var cloud_progress: Dictionary = await cloud.pull_progress()
			if not cloud_progress.is_empty():
				_apply_progress_data(cloud_progress)
			cloud.resume_push()
			_status.text = "Welcome back, %s." % user
			await get_tree().create_timer(0.6).timeout
			close()
			_signed_in_user = user
			account_changed.emit()
			login_success.emit(user)
			return
	# Fall back to the local account.
	_apply_progress(user)
	_status.text = "Welcome back, %s." % user
	await get_tree().create_timer(0.6).timeout
	close()
	_signed_in_user = user
	account_changed.emit()
	login_success.emit(user)


func _on_create() -> void:
	var user := _email.text.strip_edges()
	var passw := _password.text
	if user == "" or passw == "":
		_status.text = "Type email and password."
		return
	if passw.length() < 4:
		_status.text = "Password must be at least 4 characters."
		return
	if user.length() < 3:
		_status.text = "Username must be at least 3 characters."
		return
	if _accounts.has(user):
		_status.text = "Account already exists."
		return
	var salt := _make_salt()
	_accounts[user] = {"salt": salt, "password_hash": _hash_password(passw, salt), "progress": _capture_progress()}
	_save_accounts()
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null and cloud.is_configured():
		_status.text = "Creating cloud account..."
		var cloud_ok: bool = await cloud.sign_up_email(user, passw)
		if cloud_ok:
			await cloud.push_progress(_capture_progress())
	_status.text = "Account created."
	await get_tree().create_timer(0.6).timeout
	close()
	_signed_in_user = user
	account_changed.emit()
	login_success.emit(user)


func _on_google() -> void:
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null and cloud.is_configured() and cloud.google_client_id != "":
		_status.text = "Opening Google sign-in..."
		cloud.sign_in_google()
		return
	_status.text = "Google Sign-In not configured yet — use Guest Mode or local account."


func _on_delete() -> void:
	var user := _email.text.strip_edges()
	if not _accounts.has(user):
		_status.text = "Account not found."
		return
	_accounts.erase(user)
	_save_accounts()
	if _signed_in_user == user:
		_signed_in_user = ""
		account_changed.emit()
	_status.text = "Account deleted."


func _on_cloud_auth_succeeded(user: String) -> void:
	var cloud = get_node_or_null("/root/CloudSync")
	_status.text = "Signed in. Loading progress..."
	if cloud != null:
		cloud.suspend_push()
		var progress: Dictionary = await cloud.pull_progress()
		if not progress.is_empty():
			_apply_progress_data(progress)
		cloud.resume_push()
	_status.text = "Welcome, %s." % user
	await get_tree().create_timer(0.6).timeout
	close()
	_signed_in_user = user
	account_changed.emit()
	login_success.emit(user)


func _on_cloud_auth_failed(message: String) -> void:
	_status.text = message


func _on_cloud_sync_failed(message: String) -> void:
	_status.text = "Cloud sync failed: %s" % message


func _apply_progress_data(progress: Dictionary) -> void:
	if progress.is_empty() or GameState == null:
		return
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null:
		cloud.suspend_push()
	_suspend_save = true
	GameState.cash = int(progress.get("cash", GameState.cash))
	GameState.owned = progress.get("owned", GameState.owned).duplicate()
	GameState.current_car = int(progress.get("current_car", GameState.current_car))
	GameState.engine_level = int(progress.get("engine_level", GameState.engine_level))
	GameState.tire_level = int(progress.get("tire_level", GameState.tire_level))
	GameState.paint = int(progress.get("paint", GameState.paint))
	GameState.cash_changed.emit(GameState.cash)
	GameState.garage_changed.emit()
	GameState.save()
	_suspend_save = false
	if cloud != null:
		cloud.resume_push()


## Keep the signed-in local account's stored progress in step with the game.
## Normal play saves to the shared guest files; this only copies the snapshot
## into user://accounts.json so the next login restores the latest progress.
func _on_game_state_changed(_value = null) -> void:
	if _suspend_save or _signed_in_user == "" or GameState == null:
		return
	if not _accounts.has(_signed_in_user):
		return
	_accounts[_signed_in_user]["progress"] = _capture_progress()
	_save_accounts()


func _capture_progress() -> Dictionary:
	if GameState == null:
		return {}
	return {
		"cash": GameState.cash,
		"owned": GameState.owned.duplicate(),
		"current_car": GameState.current_car,
		"engine_level": GameState.engine_level,
		"tire_level": GameState.tire_level,
		"paint": GameState.paint,
	}


func _apply_progress(user: String) -> void:
	var progress: Dictionary = _accounts[user].get("progress", {})
	if progress.is_empty():
		return
	if GameState == null:
		return
	var cloud = get_node_or_null("/root/CloudSync")
	if cloud != null:
		cloud.suspend_push()
	_suspend_save = true
	GameState.cash = int(progress.get("cash", GameState.cash))
	GameState.owned = progress.get("owned", GameState.owned).duplicate()
	GameState.current_car = int(progress.get("current_car", GameState.current_car))
	GameState.engine_level = int(progress.get("engine_level", GameState.engine_level))
	GameState.tire_level = int(progress.get("tire_level", GameState.tire_level))
	GameState.paint = int(progress.get("paint", GameState.paint))
	GameState.cash_changed.emit(GameState.cash)
	GameState.garage_changed.emit()
	GameState.save()
	_suspend_save = false
	var cloud2 = get_node_or_null("/root/CloudSync")
	if cloud2 != null:
		cloud2.resume_push()



func _on_logout() -> void:
	_signed_in_user = ""
	account_changed.emit()
	_status.text = "Logged out. Guest Mode — Saved Locally."


## Status line for the Settings -> Account section.
func open_account() -> void:
	open()


func request_google() -> void:
	_on_google()


func delete_current() -> void:
	if _signed_in_user == "":
		_status.text = "Not signed in."
		return
	_email.text = _signed_in_user
	_on_delete()


func logout() -> void:
	_on_logout()


func account_status_text() -> String:
	if _signed_in_user != "":
		return "Signed in as %s" % _signed_in_user
	return "Guest Mode — Saved Locally"


func is_signed_in() -> bool:
	return _signed_in_user != ""


func _make_salt() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	return bytes.hex_encode()


func _hash_password(password: String, salt: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update((salt + password).to_utf8_buffer())
	return ctx.finish().hex_encode()


func _verify_password(password: String, entry: Dictionary) -> bool:
	if entry.has("password_hash") and entry.has("salt"):
		return _hash_password(password, String(entry.salt)) == String(entry.password_hash)
	# Legacy plain-text entry: accept once, then upgrade to a salted hash.
	if String(entry.get("password", "")) == password:
		var salt := _make_salt()
		entry["salt"] = salt
		entry["password_hash"] = _hash_password(password, salt)
		entry.erase("password")
		_save_accounts()
		return true
	return false


func _load_accounts() -> void:
	if not FileAccess.file_exists(ACCOUNTS_PATH):
		return
	var file := FileAccess.open(ACCOUNTS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		_accounts = parsed


func _save_accounts() -> void:
	var file := FileAccess.open(ACCOUNTS_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(_accounts))
	file.close()
