extends Node
## Player settings, saved to user://settings.json.
##
## Holds the music options, the graphics preset, the codes already claimed and
## the developer unlock. Game.scene listens to the signals and applies them.

signal music_changed
signal graphics_changed

const SAVE_PATH := "user://settings.json"
const GRAPHICS_NAMES := ["LOW", "MID", "HIGH", "ULTRA"]

var music_enabled := true
var music_volume := 0.45   # 0..1
var graphics := 1          # 0 = LOW, 1 = MID, 2 = HIGH, 3 = ULTRA
var claimed_codes: Array = []
var developer_unlocked := false
var debug_info := false


func _ready() -> void:
	_load()


func set_music_enabled(on: bool) -> void:
	music_enabled = on
	save()
	music_changed.emit()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	save()
	music_changed.emit()


func set_graphics(preset: int) -> void:
	graphics = clampi(preset, 0, 3)
	save()
	graphics_changed.emit()


func claim_code(code: String) -> bool:
	if claimed_codes.has(code):
		return false
	claimed_codes.append(code)
	save()
	return true


func unlock_developer() -> void:
	developer_unlocked = true
	save()


func set_debug_info(on: bool) -> void:
	debug_info = on
	save()


# ------------------------------------------------------------------- save ---

func save() -> void:
	var data := {
		"music_enabled": music_enabled,
		"music_volume": music_volume,
		"graphics": graphics,
		"claimed_codes": claimed_codes,
		"developer_unlocked": developer_unlocked,
		"debug_info": debug_info,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write settings file.")
		return
	file.store_string(JSON.stringify(data))
	file.close()


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	music_enabled = bool(parsed.get("music_enabled", true))
	music_volume = clampf(float(parsed.get("music_volume", 0.45)), 0.0, 1.0)
	graphics = clampi(int(parsed.get("graphics", 1)), 0, 3)
	developer_unlocked = bool(parsed.get("developer_unlocked", false))
	debug_info = bool(parsed.get("debug_info", false))

	claimed_codes.clear()
	for value in parsed.get("claimed_codes", []):
		claimed_codes.append(String(value))
