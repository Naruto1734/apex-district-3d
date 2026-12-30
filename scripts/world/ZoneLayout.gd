extends RefCounted
## Deterministic placement of buildings, props, containers, ramps and road
## markings for each chunk. Every rule is seeded from the chunk coordinates,
## so a chunk always rebuilds the same way after it is unloaded.

const C = preload("res://scripts/world/MapConfig.gd")
const RoadMesh = preload("res://scripts/world/RoadMesh.gd")

const FARM_SITES: Array = [
	{"p": Vector2(-1500, 980), "r": 0.30}, {"p": Vector2(-1030, 1180), "r": -0.55},
	{"p": Vector2(-860, 1330), "r": 0.15}, {"p": Vector2(-1560, 1410), "r": 0.75},
	{"p": Vector2(-40, 1260), "r": 0.45}, {"p": Vector2(430, 1250), "r": -0.35},
	{"p": Vector2(170, 1650), "r": 0.20}, {"p": Vector2(500, 1720), "r": -0.70},
	{"p": Vector2(-60, 1580), "r": 0.85},
]
const CONTAINER_COLOURS: Array = [
	Color(0.66, 0.22, 0.18), Color(0.18, 0.34, 0.58), Color(0.22, 0.46, 0.30),
	Color(0.74, 0.52, 0.16), Color(0.58, 0.60, 0.62),
]
# [key, variant, x, z, rot, y_override (-9999 = terrain), force (skip road test)]
const FIXED: Array = [
	# Sector 04 Industrial.
	["factory", 0, -390.0, -1000.0, 0.0, -9999.0, false],
	["warehouse", 0, -20.0, -1050.0, 0.0, -9999.0, false],
	["warehouse", 1, -20.0, -860.0, 0.0, -9999.0, false],
	["warehouse", 2, -430.0, -800.0, PI * 0.5, -9999.0, false],
	["warehouse", 3, -430.0, -1160.0, PI * 0.5, -9999.0, false],
	["silo_bank", 0, -100.0, -1350.0, 0.0, -9999.0, false],
	["tank_farm", 0, 235.0, -1080.0, 0.0, -9999.0, false],
	["industrial_office", 0, -340.0, -1190.0, 0.0, -9999.0, false],
	# Silo Complex.
	["silo_bank", 0, -890.0, -2170.0, 0.2, -9999.0, true],
	["warehouse", 0, -1000.0, -2140.0, PI * 0.5, -9999.0, true],
	["silo_small", 0, -760.0, -2060.0, 0.0, -9999.0, true],
	# Dustbowl Outpost.
	["adobe_house", 0, -2440.0, -1615.0, 0.4, -9999.0, true],
	["adobe_house", 1, -2330.0, -1615.0, -0.3, -9999.0, true],
	["adobe_house", 2, -2445.0, -1510.0, 1.2, -9999.0, true],
	["adobe_house", 3, -2335.0, -1500.0, 0.1, -9999.0, true],
	["dustbowl_shed", 0, -2385.0, -1568.0, 0.4, -9999.0, true],
	# Mesa Canyon.
	["adobe_house2", 0, -1850.0, -760.0, 0.3, -9999.0, true],
	["adobe_house", 1, -1800.0, -710.0, -0.6, -9999.0, true],
	["ruin", 1, -1880.0, -690.0, 1.1, -9999.0, true],
	# Quarry.
	["quarry_hopper", 0, -1260.0, -40.0, 0.3, -9999.0, true],
	["dustbowl_shed", 0, -1190.0, -100.0, 0.8, -9999.0, true],
	["adobe_house2", 0, -1290.0, -115.0, 1.6, -9999.0, true],
	# Ancient Ruins / Citadel.
	["ruin", 2, -2414.0, 515.0, 0.0, -9999.0, true],
	["ruin", 0, -2450.0, 572.0, 0.5, -9999.0, true],
	["ruin", 1, -2365.0, 548.0, -0.6, -9999.0, true],
	["ruin", 2, -2392.0, 468.0, 0.9, -9999.0, true],
	["ruin", 1, -2452.0, 480.0, 1.7, -9999.0, true],
	# Eastern Harbor.
	["warehouse", 0, 2500.0, 1200.0, PI * 0.5, -9999.0, true],
	["warehouse", 1, 2670.0, 1470.0, PI * 0.5, -9999.0, true],
	["warehouse", 2, 2520.0, 1650.0, 0.0, -9999.0, true],
	["lighthouse", 0, 2800.0, 960.0, 0.0, -9999.0, true],
	["crane", 0, 2650.0, 1240.0, 0.2, -9999.0, true],
	["crane", 0, 2630.0, 1600.0, 2.9, -9999.0, true],
	["pier", 0, 2880.0, 1250.0, PI * 0.5, 1.6, true],
	["pier", 0, 2880.0, 1420.0, PI * 0.5, 1.6, true],
	["pier", 0, 2880.0, 1590.0, PI * 0.5, 1.6, true],
	# Coastal Port.
	["warehouse", 0, 360.0, 2290.0, 0.0, -9999.0, true],
	["warehouse", 1, 560.0, 2340.0, 0.05, -9999.0, true],
	["pier", 0, 450.0, 2610.0, 0.0, 1.6, true],
	["pier", 0, 640.0, 2640.0, 0.0, 1.6, true],
	["crane", 0, 450.0, 2490.0, 0.0, -9999.0, true],
	# Military Airbase (north of the runway).
	["hangar", 0, -1866.0, 1896.0, -0.4366, -9999.0, true],
	["hangar", 1, -1798.0, 1928.0, -0.4366, -9999.0, true],
	["control_tower", 0, -1560.0, 1830.0, -0.4366, -9999.0, true],
	["barracks", 0, -2150.0, 1880.0, -0.4366, -9999.0, true],
	["barracks", 0, -2050.0, 1838.0, -0.4366, -9999.0, true],
	["radar", 0, -2330.0, 1800.0, -0.4366, -9999.0, true],
	# Northern mountains.
	["research_station", 0, 1834.0, -1300.0, 0.15, -9999.0, true],
	["cabin_lodge", 0, 770.0, -1120.0, 0.3, -9999.0, true],
	["cabin_lodge", 0, 1040.0, -2080.0, -0.5, -9999.0, true],
	["lookout_tower", 0, 620.0, -2380.0, 0.0, -9999.0, true],
	["lookout_tower", 0, 2070.0, -1985.0, 0.4, -9999.0, true],
]


func plan(c: Vector2i, terrain, roads, density: float) -> Dictionary:
	var out := {
		"buildings": [], "lights": [], "signals": [], "trees": [], "rocks": [],
		"containers": [], "ramps": [], "markings": {}, "pads": [],
	}
	_plan_city(c, terrain, out, density)
	_plan_city_street(c, terrain, out)
	_plan_fixed(c, terrain, out)
	_plan_farms(c, terrain, out)
	_plan_harbor(c, terrain, out)
	_plan_nature(c, terrain, out, density)
	_plan_ramps(c, terrain, roads, out)
	_plan_markings(c, terrain, roads, out)
	return out


func _add_building(out: Dictionary, key: String, variant: int, x: float, z: float, rot: float,
		terrain, y_override: float = -9999.0, force: bool = false) -> bool:
	if not force and terrain.corridor_weight(x, z) > 0.25:
		return false
	if terrain.water_weight(x, z) > 0.35:
		return false
	var snap: bool = y_override < -9000.0
	var y: float = terrain.height(x, z) if snap else y_override
	out.buildings.append({"key": key, "variant": variant, "x": x, "z": z, "y": y, "rot": rot, "snap": snap})
	return true


func _mark(out: Dictionary, name: String, x: float, z: float, y: float, rot: float, w: float, h: float) -> void:
	if not out.markings.has(name):
		out.markings[name] = []
	out.markings[name].append({"x": x, "z": z, "y": y, "rot": rot, "w": w, "h": h})


func _is_city_chunk(c: Vector2i) -> bool:
	return c.x >= 3 and c.x <= 5 and c.y >= 3 and c.y <= 5


func _plan_city(c: Vector2i, terrain, out: Dictionary, density: float) -> void:
	if not _is_city_chunk(c):
		return
	for i in 8:
		for j in 9:
			var bx: float = C.city_x(i) + C.CITY_STEP * 0.5
			var bz: float = C.city_z(j) + C.CITY_STEP * 0.5
			if C.chunk_of_xz(bx, bz) != c:
				continue
			if Vector2i(i, j) == C.PLAZA_BLOCK or Vector2i(i, j) == C.STADIUM_BLOCK:
				continue
			var rng := C.make_rng(i, j, 17)
			var dist := Vector2(bx, bz).distance_to(C.CITY_CENTER)
			var rot: float = [0.0, PI, PI * 0.5, -PI * 0.5][rng.randi_range(0, 3)]
			if dist < 150.0:
				_add_building(out, "glass_tower", 2, bx, bz, rot, terrain)
			elif dist < 285.0 and rng.randf() < 0.8:
				_add_building(out, "glass_tower", 1 if dist < 220.0 else 0, bx, bz, rot, terrain)
			elif rng.randf() < 0.5:
				_add_building(out, "apartment", rng.randi_range(0, 2), bx, bz, rot, terrain)
			else:
				_add_building(out, "brick_row", rng.randi_range(0, 1), bx, bz, rot, terrain)
			# Infill corner shops: one or two per block on the outer blocks so the
			# grid reads as a dense city, not single towers on empty lots.
			var corners: Array = [Vector2(52.0, 52.0), Vector2(-52.0, 52.0), Vector2(52.0, -52.0), Vector2(-52.0, -52.0)]
			var pick_start := rng.randi_range(0, 3)
			var want := 0
			if dist > 240.0:
				want = 1
				if rng.randf() < 0.75:
					want = 2
				if dist > 380.0 and rng.randf() < 0.55:
					want = 3
			for n in want:
				var off: Vector2 = corners[(pick_start + n) % 4]
				var key2: String = "brick_row" if rng.randf() < 0.55 else "apartment"
				var var2: int = rng.randi_range(0, 1) if key2 == "brick_row" else rng.randi_range(0, 2)
				if key2 == "apartment" and dist < 300.0:
					var2 = rng.randi_range(0, 1)
				_add_building(out, key2, var2, bx + off.x, bz + off.y, [0.0, PI, PI * 0.5, -PI * 0.5][rng.randi_range(0, 3)], terrain)
	# Stadium in its reserved block.
	if C.chunk_of_xz(C.STADIUM_CENTER.x, C.STADIUM_CENTER.y) == c:
		_add_building(out, "stadium", 0, C.STADIUM_CENTER.x, C.STADIUM_CENTER.y, 0.0, terrain, C.CITY_FLAT_Y, true)


func _plan_city_street(c: Vector2i, terrain, out: Dictionary) -> void:
	if not _is_city_chunk(c):
		return
	var last_x: float = C.city_x(C.CITY_LINES_X - 1)
	var last_z: float = C.city_z(C.CITY_LINES_Z - 1)
	# Street lights along every avenue, alternating sides.
	for i in C.CITY_LINES_X:
		var x: float = C.city_x(i)
		var k := 0
		var z: float = C.CITY_Z0 + 24.0
		while z < last_z - 6.0:
			var side: float = 1.0 if (k % 2 == 0) else -1.0
			var lx: float = x + side * 11.4
			if C.chunk_of_xz(lx, z) == c:
				var gy: float = terrain.height(lx, z)
				out.lights.append({"x": lx, "z": z, "y": gy, "rot": 0.0 if side < 0.0 else PI})
			z += 46.0
			k += 1
	for j in C.CITY_LINES_Z:
		var z2: float = C.city_z(j)
		var k2 := 0
		var x2: float = C.CITY_X0 + 20.0
		while x2 < last_x - 6.0:
			var side2: float = 1.0 if (k2 % 2 == 0) else -1.0
			var lz: float = z2 + side2 * 11.4
			if C.chunk_of_xz(x2, lz) == c:
				var gy2: float = terrain.height(x2, lz)
				out.lights.append({"x": x2, "z": lz, "y": gy2, "rot": -PI * 0.5 if side2 < 0.0 else PI * 0.5})
			x2 += 46.0
			k2 += 1
	# Traffic signals at every avenue intersection.
	for i in C.CITY_LINES_X:
		for j in C.CITY_LINES_Z:
			var ix: float = C.city_x(i)
			var iz: float = C.city_z(j)
			if C.chunk_of_xz(ix, iz) != c:
				continue
			out.signals.append({"x": ix - 10.4, "z": iz - 10.4, "y": C.CITY_FLAT_Y, "rot": 0.0})
			out.signals.append({"x": ix + 10.4, "z": iz + 10.4, "y": C.CITY_FLAT_Y, "rot": PI})
	# Street trees near the avenues.
	var rng := C.make_rng(c.x, c.y, 61)
	for k in int(16.0 * 0.8):
		var along_x: bool = rng.randf() < 0.5
		var mx: float
		var mz: float
		if along_x:
			mx = C.city_x(rng.randi_range(0, C.CITY_LINES_X - 1)) + (12.8 if rng.randf() < 0.5 else -12.8)
			mz = C.CITY_Z0 + rng.randf() * (last_z - C.CITY_Z0)
		else:
			mz = C.city_z(rng.randi_range(0, C.CITY_LINES_Z - 1)) + (12.8 if rng.randf() < 0.5 else -12.8)
			mx = C.CITY_X0 + rng.randf() * (last_x - C.CITY_X0)
		if C.chunk_of_xz(mx, mz) != c:
			continue
		out.trees.append({"mesh": "tree_round", "x": mx, "z": mz, "rot": rng.randf() * TAU, "s": rng.randf_range(0.7, 0.95)})
	# Plaza trees around the garage pad.
	for k in 8:
		if C.chunk_of_xz(C.GARAGE_POS.x, C.GARAGE_POS.y) != c:
			continue
		var ang := TAU * float(k) / 8.0
		var tx: float = C.GARAGE_POS.x + cos(ang) * 34.0
		var tz: float = C.GARAGE_POS.y + sin(ang) * 34.0
		out.trees.append({"mesh": "tree_round", "x": tx, "z": tz, "rot": rng.randf() * TAU, "s": 0.9})


func _plan_fixed(c: Vector2i, terrain, out: Dictionary) -> void:
	for e in FIXED:
		if C.chunk_of_xz(float(e[2]), float(e[3])) != c:
			continue
		_add_building(out, String(e[0]), int(e[1]), float(e[2]), float(e[3]), float(e[4]), terrain, float(e[5]), bool(e[6]))


func _plan_farms(c: Vector2i, terrain, out: Dictionary) -> void:
	for site in FARM_SITES:
		var p: Vector2 = site.p
		if C.chunk_of_xz(p.x, p.y) != c:
			continue
		if terrain.corridor_weight(p.x, p.y) > 0.05 or terrain.water_weight(p.x, p.y) > 0.1:
			continue
		var rot: float = float(site.r)
		var co := cos(rot)
		var si := sin(rot)
		_add_building(out, "farmhouse", 0, p.x, p.y, rot, terrain, -9999.0, true)
		var bp := p + Vector2(21.0 * co - 4.0 * si, 21.0 * si + 4.0 * co)
		if terrain.corridor_weight(bp.x, bp.y) < 0.05:
			_add_building(out, "barn", 0, bp.x, bp.y, rot + 0.1, terrain, -9999.0, true)
		var sp := p + Vector2(14.0 * co + 9.0 * si, 14.0 * si - 9.0 * co)
		if terrain.corridor_weight(sp.x, sp.y) < 0.05:
			_add_building(out, "silo_small", 0, sp.x, sp.y, 0.0, terrain, -9999.0, true)
		var wp := p + Vector2(-13.0 * co + 7.0 * si, -13.0 * si - 7.0 * co)
		if terrain.corridor_weight(wp.x, wp.y) < 0.05:
			_add_building(out, "water_tower", 0, wp.x, wp.y, 0.0, terrain, -9999.0, true)


func _plan_harbor(c: Vector2i, terrain, out: Dictionary) -> void:
	var harbor_row := c.x == 5 and (c.y == 3 or c.y == 4)
	var port_row := c.x == 3 and c.y == 5
	if not harbor_row and not port_row:
		return
	var rng := C.make_rng(c.x, c.y, 44)
	var region_center := C.HARBOR_CENTER if harbor_row else C.PORT_CENTER
	var x0: float = 2460.0 if harbor_row else 300.0
	var x1: float = 2620.0 if harbor_row else 600.0
	var z0: float = 1090.0 if harbor_row else 2330.0
	var z1: float = 1300.0 if harbor_row else 2440.0
	var cols := int((x1 - x0) / 7.0)
	var rows := int((z1 - z0) / 3.4)
	for row in rows:
		for col in cols:
			if rng.randf() > 0.16:
				continue
			var x: float = x0 + float(col) * 7.0
			var z: float = z0 + float(row) * 3.4
			if Vector2(x, z).distance_to(region_center) > 205.0:
				continue
			if terrain.corridor_weight(x, z) > 0.05 or terrain.water_weight(x, z) > 0.1:
				continue
			var gy: float = terrain.height(x, z)
			# Snap the stack to the lowest footprint corner so boxes never float.
			for corner in [Vector2(-3.2, -1.4), Vector2(3.2, -1.4), Vector2(3.2, 1.4), Vector2(-3.2, 1.4)]:
				gy = minf(gy, terrain.height(x + float(corner.x), z + float(corner.y)))
			gy -= 0.04
			var stack := rng.randi_range(1, 3)
			for h in stack:
				out.containers.append({
					"x": x, "z": z, "y": gy + float(h) * 2.64, "h": h,
					"rot": rng.randf_range(-0.03, 0.03),
					"color": CONTAINER_COLOURS[rng.randi_range(0, CONTAINER_COLOURS.size() - 1)],
				})


func _free_ground(terrain, x: float, z: float) -> bool:
	if terrain.water_weight(x, z) > 0.05:
		return false
	if terrain.corridor_weight(x, z) > 0.06:
		return false
	if C.urban_weight(x, z) > 0.32:
		return false
	if terrain.height(x, z) < 1.6:
		return false
	for pad in C.PADS:
		if Vector2(x, z).distance_to(pad[0]) < float(pad[1]) + 6.0:
			return false
	return true


func _plan_nature(c: Vector2i, terrain, out: Dictionary, density: float) -> void:
	var rng := C.make_rng(c.x, c.y, 73)
	var x0 := C.chunk_min(c).x
	var z0 := C.chunk_min(c).y
	var tree_target := int(34.0 * density)
	for k in tree_target:
		for attempt in 3:
			var x := x0 + rng.randf() * 1000.0
			var z := z0 + rng.randf() * 1000.0
			if not _free_ground(terrain, x, z):
				continue
			var h: float = terrain.height(x, z)
			var mw := C.mountain_weight(x, z)
			var dw := C.desert_weight(x, z)
			var scale := rng.randf_range(0.75, 1.3)
			if dw > 0.45:
				var kind := "cactus" if rng.randf() < 0.55 else "bush"
				out.trees.append({"mesh": kind, "x": x, "z": z, "rot": rng.randf() * TAU, "s": scale})
			elif mw > 0.32 or h > 60.0:
				out.trees.append({"mesh": "tree_pine", "x": x, "z": z, "rot": rng.randf() * TAU, "s": scale})
			else:
				var kind2 := "tree_pine" if (z < -1400.0 or rng.randf() < 0.25) else "tree_round"
				out.trees.append({"mesh": kind2, "x": x, "z": z, "rot": rng.randf() * TAU, "s": scale})
			break
	var rock_target := int(12.0 * density)
	for k in rock_target:
		for attempt in 2:
			var x2 := x0 + rng.randf() * 1000.0
			var z2 := z0 + rng.randf() * 1000.0
			if not _free_ground(terrain, x2, z2):
				continue
			out.rocks.append({"x": x2, "z": z2, "rot": rng.randf() * TAU, "s": rng.randf_range(0.6, 2.2)})
			break


func _plan_ramps(c: Vector2i, terrain, roads, out: Dictionary) -> void:
	var jobs := [["valley_loop", [0.10, 0.40, 0.70]], ["verdant_loop", [0.20, 0.55, 0.85]]]
	for job in jobs:
		var id: String = job[0]
		var r: Dictionary = roads.route(id)
		if r.is_empty():
			continue
		for t in job[1]:
			var s: Dictionary = roads.point_on(id, float(t))
			var dir: Vector2 = s.dir
			var right := Vector2(-dir.y, dir.x)
			var pos: Vector2 = (s.pos as Vector2) + right * 5.9
			if C.chunk_of_xz(pos.x, pos.y) != c:
				continue
			out.ramps.append({"x": pos.x, "z": pos.y, "y": terrain.height(pos.x, pos.y), "rot": atan2(dir.x, dir.y)})


func _near_city_cross(x: float, z: float, margin: float) -> bool:
	if C.city_weight(x, z) < 0.05:
		return false
	var ix: int = clampi(int(round((x - C.CITY_X0) / C.CITY_STEP)), 0, C.CITY_LINES_X - 1)
	var iz: int = clampi(int(round((z - C.CITY_Z0) / C.CITY_STEP)), 0, C.CITY_LINES_Z - 1)
	return absf(x - C.city_x(ix)) < margin and absf(z - C.city_z(iz)) < margin


func _plan_markings(c: Vector2i, terrain, roads, out: Dictionary) -> void:
	if _is_city_chunk(c):
		for i in C.CITY_LINES_X:
			for j in C.CITY_LINES_Z:
				var x: float = C.city_x(i)
				var z: float = C.city_z(j)
				if C.chunk_of_xz(x, z) != c:
					continue
				out.pads.append({"x": x, "z": z, "y": C.CITY_FLAT_Y + 0.085, "size": 16.5})
				# Decals sit above the road crown (0.07 m) with a 3.5 cm gap.
				var y: float = C.CITY_FLAT_Y + 0.105
				_mark(out, "crosswalk", x, z + 11.4, y, 0.0, 12.0, 4.0)
				_mark(out, "crosswalk", x, z - 11.4, y, PI, 12.0, 4.0)
				_mark(out, "crosswalk", x + 11.4, z, y, PI * 0.5, 12.0, 4.0)
				_mark(out, "crosswalk", x - 11.4, z, y, -PI * 0.5, 12.0, 4.0)
				# Stop bars ahead of each crosswalk on the approaching lanes.
				_mark(out, "stop_line", x + 3.6, z + 14.7, y, 0.0, 6.8, 0.60)
				_mark(out, "stop_line", x - 3.6, z - 14.7, y, 0.0, 6.8, 0.60)
				_mark(out, "stop_line", x + 14.7, z - 3.6, y, PI * 0.5, 6.8, 0.60)
				_mark(out, "stop_line", x - 14.7, z + 3.6, y, PI * 0.5, 6.8, 0.60)
				_mark(out, "arrow_straight_right", x + 3.6, z + 20.0, y, 0.0, 2.6, 6.4)
				_mark(out, "arrow_straight_right", x - 3.6, z - 20.0, y, PI, 2.6, 6.4)
				_mark(out, "arrow_straight_right", x - 20.0, z + 3.6, y, -PI * 0.5, 2.6, 6.4)
				_mark(out, "arrow_straight_right", x + 20.0, z - 3.6, y, PI * 0.5, 2.6, 6.4)
	# Runway centreline dashes.
	var ac: Vector2 = C.AIRBASE_CENTER
	var ad: Vector2 = C.AIRBASE_DIR
	var yaw := atan2(-ad.x, -ad.y)
	for k in range(-17, 18):
		var p: Vector2 = ac + ad * (float(k) * 30.0)
		if C.chunk_of_xz(p.x, p.y) != c:
			continue
		_mark(out, "stop_line", p.x, p.y, C.AIRBASE_Y + 0.085, yaw, 5.2, 1.25)
	# Lane lines (dashes, edge lines, double yellow centres) in the same decal pass.
	if roads != null:
		_plan_lane_lines(c, roads, out)


## Lane lines for avenues and the highway, emitted as decal quads only (never
## baked into the base road mesh).
func _plan_lane_lines(c: Vector2i, roads, out: Dictionary) -> void:
	for r in roads.routes:
		var cls: String = String(r.get("cls", ""))
		if cls != "avenue" and cls != "highway":
			continue
		var prof: Dictionary = RoadMesh.PROFILES.get(cls, RoadMesh.PROFILES["avenue"])
		var hw: float = float(prof.width) * 0.5
		var crown: float = float(prof.crown)
		var pts: PackedVector2Array = r.pts
		var ys: PackedFloat32Array = r.y
		var ds: PackedFloat32Array = r.dist
		var count: int = int(r.count)
		if count < 2:
			continue
		var lines: Array = []
		if cls == "avenue":
			lines = [
				{"name": "yellow_double_line", "lat": 0.0, "w": 0.34, "dash": 0.0},
				{"name": "lane_dash", "lat": 3.7, "w": 0.16, "dash": 9.0},
				{"name": "lane_dash", "lat": -3.7, "w": 0.16, "dash": 9.0},
			]
		else:
			lines = [
				{"name": "yellow_double_line", "lat": 0.0, "w": 0.34, "dash": 0.0},
				{"name": "lane_dash", "lat": 3.0, "w": 0.16, "dash": 12.0},
				{"name": "lane_dash", "lat": -3.0, "w": 0.16, "dash": 12.0},
				{"name": "lane_dash", "lat": 6.0, "w": 0.16, "dash": 12.0},
				{"name": "lane_dash", "lat": -6.0, "w": 0.16, "dash": 12.0},
				{"name": "lane_solid", "lat": 8.45, "w": 0.14, "dash": 0.0},
				{"name": "lane_solid", "lat": -8.45, "w": 0.14, "dash": 0.0},
			]
		for line in lines:
			var lat: float = float(line.lat)
			var lw: float = float(line.w)
			var dash: float = float(line.dash)
			var lname: String = String(line.name)
			var seg_len: float = dash if dash > 0.0 else 14.0
			var gap: float = dash if dash > 0.0 else 0.0
			var crown_at: float = crown * clampf(1.0 - absf(lat) / hw, 0.30, 1.0)
			var next_start: float = 4.0
			for i in count:
				var da: float = ds[i]
				if da < next_start:
					continue
				var target_d: float = da + seg_len
				var j: int = i
				while j < count and ds[j] < target_d:
					j += 1
				if j <= i:
					j = mini(i + 1, count)
				next_start = ds[j] + gap
				var pa: Vector2 = pts[i]
				var pb: Vector2 = pts[j]
				var seg := pb - pa
				if seg.length() < 0.05:
					continue
				var dir := seg.normalized()
				var right := Vector2(-dir.y, dir.x)
				var mid: Vector2 = (pa + pb) * 0.5
				var pos: Vector2 = mid + right * lat
				if C.chunk_of_xz(pos.x, pos.y) != c:
					continue
				if cls == "avenue" and _near_city_cross(pos.x, pos.y, 24.0):
					continue
				var yy: float = (ys[i] + ys[j]) * 0.5 + crown_at + 0.035
				_mark(out, lname, pos.x, pos.y, yy, atan2(dir.x, dir.y), lw, maxf(seg.length() - 0.25, 0.4))
