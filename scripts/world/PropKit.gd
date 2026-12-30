extends RefCounted
## Shared street and nature prop meshes, batched per chunk with MultiMesh.
## (Buildings live in BuildingKit; these are small roadside / scenery props.)

const WMat = preload("res://scripts/world/WorldMaterials.gd")
const Geo = preload("res://scripts/world/Geo.gd")

var _cache: Dictionary = {}


## Additive cone mesh for the fake volumetric street-lamp shafts.
## Apex at local y = 0 (lamp head), base 8 m below, UV.y 0 at the top.
func light_cone_mesh() -> ArrayMesh:
	if _cache.has("light_cone"):
		return _cache["light_cone"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var top_r := 0.22
	var bot_r := 2.8
	var h := 7.6
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var t0 := Vector3(cos(a0) * top_r, 0.0, sin(a0) * top_r)
		var t1 := Vector3(cos(a1) * top_r, 0.0, sin(a1) * top_r)
		var b0 := Vector3(cos(a0) * bot_r, -h, sin(a0) * bot_r)
		var b1 := Vector3(cos(a1) * bot_r, -h, sin(a1) * bot_r)
		var n0 := Vector3(cos(a0), 0.55, sin(a0)).normalized()
		var n1 := Vector3(cos(a1), 0.55, sin(a1)).normalized()
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
		st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
		st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
		st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
		st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
	st.generate_tangents()
	var m: ArrayMesh = st.commit()
	m.surface_set_material(0, WMat.light_cone_material())
	_cache["light_cone"] = m
	return m


## Displaced high-poly rock (~170 triangles, 12 x 7 grid) shaped with Perlin
## noise and shaded with the detailed triplanar rock PBR maps. This stands in
## for a scanned rock asset using the game's own generated textures.
func _rock_mesh() -> ArrayMesh:
	if _cache.has("rock_mesh"):
		return _cache["rock_mesh"]
	var noise := FastNoiseLite.new()
	noise.seed = 7331
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 1.35
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 3
	var rings := 7
	var segs := 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = []
	for j in rings + 1:
		var theta: float = lerpf(0.16, PI - 0.16, float(j) / float(rings))
		for i in segs + 1:
			var phi := TAU * float(i) / float(segs)
			var dir := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))
			var nv := noise.get_noise_3dv(dir * 1.65)
			var rad: float = 1.0 + nv * 0.34
			var p := Vector3(dir.x * rad * 1.18, (dir.y * 0.5 + 0.5) * (1.02 + nv * 0.22), dir.z * rad * 0.98)
			st.set_uv(Vector2(float(i) / float(segs), float(j) / float(rings)))
			st.add_vertex(p)
			pts.append(p)
		# Slight Perlin-only vertex count is tiny; normals come from geometry.
	var w := segs + 1
	for j in rings:
		for i in segs:
			var a: int = j * w + i
			var b: int = a + 1
			var c: int = a + w
			var d: int = c + 1
			st.add_index(a); st.add_index(c); st.add_index(b)
			st.add_index(b); st.add_index(c); st.add_index(d)
	st.generate_normals()
	var m: ArrayMesh = st.commit()
	m.surface_set_material(0, WMat.rock_scan())
	_cache["rock_mesh"] = m
	return m


func mesh(key: String) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	if key == "rock":
		return _rock_mesh()
	var g := Geo.new()
	var mats := {}
	match key:
		"tree_pine":
			mats = {"bark": WMat.flat("bark", Color(0.28, 0.20, 0.14), 0.95), "leaf": WMat.foliage("needles", Color(0.13, 0.29, 0.15), Color(0.42, 0.70, 0.30), 9.0)}
			g.cylinder("bark", Vector3.ZERO, 0.30, 0.20, 3.0, 6, false)
			g.cylinder("leaf", Vector3(0, 2.3, 0), 2.5, 0.05, 3.3, 7, false)
			g.cylinder("leaf", Vector3(0, 4.4, 0), 1.95, 0.05, 2.9, 7, false)
			g.cylinder("leaf", Vector3(0, 6.4, 0), 1.35, 0.05, 2.6, 7, false)
		"tree_round":
			mats = {"bark": WMat.flat("bark", Color(0.28, 0.20, 0.14), 0.95), "leaf": WMat.foliage("leaves", Color(0.22, 0.40, 0.17), Color(0.52, 0.80, 0.32), 7.2)}
			g.cylinder("bark", Vector3.ZERO, 0.32, 0.24, 3.0, 6, false)
			g.cylinder("leaf", Vector3(0, 2.5, 0), 1.25, 2.7, 2.0, 8, true)
			g.cylinder("leaf", Vector3(0, 4.5, 0), 2.7, 1.5, 1.8, 8, true)
			g.cylinder("leaf", Vector3(0, 6.3, 0), 1.5, 0.05, 0.9, 8, false)
		"cactus":
			mats = {"leaf": WMat.foliage("cactus_green", Color(0.22, 0.42, 0.22), Color(0.45, 0.70, 0.32), 3.5)}
			g.cylinder("leaf", Vector3.ZERO, 0.34, 0.28, 3.4, 7, true)
			g.cylinder("leaf", Vector3(-0.75, 1.0, 0), 0.17, 0.15, 1.5, 6, true)
			g.cylinder("leaf", Vector3(0.75, 1.4, 0), 0.17, 0.15, 1.3, 6, true)
			g.box("leaf", Vector3(-0.38, 1.0, 0), Vector3(0.75, 0.24, 0.24))
			g.box("leaf", Vector3(0.38, 1.4, 0), Vector3(0.75, 0.24, 0.24))
		"bush":
			mats = {"leaf": WMat.foliage("bush_green", Color(0.26, 0.38, 0.18), Color(0.50, 0.72, 0.30), 1.0)}
			g.cylinder("leaf", Vector3.ZERO, 0.95, 0.25, 0.95, 7, true)
		"streetlight":
			mats = {"post": WMat.flat("post", Color(0.22, 0.24, 0.27), 0.6, 0.5), "lamp": WMat.lamp_warm()}
			g.cylinder("post", Vector3.ZERO, 0.15, 0.09, 8.2, 6, false)
			g.box("post", Vector3(1.2, 8.15, 0.0), Vector3(2.4, 0.12, 0.12))
			g.box("post", Vector3(2.25, 8.02, 0.0), Vector3(0.95, 0.16, 0.42))
			g.box("lamp", Vector3(2.25, 7.92, 0.0), Vector3(0.72, 0.08, 0.30))
		"signal":
			mats = {"post": WMat.flat("post", Color(0.22, 0.24, 0.27), 0.6, 0.5), "red": WMat.signal_red(), "yel": WMat.signal_yellow(), "grn": WMat.signal_green()}
			g.cylinder("post", Vector3.ZERO, 0.13, 0.10, 6.0, 6, false)
			g.box("post", Vector3(1.8, 5.9, 0.0), Vector3(3.6, 0.12, 0.12))
			g.box("post", Vector3(3.2, 5.2, 0.0), Vector3(0.46, 1.3, 0.42))
			g.box("red", Vector3(3.2, 5.62, 0.22), Vector3(0.24, 0.24, 0.06))
			g.box("yel", Vector3(3.2, 5.20, 0.22), Vector3(0.24, 0.24, 0.06))
			g.box("grn", Vector3(3.2, 4.78, 0.22), Vector3(0.24, 0.24, 0.06))
		"ramp":
			mats = {"deck": WMat.wood_material(), "trim": WMat.flat("ramp_trim", Color(0.30, 0.31, 0.34), 0.6, 0.5)}
			var hw := 2.6
			var z_lo := -4.5
			var z_hi := 3.5
			var h := 1.8
			# Sloped deck.
			g.quad("deck", Vector3(-hw, 0.06, z_lo), Vector3(hw, 0.06, z_lo), Vector3(hw, h, z_hi), Vector3(-hw, h, z_hi),
				Vector2(-hw, z_lo), Vector2(hw, z_lo), Vector2(hw, z_hi), Vector2(-hw, z_hi), Vector3.UP)
			# Side walls (triangles) and back plate.
			for side in [-1.0, 1.0]:
				var x: float = float(side) * hw
				g.tri("trim", Vector3(x, 0.0, z_lo), Vector3(x, 0.0, z_hi), Vector3(x, h, z_hi),
					Vector2(z_lo, 0), Vector2(z_hi, 0), Vector2(z_hi, -h), Vector3(float(side), 0, 0))
			g.quad("trim", Vector3(-hw, h, z_hi), Vector3(hw, h, z_hi), Vector3(hw, 0.0, z_hi), Vector3(-hw, 0.0, z_hi),
				Vector2(-hw, 0), Vector2(hw, 0), Vector2(hw, h), Vector2(-hw, h), Vector3(0, 0, 1))
			g.box("trim", Vector3(0.0, h * 0.5 - 0.1, 2.9), Vector3(hw * 2.0, 0.2, 0.2))
		"container":
			mats = {"body": WMat.instance_tint("corrugated"), "frame": WMat.flat("cont_frame", Color(0.25, 0.26, 0.28), 0.7, 0.4)}
			g.box("body", Vector3(0, 1.32, 0), Vector3(6.06, 2.6, 2.44), 0.0, "body")
			for sx in [-3.02, 3.02]:
				for sz in [-1.21, 1.21]:
					g.box("frame", Vector3(float(sx), 1.35, float(sz)), Vector3(0.16, 2.7, 0.16))
			for sy in [0.08, 2.62]:
				g.box("frame", Vector3(0.0, sy, 1.21), Vector3(6.06, 0.16, 0.16))
				g.box("frame", Vector3(0.0, sy, -1.21), Vector3(6.06, 0.16, 0.16))
				g.box("frame", Vector3(3.02, sy, 0.0), Vector3(0.16, 0.16, 2.44))
				g.box("frame", Vector3(-3.02, sy, 0.0), Vector3(0.16, 0.16, 2.44))
			# Corrugation ribs along the sides.
			for r in 7:
				g.box("frame", Vector3(-2.55 + float(r) * 0.85, 1.35, 1.23), Vector3(0.06, 2.3, 0.05))
				g.box("frame", Vector3(-2.55 + float(r) * 0.85, 1.35, -1.23), Vector3(0.06, 2.3, 0.05))
	var m := g.to_mesh(mats)
	_cache[key] = m
	return m
