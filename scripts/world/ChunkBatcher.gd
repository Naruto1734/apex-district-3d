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
const MARK_RANGE := 700.0

var terrain = null
var roads = null
var layout = null
var building: BuildingKit
var prop: PropKit
var _road_mesh: RoadMesh
var _pad_mat: StandardMaterial3D
var _aabb := AABB()
var last_plan_ms := 0.0
var last_counts: Dictionary = {}


func setup(tb, rn, zl) -> void:
	terrain = tb
	roads = rn
	layout = zl
	building = BuildingKit.new()
	prop = PropKit.new()
	_road_mesh = RoadMesh.new()
	# Cracked-street tiling for intersection pads: UVs are metres, 10 m tile.
	_pad_mat = WMat.fam("asphalt", "roads", "cracked_street", 0.1, 0.1)


func build_chunk(c: Vector2i, density: float, lod_bias: float, shadows: bool) -> Node3D:
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [c.x, c.y]
	var cm: Vector2 = C.chunk_min(c)
	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Explicit bounds for every MultiMesh in this chunk. MultiMesh AABB is not
	# reliable after runtime transform writes; without this, culling clips props.
	_aabb = AABB(Vector3(cm.x - 20.0, -80.0, cm.y - 20.0), Vector3(1040.0, 420.0, 1040.0))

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
		var rcs := CollisionShape3D.new()
		rcs.shape = rmesh.create_trimesh_shape()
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
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = prefab.mesh
		mm.instance_count = items.size()
		mm.custom_aabb = _aabb
		for i in items.size():
			var b: Dictionary = items[i]
			var basis := Basis(Vector3.UP, float(b.rot))
			var origin := Vector3(float(b.x), float(b.y), float(b.z))
			mm.set_instance_transform(i, Transform3D(basis, origin))
			for col in prefab.colliders:
				var cpos: Vector3 = basis * (col.pos as Vector3) + origin
				if cpos.y < float(b.y) - 6.0:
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
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "B_" + String(gk)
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
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = cmesh
		mm.instance_count = containers.size()
		mm.custom_aabb = _aabb
		for i in containers.size():
			var it: Dictionary = containers[i]
			var basis := Basis(Vector3.UP, float(it.rot))
			mm.set_instance_transform(i, Transform3D(basis, Vector3(float(it.x), float(it.y), float(it.z))))
			mm.set_instance_color(i, it.color)
			if int(it.get("h", 0)) == 0:
				if cbody == null:
					cbody = StaticBody3D.new()
					cbody.name = "ContainerColliders"
					cbody.collision_layer = 1
					cbody.collision_mask = 0
					bbody = bbody
				var shape := BoxShape3D.new()
				shape.size = Vector3(6.1, 2.64, 2.5)
				var cshape := CollisionShape3D.new()
				cshape.shape = shape
				cshape.position = Vector3(float(it.x), float(it.y) + 1.32, float(it.z))
				cshape.rotation = Vector3(0.0, float(it.rot), 0.0)
				cbody.add_child(cshape)
				counts.colliders += 1
		var cmi := MultiMeshInstance3D.new()
		cmi.name = "Containers"
		cmi.multimesh = mm
		cmi.cast_shadow = shadow_mode
		cmi.visibility_range_end = CONTAINER_RANGE * lod_bias
		node.add_child(cmi)
		if cbody != null:
			node.add_child(cbody)
		counts.containers = containers.size()

	# --- Street lights and traffic signals -----------------------------------
	counts.props += _add_props(node, "StreetLights", "streetlight", plan.lights, LIGHT_RANGE * lod_bias, shadow_mode, false)
	counts.props += _add_props(node, "Signals", "signal", plan.signals, SIGNAL_RANGE * lod_bias, shadow_mode, false)

	# --- Trees, bushes, cacti, rocks -----------------------------------------
	for kind in ["tree_pine", "tree_round", "cactus", "bush"]:
		var items: Array = []
		for t in plan.trees:
			if String(t.mesh) == kind:
				items.append(t)
		if items.is_empty():
			continue
		var rng: float = (TREE_RANGE if kind.begins_with("tree") else 0.6 * TREE_RANGE) * lod_bias
		counts.props += _add_props(node, "Trees_" + kind, kind, items, rng, shadow_mode, true)
	counts.props += _add_props(node, "Rocks", "rock", plan.rocks, ROCK_RANGE * lod_bias, shadow_mode, true)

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
		var mm2 := MultiMesh.new()
		mm2.transform_format = MultiMesh.TRANSFORM_3D
		mm2.mesh = qm
		mm2.instance_count = items2.size()
		mm2.custom_aabb = _aabb
		var flat := Basis(Vector3.RIGHT, -PI * 0.5)
		for i in items2.size():
			var it2: Dictionary = items2[i]
			var basis2 := Basis(Vector3.UP, float(it2.rot)) * flat * Basis.from_scale(Vector3(float(it2.w), float(it2.h), 1.0))
			mm2.set_instance_transform(i, Transform3D(basis2, Vector3(float(it2.x), float(it2.y), float(it2.z))))
		var mmi2 := MultiMeshInstance3D.new()
		mmi2.name = "Mark_" + String(mname)
		mmi2.multimesh = mm2
		mmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi2.visibility_range_end = MARK_RANGE * lod_bias
		node.add_child(mmi2)

	last_counts = counts
	return node


func _add_props(node: Node3D, name: String, mesh_key: String, items: Array, range_end: float, shadow_mode: int, sink: bool) -> int:
	if items.is_empty():
		return 0
	if range_end < 40.0:
		range_end = 40.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = prop.mesh(mesh_key)
	mm.instance_count = items.size()
	mm.custom_aabb = _aabb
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
		mm.set_instance_transform(i, Transform3D(basis, Vector3(float(it.x), y, float(it.z))))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	mmi.cast_shadow = shadow_mode
	mmi.visibility_range_end = range_end
	mmi.visibility_range_end_margin = range_end * 0.08
	node.add_child(mmi)
	return items.size()
