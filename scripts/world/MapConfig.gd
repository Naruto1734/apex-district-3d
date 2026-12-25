extends RefCounted
## World constants, chunk math and zone weights for the 6 km x 6 km map.
##
## X runs east, Z runs south. The 36 chunks are 1000 m squares. Columns match
## map columns 1..6 and rows match map rows A..F.

const WORLD_HALF := 3000.0
const CHUNK_SIZE := 1000.0
const GRID := 6
const SEED := 20261225
const WATER_Y := 0.0
const DETAIL_RADIUS := 1500.0

# --- Nova Capital -----------------------------------------------------------
const CITY_X0 := 940.0
const CITY_Z0 := 520.0
const CITY_STEP := 180.0
const CITY_LINES_X := 9      # 940 .. 2380
const CITY_LINES_Z := 10     # 520 .. 2140
const CITY_CENTER := Vector2(1660.0, 1330.0)
const CITY_FLAT_Y := 6.0
const PLAZA_BLOCK := Vector2i(4, 4)
const STADIUM_BLOCK := Vector2i(1, 7)
const STADIUM_CENTER := Vector2(1210.0, 1870.0)
const GARAGE_POS := Vector2(1750.0, 1330.0)
const SPAWN_POS := Vector3(2020.0, 6.35, 1400.0)
const SPAWN_HEADING := PI
const SPEED_TRAP_AVE_X := 2200.0
const SPEED_TRAP_Z := 1240.0
const DRIFT_YARD := Vector2(220.0, -840.0)

# --- Landmarks --------------------------------------------------------------
const SECTOR04_CENTER := Vector2(-130.0, -1000.0)
const SECTOR04_RADIUS := 430.0
const SECTOR04_Y := 10.0
const RESERVOIR_CENTER := Vector2(100.0, 470.0)
const AIRBASE_CENTER := Vector2(-1900.0, 2040.0)
const AIRBASE_DIR := Vector2(0.9063, 0.4226)
const AIRBASE_Y := 6.0
const AIRBASE_HALF_LEN := 520.0
const RUNWAY_WIDTH := 45.0
const PORT_CENTER := Vector2(450.0, 2330.0)
const HARBOR_CENTER := Vector2(2620.0, 1330.0)
const DUSTBOWL_CENTER := Vector2(-2385.0, -1565.0)
const MESA_CENTER := Vector2(-1828.0, -745.0)
const QUARRY_CENTER := Vector2(-1242.0, -70.0)
const RUINS_CENTER := Vector2(-2414.0, 515.0)
const SILO_CENTER := Vector2(-890.0, -2150.0)
const VERDANT_CENTER := Vector2(-1242.0, 984.0)
const VALLEY_CENTER := Vector2(105.0, 1511.0)
const RESEARCH_CENTER := Vector2(1834.0, -1300.0)
const GORGONA_CENTER := Vector2(660.0, -2355.0)
const PEAKS_CENTER := Vector2(2037.0, -2010.0)

# Flat pads: [centre, radius, target height]. Height includes the pad blend.
const PADS: Array = [
	[SECTOR04_CENTER, 330.0, 10.0],
	[RESEARCH_CENTER, 150.0, 34.0],
	[GORGONA_CENTER, 80.0, 95.0],
	[PEAKS_CENTER, 90.0, 110.0],
	[SILO_CENTER, 170.0, 14.0],
	[DUSTBOWL_CENTER, 140.0, 14.0],
	[MESA_CENTER, 120.0, 22.0],
	[QUARRY_CENTER, 220.0, 8.0],
	[RUINS_CENTER, 150.0, 26.0],
	[VERDANT_CENTER, 150.0, 5.2],
	[VALLEY_CENTER, 170.0, 5.2],
	[AIRBASE_CENTER, 560.0, 6.0],
	[PORT_CENTER, 170.0, 3.6],
	[HARBOR_CENTER, 220.0, 4.0],
]


static func in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < GRID and c.y < GRID


static func chunk_of_pos(p: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor((p.x + WORLD_HALF) / CHUNK_SIZE)), 0, GRID - 1),
		clampi(int(floor((p.y + WORLD_HALF) / CHUNK_SIZE)), 0, GRID - 1)
	)


static func chunk_of_xz(x: float, z: float) -> Vector2i:
	return chunk_of_pos(Vector2(x, z))


static func chunk_min(c: Vector2i) -> Vector2:
	return Vector2(-WORLD_HALF + float(c.x) * CHUNK_SIZE, -WORLD_HALF + float(c.y) * CHUNK_SIZE)


static func chunk_center(c: Vector2i) -> Vector2:
	var m := chunk_min(c)
	return Vector2(m.x + CHUNK_SIZE * 0.5, m.y + CHUNK_SIZE * 0.5)


static func make_rng(a: int, b: int, salt: int = 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([a, b, salt, SEED])
	return r


static func city_x(i: int) -> float:
	return CITY_X0 + float(i) * CITY_STEP


static func city_z(j: int) -> float:
	return CITY_Z0 + float(j) * CITY_STEP


static func smooth_box(x: float, z: float, x0: float, x1: float, z0: float, z1: float, feather: float) -> float:
	var wx := smoothstep(x0 - feather, x0, x) * (1.0 - smoothstep(x1, x1 + feather, x))
	var wz := smoothstep(z0 - feather, z0, z) * (1.0 - smoothstep(z1, z1 + feather, z))
	return wx * wz


static func city_weight(x: float, z: float) -> float:
	return smooth_box(x, z, 900.0, 2420.0, 480.0, 2180.0, 90.0)


static func industrial_weight(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(SECTOR04_CENTER)
	return 1.0 - smoothstep(SECTOR04_RADIUS + 20.0, SECTOR04_RADIUS + 170.0, d)


static func desert_weight(x: float, z: float) -> float:
	var wx := 1.0 - smoothstep(-1200.0, -650.0, x)
	var wz := 1.0 - smoothstep(120.0, 650.0, z)
	return wx * wz * (1.0 - city_weight(x, z))


static func mountain_weight(x: float, z: float) -> float:
	var g := smoothstep(150.0, 700.0, x) * (1.0 - smoothstep(-1650.0, -1050.0, z))
	var e := smoothstep(1500.0, 2150.0, x) * (1.0 - smoothstep(-700.0, 200.0, z))
	var w := clampf(maxf(g, e), 0.0, 1.0)
	return w * (1.0 - city_weight(x, z)) * (1.0 - industrial_weight(x, z))


static func plains_weight(x: float, z: float) -> float:
	return smooth_box(x, z, -1750.0, 800.0, 720.0, 2050.0, 170.0) * (1.0 - city_weight(x, z))


static func airbase_weight(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(AIRBASE_CENTER)
	return 1.0 - smoothstep(430.0, 640.0, d)


static func farmland_weight(x: float, z: float) -> float:
	var a := smooth_box(x, z, -1660.0, -760.0, 760.0, 1560.0, 120.0)
	var b := smooth_box(x, z, -420.0, 640.0, 1120.0, 1900.0, 120.0)
	return clampf(maxf(a, b), 0.0, 1.0) * (1.0 - city_weight(x, z))


static func harbor_weight(x: float, z: float) -> float:
	return smooth_box(x, z, 2360.0, 2880.0, 860.0, 1920.0, 80.0)


static func port_weight(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(PORT_CENTER)
	return 1.0 - smoothstep(150.0, 280.0, d)


static func urban_weight(x: float, z: float) -> float:
	var w := city_weight(x, z)
	w = maxf(w, industrial_weight(x, z))
	w = maxf(w, airbase_weight(x, z))
	w = maxf(w, harbor_weight(x, z) * 0.9)
	w = maxf(w, port_weight(x, z) * 0.9)
	return clampf(w, 0.0, 1.0)
