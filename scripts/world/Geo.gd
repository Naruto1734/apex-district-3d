extends RefCounted
## Small mesh accumulator for tiled, metre-mapped modular geometry.
##
## Every surface (slot) becomes one ArrayMesh surface with one dedicated
## material. UVs are written in metres: U along the wall, V = -height. A
## material's uv1_scale then picks the exact world size of one texture tile.

var slots: Dictionary = {}


func _s(slot: String) -> Dictionary:
	if not slots.has(slot):
		slots[slot] = {
			"v": PackedVector3Array(), "n": PackedVector3Array(),
			"uv": PackedVector2Array(), "idx": PackedInt32Array(),
		}
	return slots[slot]


func is_empty() -> bool:
	return slots.is_empty()


func triangle_count() -> int:
	var total := 0
	for s in slots.values():
		total += (s.idx as PackedInt32Array).size() / 3
	return total


## Add one quad. Winding is fixed so the surface faces `normal`.
func quad(slot: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2,
		normal: Vector3 = Vector3.ZERO) -> void:
	var n := normal
	if n.length_squared() < 0.0001:
		n = (b - a).cross(c - a)
	if n.length_squared() < 0.0001:
		return
	n = n.normalized()
	# Godot front faces are clockwise from outside: keep cross(b-a, c-a) opposite n.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tb := b
		b = d
		d = tb
		var tuv := uvb
		uvb = uvd
		uvd = tuv
	var s := _s(slot)
	var base: int = s.v.size()
	s.v.append(a)
	s.v.append(b)
	s.v.append(c)
	s.v.append(d)
	for i in 4:
		s.n.append(n)
	s.uv.append(uva)
	s.uv.append(uvb)
	s.uv.append(uvc)
	s.uv.append(uvd)
	s.idx.append(base)
	s.idx.append(base + 1)
	s.idx.append(base + 2)
	s.idx.append(base)
	s.idx.append(base + 2)
	s.idx.append(base + 3)


func tri(slot: String, a: Vector3, b: Vector3, c: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, normal: Vector3 = Vector3.ZERO) -> void:
	var n := normal
	if n.length_squared() < 0.0001:
		n = (b - a).cross(c - a)
	if n.length_squared() < 0.0001:
		return
	n = n.normalized()
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tb := b
		b = c
		c = tb
		var tuv := uvb
		uvb = uvc
		uvc = tuv
	var s := _s(slot)
	var base: int = s.v.size()
	s.v.append(a)
	s.v.append(b)
	s.v.append(c)
	for i in 3:
		s.n.append(n)
	s.uv.append(uva)
	s.uv.append(uvb)
	s.uv.append(uvc)
	s.idx.append(base)
	s.idx.append(base + 1)
	s.idx.append(base + 2)


## Vertical wall from a to b (X/Z used) between y0 and y1. UV U runs along the
## wall in metres and V = -height, so textures stay upright and never stretch.
## a -> b runs left to right as seen from OUTSIDE the wall. The outward normal
## is therefore Vector3(-dz, 0, dx).
func wall(slot: String, a: Vector3, b: Vector3, y0: float, y1: float,
		u_shift: float = 0.0, v_shift: float = 0.0) -> void:
	var dx := b.x - a.x
	var dz := b.z - a.z
	var length: float = sqrt(dx * dx + dz * dz)
	if length < 0.001:
		return
	var n := Vector3(-dz / length, 0.0, dx / length)
	var p0 := Vector3(a.x, y1, a.z)
	var p1 := Vector3(b.x, y1, b.z)
	var p2 := Vector3(b.x, y0, b.z)
	var p3 := Vector3(a.x, y0, a.z)
	quad(slot, p0, p1, p2, p3,
		Vector2(u_shift, -y1 + v_shift), Vector2(u_shift + length, -y1 + v_shift),
		Vector2(u_shift + length, -y0 + v_shift), Vector2(u_shift, -y0 + v_shift), n)


## Box with 4 side walls, a top and an optional bottom. UVs are in metres.
func box(slot: String, center: Vector3, size: Vector3, rot_y: float = 0.0,
		top_slot: String = "", bottom: bool = false, u_shift: float = 0.0) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var y0 := center.y - hy
	var y1 := center.y + hy
	var c := cos(rot_y)
	var s := sin(rot_y)
	var local := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var pts: Array = []
	for p in local:
		pts.append(Vector3(center.x + p.x * c + p.y * s, 0.0, center.z - p.x * s + p.y * c))
	# corners: 0 = NW (-x,-z), 1 = NE (+x,-z), 2 = SE (+x,+z), 3 = SW (-x,+z)
	# a -> b is left to right seen from outside for each side.
	var sides := [[3, 2], [2, 1], [1, 0], [0, 3]]
	for side in sides:
		var a: Vector3 = pts[side[0]]
		var b: Vector3 = pts[side[1]]
		var dx := b.x - a.x
		var dz := b.z - a.z
		var w: float = sqrt(dx * dx + dz * dz)
		if w < 0.001:
			continue
		var n := Vector3(-dz / w, 0.0, dx / w)
		quad(slot,
			Vector3(a.x, y1, a.z), Vector3(b.x, y1, b.z), Vector3(b.x, y0, b.z), Vector3(a.x, y0, a.z),
			Vector2(u_shift, -y1), Vector2(u_shift + w, -y1), Vector2(u_shift + w, -y0), Vector2(u_shift, -y0), n)
	if top_slot != "":
		var t0: Vector3 = pts[0]
		var t1: Vector3 = pts[1]
		var t2: Vector3 = pts[2]
		var t3: Vector3 = pts[3]
		quad(top_slot,
			Vector3(t0.x, y1, t0.z), Vector3(t1.x, y1, t1.z), Vector3(t2.x, y1, t2.z), Vector3(t3.x, y1, t3.z),
			Vector2(t0.x, t0.z), Vector2(t1.x, t1.z), Vector2(t2.x, t2.z), Vector2(t3.x, t3.z), Vector3.UP)
	if bottom:
		var b0: Vector3 = pts[0]
		var b1: Vector3 = pts[1]
		var b2: Vector3 = pts[2]
		var b3: Vector3 = pts[3]
		quad(slot,
			Vector3(b0.x, y0, b0.z), Vector3(b1.x, y0, b1.z), Vector3(b2.x, y0, b2.z), Vector3(b3.x, y0, b3.z),
			Vector2(b0.x, b0.z), Vector2(b1.x, b1.z), Vector2(b2.x, b2.z), Vector2(b3.x, b3.z), Vector3.DOWN)


## Vertical cylinder (or cone when r_top is small). UVs in metres.
func cylinder(slot: String, base: Vector3, r_bottom: float, r_top: float, height: float,
		segs: int = 10, cap_top: bool = true, cap_bottom: bool = false) -> void:
	var y0 := base.y
	var y1 := base.y + height
	var r_avg := maxf((r_bottom + r_top) * 0.5, 0.05)
	var prev_top := Vector3.ZERO
	var prev_bot := Vector3.ZERO
	var prev_u := 0.0
	for i in segs + 1:
		var ang := TAU * float(i) / float(segs)
		var dx := cos(ang)
		var dz := sin(ang)
		var top := Vector3(base.x + dx * r_top, y1, base.z + dz * r_top)
		var bot := Vector3(base.x + dx * r_bottom, y0, base.z + dz * r_bottom)
		var u := ang * r_avg
		if i > 0:
			var mid_ang := ang - PI / float(segs)
			var outward := Vector3(cos(mid_ang), 0.0, sin(mid_ang))
			quad(slot, prev_top, top, bot, prev_bot,
				Vector2(prev_u, -y1), Vector2(u, -y1), Vector2(u, -y0), Vector2(prev_u, -y0), outward)
		prev_top = top
		prev_bot = bot
		prev_u = u
	if cap_top and r_top > 0.01:
		var centre := Vector3(base.x, y1, base.z)
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var p0 := Vector3(base.x + cos(a0) * r_top, y1, base.z + sin(a0) * r_top)
			var p1 := Vector3(base.x + cos(a1) * r_top, y1, base.z + sin(a1) * r_top)
			tri(slot, centre, p0, p1, Vector2(centre.x, centre.z), Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), Vector3.UP)
	if cap_bottom:
		var c2 := Vector3(base.x, y0, base.z)
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var p0 := Vector3(base.x + cos(a0) * r_bottom, y0, base.z + sin(a0) * r_bottom)
			var p1 := Vector3(base.x + cos(a1) * r_bottom, y0, base.z + sin(a1) * r_bottom)
			tri(slot, c2, p0, p1, Vector2(c2.x, c2.z), Vector2(p0.x, p0.z), Vector2(p1.x, p1.z), Vector3.DOWN)


## Flat disc or ellipse facing up, UV in metres scaled by uv_scale.
func disc(slot: String, centre: Vector3, rx: float, rz: float, segs: int = 24, uv_scale: float = 1.0) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(centre.x + cos(a0) * rx, centre.y, centre.z + sin(a0) * rz)
		var p1 := Vector3(centre.x + cos(a1) * rx, centre.y, centre.z + sin(a1) * rz)
		tri(slot, centre, p0, p1,
			Vector2(centre.x, centre.z) * uv_scale, Vector2(p0.x, p0.z) * uv_scale,
			Vector2(p1.x, p1.z) * uv_scale, Vector3.UP)


## Horizontal tiled quad facing up (pads, aprons, paths).
func slab(slot: String, centre: Vector3, sx: float, sz: float, rot_y: float = 0.0, uv_scale: float = 1.0) -> void:
	var hx := sx * 0.5
	var hz := sz * 0.5
	var c := cos(rot_y)
	var s := sin(rot_y)
	var local := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var pts: Array = []
	for p in local:
		pts.append(Vector3(centre.x + p.x * c + p.y * s, centre.y, centre.z - p.x * s + p.y * c))
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[1]
	var cc: Vector3 = pts[2]
	var d: Vector3 = pts[3]
	quad(slot, a, b, cc, d,
		Vector2(a.x, a.z) * uv_scale, Vector2(b.x, b.z) * uv_scale,
		Vector2(cc.x, cc.z) * uv_scale, Vector2(d.x, d.z) * uv_scale, Vector3.UP)


## Sprite quad (one crop mapped 0..1) facing `normal`, centred at `centre`.
func sprite_quad(slot: String, centre: Vector3, width: float, height: float, normal: Vector3) -> void:
	var n := normal.normalized()
	var right := Vector3.UP.cross(n)
	if right.length() < 0.01:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := Vector3.UP
	var a := centre - right * width * 0.5 + up * height * 0.5
	var b := centre + right * width * 0.5 + up * height * 0.5
	var c := centre + right * width * 0.5 - up * height * 0.5
	var d := centre - right * width * 0.5 - up * height * 0.5
	quad(slot, a, b, c, d, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), n)


func to_mesh(slot_mats: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in slots:
		var s: Dictionary = slots[key]
		var idx: PackedInt32Array = s.idx
		if idx.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = s.v
		arrays[Mesh.ARRAY_NORMAL] = s.n
		arrays[Mesh.ARRAY_TEX_UV] = s.uv
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mat: Material = slot_mats.get(key)
		if mat != null:
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh
