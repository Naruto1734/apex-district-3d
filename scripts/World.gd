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
