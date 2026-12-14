extends Node3D
## Builds the whole test arena from primitives, so the project has no binary art.
##
## Layout: one rounded-rectangle road loop on a flat asphalt lot.
##   - right straight  -> Speed Trap gates
##   - top-right corner -> Drift Zone
##   - inside the loop  -> Garage / Shop pad
##
## Road geometry is visual only. The flat ground collider under it handles physics.

const LOOP_HX := 34.0    # centreline half size on X
const LOOP_HZ := 44.0     # centreline half size on Z
const CORNER_R := 14.0    # corner radius
const ROAD_W := 13.0      # road width
const ARENA_HALF := 110.0 # outer wall distance

# Open stunt arena on the right side of the lot, outside the road loop.
const STUNT_CENTER := Vector3(78.0, 0.0, 0.0)
const STUNT_HALF := Vector3(23.0, 0.0, 34.0)

const TEX = preload("res://scripts/TextureLibrary.gd")

var drift_zone: Node3D
var speed_trap: Node3D
var garage_pad: Node3D
var car = null

# Where the car starts, and which way it faces (radians, around Y).
var car_spawn := Vector3(LOOP_HX, 1.4, -26.0)
var car_heading := PI

# One small window pattern, made once and shared by all city buildings.
var _facade_texture: ImageTexture


func _ready() -> void:
	_build_facade_texture()
	_build_ground()
	_build_road()
	_build_walls()
	_build_city()
	_build_stunt_arena()
	_build_speed_trap()
	_build_drift_zone()
	_build_garage_pad()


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
	box.size = Vector3(ARENA_HALF * 2.0, 1.0, ARENA_HALF * 2.0)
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
	ground_material.uv1_scale = Vector3(46.0, 46.0, 1.0)
	ground_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mesh_instance.material_override = ground_material
	body.add_child(mesh_instance)

	body.position.y = -0.5
	add_child(body)


func _build_road() -> void:
	var points := _loop_centerline()
	var offsets := _miter_offsets(points)

	# Road surface: one quad per centreline segment, joined with miter offsets so
	# there are no gaps on the inside of a corner.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance := 0.0
	for i in points.size() - 1:
		var segment: float = points[i].distance_to(points[i + 1])
		if segment < 0.01:
			continue
		var v0: float = distance / 4.0
		var v1: float = (distance + segment) / 4.0
		distance += segment
		var p0 := _edge_point(points, offsets, i, ROAD_W * 0.5, 0.08)
		var p1 := _edge_point(points, offsets, i + 1, ROAD_W * 0.5, 0.08)
		var p2 := _edge_point(points, offsets, i + 1, -ROAD_W * 0.5, 0.08)
		var p3 := _edge_point(points, offsets, i, -ROAD_W * 0.5, 0.08)
		_tri_uv(surface, p0, p1, p2, Vector2(0.0, v0), Vector2(0.0, v1), Vector2(3.0, v1))
		_tri_uv(surface, p0, p2, p3, Vector2(0.0, v0), Vector2(3.0, v1), Vector2(3.0, v0))
	surface.generate_normals()

	var road := MeshInstance3D.new()
	road.mesh = surface.commit()
	# Dark, slightly glossy asphalt with grain. The UVs above repeat the small
	# texture along the loop, so the surface stays sharp without a big image.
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
	_stripe(points, offsets, ROAD_W * 0.5 + 0.45, 0.45, Color(1, 1, 1), false, kerb_material, 0.14)
	_stripe(points, offsets, -(ROAD_W * 0.5 + 0.45), 0.45, Color(1, 1, 1), false, kerb_material, 0.14)

	# Centre line and edge lines make the loop easy to read at speed.
	_stripe(points, offsets, 0.0, 0.30, Color(0.52, 0.51, 0.46), true)
	_stripe(points, offsets, ROAD_W * 0.5 - 0.45, 0.16, Color(0.52, 0.52, 0.49), false)
	_stripe(points, offsets, -(ROAD_W * 0.5 - 0.45), 0.16, Color(0.52, 0.52, 0.49), false)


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


## A flat painted stripe along the loop. UVs run along the loop, so a texture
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
	var wall_size := Vector3(ARENA_HALF * 2.0, 3.0, 2.0)
	# Concrete texture with a repeat over each wall, so the long faces are not
	# one flat colour from the car's low camera.
	var wall_material := _material(colour, false, 0.9)
	wall_material.albedo_texture = TEX.concrete()
	wall_material.uv1_scale = Vector3(ARENA_HALF * 2.0 / 6.0, 1.0, 1.0)
	wall_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var wall_south := _solid_box(Vector3(0.0, 1.5, -ARENA_HALF), wall_size, colour, wall_material)
	var wall_north := _solid_box(Vector3(0.0, 1.5, ARENA_HALF), wall_size, colour, wall_material)
	var wall_west := _solid_box(Vector3(-ARENA_HALF, 1.5, 0.0), Vector3(2.0, 3.0, ARENA_HALF * 2.0), colour, wall_material)
	var wall_east := _solid_box(Vector3(ARENA_HALF, 1.5, 0.0), Vector3(2.0, 3.0, ARENA_HALF * 2.0), colour, wall_material)

	# A warm trim line along the top of each wall frames the lot.
	var trim := Color(0.95, 0.52, 0.18)
	for wall in [wall_south, wall_north, wall_west, wall_east]:
		var bounds: Vector3 = wall_size if wall in [wall_south, wall_north] else Vector3(2.0, 3.0, ARENA_HALF * 2.0)
		_visual_box(
			wall.position + Vector3(0.0, 1.55, 0.0),
			Vector3(bounds.x + 0.06, 0.18, bounds.z + 0.06),
			trim,
			true,
			_material(trim, true, 0.5, 0.0, 0.9)
		)


# ------------------------------------------------------------------- city --

## A 64 x 64 window pattern for the building faces. One shared texture keeps the
## city cheap: no big maps, no shader, and the texture stays in GPU memory once.
func _build_facade_texture() -> void:
	var size := 64
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	# Concrete frame. It stays a little below white, so the paint colour of each
	# building still shows through and the city does not wash out in the fog.
	image.fill(Color(0.80, 0.81, 0.84))

	# 4 x 4 windows, each with a dark glass pane and a thin frame.
	var cell := size / 4
	for row in 4:
		for col in 4:
			var x := col * cell + 3
			var y := row * cell + 4
			var w := cell - 6
			var h := cell - 8
			image.fill_rect(Rect2i(x, y, w, h), Color(0.30, 0.38, 0.50))
			# A small lighter band sells the glass without extra geometry.
			image.fill_rect(Rect2i(x, y, w, maxi(h / 4, 1)), Color(0.46, 0.56, 0.68))

	image.generate_mipmaps()
	_facade_texture = ImageTexture.create_from_image(image)


## Simple city blocks around the lot. Windows come from one shared texture.
## The right side stays open for the stunt arena.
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

	var slots: Array[Vector3] = []
	# Left block, full length.
	for x in [-98.0, -76.0, -56.0]:
		for z in range(-96, 97, 22):
			slots.append(Vector3(x, 0.0, float(z)))
	# Right block, but leave the middle free for the stunt arena.
	for x in [56.0, 78.0, 98.0]:
		for z in range(-96, 97, 22):
			if absf(float(z)) < 42.0:
				continue
			slots.append(Vector3(x, 0.0, float(z)))
	# Top and bottom rows.
	for z in [62.0, 84.0, 104.0]:
		for x in range(-38, 39, 19):
			slots.append(Vector3(float(x), 0.0, z))
			slots.append(Vector3(float(x), 0.0, -z))

	var trim_count := 0
	for slot in slots:
		var width := rng.randf_range(12.0, 18.0)
		var depth := rng.randf_range(12.0, 18.0)
		var height := rng.randf_range(7.0, 30.0)
		var colour: Color = palette[rng.randi_range(0, palette.size() - 1)]
		colour = colour.lightened(rng.randf_range(0.0, 0.10))

		# Each block gets its own sheen: matte concrete, glossy glass tower or a
		# metal roof. Varied roughness is what makes the skyline read in 3D.
		var facade := _material(colour, false, rng.randf_range(0.50, 0.92), rng.randf_range(0.0, 0.30))
		facade.albedo_texture = _facade_texture
		facade.uv1_scale = Vector3(maxf(1.0, width / 5.0), maxf(1.0, height / 5.0), 1.0)
		facade.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

		var body := _solid_box(slot + Vector3(0.0, height * 0.5, 0.0), Vector3(width, height, depth), colour, facade)
		body.name = "Building%02d" % int(slot.x + slot.z)
		# Small roof block, so the skyline is not a row of flat tops.
		_visual_box(
			slot + Vector3(0.0, height + 1.2, 0.0),
			Vector3(width * 0.45, 2.4, depth * 0.45),
			colour.lightened(0.15)
		)
		# Some roofs are metal, which catches a different highlight than concrete.
		_visual_box(
			slot + Vector3(0.0, height + 0.1, 0.0),
			Vector3(width + 0.1, 0.2, depth + 0.1),
			colour.lightened(0.22),
			false,
			_material(colour.lightened(0.22), false, 0.35, 0.45)
		)
		# Neon roof trim on every third block: a clear landmark and a colour pop.
		if trim_count % 3 == 1:
			var neon: Color = neon_colors[rng.randi_range(0, neon_colors.size() - 1)]
			_visual_box(
				slot + Vector3(0.0, height + 2.5, 0.0),
				Vector3(width * 1.02, 0.22, depth * 1.02),
				neon,
				true,
				_material(neon, true, 0.5, 0.0, 1.0)
			)
		trim_count += 1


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

	# Edge markers every few metres: easy to see, no colliders.
	var marker_colors: Array[Color] = [
		Color(1.0, 0.52, 0.12),
		Color(1.0, 0.82, 0.20),
	]
	var index := 0
	for z in range(-34, 35, 8):
		var colour: Color = marker_colors[index % marker_colors.size()]
		var marker_mat := _material(colour, true, 0.55, 0.0, 0.65)
		_visual_box(STUNT_CENTER + Vector3(-STUNT_HALF.x, 0.65, float(z)), Vector3(0.55, 1.3, 0.55), colour, true, marker_mat)
		_visual_box(STUNT_CENTER + Vector3(STUNT_HALF.x, 0.65, float(z)), Vector3(0.55, 1.3, 0.55), colour, true, marker_mat)
		index += 1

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

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_quad(surface, low_left, low_right, high_right, high_left, inside)          # slope
	_quad(surface, high_left, high_right, high_right_base, high_left_base, inside)  # back
	_quad(surface, low_left, high_left, high_left_base, low_left_base, inside)  # side
	_quad(surface, low_right, high_right, high_right_base, low_right_base, inside)
	_quad(surface, low_left, low_right, low_right_base, low_left_base, inside)
	_quad(surface, low_left_base, low_right_base, high_right_base, high_left_base, inside)
	surface.generate_normals()

	var body := StaticBody3D.new()
	body.name = "StuntRamp"
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = surface.commit()
	# Matte paint keeps the ramp colour readable instead of sky-coloured.
	mesh_instance.material_override = _material(colour, false, 0.72, 0.0)
	body.add_child(mesh_instance)

	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([
		low_left, low_right, high_left, high_right,
		low_left_base, low_right_base, high_left_base, high_right_base,
	])
	shape.shape = hull
	body.add_child(shape)

	# Bright edge strip, on the slope at the top edge, so it tilts with the ramp.
	var lip := MeshInstance3D.new()
	var lip_mesh := BoxMesh.new()
	lip_mesh.size = Vector3(width * 0.90, 0.08, 0.5)
	lip.mesh = lip_mesh
	lip.material_override = _material(Color(0.98, 0.92, 0.72), true, 0.5, 0.0, 0.9)
	var lip_z := high_z - dir * 0.4
	var lip_y := low_y + (high_y - low_y) * ((lip_z - low_z) / (high_z - low_z))
	lip.position = Vector3(0.0, lip_y - 0.02, lip_z)
	lip.rotation.x = -dir * angle
	body.add_child(lip)

	body.position = pos
	add_child(body)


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


## Every place a coin can appear: around the road, in the arena and in the city.
func coin_spots() -> Array[Vector3]:
	var spots: Array[Vector3] = []

	# Coins on the racing line, so a lap always has something to pick up.
	var line := _loop_centerline()
	var i := 1
	while i < line.size() - 1:
		var point: Vector2 = line[i]
		spots.append(Vector3(point.x, 0.2, point.y))
		i += 4

	# Arena grid.
	for x in [-14.0, 0.0, 14.0]:
		for z in [-24.0, 0.0, 20.0]:
			spots.append(STUNT_CENTER + Vector3(x, 0.2, z))

	# City streets: two lines down the left block and the bottom row.
	for z in range(-80, 81, 24):
		spots.append(Vector3(-66.0, 0.2, float(z)))
	for x in range(-30, 31, 20):
		spots.append(Vector3(float(x), 0.2, 52.0))

	return spots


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
