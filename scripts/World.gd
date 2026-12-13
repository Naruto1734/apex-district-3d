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

var drift_zone: Node3D
var speed_trap: Node3D
var garage_pad: Node3D
var car = null

# Where the car starts, and which way it faces (radians, around Y).
var car_spawn := Vector3(LOOP_HX, 1.4, -26.0)
var car_heading := PI


func _ready() -> void:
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
	mesh_instance.material_override = _material(Color(0.20, 0.21, 0.23))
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
	for i in points.size() - 1:
		if points[i].distance_to(points[i + 1]) < 0.01:
			continue
		var p0 := _edge_point(points, offsets, i, ROAD_W * 0.5, 0.08)
		var p1 := _edge_point(points, offsets, i + 1, ROAD_W * 0.5, 0.08)
		var p2 := _edge_point(points, offsets, i + 1, -ROAD_W * 0.5, 0.08)
		var p3 := _edge_point(points, offsets, i, -ROAD_W * 0.5, 0.08)
		_triangle(surface, p0, p1, p2)
		_triangle(surface, p0, p2, p3)
	surface.generate_normals()

	var road := MeshInstance3D.new()
	road.mesh = surface.commit()
	var road_material := _material(Color(0.09, 0.09, 0.10))
	road_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	road.material_override = road_material
	add_child(road)

	# Centre line and edge lines make the loop easy to read at speed.
	_stripe(points, offsets, 0.0, 0.30, Color(0.85, 0.85, 0.78), true)
	_stripe(points, offsets, ROAD_W * 0.5 - 0.45, 0.16, Color(0.75, 0.75, 0.70), false)
	_stripe(points, offsets, -(ROAD_W * 0.5 - 0.45), 0.16, Color(0.75, 0.75, 0.70), false)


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


## A flat painted stripe along the loop.
func _stripe(points: Array, offsets: Array, lateral: float, half_width: float, colour: Color, dashed: bool) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 2 if dashed else 1
	for i in range(0, points.size() - 1, step):
		if points[i].distance_to(points[i + 1]) < 0.01:
			continue
		var p0 := _edge_point(points, offsets, i, lateral + half_width, 0.11)
		var p1 := _edge_point(points, offsets, i + 1, lateral + half_width, 0.11)
		var p2 := _edge_point(points, offsets, i + 1, lateral - half_width, 0.11)
		var p3 := _edge_point(points, offsets, i, lateral - half_width, 0.11)
		_triangle(surface, p0, p1, p2)
		_triangle(surface, p0, p2, p3)
	surface.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = surface.commit()
	instance.material_override = _material(colour, false)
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


# ------------------------------------------------------------------- walls --

func _build_walls() -> void:
	var colour := Color(0.32, 0.33, 0.36)
	var wall_size := Vector3(ARENA_HALF * 2.0, 3.0, 2.0)
	_solid_box(Vector3(0.0, 1.5, -ARENA_HALF), wall_size, colour)
	_solid_box(Vector3(0.0, 1.5, ARENA_HALF), wall_size, colour)
	_solid_box(Vector3(-ARENA_HALF, 1.5, 0.0), Vector3(2.0, 3.0, ARENA_HALF * 2.0), colour)
	_solid_box(Vector3(ARENA_HALF, 1.5, 0.0), Vector3(2.0, 3.0, ARENA_HALF * 2.0), colour)


# ------------------------------------------------------------------- city --

## Simple city blocks around the lot: boxes with colliders, no textures.
## The right side stays open for the stunt arena.
func _build_city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261213
	var palette: Array[Color] = [
		Color(0.30, 0.32, 0.38), Color(0.36, 0.35, 0.33),
		Color(0.25, 0.29, 0.34), Color(0.40, 0.38, 0.40),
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

	for slot in slots:
		var width := rng.randf_range(12.0, 18.0)
		var depth := rng.randf_range(12.0, 18.0)
		var height := rng.randf_range(7.0, 30.0)
		var colour: Color = palette[rng.randi_range(0, palette.size() - 1)]
		colour = colour.lightened(rng.randf_range(0.0, 0.08))

		var body := _solid_box(slot + Vector3(0.0, height * 0.5, 0.0), Vector3(width, height, depth), colour)
		body.name = "Building%02d" % int(slot.x + slot.z)
		# Small roof block, so the skyline is not a row of flat tops.
		_visual_box(
			slot + Vector3(0.0, height + 1.2, 0.0),
			Vector3(width * 0.45, 2.4, depth * 0.45),
			colour.lightened(0.15)
		)


## Open area for jumps and slides. Marked, but not walled, so it is easy to enter.
func _build_stunt_arena() -> void:
	var pad := _visual_box(
		STUNT_CENTER + Vector3(0.0, 0.03, 0.0),
		Vector3(STUNT_HALF.x * 2.0, 0.06, STUNT_HALF.z * 2.0),
		Color(0.16, 0.17, 0.20)
	)
	pad.name = "StuntFloor"

	# Edge markers every few metres: easy to see, no colliders.
	var marker := Color(1.0, 0.55, 0.15)
	for z in range(-34, 35, 8):
		_visual_box(STUNT_CENTER + Vector3(-STUNT_HALF.x, 0.6, float(z)), Vector3(0.5, 1.2, 0.5), marker, true)
		_visual_box(STUNT_CENTER + Vector3(STUNT_HALF.x, 0.6, float(z)), Vector3(0.5, 1.2, 0.5), marker, true)

	# Ramps, laid along the Z axis so the player can hit them from the road.
	_ramp(STUNT_CENTER + Vector3(-10.0, 0.0, -14.0), Vector3(9.0, 2.6, 14.0), -11.0)
	_ramp(STUNT_CENTER + Vector3(9.0, 0.0, 10.0), Vector3(9.0, 2.2, 12.0), 10.0)
	_ramp(STUNT_CENTER + Vector3(0.0, 0.0, 24.0), Vector3(14.0, 3.2, 16.0), -9.0)

	# A few crates to dodge and knock about.
	for i in 3:
		var base := STUNT_CENTER + Vector3(12.0, 0.0, -22.0 + i * 2.2)
		_solid_box(base + Vector3(0.0, 0.9, 0.0), Vector3(1.8, 1.8, 1.8), Color(0.45, 0.30, 0.16))
		_solid_box(base + Vector3(0.0, 2.7, 0.0), Vector3(1.5, 1.5, 1.5), Color(0.52, 0.36, 0.20))

	var label := Label3D.new()
	label.text = "STUNT ARENA"
	label.font_size = 96
	label.pixel_size = 0.02
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1.0, 0.65, 0.3)
	label.position = STUNT_CENTER + Vector3(0.0, 6.0, -8.0)
	add_child(label)


## A tilted solid box that acts as a jump ramp.
func _ramp(pos: Vector3, size: Vector3, degrees: float) -> void:
	var body := _solid_box(pos + Vector3(0.0, size.y * 0.5 - 0.4, 0.0), size, Color(0.30, 0.33, 0.40))
	body.rotation.x = deg_to_rad(degrees)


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

func _material(colour: Color, emissive: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 0.85
	if emissive:
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = 1.4
	return material


## A visible box that also has a collider.
func _solid_box(pos: Vector3, size: Vector3, colour: Color) -> StaticBody3D:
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
	mesh_instance.material_override = _material(colour)
	body.add_child(mesh_instance)

	body.position = pos
	add_child(body)
	return body


## A visible box with no collider (posts, signs, markers).
func _visual_box(pos: Vector3, size: Vector3, colour: Color, emissive: bool = false) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	mesh_instance.material_override = _material(colour, emissive)
	mesh_instance.position = pos
	add_child(mesh_instance)
	return mesh_instance
