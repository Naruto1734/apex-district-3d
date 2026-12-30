extends RefCounted
## Builds one detailed chunk node: terrain + heightmap collider, road mesh +
## trimesh collider, batched buildings (MultiMesh per prefab variant) with box
## colliders, batched props (lights, signals, trees, rocks, containers, ramps),
## decal markings and city intersection pads.

const C = preload("res://scripts/world/MapConfig.gd")
const WMat = preload("res://scripts/world/WorldMaterials.gd")
const Geo = preload("res://scripts/world/Geo.gd")
const RoadMesh = preload("res://scripts/world/RoadMesh.gd")
const BuildingKit = preload("res://scripts/world/BuildingKit.gd")
const PropKit = preload("res://scripts/world/PropKit.gd")

const TREE_RANGE := 480.0
const ROCK_RANGE := 300.0
const LIGHT_RANGE := 620.0
const SIGNAL_RANGE := 360.0
const CONTAINER_RANGE := 560.0
const MARK_RANGE := 900.0
# Split each 1000 m chunk into 500 m cells. Each cell gets its own MultiMesh
# with a tight AABB, so Godot frustum culling can skip off-screen cells.
const CULL_CELL := 500.0
const CULL_MARGIN := 2.0
const SPLIT_MIN_INSTANCES := 8

var terrain = null
var roads = null
var layout = null
var building: BuildingKit
var prop: PropKit
var _road_mesh: RoadMesh
var _pad_mat: Material
var last_plan_ms := 0.0
var last_counts: Dictionary = {}


func setup(tb, rn, zl) -> void:
	terrain = tb
	roads = rn
	layout = zl
	building = BuildingKit.new()
	prop = PropKit.new()
	_road_mesh = RoadMesh.new()
	# Dark aggregate shader for the intersection pads.
	_pad_mat = WMat.road("pad")


## Which 500 m cull cell an item at (x, z) belongs to.
func _cell_of(x: float, z: float, cm: Vector2) -> Vector2i:
	var per_side: int = maxi(1, int(round(C.CHUNK_SIZE / CULL_CELL)))
	return Vector2i(
		clampi(int(floor((x - cm.x) / CULL_CELL)), 0, per_side - 1),
		clampi(int(floor((z - cm.y) / CULL_CELL)), 0, per_side - 1)
	)


## Conservative tight AABB for a group of instances. It uses each mesh's
## bounding sphere, so rotated and scaled instances never clip at the edge.
func _tight_aabb(mesh: Mesh, xforms: Array) -> AABB:
	var local: AABB = mesh.get_aabb()
	var center: Vector3 = local.get_center()
	var radius: float = local.size.length() * 0.5
	var out := AABB()
	var have := false
	for t in xforms:
		var tr: Transform3D = t
		var sc: Vector3 = tr.basis.get_scale().abs()
		var max_sc: float = maxf(sc.x, maxf(sc.y, sc.z))
		var r: float = radius * max_sc + CULL_MARGIN
		var c: Vector3 = tr.origin + tr.basis * center
		var box := AABB(c - Vector3(r, r, r), Vector3(r * 2.0, r * 2.0, r * 2.0))
		out = box if not have else out.merge(box)
		have = true
	return out if have else local


func build_chunk(c: Vector2i, density: float, lod_bias: float, shadows: bool, light_cones: bool = false) -> Node3D:
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [c.x, c.y]
	var cm: Vector2 = C.chunk_min(c)
	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- Terrain mesh + heightmap collider ---------------------------------
	var tmi := MeshInstance3D.new()
	tmi.name = "Terrain"
	tmi.mesh = terrain.build_chunk_mesh(c, true)
	tmi.cast_shadow = shadow_mode
	node.add_child(tmi)
	var gbody := StaticBody3D.new()
	gbody.name = "GroundBody"
	gbody.collision_layer = 1
	gbody.collision_mask = 0
	var gcs := CollisionShape3D.new()
	gcs.shape = terrain.chunk_heightmap(c)
	gcs.position = Vector3(cm.x + 500.0, 0.0, cm.y + 500.0)
	gcs.scale = Vector3(1000.0 / 64.0, 1.0, 1000.0 / 64.0)
	gbody.add_child(gcs)
	node.add_child(gbody)

	# --- Road ribbon mesh + trimesh collider --------------------------------
	var rmesh: ArrayMesh = _road_mesh.build_chunk_roads(roads, c)
	if rmesh != null:
		var rmi := MeshInstance3D.new()
		rmi.name = "Roads"
		rmi.mesh = rmesh
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(rmi)
		var rbody := StaticBody3D.new()
		rbody.name = "RoadBody"
		rbody.collision_layer = 1
		rbody.collision_mask = 0
		var col_mesh: ArrayMesh = _road_mesh.build_chunk_road_collision(roads, c)
		if col_mesh == null:
			col_mesh = rmesh
		var rcs := CollisionShape3D.new()
		rcs.shape = col_mesh.create_trimesh_shape()
		rbody.add_child(rcs)
		node.add_child(rbody)

	# --- Deterministic zone plan --------------------------------------------
	var t0 := Time.get_ticks_msec()
	var plan: Dictionary = layout.plan(c, terrain, roads, density)
	last_plan_ms = float(Time.get_ticks_msec() - t0)
	var counts := {"buildings": 0, "containers": 0, "props": 0, "colliders": 0, "tris": 0}

	# --- Buildings batched per prefab variant --------------------------------
	var groups: Dictionary = {}
	for b in plan.buildings:
		var gk: String = "%s:%d" % [String(b.key), int(b.variant)]
		if not groups.has(gk):
			groups[gk] = []
		groups[gk].append(b)
	var bbody: StaticBody3D = null
	for gk in groups.keys():
		var parts: PackedStringArray = String(gk).split(":")
		var prefab: Dictionary = building.build(parts[0], int(parts[1]))
		var items: Array = groups[gk]
		var half: Vector2 = _prefab_footprint(prefab)
		var split: bool = items.size() >= SPLIT_MIN_INSTANCES
		var cells: Dictionary = {}
		for b in items:
			var basis := Basis(Vector3.UP, float(b.rot))
			var origin := Vector3(float(b.x), float(b.y), float(b.z))
			# Snap terrain-placed buildings to the lowest point under their
			# footprint so no wall floats above a slope.
			if bool(b.get("snap", false)):
				origin.y = _footprint_ground(float(b.x), float(b.z), float(b.rot), half) - 0.06
			var ck := _cell_of(float(b.x), float(b.z), cm) if split else Vector2i.ZERO
			if not cells.has(ck):
				cells[ck] = []
			(cells[ck] as Array).append(Transform3D(basis, origin))
			for col in prefab.colliders:
				var cpos: Vector3 = basis * (col.pos as Vector3) + origin
				if cpos.y < origin.y - 6.0:
					continue  # submerged pier piles need no collider
				if bbody == null:
					bbody = StaticBody3D.new()
					bbody.name = "BuildingColliders"
					bbody.collision_layer = 1
					bbody.collision_mask = 0
				var shape := BoxShape3D.new()
				shape.size = col.size
				var cshape := CollisionShape3D.new()
				cshape.shape = shape
				cshape.position = cpos
				cshape.rotation = Vector3(0.0, float(b.rot), 0.0)
				bbody.add_child(cshape)
				counts.colliders += 1
		for ck in cells.keys():
			var xforms: Array = cells[ck]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = prefab.mesh
			mm.instance_count = xforms.size()
			mm.custom_aabb = _tight_aabb(prefab.mesh, xforms)
			for i in xforms.size():
				mm.set_instance_transform(i, xforms[i])
			var mmi := MultiMeshInstance3D.new()
			var cell: Vector2i = ck
			mmi.name = ("B_%s_%d_%d" % [String(gk), cell.x, cell.y]) if split else ("B_" + String(gk))
			mmi.multimesh = mm
			mmi.cast_shadow = shadow_mode
			node.add_child(mmi)
		counts.buildings += items.size()
	if bbody != null:
		node.add_child(bbody)

	# --- Container stacks ----------------------------------------------------
	var containers: Array = plan.containers
	if not containers.is_empty():
		var cmesh: ArrayMesh = prop.mesh("container")
		var cbody: StaticBody3D = null
		var split: bool = containers.size() >= SPLIT_MIN_INSTANCES
		var cells: Dictionary = {}
		for i in containers.size():
			var it: Dictionary = containers[i]
			var basis := Basis(Vector3.UP, float(it.rot))
			var ck := _cell_of(float(it.x), float(it.z), cm) if split else Vector2i.ZERO
			if not cells.has(ck):
				cells[ck] = {"xforms": [], "colors": []}
			(cells[ck].xforms as Array).append(Transform3D(basis, Vector3(float(it.x), float(it.y), float(it.z))))
			(cells[ck].colors as Array).append(it.color)
			if int(it.get("h", 0)) == 0:
				if cbody == null:
					cbody = StaticBody3D.new()
					cbody.name = "ContainerColliders"
					cbody.collision_layer = 1
					cbody.collision_mask = 0
				var shape := BoxShape3D.new()
				shape.size = Vector3(6.1, 2.64, 2.5)
				var cshape := CollisionShape3D.new()
				cshape.shape = shape
				cshape.position = Vector3(float(it.x), float(it.y) + 1.32, float(it.z))
				cshape.rotation = Vector3(0.0, float(it.rot), 0.0)
				cbody.add_child(cshape)
				counts.colliders += 1
		for ck in cells.keys():
			var cell_data: Dictionary = cells[ck]
			var xforms: Array = cell_data.xforms
			var colors: Array = cell_data.colors
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = cmesh
			mm.instance_count = xforms.size()
			mm.custom_aabb = _tight_aabb(cmesh, xforms)
			for i in xforms.size():
				mm.set_instance_transform(i, xforms[i])
				mm.set_instance_color(i, colors[i])
			var cmi := MultiMeshInstance3D.new()
			var cell: Vector2i = ck
			cmi.name = ("Containers_%d_%d" % [cell.x, cell.y]) if split else "Containers"
			cmi.multimesh = mm
			cmi.cast_shadow = shadow_mode
			cmi.visibility_range_end = CONTAINER_RANGE * lod_bias
			node.add_child(cmi)
		if cbody != null:
			node.add_child(cbody)
		counts.containers = containers.size()

	# --- Street lights and traffic signals -----------------------------------
	counts.props += _add_props(node, "StreetLights", "streetlight", plan.lights, LIGHT_RANGE * lod_bias, shadow_mode, true, cm)
	counts.props += _add_props(node, "Signals", "signal", plan.signals, SIGNAL_RANGE * lod_bias, shadow_mode, true, cm)

	# --- Fake volumetric light shafts under street lamps (HIGH tiers) --------
	if light_cones:
		_add_light_cones(node, plan.lights, LIGHT_RANGE * lod_bias, cm)

	# --- Trees, bushes, cacti, rocks -----------------------------------------
	for kind in ["tree_pine", "tree_round", "cactus", "bush"]:
		var items: Array = []
		for t in plan.trees:
			if String(t.mesh) == kind:
				items.append(t)
		if items.is_empty():
			continue
		var rng: float = (TREE_RANGE if kind.begins_with("tree") else 0.6 * TREE_RANGE) * lod_bias
		counts.props += _add_props(node, "Trees_" + kind, kind, items, rng, shadow_mode, true, cm)
	counts.props += _add_props(node, "Rocks", "rock", plan.rocks, ROCK_RANGE * lod_bias, shadow_mode, true, cm)

	# --- Stunt ramps (unique mesh instances + sloped box collider) -----------
	if not plan.ramps.is_empty():
		var rmesh_prop: ArrayMesh = prop.mesh("ramp")
		var rbody2: StaticBody3D = null
		for r in plan.ramps:
			var mi := MeshInstance3D.new()
			mi.name = "Ramp"
			mi.mesh = rmesh_prop
			mi.position = Vector3(float(r.x), float(r.y) + 0.02, float(r.z))
			mi.rotation = Vector3(0.0, float(r.rot), 0.0)
			mi.cast_shadow = shadow_mode
			node.add_child(mi)
			if rbody2 == null:
				rbody2 = StaticBody3D.new()
				rbody2.name = "RampColliders"
				rbody2.collision_layer = 1
				rbody2.collision_mask = 0
			var slope := atan2(1.8, 8.0)
			var shape := BoxShape3D.new()
			shape.size = Vector3(5.2, 0.5, 9.45)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			var basis := Basis(Vector3.UP, float(r.rot)) * Basis(Vector3.RIGHT, slope)
			cs.transform = Transform3D(basis, Vector3(float(r.x), float(r.y) + 0.86, float(r.z)))
			rbody2.add_child(cs)
			counts.props += 1
		node.add_child(rbody2)

	# --- Intersection pads (tiled cracked-street slabs) -----------------------
	if not plan.pads.is_empty():
		var pg := Geo.new()
		for p in plan.pads:
			pg.slab("pad", Vector3(float(p.x), float(p.y), float(p.z)), float(p.size), float(p.size), 0.0, 1.0)
		var pmi := MeshInstance3D.new()
		pmi.name = "Pads"
		pmi.mesh = pg.to_mesh({"pad": _pad_mat})
		pmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(pmi)

	# --- Decal markings (crosswalks, arrows, stop lines) ----------------------
	var markings: Dictionary = plan.markings
	for mname in markings.keys():
		var items2: Array = markings[mname]
		if items2.is_empty():
			continue
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.0)
		qm.material = WMat.marking(String(mname))
		var split: bool = items2.size() >= SPLIT_MIN_INSTANCES
		var cells: Dictionary = {}
		var flat := Basis(Vector3.RIGHT, -PI * 0.5)
		for i in items2.size():
			var it2: Dictionary = items2[i]
			var basis2 := Basis(Vector3.UP, float(it2.rot)) * flat * Basis.from_scale(Vector3(float(it2.w), float(it2.h), 1.0))
			var ck := _cell_of(float(it2.x), float(it2.z), cm) if split else Vector2i.ZERO
			if not cells.has(ck):
				cells[ck] = []
			(cells[ck] as Array).append(Transform3D(basis2, Vector3(float(it2.x), float(it2.y), float(it2.z))))
		for ck in cells.keys():
			var xforms: Array = cells[ck]
			var mm2 := MultiMesh.new()
			mm2.transform_format = MultiMesh.TRANSFORM_3D
			mm2.mesh = qm
			mm2.instance_count = xforms.size()
			mm2.custom_aabb = _tight_aabb(qm, xforms)
			for i in xforms.size():
				mm2.set_instance_transform(i, xforms[i])
			var mmi2 := MultiMeshInstance3D.new()
			var cell: Vector2i = ck
			mmi2.name = ("Mark_%s_%d_%d" % [String(mname), cell.x, cell.y]) if split else ("Mark_" + String(mname))
			mmi2.multimesh = mm2
			mmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi2.visibility_range_end = MARK_RANGE * lod_bias
			node.add_child(mmi2)

	# --- Ground contact ambient occlusion under trees, rocks, containers -----
	# Tied to the HIGH-tier extras flag (phones at LOW/MID keep it off).
	if shadows and light_cones:
		_add_ground_ao(node, plan, lod_bias, cm)

	last_counts = counts
	return node


## Additive light cones placed at each street-lamp head. The cone mesh has its
## apex at the origin and widens downward; the shader fades it with night.
func _add_light_cones(node: Node3D, items: Array, range_end: float, cm: Vector2) -> void:
	if items.is_empty():
		return
	if range_end < 40.0:
		range_end = 40.0
	var mesh: ArrayMesh = prop.light_cone_mesh()
	var split: bool = items.size() >= SPLIT_MIN_INSTANCES
	var cells: Dictionary = {}
	for i in items.size():
		var it: Dictionary = items[i]
		var basis := Basis(Vector3.UP, float(it.get("rot", 0.0)))
		var head: Vector3 = basis * Vector3(2.25, 7.92, 0.0)
		var origin := Vector3(float(it.x), float(it.y), float(it.z)) + head
		var ck := _cell_of(float(it.x), float(it.z), cm) if split else Vector2i.ZERO
		if not cells.has(ck):
			cells[ck] = []
		(cells[ck] as Array).append(Transform3D(basis, origin))
	for ck in cells.keys():
		var xforms: Array = cells[ck]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		mm.custom_aabb = _tight_aabb(mesh, xforms)
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		var cell: Vector2i = ck
		mmi.name = ("LightCones_%d_%d" % [cell.x, cell.y]) if split else "LightCones"
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = range_end * 0.08
		node.add_child(mmi)


## Soft dark contact-AO quads on the ground under trees, rocks and containers.
func _add_ground_ao(node: Node3D, plan: Dictionary, lod_bias: float, cm: Vector2) -> void:
	var xforms: Array = []
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	for t in plan.trees:
		var kind: String = String(t.mesh)
		var s: float = float(t.get("s", 1.0))
		var d: float = 2.4
		if kind == "tree_pine":
			d = 3.2
		elif kind == "tree_round":
			d = 3.4
		elif kind == "cactus":
			d = 1.3
		elif kind == "bush":
			d = 2.0
		var x: float = float(t.x)
		var z: float = float(t.z)
		var y: float = float(terrain.height(x, z)) + 0.06
		var basis := Basis(Vector3.UP, float(t.get("rot", 0.0))) * flat * Basis.from_scale(Vector3(d * s, d * s, 1.0))
		xforms.append(Transform3D(basis, Vector3(x, y, z)))
	for r in plan.rocks:
		var rs: float = float(r.get("s", 1.0))
		var rx: float = float(r.x)
		var rz: float = float(r.z)
		var ry: float = float(terrain.height(rx, rz)) + 0.06
		var rb := Basis(Vector3.UP, float(r.get("rot", 0.0))) * flat * Basis.from_scale(Vector3(2.4 * rs, 2.4 * rs, 1.0))
		xforms.append(Transform3D(rb, Vector3(rx, ry, rz)))
	for c in plan.containers:
		var cx: float = float(c.x)
		var cz: float = float(c.z)
		var cy: float = float(c.y) + 0.06
		var cb := Basis(Vector3.UP, float(c.get("rot", 0.0))) * flat * Basis.from_scale(Vector3(6.8, 3.4, 1.0))
		xforms.append(Transform3D(cb, Vector3(cx, cy, cz)))
	if xforms.is_empty():
		return
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	qm.material = WMat.contact_shadow_material()
	var split: bool = xforms.size() >= SPLIT_MIN_INSTANCES
	var cells: Dictionary = {}
	for t in xforms:
		var tr: Transform3D = t
		var ck := _cell_of(tr.origin.x, tr.origin.z, cm) if split else Vector2i.ZERO
		if not cells.has(ck):
			cells[ck] = []
		(cells[ck] as Array).append(tr)
	var range_end: float = maxf(TREE_RANGE * lod_bias, 40.0)
	for ck in cells.keys():
		var list: Array = cells[ck]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = qm
		mm.instance_count = list.size()
		mm.custom_aabb = _tight_aabb(qm, list)
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		var cell: Vector2i = ck
		mmi.name = ("GroundAO_%d_%d" % [cell.x, cell.y]) if split else "GroundAO"
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = range_end * 0.08
		node.add_child(mmi)


## Footprint half extents of a prefab, taken from its collider boxes.
func _prefab_footprint(prefab: Dictionary) -> Vector2:
	var hx := 2.0
	var hz := 2.0
	for col in prefab.colliders:
		var cpos: Vector3 = col.pos
		var csize: Vector3 = col.size
		hx = maxf(hx, absf(cpos.x) + csize.x * 0.5)
		hz = maxf(hz, absf(cpos.z) + csize.z * 0.5)
	return Vector2(hx, hz)


## Lowest terrain height under a rotated footprint (corners, edges, centre),
## so terrain-placed buildings never float on a slope.
func _footprint_ground(x: float, z: float, rot: float, half: Vector2) -> float:
	var lo := 1.0e9
	var c := cos(rot)
	var s := sin(rot)
	var ix: float = maxf(half.x - 0.3, 0.5)
	var iz: float = maxf(half.y - 0.3, 0.5)
	for lx in [-ix, 0.0, ix]:
		for lz in [-iz, 0.0, iz]:
			var wx: float = x + float(lx) * c + float(lz) * s
			var wz: float = z - float(lx) * s + float(lz) * c
			lo = minf(lo, float(terrain.height(wx, wz)))
	return lo


func _add_props(node: Node3D, name: String, mesh_key: String, items: Array, range_end: float, shadow_mode: int, sink: bool, cm: Vector2) -> int:
	if items.is_empty():
		return 0
	if range_end < 40.0:
		range_end = 40.0
	var mesh: ArrayMesh = prop.mesh(mesh_key)
	var split: bool = items.size() >= SPLIT_MIN_INSTANCES
	var cells: Dictionary = {}
	for i in items.size():
		var it: Dictionary = items[i]
		var y: float
		if it.has("y"):
			y = float(it.y)
		else:
			y = float(terrain.height(float(it.x), float(it.z)))
		if sink:
			y -= 0.12
		var s: float = float(it.get("s", 1.0))
		var basis := Basis(Vector3.UP, float(it.get("rot", 0.0))).scaled(Vector3(s, s, s))
		var ck := _cell_of(float(it.x), float(it.z), cm) if split else Vector2i.ZERO
		if not cells.has(ck):
			cells[ck] = []
		(cells[ck] as Array).append(Transform3D(basis, Vector3(float(it.x), y, float(it.z))))
	for ck in cells.keys():
		var xforms: Array = cells[ck]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xforms.size()
		mm.custom_aabb = _tight_aabb(mesh, xforms)
		for i in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		var mmi := MultiMeshInstance3D.new()
		var cell: Vector2i = ck
		mmi.name = ("%s_%d_%d" % [name, cell.x, cell.y]) if split else name
		mmi.multimesh = mm
		mmi.cast_shadow = shadow_mode
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = range_end * 0.08
		node.add_child(mmi)
	return items.size()
