extends SceneTree
## Headless checks for CloudSync and LoginPanel.
## Run with: Godot --headless --path . --script tests/test_cloudsync_login.gd

var pass_count: int = 0
var fail_count: int = 0

var _backup_config: String = ""
var _had_config: bool = false
var _backup_session: String = ""
var _had_session: bool = false
var _backup_accounts: String = ""
var _had_accounts: bool = false
var _backup_save: String = ""
var _had_save: bool = false

var _gs_initial: Dictionary = {}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await _backup_files()
	await _run_tests()
	await _restore_files()
	print("SUMMARY: %d passed, %d failed" % [pass_count, fail_count])
	quit(1 if fail_count > 0 else 0)


func _backup_files() -> void:
	var paths := {
		"user://firebase_config.json": "_backup_config",
		"user://firebase_session.json": "_backup_session",
		"user://accounts.json": "_backup_accounts",
		"user://apex_save.json": "_backup_save",
	}
	for path in paths.keys():
		var var_name: String = paths[path]
		if FileAccess.file_exists(path):
			var f := FileAccess.open(path, FileAccess.READ)
			set(var_name, f.get_as_text())
			f.close()
			if var_name == "_backup_config":
				_had_config = true
			elif var_name == "_backup_session":
				_had_session = true
			elif var_name == "_backup_accounts":
				_had_accounts = true
			elif var_name == "_backup_save":
				_had_save = true
			# Remove so tests start clean.
			DirAccess.remove_absolute(path)
	var gs = root.get_node_or_null("GameState")
	if gs != null:
		_gs_initial = {
			"cash": gs.cash,
			"owned": gs.owned.duplicate(),
			"current_car": gs.current_car,
			"engine_level": gs.engine_level,
			"tire_level": gs.tire_level,
			"paint": gs.paint,
		}


func _restore_files() -> void:
	if _had_config:
		_write_text("user://firebase_config.json", _backup_config)
	if _had_session:
		_write_text("user://firebase_session.json", _backup_session)
	if _had_accounts:
		_write_text("user://accounts.json", _backup_accounts)
	if _had_save:
		_write_text("user://apex_save.json", _backup_save)
	var gs = root.get_node_or_null("GameState")
	if gs != null and not _gs_initial.is_empty():
		gs.cash = int(_gs_initial.cash)
		gs.owned = _gs_initial.owned.duplicate()
		gs.current_car = int(_gs_initial.current_car)
		gs.engine_level = int(_gs_initial.engine_level)
		gs.tire_level = int(_gs_initial.tire_level)
		gs.paint = int(_gs_initial.paint)


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func check(cond: bool, name: String) -> void:
	if cond:
		pass_count += 1
		print("PASS: " + name)
	else:
		fail_count += 1
		print("FAIL: " + name)


func _run_tests() -> void:
	await _test_cloudsync()
	await _test_loginpanel()


func _test_cloudsync() -> void:
	var CS = load("res://scripts/CloudSync.gd")
	var cs = CS.new()
	root.add_child(cs)

	check(not cs.is_configured(), "CloudSync not configured without config file")
	check(not cs.is_signed_in(), "CloudSync not signed in initially")

	# sign_out clears fields.
	cs.id_token = "tok"
	cs.refresh_token = "ref"
	cs.uid = "uid1"
	cs.user_email = "a@b.com"
	cs.expires_at = 123.0
	cs.sign_out()
	check(cs.id_token == "" and cs.refresh_token == "" and cs.uid == "" and cs.user_email == "" and cs.expires_at == 0.0, "sign_out clears session fields")

	# Firestore field round trip.
	var progress := {
		"cash": 1234,
		"owned": [0, 2, 5],
		"current_car": 2,
		"engine_level": 3,
		"tire_level": 1,
		"paint": 2,
		"flag": true,
		"name": "test",
	}
	var fields: Dictionary = cs._to_firestore_fields(progress)
	var back: Dictionary = cs._from_firestore_fields(fields)
	check(back == progress, "Firestore fields round trip")

	# Guards without sign-in.
	check(await cs.pull_progress() == {}, "pull_progress returns empty when not signed in")
	check(not await cs.push_progress(progress), "push_progress returns false when not signed in")

	# _ensure_token fails without refresh token.
	cs.expires_at = 0.0
	cs.refresh_token = ""
	check(not await cs._ensure_token(), "_ensure_token fails without refresh token")

	# _on_state_changed respects suspend and sign-in.
	cs.uid = "uid1"
	cs.id_token = "tok"
	cs._suspend_push = true
	cs._push_pending = false
	cs._on_state_changed()
	check(not cs._push_pending, "_on_state_changed does not push while suspended")
	cs._suspend_push = false
	cs._on_state_changed()
	check(cs._push_pending, "_on_state_changed sets pending push when signed in")

	# Session save/load round trip.
	cs.id_token = "idtok"
	cs.refresh_token = "reftok"
	cs.uid = "uid9"
	cs.user_email = "x@y.com"
	cs.expires_at = 999.0
	cs._save_session()
	cs.id_token = ""
	cs.refresh_token = ""
	cs.uid = ""
	cs.user_email = ""
	cs.expires_at = 0.0
	cs._load_session()
	check(cs.id_token == "idtok" and cs.refresh_token == "reftok" and cs.uid == "uid9" and cs.user_email == "x@y.com" and cs.expires_at == 999.0, "session save/load round trip")

	# Config load from user file.
	var cfg_text := "{\"api_key\":\"abc\",\"project_id\":\"pid\",\"google_client_id\":\"gid\",\"redirect_port\":9000}"
	_write_text("user://firebase_config.json", cfg_text)
	cs.api_key = ""
	cs.project_id = ""
	cs.google_client_id = ""
	cs.redirect_port = 8765
	cs._load_config()
	check(cs.is_configured() and cs.api_key == "abc" and cs.project_id == "pid" and cs.google_client_id == "gid" and cs.redirect_port == 9000, "config load from user file")

	cs.queue_free()


func _test_loginpanel() -> void:
	var LP = load("res://scripts/LoginPanel.gd")
	var lp = LP.new()
	root.add_child(lp)

	# Account creation.
	lp._email.text = "tester@example.com"
	lp._password.text = "secret"
	await lp._on_create()
	check(lp._accounts.has("tester@example.com"), "create account stores account")
	check(lp._status.text == "Account created.", "create account status text")

	# Login with wrong password.
	lp._email.text = "tester@example.com"
	lp._password.text = "wrong"
	await lp._on_login()
	check(lp._status.text == "Wrong password.", "login rejects wrong password")

	# Capture progress shape.
	var progress: Dictionary = lp._capture_progress()
	check(progress.has("cash") and progress.has("owned") and progress.has("current_car") and progress.has("engine_level") and progress.has("tire_level") and progress.has("paint"), "capture progress has expected keys")

	# Apply progress updates GameState.
	var gs = root.get_node_or_null("GameState")
	if gs != null:
		var cloud = root.get_node_or_null("CloudSync")
		if cloud != null:
			cloud.suspend_push()
		var p := {"cash": 5000, "owned": [0, 1], "current_car": 1, "engine_level": 2, "tire_level": 1, "paint": 3}
		lp._apply_progress_data(p)
		check(gs.cash == 5000 and gs.current_car == 1 and gs.engine_level == 2 and gs.tire_level == 1 and gs.paint == 3, "apply progress updates GameState")
		if cloud != null:
			cloud.resume_push()

	# Delete account.
	lp._email.text = "tester@example.com"
	lp._on_delete()
	check(not lp._accounts.has("tester@example.com"), "delete account removes account")
	check(lp._status.text == "Account deleted.", "delete account status text")

	# Login missing account.
	lp._email.text = "nobody@example.com"
	lp._password.text = "x"
	await lp._on_login()
	check(lp._status.text == "Account not found.", "login missing account status text")

	# Empty fields.
	lp._email.text = ""
	lp._password.text = ""
	await lp._on_login()
	check(lp._status.text == "Type email and password.", "login empty fields status text")

	lp.queue_free()