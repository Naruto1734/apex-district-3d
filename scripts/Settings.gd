extends Node
## Player settings, saved to user://settings.json.
##
## Holds the music options, the graphics preset, the codes already claimed and
## the developer unlock. Game.scene listens to the signals and applies them.

signal music_changed
signal graphics_changed

const SAVE_PATH := "user://settings.json"
const GRAPHICS_NAMES := ["LOW", "MID", "HIGH", "ULTRA"]
# Day-night cycle speed in game hours per real second. 24 h = 240 s at 1x.
const DAY_SPEED_VALUES := [0.0, 0.04, 0.1, 0.25, 0.5]
const DAY_SPEED_NAMES := ["OFF", "0.5x", "1x", "2.5x", "5x"]

var music_enabled := true
var music_volume := 0.45   # 0..1
var graphics := 1          # 0 = LOW, 1 = MID, 2 = HIGH, 3 = ULTRA
var day_speed_index := 2   # index into DAY_SPEED_VALUES
var camera_mode := 0       # 0 = Chase, 1 = Seat, 2 = Right, 3 = Left
var radio_enabled := true
var radio_station := 1     # 0 = OFF, 1..3 = FM stations
var radio_volume := 0.5    # 0..1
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


func set_day_speed_index(index: int) -> void:
	day_speed_index = posmod(index, DAY_SPEED_VALUES.size())
	save()


func set_camera_mode(mode: int) -> void:
	camera_mode = clampi(mode, 0, 3)
	save()


func set_radio_enabled(on: bool) -> void:
	radio_enabled = on
	save()
	music_changed.emit()


func set_radio_station(index: int) -> void:
	radio_station = clampi(index, 0, 3)
	save()
	music_changed.emit()


func set_radio_volume(value: float) -> void:
	radio_volume = clampf(value, 0.0, 1.0)
	save()
	music_changed.emit()


func day_speed_name() -> String:
	return DAY_SPEED_NAMES[clampi(day_speed_index, 0, DAY_SPEED_NAMES.size() - 1)]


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
		"day_speed_index": day_speed_index,
		"camera_mode": camera_mode,
		"radio_enabled": radio_enabled,
		"radio_station": radio_station,
		"radio_volume": radio_volume,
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
	day_speed_index = posmod(int(parsed.get("day_speed_index", 2)), DAY_SPEED_VALUES.size())
	camera_mode = clampi(int(parsed.get("camera_mode", 0)), 0, 3)
	radio_enabled = bool(parsed.get("radio_enabled", true))
	radio_station = clampi(int(parsed.get("radio_station", 1)), 0, 3)
	radio_volume = clampf(float(parsed.get("radio_volume", 0.5)), 0.0, 1.0)
	developer_unlocked = bool(parsed.get("developer_unlocked", false))
	debug_info = bool(parsed.get("debug_info", false))

	claimed_codes.clear()
	for value in parsed.get("claimed_codes", []):
		claimed_codes.append(String(value))
