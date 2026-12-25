extends RefCounted
## Low-detail far chunk: coarse terrain mesh + merged flat-colour skyline prisms.
## No colliders. Meshes are cached per chunk so re-entering the far ring is instant.

const C = preload("res://scripts/world/MapConfig.gd")
const WMat = preload("res://scripts/world/WorldMaterials.gd")
const Geo = preload("res://scripts/world/Geo.gd")

# key -> [slot, width, depth, [heights per variant]]
const SKYLINE := {
	"glass_tower": ["tower", 26.0, 26.0, [64.0, 106.0, 152.0]],
	"apartment": ["mid", 20.0, 14.0, [30.0, 33.0, 36.0]],
	"brick_row": ["low", 14.0, 12.0, [15.0, 19.0]],
	"industrial_office": ["ind", 22.0, 16.0, [22.0]],
	"warehouse": ["ind", 40.0, 24.0, [12.0]],
	"factory": ["ind", 46.0, 28.0, [16.0]],
	"silo_bank": ["ind", 46.0, 12.0, [24.0]],
	"tank_farm": ["ind", 26.0, 12.0, [14.0]],
	"stadium": ["mid", 64.0, 52.0, [22.0]],
	"hangar": ["ind", 34.0, 28.0, [13.0]],
	"control_tower": ["mid", 10.0, 10.0, [26.0]],
	"barracks": ["low", 20.0, 10.0, [6.0]],
	"radar": ["ind", 8.0, 8.0, [13.0]],
	"adobe_house": ["low", 13.0, 10.0, [5.0]],
	"adobe_house2": ["low", 16.0, 11.0, [6.0]],
	"ruin": ["low", 14.0, 12.0, [7.0]],
	"quarry_hopper": ["ind", 12.0, 10.0, [16.0]],
	"dustbowl_shed": ["low", 9.0, 7.0, [5.0]],
	"farmhouse": ["low", 15.0, 11.0, [8.0]],
	"barn": ["low", 16.0, 12.0, [9.0]],
	"silo_small": ["ind", 4.0, 4.0, [15.0]],
	"water_tower": ["ind", 5.0, 5.0, [18.0]],
	"research_station": ["mid", 22.0, 16.0, [9.0]],
	"cabin_lodge": ["low", 14.0, 11.0, [7.0]],
	"lookout_tower": ["mid", 6.0, 6.0, [17.0]],
	"lighthouse": ["mid", 6.0, 6.0, [30.0]],
	"crane": ["ind", 6.0, 8.0, [24.0]],
}

var terrain = null
var roads = null
var layout = null
var _mesh_cache: Dictionary = {}


func setup(tb, rn, zl) -> void:
	terrain = tb
	roads = rn
	layout = zl


func build(c: Vector2i) -> Node3D:
	var node := Node3D.new()
	node.name = "Far_%d_%d" % [c.x, c.y]
	if not _mesh_cache.has(c):
		_mesh_cache[c] = {
			"terrain": terrain.build_chunk_mesh(c, false),
			"skyline": _skyline_mesh(c),
		}
	var entry: Dictionary = _mesh_cache[c]
	var tmi := MeshInstance3D.new()
	tmi.name = "TerrainFar"
	tmi.mesh = entry.terrain
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(tmi)
	var sky: ArrayMesh = entry.skyline
	if sky != null:
		var smi := MeshInstance3D.new()
		smi.name = "Skyline"
		smi.mesh = sky
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(smi)
	return node


func _skyline_mesh(c: Vector2i) -> ArrayMesh:
	var plan: Dictionary = layout.plan(c, terrain, roads, 0.0)
	if plan.buildings.is_empty():
		return null
	var g := Geo.new()
	for b in plan.buildings:
		var key: String = b.key
		if not SKYLINE.has(key):
			continue
		var spec: Array = SKYLINE[key]
		var heights: Array = spec[3]
		var h: float = float(heights[clampi(int(b.variant), 0, heights.size() - 1)])
		var w: float = float(spec[1])
		var d: float = float(spec[2])
		g.box(String(spec[0]), Vector3(b.x, float(b.y) + h * 0.5, b.z), Vector3(w, h, d), float(b.rot))
	if g.is_empty():
		return null
	var mats := {
		"tower": WMat.imposter("far_tower", Color(0.56, 0.63, 0.72)),
		"mid": WMat.imposter("far_mid", Color(0.67, 0.65, 0.61)),
		"low": WMat.imposter("far_low", Color(0.62, 0.50, 0.40)),
		"ind": WMat.imposter("far_ind", Color(0.56, 0.58, 0.61)),
	}
	return g.to_mesh(mats)
