extends RefCounted
## Spline road network for the 6 km map.
##
## Every route is sampled into a centreline with smoothed, deterministic
## heights from the terrain function. Water crossings become bridge spans with
## raised decks. Routes are split into per-chunk runs for the streamer.

const C = preload("res://scripts/world/MapConfig.gd")
const RoadMesh = preload("res://scripts/world/RoadMesh.gd")

var terrain = null
var routes: Array = []
var by_id: Dictionary = {}
var chunk_runs: Dictionary = {}


func setup(tb) -> void:
	terrain = tb
	_build_routes()
	_bucket_chunks()
	terrain.stamp_corridor(routes)


func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _sample_curve(ctrl: PackedVector2Array, closed: bool, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	if n < 2:
		return out
	var segs := n if closed else n - 1
	for s in segs:
		var p0: Vector2 = ctrl[(s - 1 + n) % n] if closed else ctrl[maxi(s - 1, 0)]
		var p1: Vector2 = ctrl[s]
		var p2: Vector2 = ctrl[(s + 1) % n]
		var p3: Vector2 = ctrl[(s + 2) % n] if closed else ctrl[mini(s + 2, n - 1)]
		var dist := p1.distance_to(p2)
		var steps := maxi(1, int(ceil(dist / step)))
		for k in steps:
			out.append(_catmull(p0, p1, p2, p3, float(k) / float(steps)))
	if not closed:
		out.append(ctrl[n - 1])
	return out


func _smooth(ys: PackedFloat32Array, radius: int, closed: bool, passes: int) -> PackedFloat32Array:
	var n := ys.size()
	var cur := ys
	for p in passes:
		var out := PackedFloat32Array()
		out.resize(n)
		for i in n:
			var acc := 0.0
			var cnt := 0
			for d in range(-radius, radius + 1):
				var j := i + d
				if closed:
					j = ((j % n) + n) % n
				elif j < 0 or j >= n:
					continue
				acc += cur[j]
				cnt += 1
			out[i] = acc / float(maxi(cnt, 1))
		cur = out
	return cur


func _add(id: String, cls: String, points: Array, closed: bool = false) -> void:
	var ctrl := PackedVector2Array(points)
	var step := 8.0
	match cls:
		"runway":
			step = 30.0
		"taxiway":
			step = 15.0
		"avenue":
			step = 14.0
		"highway":
			step = 9.0
	var inner := _sample_curve(ctrl, closed, step)
	var n := inner.size()
	if n < 2:
		return
	var prof: Dictionary = RoadMesh.PROFILES.get(cls, RoadMesh.PROFILES["rural"])
	var ys := PackedFloat32Array()
	ys.resize(n)
	for i in n:
		ys[i] = terrain.raw_height(inner[i].x, inner[i].y)
	ys = _smooth(ys, 4, closed, 3 if cls != "highway" else 4)
	# Bridge spans: samples over water are raised to a clear deck.
	var bridge := PackedByteArray()
	bridge.resize(n)
	var no_bridge: bool = cls == "runway" or cls == "taxiway"
	if not no_bridge:
		for i in n:
			if terrain.water_weight(inner[i].x, inner[i].y) > 0.42:
				bridge[i] = 1
		_raise_bridges(ys, bridge, closed)
	# Closed routes repeat the first sample at the end for run building.
	var pts := inner
	var y2 := ys
	var br2 := bridge
	if closed:
		pts = inner.duplicate()
		pts.append(inner[0])
		y2 = ys.duplicate()
		y2.append(ys[0])
		br2 = bridge.duplicate()
		br2.append(bridge[0])
	var dist := PackedFloat32Array()
	dist.resize(pts.size())
	for i in range(1, pts.size()):
		dist[i] = dist[i - 1] + pts[i].distance_to(pts[i - 1])
	var seg_count: int = n if closed else n - 1
	var half: float = float(prof.width) * 0.5
	var sw: float = float(prof.sw)
	var r := {
		"id": id, "cls": cls, "pts": pts, "y": y2, "bridge": br2, "dist": dist,
		"closed": closed, "count": seg_count, "half": half, "sw": sw,
		"corridor_r": half + sw + 10.0,
	}
	routes.append(r)
	by_id[id] = r


func _raise_bridges(ys: PackedFloat32Array, bridge: PackedByteArray, closed: bool) -> void:
	var n := ys.size()
	if not closed:
		var i := 0
		while i < n:
			if bridge[i] == 1:
				var s0 := i
				while i < n and bridge[i] == 1:
					i += 1
				var ya: float = ys[maxi(s0 - 1, 0)]
				var yb: float = ys[mini(i, n - 1)]
				var span := i - s0
				for k in span:
					var t := float(k + 1) / float(span + 1)
					ys[s0 + k] = maxf(lerpf(ya, yb, t), C.WATER_Y + 5.2)
			else:
				i += 1
		return
	# Closed loop: start at a non-bridge sample to avoid splitting a wrap span.
	var start := 0
	while start < n and bridge[start] == 1:
		start += 1
	if start >= n:
		return
	var k2 := start
	var steps := 0
	while steps < n:
		if bridge[k2 % n] == 1:
			var s0 := k2
			while steps < n and bridge[k2 % n] == 1:
				k2 += 1
				steps += 1
			var ya: float = ys[(s0 - 1 + n) % n]
			var yb: float = ys[k2 % n]
			var span := k2 - s0
			for q in span:
				var t := float(q + 1) / float(span + 1)
				ys[(s0 + q) % n] = maxf(lerpf(ya, yb, t), C.WATER_Y + 5.2)
		else:
			k2 += 1
			steps += 1


func _bucket_chunks() -> void:
	chunk_runs.clear()
	for ri in routes.size():
		var r: Dictionary = routes[ri]
		var pts: PackedVector2Array = r.pts
		for i in int(r.count):
			var mid: Vector2 = (pts[i] + pts[i + 1]) * 0.5
			var c := C.chunk_of_pos(mid)
			if not chunk_runs.has(c):
				chunk_runs[c] = []
			var list: Array = chunk_runs[c]
			if not list.is_empty():
				var last: Dictionary = list[list.size() - 1]
				if int(last.route) == ri and int(last.i1) == i:
					last.i1 = i + 1
					continue
			list.append({"route": ri, "i0": i, "i1": i + 1})


func _build_routes() -> void:
	routes.clear()
	by_id.clear()
	# --- Continuous highway loop connecting Capital, Sector 04, Desert and Airbase.
	_add("highway", "highway", [
		Vector2(2440, 900), Vector2(2400, 250), Vector2(1950, -450), Vector2(1300, -700), Vector2(700, -780),
		Vector2(620, -1420), Vector2(50, -1600), Vector2(-600, -1600), Vector2(-980, -1180), Vector2(-1500, -1120),
		Vector2(-1750, -520), Vector2(-1520, 120), Vector2(-1380, 720), Vector2(-1300, 1150), Vector2(-1800, 1420),
		Vector2(-1150, 1650), Vector2(-750, 2130), Vector2(-100, 2240), Vector2(650, 2220), Vector2(1300, 2280),
		Vector2(1950, 2260), Vector2(2380, 2150), Vector2(2450, 1550),
	], true)

	# --- Nova Capital avenue grid: 9 north-south and 10 east-west avenues.
	for i in C.CITY_LINES_X:
		_add("ave_x%d" % i, "avenue", [Vector2(C.city_x(i), C.CITY_Z0), Vector2(C.city_x(i), C.city_z(C.CITY_LINES_Z - 1))])
	for j in C.CITY_LINES_Z:
		_add("ave_z%d" % j, "avenue", [Vector2(C.CITY_X0, C.city_z(j)), Vector2(C.city_x(C.CITY_LINES_X - 1), C.city_z(j))])
	# City links to the highway and to Valley Farms.
	_add("city_south_link", "avenue", [Vector2(1300, 2140), Vector2(1300, 2280)])
	_add("city_east_link", "rural", [Vector2(2380, 1420), Vector2(2440, 1410)])
	_add("city_valley_link", "rural", [Vector2(640, 1320), Vector2(800, 1400), Vector2(940, 1420)])
	_add("valley_highway_link", "rural", [Vector2(-150, 1760), Vector2(-160, 2000), Vector2(-100, 2240)])

	# --- Sector 04 ring interchange, ramps and internal roads.
	var ring: Array = []
	for k in 24:
		var a := TAU * float(k) / 24.0
		ring.append(C.SECTOR04_CENTER + Vector2(cos(a), sin(a)) * C.SECTOR04_RADIUS)
	_add("ring", "highway", ring, true)
	_add("ramp_n", "ramp", [Vector2(-130, -1430), Vector2(0, -1470), Vector2(60, -1560)])
	_add("ramp_w", "ramp", [Vector2(-560, -1000), Vector2(-700, -1040), Vector2(-840, -1100), Vector2(-980, -1180)])
	_add("ramp_e", "ramp", [Vector2(300, -1000), Vector2(470, -980), Vector2(630, -880), Vector2(700, -780)])
	_add("ind_ns_w", "industrial", [Vector2(-270, -1405), Vector2(-270, -595)])
	_add("ind_ns_e", "industrial", [Vector2(140, -1330), Vector2(140, -670)])
	_add("ind_ew_n", "industrial", [Vector2(-456, -1280), Vector2(196, -1280)])
	_add("ind_ew_s", "industrial", [Vector2(-456, -720), Vector2(196, -720)])

	# --- Desert tracks: Dustbowl, Mesa Canyon, Quarry, Ancient Ruins.
	_add("dirt_dustbowl", "dirt", [Vector2(-1750, -520), Vector2(-1980, -820), Vector2(-2240, -1120), Vector2(-2385, -1360), Vector2(-2385, -1565)])
	_add("dirt_mesa", "dirt", [Vector2(-1520, 120), Vector2(-1700, -180), Vector2(-1828, -480), Vector2(-1828, -745)])
	_add("dirt_quarry_link", "dirt", [Vector2(-1828, -745), Vector2(-1700, -620), Vector2(-1500, -380), Vector2(-1380, -180), Vector2(-1242, -70)])
	_add("dirt_quarry", "dirt", [Vector2(-1380, 720), Vector2(-1350, 380), Vector2(-1300, 120), Vector2(-1242, -70)])
	_add("dirt_ruins", "dirt", [Vector2(-1300, 1150), Vector2(-1600, 1050), Vector2(-1950, 820), Vector2(-2250, 640), Vector2(-2414, 515)])

	# --- Silo Complex, Verdant Fields and Valley Farms rural loops.
	_add("rural_silo", "rural", [Vector2(50, -1600), Vector2(-150, -1760), Vector2(-480, -1900), Vector2(-720, -2040), Vector2(-890, -2150)])
	_add("verdant_loop", "rural", [Vector2(-1650, 860), Vector2(-1360, 760), Vector2(-950, 800), Vector2(-800, 1080), Vector2(-930, 1420), Vector2(-1280, 1500), Vector2(-1620, 1320)], true)
	_add("valley_loop", "rural", [Vector2(60, 1120), Vector2(420, 1140), Vector2(640, 1320), Vector2(620, 1620), Vector2(360, 1800), Vector2(0, 1760), Vector2(-220, 1480), Vector2(-160, 1240)], true)

	# --- Gorgona Ridges and Northern Peaks switchbacks.
	_add("switch_gorgona", "switchback", [Vector2(1300, -700), Vector2(1120, -980), Vector2(900, -1220), Vector2(1150, -1480), Vector2(920, -1720), Vector2(1180, -1950), Vector2(880, -2140), Vector2(660, -2355)])
	_add("switch_peaks", "switchback", [Vector2(1950, -450), Vector2(1900, -760), Vector2(1834, -1050), Vector2(1834, -1300), Vector2(1950, -1520), Vector2(1750, -1760), Vector2(1980, -1990), Vector2(2037, -2010)])

	# --- Military Airbase: runway, parallel taxiway, three links and access road.
	var ad: Vector2 = C.AIRBASE_DIR
	var an := Vector2(ad.y, -ad.x)
	var ac: Vector2 = C.AIRBASE_CENTER
	_add("runway", "runway", [ac - ad * C.AIRBASE_HALF_LEN, ac + ad * C.AIRBASE_HALF_LEN])
	_add("taxiway", "taxiway", [ac + an * 120.0 - ad * 380.0, ac + an * 120.0 + ad * 380.0])
	for t in [-380.0, 0.0, 380.0]:
		_add("taxi_link_%d" % int(t), "taxiway", [ac + ad * t, ac + ad * t + an * 120.0])
	_add("airbase_access", "rural", [Vector2(-1150, 1650), Vector2(-1450, 1700), Vector2(-1650, 1760), Vector2(-1835, 1905)])

	# --- Harbor and Coastal Port service roads.
	_add("harbor_road", "industrial", [Vector2(2380, 1420), Vector2(2470, 1420), Vector2(2600, 1380)])
	_add("port_road", "industrial", [Vector2(650, 2220), Vector2(560, 2270), Vector2(455, 2310)])


func route(id: String) -> Dictionary:
	return by_id.get(id, {})


## Point (x, z) and heading at fraction t (0..1) of a route's centreline.
func point_on(id: String, t: float) -> Dictionary:
	var r: Dictionary = by_id.get(id, {})
	if r.is_empty():
		return {"pos": Vector2.ZERO, "dir": Vector2.RIGHT, "y": 0.0}
	var i := clampi(int(float(r.count) * clampf(t, 0.0, 0.9999)), 0, int(r.count) - 1)
	var pts: PackedVector2Array = r.pts
	var a := pts[i]
	var b := pts[i + 1]
	var ys: PackedFloat32Array = r.y
	var dir := (b - a).normalized()
	return {"pos": (a + b) * 0.5, "dir": dir, "y": (ys[i] + ys[i + 1]) * 0.5}


func _offset_loop(pts: PackedVector2Array, count: int, lateral: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in count:
		var p := pts[i]
		var prev := pts[(i - 1 + count) % count]
		var next := pts[(i + 1) % count]
		var dir := (next - prev).normalized()
		var right := Vector2(-dir.y, dir.x)
		out.append(p + right * lateral)
	return out


func _rev_offset_loop(pts: PackedVector2Array, count: int, lateral: float) -> PackedVector2Array:
	var f := _offset_loop(pts, count, lateral)
	f.reverse()
	return f


func _rect_loop(x0: float, x1: float, z0: float, z1: float, lateral: float, clockwise: bool) -> PackedVector2Array:
	var r := 22.0
	var ctrl := PackedVector2Array([
		Vector2(x0 + r, z0), Vector2(x1 - r, z0), Vector2(x1, z0 + r), Vector2(x1, z1 - r),
		Vector2(x1 - r, z1), Vector2(x0 + r, z1), Vector2(x0, z1 - r), Vector2(x0, z0 + r),
	])
	var loop := _sample_curve(ctrl, true, 18.0)
	var n := loop.size()
	if not clockwise:
		loop.reverse()
	var off := _offset_loop(loop, n, lateral if clockwise else -lateral)
	return off


## Lane loops for NPC traffic (points are X/Z; y comes from the terrain).
func traffic_lanes() -> Array:
	var lanes: Array = []
	var hw: Dictionary = by_id.get("highway", {})
	if not hw.is_empty():
		var pts: PackedVector2Array = hw.pts
		var n: int = int(hw.count)
		lanes.append({"points": _offset_loop(pts, n, 4.0), "speed": 20.0, "kind": "highway"})
		lanes.append({"points": _rev_offset_loop(pts, n, 4.0), "speed": 20.0, "kind": "highway"})
		lanes.append({"points": _offset_loop(pts, n, -4.0), "speed": 19.0, "kind": "highway"})
	var ring: Dictionary = by_id.get("ring", {})
	if not ring.is_empty():
		lanes.append({"points": _offset_loop(ring.pts, int(ring.count), 3.5), "speed": 14.0, "kind": "city"})
	for id in ["verdant_loop", "valley_loop"]:
		var r: Dictionary = by_id.get(id, {})
		if not r.is_empty():
			lanes.append({"points": _offset_loop(r.pts, int(r.count), 1.6), "speed": 11.5, "kind": "rural"})
	lanes.append({"points": _rect_loop(1300.0, 2200.0, 700.0, 1600.0, 3.6, true), "speed": 12.5, "kind": "city"})
	lanes.append({"points": _rect_loop(1300.0, 2200.0, 700.0, 1600.0, 3.6, false), "speed": 12.5, "kind": "city"})
	return lanes
