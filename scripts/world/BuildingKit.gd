extends RefCounted
## Modular ArrayMesh building prefabs.
##
## No building is a plain box: every prefab has a lobby / storefront ground
## floor, repeated storeys with protruding trim, recessed window openings with
## real reveals, parapets and rooftop utility geometry. One prefab = one
## ArrayMesh with a few material slots, instanced per chunk with MultiMesh.
## BoxShape3D is used only as an invisible collider, never as a visual.

const C = preload("res://scripts/world/MapConfig.gd")
const Geo = preload("res://scripts/world/Geo.gd")
const WMat = preload("res://scripts/world/WorldMaterials.gd")

var _g: Geo
var _mats: Dictionary = {}
var _cols: Array = []
var _cache: Dictionary = {}


func build(key: String, variant: int) -> Dictionary:
	var ck := "%s:%d" % [key, variant]
	if _cache.has(ck):
		return _cache[ck]
	_g = Geo.new()
	_mats = {}
	_cols = []
	var out: Dictionary = {}
	match key:
		"glass_tower":
			out = _glass_tower(variant)
		"apartment":
			out = _apartment(variant)
		"brick_row":
			out = _brick_row(variant)
		"warehouse":
			out = _warehouse(variant)
		"factory":
			out = _factory(variant)
		"silo_bank":
			out = _silo_bank(variant)
		"tank_farm":
			out = _tank_farm(variant)
		"industrial_office":
			out = _industrial_office(variant)
		"adobe_house":
			out = _adobe_house(variant, 1)
		"adobe_house2":
			out = _adobe_house(variant, 2)
		"ruin":
			out = _ruin(variant)
		"quarry_hopper":
			out = _quarry_hopper(variant)
		"dustbowl_shed":
			out = _dustbowl_shed(variant)
		"farmhouse":
			out = _farmhouse(variant)
		"barn":
			out = _barn(variant)
		"silo_small":
			out = _silo_small(variant)
		"water_tower":
			out = _water_tower(variant)
		"research_station":
			out = _research_station(variant)
		"cabin_lodge":
			out = _cabin_lodge(variant)
		"lookout_tower":
			out = _lookout_tower(variant)
		"hangar":
			out = _hangar(variant)
		"control_tower":
			out = _control_tower(variant)
		"barracks":
			out = _barracks(variant)
		"radar":
			out = _radar(variant)
		"stadium":
			out = _stadium(variant)
		"lighthouse":
			out = _lighthouse(variant)
		"pier":
			out = _pier(variant)
		"crane":
			out = _crane(variant)
	if out.is_empty():
		out = _finish()
	_cache[ck] = out
	return out


func _finish() -> Dictionary:
	var mesh := _g.to_mesh(_mats)
	return {"mesh": mesh, "colliders": _cols, "tris": _g.triangle_count()}


func _col(cx: float, cy: float, cz: float, sx: float, sy: float, sz: float) -> void:
	_cols.append({"pos": Vector3(cx, cy, cz), "size": Vector3(sx, sy, sz)})


# ------------------------------------------------------------ wall helpers ---

func _wq(slot: String, a: Vector3, dir2: Vector2, n3: Vector3, u0: float, u1: float, y0: float, y1: float) -> void:
	var x0 := a.x + dir2.x * u0
	var z0 := a.z + dir2.y * u0
	var x1 := a.x + dir2.x * u1
	var z1 := a.z + dir2.y * u1
	_g.quad(slot, Vector3(x0, y1, z0), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3(x0, y0, z0),
		Vector2(u0, -y1), Vector2(u1, -y1), Vector2(u1, -y0), Vector2(u0, -y0), n3)


## Full wall band from a to b (left to right seen from outside), UV in metres.
func _band(slot: String, a: Vector3, b: Vector3, y0: float, y1: float) -> void:
	var dir2 := Vector2(b.x - a.x, b.z - a.z)
	var length := dir2.length()
	if length < 0.01:
		return
	dir2 = dir2 / length
	var n3 := Vector3(-dir2.y, 0.0, dir2.x)
	_wq(slot, a, dir2, n3, 0.0, length, y0, y1)


## Wall with real recessed window openings: wall pieces, inset glass, reveals,
## trim sill.
func _wall_windows(slot: String, a: Vector3, b: Vector3, y0: float, y1: float, count: int,
		win_w: float, win_h: float, sill: float, inset: float, glass_slot: String, trim_slot: String) -> void:
	var dir2 := Vector2(b.x - a.x, b.z - a.z)
	var length := dir2.length()
	if length < 0.5 or count <= 0:
		_band(slot, a, b, y0, y1)
		return
	dir2 = dir2 / length
	var n3 := Vector3(-dir2.y, 0.0, dir2.x)
	var margin := (length - float(count) * win_w) / float(count + 1)
	if margin < 0.25:
		win_w = maxf(0.8, (length - float(count + 1) * 0.3) / float(count))
		margin = (length - float(count) * win_w) / float(count + 1)
	var wy0 := y0 + sill
	var wy1 := minf(wy0 + win_h, y1 - 0.25)
	var cursor := 0.0
	var rot := atan2(-dir2.y, dir2.x)
	var off := n3 * inset
	for k in count:
		var u0 := margin + float(k) * (win_w + margin)
		if u0 > cursor + 0.01:
			_wq(slot, a, dir2, n3, cursor, u0, y0, y1)
		if wy0 > y0 + 0.01:
			_wq(slot, a, dir2, n3, u0, u0 + win_w, y0, wy0)
		if y1 > wy1 + 0.01:
			_wq(slot, a, dir2, n3, u0, u0 + win_w, wy1, y1)
		var oa0 := Vector3(a.x + dir2.x * u0, 0.0, a.z + dir2.y * u0)
		var ob0 := Vector3(a.x + dir2.x * (u0 + win_w), 0.0, a.z + dir2.y * (u0 + win_w))
		var ga := oa0 - off
		var gb := ob0 - off
		# Recessed glass plane.
		_g.quad(glass_slot, Vector3(ga.x, wy1, ga.z), Vector3(gb.x, wy1, gb.z), Vector3(gb.x, wy0, gb.z), Vector3(ga.x, wy0, ga.z),
			Vector2(u0, -wy1), Vector2(u0 + win_w, -wy1), Vector2(u0 + win_w, -wy0), Vector2(u0, -wy0), n3)
		# Reveals: sill top, head underside, left and right jambs.
		_g.quad(trim_slot, Vector3(oa0.x, wy0, oa0.z), Vector3(ob0.x, wy0, ob0.z), Vector3(gb.x, wy0, gb.z), Vector3(ga.x, wy0, ga.z),
			Vector2(u0, 0.0), Vector2(u0 + win_w, 0.0), Vector2(u0 + win_w, inset), Vector2(u0, inset), Vector3.UP)
		_g.quad(trim_slot, Vector3(oa0.x, wy1, oa0.z), Vector3(ob0.x, wy1, ob0.z), Vector3(gb.x, wy1, gb.z), Vector3(ga.x, wy1, ga.z),
			Vector2(u0, 0.0), Vector2(u0 + win_w, 0.0), Vector2(u0 + win_w, inset), Vector2(u0, inset), Vector3.DOWN)
		_g.quad(trim_slot, Vector3(oa0.x, wy1, oa0.z), Vector3(oa0.x, wy0, oa0.z), Vector3(ga.x, wy0, ga.z), Vector3(ga.x, wy1, ga.z),
			Vector2(0.0, -wy1), Vector2(0.0, -wy0), Vector2(inset, -wy0), Vector2(inset, -wy1), Vector3(dir2.x, 0.0, dir2.y))
		_g.quad(trim_slot, Vector3(ob0.x, wy1, ob0.z), Vector3(ob0.x, wy0, ob0.z), Vector3(gb.x, wy0, gb.z), Vector3(gb.x, wy1, gb.z),
			Vector2(0.0, -wy1), Vector2(0.0, -wy0), Vector2(inset, -wy0), Vector2(inset, -wy1), Vector3(-dir2.x, 0.0, -dir2.y))
		# Protruding sill.
		var wc := Vector3(oa0.x + dir2.x * win_w * 0.5, wy0 - 0.08, oa0.z + dir2.y * win_w * 0.5) + n3 * 0.06
		_g.box(trim_slot, wc, Vector3(win_w + 0.3, 0.16, 0.24), rot)
		cursor = u0 + win_w
	if length > cursor + 0.01:
		_wq(slot, a, dir2, n3, cursor, length, y0, y1)


func _parapet(hx: float, hz: float, y: float, height: float, thick: float, slot: String, top_slot: String) -> void:
	_g.box(slot, Vector3(0.0, y + height * 0.5, hz - thick * 0.5), Vector3(hx * 2.0, height, thick), 0.0, top_slot)
	_g.box(slot, Vector3(0.0, y + height * 0.5, -hz + thick * 0.5), Vector3(hx * 2.0, height, thick), 0.0, top_slot)
	_g.box(slot, Vector3(-hx + thick * 0.5, y + height * 0.5, 0.0), Vector3(thick, height, hz * 2.0), 0.0, top_slot)
	_g.box(slot, Vector3(hx - thick * 0.5, y + height * 0.5, 0.0), Vector3(thick, height, hz * 2.0), 0.0, top_slot)


func _cornice(hx: float, hz: float, y: float, height: float, over: float, slot: String) -> void:
	_g.box(slot, Vector3(0.0, y, hz + over * 0.5 - 0.05), Vector3(hx * 2.0 + over * 2.0, height, over + 0.1))
	_g.box(slot, Vector3(0.0, y, -hz - over * 0.5 + 0.05), Vector3(hx * 2.0 + over * 2.0, height, over + 0.1))
	_g.box(slot, Vector3(hx + over * 0.5 - 0.05, y, 0.0), Vector3(over + 0.1, height, hz * 2.0))
	_g.box(slot, Vector3(-hx - over * 0.5 + 0.05, y, 0.0), Vector3(over + 0.1, height, hz * 2.0))


func _roof_ac(pos: Vector3, rot: float, prop_slot: String, trim_slot: String, w: float = 2.4, h: float = 1.5, d: float = 1.9) -> void:
	_g.box(trim_slot, pos + Vector3(0.0, h * 0.5, 0.0), Vector3(w, h, d), rot, trim_slot)
	var nrm := Vector3(sin(rot), 0.0, cos(rot))
	_g.sprite_quad(prop_slot, pos + Vector3(0.0, h * 0.55, 0.0) + nrm * (d * 0.5 + 0.02), w * 0.92, h * 0.9, nrm)


func _roof_ladder(pos: Vector3, rot: float, trim_slot: String, height: float) -> void:
	var side := Vector3(cos(rot), 0.0, -sin(rot))
	for s in [-0.22, 0.22]:
		_g.box(trim_slot, pos + side * float(s) + Vector3(0.0, height * 0.5, 0.0), Vector3(0.06, height, 0.06), rot)
	for r in 6:
		_g.box(trim_slot, pos + Vector3(0.0, 0.35 + float(r) * height / 6.5, 0.0), Vector3(0.5, 0.05, 0.05), rot)


func _roof_vent(pos: Vector3, trim_slot: String, r: float = 0.45, h: float = 1.3) -> void:
	_g.cylinder(trim_slot, pos, r, r, h, 8, false)
	_g.cylinder(trim_slot, pos + Vector3(0.0, h, 0.0), r * 1.5, 0.05, 0.35, 8, false)


func _gable_roof(hx: float, hz: float, eave_y: float, ridge_y: float, ridge_along_x: bool, roof_slot: String, end_slot: String, over: float = 0.45) -> void:
	var rise := ridge_y - eave_y
	if ridge_along_x:
		var ex := hx + over
		var ez := hz + over
		# South slope (+Z) and north slope (-Z).
		var sa := Vector3(-ex, eave_y, ez)
		var sb := Vector3(ex, eave_y, ez)
		var sc := Vector3(ex, ridge_y, 0.0)
		var sd := Vector3(-ex, ridge_y, 0.0)
		_g.quad(roof_slot, sa, sb, sc, sd, Vector2(-ex, -ez), Vector2(ex, -ez), Vector2(ex, -hz), Vector2(-ex, -hz), Vector3.UP)
		var na := Vector3(ex, eave_y, -ez)
		var nb := Vector3(-ex, eave_y, -ez)
		var nc := Vector3(-ex, ridge_y, 0.0)
		var nd := Vector3(ex, ridge_y, 0.0)
		_g.quad(roof_slot, na, nb, nc, nd, Vector2(ex, -ez), Vector2(-ex, -ez), Vector2(-ex, -hz), Vector2(ex, -hz), Vector3.UP)
		# Gable end triangles (use full height under roof, from eave to ridge).
		var n_rh := Vector3(1.0, rise / maxf(ez, 0.01), 0.0).normalized()
		_g.tri(end_slot, Vector3(hx, eave_y, -hz), Vector3(hx, eave_y, hz), Vector3(hx, ridge_y, 0.0),
			Vector2(-hz, -eave_y), Vector2(hz, -eave_y), Vector2(0.0, -ridge_y), Vector3(n_rh.x, -n_rh.y, 0.0))
		_g.tri(end_slot, Vector3(-hx, eave_y, hz), Vector3(-hx, eave_y, -hz), Vector3(-hx, ridge_y, 0.0),
			Vector2(-hz, -eave_y), Vector2(hz, -eave_y), Vector2(0.0, -ridge_y), Vector3(-n_rh.x, -n_rh.y, 0.0))
	else:
		var ex2 := hx + over
		var ez2 := hz + over
		var ea := Vector3(ex2, eave_y, -ez2)
		var eb := Vector3(ex2, eave_y, ez2)
		var ec := Vector3(0.0, ridge_y, ez2)
		var ed := Vector3(0.0, ridge_y, -ez2)
		_g.quad(roof_slot, ea, eb, ec, ed, Vector2(-ez2, -ex2), Vector2(ez2, -ex2), Vector2(ez2, -hx), Vector2(-ez2, -hx), Vector3.UP)
		var wa := Vector3(-ex2, eave_y, ez2)
		var wb := Vector3(-ex2, eave_y, -ez2)
		var wc := Vector3(0.0, ridge_y, -ez2)
		var wd := Vector3(0.0, ridge_y, ez2)
		_g.quad(roof_slot, wa, wb, wc, wd, Vector2(-ez2, -ex2), Vector2(ez2, -ex2), Vector2(ez2, -hx), Vector2(-ez2, -hx), Vector3.UP)
		var n_rh2 := Vector3(0.0, rise / maxf(ex2, 0.01), 1.0).normalized()
		_g.tri(end_slot, Vector3(-hx, eave_y, hz), Vector3(hx, eave_y, hz), Vector3(0.0, ridge_y, hz),
			Vector2(-hx, -eave_y), Vector2(hx, -eave_y), Vector2(0.0, -ridge_y), Vector3(0.0, -n_rh2.y, n_rh2.z))
		_g.tri(end_slot, Vector3(hx, eave_y, -hz), Vector3(-hx, eave_y, -hz), Vector3(0.0, ridge_y, -hz),
			Vector2(-hx, -eave_y), Vector2(hx, -eave_y), Vector2(0.0, -ridge_y), Vector3(0.0, -n_rh2.y, -n_rh2.z))


# ---------------------------------------------------------------- prefabs ---

func _glass_tower(variant: int) -> Dictionary:
	var floors: int = [10, 20, 32][clampi(variant, 0, 2)]
	var hx := 13.0
	var hz := 13.0
	var lobby := 4.6
	var fh := 3.5
	var top_y := lobby + float(floors) * fh
	var total := top_y + 3.4
	var trim := WMat.fresh_material()
	_mats = {
		"glass": WMat.glass_tile(variant * 2 + 1),
		"lobby": WMat.glass_facade("a" if variant % 2 == 0 else "b", "lobby"),
		"trim": trim, "roof": WMat.roof_material(), "dark": WMat.dark(),
		"prop": WMat.sprite("ac_unit"), "prop2": WMat.sprite("elevator_door"),
	}
	# Plinth and four lobby corner columns.
	_g.box("trim", Vector3(0.0, 0.25, 0.0), Vector3(hx * 2.0 + 0.8, 0.5, hz * 2.0 + 0.8), 0.0, "trim")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_g.box("trim", Vector3(float(sx) * (hx - 0.55), 2.55, float(sz) * (hz - 0.55)), Vector3(1.1, 4.6, 1.1))
	var inset := 0.45
	var li := inset
	# Lobby glass walls (cropped lobby band) on all four sides.
	_band("lobby", Vector3(-hx + li, 0, hz - li), Vector3(hx - li, 0, hz - li), 0.5, lobby)
	_band("lobby", Vector3(hx - li, 0, hz - li), Vector3(hx - li, 0, -hz + li), 0.5, lobby)
	_band("lobby", Vector3(hx - li, 0, -hz + li), Vector3(-hx + li, 0, -hz + li), 0.5, lobby)
	_band("lobby", Vector3(-hx + li, 0, -hz + li), Vector3(-hx + li, 0, hz - li), 0.5, lobby)
	# Entrance: canopy, door portal and frame.
	_g.box("trim", Vector3(0.0, 4.25, hz + 1.2), Vector3(9.0, 0.35, 2.8), 0.0, "trim")
	for sx in [-1.65, 1.65]:
		_g.box("trim", Vector3(float(sx), 1.95, hz - 0.25), Vector3(0.22, 2.9, 0.35))
	_g.quad("dark", Vector3(-1.5, 3.4, hz - 0.33), Vector3(1.5, 3.4, hz - 0.33), Vector3(1.5, 0.5, hz - 0.33), Vector3(-1.5, 0.5, hz - 0.33),
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3(0, 0, 1))
	# Recessed glass curtain walls above the lobby.
	var gi := 0.35
	_band("glass", Vector3(-hx + gi, 0, hz - gi), Vector3(hx - gi, 0, hz - gi), lobby, top_y)
	_band("glass", Vector3(hx - gi, 0, hz - gi), Vector3(hx - gi, 0, -hz + gi), lobby, top_y)
	_band("glass", Vector3(hx - gi, 0, -hz + gi), Vector3(-hx + gi, 0, -hz + gi), lobby, top_y)
	_band("glass", Vector3(-hx + gi, 0, -hz + gi), Vector3(-hx + gi, 0, hz - gi), lobby, top_y)
	# Corner piers.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_g.box("trim", Vector3(float(sx) * (hx - 0.35), (lobby + top_y) * 0.5, float(sz) * (hz - 0.35)), Vector3(0.75, top_y - lobby, 0.75))
	# Spandrel cornices and vertical mullions.
	for f in floors:
		var fy := lobby + float(f) * fh
		_cornice(hx, hz, fy + 0.42, 0.84, 0.22, "trim")
	var faces := [
		[Vector3(-hx + 0.12, 0, hz - 0.12), Vector3(hx - 0.12, 0, hz - 0.12)],
		[Vector3(hx - 0.12, 0, hz - 0.12), Vector3(hx - 0.12, 0, -hz + 0.12)],
		[Vector3(hx - 0.12, 0, -hz + 0.12), Vector3(-hx + 0.12, 0, -hz + 0.12)],
		[Vector3(-hx + 0.12, 0, -hz + 0.12), Vector3(-hx + 0.12, 0, hz - 0.12)],
	]
	for face in faces:
		var a: Vector3 = face[0]
		var b: Vector3 = face[1]
		var dir2 := Vector2(b.x - a.x, b.z - a.z)
		var length := dir2.length()
		dir2 = dir2 / length
		var bays := maxi(3, int(round(length / 3.2)))
		for k in range(1, bays):
			var u := length * float(k) / float(bays)
			_g.box("trim", Vector3(a.x + dir2.x * u, (lobby + top_y) * 0.5, a.z + dir2.y * u), Vector3(0.16, top_y - lobby, 0.16))
	# Roof deck, crown parapet, penthouse, plant and ladder.
	_g.box("roof", Vector3(0.0, top_y + 0.15, 0.0), Vector3(hx * 2.0 - 0.2, 0.3, hz * 2.0 - 0.2), 0.0, "roof")
	_parapet(hx, hz, top_y + 0.3, 1.25, 0.4, "trim", "trim")
	_g.box("trim", Vector3(-3.5, top_y + 1.65, -3.0), Vector3(10.0, 3.0, 8.0), 0.0, "roof")
	_g.sprite_quad("prop2", Vector3(-3.5, top_y + 1.4, 1.02), 2.4, 2.6, Vector3(0, 0, 1))
	_roof_ac(Vector3(4.5, top_y + 0.3, 4.0), 0.0, "prop", "trim")
	_roof_ac(Vector3(4.5, top_y + 0.3, -1.5), PI * 0.5, "prop", "trim")
	_g.cylinder("trim", Vector3(0.0, top_y + 0.3, 8.5), 0.5, 0.5, 0.7, 8, true)
	_roof_vent(Vector3(-8.0, top_y + 0.3, 7.5), "trim", 0.4, 1.2)
	_roof_ladder(Vector3(-9.2, top_y + 0.3, -3.0), 0.0, "trim", 3.0)
	# Antenna mast.
	_g.cylinder("trim", Vector3(8.0, top_y + 1.6, -8.0), 0.12, 0.06, 7.0, 6, false)
	_col(0.0, total * 0.5, 0.0, hx * 2.0, total, hz * 2.0)
	return _finish()


func _apartment(variant: int) -> Dictionary:
	var floors: int = [4, 6, 8][clampi(variant, 0, 2)]
	var hx := 10.0
	var hz := 7.0
	var ground := 4.2
	var fh := 3.4
	var top_y := ground + float(floors) * fh
	var total := top_y + 1.4
	var rank := "a" if variant % 2 == 0 else "b"
	var trim := WMat.fresh_material()
	_mats = {
		"wall": WMat.wall("concrete"), "glass": WMat.glass_tile(4), "trim": trim,
		"accent": WMat.concrete_band(rank, "entry"), "roof": WMat.roof_material(),
		"prop": WMat.sprite("ac_unit"), "dark": WMat.dark(),
	}
	# Ground floor. The street front uses the cropped entry band; its baked
	# door sits behind a real canopy and entrance steps.
	_band("accent", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, ground)
	_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, ground, 1, 1.5, 1.5, 1.2, 0.25, "glass", "trim")
	_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, ground, 2, 1.6, 1.5, 1.2, 0.25, "glass", "trim")
	_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, ground, 1, 1.5, 1.5, 1.2, 0.25, "glass", "trim")
	_g.box("trim", Vector3(0.0, 3.45, hz + 0.95), Vector3(3.6, 0.22, 1.9), 0.0, "trim")
	_g.box("trim", Vector3(0.0, 0.13, hz + 0.7), Vector3(3.2, 0.26, 1.4), 0.0, "trim")
	# Upper storey walls with recessed windows on all four sides.
	for f in floors:
		var fy := ground + float(f) * fh
		_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), fy, fy + fh, 4, 1.5, 1.45, 0.95, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), fy, fy + fh, 2, 1.5, 1.45, 0.95, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), fy, fy + fh, 3, 1.5, 1.45, 0.95, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), fy, fy + fh, 2, 1.5, 1.45, 0.95, 0.24, "glass", "trim")
		_cornice(hx, hz, fy, 0.16, 0.18, "trim")
		# Balconies on the street front: slab, top rail and vertical bars.
		for bay in 2:
			if (f + bay + variant) % 2 == 0:
				var bx := -4.2 + float(bay) * 5.6
				_g.box("trim", Vector3(bx, fy + 0.1, hz + 0.72), Vector3(2.7, 0.2, 1.5), 0.0, "trim")
				_g.box("trim", Vector3(bx, fy + 1.15, hz + 1.42), Vector3(2.7, 0.07, 0.07))
				for r in 6:
					_g.box("trim", Vector3(bx - 1.25 + float(r) * 0.5, fy + 0.65, hz + 1.42), Vector3(0.05, 1.0, 0.05))
		# One AC unit on the back wall under a window.
		_g.box("trim", Vector3(3.0, fy + 0.55, -hz - 0.2), Vector3(1.0, 0.65, 0.4), 0.0, "trim")
		_g.sprite_quad("prop", Vector3(3.0, fy + 0.55, -hz - 0.42), 0.95, 0.6, Vector3(0, 0, -1))
	# Flat roof with parapet, roof deck, water tank, AC and vents.
	_g.box("roof", Vector3(0.0, top_y + 0.15, 0.0), Vector3(hx * 2.0 - 0.2, 0.3, hz * 2.0 - 0.2), 0.0, "roof")
	_parapet(hx, hz, top_y + 0.3, 0.95, 0.35, "wall", "trim")
	var tank_pos := Vector3(-6.2, top_y + 0.3, -3.6)
	for sx in [-0.8, 0.8]:
		for sz in [-0.8, 0.8]:
			_g.box("trim", Vector3(tank_pos.x + float(sx), top_y + 1.2, tank_pos.z + float(sz)), Vector3(0.16, 1.9, 0.16))
	_g.cylinder("trim", Vector3(tank_pos.x, top_y + 2.0, tank_pos.z), 1.5, 1.5, 2.6, 12, false)
	_g.cylinder("trim", Vector3(tank_pos.x, top_y + 4.6, tank_pos.z), 1.65, 0.1, 0.6, 12, false)
	_roof_ac(Vector3(4.4, top_y + 0.3, 2.6), 0.0, "prop", "trim", 2.0, 1.2, 1.5)
	_roof_vent(Vector3(1.2, top_y + 0.3, 4.4), "trim", 0.35, 1.0)
	_roof_ladder(Vector3(-8.6, top_y + 0.3, 1.0), PI * 0.5, "trim", 2.2)
	_col(0.0, total * 0.5, 0.0, hx * 2.0, total, hz * 2.0)
	return _finish()


func _brick_row(variant: int) -> Dictionary:
	var floors: int = [3, 4][clampi(variant, 0, 1)]
	var hx := 7.0
	var hz := 6.0
	var ground := 4.2
	var fh := 3.4
	var top_y := ground + float(floors) * fh
	var total := top_y + 1.3
	var rank := "a" if variant % 2 == 0 else "b"
	var trim := WMat.fresh_material()
	_mats = {
		"wall": WMat.wall("brick"), "glass": WMat.glass_tile(6), "trim": trim,
		"accent": WMat.brick_band(rank, "shop"), "roof": WMat.roof_material(),
		"prop": WMat.sprite("roof_louvre"), "dark": WMat.dark(),
	}
	# Storefront ground floor: cropped shop band + awning + sign board.
	_band("accent", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, ground)
	_g.box("trim", Vector3(0.0, 3.25, hz + 0.75), Vector3(8.4, 0.14, 1.6))
	_g.box("dark", Vector3(0.0, 3.62, hz + 0.12), Vector3(8.8, 0.5, 0.22))
	_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, ground, 1, 1.4, 1.5, 1.2, 0.24, "glass", "trim")
	_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, ground, 2, 1.5, 1.5, 1.2, 0.24, "glass", "trim")
	_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, ground, 1, 1.4, 1.5, 1.2, 0.24, "glass", "trim")
	for f in floors:
		var fy := ground + float(f) * fh
		_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), fy, fy + fh, 3, 1.35, 1.55, 0.85, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), fy, fy + fh, 2, 1.35, 1.55, 0.85, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), fy, fy + fh, 3, 1.35, 1.55, 0.85, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), fy, fy + fh, 2, 1.35, 1.55, 0.85, 0.24, "glass", "trim")
		_cornice(hx, hz, fy, 0.2, 0.2, "trim")
	_cornice(hx, hz, top_y - 0.1, 0.3, 0.3, "trim")
	_g.box("roof", Vector3(0.0, top_y + 0.15, 0.0), Vector3(hx * 2.0 - 0.2, 0.3, hz * 2.0 - 0.2), 0.0, "roof")
	_parapet(hx, hz, top_y + 0.3, 0.85, 0.32, "wall", "trim")
	_roof_ac(Vector3(-3.0, top_y + 0.3, -1.8), 0.0, "prop", "trim", 1.8, 1.1, 1.4)
	_roof_vent(Vector3(3.4, top_y + 0.3, 2.0), "trim", 0.32, 0.9)
	_col(0.0, total * 0.5, 0.0, hx * 2.0, total, hz * 2.0)
	return _finish()


func _warehouse(variant: int) -> Dictionary:
	var tag: String = ["a", "b", "c", "d"][posmod(variant, 4)]
	var hx := 20.0
	var hz := 12.0
	var wall_h := 8.5
	var ridge := 11.0
	var total := ridge + 0.6
	var trim := WMat.fresh_material()
	_mats = {
		"wall": WMat.wall("corrugated"), "door": WMat.warehouse_band(tag, "door"),
		"up": WMat.warehouse_band(tag, "upper"), "trim": trim, "glass": WMat.glass_tile(2),
		"roof": WMat.roof_material(), "dark": WMat.dark(), "prop": WMat.sprite("roof_louvre"),
	}
	# Front wall: five 8 m bays. Bays 1 and 3 are roller doors with baked crops.
	for bay in 5:
		var u := float(bay) * 8.0
		if bay == 1 or bay == 3:
			_wq("door", Vector3(-hx, 0, hz), Vector2(1, 0), Vector3(0, 0, 1), u, u + 8.0, 0.0, 4.3)
			_wq("up", Vector3(-hx, 0, hz), Vector2(1, 0), Vector3(0, 0, 1), u, u + 8.0, 4.3, wall_h)
			_g.box("trim", Vector3(-hx + u + 4.0, 4.45, hz + 0.12), Vector3(8.3, 0.3, 0.3))
			_g.box("trim", Vector3(-hx + u + 0.1, 2.15, hz + 0.12), Vector3(0.3, 4.3, 0.3))
			_g.box("trim", Vector3(-hx + u + 7.9, 2.15, hz + 0.12), Vector3(0.3, 4.3, 0.3))
		else:
			_band("wall", Vector3(-hx + u, 0, hz), Vector3(-hx + u + 8.0, 0, hz), 0.0, wall_h)
			# Small high window strip.
			_g.quad("glass", Vector3(-hx + u + 1.6, 4.2, hz + 0.03), Vector3(-hx + u + 6.4, 4.2, hz + 0.03),
				Vector3(-hx + u + 6.4, 3.2, hz + 0.03), Vector3(-hx + u + 1.6, 3.2, hz + 0.03),
				Vector2(0, 0), Vector2(4.8, 0), Vector2(4.8, 1.0), Vector2(0, 1.0), Vector3(0, 0, 1))
			_g.box("trim", Vector3(-hx + u + 4.0, 4.3, hz + 0.06), Vector3(5.1, 0.2, 0.16))
	# Side and back walls.
	_band("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, wall_h)
	# Recessed window strips with frames on both long sides.
	for side in [-1.0, 1.0]:
		var sz: float = float(side) * (hz + 0.02)
		var nrm := Vector3(0, 0, float(side))
		_g.quad("glass", Vector3(-6.0, 6.2, sz), Vector3(6.0, 6.2, sz), Vector3(6.0, 5.0, sz), Vector3(-6.0, 5.0, sz),
			Vector2(0, 0), Vector2(12, 0), Vector2(12, 1.2), Vector2(0, 1.2), nrm)
		for m in 5:
			_g.box("trim", Vector3(-6.0 + float(m) * 3.0, 5.6, sz + float(side) * 0.05), Vector3(0.14, 1.3, 0.14))
	_gable_roof(hx, hz, wall_h, ridge, true, "roof", "wall", 0.5)
	# Ridge vents.
	for vx in [-12.0, -4.0, 4.0, 12.0]:
		_g.cylinder("trim", Vector3(vx, ridge - 0.2, 0.0), 0.55, 0.55, 1.3, 8, false)
		_g.cylinder("trim", Vector3(vx, ridge + 1.1, 0.0), 0.85, 0.1, 0.35, 8, false)
	# Office annex on the front-left corner.
	_g.box("wall", Vector3(-hx + 4.5, 3.0, hz + 3.0), Vector3(9.0, 6.0, 6.0), 0.0, "roof")
	_g.box("trim", Vector3(-hx + 4.5, 6.15, hz + 3.0), Vector3(9.4, 0.3, 6.4), 0.0, "trim")
	_g.quad("glass", Vector3(-hx + 2.0, 2.0, hz + 6.03), Vector3(-hx + 7.0, 2.0, hz + 6.03), Vector3(-hx + 7.0, 0.9, hz + 6.03), Vector3(-hx + 2.0, 0.9, hz + 6.03),
		Vector2(0, 0), Vector2(5, 0), Vector2(5, 1.1), Vector2(0, 1.1), Vector3(0, 0, 1))
	_g.quad("glass", Vector3(-hx + 2.0, 5.0, hz + 6.03), Vector3(-hx + 7.0, 5.0, hz + 6.03), Vector3(-hx + 7.0, 3.9, hz + 6.03), Vector3(-hx + 2.0, 3.9, hz + 6.03),
		Vector2(0, 0), Vector2(5, 0), Vector2(5, 1.1), Vector2(0, 1.1), Vector3(0, 0, 1))
	# Wall pipes and roof louvre.
	_g.cylinder("trim", Vector3(hx - 2.0, 0.0, hz + 0.3), 0.16, 0.16, 8.3, 6, false)
	_g.cylinder("trim", Vector3(hx - 2.6, 0.0, hz + 0.3), 0.12, 0.12, 8.3, 6, false)
	_g.sprite_quad("prop", Vector3(8.0, ridge - 1.2, hz + 0.02), 2.0, 1.0, Vector3(0, 0, 1))
	_col(0.0, total * 0.5, 0.0, hx * 2.0, total, hz * 2.0)
	_col(-hx + 4.5, 3.1, hz + 3.0, 9.0, 6.2, 6.0)
	return _finish()


func _factory(variant: int) -> Dictionary:
	var tag: String = "c" if variant % 2 == 0 else "d"
	var hx := 26.0
	var hz := 14.0
	var wall_h := 10.5
	var trim := WMat.fresh_material()
	_mats = {
		"wall": WMat.wall("corrugated"), "door": WMat.warehouse_band(tag, "door"),
		"trim": trim, "glass": WMat.glass_tile(5), "roof": WMat.roof_material(), "dark": WMat.dark(),
	}
	# Front wall with a central loading door and corner office.
	_band("wall", Vector3(-hx, 0, hz), Vector3(-6.0, 0, hz), 0.0, wall_h)
	_wq("door", Vector3(-hx, 0, hz), Vector2(1, 0), Vector3(0, 0, 1), hx - 6.0, hx + 2.0, 0.0, 5.2)
	_band("wall", Vector3(2.0, 0, hz), Vector3(hx, 0, hz), 0.0, wall_h)
	_g.box("trim", Vector3(6.0, 5.35, hz + 0.15), Vector3(8.4, 0.3, 0.3))
	_band("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, wall_h)
	# Clerestory window strip along both long walls.
	for side in [-1.0, 1.0]:
		var sz: float = float(side) * (hz + 0.02)
		_g.quad("glass", Vector3(-20.0, 8.6, sz), Vector3(20.0, 8.6, sz), Vector3(20.0, 7.2, sz), Vector3(-20.0, 7.2, sz),
			Vector2(0, 0), Vector2(40, 0), Vector2(40, 1.4), Vector2(0, 1.4), Vector3(0, 0, float(side)))
		for m in 11:
			_g.box("trim", Vector3(-20.0 + float(m) * 4.0, 7.9, sz + float(side) * 0.06), Vector3(0.16, 1.5, 0.16))
	# Sawtooth roof: four teeth, each with a sloped roof panel and a vertical
	# glass strip on its high side.
	_g.box("roof", Vector3(0.0, wall_h + 0.12, 0.0), Vector3(hx * 2.0, 0.24, hz * 2.0), 0.0, "roof")
	var tooth := 7.0
	for t in 4:
		var z0 := -hz + float(t) * tooth
		var z1 := z0 + tooth
		var y_low := wall_h + 0.2
		var y_high := wall_h + 2.6
		_g.quad("roof", Vector3(-hx, y_low, z0), Vector3(hx, y_low, z0), Vector3(hx, y_high, z1 - 1.0), Vector3(-hx, y_high, z1 - 1.0),
			Vector2(-hx, z0), Vector2(hx, z0), Vector2(hx, z1), Vector2(-hx, z1), Vector3.UP)
		_g.quad("glass", Vector3(-hx + 0.4, y_high, z1 - 1.0), Vector3(hx - 0.4, y_high, z1 - 1.0), Vector3(hx - 0.4, wall_h + 0.2, z1 - 1.0), Vector3(-hx + 0.4, wall_h + 0.2, z1 - 1.0),
			Vector2(0, -y_high), Vector2(hx * 2.0, -y_high), Vector2(hx * 2.0, -wall_h), Vector2(0, -wall_h), Vector3(0, 0, 1))
		# End caps of each tooth.
		for sxn in [-1.0, 1.0]:
			var x: float = float(sxn) * hx
			_g.tri("wall", Vector3(x, y_low, z0), Vector3(x, y_high, z1 - 1.0), Vector3(x, y_low, z1 - 1.0),
				Vector2(z0, -y_low), Vector2(z1, -y_high), Vector2(z1, -y_low), Vector3(float(sxn), 0, 0))
	# Two chimneys with bands and caps.
	for cxn in [-16.0, 18.0]:
		_g.cylinder("trim", Vector3(float(cxn), 0.0, -8.0), 1.6, 1.25, 25.0, 10, false)
		_g.cylinder("dark", Vector3(float(cxn), 16.0, -8.0), 1.42, 1.42, 0.5, 10, false)
		_g.cylinder("dark", Vector3(float(cxn), 23.0, -8.0), 1.3, 1.42, 0.6, 10, false)
	# Side office annex.
	_g.box("wall", Vector3(hx + 3.5, 3.4, 3.0), Vector3(7.0, 6.8, 9.0), 0.0, "roof")
	_g.box("trim", Vector3(hx + 3.5, 6.95, 3.0), Vector3(7.4, 0.3, 9.4), 0.0, "trim")
	_col(0.0, 14.0, 0.0, hx * 2.0, 28.0, hz * 2.0)
	_col(hx + 3.5, 3.5, 3.0, 7.0, 7.0, 9.0)
	return _finish()


func _silo_bank(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	_mats = {"wall": WMat.wall("corrugated"), "trim": trim, "roof": WMat.roof_material(), "dark": WMat.dark()}
	for k in 3:
		var sx := -10.0 + float(k) * 10.0
		_g.cylinder("trim", Vector3(sx, 0.0, 0.0), 5.0, 5.0, 22.0, 14, false)
		_g.cylinder("trim", Vector3(sx, 22.0, 0.0), 5.0, 0.3, 4.2, 14, false)
		_g.cylinder("dark", Vector3(sx, 21.6, 0.0), 5.12, 5.12, 0.4, 14, false)
		_g.cylinder("dark", Vector3(sx, 9.0, 0.0), 5.1, 5.1, 0.35, 14, false)
		# Ladder rails.
		_g.box("trim", Vector3(sx - 0.25, 11.0, 5.08), Vector3(0.07, 22.0, 0.07))
		_g.box("trim", Vector3(sx + 0.25, 11.0, 5.08), Vector3(0.07, 22.0, 0.07))
	# Catwalk ring around the silos.
	for k in 14:
		var a0 := TAU * float(k) / 14.0
		var a1 := TAU * float(k + 1) / 14.0
		var p0 := Vector3(cos(a0) * 5.8, 19.0, sin(a0) * 5.8)
		var p1 := Vector3(cos(a1) * 5.8, 19.0, sin(a1) * 5.8)
		_g.quad("trim", p0 + Vector3(0, 0, -0.4), p0 + Vector3(0, 0, 0.4), p1 + Vector3(0, 0, 0.4), p1 + Vector3(0, 0, -0.4),
			Vector2(0, 0), Vector2(0.8, 0), Vector2(0.8, 1), Vector2(0, 1), Vector3.UP)
	# Head house and sloped conveyor bridge.
	_g.box("wall", Vector3(23.0, 6.0, -4.0), Vector3(6.0, 12.0, 6.0), 0.0, "roof")
	_g.quad("trim", Vector3(4.0, 21.0, -1.0), Vector3(20.5, 14.5, -1.0), Vector3(20.5, 14.5, 1.0), Vector3(4.0, 21.0, 1.0),
		Vector2(0, 0), Vector2(18, 0), Vector2(18, 2), Vector2(0, 2), Vector3.UP)
	_col(-2.0, 13.0, 0.0, 38.0, 26.0, 12.0)
	_col(23.0, 6.0, -4.0, 6.0, 12.0, 6.0)
	return _finish()


func _tank_farm(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	_mats = {"trim": trim, "roof": WMat.roof_material(), "dark": WMat.dark(), "wall": WMat.wall("corrugated")}
	for sx in [-8.0, 8.0]:
		_g.cylinder("trim", Vector3(float(sx), 0.0, 0.0), 6.5, 6.5, 10.5, 16, false)
		_g.cylinder("roof", Vector3(float(sx), 10.5, 0.0), 6.8, 0.4, 1.4, 16, false)
		_g.cylinder("dark", Vector3(float(sx), 10.1, 0.0), 6.62, 6.62, 0.4, 16, false)
		_g.box("trim", Vector3(float(sx) - 0.3, 5.4, 6.6), Vector3(0.08, 10.6, 0.08))
		_g.box("trim", Vector3(float(sx) + 0.3, 5.4, 6.6), Vector3(0.08, 10.6, 0.08))
	_g.box("wall", Vector3(-15.0, 1.6, 3.0), Vector3(4.0, 3.2, 5.0), 0.0, "roof")
	_col(0.0, 6.0, 0.0, 31.0, 12.0, 14.0)
	return _finish()


func _industrial_office(variant: int) -> Dictionary:
	var hx := 11.0
	var hz := 8.0
	var ground := 4.2
	var fh := 3.4
	var floors := 3
	var top_y := ground + float(floors) * fh
	var total := top_y + 1.2
	var trim := WMat.fresh_material()
	_mats = {
		"wall": WMat.wall("brick"), "glass": WMat.glass_tile(3), "trim": trim,
		"roof": WMat.roof_material(), "accent": WMat.concrete_band("a", "entry"),
		"prop": WMat.sprite("ac_unit"), "dark": WMat.dark(),
	}
	_band("accent", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, ground)
	_g.box("trim", Vector3(0.0, 3.5, hz + 0.9), Vector3(4.2, 0.24, 1.8), 0.0, "trim")
	_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, ground, 2, 1.5, 1.5, 1.15, 0.24, "glass", "trim")
	_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, ground, 3, 1.5, 1.5, 1.15, 0.24, "glass", "trim")
	_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, ground, 2, 1.5, 1.5, 1.15, 0.24, "glass", "trim")
	for f in floors:
		var fy := ground + float(f) * fh
		_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), fy, fy + fh, 4, 1.6, 1.55, 0.9, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), fy, fy + fh, 2, 1.6, 1.55, 0.9, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), fy, fy + fh, 4, 1.6, 1.55, 0.9, 0.24, "glass", "trim")
		_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), fy, fy + fh, 2, 1.6, 1.55, 0.9, 0.24, "glass", "trim")
		_cornice(hx, hz, fy + fh - 0.1, 0.22, 0.22, "trim")
	_g.box("roof", Vector3(0.0, top_y + 0.15, 0.0), Vector3(hx * 2.0 - 0.2, 0.3, hz * 2.0 - 0.2), 0.0, "roof")
	_parapet(hx, hz, top_y + 0.3, 0.8, 0.32, "wall", "trim")
	_roof_ac(Vector3(4.0, top_y + 0.3, 2.0), 0.0, "prop", "trim", 2.2, 1.3, 1.6)
	_col(0.0, total * 0.5, 0.0, hx * 2.0, total, hz * 2.0)
	return _finish()


func _adobe_house(variant: int, storeys: int) -> Dictionary:
	var tag: String = ["a", "b", "c", "d"][posmod(variant, 4)]
	var hx := 7.0
	var hz := 5.5
	var ground := 3.5
	var upper := 3.1
	var top_y := ground + (float(storeys - 1) * upper)
	var total := top_y + 1.2
	var wood := WMat.wood_material()
	_mats = {
		"wall": WMat.wall("adobe"), "glass": WMat.glass_tile(4), "trim": wood,
		"accent": WMat.adobe_band(tag, "door"), "roof": WMat.tinted("roof_mud", "adobe", Color(0.78, 0.66, 0.48), 0.7),
		"dark": WMat.dark(), "prop": WMat.sprite("roof_hatch"), "pot": WMat.tinted("terracotta", "concrete", Color(0.74, 0.42, 0.28), 1.6),
	}
	# Ground floor: cropped adobe door band on the front, timber awning.
	_band("accent", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, ground)
	_g.box("trim", Vector3(0.0, 2.85, hz + 0.55), Vector3(4.2, 0.14, 1.1))
	for sx in [-1.9, 1.9]:
		_g.box("trim", Vector3(float(sx), 1.4, hz + 1.05), Vector3(0.14, 2.8, 0.14))
	_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, ground, 1, 1.1, 1.3, 1.3, 0.3, "glass", "trim")
	_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, ground, 2, 1.1, 1.3, 1.3, 0.3, "glass", "trim")
	_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, ground, 1, 1.1, 1.3, 1.3, 0.3, "glass", "trim")
	if storeys > 1:
		var fy := ground
		var fy2 := ground + upper
		_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), fy, fy2, 3, 1.2, 1.35, 1.1, 0.3, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), fy, fy2, 1, 1.2, 1.35, 1.1, 0.3, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), fy, fy2, 2, 1.2, 1.35, 1.1, 0.3, "glass", "trim")
		_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), fy, fy2, 1, 1.2, 1.35, 1.1, 0.3, "glass", "trim")
		_g.box("trim", Vector3(-3.6, fy + 0.1, hz + 0.7), Vector3(3.4, 0.18, 1.4), 0.0, "trim")
		_g.box("trim", Vector3(-3.6, fy + 1.0, hz + 1.36), Vector3(3.4, 0.07, 0.07))
		for r in 6:
			_g.box("trim", Vector3(-5.1 + float(r) * 0.6, fy + 0.55, hz + 1.36), Vector3(0.06, 0.9, 0.06))
	# Roof: deck, low parapet and protruding timber beams.
	_g.box("roof", Vector3(0.0, top_y + 0.15, 0.0), Vector3(hx * 2.0 - 0.2, 0.3, hz * 2.0 - 0.2), 0.0, "roof")
	_parapet(hx, hz, top_y + 0.3, 0.65, 0.42, "wall", "trim")
	for k in 6:
		var x := -hx + 1.0 + float(k) * (hx * 2.0 - 2.0) / 5.0
		_g.box("trim", Vector3(x, top_y - 0.08, hz + 0.35), Vector3(0.16, 0.18, 1.5))
		_g.box("trim", Vector3(x, top_y - 0.08, -hz - 0.35), Vector3(0.16, 0.18, 1.5))
	# Roof pots and hatch.
	for k in 3:
		_g.cylinder("pot", Vector3(2.0 + float(k) * 1.3, top_y + 0.3, -2.5), 0.32, 0.24, 0.7, 8, true)
	_g.sprite_quad("prop", Vector3(4.6, top_y + 0.9, 2.6), 1.6, 1.3, Vector3(0, 0, 1))
	_g.box("trim", Vector3(4.6, top_y + 0.55, 2.3), Vector3(1.7, 0.5, 1.3), 0.0, "roof")
	_col(0.0, total * 0.5, 0.0, hx * 2.0, total, hz * 2.0)
	return _finish()


func _ruin(variant: int) -> Dictionary:
	var stone := WMat.tinted("stone_sand", "concrete", Color(0.86, 0.78, 0.62), 1.1)
	var adobe := WMat.wall("adobe")
	_mats = {"trim": stone, "wall": adobe, "roof": WMat.roof_material(), "dark": WMat.dark()}
	match posmod(variant, 3):
		0:
			# Arched gate between two pillars with flanking broken walls.
			for sx in [-2.6, 2.6]:
				_g.box("trim", Vector3(float(sx), 3.2, 0.0), Vector3(1.9, 6.4, 1.9))
				_g.box("trim", Vector3(float(sx), 6.6, 0.0), Vector3(2.3, 0.4, 2.3))
			_g.box("trim", Vector3(0.0, 7.0, 0.0), Vector3(7.4, 1.2, 1.9))
			_g.box("trim", Vector3(-1.5, 6.3, 0.0), Vector3(1.2, 0.8, 1.9))
			_g.box("trim", Vector3(1.5, 6.3, 0.0), Vector3(1.2, 0.8, 1.9))
			_g.box("trim", Vector3(-8.5, 1.6, 0.0), Vector3(7.0, 3.2, 1.2))
			_g.box("trim", Vector3(-10.5, 2.6, 0.0), Vector3(2.2, 5.2, 1.2))
			_g.box("trim", Vector3(8.6, 1.2, 0.0), Vector3(6.4, 2.4, 1.2))
			_col(-2.6, 3.2, 0.0, 1.9, 6.4, 1.9)
			_col(2.6, 3.2, 0.0, 1.9, 6.4, 1.9)
			_col(-8.5, 1.6, 0.0, 7.0, 3.2, 1.2)
			_col(8.6, 1.2, 0.0, 6.4, 2.4, 1.2)
		1:
			# Broken wall with an empty window slot and fallen blocks.
			_g.box("trim", Vector3(-3.0, 2.2, 0.0), Vector3(7.0, 4.4, 1.1))
			_g.box("trim", Vector3(-6.8, 3.2, 0.0), Vector3(1.6, 6.4, 1.1))
			_g.box("trim", Vector3(3.6, 1.4, 0.0), Vector3(4.4, 2.8, 1.1))
			_g.box("trim", Vector3(0.7, 4.2, 0.0), Vector3(1.2, 0.9, 1.1))
			_g.box("trim", Vector3(0.7, 0.8, 0.0), Vector3(1.2, 1.6, 1.1))
			_g.box("trim", Vector3(5.2, 0.5, 1.6), Vector3(1.6, 1.0, 1.2), 0.4)
			_g.box("trim", Vector3(-1.5, 0.4, 2.0), Vector3(1.2, 0.8, 1.0), -0.3)
			_col(-3.0, 2.2, 0.0, 7.0, 4.4, 1.1)
			_col(-6.8, 3.2, 0.0, 1.6, 6.4, 1.1)
			_col(3.6, 1.4, 0.0, 4.4, 2.8, 1.1)
		_:
			# Citadel tower: stepped stone base, upper chamber, crenellations, stair.
			_g.box("trim", Vector3(0.0, 4.0, 0.0), Vector3(8.0, 8.0, 8.0), 0.0, "roof")
			_g.box("trim", Vector3(0.0, 8.9, 0.0), Vector3(8.6, 0.5, 8.6))
			_g.box("wall", Vector3(0.0, 10.6, 0.0), Vector3(5.6, 2.8, 5.6), 0.0, "roof")
			for sx in [-2.4, 0.0, 2.4]:
				_g.box("trim", Vector3(float(sx), 12.4, 2.5), Vector3(1.0, 0.9, 0.5))
				_g.box("trim", Vector3(float(sx), 12.4, -2.5), Vector3(1.0, 0.9, 0.5))
			for k in 5:
				_g.box("trim", Vector3(4.6, 0.25 + float(k) * 0.5, -0.5), Vector3(1.4, 0.5, 2.4))
			_g.quad("dark", Vector3(-0.9, 10.9, 2.83), Vector3(0.9, 10.9, 2.83), Vector3(0.9, 8.3, 2.83), Vector3(-0.9, 8.3, 2.83),
				Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3(0, 0, 1))
			_col(0.0, 4.1, 0.0, 8.2, 8.2, 8.2)
			_col(0.0, 10.6, 0.0, 5.6, 2.8, 5.6)
	return _finish()


func _quarry_hopper(variant: int) -> Dictionary:
	var steel := WMat.crane_material()
	var wood := WMat.wood_material()
	_mats = {"steel": steel, "trim": wood, "wall": WMat.wall("corrugated"), "dark": WMat.dark(), "roof": WMat.roof_material()}
	for sx in [-3.2, 3.2]:
		for sz in [-3.2, 3.2]:
			_g.box("steel", Vector3(float(sx), 4.5, float(sz)), Vector3(0.45, 9.0, 0.45))
	_g.box("steel", Vector3(0.0, 2.2, -3.2), Vector3(6.8, 0.25, 0.25))
	_g.box("steel", Vector3(0.0, 2.2, 3.2), Vector3(6.8, 0.25, 0.25))
	_g.box("steel", Vector3(-3.2, 2.2, 0.0), Vector3(0.25, 0.25, 6.8))
	_g.cylinder("steel", Vector3(0.0, 6.4, 0.0), 1.3, 4.4, 4.0, 10, false, true)
	_g.cylinder("steel", Vector3(0.0, 4.4, 0.0), 4.4, 4.4, 0.35, 10, true)
	_g.cylinder("steel", Vector3(0.0, 3.6, 0.0), 1.1, 1.4, 0.9, 10, false)
	# Inclined conveyor up to the hopper and a small site office.
	_g.quad("steel", Vector3(6.0, 0.5, -0.8), Vector3(12.0, 5.2, -0.8), Vector3(12.0, 5.2, 0.8), Vector3(6.0, 0.5, 0.8),
		Vector2(0, 0), Vector2(7, 0), Vector2(7, 1.6), Vector2(0, 1.6), Vector3.UP)
	_g.box("wall", Vector3(12.0, 2.0, 5.0), Vector3(7.0, 4.0, 5.0), 0.0, "roof")
	_g.box("trim", Vector3(12.0, 4.1, 5.0), Vector3(7.4, 0.25, 5.4))
	_col(0.0, 3.2, 0.0, 8.0, 6.4, 8.0)
	_col(12.0, 2.0, 5.0, 7.0, 4.0, 5.0)
	return _finish()


func _dustbowl_shed(variant: int) -> Dictionary:
	var hx := 4.5
	var hz := 3.5
	var trim := WMat.wood_material()
	_mats = {"wall": WMat.wall("corrugated"), "trim": trim, "roof": WMat.roof_red(), "dark": WMat.dark()}
	_band("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, 3.4)
	_g.quad("dark", Vector3(-1.2, 2.6, hz + 0.03), Vector3(1.2, 2.6, hz + 0.03), Vector3(1.2, 0.0, hz + 0.03), Vector3(-1.2, 0.0, hz + 0.03),
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector3(0, 0, 1))
	_band("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, 3.4)
	_band("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, 3.4)
	_band("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, 3.4)
	# Mono-pitch roof and a timber front awning on posts.
	_g.quad("roof", Vector3(-hx - 0.6, 4.3, -hz - 0.5), Vector3(hx + 0.6, 4.3, -hz - 0.5), Vector3(hx + 0.6, 3.4, hz + 1.6), Vector3(-hx - 0.6, 3.4, hz + 1.6),
		Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz), Vector3.UP)
	for sx in [-hx + 0.3, hx - 0.3]:
		_g.box("trim", Vector3(float(sx), 1.6, hz + 1.4), Vector3(0.16, 3.2, 0.16))
	_g.cylinder("trim", Vector3(hx + 0.4, 0.0, -hz - 0.2), 0.12, 0.12, 4.5, 6, false)
	_col(0.0, 2.0, 0.0, hx * 2.0, 4.2, hz * 2.0)
	return _finish()


func _farmhouse(variant: int) -> Dictionary:
	var hx := 7.0
	var hz := 5.0
	var ground := 3.1
	var upper := 3.0
	var top_y := ground + upper
	var ridge := top_y + 3.2
	var trim := WMat.fresh_material()
	_mats = {
		"wall": WMat.wall("adobe"), "glass": WMat.glass_tile(2), "trim": trim,
		"roof": WMat.roof_red(), "wood": WMat.wood_material(), "dark": WMat.dark(),
	}
	for st in 2:
		var y0 := float(st) * upper
		var y1 := y0 + (ground if st == 0 else upper)
		if st == 0:
			# Ground front: door opening, recessed.
			_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), y0, y1, 3, 1.2, 1.4, 1.0, 0.26, "glass", "trim")
			_g.box("dark", Vector3(0.0, 1.25, hz + 0.05), Vector3(1.1, 2.3, 0.12))
			_g.box("trim", Vector3(0.0, 2.55, hz + 0.14), Vector3(1.6, 0.8, 0.2))
		else:
			_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), y0, y1, 3, 1.2, 1.3, 0.9, 0.26, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), y0, y1, 2, 1.2, 1.35, 0.95, 0.26, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), y0, y1, 3, 1.2, 1.35, 0.95, 0.26, "glass", "trim")
		_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), y0, y1, 2, 1.2, 1.35, 0.95, 0.26, "glass", "trim")
		_g.box("trim", Vector3(0.0, y1, hz + 0.06), Vector3(hx * 2.0 + 0.2, 0.18, 0.2))
	# Porch slab, posts and porch roof.
	_g.box("trim", Vector3(0.0, 0.22, hz + 1.2), Vector3(8.0, 0.3, 2.4))
	for sx in [-3.7, -1.2, 1.2, 3.7]:
		_g.box("wood", Vector3(float(sx), 1.65, hz + 2.25), Vector3(0.16, 2.7, 0.16))
	_g.box("roof", Vector3(0.0, 3.12, hz + 1.25), Vector3(8.4, 0.18, 2.6))
	_gable_roof(hx, hz, top_y, ridge, true, "roof", "wall", 0.5)
	_g.box("wall", Vector3(3.6, top_y + 2.0, -1.6), Vector3(0.9, 3.6, 0.9), 0.0, "trim")
	_col(0.0, (ridge) * 0.5, 0.0, hx * 2.0, ridge, hz * 2.0)
	return _finish()


func _barn(variant: int) -> Dictionary:
	var hx := 10.0
	var hz := 6.0
	var wall_h := 5.6
	var mid_y := 8.0
	var ridge := 10.2
	var trim := WMat.fresh_material()
	_mats = {
		"wall": WMat.barn_material(), "trim": trim, "wood": WMat.wood_material(),
		"roof": WMat.roof_red(), "dark": WMat.dark(), "glass": WMat.glass_tile(1),
	}
	_band("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, wall_h)
	# Double doors with X bracing.
	for sx in [-1.6, 1.6]:
		_g.box("dark", Vector3(float(sx), 2.15, hz + 0.06), Vector3(3.1, 4.3, 0.14))
	_g.box("trim", Vector3(0.0, 4.45, hz + 0.14), Vector3(6.8, 0.3, 0.24))
	for sx in [-3.4, 3.4]:
		_g.box("trim", Vector3(float(sx), 2.2, hz + 0.14), Vector3(0.3, 4.4, 0.24))
	_g.box("wood", Vector3(0.0, 3.0, hz + 0.16), Vector3(0.18, 5.6, 0.18), 0.62)
	_g.box("wood", Vector3(0.0, 3.0, hz + 0.16), Vector3(0.18, 5.6, 0.18), -0.62)
	_band("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, wall_h)
	# Gambrel roof: steep lower slopes, shallow upper slopes.
	var ez := hz + 0.5
	for side in [-1.0, 1.0]:
		var s: float = float(side)
		_g.quad("roof", Vector3(-hx - 0.5, wall_h, s * ez), Vector3(hx + 0.5, wall_h, s * ez), Vector3(hx + 0.5, mid_y, s * 4.2), Vector3(-hx - 0.5, mid_y, s * 4.2),
			Vector2(-hx, -ez), Vector2(hx, -ez), Vector2(hx, -4.2), Vector2(-hx, -4.2), Vector3.UP)
		_g.quad("roof", Vector3(-hx - 0.5, mid_y, s * 4.2), Vector3(hx + 0.5, mid_y, s * 4.2), Vector3(hx + 0.5, ridge, 0.0), Vector3(-hx - 0.5, ridge, 0.0),
			Vector2(-hx, -4.2), Vector2(hx, -4.2), Vector2(hx, 0.0), Vector2(-hx, 0.0), Vector3.UP)
	# Gable end walls follow the gambrel profile (fan of three triangles).
	for sxn in [-1.0, 1.0]:
		var x: float = float(sxn) * hx
		var nrm := Vector3(float(sxn), 0.0, 0.0)
		var zs := [-hz, -4.2, 0.0, 4.2, hz]
		var ys := [wall_h, mid_y, ridge, mid_y, wall_h]
		for k in 3:
			_g.tri("wall", Vector3(x, ys[0], zs[0]), Vector3(x, ys[k + 1], zs[k + 1]), Vector3(x, ys[k + 2], zs[k + 2]),
				Vector2(zs[0], -ys[0]), Vector2(zs[k + 1], -ys[k + 1]), Vector2(zs[k + 2], -ys[k + 2]), nrm)
	# Roof vent.
	_g.cylinder("trim", Vector3(0.0, ridge - 0.3, 0.0), 0.5, 0.5, 1.0, 8, false)
	_g.cylinder("trim", Vector3(0.0, ridge + 0.7, 0.0), 0.8, 0.1, 0.3, 8, false)
	_col(0.0, ridge * 0.5, 0.0, hx * 2.0, ridge, hz * 2.0)
	return _finish()


func _silo_small(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	_mats = {"trim": trim, "roof": WMat.roof_material(), "dark": WMat.dark()}
	_g.cylinder("trim", Vector3(0.0, 0.0, 0.0), 2.6, 2.6, 11.0, 12, false)
	_g.cylinder("roof", Vector3(0.0, 11.0, 0.0), 2.8, 0.2, 2.2, 12, false)
	_g.cylinder("dark", Vector3(0.0, 10.6, 0.0), 2.68, 2.68, 0.35, 12, false)
	_g.box("trim", Vector3(-0.22, 5.5, 2.66), Vector3(0.07, 11.0, 0.07))
	_g.box("trim", Vector3(0.22, 5.5, 2.66), Vector3(0.07, 11.0, 0.07))
	_col(0.0, 6.0, 0.0, 5.6, 12.0, 5.6)
	return _finish()


func _water_tower(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	_mats = {"trim": trim, "roof": WMat.roof_material(), "wood": WMat.wood_material()}
	for sx in [-2.2, 2.2]:
		for sz in [-2.2, 2.2]:
			_g.box("trim", Vector3(float(sx), 5.5, float(sz)), Vector3(0.3, 11.0, 0.3))
	for k in 2:
		var y := 3.0 + float(k) * 4.0
		_g.box("trim", Vector3(0.0, y, 2.2), Vector3(4.4, 0.16, 0.16))
		_g.box("trim", Vector3(0.0, y, -2.2), Vector3(4.4, 0.16, 0.16))
		_g.box("trim", Vector3(2.2, y, 0.0), Vector3(0.16, 0.16, 4.4))
		_g.box("trim", Vector3(-2.2, y, 0.0), Vector3(0.16, 0.16, 4.4))
	_g.cylinder("wood", Vector3(0.0, 11.0, 0.0), 3.3, 3.3, 4.0, 14, false)
	_g.cylinder("dark", Vector3(0.0, 13.6, 0.0), 3.36, 3.36, 0.3, 14, false)
	_g.cylinder("roof", Vector3(0.0, 15.0, 0.0), 3.6, 0.15, 1.6, 14, false)
	_g.box("trim", Vector3(0.0, 8.0, 3.2), Vector3(0.07, 12.0, 0.07))
	_col(0.0, 8.0, 0.0, 7.0, 16.0, 7.0)
	return _finish()


func _research_station(variant: int) -> Dictionary:
	var hx := 11.0
	var hz := 7.0
	var h := 5.0
	var trim := WMat.fresh_material()
	_mats = {"wall": WMat.wall("concrete"), "glass": WMat.glass_tile(3), "trim": trim, "roof": WMat.roof_material(), "dark": WMat.dark()}
	# Winged plan: main block plus a glass link and a side lab.
	_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, h, 3, 4.6, 2.2, 1.2, 0.3, "glass", "trim")
	_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, h, 1, 2.4, 1.8, 1.4, 0.28, "glass", "trim")
	_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, h, 3, 3.4, 2.0, 1.3, 0.3, "glass", "trim")
	_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, h, 1, 2.4, 1.8, 1.4, 0.28, "glass", "trim")
	_g.box("trim", Vector3(0.0, h + 0.15, 0.0), Vector3(hx * 2.0 + 0.6, 0.3, hz * 2.0 + 0.6), 0.0, "roof")
	_parapet(hx, hz, h + 0.3, 0.5, 0.3, "trim", "trim")
	_g.box("trim", Vector3(0.0, 3.2, hz + 1.0), Vector3(5.0, 0.24, 2.0), 0.0, "trim")
	for sx in [-2.2, 2.2]:
		_g.box("trim", Vector3(float(sx), 1.6, hz + 1.85), Vector3(0.18, 3.2, 0.18))
	# Side lab wing.
	_g.box("wall", Vector3(hx + 6.5, 2.2, 0.0), Vector3(7.0, 4.4, 8.0), 0.0, "roof")
	_g.quad("glass", Vector3(hx + 4.2, 2.8, 4.03), Vector3(hx + 9.0, 2.8, 4.03), Vector3(hx + 9.0, 1.4, 4.03), Vector3(hx + 4.2, 1.4, 4.03),
		Vector2(0, 0), Vector2(4.8, 0), Vector2(4.8, 1.4), Vector2(0, 1.4), Vector3(0, 0, 1))
	# Antenna mast and dish.
	_g.cylinder("trim", Vector3(-6.0, h + 0.3, -3.0), 0.14, 0.07, 9.0, 6, false)
	_g.box("trim", Vector3(-6.0, h + 5.0, -3.0), Vector3(1.6, 0.08, 0.08))
	_g.cylinder("trim", Vector3(6.0, h + 0.3, 2.0), 0.3, 0.3, 1.4, 8, false)
	_g.cylinder("trim", Vector3(6.0, h + 1.7, 2.0), 0.5, 2.2, 1.2, 12, true)
	_col(0.0, (h + 0.6) * 0.5, 0.0, hx * 2.0, h + 0.6, hz * 2.0)
	_col(hx + 6.5, 2.2, 0.0, 7.0, 4.4, 8.0)
	return _finish()


func _cabin_lodge(variant: int) -> Dictionary:
	var hx := 7.0
	var hz := 5.0
	var fh := 3.0
	var top_y := 6.0
	var ridge := top_y + 3.0
	var trim := WMat.fresh_material()
	_mats = {"wall": WMat.wall("adobe"), "glass": WMat.glass_tile(1), "trim": trim, "roof": WMat.roof_red(), "wood": WMat.wood_material(), "dark": WMat.dark()}
	for st in 2:
		var y0 := float(st) * fh
		var y1 := y0 + fh
		_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), y0, y1, 3, 1.3, 1.4, 0.9, 0.28, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), y0, y1, 2, 1.3, 1.4, 0.9, 0.28, "glass", "trim")
		_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), y0, y1, 3, 1.3, 1.4, 0.9, 0.28, "glass", "trim")
		_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), y0, y1, 2, 1.3, 1.4, 0.9, 0.28, "glass", "trim")
	_g.box("trim", Vector3(0.0, fh + 0.1, hz + 0.8), Vector3(8.0, 0.2, 1.6), 0.0, "trim")
	_g.box("trim", Vector3(0.0, fh + 1.05, hz + 1.55), Vector3(8.0, 0.08, 0.08))
	for r in 9:
		_g.box("wood", Vector3(-3.8 + float(r) * 0.95, fh + 0.6, hz + 1.55), Vector3(0.07, 0.85, 0.07))
	_gable_roof(hx, hz, top_y, ridge, true, "roof", "wall", 0.6)
	_g.box("wall", Vector3(3.2, top_y + 1.8, -1.2), Vector3(0.8, 3.0, 0.8), 0.0, "trim")
	_col(0.0, ridge * 0.5, 0.0, hx * 2.0, ridge, hz * 2.0)
	return _finish()


func _lookout_tower(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	var wood := WMat.wood_material()
	_mats = {"trim": trim, "wood": wood, "glass": WMat.glass_tile(5), "roof": WMat.roof_red(), "dark": WMat.dark()}
	_g.box("trim", Vector3(0.0, 1.0, 0.0), Vector3(5.0, 2.0, 5.0), 0.0, "trim")
	for sx in [-1.7, 1.7]:
		for sz in [-1.7, 1.7]:
			_g.box("wood", Vector3(float(sx), 8.0, float(sz)), Vector3(0.28, 12.0, 0.28))
	_g.box("wood", Vector3(0.0, 6.0, 1.7), Vector3(3.6, 0.18, 0.18))
	_g.box("wood", Vector3(0.0, 6.0, -1.7), Vector3(3.6, 0.18, 0.18))
	_g.box("trim", Vector3(0.0, 14.1, 0.0), Vector3(6.2, 0.3, 6.2), 0.0, "trim")
	# Glass cab with trim mullions and a pyramid roof.
	_band("glass", Vector3(-2.6, 0, 2.6), Vector3(2.6, 0, 2.6), 14.3, 17.0)
	_band("glass", Vector3(2.6, 0, 2.6), Vector3(2.6, 0, -2.6), 14.3, 17.0)
	_band("glass", Vector3(2.6, 0, -2.6), Vector3(-2.6, 0, -2.6), 14.3, 17.0)
	_band("glass", Vector3(-2.6, 0, -2.6), Vector3(-2.6, 0, 2.6), 14.3, 17.0)
	for sx in [-2.6, 0.0, 2.6]:
		for sz in [-2.6, 2.6]:
			_g.box("trim", Vector3(float(sx), 15.65, float(sz)), Vector3(0.2, 2.7, 0.2))
	for sz in [-2.6, 0.0, 2.6]:
		for sx in [-2.6, 2.6]:
			_g.box("trim", Vector3(float(sx), 15.65, float(sz)), Vector3(0.2, 2.7, 0.2))
	_g.cylinder("roof", Vector3(0.0, 17.1, 0.0), 4.0, 0.15, 1.8, 4, false)
	_g.cylinder("trim", Vector3(0.0, 18.8, 0.0), 0.07, 0.05, 3.2, 6, false)
	_col(0.0, 9.5, 0.0, 5.6, 19.0, 5.6)
	return _finish()


func _hangar(variant: int) -> Dictionary:
	var big: bool = posmod(variant, 2) == 0
	var hx := 18.0 if big else 13.0
	var hz := 15.0 if big else 11.0
	var wall_h := 7.6
	var rise := 6.6 if big else 5.2
	var total := wall_h + rise + 0.4
	var trim := WMat.fresh_material()
	_mats = {"wall": WMat.wall("corrugated"), "trim": trim, "glass": WMat.glass_tile(2), "door": WMat.tinted("hangar_door", "corrugated", Color(0.62, 0.66, 0.70)), "roof": WMat.roof_material(), "dark": WMat.dark()}
	# Walls.
	_band("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, wall_h)
	_band("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, wall_h)
	_band("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, wall_h)
	# Arched roof: 8 ribbed segments along the depth, facing up/outward.
	var segs := 8
	for k in segs:
		var a0 := PI * float(k) / float(segs)
		var a1 := PI * float(k + 1) / float(segs)
		var x0 := -cos(a0) * hx
		var y0 := wall_h + sin(a0) * rise
		var x1 := -cos(a1) * hx
		var y1 := wall_h + sin(a1) * rise
		var nrm := Vector3((x0 + x1) * 0.5 / hx, 0.6, 0.0).normalized()
		_g.quad("roof", Vector3(x0, y0, -hz), Vector3(x1, y1, -hz), Vector3(x1, y1, hz), Vector3(x0, y0, hz),
			Vector2(-hz, 0), Vector2(-hz, 6), Vector2(hz, 6), Vector2(hz, 0), nrm)
		_g.box("trim", Vector3(x0, y0, 0.0), Vector3(0.2, 0.2, hz * 2.0 + 0.6))
		# Arch end wall wedges.
		for szn in [-1.0, 1.0]:
			var z: float = float(szn) * hz
			_g.tri("wall", Vector3(-hx, wall_h, z), Vector3(x0, y0, z), Vector3(x1, y1, z), Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), Vector3(0, 0, float(szn)))
			_g.tri("wall", Vector3(x0, wall_h, z), Vector3(x1, wall_h, z), Vector3(x1, y1, z), Vector2(0, 0), Vector2(0, 0), Vector2(0, 0), Vector3(0, 0, float(szn)))
	_g.box("trim", Vector3(0.0, wall_h + rise, 0.0), Vector3(0.5, 0.22, hz * 2.0 + 0.6))
	# Ribbed sliding doors on the front.
	var dw := hx * 1.15
	var dh := wall_h - 0.6
	_g.box("door", Vector3(0.0, dh * 0.5, hz + 0.12), Vector3(dw, dh, 0.2))
	for r in 7:
		_g.box("trim", Vector3(-dw * 0.5 + float(r) * dw / 6.0, dh * 0.5, hz + 0.25), Vector3(0.16, dh, 0.12))
	_g.box("trim", Vector3(0.0, dh + 0.25, hz + 0.2), Vector3(dw + 0.5, 0.4, 0.4))
	# Small office window strip on one side.
	_g.quad("glass", Vector3(hx + 0.03, 5.0, -4.0), Vector3(hx + 0.03, 5.0, 4.0), Vector3(hx + 0.03, 3.6, 4.0), Vector3(hx + 0.03, 3.6, -4.0),
		Vector2(0, 0), Vector2(8, 0), Vector2(8, 1.4), Vector2(0, 1.4), Vector3(1, 0, 0))
	_col(0.0, total * 0.5, 0.0, hx * 2.0, total, hz * 2.0)
	return _finish()


func _control_tower(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	_mats = {"trim": trim, "glass": WMat.glass_tile(3), "roof": WMat.roof_material(), "dark": WMat.dark(), "wall": WMat.wall("brick")}
	_g.box("wall", Vector3(0.0, 3.5, 0.0), Vector3(7.5, 7.0, 7.5), 0.0, "trim")
	_g.box("trim", Vector3(0.0, 7.15, 0.0), Vector3(8.2, 0.35, 8.2))
	_g.cylinder("trim", Vector3(0.0, 7.3, 0.0), 2.5, 2.1, 17.0, 12, false)
	_g.cylinder("trim", Vector3(0.0, 24.0, 0.0), 5.0, 5.0, 0.5, 16, true)
	_g.cylinder("glass", Vector3(0.0, 24.5, 0.0), 4.4, 4.4, 3.3, 12, false)
	for k in 8:
		var a := TAU * float(k) / 8.0
		_g.box("trim", Vector3(cos(a) * 4.45, 26.15, sin(a) * 4.45), Vector3(0.2, 3.3, 0.2))
	_g.cylinder("trim", Vector3(0.0, 27.8, 0.0), 5.2, 5.2, 0.35, 16, false)
	_g.cylinder("roof", Vector3(0.0, 28.15, 0.0), 5.4, 0.3, 1.9, 16, false)
	_g.cylinder("trim", Vector3(0.0, 30.0, 0.0), 0.1, 0.05, 4.0, 6, false)
	_g.box("dark", Vector3(0.0, 1.4, 3.78), Vector3(1.4, 2.8, 0.12))
	_col(0.0, 15.5, 0.0, 8.2, 31.0, 8.2)
	return _finish()


func _barracks(variant: int) -> Dictionary:
	var hx := 9.0
	var hz := 4.5
	var wall_h := 3.6
	var ridge := 5.6
	var trim := WMat.fresh_material()
	_mats = {"wall": WMat.wall("adobe"), "glass": WMat.glass_tile(4), "trim": trim, "roof": WMat.roof_material(), "dark": WMat.dark()}
	_wall_windows("wall", Vector3(-hx, 0, hz), Vector3(hx, 0, hz), 0.0, wall_h, 4, 1.3, 1.3, 1.0, 0.26, "glass", "trim")
	_g.box("dark", Vector3(0.0, 1.15, hz + 0.06), Vector3(1.2, 2.3, 0.14))
	_g.box("trim", Vector3(0.0, 2.6, hz + 0.85), Vector3(2.4, 0.16, 1.7))
	for sx in [-1.05, 1.05]:
		_g.box("trim", Vector3(float(sx), 1.3, hz + 1.6), Vector3(0.14, 2.6, 0.14))
	_wall_windows("wall", Vector3(hx, 0, hz), Vector3(hx, 0, -hz), 0.0, wall_h, 1, 1.2, 1.3, 1.1, 0.26, "glass", "trim")
	_wall_windows("wall", Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), 0.0, wall_h, 4, 1.3, 1.3, 1.1, 0.26, "glass", "trim")
	_wall_windows("wall", Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), 0.0, wall_h, 1, 1.2, 1.3, 1.1, 0.26, "glass", "trim")
	_gable_roof(hx, hz, wall_h, ridge, true, "roof", "wall", 0.5)
	_col(0.0, ridge * 0.5, 0.0, hx * 2.0, ridge, hz * 2.0)
	return _finish()


func _radar(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	_mats = {"trim": trim, "wall": WMat.wall("concrete"), "roof": WMat.roof_material(), "dark": WMat.dark()}
	_g.box("wall", Vector3(0.0, 1.5, 0.0), Vector3(6.0, 3.0, 6.0), 0.0, "roof")
	_g.cylinder("trim", Vector3(0.0, 3.0, 0.0), 1.2, 0.9, 3.2, 10, true)
	_g.cylinder("trim", Vector3(0.0, 6.2, 0.0), 0.7, 4.2, 1.7, 14, true)
	_g.cylinder("trim", Vector3(0.0, 7.9, 0.0), 0.07, 0.05, 2.6, 6, false)
	_col(0.0, 2.6, 0.0, 6.4, 5.2, 6.4)
	return _finish()


func _stadium(variant: int) -> Dictionary:
	var rx := 66.0
	var rz := 48.0
	var material := WMat.fresh_material()
	_mats = {
		"trim": material, "roof": WMat.roof_material(), "pitch": WMat.tinted("pitch_grass", "adobe", Color(0.42, 0.68, 0.32), 0.8),
		"lamp": WMat.lamp_warm(), "dark": WMat.dark(),
	}
	var segs := 24
	# Pitch.
	_g.disc("pitch", Vector3(0, 0.25, 0), rx * 0.66, rz * 0.58, 28, 0.08)
	# Outer wall ring.
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		var a1 := TAU * float(k + 1) / float(segs)
		var p0 := Vector3(cos(a0) * rx, 0.0, sin(a0) * rz)
		var p1 := Vector3(cos(a1) * rx, 0.0, sin(a1) * rz)
		var nrm := Vector3(p0.x / (rx * rx), 0.0, p0.z / (rz * rz)).normalized()
		var mid_n := Vector3((p0.x + p1.x) * 0.5 / (rx * rx), 0.0, (p0.z + p1.z) * 0.5 / (rz * rz)).normalized()
		_g.quad("trim", Vector3(p0.x, 8.0, p0.z), Vector3(p1.x, 8.0, p1.z), Vector3(p1.x, 0.0, p1.z), Vector3(p0.x, 0.0, p0.z),
			Vector2(0, -8), Vector2(8, -8), Vector2(8, 0), Vector2(0, 0), mid_n)
		# Seating tiers stepping up and inward.
		for tier in 4:
			var f0 := 0.97 - float(tier) * 0.06
			var f1 := f0 - 0.06
			var h0 := 2.0 + float(tier) * 2.2
			var h1 := h0 + 2.2
			var q00 := Vector3(cos(a0) * rx * f0, h0, sin(a0) * rz * f0)
			var q01 := Vector3(cos(a1) * rx * f0, h0, sin(a1) * rz * f0)
			var q10 := Vector3(cos(a0) * rx * f1, h1, sin(a0) * rz * f1)
			var q11 := Vector3(cos(a1) * rx * f1, h1, sin(a1) * rz * f1)
			_g.quad("trim", q00, q01, q11, q10, Vector2(0, 0), Vector2(4, 0), Vector2(4, 2), Vector2(0, 2), Vector3.UP)
			# Riser facing the pitch.
			var rn := -mid_n
			_g.quad("trim", Vector3(q10.x, h1, q10.z), Vector3(q11.x, h1, q11.z), Vector3(q11.x, h0 + 0.6, q11.z), Vector3(q10.x, h0 + 0.6, q10.z),
				Vector2(0, 0), Vector2(4, 0), Vector2(4, 2), Vector2(0, 2), rn)
		# Canopy roof ring.
		var c0 := Vector3(cos(a0) * rx * 1.06, 16.5, sin(a0) * rz * 1.06)
		var c1 := Vector3(cos(a1) * rx * 1.06, 16.5, sin(a1) * rz * 1.06)
		var i0 := Vector3(cos(a0) * rx * 0.80, 19.0, sin(a0) * rz * 0.80)
		var i1 := Vector3(cos(a1) * rx * 0.80, 19.0, sin(a1) * rz * 0.80)
		_g.quad("roof", c0, c1, i1, i0, Vector2(0, 0), Vector2(8, 0), Vector2(8, 6), Vector2(0, 6), Vector3.UP)
		# Support column on every second segment.
		if k % 2 == 0:
			_g.box("trim", Vector3(cos(a0) * rx * 1.0, 10.6, sin(a0) * rz * 1.0), Vector3(0.8, 12.6, 0.8))
		_col(p0.x, 4.0, p0.z, 15.0, 8.0, 4.0)
	# Four floodlight masts.
	for k in 4:
		var a := PI * 0.25 + float(k) * PI * 0.5
		var mx := cos(a) * rx * 1.12
		var mz := sin(a) * rz * 1.12
		_g.cylinder("trim", Vector3(mx, 0.0, mz), 0.5, 0.3, 23.0, 8, false)
		_g.box("dark", Vector3(mx, 23.2, mz), Vector3(4.0, 1.7, 0.7))
		_g.box("lamp", Vector3(mx, 23.2, mz), Vector3(3.6, 1.3, 0.9))
	return _finish()


func _lighthouse(variant: int) -> Dictionary:
	var trim := WMat.fresh_material()
	var red := WMat.roof_red()
	_mats = {"trim": trim, "red": red, "glass": WMat.glass_tile(1), "roof": WMat.roof_red(), "dark": WMat.dark()}
	_g.cylinder("trim", Vector3(0.0, 0.0, 0.0), 4.6, 4.2, 5.0, 14, true)
	_g.cylinder("trim", Vector3(0.0, 5.0, 0.0), 3.6, 2.3, 18.0, 14, false)
	_g.cylinder("red", Vector3(0.0, 10.0, 0.0), 3.12, 2.86, 3.6, 14, false)
	_g.cylinder("red", Vector3(0.0, 17.0, 0.0), 2.62, 2.4, 3.6, 14, false)
	_g.cylinder("trim", Vector3(0.0, 23.0, 0.0), 3.3, 3.3, 0.4, 14, true)
	_g.cylinder("glass", Vector3(0.0, 23.4, 0.0), 2.0, 2.0, 2.6, 10, false)
	_g.cylinder("roof", Vector3(0.0, 26.0, 0.0), 2.5, 0.15, 1.6, 12, false)
	_g.box("dark", Vector3(0.0, 1.3, 4.25), Vector3(1.2, 2.6, 0.2))
	_col(0.0, 13.0, 0.0, 9.0, 26.0, 9.0)
	return _finish()


func _pier(variant: int) -> Dictionary:
	var length: float = 60.0
	var trim := WMat.fresh_material()
	var wood := WMat.wood_material()
	_mats = {"trim": trim, "wood": wood, "dark": WMat.dark()}
	# Deck top is at local y = 0.
	_g.box("trim", Vector3(0.0, -0.28, 0.0), Vector3(10.0, 0.55, length), 0.0, "wood")
	for k in 9:
		var z := -length * 0.5 + 2.0 + float(k) * (length - 4.0) / 8.0
		for sx in [-4.3, 4.3]:
			# Pilings stop at the water line (deck base is 1.6 m above water),
			# so the planar water mirror never reflects submerged geometry.
			_g.cylinder("trim", Vector3(float(sx), -1.6, z), 0.48, 0.48, 1.6, 8, false)
	_g.box("trim", Vector3(0.0, -1.0, -length * 0.5 + 0.4), Vector3(10.4, 0.5, 0.8))
	for k in 6:
		var z2 := -length * 0.5 + 4.0 + float(k) * (length - 8.0) / 5.0
		for sx in [-4.7, 4.7]:
			_g.cylinder("dark", Vector3(float(sx), 0.0, z2), 0.3, 0.3, 0.8, 8, true)
	_col(0.0, -0.25, 0.0, 10.0, 0.6, length)
	return _finish()


func _crane(variant: int) -> Dictionary:
	var yellow := WMat.crane_material()
	_mats = {"steel": yellow, "trim": WMat.dark(), "wall": WMat.fresh_material()}
	for sx in [-5.0, 5.0]:
		for sz in [-3.6, 3.6]:
			_g.box("steel", Vector3(float(sx), 6.2, float(sz)), Vector3(0.65, 12.4, 0.65))
	_g.box("steel", Vector3(0.0, 4.8, 3.6), Vector3(10.0, 0.4, 0.4))
	_g.box("steel", Vector3(0.0, 4.8, -3.6), Vector3(10.0, 0.4, 0.4))
	_g.box("steel", Vector3(-5.0, 4.8, 0.0), Vector3(0.4, 0.4, 7.2))
	_g.box("steel", Vector3(5.0, 4.8, 0.0), Vector3(0.4, 0.4, 7.2))
	_g.box("steel", Vector3(0.0, 12.6, 0.0), Vector3(11.0, 0.5, 8.0))
	_g.box("wall", Vector3(-2.5, 11.0, 1.6), Vector3(2.6, 2.6, 2.2))
	# Boom truss and hanging spreader.
	_g.box("steel", Vector3(6.0, 13.6, 0.0), Vector3(26.0, 0.7, 0.9))
	_g.box("steel", Vector3(6.0, 14.9, 0.0), Vector3(24.0, 0.35, 0.7))
	for k in 6:
		_g.box("steel", Vector3(-5.0 + float(k) * 4.2, 14.25, 0.0), Vector3(0.25, 1.3, 0.25))
	for k in 2:
		var zc := -0.8 + float(k) * 1.6
		_g.box("trim", Vector3(16.0, 10.0, zc), Vector3(0.1, 6.8, 0.1))
	_g.box("steel", Vector3(16.0, 6.4, 0.0), Vector3(3.0, 0.5, 2.4))
	_g.box("steel", Vector3(-4.5, 13.2, 0.0), Vector3(3.6, 1.2, 3.2))
	for sx in [-5.0, 5.0]:
		for sz in [-3.6, 3.6]:
			_col(float(sx), 6.2, float(sz), 1.2, 12.4, 1.2)
	return _finish()
