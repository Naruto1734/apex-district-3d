extends RefCounted
## Flat sea / reservoir plane at world y = WATER_Y.

const C = preload("res://scripts/world/MapConfig.gd")


static func build() -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(7000.0, 7000.0)
	# Grid for gentle vertex swell displacement in the water shader.
	pm.subdivide_width = 48
	pm.subdivide_depth = 48
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/world_water.gdshader")
	pm.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "Water"
	mi.mesh = pm
	mi.position = Vector3(0, C.WATER_Y, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 0.0
	return mi
