extends RefCounted
## Shared PBR materials for the world. One dedicated StandardMaterial3D per
## cropped tile, with the exact uv1_scale for that tile. No atlas sheets.

const ROOT := "res://textures/world/"
const ANISO := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
const MIP := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

static var _cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _glass_mats: Array = []
static var _lamp_mats: Array = []
static var _night := 0.0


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


## Road surfaces. U runs across the carriageway (0..1) or in metres for the
## runway material; V is distance in metres, repeating every tile length.
static func road(kind: String) -> StandardMaterial3D:
	match kind:
		"highway":
			return fam("asphalt", "roads", "asphalt_highway", 1.0, 1.0 / 12.0)
		"cracked":
			return fam("asphalt", "roads", "cracked_street", 1.0, 1.0 / 10.0)
		"gravel":
			return fam("gravel", "roads", "gravel_dirt", 1.0, 1.0 / 6.0)
		"runway":
			return fam("asphalt", "roads", "asphalt_runway", 1.0 / 8.0, 1.0 / 8.0)
		"sidewalk":
			return fam("sidewalk", "roads", "sidewalk", 1.0 / 3.0, 1.0 / 3.0)
		"kerb":
			return fam("sidewalk", "roads", "kerb_face", 0.5, 1.0)
		"pad":
			return fam("asphalt", "roads", "cracked_street", 1.0, 1.0)
	return fam("asphalt", "roads", "cracked_street", 1.0, 1.0 / 10.0)


static func marking(name: String) -> StandardMaterial3D:
	var ck := "marking|" + name
	if _cache.has(ck):
		return _cache[ck]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex("roads/markings/" + name)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = ANISO
	mat.texture_repeat = false
	mat.uv1_scale = Vector3(1, 1, 1)
	_cache[ck] = mat
	return mat


## Terrain: UV1 triplanar, world space, so cliffs and slopes never stretch.
static func terrain(key: String) -> StandardMaterial3D:
	var ck := "terrain|" + key
	if _cache.has(ck):
		return _cache[ck]
	var mat: StandardMaterial3D
	match key:
		"desert_sand":
			mat = _base("terrain", "terrain", "desert_sand", 0.09, 0.09)
		"grassy_plains":
			mat = _base("terrain", "terrain", "grassy_plains", 0.09, 0.09)
		"rocky_cliff":
			mat = _base("terrain", "terrain", "rocky_cliff", 0.09, 0.09)
		_:
			mat = _base("asphalt", "roads", "cracked_street", 0.09, 0.09)
			mat.uv1_triplanar = true
			mat.uv1_triplanar_sharpness = 4.0
			mat.normal_enabled = true
			mat.texture_filter = ANISO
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
