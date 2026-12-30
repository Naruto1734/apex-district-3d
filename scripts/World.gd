extends Node3D
## 6 km x 6 km open-world facade for Apex District 3D.
##
## World: 36 seamless 1000 m terrain chunks (6 x 6 grid) with seeded noise,
## streamed at run time: the active chunk plus its 8 neighbours are detailed,
## a 2..3 chunk ring is shown as low-poly imposters, everything else is freed.
## Zones: Nova Capital (SE city grid, harbour, plaza & stadium), Sector 04
## Industrial (centre-north), Desert & Mesa Canyon (west, with Dustbowl Outpost,
## Quarry and Ancient Ruins), Verdant Fields & Valley Farms (south-centre),
## Gorgona Ridges & Northern Peaks (north / north-east), a central reservoir,
## coastal port, looping highway and the Military Airbase runway (south-west).
##
## Game-facing API (kept from the old 2 km world):
##   car_spawn, car_heading, speed_trap, drift_zone, garage_pad,
##   race_checkpoints ([{area, index}]), traffic_lanes(), coin_spots(),
##   set_night(factor), plus height_at(x, z), set_quality(preset, quality),
##   traffic_lanes() and debug helpers.

const C = preload("res://scripts/world/MapConfig.gd")
const TerrainBuilder = preload("res://scripts/world/TerrainBuilder.gd")
const RoadNetwork = preload("res://scripts/world/RoadNetwork.gd")
const WorldStreamer = preload("res://scripts/world/WorldStreamer.gd")
const WaterBuilder = preload("res://scripts/world/WaterBuilder.gd")
const WMat = preload("res://scripts/world/WorldMaterials.gd")

var terrain: TerrainBuilder
var roads: RoadNetwork
var streamer: WorldStreamer
var water: MeshInstance3D

var car = null
var drift_zone: Node3D
var speed_trap: Node3D
var garage_pad: Node3D
var race_checkpoints: Array = []
var car_spawn := C.SPAWN_POS
var car_heading := C.SPAWN_HEADING

var _coins: Array = []
var _ready_ms := 0.0
var _init_ms := 0.0


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	terrain = TerrainBuilder.new()
	terrain.init()
	_init_ms = float(Time.get_ticks_msec() - t0)
	roads = RoadNetwork.new()
	roads.setup(terrain)
	water = WaterBuilder.build()
	add_child(water)
	streamer = WorldStreamer.new()
	streamer.name = "Streamer"
	add_child(streamer)
	streamer.setup(terrain, roads)
	streamer.initial_build(Vector2(car_spawn.x, car_spawn.z))
	_build_speed_trap()
	_build_garage_pad()
	_build_race_checkpoints()
	_coins = _make_coin_spots()
	_ready_ms = float(Time.get_ticks_msec() - t0)
	print("[World] built in %d ms (terrain init %d ms, 3x3 detail %d ms, far %d ms) chunks: %d detail / %d far" % [
		int(_ready_ms), int(_init_ms), int(streamer.debug_detail_ms), int(streamer.debug_far_ms),
		streamer.detail_count(), streamer.far_count()])


func _process(_delta: float) -> void:
	# Follow the player car once Game has spawned it (it is assigned to the
	# challenge nodes first, so fall back to those references).
	if streamer != null and streamer.follow == null:
		if car == null and speed_trap != null:
			car = speed_trap.car
		if car != null and is_instance_valid(car):
			streamer.follow = car


# ------------------------------------------------------------ public API ---

## Terrain surface height at any world (x, z). Used by traffic and callers.
func height_at(x: float, z: float) -> float:
	if terrain == null:
		return 0.0
	return terrain.height(x, z)


## Apply a graphics preset: detail density, prop LOD bias and shadow casting.
func set_quality(preset: int, quality: Dictionary) -> void:
	if streamer != null:
		var cones := bool(quality.get("light_cones", false))
		if Settings.is_mobile() and preset < 2:
			cones = false
		streamer.set_quality(float(quality.get("density", 0.8)), float(quality.get("lod", 1.0)), bool(quality.get("shadows", true)), cones)


## Day-night hook (0 = day, 1 = night): window glow and lamp heads.
func set_night(factor: float) -> void:
	WMat.set_night(factor)


## Lane loops for the NPC traffic (3 highway lanes, city ring, rural loops,
## two city rectangle loops).
func traffic_lanes() -> Array:
	if roads == null:
		return []
	return roads.traffic_lanes()


## Every place a coin can appear, snapped to the terrain along road loops.
func coin_spots() -> Array[Vector3]:
	return _coins as Array[Vector3]


## Debug info line for the HUD (chunk counts, build timings).
func debug_line() -> String:
	if streamer == null:
		return ""
	return "chunk %d,%d  detail %d  far %d  q %d  build %d ms" % [
		streamer.active.x, streamer.active.y, streamer.detail_count(), streamer.far_count(),
		streamer.queue_count(), int(streamer.debug_detail_ms)]


# --------------------------------------------------------------- builders ---

func _build_speed_trap() -> void:
	speed_trap = preload("res://scripts/SpeedTrap.gd").new()
	speed_trap.name = "SpeedTrap"
	speed_trap.position = Vector3(C.SPEED_TRAP_AVE_X, C.CITY_FLAT_Y, C.SPEED_TRAP_Z)
	speed_trap.gate_x = 0.0
	speed_trap.gate_width = 13.0
	speed_trap.entry_z = -16.0
	speed_trap.exit_z = 16.0
	add_child(speed_trap)




func _build_garage_pad() -> void:
	garage_pad = preload("res://scripts/GaragePad.gd").new()
	garage_pad.name = "GaragePad"
	garage_pad.position = Vector3(C.GARAGE_POS.x, C.CITY_FLAT_Y, C.GARAGE_POS.y)
	add_child(garage_pad)


func _build_race_checkpoints() -> void:
	race_checkpoints.clear()
	# [position, detection box, gate panel]. N/S checkpoints run along Z (the
	# box spans X, the panel is thin in Z); E/W checkpoints are the other way.
	var ns_box := Vector3(14.0, 6.0, 6.0)
	var ew_box := Vector3(6.0, 6.0, 14.0)
	var panel_across := Vector3(14.0, 4.0, 0.4)
	var panel_along := Vector3(0.4, 4.0, 14.0)
	var y := C.CITY_FLAT_Y + 1.0
	var spots := [
		[Vector3(C.city_x(3), y, 1150.0), ns_box, panel_across],   # avenue x = 1480
		[Vector3(C.city_x(4) - 90.0, y, C.city_z(1)), ew_box, panel_along],  # avenue z = 700
		[Vector3(C.city_x(7), y, C.city_z(5) - 90.0), ns_box, panel_across], # avenue x = 2200
		[Vector3(C.city_x(5) + 90.0, y, C.city_z(6)), ew_box, panel_along],  # avenue z = 1600
	]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.8, 1.0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in spots.size():
		var spot: Array = spots[i]
		var area := Area3D.new()
		area.name = "RaceCheckpoint%d" % i
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spot[1]
		shape.shape = box
		area.add_child(shape)
		area.position = spot[0]
		var gate := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = spot[2]
		gate.mesh = gm
		gate.material_override = mat
		gate.position = Vector3(0.0, 1.0, 0.0)
		gate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area.add_child(gate)
		add_child(area)
		race_checkpoints.append({"area": area, "index": i})


func _make_coin_spots() -> Array:
	var spots: Array = []
	var jobs := [
		["highway", [0.05, 0.17, 0.29, 0.41, 0.53, 0.65, 0.77, 0.90]],
		["ave_x6", [0.20, 0.50, 0.80]],
		["ave_z3", [0.25, 0.55, 0.85]],
		["verdant_loop", [0.10, 0.45, 0.80]],
		["valley_loop", [0.15, 0.50, 0.85]],
		["dirt_quarry", [0.25, 0.70]],
		["runway", [0.30, 0.65]],
		["ring", [0.12, 0.62]],
		["switch_gorgona", [0.50]],
		["airbase_access", [0.50]],
		["dirt_dustbowl", [0.50]],
	]
	for job in jobs:
		for t in job[1]:
			var s: Dictionary = roads.point_on(String(job[0]), float(t))
			var p: Vector2 = s.pos
			spots.append(Vector3(p.x, terrain.height(p.x, p.y) + 0.5, p.y))
	return spots
