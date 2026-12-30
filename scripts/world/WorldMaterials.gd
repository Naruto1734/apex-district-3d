extends RefCounted
## Shared PBR materials for the world. One dedicated StandardMaterial3D per
## cropped tile, with the exact uv1_scale for that tile. No atlas sheets.

const ROOT := "res://textures/world/"
const ANISO := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
const MIP := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
const TEX = preload("res://scripts/TextureLibrary.gd")

static var _cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _glass_mats: Array = []
static var _lamp_mats: Array = []
static var _light_cone_mat: ShaderMaterial = null
static var _shadow_mat: StandardMaterial3D = null
static var _foliage_mats: Array = []
static var _wind_scale := 1.0
static var _night := 0.0
static var _road_mats: Array = []
static var _road_wetness := 0.0


static func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var full := ROOT + path + ".png"
	var t: Texture2D = null
	if ResourceLoader.exists(full):
		t = load(full) as Texture2D
	_tex_cache[path] = t
	return t


static func _base(family: String, folder: String, file: String, sx: float, sy: float, repeat: bool = true) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var path := folder + "/" + file
	mat.albedo_texture = _tex(path)
	mat.uv1_scale = Vector3(sx, sy, 1.0)
	mat.texture_filter = MIP
	mat.texture_repeat = repeat
	mat.normal_enabled = true
	mat.normal_texture = _tex(path + "_n")
	mat.roughness_texture = _tex(path + "_r")
	mat.roughness = 1.0
	match family:
		"glass":
			mat.metallic = 0.8
			mat.metallic_specular = 0.65
			mat.normal_scale = 0.45
			mat.emission_enabled = true
			mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			mat.emission = Color(1.0, 1.0, 1.0)
			mat.emission_texture = _tex(path + "_e")
			mat.emission_energy_multiplier = _night * 1.8
			_glass_mats.append(mat)
		"concrete":
			mat.metallic = 0.0
			mat.normal_scale = 0.9
		"brick":
			mat.metallic = 0.0
			mat.normal_scale = 1.0
		"corrugated":
			mat.metallic = 0.55
			mat.normal_scale = 1.0
		"adobe":
			mat.metallic = 0.0
			mat.normal_scale = 0.95
		"trim":
			mat.metallic = 0.4
			mat.normal_scale = 0.8
		"asphalt":
			mat.metallic = 0.0
			mat.normal_scale = 0.9
			mat.texture_filter = ANISO
		"gravel":
			mat.metallic = 0.0
			mat.normal_scale = 1.2
			mat.texture_filter = ANISO
		"sidewalk":
			mat.metallic = 0.0
			mat.normal_scale = 0.8
			# Cool grey concrete instead of warm beige.
			mat.albedo_color = Color(0.58, 0.61, 0.66)
			mat.texture_filter = ANISO
		"terrain":
			mat.metallic = 0.0
			mat.normal_enabled = true
			mat.normal_scale = 0.9
			# Object-space triplanar: chunk meshes are generated in world
			# coordinates at the origin, so local == world, and uv1_scale is
			# honoured (the world flag ignores uv1_scale in Compatibility).
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = false
			mat.uv1_triplanar_sharpness = 4.0
			mat.texture_filter = ANISO
	return mat


static func fam(family: String, folder: String, file: String, sx: float, sy: float) -> StandardMaterial3D:
	var key := "%s|%s|%s|%.5f|%.5f" % [family, folder, file, sx, sy]
	if _cache.has(key):
		return _cache[key]
	var mat := _base(family, folder, file, sx, sy)
	_cache[key] = mat
	return mat


## Plain wall materials (no baked windows): walls get real recessed windows.
static func wall(kind: String) -> StandardMaterial3D:
	match kind:
		"concrete":
			return fam("concrete", "buildings/concrete", "concrete_plain", 0.1, 0.1)
		"brick":
			return fam("brick", "buildings/brick", "brick_plain", 1.0 / 9.0, 1.0 / 9.0)
		"corrugated":
			return fam("corrugated", "buildings/corrugated", "corrugated_plain", 0.1, 1.0 / 7.0)
		"adobe":
			return fam("adobe", "buildings/adobe", "adobe_plain", 0.125, 0.125)
	return fam("concrete", "buildings/concrete", "concrete_plain", 0.1, 0.1)


static func glass_tile(i: int) -> StandardMaterial3D:
	var n := posmod(i - 1, 6) + 1
	return fam("glass", "buildings/glass", "glass_%02d" % n, 1.0 / 12.0, 1.0 / 10.5)


static func glass_facade(which: String, part: String) -> StandardMaterial3D:
	if part == "lobby":
		return fam("glass", "buildings/glass", "glass_facade_%s_lobby" % which, 1.0 / 12.0, 1.0 / 4.2)
	return fam("glass", "buildings/glass", "glass_facade_%s_upper" % which, 1.0 / 12.0, 1.0 / 10.5)


static func concrete_band(which: String, part: String) -> StandardMaterial3D:
	if part == "entry":
		return fam("concrete", "buildings/concrete", "concrete_apt_%s_entry" % which, 0.1, 1.0 / 4.2)
	return fam("concrete", "buildings/concrete", "concrete_apt_%s_upper" % which, 0.1, 1.0 / 10.5)


static func brick_band(which: String, part: String) -> StandardMaterial3D:
	if part == "shop":
		return fam("brick", "buildings/brick", "brick_com_%s_shop" % which, 1.0 / 9.0, 1.0 / 4.2)
	return fam("brick", "buildings/brick", "brick_com_%s_upper" % which, 1.0 / 9.0, 1.0 / 7.5)


static func warehouse_band(which: String, part: String) -> StandardMaterial3D:
	if part == "door":
		return fam("corrugated", "buildings/corrugated", "warehouse_%s_door" % which, 0.125, 1.0 / 4.6)
	return fam("corrugated", "buildings/corrugated", "warehouse_%s_upper" % which, 0.125, 1.0 / 4.2)


static func adobe_band(which: String, part: String) -> StandardMaterial3D:
	if part == "door":
		return fam("adobe", "buildings/adobe", "adobe_%s_door" % which, 0.125, 1.0 / 3.8)
	return fam("adobe", "buildings/adobe", "adobe_%s_upper" % which, 0.125, 1.0 / 4.4)


## Rooftop kit prop sprites: one crop mapped 0..1 on a small prop face.
static func sprite(name: String) -> StandardMaterial3D:
	var key := "sprite|" + name
	if _cache.has(key):
		return _cache[key]
	var folder := "buildings/trim"
	var path := folder + "/" + name
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex(path)
	mat.uv1_scale = Vector3(1, 1, 1)
	mat.texture_repeat = false
	mat.texture_filter = MIP
	mat.metallic = 0.4
	mat.roughness = 1.0
	mat.normal_enabled = true
	mat.normal_texture = _tex(path + "_n")
	mat.roughness_texture = _tex(path + "_r")
	_cache[key] = mat
	return mat


## Tinted copy of a plain wall material (roof decks, barn planks, trim paint).
static func tinted(key: String, kind: String, tint: Color, scale_mul: float = 1.0) -> StandardMaterial3D:
	var ck := "tint|" + key
	if _cache.has(ck):
		return _cache[ck]
	var base := wall(kind).duplicate() as StandardMaterial3D
	base.albedo_color = tint
	base.uv1_scale = wall(kind).uv1_scale * scale_mul
	_cache[ck] = base
	return base


## Wall material that multiplies albedo by the MultiMesh instance colour.
static func instance_tint(kind: String) -> StandardMaterial3D:
	var ck := "insttint|" + kind
	if _cache.has(ck):
		return _cache[ck]
	var m := wall(kind).duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1)
	_cache[ck] = m
	return m


static func roof_material() -> StandardMaterial3D:
	return tinted("roof_grey", "concrete", Color(0.62, 0.64, 0.68), 0.8)


static func roof_red() -> StandardMaterial3D:
	return tinted("roof_red", "concrete", Color(0.62, 0.32, 0.24), 0.8)


static func wood_material() -> StandardMaterial3D:
	return tinted("wood", "adobe", Color(0.62, 0.45, 0.30), 1.2)


static func barn_material() -> StandardMaterial3D:
	return tinted("barn", "corrugated", Color(0.66, 0.26, 0.20), 1.0)


static func crane_material() -> StandardMaterial3D:
	return tinted("crane_yellow", "concrete", Color(1.0, 0.76, 0.22), 1.0)


static func fresh_material() -> StandardMaterial3D:
	return tinted("concrete_light", "concrete", Color(1.12, 1.10, 1.05), 0.8)


static func flat(key: String, colour: Color, roughness: float = 0.8, metallic: float = 0.0, emission: float = 0.0) -> StandardMaterial3D:
	var ck := "flat|" + key
	if _cache.has(ck):
		return _cache[ck]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = roughness
	mat.metallic = metallic
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = colour
		mat.emission_energy_multiplier = 0.3 + _night * emission
		_lamp_mats.append(mat)
	_cache[ck] = mat
	return mat


## Foliage: wind vertex shader + leaf translucency (backlight) + subsurface
## scattering on Forward+. In Compatibility the BACKLIGHT term is the
## sunlight-through-leaves SSS approximation. `height` is the tree height in
## metres so the base stays planted and the crown bends most.
static func foliage(key: String, colour: Color, glow: Color, height: float = 7.0) -> ShaderMaterial:
	var ck := "foliage|" + key
	if _cache.has(ck):
		return _cache[ck]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/foliage_wind.gdshader")
	mat.set_shader_parameter("albedo_color", colour)
	mat.set_shader_parameter("backlight_color", glow)
	mat.set_shader_parameter("tree_height", height)
	mat.set_shader_parameter("wind_scale", _wind_scale)
	_foliage_mats.append(mat)
	_cache[ck] = mat
	return mat


## Graphics preset hook: global wind strength for all foliage materials.
static func set_wind_strength(factor: float) -> void:
	_wind_scale = clampf(factor, 0.0, 2.0)
	for mat in _foliage_mats:
		(mat as ShaderMaterial).set_shader_parameter("wind_scale", _wind_scale)


## Scan-style rock material: high-detail PBR rock maps with object-space
## triplanar projection (used by the displaced high-poly rock mesh).
static func rock_scan() -> StandardMaterial3D:
	var ck := "rock_scan"
	if _cache.has(ck):
		return _cache[ck]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.86, 0.86)
	mat.albedo_texture = _tex("terrain/rocky_cliff")
	mat.normal_enabled = true
	mat.normal_texture = _tex("terrain/rocky_cliff_n")
	mat.normal_scale = 1.15
	mat.roughness_texture = _tex("terrain/rocky_cliff_r")
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_triplanar_sharpness = 4.0
	mat.uv1_scale = Vector3(0.42, 0.42, 0.42)
	mat.texture_filter = ANISO
	_cache[ck] = mat
	return mat


## Fake volumetric light shaft material (additive cone under each street lamp).
static func light_cone_material() -> ShaderMaterial:
	if _light_cone_mat == null:
		_light_cone_mat = ShaderMaterial.new()
		_light_cone_mat.shader = preload("res://shaders/light_cone.gdshader")
		_light_cone_mat.set_shader_parameter("night", _night)
	return _light_cone_mat


## Soft dark blob used as contact ambient occlusion under cars and props.
static func contact_shadow_material() -> StandardMaterial3D:
	if _shadow_mat != null:
		return _shadow_mat
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.02, 0.025, 0.035, 0.46)
	mat.albedo_texture = TEX.smoke()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.disable_fog = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_shadow_mat = mat
	return mat


static func dark() -> StandardMaterial3D:
	return flat("dark", Color(0.11, 0.12, 0.14), 0.72, 0.1)


static func rubber() -> StandardMaterial3D:
	return flat("rubber", Color(0.06, 0.06, 0.07), 0.92, 0.0)


static func lamp_warm() -> StandardMaterial3D:
	return flat("lamp_warm", Color(1.0, 0.86, 0.60), 0.4, 0.0, 2.4)


static func signal_red() -> StandardMaterial3D:
	return flat("signal_red", Color(1.0, 0.18, 0.12), 0.4, 0.0, 1.6)


static func signal_yellow() -> StandardMaterial3D:
	return flat("signal_yellow", Color(1.0, 0.78, 0.16), 0.4, 0.0, 1.2)


static func signal_green() -> StandardMaterial3D:
	return flat("signal_green", Color(0.2, 0.95, 0.45), 0.4, 0.0, 1.4)


## Dark aggregate road shader material. `width` is the carriageway width in
## metres (0 = no tyre tracks, e.g. intersection pads). `across_norm` = 1 when
## UV.x spans 0..1 across the road; 0 when UV.x is metres from the centre
## (runway).
static func _road_shader(key: String, width: float, across_norm: float) -> ShaderMaterial:
	var ck := "roadshader|" + key
	if _cache.has(ck):
		return _cache[ck]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/road_wetness_pbr.gdshader")
	mat.set_shader_parameter("aggregate_albedo", _tex("roads/asphalt_aggregate"))
	mat.set_shader_parameter("aggregate_normal", _tex("roads/asphalt_aggregate_n"))
	mat.set_shader_parameter("dry_color", Color8(0x23, 0x26, 0x2b))
	mat.set_shader_parameter("damp_color", Color8(0x14, 0x17, 0x1c))
	mat.set_shader_parameter("metallic", 0.0)
	mat.set_shader_parameter("roughness_dry", 0.78)
	mat.set_shader_parameter("roughness_track", 0.22)
	mat.set_shader_parameter("roughness_wet", 0.12)
	mat.set_shader_parameter("wetness", _road_wetness)
	mat.set_shader_parameter("road_width", width)
	mat.set_shader_parameter("road_half", width * 0.5)
	mat.set_shader_parameter("across_norm", across_norm)
	_road_mats.append(mat)
	_cache[ck] = mat
	return mat


## Road surfaces. Paved kinds use the calibrated dark aggregate shader.
## U runs across the carriageway (0..1) or in metres for the runway material;
## V is distance in metres.
static func road(kind: String, width: float = -1.0, across_norm: float = 1.0) -> Material:
	match kind:
		"gravel":
			return fam("gravel", "roads", "gravel_dirt", 1.0, 1.0 / 6.0)
		"sidewalk":
			return fam("sidewalk", "roads", "sidewalk", 1.0 / 3.0, 1.0 / 3.0)
		"kerb":
			return curb()
		"highway":
			var hw: float = 18.0 if width <= 0.0 else width
			return _road_shader("highway_%.1f" % hw, hw, 1.0)
		"runway":
			return _road_shader("runway", 45.0, 0.0)
		"pad":
			return _road_shader("pad", 0.0, 1.0)
		"cracked":
			var cw: float = width if width > 0.0 else 8.4
			return _road_shader("cracked_%.1f" % cw, cw, across_norm)
	return _road_shader("cracked_8.4", 8.4, 1.0)


## Beveled concrete kerb: #6c7075 with fine concrete normal detail.
static func curb() -> StandardMaterial3D:
	var ck := "curb"
	if _cache.has(ck):
		return _cache[ck]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color8(0x6c, 0x70, 0x75)
	mat.metallic = 0.0
	mat.roughness = 0.94
	mat.roughness_texture = _tex("roads/kerb_face_r")
	mat.normal_enabled = true
	mat.normal_texture = _tex("roads/kerb_face_n")
	mat.normal_scale = 0.55
	mat.uv1_scale = Vector3(0.5, 1.0, 1.0)
	mat.texture_filter = ANISO
	_cache[ck] = mat
	return mat


## Rain wetness 0..1 for every road material (puddles, glossy tracks).
static func set_road_wetness(w: float) -> void:
	_road_wetness = clampf(w, 0.0, 1.0)
	for m in _road_mats:
		(m as ShaderMaterial).set_shader_parameter("wetness", _road_wetness)


## Crisp road marking overlay. Off-white #d8dce0, muted yellow #c99a2e.
static func marking(name: String) -> ShaderMaterial:
	var ck := "marking|" + name
	if _cache.has(ck):
		return _cache[ck]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/road_marking.gdshader")
	mat.set_shader_parameter("mask_texture", _tex("roads/markings/" + name))
	if name.find("yellow") >= 0 or name.find("centre") >= 0:
		mat.set_shader_parameter("marking_color", Color8(0xc9, 0x9a, 0x2e))
	else:
		mat.set_shader_parameter("marking_color", Color8(0xd8, 0xdc, 0xe0))
	_cache[ck] = mat
	return mat


## Terrain: splat mapping (base biome blended with rock detail on slopes and
## noise patches), triplanar texture mapping and parallax occlusion mapping in
## shaders/terrain_splat.gdshader. The urban surface stays a plain road map.
static func terrain(key: String) -> Material:
	var ck := "terrain|" + key
	if _cache.has(ck):
		return _cache[ck]
	if key == "urban":
		# City lots, docks and apron share the dark aggregate road shader, so no
		# washed-out beige surface shows between or around the roads.
		var umat: ShaderMaterial = _road_shader("urban_ground", 0.0, 1.0)
		umat.set_shader_parameter("tile_scale", 0.34)
		_cache[ck] = umat
		return umat
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/terrain_splat.gdshader")
	var path := "terrain/" + key
	mat.set_shader_parameter("base_albedo", _tex(path))
	mat.set_shader_parameter("base_normal", _tex(path + "_n"))
	mat.set_shader_parameter("base_roughness", _tex(path + "_r"))
	mat.set_shader_parameter("detail_albedo", _tex("terrain/rocky_cliff"))
	mat.set_shader_parameter("detail_normal", _tex("terrain/rocky_cliff_n"))
	mat.set_shader_parameter("detail_roughness", _tex("terrain/rocky_cliff_r"))
	mat.set_shader_parameter("uv_scale", 0.09)
	mat.set_shader_parameter("detail_scale", 0.21)
	_cache[ck] = mat
	return mat


## Flat-colour material for far imposter shells and merged skylines.
static func imposter(key: String, colour: Color) -> StandardMaterial3D:
	var ck := "imposter|" + key
	if _cache.has(ck):
		return _cache[ck]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_cache[ck] = mat
	return mat


static func set_night(factor: float) -> void:
	_night = clampf(factor, 0.0, 1.0)
	for mat in _glass_mats:
		mat.emission_energy_multiplier = _night * 1.8
	for mat in _lamp_mats:
		mat.emission_energy_multiplier = 0.25 + _night * 2.2
	if _light_cone_mat != null:
		_light_cone_mat.set_shader_parameter("night", _night)
