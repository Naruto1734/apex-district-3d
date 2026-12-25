extends RefCounted
## Deterministic terrain for the 6 km x 6 km world.
##
## One world-space height function is used by every chunk, so neighbouring
## chunk edges stitch with zero gaps. A 20 m field grid stores the water mask
## and the road corridor flattening that RoadNetwork stamps in. Chunk meshes
## are split into four triplanar biome surfaces: grass, sand, rock and urban.

const C = preload("res://scripts/world/MapConfig.gd")
const WMat = preload("res://scripts/world/WorldMaterials.gd")

const GRID_N := 301
const GRID_STEP := 20.0
const CELLS := 64
const BIOME_KEYS := ["grassy_plains", "desert_sand", "rocky_cliff", "urban"]
const IMPOSTER_COLOURS := [
	Color(0.30, 0.42, 0.22), Color(0.74, 0.66, 0.50),
	Color(0.44, 0.42, 0.40), Color(0.38, 0.38, 0.40),
]

var _n_roll: FastNoiseLite
var _n_detail: FastNoiseLite
var _n_dunes: FastNoiseLite
var _n_mesa: FastNoiseLite
var _n_ridge: FastNoiseLite
var _n_ridge2: FastNoiseLite
var _n_coast: FastNoiseLite
var _water := PackedFloat32Array()
var _corr_w := PackedFloat32Array()
var _corr_y := PackedFloat32Array()
var _rivers: Array = []
var fields_ready := false
var corridors_ready := false


func _noise(seed_off: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = C.SEED + seed_off
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_NONE
	return n


func init() -> void:
	_n_roll = _noise(11, 0.0009)
	_n_detail = _noise(23, 0.0038)
	_n_dunes = _noise(37, 0.0042)
	_n_mesa = _noise(41, 0.0015)
	_n_ridge = _noise(53, 0.00085)
	_n_ridge2 = _noise(67, 0.0023)
	_n_coast = _noise(71, 0.0011)
	_setup_rivers()
	_water.resize(GRID_N * GRID_N)
	_corr_w.resize(GRID_N * GRID_N)
	_corr_y.resize(GRID_N * GRID_N)
	for j in GRID_N:
		var z := -C.WORLD_HALF + float(j) * GRID_STEP
		for i in GRID_N:
			var x := -C.WORLD_HALF + float(i) * GRID_STEP
			_water[j * GRID_N + i] = _water_at(x, z)
	fields_ready = true


func _setup_rivers() -> void:
	var defs: Array = [
		{"half": 32.0, "pts": [Vector2(-1650, -3060), Vector2(-1600, -2650), Vector2(-1580, -2200), Vector2(-1300, -1750), Vector2(-1100, -1350), Vector2(-900, -1000), Vector2(-680, -560), Vector2(-480, -180), Vector2(-250, 130), Vector2(-40, 380), Vector2(70, 470)]},
		{"half": 30.0, "pts": [Vector2(170, 480), Vector2(450, 560), Vector2(800, 720), Vector2(1150, 800), Vector2(1600, 760), Vector2(2100, 830), Vector2(2450, 900), Vector2(2750, 1000), Vector2(2960, 1080)]},
		{"half": 26.0, "pts": [Vector2(130, 560), Vector2(60, 800), Vector2(110, 1080), Vector2(250, 1350), Vector2(360, 1700), Vector2(420, 2050), Vector2(450, 2350), Vector2(470, 2620)]},
	]
	_rivers.clear()
	for d in defs:
		var pts := PackedVector2Array(d.pts)
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		for p in pts:
			lo.x = minf(lo.x, p.x)
			lo.y = minf(lo.y, p.y)
			hi.x = maxf(hi.x, p.x)
			hi.y = maxf(hi.y, p.y)
		var pad: float = float(d.half) + 30.0
		_rivers.append({"pts": pts, "half": float(d.half), "lo": lo - Vector2(pad, pad), "hi": hi + Vector2(pad, pad)})


func _polyline_dist(pts: PackedVector2Array, x: float, z: float) -> float:
	var best := 1e12
	var p := Vector2(x, z)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var l2 := ab.dot(ab)
		var t := 0.0
		if l2 > 0.0001:
			t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var q := a + ab * t
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
	return sqrt(best)


func _water_at(x: float, z: float) -> float:
	var w := 0.0
	# East sea, south of Nova Capital's northern edge.
	var east_ramp := smoothstep(820.0, 1060.0, z)
	if east_ramp > 0.001:
		var cx := 2860.0 + 55.0 * sin(z * 0.006 + 1.3) + _n_coast.get_noise_2d(z * 0.7, 11.0) * 45.0
		w = maxf(w, east_ramp * (1.0 - smoothstep(-24.0, 46.0, cx - x)))
	# South sea (closer to the airbase in the south-west).
	var cz := 2610.0 + 60.0 * sin(x * 0.003 + 0.4) + _n_coast.get_noise_2d(x * 0.7, 53.0) * 45.0
	if x < -1450.0:
		cz -= minf((-1450.0 - x) * 0.22, 190.0)
	w = maxf(w, 1.0 - smoothstep(-24.0, 46.0, cz - z))
	# Central reservoir (ellipse).
	var q := Vector2((x - C.RESERVOIR_CENTER.x) / 320.0, (z - C.RESERVOIR_CENTER.y) / 170.0).length()
	w = maxf(w, 1.0 - smoothstep(0.88, 1.05, q))
	# Rivers.
	if _rivers.size() > 0:
		var p := Vector2(x, z)
		for r in _rivers:
			if x < r.lo.x or x > r.hi.x or z < r.lo.y or z > r.hi.y:
				continue
			var d := _polyline_dist(r.pts, x, z)
			w = maxf(w, 1.0 - smoothstep(float(r.half) - 5.0, float(r.half) + 16.0, d))
	return w


func _pad_value(pad: Array, x: float, z: float) -> float:
	return 1.0 - smoothstep(float(pad[1]), float(pad[1]) + 90.0, Vector2(x, z).distance_to(pad[0]))


## Terrain height before roads are flattened into it (pads included).
func raw_height(x: float, z: float) -> float:
	var roll := _n_roll.get_noise_2d(x, z)
	var detail := _n_detail.get_noise_2d(x, z)
	var h := 6.0 + roll * 4.0 + detail * 1.3
	# Desert west: dunes plus flat-topped mesas.
	var dw := C.desert_weight(x, z)
	if dw > 0.001:
		var dune := 6.5 + _n_dunes.get_noise_2d(x, z) * 5.0 + 1.2
		var mesa_raw := _n_mesa.get_noise_2d(x, z)
		var mesa := smoothstep(0.10, 0.19, mesa_raw) * 24.0
		h = lerpf(h, dune + mesa, dw)
	# Northern ridges and peaks.
	var mw := C.mountain_weight(x, z)
	if mw > 0.001:
		var r1 := 1.0 - absf(_n_ridge.get_noise_2d(x, z))
		var r2 := 1.0 - absf(_n_ridge2.get_noise_2d(x, z))
		var mh := 24.0 + pow(r1, 1.7) * 150.0 + r2 * r2 * 38.0 + detail * 6.0
		h = lerpf(h, mh, mw)
	# Verdant Fields / Valley Farms.
	var pw := C.plains_weight(x, z)
	if pw > 0.001:
		h = lerpf(h, 4.7 + roll * 1.0 + detail * 0.6, pw * 0.9)
	# Flat zones.
	var cw := C.city_weight(x, z)
	if cw > 0.001:
		h = lerpf(h, C.CITY_FLAT_Y, cw)
	var iw := C.industrial_weight(x, z)
	if iw > 0.001:
		h = lerpf(h, C.SECTOR04_Y, iw)
	var aw := C.airbase_weight(x, z)
	if aw > 0.001:
		h = lerpf(h, C.AIRBASE_Y, aw)
	# Hand-placed landmark pads.
	for pad in C.PADS:
		var d := Vector2(x, z).distance_to(pad[0])
		if d < float(pad[1]) + 90.0:
			h = lerpf(h, float(pad[2]), 1.0 - smoothstep(float(pad[1]), float(pad[1]) + 90.0, d))
	return h


func _grid(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x + C.WORLD_HALF) / GRID_STEP, 0.0, float(GRID_N - 1) - 0.001)
	var fz := clampf((z + C.WORLD_HALF) / GRID_STEP, 0.0, float(GRID_N - 1) - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i00 := iz * GRID_N + ix
	var a := arr[i00] * (1.0 - tx) + arr[i00 + 1] * tx
	var b := arr[i00 + GRID_N] * (1.0 - tx) + arr[i00 + GRID_N + 1] * tx
	return a * (1.0 - tz) + b * tz


## Water mask (0..1) at a world position.
func water_weight(x: float, z: float) -> float:
	return _grid(_water, x, z)


func corridor_weight(x: float, z: float) -> float:
	return _grid(_corr_w, x, z)


## Final ground height: raw terrain, road corridor flattening, then water carve.
func height(x: float, z: float) -> float:
	var y := raw_height(x, z)
	if corridors_ready:
		var w := _grid(_corr_w, x, z)
		if w > 0.001:
			y = lerpf(y, _grid(_corr_y, x, z), w)
	if fields_ready:
		var ww := _grid(_water, x, z)
		if ww > 0.001:
			y = lerpf(y, -5.0, ww)
	return y


## Flatten the ground under every road so ribbons sit on a smooth bed.
func stamp_corridor(routes: Array) -> void:
	for r in routes:
		var pts: PackedVector2Array = r.pts
		var ys: PackedFloat32Array = r.y
		var br: PackedByteArray = r.bridge
		var half_in: float = float(r.corridor_r)
		var radius: float = half_in + 22.0
		var r2 := radius * radius
		for i in pts.size():
			if br[i] == 1:
				continue
			var p := pts[i]
			var target: float = ys[i] - 0.32
			var ix0 := clampi(int(floor((p.x - radius + C.WORLD_HALF) / GRID_STEP)), 0, GRID_N - 1)
			var ix1 := clampi(int(floor((p.x + radius + C.WORLD_HALF) / GRID_STEP)), 0, GRID_N - 1)
			var iz0 := clampi(int(floor((p.y - radius + C.WORLD_HALF) / GRID_STEP)), 0, GRID_N - 1)
			var iz1 := clampi(int(floor((p.y + radius + C.WORLD_HALF) / GRID_STEP)), 0, GRID_N - 1)
			for iz in range(iz0, iz1 + 1):
				var cz := -C.WORLD_HALF + float(iz) * GRID_STEP
				var dz := cz - p.y
				for ix in range(ix0, ix1 + 1):
					var cx := -C.WORLD_HALF + float(ix) * GRID_STEP
					var dx := cx - p.x
					var d2 := dx * dx + dz * dz
					if d2 >= r2:
						continue
					var w := 1.0 - smoothstep(half_in, radius, sqrt(d2))
					var k := iz * GRID_N + ix
					if w > _corr_w[k]:
						_corr_w[k] = w
						_corr_y[k] = target
	corridors_ready = true


func _pad_value_safe(pad: Array, x: float, z: float) -> float:
	return _pad_value(pad, x, z)


## Biome id for a point: 0 grass, 1 sand, 2 rock, 3 urban.
func biome_at(x: float, z: float, h: float, normal_y: float) -> int:
	if h < 1.3:
		return 1
	if C.urban_weight(x, z) > 0.55:
		return 3
	if C.desert_weight(x, z) > 0.42:
		return 1
	if C.mountain_weight(x, z) > 0.42 or normal_y < 0.78:
		return 2
	return 0


## Chunk terrain mesh. `detail` = high detail (48 cells) or imposter (12 cells).
func build_chunk_mesh(c: Vector2i, detail: bool = true) -> ArrayMesh:
	var res: int = 48 if detail else 12
	var step: float = C.CHUNK_SIZE / float(res)
	var x0 := C.chunk_min(c).x
	var z0 := C.chunk_min(c).y
	var w := res + 3
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	for j in w:
		var zz := z0 + float(j - 1) * step
		for i in w:
			hs[j * w + i] = height(x0 + float(i - 1) * step, zz)
	# Buckets: 4 biomes, each with vertex / normal / uv / index arrays.
	var verts: Array = [[], [], [], []]
	var norms: Array = [[], [], [], []]
	var uvs: Array = [[], [], [], []]
	var idxs: Array = [[], [], [], []]
	for j in res:
		for i in res:
			var k := (j + 1) * w + (i + 1)
			var h00 := hs[k]
			var h10 := hs[k + 1]
			var h01 := hs[k + w]
			var h11 := hs[k + w + 1]
			var cx := x0 + (float(i) + 0.5) * step
			var cz := z0 + (float(j) + 0.5) * step
			var n00 := Vector3(hs[k - 1] - hs[k + 1], 2.0 * step, hs[k - w] - hs[k + w]).normalized()
			var n10 := Vector3(hs[k] - hs[k + 2], 2.0 * step, hs[k + 1 - w] - hs[k + 1 + w]).normalized()
			var n01 := Vector3(hs[k + w - 1] - hs[k + w + 1], 2.0 * step, hs[k] - hs[k + 2 * w]).normalized()
			var n11 := Vector3(hs[k + w] - hs[k + w + 2], 2.0 * step, hs[k + w + 1] - hs[k + 2 * w + 1]).normalized()
			var ny := (n00.y + n10.y + n01.y + n11.y) * 0.25
			var biome := biome_at(cx, cz, (h00 + h10 + h01 + h11) * 0.25, ny)
			var ax := x0 + float(i) * step
			var bx := ax + step
			var az := z0 + float(j) * step
			var bz := az + step
			var p00 := Vector3(ax, h00, az)
			var p10 := Vector3(bx, h10, az)
			var p01 := Vector3(ax, h01, bz)
			var p11 := Vector3(bx, h11, bz)
			var v: Array = verts[biome]
			var n: Array = norms[biome]
			var u: Array = uvs[biome]
			var ix: Array = idxs[biome]
			# Tri 1: NW, NE, SE. Tri 2: NW, SE, SW (clockwise from above = up facing).
			var base: int = v.size()
			v.append(p00); v.append(p10); v.append(p11)
			v.append(p00); v.append(p11); v.append(p01)
			n.append(n00); n.append(n10); n.append(n11)
			n.append(n00); n.append(n11); n.append(n01)
			for t in 6:
				u.append(Vector2(0.0, 0.0))
			ix.append(base); ix.append(base + 1); ix.append(base + 2)
			ix.append(base + 3); ix.append(base + 4); ix.append(base + 5)
	var mesh := ArrayMesh.new()
	for b in 4:
		var vv: Array = verts[b]
		if vv.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(vv)
		arr[Mesh.ARRAY_NORMAL] = PackedVector3Array(norms[b])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array(uvs[b])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array(idxs[b])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat: Material = WMat.terrain(BIOME_KEYS[b]) if detail else WMat.imposter(BIOME_KEYS[b], IMPOSTER_COLOURS[b])
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


## HeightMapShape3D for a detailed chunk (65 x 65 samples, 15.6 m cells).
func chunk_heightmap(c: Vector2i) -> HeightMapShape3D:
	var w := CELLS + 1
	var step: float = C.CHUNK_SIZE / float(CELLS)
	var x0 := C.chunk_min(c).x
	var z0 := C.chunk_min(c).y
	var data := PackedFloat32Array()
	data.resize(w * w)
	for j in w:
		var zz := z0 + float(j) * step
		for i in w:
			data[j * w + i] = height(x0 + float(i) * step, zz)
	var shape := HeightMapShape3D.new()
	shape.map_width = w
	shape.map_depth = w
	shape.map_data = data
	return shape
