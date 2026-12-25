extends Node3D
## Builds the whole open world from primitives, so the project has no binary art.
##
## Map: 2 km x 2 km (MAP_HALF = 1000 m each side), with four clear areas:
##   - City core (centre): road loop, Speed Trap, Drift Zone, Garage pad and
##     72 city buildings.
##   - Stunt Arena: open pad with three flush ramps and crates, east of the loop.
##   - Highway: 1.88 km straight motorway at z = -320, joined to the loop by the
##     north avenue.
##   - Drift Park: open paved field with painted drift rings at z = +650, joined
##     to the loop by the south avenue.
##
## Road surfaces are visual only. The flat ground collider under them handles
## physics, and the stunt ramps have their own convex colliders.

const MAP_HALF := 1000.0  # 2 km x 2 km map, from -1000 to +1000 on X and Z

const LOOP_HX := 34.0     # centreline half size on X
const LOOP_HZ := 44.0     # centreline half size on Z
const CORNER_R := 14.0    # corner radius
const ROAD_W := 13.0      # road width
const AVE_W := 13.0       # avenue width

# Highway: long straight road across the north side of the map.
const HIGHWAY_Z := -320.0
const HIGHWAY_HALF_W := 13.0
const HIGHWAY_HALF_LEN := 940.0
const NORTH_AVE_X := 19.0
const SOUTH_AVE_X := -19.0

# Drift park: large open paved field on the south side of the map.
const DRIFT_PARK_CENTER := Vector2(-50.0, 650.0)
const DRIFT_PARK_HALF := Vector2(210.0, 180.0)

# Open stunt arena on the right side of the loop.
const STUNT_CENTER := Vector3(78.0, 0.0, 0.0)
const STUNT_HALF := Vector3(23.0, 0.0, 34.0)

const TEX = preload("res://scripts/TextureLibrary.gd")

var drift_zone: Node3D
var speed_trap: Node3D
var garage_pad: Node3D
var race_checkpoints: Array = []
var car = null

# Where the car starts, and which way it faces (radians, around Y).
var car_spawn := Vector3(LOOP_HX, 1.4, -26.0)
var car_heading := PI

# Small shared window patterns, made once and reused by all city buildings.
var _facade_texture: ImageTexture
var _glass_facade_texture: ImageTexture
var _facade_textures: Dictionary = {}
var _emission_textures: Dictionary = {}

# Night-time switches: building window glow, street lamp heads and halos.
var _night_building_mats: Array = []
var _facade_materials: Dictionary = {}
var _halo_instance: MultiMeshInstance3D
var _lamp_material: StandardMaterial3D
var _pole_material: StandardMaterial3D
var _halo_material: StandardMaterial3D
var _night_factor := -1.0
var _ramp_count := 0


func _ready() -> void:
	_build_facade_textures()
	_build_ground()
	_build_road()
	_build_highway()
	_build_avenues()
	_build_drift_park()
	_build_walls()
	_build_city()
	_build_stunt_arena()
	_build_speed_trap()
	_build_drift_zone()
	_build_garage_pad()
	_build_race_checkpoints()
	_build_street_details()
	_build_scenery()


# ------------------------------------------------------------------ ground --

func _build_ground() -> void:
	var body := StaticBody3D.new()
	# The car carries its own grip model, so the ground needs almost no friction.
	var material := PhysicsMaterial.new()
	material.friction = 0.02
	material.rough = false
	body.physics_material_override = material

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var size := MAP_HALF * 2.0
	box.size = Vector3(size, 1.0, size)
	shape.shape = box
	body.add_child(shape)

	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box.size
	mesh_instance.mesh = mesh
	# Cool, dark asphalt with a fine grain texture, so the lot does not look
	# like a flat colour when the camera is close to the ground.
	var ground_material := _material(Color(0.075, 0.078, 0.09), false, 0.95)
	ground_material.albedo_texture = TEX.asphalt()
	ground_material.uv1_scale = Vector3(size / 4.8, size / 4.8, 1.0)
	ground_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mesh_instance.material_override = ground_material
	body.add_child(mesh_instance)

	body.position.y = -0.5
	add_child(body)


# ------------------------------------------------------------------- roads --

## One textured road surface with kerbs and edge lines along a polyline.
func _road_ribbon(points: Array, width: float, height: float = 0.08) -> void:
	var offsets := _miter_offsets(points)

	# Road surface: one quad per centreline segment, joined with miter offsets so
	# there are no gaps on the inside of a corner.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance := 0.0
	var u_max: float = width / 4.0
	for i in points.size() - 1:
		var segment: float = points[i].distance_to(points[i + 1])
		if segment < 0.01:
			continue
		var v0: float = distance / 4.0
		var v1: float = (distance + segment) / 4.0
		distance += segment
		var p0 := _edge_point(points, offsets, i, width * 0.5, height)
		var p1 := _edge_point(points, offsets, i + 1, width * 0.5, height)
		var p2 := _edge_point(points, offsets, i + 1, -width * 0.5, height)
		var p3 := _edge_point(points, offsets, i, -width * 0.5, height)
		_tri_uv(surface, p0, p1, p2, Vector2(0.0, v0), Vector2(0.0, v1), Vector2(u_max, v1))
		_tri_uv(surface, p0, p2, p3, Vector2(0.0, v0), Vector2(u_max, v1), Vector2(u_max, v0))
	surface.generate_normals()

	var road := MeshInstance3D.new()
	road.mesh = surface.commit()
	# Dark, slightly glossy asphalt with grain. The UVs repeat the small texture
	# along the road, so the surface stays sharp without a big image.
	var road_material := _material(Color(0.035, 0.036, 0.042), false, 0.80, 0.05)
	road_material.albedo_texture = TEX.asphalt()
	road_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	road_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	road.material_override = road_material
	add_child(road)

	# Red and white kerbs outside the paint, so the road edge reads clearly.
	var kerb_material := _material(Color(1, 1, 1), false, 0.72)
	kerb_material.albedo_texture = TEX.kerb()
	kerb_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_stripe(points, offsets, width * 0.5 + 0.45, 0.45, Color(1, 1, 1), false, kerb_material, height + 0.06)
	_stripe(points, offsets, -(width * 0.5 + 0.45), 0.45, Color(1, 1, 1), false, kerb_material, height + 0.06)

	# Edge lines help read the road at speed.
	_stripe(points, offsets, width * 0.5 - 0.45, 0.16, Color(0.52, 0.52, 0.49), false, null, height + 0.03)
	_stripe(points, offsets, -(width * 0.5 - 0.45), 0.16, Color(0.52, 0.52, 0.49), false, null, height + 0.03)

	# Concrete sidewalks outside the kerbs, along every main road.
	var sidewalk_material := _material(Color(0.80, 0.80, 0.82), false, 0.92)
	sidewalk_material.albedo_texture = TEX.concrete()
	sidewalk_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_stripe(points, offsets, width * 0.5 + 1.85, 0.95, Color(1, 1, 1), false, sidewalk_material, height + 0.06)
	_stripe(points, offsets, -(width * 0.5 + 1.85), 0.95, Color(1, 1, 1), false, sidewalk_material, height + 0.06)


func _build_road() -> void:
	var loop := _loop_centerline()
	_road_ribbon(loop, ROAD_W)
	var offsets := _miter_offsets(loop)
	# Dashed centre line makes the loop easy to read at speed.
	_stripe(loop, offsets, 0.0, 0.30, Color(0.52, 0.51, 0.46), true, null, 0.11)


## The highway: a long straight 4-lane road with double yellow centre lines,
## dashed lane dividers and wide kerbs.
func _build_highway() -> void:
	var line := [Vector2(-HIGHWAY_HALF_LEN, HIGHWAY_Z), Vector2(HIGHWAY_HALF_LEN, HIGHWAY_Z)]
	var points := _subdivide(line, 6.0)
	_road_ribbon(points, HIGHWAY_HALF_W * 2.0, 0.082)
	var offsets := _miter_offsets(points)
	var yellow := Color(0.85, 0.68, 0.18)
	_stripe(points, offsets, 0.22, 0.12, yellow, false, null, 0.12)
	_stripe(points, offsets, -0.22, 0.12, yellow, false, null, 0.12)
	_stripe(points, offsets, 6.5, 0.16, Color(0.64, 0.64, 0.60), true, null, 0.12)
	_stripe(points, offsets, -6.5, 0.16, Color(0.64, 0.64, 0.60), true, null, 0.12)

	var label := Label3D.new()
	label.text = "HIGHWAY"
	label.font_size = 96
	label.pixel_size = 0.03
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.55, 0.8, 1.0)
	label.position = Vector3(0.0, 7.0, HIGHWAY_Z)
	add_child(label)


## Two avenues join the city loop to the highway (north) and the drift park
## (south).
func _build_avenues() -> void:
	var park_north: float = DRIFT_PARK_CENTER.y - DRIFT_PARK_HALF.y
	var avenues := [
		[Vector2(NORTH_AVE_X, -50.2), Vector2(NORTH_AVE_X, HIGHWAY_Z)],
		[Vector2(SOUTH_AVE_X, 50.2), Vector2(SOUTH_AVE_X, park_north + 6.0)],
	]
	for line in avenues:
		var points := _subdivide(line, 6.0)
		_road_ribbon(points, AVE_W, 0.086)
		var offsets := _miter_offsets(points)
		_stripe(points, offsets, 0.0, 0.26, Color(0.70, 0.64, 0.40), true, null, 0.125)


## Open drift park: a big paved field with painted drift rings and a label.
func _build_drift_park() -> void:
	var slab := _visual_box(
		Vector3(DRIFT_PARK_CENTER.x, 0.035, DRIFT_PARK_CENTER.y),
		Vector3(DRIFT_PARK_HALF.x * 2.0, 0.07, DRIFT_PARK_HALF.y * 2.0),
		Color(0.10, 0.105, 0.12)
	)
	slab.name = "DriftParkFloor"
	var slab_material := _material(Color(0.15, 0.16, 0.19), false, 0.9, 0.03)
	slab_material.albedo_texture = TEX.arena()
	slab_material.uv1_scale = Vector3(DRIFT_PARK_HALF.x * 2.0 / 4.0, DRIFT_PARK_HALF.y * 2.0 / 4.0, 1.0)
	slab_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	slab.material_override = slab_material

	# Orange and yellow edge markers round the park, like the stunt arena.
	# All markers of one colour are one MultiMesh, so 22 markers cost 2 draws.
	var marker_colors: Array[Color] = [Color(1.0, 0.52, 0.12), Color(1.0, 0.82, 0.20)]
	var marker_transforms: Array = [[], []]
	var marker_index := 0
	for x in range(-240, 161, 40):
		for side in [-1.0, 1.0]:
			marker_transforms[marker_index % 2].append(
				Transform3D(Basis(), Vector3(float(x), 0.75, DRIFT_PARK_CENTER.y + side * DRIFT_PARK_HALF.y))
			)
			marker_index += 1
	for c in marker_colors.size():
		_build_marker_multimesh(marker_transforms[c], Vector3(0.55, 1.5, 0.55), marker_colors[c], "DriftParkMarkers%d" % c)

	# Two painted rings and two straight lanes mark the drift course.
	for radius in [72.0, 110.0]:
		var ring: Array = []
		for i in 40:
			var angle := TAU * float(i) / 40.0
			ring.append(DRIFT_PARK_CENTER + Vector2(cos(angle), sin(angle)) * radius)
		ring.append(ring[0])
		_stripe(ring, _miter_offsets(ring), 0.0, 0.24, Color(0.80, 0.74, 0.42), true, null, 0.085)
	for x in [-160.0, 60.0]:
		var line := [Vector2(x, DRIFT_PARK_CENTER.y - 140.0), Vector2(x, DRIFT_PARK_CENTER.y + 140.0)]
		var points := _subdivide(line, 8.0)
		_stripe(points, _miter_offsets(points), 0.0, 0.20, Color(0.55, 0.55, 0.52), true, null, 0.085)

	var label := Label3D.new()
	label.text = "DRIFT PARK"
	label.font_size = 96
	label.pixel_size = 0.03
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 0.72, 0.35)
	label.position = Vector3(DRIFT_PARK_CENTER.x, 8.0, DRIFT_PARK_CENTER.y)
	add_child(label)


## Per-point sideways direction and miter scale, so the road keeps its width
## through corners (without this the inside edges leave wedge gaps).
func _miter_offsets(points: Array) -> Array:
	var result: Array = []
	var count := points.size()
	for i in count:
		var previous: Vector2 = points[maxi(i - 1, 0)]
		var next: Vector2 = points[mini(i + 1, count - 1)]
		var dir_in: Vector2 = (points[i] - previous)
		var dir_out: Vector2 = (next - points[i])
		if dir_in.length() < 0.001:
			dir_in = dir_out
		if dir_out.length() < 0.001:
			dir_out = dir_in
		dir_in = dir_in.normalized()
		dir_out = dir_out.normalized()
		var tangent: Vector2 = dir_in + dir_out
		if tangent.length() < 0.001:
			tangent = dir_out
		tangent = tangent.normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var side_normal := Vector2(-dir_in.y, dir_in.x)
		var scale := 1.0 / maxf(normal.dot(side_normal), 0.35)
		result.append({"normal": normal, "scale": scale})
	return result


## One point on the road surface, `lateral` metres sideways from the centreline.
func _edge_point(points: Array, offsets: Array, index: int, lateral: float, height: float) -> Vector3:
	var point: Vector2 = points[index]
	var entry: Dictionary = offsets[index]
	var normal: Vector2 = entry.normal
	var offset := normal * lateral * float(entry.scale)
	return Vector3(point.x + offset.x, height, point.y + offset.y)


## A flat painted stripe along the road. UVs run along the road, so a texture
## can repeat on the kerb without extra geometry.
func _stripe(points: Array, offsets: Array, lateral: float, half_width: float, colour: Color, dashed: bool, material: Material = null, height: float = 0.11) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 2 if dashed else 1
	var distance := 0.0
	for i in range(0, points.size() - 1, step):
		var segment: float = points[i].distance_to(points[i + 1])
		if segment < 0.01:
			continue
		var v0: float = distance / 1.6
		var v1: float = (distance + segment) / 1.6
		distance += segment
		var p0 := _edge_point(points, offsets, i, lateral + half_width, height)
		var p1 := _edge_point(points, offsets, i + 1, lateral + half_width, height)
		var p2 := _edge_point(points, offsets, i + 1, lateral - half_width, height)
		var p3 := _edge_point(points, offsets, i, lateral - half_width, height)
		_tri_uv(surface, p0, p1, p2, Vector2(0.0, v0), Vector2(0.0, v1), Vector2(1.0, v1))
		_tri_uv(surface, p0, p2, p3, Vector2(0.0, v0), Vector2(1.0, v1), Vector2(1.0, v0))
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.material_override = material if material != null else _material(colour, false, 0.62)
	add_child(instance)


## Split a straight polyline into short pieces, so dashed paint has many dashes.
func _subdivide(points: Array, step: float) -> Array:
	var result: Array = []
	for i in points.size() - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var length: float = a.distance_to(b)
		var count: int = maxi(1, int(ceil(length / step)))
		for j in count:
			result.append(a.lerp(b, float(j) / float(count)))
	result.append(points[points.size() - 1])
	return result


## A lane line offset sideways from a road path, as a closed loop of points.
func _lane_points(points: Array, lateral: float) -> PackedVector2Array:
	var offsets := _miter_offsets(points)
	var result := PackedVector2Array()
	var count := points.size()
	var closed: bool = count > 2 and (points[0] as Vector2).distance_to(points[count - 1]) < 0.05
	var limit: int = count - 1 if closed else count
	for i in limit:
		var point: Vector2 = points[i]
		var entry: Dictionary = offsets[i]
		var normal: Vector2 = entry.normal
		var offset := normal * lateral * float(entry.scale)
		result.append(point + offset)
	return result


## Clockwise rounded rectangle. Points are in the XZ plane (Vector2.x = X, y = Z).
func _loop_centerline() -> Array:
	var points: Array[Vector2] = []
	var hx := LOOP_HX - CORNER_R
	var hz := LOOP_HZ - CORNER_R

	# Right straight (speed trap straight), bottom to top.
	points.append(Vector2(LOOP_HX, -hz))
	points.append(Vector2(LOOP_HX, hz))
	_arc(points, Vector2(hx, hz), CORNER_R, 0.0, PI * 0.5)

	# Top straight, right to left.
	points.append(Vector2(-hx, LOOP_HZ))
	_arc(points, Vector2(-hx, hz), CORNER_R, PI * 0.5, PI)

	# Left straight, top to bottom.
	points.append(Vector2(-LOOP_HX, -hz))
	_arc(points, Vector2(-hx, -hz), CORNER_R, PI, PI * 1.5)

	# Bottom straight, left to right.
	points.append(Vector2(hx, -LOOP_HZ))
	_arc(points, Vector2(hx, -hz), CORNER_R, PI * 1.5, TAU)
	points.append(Vector2(LOOP_HX, -hz))
	return points


func _arc(points: Array[Vector2], center: Vector2, radius: float, from: float, to: float, steps: int = 6) -> void:
	for i in range(1, steps + 1):
		var angle := lerpf(from, to, float(i) / float(steps))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


## One triangle with a UV per corner, for textured surfaces.
func _tri_uv(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	# Order a, c, b so the face normal points UP. The road and the kerbs are flat
	# tops, and a downward normal made the kerbs invisible to back-face culling.
	surface.set_uv(ua)
	surface.add_vertex(a)
	surface.set_uv(uc)
	surface.add_vertex(c)
	surface.set_uv(ub)
	surface.add_vertex(b)


# ------------------------------------------------------------------- walls --

func _build_walls() -> void:
	var colour := Color(0.30, 0.31, 0.35)
	var span := MAP_HALF * 2.0
	var wall_size := Vector3(span, 3.0, 2.0)
	# Concrete texture with a repeat over each wall, so the long faces are not
	# one flat colour from the car's low camera.
	var wall_material := _material(colour, false, 0.9)
	wall_material.albedo_texture = TEX.concrete()
	wall_material.uv1_scale = Vector3(span / 6.0, 1.0, 1.0)
	wall_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var wall_south := _solid_box(Vector3(0.0, 1.5, -MAP_HALF), wall_size, colour, wall_material)
	var wall_north := _solid_box(Vector3(0.0, 1.5, MAP_HALF), wall_size, colour, wall_material)
	var wall_west := _solid_box(Vector3(-MAP_HALF, 1.5, 0.0), Vector3(2.0, 3.0, span), colour, wall_material)
	var wall_east := _solid_box(Vector3(MAP_HALF, 1.5, 0.0), Vector3(2.0, 3.0, span), colour, wall_material)

	# A warm trim line along the top of each wall frames the map.
	var trim := Color(0.95, 0.52, 0.18)
	var trim_material := _material(trim, true, 0.5, 0.0, 0.9)
	for wall in [wall_south, wall_north, wall_west, wall_east]:
		var bounds: Vector3 = wall_size if wall in [wall_south, wall_north] else Vector3(2.0, 3.0, span)
		_visual_box(
			wall.position + Vector3(0.0, 1.55, 0.0),
			Vector3(bounds.x + 0.06, 0.18, bounds.z + 0.06),
			trim,
			true,
			trim_material
		)


# ------------------------------------------------------------------- city --

## Four shared facade styles, each 64 x 64 and made once: glass towers,
## concrete apartments, brick apartments and shop fronts. Each has a matching
## emission texture (lit windows on black) for the night glow, so the whole
## city costs almost no GPU memory.
func _build_facade_textures() -> void:
	_facade_textures = {
		"glass": TEX.facade_glass(),
		"concrete": TEX.facade_concrete(),
		"brick": TEX.facade_brick(),
		"storefront": TEX.facade_storefront(),
	}
	for kind in _facade_textures.keys():
		_emission_textures[kind] = TEX.window_emission(String(kind))
	_facade_texture = _facade_textures["concrete"]
	_glass_facade_texture = _facade_textures["glass"]


## Shared facade material per style: albedo texture, night emission map and
## vertex colours for the building tint. One material serves every building of
## that style, and the UV repeat is baked into the batched mesh.
func _shared_facade_material(style: String) -> StandardMaterial3D:
	if _facade_materials.has(style):
		return _facade_materials[style]
	var facade := StandardMaterial3D.new()
	facade.albedo_color = Color(1, 1, 1)
	facade.vertex_color_use_as_albedo = true
	facade.albedo_texture = _facade_textures[style]
	facade.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	facade.roughness = 0.72 if style == "glass" else 0.85
	facade.metallic = 0.22 if style == "glass" else 0.04
	facade.metallic_specular = 0.35
	# Night window glow: the emission map is all black in the day (energy 0).
	facade.emission_enabled = true
	facade.emission = Color(1.0, 0.74, 0.44)
	facade.emission_texture = _emission_textures[style]
	facade.emission_energy_multiplier = 0.0
	var glow_energy := 0.80 if style == "storefront" else 0.50
	_night_building_mats.append({"mat": facade, "energy": glow_energy})
	_facade_materials[style] = facade
	return facade


## One SurfaceTool per material batch, created on first use.
func _city_st(batches: Dictionary, key: String) -> SurfaceTool:
	if not batches.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[key] = st
	return batches[key]


## Add one box to a batched surface with baked UV repeat and vertex colour.
func _batch_box(st: SurfaceTool, center: Vector3, size: Vector3, colour: Color, uv_scale: Vector2 = Vector2.ONE) -> void:
	var h := size * 0.5
	var x0 := center.x - h.x
	var x1 := center.x + h.x
	var y0 := center.y - h.y
	var y1 := center.y + h.y
	var z0 := center.z - h.z
	var z1 := center.z + h.z
	var su := uv_scale.x
	var sv := uv_scale.y
	var u00 := Vector2(0.0, 0.0)
	var u10 := Vector2(su, 0.0)
	var u11 := Vector2(su, sv)
	var u01 := Vector2(0.0, sv)
	# +X and -X faces.
	_batch_quad(st, Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(1, 0, 0), center, colour, u00, u10, u11, u01)
	_batch_quad(st, Vector3(x0, y0, z1), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(-1, 0, 0), center, colour, u00, u10, u11, u01)
	# +Z and -Z faces.
	_batch_quad(st, Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(0, 0, 1), center, colour, u00, u10, u11, u01)
	_batch_quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(0, 0, -1), center, colour, u00, u10, u11, u01)
	# Top (+Y) and bottom (-Y) faces.
	_batch_quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3(0, 1, 0), center, colour, u00, u10, u11, u01)
	_batch_quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(0, -1, 0), center, colour, u00, u10, u11, u01)


func _batch_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, inside: Vector3, colour: Color, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	_batch_tri(st, a, b, c, normal, inside, colour, ua, ub, uc)
	_batch_tri(st, a, c, d, normal, inside, colour, ua, uc, ud)


## One triangle wound away from `inside`, with explicit normal, colour and UVs.
func _batch_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, inside: Vector3, colour: Color, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	var order := [a, b, c]
	var uvs := [ua, ub, uc]
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - inside) < 0.0:
		order = [a, c, b]
		uvs = [ua, uc, ub]
	for i in 3:
		st.set_color(colour)
		st.set_normal(normal)
		st.set_uv(uvs[i])
		st.add_vertex(order[i])


## Invisible box collider for a building drawn in a static batch.
func _solid_collider(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	add_child(body)
	return body


## 72 city buildings in four shared facade styles. All building bodies of one
## style are merged into one mesh, roofs into one, small roof details into one
## and neon trims into one. That turns hundreds of draw calls into a handful.
## The right side stays open for the stunt arena, and the avenues stay clear.
func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	var palette: Array[Color] = [
		Color(0.30, 0.34, 0.42),  # cool steel
		Color(0.44, 0.40, 0.35),  # warm concrete
		Color(0.23, 0.28, 0.35),  # deep blue grey
		Color(0.46, 0.43, 0.45),  # pale stone
		Color(0.38, 0.31, 0.29),  # brick
	]
	var neon_colors: Array[Color] = [
		Color(0.20, 0.80, 1.00),
		Color(1.00, 0.45, 0.20),
		Color(0.55, 1.00, 0.55),
		Color(1.00, 0.80, 0.25),
	]
	var roof_texture: ImageTexture = TEX.building_roof()
	var helipad_material := StandardMaterial3D.new()
	helipad_material.albedo_texture = TEX.helipad()
	helipad_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	helipad_material.roughness = 0.85
	helipad_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Shared materials for the merged roof, detail and neon batches.
	var roof_material := StandardMaterial3D.new()
	roof_material.albedo_color = Color(1, 1, 1)
	roof_material.vertex_color_use_as_albedo = true
	roof_material.albedo_texture = roof_texture
	roof_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	roof_material.roughness = 0.85
	roof_material.metallic = 0.05
	var detail_material := _material(Color(1, 1, 1), false, 0.85, 0.05)
	detail_material.vertex_color_use_as_albedo = true
	var neon_material := StandardMaterial3D.new()
	neon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	neon_material.vertex_color_use_as_albedo = true

	var slots: Array[Vector3] = []
	# Left block, full length.
	for x in [-98.0, -76.0, -56.0]:
		for z in range(-96, 97, 22):
			slots.append(Vector3(x, 0.0, float(z)))
	# Right block, but leave the middle free for the stunt arena (15 blocks).
	for x in [56.0, 78.0, 98.0]:
		for z in range(-96, 97, 22):
			if absf(float(z)) < 42.0:
				continue
			slots.append(Vector3(x, 0.0, float(z)))
	# Top and bottom rows, with a gap for each avenue (24 blocks).
	for z in [62.0, 84.0, 104.0]:
		for x in range(-38, 39, 19):
			var px := float(x)
			if absf(px - NORTH_AVE_X) > 0.5:
				slots.append(Vector3(px, 0.0, -z))
			if absf(px - SOUTH_AVE_X) > 0.5:
				slots.append(Vector3(px, 0.0, z))
	# Six low buildings along the highway (service row).
	for x in [250.0, 330.0, 410.0]:
		slots.append(Vector3(x, 0.0, HIGHWAY_Z + 52.0))
		slots.append(Vector3(x, 0.0, HIGHWAY_Z - 52.0))

	var batches: Dictionary = {}
	var trim_count := 0
	var helipad_count := 0
	for slot in slots:
		var highway_row: bool = slot.z < -200.0
		var width := rng.randf_range(12.0, 18.0)
		var depth := rng.randf_range(12.0, 18.0)
		var height := rng.randf_range(8.0, 14.0) if highway_row else rng.randf_range(7.0, 30.0)
		var colour: Color = palette[rng.randi_range(0, palette.size() - 1)]
		colour = colour.lightened(rng.randf_range(0.0, 0.10))

		# Pick one of the shared facade styles. Low highway blocks are shop
		# fronts, tall towers are glass curtain walls, the rest mix brick and
		# concrete apartments with some storefronts.
		var style := "concrete"
		if highway_row:
			height = rng.randf_range(6.0, 9.5)
			style = "storefront"
		elif height > 18.0:
			style = "glass"
		else:
			var pick := rng.randf()
			if pick < 0.40:
				style = "brick"
			elif pick < 0.72:
				style = "concrete"
			else:
				style = "storefront"

		if style == "storefront":
			# Ground floor shop front, apartments above.
			var ground_h: float = minf(3.8, height)
			var ground_pos := slot + Vector3(0.0, ground_h * 0.5, 0.0)
			var ground_size := Vector3(width, ground_h, depth)
			_batch_box(_city_st(batches, "storefront"), ground_pos, ground_size, colour, Vector2(maxf(1.0, width / 4.0), 1.0))
			_solid_collider(ground_pos, ground_size)
			var upper_h: float = height - ground_h
			if upper_h > 0.5:
				var upper_style: String = "brick" if rng.randf() < 0.5 else "concrete"
				var upper_pos := slot + Vector3(0.0, ground_h + upper_h * 0.5, 0.0)
				var upper_size := Vector3(width, upper_h, depth)
				_batch_box(_city_st(batches, upper_style), upper_pos, upper_size, colour, Vector2(maxf(1.0, width / 5.0), maxf(1.0, upper_h / 5.0)))
				_solid_collider(upper_pos, upper_size)
		else:
			var uv := Vector2(maxf(1.0, width / 6.0), maxf(1.0, height / 6.0)) if style == "glass" else Vector2(maxf(1.0, width / 5.0), maxf(1.0, height / 5.0))
			var body_pos := slot + Vector3(0.0, height * 0.5, 0.0)
			var body_size := Vector3(width, height, depth)
			_batch_box(_city_st(batches, style), body_pos, body_size, colour, uv)
			_solid_collider(body_pos, body_size)

		# Roof details: parapet border, gravel cap, AC unit or helipad.
		_batch_box(_city_st(batches, "detail"), slot + Vector3(0.0, height + 0.38, 0.0), Vector3(width + 0.5, 0.55, depth + 0.5), colour.darkened(0.12))
		_batch_box(_city_st(batches, "roof"), slot + Vector3(0.0, height + 0.55, 0.0), Vector3(width, 0.2, depth), colour.lightened(0.22), Vector2(maxf(1.0, width / 5.0), maxf(1.0, depth / 5.0)))
		# Small roof block, so the skyline is not a row of flat tops.
		_batch_box(_city_st(batches, "detail"), slot + Vector3(width * 0.22, height + 1.9, -depth * 0.18), Vector3(width * 0.34, 2.4, depth * 0.34), colour.lightened(0.15))
		if style == "glass" and height > 21.0 and helipad_count % 2 == 0:
			# Rooftop helipad on every other tall tower.
			var helipad := MeshInstance3D.new()
			var pad_mesh := QuadMesh.new()
			pad_mesh.size = Vector2(minf(width, depth) * 0.72, minf(width, depth) * 0.72)
			helipad.mesh = pad_mesh
			helipad.material_override = helipad_material
			helipad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			helipad.position = slot + Vector3(-width * 0.08, height + 0.68, depth * 0.08)
			helipad.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			add_child(helipad)
			helipad_count += 1
		else:
			# One or two AC units on the roof.
			var units := 2 if rng.randf() < 0.5 else 1
			for unit in units:
				var ux: float = rng.randf_range(-width * 0.30, width * 0.30)
				var uz: float = rng.randf_range(-depth * 0.30, -depth * 0.08)
				_batch_box(_city_st(batches, "detail"), slot + Vector3(ux, height + 1.10, uz), Vector3(1.7, 0.9, 1.3), Color(0.56, 0.57, 0.60))
		# Neon roof trim on every third block: a clear landmark and a colour pop.
		if trim_count % 3 == 1 and not highway_row:
			var neon: Color = neon_colors[rng.randi_range(0, neon_colors.size() - 1)]
			_batch_box(_city_st(batches, "neon"), slot + Vector3(0.0, height + 2.9, 0.0), Vector3(width * 1.02, 0.22, depth * 1.02), neon)
		trim_count += 1

	# Commit the batches: 4 facade meshes, roof, roof details and neon trim.
	for key in batches.keys():
		var st: SurfaceTool = batches[key]
		var mesh := st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var instance := MeshInstance3D.new()
		instance.name = "City_" + String(key)
		instance.mesh = mesh
		match String(key):
			"glass", "concrete", "brick", "storefront":
				instance.material_override = _shared_facade_material(String(key))
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			"roof":
				instance.material_override = roof_material
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"neon":
				instance.material_override = neon_material
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_:
				instance.material_override = detail_material
				instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


## Open area for jumps and slides. Marked, but not walled, so it is easy to enter.
func _build_stunt_arena() -> void:
	var pad := _visual_box(
		STUNT_CENTER + Vector3(0.0, 0.03, 0.0),
		Vector3(STUNT_HALF.x * 2.0, 0.06, STUNT_HALF.z * 2.0),
		Color(0.13, 0.14, 0.18)
	)
	pad.name = "StuntFloor"
	# A cold blue-grey painted surface, different from the lot asphalt.
	var pad_material := _material(Color(0.09, 0.10, 0.125), false, 0.9, 0.05)
	pad_material.albedo_texture = TEX.arena()
	pad_material.uv1_scale = Vector3(8.0, 8.0, 1.0)
	pad_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pad.material_override = pad_material

	# Pale guide lines down the floor, so the runway is easy to follow.
	for x in [-7.0, 7.0]:
		_visual_box(
			STUNT_CENTER + Vector3(x, 0.09, 0.0),
			Vector3(0.35, 0.02, STUNT_HALF.z * 2.0 - 4.0),
			Color(0.72, 0.74, 0.78)
		)

	# Edge markers every few metres: easy to see, no colliders. Two MultiMeshes.
	var marker_colors: Array[Color] = [
		Color(1.0, 0.52, 0.12),
		Color(1.0, 0.82, 0.20),
	]
	var marker_transforms: Array = [[], []]
	var index := 0
	for z in range(-34, 35, 8):
		marker_transforms[index % marker_colors.size()].append(
			Transform3D(Basis(), STUNT_CENTER + Vector3(-STUNT_HALF.x, 0.65, float(z)))
		)
		marker_transforms[index % marker_colors.size()].append(
			Transform3D(Basis(), STUNT_CENTER + Vector3(STUNT_HALF.x, 0.65, float(z)))
		)
		index += 1
	for c in marker_colors.size():
		_build_marker_multimesh(marker_transforms[c], Vector3(0.55, 1.3, 0.55), marker_colors[c], "StuntMarkers%d" % c)

	# Ramps, laid along the Z axis so the player can hit them from the road.
	_ramp(STUNT_CENTER + Vector3(-10.0, 0.0, -14.0), Vector3(9.0, 2.6, 14.0), -11.0, Color(0.78, 0.24, 0.05))
	_ramp(STUNT_CENTER + Vector3(9.0, 0.0, 10.0), Vector3(9.0, 2.2, 12.0), 10.0, Color(0.08, 0.36, 0.80))
	_ramp(STUNT_CENTER + Vector3(0.0, 0.0, 24.0), Vector3(14.0, 3.2, 16.0), -9.0, Color(0.80, 0.58, 0.03))

	# A few crates to dodge and knock about.
	for i in 3:
		var base := STUNT_CENTER + Vector3(12.0, 0.0, -22.0 + i * 2.2)
		var crate := _solid_box(base + Vector3(0.0, 0.9, 0.0), Vector3(1.8, 1.8, 1.8), Color(0.44, 0.29, 0.15))
		var mesh := crate.get_child(1) as MeshInstance3D
		if mesh != null:
			mesh.material_override = _material(Color(0.44, 0.29, 0.15), false, 0.78, 0.0)
		# A metal band across the top edge lifts the crate off the dark floor.
		_visual_box(base + Vector3(0.0, 1.78, 0.0), Vector3(1.86, 0.12, 1.86), Color(0.62, 0.62, 0.66), false)
		var crate_top := _solid_box(base + Vector3(0.0, 2.7, 0.0), Vector3(1.5, 1.5, 1.5), Color(0.52, 0.36, 0.20))
		var top_mesh := crate_top.get_child(1) as MeshInstance3D
		if top_mesh != null:
			top_mesh.material_override = _material(Color(0.52, 0.36, 0.20), false, 0.72, 0.0)

	var label := Label3D.new()
	label.text = "STUNT ARENA"
	label.font_size = 96
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 0.65, 0.3)
	label.position = STUNT_CENTER + Vector3(0.0, 6.0, -8.0)
	add_child(label)


## A wedge ramp. The low edge is buried in the floor, so the slope meets the
## ground with no step or gap. The collider is a convex hull of the same wedge,
## so the physics surface is exactly the painted slope.
##
## Every ramp mesh uses a solid, opaque, double-sided material (back-face
## culling off), sits on the same transform as the collider, and has a
## textured chevron deck plus concrete sides and supports so the ramp body is
## clearly visible from a distance.
func _ramp(pos: Vector3, size: Vector3, degrees: float, colour: Color) -> void:
	var width: float = size.x
	var length: float = size.z
	var angle := deg_to_rad(absf(degrees))
	# A tangent rise gives the slope its real angle, the same feel as before.
	var rise: float = length * tan(angle)
	var sink := 0.10            # low edge sits this far under the floor
	var base := 0.30            # how far the solid part reaches under the floor
	var half_w := width * 0.5
	var half_l := length * 0.5
	# Negative degrees lift the +Z end, positive degrees lift the -Z end.
	var dir: float = 1.0 if degrees < 0.0 else -1.0
	var low_z := -dir * half_l
	var high_z := dir * half_l
	var low_y := -sink
	var high_y := rise - sink

	var low_left := Vector3(-half_w, low_y, low_z)
	var low_right := Vector3(half_w, low_y, low_z)
	var high_left := Vector3(-half_w, high_y, high_z)
	var high_right := Vector3(half_w, high_y, high_z)
	var low_left_base := Vector3(-half_w, -base, low_z)
	var low_right_base := Vector3(half_w, -base, low_z)
	var high_left_base := Vector3(-half_w, -base, high_z)
	var high_right_base := Vector3(half_w, -base, high_z)
	var inside := Vector3(0.0, (low_y + high_y) * 0.5 - 0.05, 0.0)
	# Upward slope normal, used to lift the deck off the wedge slightly.
	var dz: float = high_z - low_z
	var slope_normal := Vector3(0.0, length, -signf(dz) * rise).normalized()

	var body := StaticBody3D.new()
	_ramp_count += 1
	body.name = "StuntRamp%d" % _ramp_count

	# 1) Solid wedge (sides, back and underside) in opaque concrete. The slope
	# face itself is the textured deck below, so the two never fight or shadow
	# each other.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(surface, high_left, high_right, high_right_base, high_left_base, inside)  # back
	_quad(surface, low_left, high_left, high_left_base, low_left_base, inside)  # side
	_quad(surface, low_right, high_right, high_right_base, low_right_base, inside)
	_quad(surface, low_left, low_right, low_right_base, low_left_base, inside)
	_quad(surface, low_left_base, low_right_base, high_right_base, high_left_base, inside)
	surface.generate_normals()

	var wedge := MeshInstance3D.new()
	wedge.name = "RampBody"
	wedge.mesh = surface.commit()
	var wedge_mat := _material(Color(0.66, 0.67, 0.70), false, 0.85, 0.0)
	_force_solid(wedge_mat)
	wedge.material_override = wedge_mat
	wedge.visible = true
	body.add_child(wedge)

	# 2) Textured deck on the slope: bright chevrons point uphill, so the ramp
	# reads clearly against the dark arena floor. Same transform as the body.
	var deck := MeshInstance3D.new()
	deck.name = "RampDeck"
	deck.mesh = _ramp_deck_mesh(low_left, low_right, high_right, high_left, slope_normal)
	# White albedo keeps the painted chevrons bright; the texture carries the
	# ramp colour.
	var deck_mat := _material(Color(1, 1, 1), false, 0.78, 0.0)
	deck_mat.albedo_texture = TEX.ramp_deck(colour)
	deck_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_force_solid(deck_mat)
	deck.material_override = deck_mat
	deck.visible = true
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(deck)

	# 3) Collider: convex hull of the exact same wedge, at the same transform.
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([
		low_left, low_right, high_left, high_right,
		low_left_base, low_right_base, high_left_base, high_right_base,
	])
	shape.shape = hull
	body.add_child(shape)

	# 4) Bright lip on the slope at the top edge.
	var lip := MeshInstance3D.new()
	lip.name = "RampLip"
	var lip_mesh := BoxMesh.new()
	lip_mesh.size = Vector3(width * 0.90, 0.10, 0.5)
	lip.mesh = lip_mesh
	var lip_mat := _material(Color(0.98, 0.92, 0.72), true, 0.5, 0.0, 0.9)
	_force_solid(lip_mat)
	lip.material_override = lip_mat
	var lip_z := high_z - dir * 0.4
	var lip_y := low_y + (high_y - low_y) * ((lip_z - low_z) / (high_z - low_z))
	lip.position = Vector3(0.0, lip_y - 0.02, lip_z)
	lip.rotation.x = -dir * angle
	lip.visible = true
	body.add_child(lip)

	# 5) Bright side rails along both slope edges, so the ramp outline shows
	# from far away in every preset.
	var rail_len := sqrt(length * length + rise * rise)
	var rail_mat := _material(colour.lightened(0.40), false, 0.6, 0.0)
	_force_solid(rail_mat)
	for rail_side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		rail.name = "RampRail%s" % ("L" if rail_side < 0.0 else "R")
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.22, 0.16, rail_len)
		rail.mesh = rail_mesh
		rail.material_override = rail_mat
		rail.position = Vector3(rail_side * (half_w - 0.08), (low_y + high_y) * 0.5 + 0.07, (low_z + high_z) * 0.5)
		rail.rotation.x = -dir * angle
		rail.visible = true
		body.add_child(rail)

	# 6) Concrete support blocks under the high end of the slope.
	var support_mat := _material(Color(0.46, 0.47, 0.50), false, 0.9, 0.0)
	_force_solid(support_mat)
	for support_side in [-1.0, 1.0]:
		var pz: float = high_z - dir * 0.9
		var top_y: float = low_y + (high_y - low_y) * ((pz - low_z) / (high_z - low_z))
		if top_y > 0.4:
			var support := MeshInstance3D.new()
			support.name = "RampSupport%s" % ("L" if support_side < 0.0 else "R")
			var support_mesh := BoxMesh.new()
			support_mesh.size = Vector3(0.55, top_y, 0.55)
			support.mesh = support_mesh
			support.material_override = support_mat
			support.position = Vector3(support_side * (half_w - 0.55), top_y * 0.5, pz)
			support.visible = true
			body.add_child(support)

	body.position = pos
	add_child(body)


## Force a ramp material to be fully solid and visible from both sides.
func _force_solid(material: StandardMaterial3D) -> void:
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var c: Color = material.albedo_color
	c.a = 1.0
	material.albedo_color = c


## Textured quad that sits on the slope face, with UVs so the chevron texture
## repeats along the run. Wound upward and given an explicit upward normal.
func _ramp_deck_mesh(low_left: Vector3, low_right: Vector3, high_right: Vector3, high_left: Vector3, normal: Vector3) -> ArrayMesh:
	var lift := normal * 0.025
	var a := low_left + lift
	var b := low_right + lift
	var c := high_right + lift
	var d := high_left + lift
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_deck_tri(surface, a, b, c, normal, Vector2(0.0, 2.5), Vector2(2.0, 2.5), Vector2(2.0, 0.0))
	_deck_tri(surface, a, c, d, normal, Vector2(0.0, 2.5), Vector2(2.0, 0.0), Vector2(0.0, 0.0))
	return surface.commit()


func _deck_tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	var order := [a, b, c]
	var uvs := [ua, ub, uc]
	# Wind the triangle so (b - a) x (c - a) points along the upward normal.
	var facing := ((order[1] - order[0]) as Vector3).cross((order[2] - order[0]) as Vector3)
	if facing.dot(normal) < 0.0:
		order = [a, c, b]
		uvs = [ua, uc, ub]
	for i in 3:
		surface.set_normal(normal)
		surface.set_uv(uvs[i])
		surface.add_vertex(order[i])


## Add a four-corner face, split into two triangles that face outwards.
func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3) -> void:
	_tri(surface, a, b, c, inside)
	_tri(surface, a, c, d, inside)


## Add one triangle, wound so its normal points away from `inside`.
func _tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - inside) < 0.0:
		surface.add_vertex(a)
		surface.add_vertex(c)
		surface.add_vertex(b)
	else:
		surface.add_vertex(a)
		surface.add_vertex(b)
		surface.add_vertex(c)


# ------------------------------------------------------- street details --

## Zebra crossings and street lights along the main roads.
func _build_street_details() -> void:
	_build_crosswalks()
	_build_streetlights()


func _build_crosswalks() -> void:
	# All 70 zebra bars share one box mesh and one MultiMesh (one draw call).
	var transforms: Array = []
	# Right and left loop straights (road runs along Z).
	for z in [-30.0, 30.0]:
		_collect_crosswalk(transforms, Vector2(LOOP_HX, z), true, ROAD_W)
		_collect_crosswalk(transforms, Vector2(-LOOP_HX, z), true, ROAD_W)
	# Top and bottom loop straights (road runs along X).
	for x in [-20.0, 20.0]:
		_collect_crosswalk(transforms, Vector2(x, LOOP_HZ), false, ROAD_W)
		_collect_crosswalk(transforms, Vector2(x, -LOOP_HZ), false, ROAD_W)
	# Avenue mouths near the loop.
	_collect_crosswalk(transforms, Vector2(NORTH_AVE_X, -62.0), true, AVE_W)
	_collect_crosswalk(transforms, Vector2(SOUTH_AVE_X, 62.0), true, AVE_W)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var paint := _material(Color(0.86, 0.86, 0.83), false, 0.68)
	var instance := _multimesh_instance(box, transforms, paint)
	if instance != null:
		instance.name = "Crosswalks"


## Append the painted zebra bars across one road as scaled box transforms.
func _collect_crosswalk(transforms: Array, center: Vector2, bars_along_x: bool, road_width: float) -> void:
	var bar_len: float = road_width * 0.82
	for i in 7:
		var offset := (float(i) - 3.0) * 1.15
		if bars_along_x:
			transforms.append(Transform3D(Basis().scaled(Vector3(bar_len, 0.02, 0.48)), Vector3(center.x, 0.105, center.y + offset)))
		else:
			transforms.append(Transform3D(Basis().scaled(Vector3(0.48, 0.02, bar_len)), Vector3(center.x + offset, 0.105, center.y)))


func _build_streetlights() -> void:
	_pole_material = _material(Color(0.24, 0.26, 0.30), false, 0.55, 0.5)
	_lamp_material = _material(Color(0.72, 0.68, 0.55), true, 0.4, 0.0, 0.1)
	_halo_material = StandardMaterial3D.new()
	_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_material.albedo_texture = TEX.street_glow()
	_halo_material.albedo_color = Color(1.0, 0.88, 0.62, 1.0)
	_halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_halo_material.billboard_keep_scale = true
	_halo_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_halo_material.no_depth_test = false
	_halo_material.disable_receive_shadows = true

	# Every street light is four MultiMeshes in total: poles, arms, lamp heads
	# and night halos. That replaces about 200 small MeshInstance3D nodes.
	var poles: Array = []
	var arms: Array = []
	var heads: Array = []
	var halos: Array = []
	var off := 8.35
	# City loop: both sides of the right and left straights, and the top and
	# bottom straights. yaw turns the arm toward the road.
	for z in [-33.0, -11.0, 11.0, 33.0]:
		_collect_streetlight(poles, arms, heads, halos, Vector3(LOOP_HX + off, 0.14, z), PI)
		_collect_streetlight(poles, arms, heads, halos, Vector3(-(LOOP_HX + off), 0.14, z), 0.0)
	for x in [-24.0, 0.0, 24.0]:
		_collect_streetlight(poles, arms, heads, halos, Vector3(x, 0.14, LOOP_HZ + off), PI * 0.5)
		_collect_streetlight(poles, arms, heads, halos, Vector3(x, 0.14, -(LOOP_HZ + off)), -PI * 0.5)
	# Avenues.
	for z in [-90.0, -160.0, -230.0, -300.0]:
		_collect_streetlight(poles, arms, heads, halos, Vector3(NORTH_AVE_X + off, 0.14, z), PI)
	for z in [90.0, 170.0, 250.0, 330.0, 420.0]:
		_collect_streetlight(poles, arms, heads, halos, Vector3(SOUTH_AVE_X - off, 0.14, z), 0.0)
	# Highway: one row along the south side.
	for x in range(-800, 801, 160):
		_collect_streetlight(poles, arms, heads, halos, Vector3(float(x), 0.14, HIGHWAY_Z + 15.2), PI * 0.5)

	var pole_mesh := BoxMesh.new()
	pole_mesh.size = Vector3(0.16, 6.4, 0.16)
	var pole_instance := _multimesh_instance(pole_mesh, poles, _pole_material)
	if pole_instance != null:
		pole_instance.name = "StreetlightPoles"
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(1.9, 0.12, 0.14)
	var arm_instance := _multimesh_instance(arm_mesh, arms, _pole_material)
	if arm_instance != null:
		arm_instance.name = "StreetlightArms"
	var head_mesh := BoxMesh.new()
	head_mesh.size = Vector3(0.72, 0.12, 0.34)
	var head_instance := _multimesh_instance(head_mesh, heads, _lamp_material)
	if head_instance != null:
		head_instance.name = "StreetlightHeads"
	var halo_mesh := QuadMesh.new()
	halo_mesh.size = Vector2(3.4, 3.4)
	_halo_instance = _multimesh_instance(halo_mesh, halos, _halo_material)
	if _halo_instance != null:
		_halo_instance.name = "StreetlightHalos"
		_halo_instance.visible = false


## Append the four transforms of one street light: pole, arm, lamp head, halo.
func _collect_streetlight(poles: Array, arms: Array, heads: Array, halos: Array, pos: Vector3, yaw: float) -> void:
	var base := Transform3D(Basis(Vector3.UP, yaw), pos)
	poles.append(base * Transform3D(Basis(), Vector3(0.0, 3.2, 0.0)))
	arms.append(base * Transform3D(Basis(), Vector3(0.95, 6.35, 0.0)))
	heads.append(base * Transform3D(Basis(), Vector3(1.82, 6.26, 0.0)))
	halos.append(base * Transform3D(Basis(), Vector3(1.82, 6.15, 0.0)))


## One emissive marker MultiMesh (reuses the shared marker material style).
func _build_marker_multimesh(transforms: Array, size: Vector3, colour: Color, node_name: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := _material(colour, true, 0.55, 0.0, 0.65)
	var instance := _multimesh_instance(mesh, transforms, material)
	if instance != null:
		instance.name = node_name


## Build one MultiMeshInstance3D from shared mesh, transforms and material.
func _multimesh_instance(mesh: Mesh, transforms: Array, material: Material, cast_shadow: int = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = mm
	instance.material_override = material
	instance.cast_shadow = cast_shadow
	add_child(instance)
	return instance


# ------------------------------------------------------------ scenery -----

## City dressing that makes the map read better from the driver seat:
## a light paved plaza under the city core, green lawns and verges, rows of
## low-poly trees (two MultiMesh draw calls) and a ring of far hills so the
## horizon has shape. All of it is visual only and costs almost nothing.
func _build_scenery() -> void:
	_build_plaza_and_lawns()
	_build_trees()
	_build_backdrop()


func _build_plaza_and_lawns() -> void:
	# Warm concrete plaza under the city core. It sits under the roads and
	# pavements (0.03 m top), so the city stops looking like one dark sheet.
	var plaza_mat := _material(Color(0.34, 0.34, 0.37), false, 0.92)
	plaza_mat.albedo_texture = TEX.concrete()
	plaza_mat.uv1_scale = Vector3(40.0, 40.0, 1.0)
	plaza_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_visual_box(Vector3(0.0, 0.015, 0.0), Vector3(240.0, 0.03, 236.0), Color(1, 1, 1), false, plaza_mat).name = "CityPlaza"

	# Green belts between the city, the highway and the drift park, plus wide
	# verges on both sides of the highway. The road meshes sit on top.
	_lawn(Vector3(0.0, 0.015, -213.5), Vector3(330.0, 0.03, 167.0))   # north belt
	_lawn(Vector3(0.0, 0.015, 285.0), Vector3(330.0, 0.03, 320.0))    # south belt
	_lawn(Vector3(-240.0, 0.015, 0.0), Vector3(240.0, 0.03, 240.0))  # west field
	_lawn(Vector3(240.0, 0.015, 0.0), Vector3(240.0, 0.03, 240.0))   # east field
	_lawn(Vector3(DRIFT_PARK_CENTER.x, 0.015, 652.5), Vector3(520.0, 0.03, 415.0))  # drift park field
	_lawn(Vector3(0.0, 0.015, HIGHWAY_Z), Vector3(1900.0, 0.03, 46.0))              # highway verges


func _lawn(pos: Vector3, size: Vector3) -> void:
	# Dark base tint: the grass texture is light, and the strong sun would wash
	# a bright tint out to neon green.
	var mat := _material(Color(0.28, 0.38, 0.22), false, 0.95)
	mat.albedo_texture = TEX.grass()
	mat.uv1_scale = Vector3(size.x / 7.0, size.z / 7.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_visual_box(pos, size, Color(1, 1, 1), false, mat)


func _build_trees() -> void:
	var spots: Array[Vector3] = []
	# Outer sidewalks of the city loop.
	for z in [-34.0, -22.0, -11.0, 0.0, 11.0, 22.0, 34.0]:
		spots.append(Vector3(LOOP_HX + 11.4, 0.0, z))
		spots.append(Vector3(-(LOOP_HX + 11.4), 0.0, z))
	for x in [-32.0, -7.0, 7.0, 32.0]:
		spots.append(Vector3(x, 0.0, LOOP_HZ + 11.4))
		spots.append(Vector3(x, 0.0, -(LOOP_HZ + 11.4)))
	# Both avenues.
	for z in [-88.0, -126.0, -168.0, -212.0, -256.0, -292.0]:
		spots.append(Vector3(NORTH_AVE_X + 10.6, 0.0, z))
		spots.append(Vector3(NORTH_AVE_X - 10.6, 0.0, z))
	for z in [84.0, 122.0, 164.0, 208.0, 252.0, 298.0, 344.0, 390.0, 434.0]:
		spots.append(Vector3(SOUTH_AVE_X + 10.6, 0.0, z))
		spots.append(Vector3(SOUTH_AVE_X - 10.6, 0.0, z))
	# Highway verges, clear of the avenue junction.
	for x in range(-840, 841, 70):
		if absf(float(x) - NORTH_AVE_X) < 24.0:
			continue
		spots.append(Vector3(float(x), 0.0, HIGHWAY_Z + 18.5))
		spots.append(Vector3(float(x), 0.0, HIGHWAY_Z - 18.5))
	# Drift park perimeter, clear of the avenue mouth.
	for x in [-240.0, -180.0, -120.0, -60.0, 0.0, 60.0, 120.0]:
		spots.append(Vector3(x, 0.0, DRIFT_PARK_CENTER.y - DRIFT_PARK_HALF.y - 3.0))
		spots.append(Vector3(x, 0.0, DRIFT_PARK_CENTER.y + DRIFT_PARK_HALF.y + 3.0))
	for z in [520.0, 570.0, 620.0, 670.0, 720.0, 770.0, 820.0]:
		spots.append(Vector3(DRIFT_PARK_CENTER.x - DRIFT_PARK_HALF.x - 3.0, 0.0, z))
		spots.append(Vector3(DRIFT_PARK_CENTER.x + DRIFT_PARK_HALF.x + 3.0, 0.0, z))
	# Scattered trees on the open belts for depth, kept off the two avenues.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4451
	for i in 30:
		var x := rng.randf_range(-155.0, 155.0)
		var z := rng.randf_range(-292.0, -140.0)
		if absf(x - NORTH_AVE_X) < 17.0:
			continue
		spots.append(Vector3(x, 0.0, z))
	for i in 30:
		var x := rng.randf_range(-155.0, 155.0)
		var z := rng.randf_range(140.0, 440.0)
		if absf(x - SOUTH_AVE_X) < 17.0:
			continue
		spots.append(Vector3(x, 0.0, z))

	# Trunks: one MultiMesh.
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.13
	trunk_mesh.bottom_radius = 0.24
	trunk_mesh.height = 2.7
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	var trunk_mm := MultiMesh.new()
	trunk_mm.transform_format = MultiMesh.TRANSFORM_3D
	trunk_mm.mesh = trunk_mesh
	trunk_mm.instance_count = spots.size()
	for i in spots.size():
		var p: Vector3 = spots[i]
		var h := rng.randf_range(0.9, 1.15)
		trunk_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(h, 1.0, h)), Vector3(p.x, 1.35, p.z)))
	var trunk_mat := _material(Color(0.30, 0.21, 0.14), false, 0.9)
	var trunk_instance := MultiMeshInstance3D.new()
	trunk_instance.multimesh = trunk_mm
	trunk_instance.material_override = trunk_mat
	trunk_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trunk_instance)

	# Crowns: one MultiMesh with per-tree green shades.
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.0
	crown_mesh.height = 2.0
	crown_mesh.radial_segments = 7
	crown_mesh.rings = 4
	var crown_mm := MultiMesh.new()
	crown_mm.transform_format = MultiMesh.TRANSFORM_3D
	crown_mm.use_colors = true
	crown_mm.mesh = crown_mesh
	crown_mm.instance_count = spots.size()
	for i in spots.size():
		var p: Vector3 = spots[i]
		var r := rng.randf_range(1.55, 2.25)
		var basis := Basis().scaled(Vector3(r, r * 1.12, r))
		crown_mm.set_instance_transform(i, Transform3D(basis, Vector3(p.x, 2.5 + r * 0.80, p.z)))
		crown_mm.set_instance_color(i, Color(0.12, 0.32, 0.11).lerp(Color(0.25, 0.46, 0.15), rng.randf()))
	var crown_mat := _material(Color(1, 1, 1), false, 0.88)
	crown_mat.vertex_color_use_as_albedo = true
	var crown_instance := MultiMeshInstance3D.new()
	crown_instance.multimesh = crown_mm
	crown_instance.material_override = crown_mat
	# Small leaf crowns skip the shadow pass, which saves a lot of phone GPU.
	crown_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crown_instance)


## Low-poly hills outside the map, so the horizon is not an empty flat line.
func _build_backdrop() -> void:
	var hill_mat := _material(Color(0.30, 0.39, 0.42), false, 0.96)
	var hill_mesh := CylinderMesh.new()
	hill_mesh.top_radius = 0.0
	hill_mesh.bottom_radius = 1.0
	hill_mesh.height = 1.0
	hill_mesh.radial_segments = 7
	hill_mesh.rings = 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 99173
	# All 20 hills share one mesh and one MultiMesh (one draw call).
	var hill_mm := MultiMesh.new()
	hill_mm.transform_format = MultiMesh.TRANSFORM_3D
	hill_mm.mesh = hill_mesh
	hill_mm.instance_count = 20
	for i in 20:
		var angle := TAU * float(i) / 20.0 + rng.randf_range(-0.09, 0.09)
		var dist := rng.randf_range(1080.0, 1150.0)
		var h := rng.randf_range(55.0, 130.0)
		var w := rng.randf_range(160.0, 280.0)
		var basis := Basis().scaled(Vector3(w, h, w))
		hill_mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(angle) * dist, h * 0.5 - 2.0, sin(angle) * dist)))
	var hill_instance := MultiMeshInstance3D.new()
	hill_instance.name = "BackdropHills"
	hill_instance.multimesh = hill_mm
	hill_instance.material_override = hill_mat
	hill_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hill_instance)


## Day-night hook (0 = day, 1 = night): window glow, lamp heads and halos.
func set_night(factor: float) -> void:
	factor = clampf(factor, 0.0, 1.0)
	if absf(factor - _night_factor) < 0.01:
		return
	_night_factor = factor
	for entry in _night_building_mats:
		var mat := entry.mat as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = float(entry.energy) * factor
	if _lamp_material != null:
		_lamp_material.emission_energy_multiplier = 0.05 + 1.9 * factor
		_lamp_material.albedo_color = Color(0.72, 0.68, 0.55).lerp(Color(1.0, 0.92, 0.72), factor)
	var show_halos: bool = factor > 0.12
	if _halo_instance != null:
		_halo_instance.visible = show_halos


## Every place a coin can appear: 27 spots in total.
func coin_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []

	# 7 coins on the racing line, so a lap always has something to pick up.
	var line := _loop_centerline()
	var i := 1
	while i < line.size() - 1:
		var point: Vector2 = line[i]
		spots.append(Vector3(point.x, 0.2, point.y))
		i += 4

	# 9 coins in the arena grid.
	for x in [-14.0, 0.0, 14.0]:
		for z in [-24.0, 0.0, 20.0]:
			spots.append(STUNT_CENTER + Vector3(x, 0.2, z))

	# 4 coins on the city street west of the loop.
	for z in [-80.0, -32.0, 16.0, 64.0]:
		spots.append(Vector3(-66.0, 0.2, z))

	# 4 coins along the highway.
	for x in [-300.0, -100.0, 100.0, 300.0]:
		spots.append(Vector3(x, 0.2, HIGHWAY_Z + 6.5))

	# 3 coins on the drift park ring.
	spots.append(Vector3(-50.0, 0.2, 540.0))
	spots.append(Vector3(60.0, 0.2, 650.0))
	spots.append(Vector3(-160.0, 0.2, 650.0))

	return spots


## Lane loops for the NPC traffic: city loop (both ways), highway, the two
## avenues and the drift park ring.
func traffic_lanes() -> Array:
	var lanes: Array = []

	# City loop: two lanes, one each way.
	var loop := _loop_centerline()
	lanes.append({"points": _lane_points(loop, 3.2), "speed": 10.5, "kind": "city"})
	var reverse: Array = []
	for i in range(loop.size() - 1, -1, -1):
		reverse.append(loop[i])
	lanes.append({"points": _lane_points(reverse, 3.2), "speed": 10.5, "kind": "city"})

	# Highway: east on one side, west on the other, U-turn at each far end.
	lanes.append({
		"points": PackedVector2Array([
			Vector2(-930.0, HIGHWAY_Z + 6.5), Vector2(930.0, HIGHWAY_Z + 6.5),
			Vector2(930.0, HIGHWAY_Z - 6.5), Vector2(-930.0, HIGHWAY_Z - 6.5),
		]),
		"speed": 17.0,
		"kind": "highway",
	})

	# North avenue (to the highway) and south avenue (to the drift park).
	lanes.append({
		"points": PackedVector2Array([
			Vector2(NORTH_AVE_X - 3.25, -54.0), Vector2(NORTH_AVE_X - 3.25, -316.0),
			Vector2(NORTH_AVE_X + 3.25, -316.0), Vector2(NORTH_AVE_X + 3.25, -54.0),
		]),
		"speed": 9.5,
		"kind": "avenue",
	})
	lanes.append({
		"points": PackedVector2Array([
			Vector2(SOUTH_AVE_X - 3.25, 54.0), Vector2(SOUTH_AVE_X - 3.25, 466.0),
			Vector2(SOUTH_AVE_X + 3.25, 466.0), Vector2(SOUTH_AVE_X + 3.25, 54.0),
		]),
		"speed": 9.5,
		"kind": "avenue",
	})

	# Drift park ring: one round lane around the painted rings.
	var ring := PackedVector2Array()
	for i in 20:
		var angle := TAU * float(i) / 20.0
		ring.append(DRIFT_PARK_CENTER + Vector2(cos(angle), sin(angle)) * 105.0)
	lanes.append({"points": ring, "speed": 12.5, "kind": "park"})

	return lanes


# -------------------------------------------------------------- challenges --

func _build_speed_trap() -> void:
	speed_trap = preload("res://scripts/SpeedTrap.gd").new()
	speed_trap.gate_x = LOOP_HX
	speed_trap.gate_width = ROAD_W
	speed_trap.entry_z = -16.0
	speed_trap.exit_z = 16.0
	add_child(speed_trap)


func _build_drift_zone() -> void:
	drift_zone = preload("res://scripts/DriftZone.gd").new()
	drift_zone.position = Vector3(26.0, 0.0, 38.0)
	drift_zone.zone_size = Vector3(44.0, 12.0, 34.0)
	add_child(drift_zone)


func _build_garage_pad() -> void:
	garage_pad = preload("res://scripts/GaragePad.gd").new()
	garage_pad.position = Vector3(0.0, 0.0, 0.0)
	add_child(garage_pad)


# ------------------------------------------------------------------ helpers --

func _material(colour: Color, emissive: bool = false, roughness: float = 0.85, metallic: float = 0.0, energy: float = 1.4) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = metallic
	material.metallic_specular = 0.35
	if emissive:
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = energy
	return material


## A visible box that also has a collider. Pass a material for texture or sheen.
func _solid_box(pos: Vector3, size: Vector3, colour: Color, material: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)

	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material if material != null else _material(colour)
	body.add_child(mesh_instance)

	body.position = pos
	add_child(body)
	return body


## A visible box with no collider (posts, signs, markers).
func _visual_box(pos: Vector3, size: Vector3, colour: Color, emissive: bool = false, material: Material = null) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material if material != null else _material(colour, emissive)
	mesh_instance.position = pos
	add_child(mesh_instance)
	return mesh_instance


## Four checkpoints around the city loop for the Race mode. Each is an Area3D
## that fires body_entered when the car drives through it.
func _build_race_checkpoints() -> void:
	race_checkpoints.clear()
	# [position, detection box, gate box]. The right and left straights run
	# along Z, so their trigger spans the road in X and the gate is thin in Z;
	# the top and bottom straights are the other way round.
	var road_runs_z := Vector3(14.0, 6.0, 6.0)
	var road_runs_x := Vector3(6.0, 6.0, 14.0)
	var panel_across_road := Vector3(14.0, 4.0, 0.4)
	var panel_along_road := Vector3(0.4, 4.0, 14.0)
	var spots := [
		[Vector3(LOOP_HX, 1.0, 0.0), road_runs_z, panel_across_road],
		[Vector3(0.0, 1.0, LOOP_HZ), road_runs_x, panel_along_road],
		[Vector3(-LOOP_HX, 1.0, 0.0), road_runs_z, panel_across_road],
		[Vector3(0.0, 1.0, -LOOP_HZ), road_runs_x, panel_along_road],
	]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.8, 1.0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in spots.size():
		var spot: Array = spots[i]
		var area := Area3D.new()
		area.name = "RaceCheckpoint%d" % i
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spot[1]
		shape.shape = box
		area.add_child(shape)
		area.position = spot[0]
		# Visual gate: a flat panel across the road, standing on the ground.
		var gate := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = spot[2]
		gate.mesh = gm
		gate.material_override = mat
		gate.position = Vector3(0.0, 1.0, 0.0)
		gate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area.add_child(gate)
		add_child(area)
		race_checkpoints.append({"area": area, "index": i})
