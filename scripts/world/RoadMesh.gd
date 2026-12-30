extends RefCounted
## Extrudes smooth road ribbons per chunk: a raised crown, optional 0.15 m
## sidewalk with a beveled #6c7075 concrete kerb (a short vertical face plus a
## chamfer up to the sidewalk), bridge parapets and piers. Each cross-section
## uses its own material. A separate collision ribbon swaps the vertical kerb
## face for a gentle chamfer ramp so wheels roll over kerbs without snagging.

const C = preload("res://scripts/world/MapConfig.gd")
const Geo = preload("res://scripts/world/Geo.gd")
const WMat = preload("res://scripts/world/WorldMaterials.gd")

const PROFILES := {
	"highway": {"width": 18.0, "crown": 0.06, "sw": 0.0, "mat": "highway"},
	"avenue": {"width": 15.0, "crown": 0.07, "sw": 3.0, "mat": "cracked"},
	"street": {"width": 8.4, "crown": 0.05, "sw": 2.5, "mat": "cracked"},
	"brick": {"width": 9.0, "crown": 0.05, "sw": 2.5, "mat": "cracked"},
	"industrial": {"width": 7.5, "crown": 0.05, "sw": 0.0, "mat": "cracked"},
	"rural": {"width": 6.6, "crown": 0.05, "sw": 0.0, "mat": "cracked"},
	"dirt": {"width": 5.0, "crown": 0.04, "sw": 0.0, "mat": "gravel"},
	"runway": {"width": 45.0, "crown": 0.04, "sw": 0.0, "mat": "runway"},
	"taxiway": {"width": 15.0, "crown": 0.03, "sw": 0.0, "mat": "runway"},
	"switchback": {"width": 6.0, "crown": 0.05, "sw": 0.0, "mat": "cracked"},
	"ramp": {"width": 7.0, "crown": 0.04, "sw": 0.0, "mat": "cracked"},
}
const SIDEWALK_H := 0.15
const KERB_FACE_H := 0.09
const KERB_BEVEL_RUN := 0.10
const COLLISION_RAMP_RUN := 0.12


func _at(p: Vector2, right: Vector2, lat: float, y: float) -> Vector3:
	return Vector3(p.x + right.x * lat, y, p.y + right.y * lat)


func _pave_u(lat: float, hw: float, runway: bool) -> float:
	if runway:
		return lat
	return (lat + hw) / (2.0 * hw)


## Build the visual road mesh for one chunk. Returns null when the chunk has no road.
func build_chunk_roads(roadnet, c: Vector2i) -> ArrayMesh:
	var runs: Array = roadnet.chunk_runs.get(c, [])
	if runs.is_empty():
		return null
	var geo := Geo.new()
	for run in runs:
		var r: Dictionary = roadnet.routes[int(run.route)]
		_add_run(geo, r, int(run.i0), int(run.i1))
	if geo.is_empty():
		return null
	var mats := {}
	for key in geo.slots.keys():
		mats[key] = _slot_material(String(key))
	return geo.to_mesh(mats)


func _slot_material(key: String) -> Material:
	if key.begins_with("pave:"):
		var parts: PackedStringArray = key.split(":")
		var kind: String = parts[1] if parts.size() > 1 else "cracked"
		var width: float = float(parts[2]) if parts.size() > 2 else -1.0
		return WMat.road(kind, width)
	match key:
		"walk":
			return WMat.road("sidewalk")
		"kerb":
			return WMat.curb()
	return WMat.fresh_material()


func _add_run(geo: Geo, r: Dictionary, i0: int, i1: int) -> void:
	var prof: Dictionary = PROFILES.get(String(r.cls), PROFILES["rural"])
	var hw: float = float(prof.width) * 0.5
	var crown: float = float(prof.crown)
	var sw: float = float(prof.sw)
	var matname: String = String(prof.mat)
	var runway: bool = matname == "runway"
	var slot := "pave:%s:%.1f" % [matname, hw * 2.0]
	var count: int = int(r.count)
	var a0: int = maxi(i0 - 1, 0)
	var a1: int = mini(i1 + 1, count)
	var pts: PackedVector2Array = r.pts
	var ys: PackedFloat32Array = r.y
	var ds: PackedFloat32Array = r.dist
	var br: PackedByteArray = r.bridge
	var lats := [-hw, -hw * 0.5, 0.0, hw * 0.5, hw]
	var hs := [0.0, crown * 0.75, crown, crown * 0.75, 0.0]
	for i in range(a0, a1):
		var pa: Vector2 = pts[i]
		var pb: Vector2 = pts[i + 1]
		var dir := pb - pa
		if dir.length() < 0.001:
			continue
		dir = dir.normalized()
		var right := Vector2(-dir.y, dir.x)
		var ya: float = ys[i]
		var yb: float = ys[i + 1]
		var da: float = ds[i]
		var db: float = ds[i + 1]
		# Paved carriageway: 4 crown quads across.
		for k in 4:
			var la: float = lats[k]
			var lb: float = lats[k + 1]
			var ha: float = hs[k]
			var hb: float = hs[k + 1]
			geo.quad(slot,
				_at(pa, right, la, ya + ha), _at(pa, right, lb, ya + hb),
				_at(pb, right, lb, yb + hb), _at(pb, right, la, yb + ha),
				Vector2(_pave_u(la, hw, runway), da), Vector2(_pave_u(lb, hw, runway), da),
				Vector2(_pave_u(lb, hw, runway), db), Vector2(_pave_u(la, hw, runway), db), Vector3.UP)
		# Beveled concrete kerb and sidewalk top.
		if sw > 0.0:
			for side in [-1.0, 1.0]:
				var sg: float = float(side)
				var e_in: float = sg * hw
				var e_bev: float = sg * (hw + KERB_BEVEL_RUN)
				var e_out: float = sg * (hw + sw)
				var nrm := Vector3(-sg * right.x, 0.0, -sg * right.y)
				# Lower vertical kerb face.
				geo.quad("kerb",
					_at(pa, right, e_in, ya + KERB_FACE_H), _at(pb, right, e_in, yb + KERB_FACE_H),
					_at(pb, right, e_in, yb), _at(pa, right, e_in, ya),
					Vector2(da, 0.0), Vector2(db, 0.0), Vector2(db, KERB_FACE_H), Vector2(da, KERB_FACE_H), nrm)
				# Chamfer up to sidewalk level.
				var bevel_n := (nrm + Vector3.UP).normalized()
				geo.quad("kerb",
					_at(pa, right, e_in, ya + KERB_FACE_H), _at(pa, right, e_bev, ya + SIDEWALK_H),
					_at(pb, right, e_bev, yb + SIDEWALK_H), _at(pb, right, e_in, yb + KERB_FACE_H),
					Vector2(da, 0.0), Vector2(da, KERB_BEVEL_RUN), Vector2(db, KERB_BEVEL_RUN), Vector2(db, 0.0), bevel_n)
				# Sidewalk top.
				geo.quad("walk",
					_at(pa, right, e_bev, ya + SIDEWALK_H), _at(pa, right, e_out, ya + SIDEWALK_H),
					_at(pb, right, e_out, yb + SIDEWALK_H), _at(pb, right, e_bev, yb + SIDEWALK_H),
					Vector2(e_bev, da), Vector2(e_out, da), Vector2(e_out, db), Vector2(e_bev, db), Vector3.UP)
		# Bridge parapets and piers.
		if br[i] == 1 and br[i + 1] == 1:
			_bridge_segment(geo, hw, pa, pb, right, ya, yb, da, db)
			if (i - a0) % 7 == 3:
				var mid := (pa + pb) * 0.5
				var deck := (ya + yb) * 0.5 - 0.55
				var height: float = deck + 6.5
				if height > 1.0:
					geo.box("trim", Vector3(mid.x, deck - height * 0.5, mid.y), Vector3(3.2, height, 2.6))


## Collision ribbon for one chunk: carriageway crown, a chamfer kerb ramp where
## the visual kerb sits, sidewalk tops and bridge parapets. Markings and pads
## are visual only, so they never add collision edges.
func build_chunk_road_collision(roadnet, c: Vector2i) -> ArrayMesh:
	var runs: Array = roadnet.chunk_runs.get(c, [])
	if runs.is_empty():
		return null
	var geo := Geo.new()
	for run in runs:
		var r: Dictionary = roadnet.routes[int(run.route)]
		_add_collision_run(geo, r, int(run.i0), int(run.i1))
	if geo.is_empty():
		return null
	return geo.to_mesh({})


func _add_collision_run(geo: Geo, r: Dictionary, i0: int, i1: int) -> void:
	var prof: Dictionary = PROFILES.get(String(r.cls), PROFILES["rural"])
	var hw: float = float(prof.width) * 0.5
	var crown: float = float(prof.crown)
	var sw: float = float(prof.sw)
	var count: int = int(r.count)
	var a0: int = maxi(i0 - 1, 0)
	var a1: int = mini(i1 + 1, count)
	var pts: PackedVector2Array = r.pts
	var ys: PackedFloat32Array = r.y
	var br: PackedByteArray = r.bridge
	var lats := [-hw, -hw * 0.5, 0.0, hw * 0.5, hw]
	var hs := [0.0, crown * 0.75, crown, crown * 0.75, 0.0]
	for i in range(a0, a1):
		var pa: Vector2 = pts[i]
		var pb: Vector2 = pts[i + 1]
		var dir := pb - pa
		if dir.length() < 0.001:
			continue
		dir = dir.normalized()
		var right := Vector2(-dir.y, dir.x)
		var ya: float = ys[i]
		var yb: float = ys[i + 1]
		for k in 4:
			var la: float = lats[k]
			var lb: float = lats[k + 1]
			var ha: float = hs[k]
			var hb: float = hs[k + 1]
			geo.quad("col",
				_at(pa, right, la, ya + ha), _at(pa, right, lb, ya + hb),
				_at(pb, right, lb, yb + hb), _at(pb, right, la, yb + ha),
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector3.UP)
		if sw > 0.0:
			for side in [-1.0, 1.0]:
				var sg: float = float(side)
				var e_in: float = sg * hw
				var e_ramp: float = sg * (hw + minf(COLLISION_RAMP_RUN, sw * 0.6))
				var e_out: float = sg * (hw + sw)
				var nrm := Vector3(-sg * right.x, 0.0, -sg * right.y)
				var ramp_n := (nrm * COLLISION_RAMP_RUN + Vector3.UP * SIDEWALK_H).normalized()
				geo.quad("col",
					_at(pa, right, e_in, ya), _at(pa, right, e_ramp, ya + SIDEWALK_H),
					_at(pb, right, e_ramp, yb + SIDEWALK_H), _at(pb, right, e_in, yb),
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, ramp_n)
				geo.quad("col",
					_at(pa, right, e_ramp, ya + SIDEWALK_H), _at(pa, right, e_out, ya + SIDEWALK_H),
					_at(pb, right, e_out, yb + SIDEWALK_H), _at(pb, right, e_ramp, yb + SIDEWALK_H),
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector3.UP)
		if br[i] == 1 and br[i + 1] == 1:
			for side in [-1.0, 1.0]:
				var sg2: float = float(side)
				var e_p: float = sg2 * (hw + 0.05)
				var n_in := Vector3(-sg2 * right.x, 0.0, -sg2 * right.y)
				geo.quad("col",
					_at(pa, right, e_p, ya + 0.95), _at(pb, right, e_p, yb + 0.95),
					_at(pb, right, e_p, yb - 0.1), _at(pa, right, e_p, ya - 0.1),
					Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, n_in)


func _bridge_segment(geo: Geo, hw: float, pa: Vector2, pb: Vector2, right: Vector2, ya: float, yb: float, da: float, db: float) -> void:
	var bh := 0.95
	var drop := 1.0
	for side in [-1.0, 1.0]:
		var e_in: float = float(side) * (hw + 0.05)
		var e_out: float = float(side) * (hw + 0.50)
		var n_in := Vector3(-float(side) * right.x, 0.0, -float(side) * right.y)
		var n_out := -n_in
		# Inner face (faces the road).
		geo.quad("trim",
			_at(pa, right, e_in, ya + bh), _at(pb, right, e_in, yb + bh),
			_at(pb, right, e_in, yb - 0.1), _at(pa, right, e_in, ya - 0.1),
			Vector2(da, -(ya + bh)), Vector2(db, -(yb + bh)), Vector2(db, -(yb - 0.1)), Vector2(da, -(ya - 0.1)), n_in)
		# Top.
		geo.quad("trim",
			_at(pa, right, e_in, ya + bh), _at(pa, right, e_out, ya + bh),
			_at(pb, right, e_out, yb + bh), _at(pb, right, e_in, yb + bh),
			Vector2(e_in, da), Vector2(e_out, da), Vector2(e_out, db), Vector2(e_in, db), Vector3.UP)
		# Outer fascia face, hanging below the deck.
		geo.quad("trim",
			_at(pa, right, e_out, ya + bh), _at(pb, right, e_out, yb + bh),
			_at(pb, right, e_out, yb - drop), _at(pa, right, e_out, ya - drop),
			Vector2(da, -(ya + bh)), Vector2(db, -(yb + bh)), Vector2(db, -(yb - drop)), Vector2(da, -(ya - drop)), n_out)
