extends Node
## Cloud sync helper for Firebase Authentication and Cloud Firestore.
## Configure it with user://firebase_config.json (see FIREBASE_SETUP.md).

signal auth_succeeded(user: String)
signal auth_failed(message: String)
signal progress_loaded(progress: Dictionary)
signal progress_saved()
signal sync_failed(message: String)

const CONFIG_PATH := "user://firebase_config.json"
const SESSION_PATH := "user://firebase_session.json"
const DEFAULT_PORT := 8765

var api_key: String = ""
var project_id: String = ""
var google_client_id: String = ""
var redirect_port: int = DEFAULT_PORT

var id_token: String = ""
var refresh_token: String = ""
var uid: String = ""
var user_email: String = ""
var expires_at: float = 0.0

var _tcp_server: TCPServer = null
var _oauth_conn: StreamPeerTCP = null
var _oauth_buffer: String = ""
var _awaiting_oauth: bool = false
var _oauth_state: String = ""
var _code_verifier: String = ""
var _oauth_port: int = DEFAULT_PORT
var _oauth_timeout: float = 0.0

var _push_timer: float = 0.0
var _push_pending: bool = false
var _suspend_push: bool = false


func _ready() -> void:
	_load_config()
	_load_session()
	var gs = get_node_or_null("/root/GameState")
	if gs != null:
		if gs.has_signal("cash_changed"):
			gs.cash_changed.connect(_on_state_changed)
		if gs.has_signal("garage_changed"):
			gs.garage_changed.connect(_on_state_changed)


func _process(delta: float) -> void:
	if _awaiting_oauth:
		_oauth_timeout -= delta
		if _oauth_timeout <= 0.0:
			_fail_oauth("Google sign-in timed out.")
			return
		if _oauth_conn == null and _tcp_server != null and _tcp_server.is_connection_available():
			_oauth_conn = _tcp_server.take_connection()
			_oauth_buffer = ""
		if _oauth_conn != null:
			if _oauth_conn.get_available_bytes() > 0:
				_oauth_buffer += _oauth_conn.get_string(_oauth_conn.get_available_bytes())
			if _oauth_buffer.find("\r\n\r\n") >= 0:
				_handle_oauth_request()
	if _push_pending:
		_push_timer -= delta
		if _push_timer <= 0.0:
			_push_pending = false
			_do_push()


func is_configured() -> bool:
	return api_key != "" and project_id != ""


func is_signed_in() -> bool:
	return uid != "" and id_token != ""


func suspend_push() -> void:
	_suspend_push = true


func resume_push() -> void:
	_suspend_push = false


func sign_out() -> void:
	id_token = ""
	refresh_token = ""
	uid = ""
	user_email = ""
	expires_at = 0.0
	_save_session()


func sign_up_email(email: String, password: String) -> bool:
	var url := "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=%s" % api_key
	var body := {"email": email, "password": password, "returnSecureToken": true}
	var r := await _http_post(url, body)
	if not r.ok:
		auth_failed.emit(_auth_error(r))
		return false
	var data: Dictionary = JSON.parse_string(r.body)
	_set_session(data)
	return true


func sign_in_email(email: String, password: String) -> bool:
	var url := "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=%s" % api_key
	var body := {"email": email, "password": password, "returnSecureToken": true}
	var r := await _http_post(url, body)
	if not r.ok:
		auth_failed.emit(_auth_error(r))
		return false
	var data: Dictionary = JSON.parse_string(r.body)
	_set_session(data)
	return true


func sign_in_google() -> void:
	if not is_configured() or google_client_id == "":
		auth_failed.emit("Firebase is not configured. See FIREBASE_SETUP.md.")
		return
	_awaiting_oauth = true
	_oauth_timeout = 120.0
	_oauth_state = _random_string(24)
	_code_verifier = _random_string(64)
	var challenge := _code_challenge(_code_verifier)
	_tcp_server = TCPServer.new()
	_oauth_port = redirect_port
	var bound := false
	for port in range(redirect_port, redirect_port + 10):
		if _tcp_server.listen(port, "127.0.0.1") == OK:
			_oauth_port = port
			bound = true
			break
	if not bound:
		_fail_oauth("Could not open the local sign-in port.")
		return
	var redirect_uri := "http://127.0.0.1:%d" % _oauth_port
	var url := "https://accounts.google.com/o/oauth2/v2/auth?client_id=%s&redirect_uri=%s&response_type=code&scope=%s&state=%s&code_challenge=%s&code_challenge_method=S256&access_type=offline&prompt=select_account" % [
		google_client_id.uri_encode(),
		redirect_uri.uri_encode(),
		"openid%20email%20profile",
		_oauth_state.uri_encode(),
		challenge.uri_encode(),
	]
	OS.shell_open(url)


func pull_progress() -> Dictionary:
	if not is_signed_in():
		return {}
	if not await _ensure_token():
		return {}
	var url := "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/users/%s" % [project_id, uid]
	var r := await _http_get(url, ["Authorization: Bearer %s" % id_token])
	if r.code == 404:
		return {}
	if not r.ok:
		sync_failed.emit(_http_error(r))
		return {}
	var data: Dictionary = JSON.parse_string(r.body)
	if not data.has("fields"):
		return {}
	return _from_firestore_fields(data.fields)


func push_progress(progress: Dictionary) -> bool:
	if not is_signed_in():
		return false
	if not await _ensure_token():
		return false
	var url := "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents/users/%s" % [project_id, uid]
	var mask := ""
	for key in progress.keys():
		if mask != "":
			mask += "&"
		mask += "updateMask.fieldPaths=%s" % String(key).uri_encode()
	url += "?" + mask
	var body := {"fields": _to_firestore_fields(progress)}
	var r := await _http_patch(url, body, ["Authorization: Bearer %s" % id_token])
	if not r.ok:
		sync_failed.emit(_http_error(r))
		return false
	progress_saved.emit()
	return true


func _on_state_changed(_value = null) -> void:
	if _suspend_push or not is_signed_in():
		return
	_push_pending = true
	_push_timer = 2.0


func _do_push() -> void:
	if not is_signed_in():
		return
	var gs = get_node_or_null("/root/GameState")
	if gs == null:
		return
	var progress := {
		"cash": gs.cash,
		"owned": gs.owned.duplicate(),
		"current_car": gs.current_car,
		"engine_level": gs.engine_level,
		"tire_level": gs.tire_level,
		"paint": gs.paint,
	}
	await push_progress(progress)


func _handle_oauth_request() -> void:
	var header_end := _oauth_buffer.find("\r\n\r\n")
	var headers := _oauth_buffer.substr(0, header_end)
	var first_line := headers.split("\r\n")[0]
	var parts := first_line.split(" ")
	var path := ""
	if parts.size() >= 2:
		path = parts[1]
	var code := ""
	var state := ""
	var error := ""
	var query := ""
	if path.find("?") >= 0:
		query = path.split("?")[1]
	for pair in query.split("&"):
		var kv := pair.split("=")
		if kv.size() != 2:
			continue
		var key := kv[0].uri_decode()
		var val := kv[1].uri_decode()
		if key == "code":
			code = val
		elif key == "state":
			state = val
		elif key == "error":
			error = val
	var response := "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nConnection: close\r\n\r\n<html><body><h2>You can close this window.</h2></body></html>"
	if _oauth_conn != null:
		_oauth_conn.put_data(response.to_utf8_buffer())
		_oauth_conn.disconnect_from_host()
	_oauth_conn = null
	_awaiting_oauth = false
	if _tcp_server != null:
		_tcp_server.stop()
		_tcp_server = null
	if error != "":
		auth_failed.emit("Google sign-in failed: %s" % error)
		return
	if state != _oauth_state:
		auth_failed.emit("Google sign-in state mismatch.")
		return
	if code == "":
		auth_failed.emit("Google sign-in did not return a code.")
		return
	await _finish_oauth(code)


func _finish_oauth(code: String) -> void:
	var redirect_uri := "http://127.0.0.1:%d" % _oauth_port
	var body := "code=%s&client_id=%s&redirect_uri=%s&grant_type=authorization_code&code_verifier=%s" % [
		code.uri_encode(),
		google_client_id.uri_encode(),
		redirect_uri.uri_encode(),
		_code_verifier.uri_encode(),
	]
	var r := await _http_post_form("https://oauth2.googleapis.com/token", body)
	if not r.ok:
		auth_failed.emit(_http_error(r))
		return
	var token_data: Dictionary = JSON.parse_string(r.body)
	var google_id_token: String = String(token_data.get("id_token", ""))
	if google_id_token == "":
		auth_failed.emit("Google did not return an ID token.")
		return
	var url := "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=%s" % api_key
	var post_body := "id_token=%s&providerId=google.com" % google_id_token
	var fb_body := {"postBody": post_body, "requestUri": "http://localhost", "returnSecureToken": true}
	var fr := await _http_post(url, fb_body)
	if not fr.ok:
		auth_failed.emit(_auth_error(fr))
		return
	var data: Dictionary = JSON.parse_string(fr.body)
	_set_session(data)
	auth_succeeded.emit(String(data.get("email", user_email)))


func _fail_oauth(message: String) -> void:
	_awaiting_oauth = false
	if _oauth_conn != null:
		_oauth_conn.disconnect_from_host()
		_oauth_conn = null
	if _tcp_server != null:
		_tcp_server.stop()
		_tcp_server = null
	auth_failed.emit(message)


func _set_session(data: Dictionary) -> void:
	id_token = String(data.get("idToken", ""))
	refresh_token = String(data.get("refreshToken", refresh_token))
	uid = String(data.get("localId", uid))
	user_email = String(data.get("email", user_email))
	var expires_in := int(data.get("expiresIn", 3600))
	expires_at = Time.get_unix_time_from_system() + float(expires_in) - 60.0
	_save_session()


func _ensure_token() -> bool:
	if Time.get_unix_time_from_system() < expires_at:
		return true
	if refresh_token == "":
		return false
	var url := "https://securetoken.googleapis.com/v1/token?key=%s" % api_key
	var body := "grant_type=refresh_token&refresh_token=%s" % refresh_token.uri_encode()
	var r := await _http_post_form(url, body)
	if not r.ok:
		return false
	var data: Dictionary = JSON.parse_string(r.body)
	id_token = String(data.get("id_token", id_token))
	refresh_token = String(data.get("refresh_token", refresh_token))
	var expires_in := int(data.get("expires_in", 3600))
	expires_at = Time.get_unix_time_from_system() + float(expires_in) - 60.0
	_save_session()
	return id_token != ""


func _load_config() -> void:
	var path := CONFIG_PATH
	if not FileAccess.file_exists(path):
		path = "res://firebase_config.json"
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	api_key = String(parsed.get("api_key", ""))
	project_id = String(parsed.get("project_id", ""))
	google_client_id = String(parsed.get("google_client_id", ""))
	redirect_port = int(parsed.get("redirect_port", DEFAULT_PORT))


func _load_session() -> void:
	if not FileAccess.file_exists(SESSION_PATH):
		return
	var file := FileAccess.open(SESSION_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	id_token = String(parsed.get("id_token", ""))
	refresh_token = String(parsed.get("refresh_token", ""))
	uid = String(parsed.get("uid", ""))
	user_email = String(parsed.get("email", ""))
	expires_at = float(parsed.get("expires_at", 0.0))


func _save_session() -> void:
	var data := {
		"id_token": id_token,
		"refresh_token": refresh_token,
		"uid": uid,
		"email": user_email,
		"expires_at": expires_at,
	}
	var file := FileAccess.open(SESSION_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))
	file.close()


func _http_get(url: String, headers: PackedStringArray = []) -> Dictionary:
	return await _http_request(HTTPClient.METHOD_GET, url, headers, "")


func _http_post(url: String, body: Dictionary) -> Dictionary:
	var headers := PackedStringArray(["Content-Type: application/json"])
	return await _http_request(HTTPClient.METHOD_POST, url, headers, JSON.stringify(body))


func _http_post_form(url: String, body: String) -> Dictionary:
	var headers := PackedStringArray(["Content-Type: application/x-www-form-urlencoded"])
	return await _http_request(HTTPClient.METHOD_POST, url, headers, body)


func _http_patch(url: String, body: Dictionary, headers: PackedStringArray) -> Dictionary:
	var all_headers := PackedStringArray(["Content-Type: application/json"])
	for h in headers:
		all_headers.append(h)
	return await _http_request(HTTPClient.METHOD_PATCH, url, all_headers, JSON.stringify(body))


func _http_request(method: int, url: String, headers: PackedStringArray, body: String) -> Dictionary:
	var http := HTTPRequest.new()
	add_child(http)
	var err := http.request(url, headers, method, body)
	if err != OK:
		http.queue_free()
		return {"ok": false, "code": 0, "body": ""}
	var result: Array = await http.request_completed
	http.queue_free()
	var code := int(result[1])
	var text := ""
	if result[3] is PackedByteArray:
		text = (result[3] as PackedByteArray).get_string_from_utf8()
	return {"ok": code >= 200 and code < 300, "code": code, "body": text}


func _auth_error(r: Dictionary) -> String:
	var data = JSON.parse_string(r.body)
	if typeof(data) == TYPE_DICTIONARY:
		var err = data.get("error", {})
		if typeof(err) == TYPE_DICTIONARY:
			return String(err.get("message", "Auth failed."))
	return "Auth failed."


func _http_error(r: Dictionary) -> String:
	var data = JSON.parse_string(r.body)
	if typeof(data) == TYPE_DICTIONARY:
		var err = data.get("error", {})
		if typeof(err) == TYPE_DICTIONARY:
			return String(err.get("message", "Request failed."))
	return "Request failed (HTTP %d)." % r.code


func _random_string(length: int) -> String:
	var chars := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
	var out := ""
	for i in range(length):
		out += chars[randi() % chars.length()]
	return out


func _code_challenge(verifier: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(verifier.to_utf8_buffer())
	var digest := ctx.finish()
	var b64 := Marshalls.raw_to_base64(digest)
	return b64.replace("=", "").replace("+", "-").replace("/", "_")


func _to_firestore_fields(progress: Dictionary) -> Dictionary:
	var fields := {}
	for key in progress.keys():
		fields[key] = _to_firestore_value(progress[key])
	return fields


func _to_firestore_value(value) -> Dictionary:
	if typeof(value) == TYPE_INT:
		return {"integerValue": str(value)}
	if typeof(value) == TYPE_FLOAT:
		return {"doubleValue": value}
	if typeof(value) == TYPE_BOOL:
		return {"booleanValue": value}
	if typeof(value) == TYPE_STRING:
		return {"stringValue": value}
	if typeof(value) == TYPE_ARRAY:
		var values := []
		for item in value:
			values.append({"value": _to_firestore_value(item)})
		# Firestore expects arrayValue.values as Value objects directly.
		var direct := []
		for item in value:
			direct.append(_to_firestore_value(item))
		return {"arrayValue": {"values": direct}}
	return {"stringValue": str(value)}


func _from_firestore_fields(fields: Dictionary) -> Dictionary:
	var progress := {}
	for key in fields.keys():
		progress[key] = _from_firestore_value(fields[key])
	return progress


func _from_firestore_value(value: Dictionary):
	if value.has("integerValue"):
		return int(value.integerValue)
	if value.has("doubleValue"):
		return float(value.doubleValue)
	if value.has("booleanValue"):
		return bool(value.booleanValue)
	if value.has("stringValue"):
		return String(value.stringValue)
	if value.has("arrayValue"):
		var arr: Array = []
		var values = value.arrayValue.get("values", [])
		for item in values:
			arr.append(_from_firestore_value(item))
		return arr
	return null
