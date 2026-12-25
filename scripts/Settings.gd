extends Node
## Player settings, saved to user://settings.json.
##
## Holds the music options, the graphics preset, the codes already claimed and
## the developer unlock. Game.scene listens to the signals and applies them.

signal music_changed
signal graphics_changed

const SAVE_PATH := "user://settings.json"
const GRAPHICS_NAMES := ["LOW", "MID", "HIGH", "ULTRA", "ULTRA HIGH"]
const MODE_NAMES := ["FREE ROAM", "SPEED RUN", "DRIFT ATTACK", "RACE"]
const MODE_NOTES := [
	"Drive anywhere. Coins, quests, speed traps, drift zone, traffic and garage.",
	"60 seconds. Hit 110 km/h or more in the Speed Trap. Each pass adds 15 seconds.",
	"60 seconds. Slide with GAS or DRIFT to build points. Highest score wins.",
	"3 laps around the city loop. Pass the 4 checkpoints in order. Best lap wins.",
]
# Day-night cycle speed in game hours per real second. 24 h = 240 s at 1x.
const DAY_SPEED_VALUES := [0.0, 0.04, 0.1, 0.25, 0.5]
const DAY_SPEED_NAMES := ["OFF", "0.5x", "1x", "2.5x", "5x"]
# Bumped when the phone auto-tune changes, so older saves pick it up once.
const TUNE_VERSION := 1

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
var dev_unlock_ultra_high := false
var debug_info := false
var tune_version := 0
var game_mode := 0       # 0 = Free Roam, 1 = Speed Run, 2 = Drift Attack, 3 = Race
var rain_enabled := false


func _ready() -> void:
	_load()


# ------------------------------------------------------------ device tune ---

## True on Android and iOS.
static func is_mobile() -> bool:
	return OS.has_feature("mobile")


## Device model text on a phone, or the OS name on a desktop.
static func device_label() -> String:
	var model := ""
	if OS.has_method("get_model_name"):
		model = str(OS.get_model_name())
	if model == "":
		model = OS.get_name()
	return model


## Total physical memory in GB. 0 when the OS does not report it.
static func memory_gb() -> float:
	var info: Dictionary = OS.get_memory_info()
	return float(info.get("physical", 0)) / 1073741824.0


## True for older or low-memory phones such as an iPhone 7 (2 GB RAM,
## PowerVR GPU) or a 2-3 GB Android phone. These start on LOW.
static func is_low_power_phone() -> bool:
	if not is_mobile():
		return false
	var ram := memory_gb()
	if ram > 0.0 and ram <= 3.0:
		return true
	var model := device_label().to_lower()
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	for key in ["iphone9", "iphone 7", "powervr"]:
		if model.contains(key) or gpu.contains(key):
			return true
	return false


## Safe starting preset: LOW on weak phones, MID on stronger phones and on
## desktop. Used only on first run and once for old phone saves.
static func recommended_graphics() -> int:
	if not is_mobile():
		return 1
	return 0 if is_low_power_phone() else 1


func set_music_enabled(on: bool) -> void:
	music_enabled = on
	save()
	music_changed.emit()


func set_music_volume(value: float) -> void:
	music_volume = clampf(value, 0.0, 1.0)
	save()
	music_changed.emit()


func set_graphics(preset: int) -> void:
	graphics = clampi(preset, 0, 4)
	save()
	graphics_changed.emit()


func set_dev_unlock_ultra_high(on: bool) -> void:
	dev_unlock_ultra_high = on
	save()


func set_day_speed_index(index: int) -> void:
	day_speed_index = posmod(index, DAY_SPEED_VALUES.size())
	save()


## Lobby mode: 0 = Free Roam, 1 = Speed Run, 2 = Drift Attack.
func set_game_mode(index: int) -> void:
	game_mode = clampi(index, 0, MODE_NAMES.size() - 1)
	save()


func set_rain(on: bool) -> void:
	rain_enabled = on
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
		"dev_unlock_ultra_high": dev_unlock_ultra_high,
		"debug_info": debug_info,
		"tune_version": tune_version,
		"game_mode": game_mode,
		"rain_enabled": rain_enabled,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write settings file.")
		return
	file.store_string(JSON.stringify(data))
	file.close()


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		graphics = recommended_graphics()
		tune_version = TUNE_VERSION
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
	graphics = clampi(int(parsed.get("graphics", 1)), 0, 4)
	day_speed_index = posmod(int(parsed.get("day_speed_index", 2)), DAY_SPEED_VALUES.size())
	camera_mode = clampi(int(parsed.get("camera_mode", 0)), 0, 3)
	radio_enabled = bool(parsed.get("radio_enabled", true))
	radio_station = clampi(int(parsed.get("radio_station", 1)), 0, 3)
	radio_volume = clampf(float(parsed.get("radio_volume", 0.5)), 0.0, 1.0)
	developer_unlocked = bool(parsed.get("developer_unlocked", false))
	dev_unlock_ultra_high = bool(parsed.get("dev_unlock_ultra_high", false))
	debug_info = bool(parsed.get("debug_info", false))
	tune_version = int(parsed.get("tune_version", 0))
	game_mode = clampi(int(parsed.get("game_mode", 0)), 0, MODE_NAMES.size() - 1)
	rain_enabled = bool(parsed.get("rain_enabled", false))
	# Old phone saves were tuned before the phone changes. Pick the safe preset
	# once; after that the player's own choice is kept.
	if tune_version < TUNE_VERSION:
		if is_mobile():
			graphics = recommended_graphics()
		tune_version = TUNE_VERSION
		save()

	claimed_codes.clear()
	for value in parsed.get("claimed_codes", []):
		claimed_codes.append(String(value))
