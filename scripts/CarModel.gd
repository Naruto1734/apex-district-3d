extends RefCounted
## CarModel.gd: builds the sculpted low-poly 3D body for each of the eight cars.
##
## Conventions (car local space): nose at -Z, tail at +Z, +Y up, ground at
## y = -0.40. Every car is a lofted hull of cross sections [z, top y, top half
## width, bottom half width, bottom y] with a separate dark-glass greenhouse,
## a roof panel, a cabin floor, carbon-fibre splitter/skirts/diffuser/mirrors/
## wing, exhaust tips and four separate lamp materials:
##   low beam, high beam, brake light and reverse light.
## Wheels, brake rotors, calipers, physics and audio stay on Car.gd.
##
## No blueprint sheet or photo atlas is mapped onto a box: each silhouette,
## lamp and aero part is real geometry with its own material.

const TEX = preload("res://scripts/TextureLibrary.gd")

# Per-car model specs. "body" and "glass" hold the loft cross sections.
const SPECS: Array = [
	# 0 - 2023 Nissan Z Performance: long hood, fastback roof, black roof.
	{
		"body": [
			[-2.19, 0.22, 0.50, 0.62, -0.16],
			[-1.95, 0.34, 0.68, 0.78, -0.24],
			[-1.45, 0.43, 0.78, 0.80, -0.28],
			[-0.80, 0.48, 0.80, 0.80, -0.28],
			[0.15, 0.50, 0.80, 0.80, -0.28],
			[0.95, 0.52, 0.80, 0.80, -0.27],
			[1.55, 0.49, 0.80, 0.80, -0.25],
			[2.05, 0.43, 0.74, 0.74, -0.18],
			[2.19, 0.32, 0.60, 0.62, -0.10],
		],
		"glass": [
			[-0.85, 0.49, 0.68, 0.72, 0.42],
			[-0.15, 0.90, 0.50, 0.74, 0.44],
			[0.50, 0.90, 0.48, 0.75, 0.46],
			[1.25, 0.66, 0.56, 0.76, 0.46],
			[1.75, 0.50, 0.66, 0.74, 0.44],
		],
		"roof": "dark", "wing": "lip", "wing_mat": "carbon", "exhaust": 2,
		"wheel_x": 0.86, "axle_front": -1.38, "axle_rear": 1.40, "spokes": 5,
		"caliper": Color(0.84, 0.10, 0.08),
		"extras": [
			["dark", Vector3(0.025, 0.13, 0.24), Vector3(0.815, 0.31, -0.98)],
			["dark", Vector3(0.025, 0.13, 0.24), Vector3(-0.815, 0.31, -0.98)],
			["black", Vector3(1.10, 0.06, 2.30), Vector3(0.0, -0.30, 0.10)],
		],
	},
	# 1 - 1997 Mazda RX-7 Type RS: low canopy, curved body, hoop wing.
	{
		"body": [
			[-2.15, 0.20, 0.46, 0.58, -0.18],
			[-1.90, 0.32, 0.62, 0.72, -0.25],
			[-1.40, 0.42, 0.74, 0.76, -0.28],
			[-0.75, 0.46, 0.76, 0.76, -0.28],
			[0.10, 0.48, 0.76, 0.76, -0.28],
			[0.95, 0.51, 0.76, 0.76, -0.28],
			[1.55, 0.47, 0.76, 0.76, -0.26],
			[1.95, 0.40, 0.72, 0.72, -0.20],
			[2.14, 0.30, 0.58, 0.60, -0.12],
		],
		"glass": [
			[-0.80, 0.46, 0.62, 0.70, 0.42],
			[-0.12, 0.88, 0.46, 0.72, 0.44],
			[0.62, 0.88, 0.46, 0.72, 0.44],
			[1.35, 0.58, 0.58, 0.72, 0.44],
			[1.78, 0.46, 0.64, 0.68, 0.42],
		],
		"roof": "paint", "wing": "hoop", "wing_mat": "paint",
		"wing_y": 0.60, "wing_z": 1.95, "exhaust": 2,
		"wheel_x": 0.82, "axle_front": -1.32, "axle_rear": 1.32, "spokes": 5,
		"caliper": Color(0.82, 0.12, 0.10),
		"extras": [
			["dark", Vector3(1.06, 0.05, 0.55), Vector3(0.0, 0.455, -1.62)],
			["black", Vector3(1.02, 0.06, 2.10), Vector3(0.0, -0.30, 0.05)],
		],
	},
	# 2 - 2024 Ford Mustang Dark Horse: long fastback, wide stance, hood vents.
	{
		"body": [
			[-2.40, 0.22, 0.58, 0.70, -0.20],
			[-2.10, 0.36, 0.74, 0.80, -0.26],
			[-1.55, 0.46, 0.82, 0.84, -0.28],
			[-0.75, 0.50, 0.84, 0.84, -0.28],
			[0.20, 0.52, 0.84, 0.84, -0.28],
			[1.05, 0.55, 0.84, 0.84, -0.28],
			[1.70, 0.51, 0.83, 0.83, -0.25],
			[2.20, 0.45, 0.78, 0.78, -0.18],
			[2.40, 0.34, 0.64, 0.66, -0.10],
		],
		"glass": [
			[-0.80, 0.51, 0.72, 0.76, 0.44],
			[-0.10, 0.94, 0.54, 0.76, 0.46],
			[0.58, 0.94, 0.52, 0.77, 0.46],
			[1.38, 0.66, 0.60, 0.78, 0.46],
			[1.92, 0.52, 0.68, 0.74, 0.44],
		],
		"roof": "paint", "wing": "lip", "wing_mat": "carbon", "exhaust": 2,
		"wheel_x": 0.88, "axle_front": -1.50, "axle_rear": 1.50, "spokes": 5,
		"caliper": Color(0.86, 0.12, 0.10),
		"extras": [
			["dark", Vector3(0.34, 0.025, 0.42), Vector3(0.30, 0.485, -1.05)],
			["dark", Vector3(0.34, 0.025, 0.42), Vector3(-0.30, 0.485, -1.05)],
			["black", Vector3(1.32, 0.06, 2.60), Vector3(0.0, -0.30, 0.05)],
		],
	},
	# 3 - 2022 Subaru WRX STI: sedan roof, hood scoop, big rally wing.
	{
		"body": [
			[-2.30, 0.22, 0.54, 0.66, -0.20],
			[-2.00, 0.36, 0.70, 0.76, -0.26],
			[-1.48, 0.45, 0.78, 0.80, -0.28],
			[-0.75, 0.50, 0.80, 0.80, -0.28],
			[0.10, 0.52, 0.80, 0.80, -0.28],
			[0.95, 0.54, 0.80, 0.80, -0.28],
			[1.55, 0.51, 0.80, 0.80, -0.25],
			[2.00, 0.44, 0.76, 0.76, -0.18],
			[2.30, 0.32, 0.62, 0.64, -0.10],
		],
		"glass": [
			[-0.85, 0.51, 0.70, 0.74, 0.44],
			[-0.15, 0.97, 0.52, 0.74, 0.46],
			[0.55, 0.97, 0.50, 0.75, 0.46],
			[1.20, 0.64, 0.58, 0.76, 0.46],
			[1.55, 0.51, 0.68, 0.74, 0.44],
		],
		"roof": "paint", "wing": "big", "wing_mat": "paint",
		"wing_y": 0.72, "wing_z": 1.98, "scoop": true, "exhaust": 2,
		"wheel_x": 0.84, "axle_front": -1.45, "axle_rear": 1.40, "spokes": 6,
		"caliper": Color(0.86, 0.68, 0.18),
		"extras": [
			["black", Vector3(1.26, 0.06, 2.50), Vector3(0.0, -0.30, 0.02)],
		],
	},
	# 4 - 2020 Toyota GR Supra 3.0: short cabin, double-bubble roof, door intakes.
	{
		"body": [
			[-2.19, 0.20, 0.50, 0.64, -0.18],
			[-1.90, 0.34, 0.68, 0.78, -0.26],
			[-1.40, 0.45, 0.80, 0.82, -0.28],
			[-0.70, 0.50, 0.82, 0.82, -0.28],
			[0.15, 0.52, 0.82, 0.82, -0.28],
			[0.95, 0.56, 0.82, 0.82, -0.28],
			[1.50, 0.54, 0.81, 0.81, -0.26],
			[1.95, 0.45, 0.74, 0.74, -0.18],
			[2.19, 0.34, 0.58, 0.62, -0.10],
		],
		"glass": [
			[-0.75, 0.50, 0.66, 0.72, 0.44],
			[-0.10, 0.91, 0.48, 0.72, 0.46],
			[0.50, 0.93, 0.46, 0.73, 0.46],
			[1.15, 0.66, 0.56, 0.74, 0.46],
			[1.58, 0.54, 0.64, 0.72, 0.44],
		],
		"roof": "dark", "wing": "lip", "wing_mat": "carbon", "exhaust": 2,
		"wheel_x": 0.86, "axle_front": -1.35, "axle_rear": 1.36, "spokes": 5,
		"caliper": Color(0.86, 0.10, 0.08),
		"extras": [
			["dark", Vector3(0.18, 0.025, 0.36), Vector3(0.22, 0.505, -0.90)],
			["dark", Vector3(0.18, 0.025, 0.36), Vector3(-0.22, 0.505, -0.90)],
			["dark", Vector3(0.03, 0.16, 0.52), Vector3(0.835, 0.30, 0.55)],
			["dark", Vector3(0.03, 0.16, 0.52), Vector3(-0.835, 0.30, 0.55)],
			["black", Vector3(1.16, 0.06, 2.30), Vector3(0.0, -0.30, 0.05)],
		],
	},
	# 5 - 2023 Porsche 911 Turbo S: flyline roof, wide rear haunches, whale tail.
	{
		"body": [
			[-2.27, 0.24, 0.48, 0.60, -0.18],
			[-2.00, 0.36, 0.68, 0.78, -0.26],
			[-1.45, 0.45, 0.82, 0.84, -0.28],
			[-0.70, 0.50, 0.84, 0.84, -0.28],
			[0.20, 0.52, 0.84, 0.84, -0.28],
			[1.05, 0.56, 0.84, 0.84, -0.28],
			[1.70, 0.54, 0.82, 0.82, -0.25],
			[2.15, 0.45, 0.72, 0.74, -0.16],
			[2.27, 0.36, 0.56, 0.60, -0.08],
		],
		"glass": [
			[-0.80, 0.51, 0.68, 0.74, 0.44],
			[-0.10, 0.92, 0.50, 0.74, 0.46],
			[0.68, 0.92, 0.48, 0.75, 0.46],
			[1.42, 0.66, 0.56, 0.76, 0.46],
			[1.92, 0.52, 0.66, 0.72, 0.44],
		],
		"roof": "paint", "wing": "whale", "wing_mat": "paint",
		"wing_y": 0.72, "wing_z": 1.92, "exhaust": 2,
		"wheel_x": 0.88, "axle_front": -1.34, "axle_rear": 1.38, "spokes": 5,
		"caliper": Color(0.92, 0.74, 0.10),
		"extras": [
			["dark", Vector3(0.03, 0.20, 0.46), Vector3(0.845, 0.33, 0.95)],
			["dark", Vector3(0.03, 0.20, 0.46), Vector3(-0.845, 0.33, 0.95)],
		],
	},
	# 6 - 1986 Toyota Sprinter Trueno: boxy hatchback, pop-up lamps, panda trim.
	{
		"body": [
			[-2.10, 0.24, 0.54, 0.64, -0.20],
			[-1.85, 0.38, 0.70, 0.74, -0.26],
			[-1.35, 0.47, 0.74, 0.76, -0.28],
			[-0.70, 0.50, 0.76, 0.76, -0.28],
			[0.10, 0.52, 0.76, 0.76, -0.28],
			[1.00, 0.54, 0.76, 0.76, -0.28],
			[1.60, 0.52, 0.75, 0.75, -0.26],
			[1.95, 0.47, 0.70, 0.70, -0.20],
			[2.10, 0.38, 0.58, 0.60, -0.12],
		],
		"glass": [
			[-0.80, 0.51, 0.66, 0.72, 0.44],
			[-0.12, 0.96, 0.52, 0.72, 0.46],
			[0.72, 0.96, 0.52, 0.72, 0.46],
			[1.42, 0.74, 0.56, 0.74, 0.46],
			[1.88, 0.51, 0.64, 0.70, 0.46],
		],
		"roof": "paint", "wing": "none", "exhaust": 1,
		"wheel_x": 0.80, "axle_front": -1.30, "axle_rear": 1.28, "spokes": 8,
		"caliper": Color(0.14, 0.14, 0.15),
		"extras": [
			["paint", Vector3(0.30, 0.035, 0.26), Vector3(0.40, 0.425, -1.62)],
			["paint", Vector3(0.30, 0.035, 0.26), Vector3(-0.40, 0.425, -1.62)],
			["black", Vector3(1.30, 0.15, 0.10), Vector3(0.0, -0.125, -2.08)],
			["black", Vector3(1.26, 0.14, 0.10), Vector3(0.0, -0.09, 2.07)],
			["black", Vector3(0.06, 0.13, 2.20), Vector3(0.765, -0.245, 0.0)],
			["black", Vector3(0.06, 0.13, 2.20), Vector3(-0.765, -0.245, 0.0)],
		],
	},
	# 7 - 2023 Lamborghini Aventador SVJ: low wedge, huge intakes, tall carbon wing.
	{
		"body": [
			[-2.36, 0.20, 0.62, 0.68, -0.20],
			[-2.05, 0.32, 0.84, 0.86, -0.26],
			[-1.48, 0.45, 0.94, 0.94, -0.28],
			[-1.00, 0.48, 0.96, 0.96, -0.28],
			[-0.50, 0.52, 0.96, 0.96, -0.28],
			[0.35, 0.54, 0.96, 0.96, -0.28],
			[1.10, 0.58, 0.96, 0.96, -0.26],
			[1.95, 0.56, 0.94, 0.94, -0.18],
			[2.36, 0.42, 0.86, 0.88, -0.10],
		],
		"glass": [
			[-1.05, 0.51, 0.82, 0.86, 0.44],
			[-0.45, 0.88, 0.60, 0.86, 0.46],
			[0.72, 0.88, 0.56, 0.86, 0.46],
			[1.20, 0.70, 0.62, 0.86, 0.46],
			[1.65, 0.56, 0.74, 0.84, 0.46],
		],
		"roof": "paint", "wing": "big", "wing_mat": "carbon",
		"wing_y": 0.86, "wing_z": 2.14, "exhaust": 4,
		"wheel_x": 0.98, "axle_front": -1.48, "axle_rear": 1.48, "spokes": 5,
		"caliper": Color(0.94, 0.54, 0.08),
		"extras": [
			["dark", Vector3(0.03, 0.22, 0.55), Vector3(0.975, 0.22, 0.72)],
			["dark", Vector3(0.03, 0.22, 0.55), Vector3(-0.975, 0.22, 0.72)],
		],
	},
]


static func spec(index: int) -> Dictionary:
	return SPECS[clampi(index, 0, SPECS.size() - 1)]


# --------------------------------------------------------------- materials --

static func _glass_material() -> StandardMaterial3D:
	# Dark tinted glass with strong rim (Fresnel) reflections and a clear coat.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.09, 0.13, 0.19, 0.80)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.metallic = 0.45
	mat.metallic_specular = 0.8
	mat.clearcoat_enabled = true
	mat.clearcoat = 1.0
	mat.clearcoat_roughness = 0.03
	mat.rim_enabled = true
	mat.rim = 1.15
	mat.rim_tint = 0.72
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	return mat


static func _gloss_black() -> StandardMaterial3D:
	# Glossy black roof panel (used on cars with a contrasting dark roof).
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.022, 0.024, 0.03)
	mat.metallic = 0.55
	mat.roughness = 0.10
	mat.clearcoat_enabled = true
	mat.clearcoat = 1.0
	mat.clearcoat_roughness = 0.04
	mat.rim_enabled = true
	mat.rim = 0.35
	mat.rim_tint = 0.4
	mat.disable_receive_shadows = true
	return mat


static func _carbon_material() -> StandardMaterial3D:
	# 2x2 twill carbon fibre: tiled albedo, normal and roughness maps.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0)
	mat.albedo_texture = TEX.carbon_fiber()
	mat.normal_enabled = true
	mat.normal_texture = TEX.carbon_fiber_normal()
	mat.normal_scale = 0.8
	mat.roughness = 0.55
	mat.roughness_texture = TEX.carbon_fiber_roughness()
	mat.metallic = 0.15
	mat.metallic_specular = 0.55
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.7
	mat.clearcoat_roughness = 0.10
	mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	return mat


static func _dark_trim() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.035, 0.037, 0.042)
	mat.roughness = 0.42
	mat.metallic = 0.35
	mat.metallic_specular = 0.5
	return mat


static func _matte_black() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.022, 0.022, 0.025)
	mat.roughness = 0.72
	mat.metallic = 0.05
	return mat


static func _chrome_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.74, 0.78)
	mat.roughness = 0.22
	mat.metallic = 0.92
	mat.metallic_specular = 0.6
	return mat


static func _lamp_material(colour: Color, mask: ImageTexture, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.18
	mat.metallic = 0.1
	mat.emission_enabled = true
	# The lens colour carries the hue; the mask adds the beam pattern and
	# hotspots, so low, high, brake and reverse lights each look different.
	mat.emission = colour
	mat.emission_energy_multiplier = energy
	mat.emission_texture = mask
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	return mat


# ---------------------------------------------------------------- geometry --

static func build(index: int, paint: StandardMaterial3D) -> Dictionary:
	var s: Dictionary = spec(index)
	var out := {"root": null, "glass": [], "low": [], "high": [], "brake": [], "reverse": []}
	var root := Node3D.new()
	root.name = "CarModel"
	out.root = root

	var paint_mat := paint
	var glass_mat := _glass_material()
	var carbon := _carbon_material()
	var dark := _dark_trim()
	var black := _matte_black()
	var chrome := _chrome_material()

	var body: Array = s.body
	var glass_slices: Array = s.glass
	var nose: Array = body[0]
	var tail: Array = body[body.size() - 1]
	var nose_z := float(nose[0])
	var tail_z := float(tail[0])
	var nose_hw := (float(nose[2]) + float(nose[3])) * 0.5
	var tail_hw := (float(tail[2]) + float(tail[3])) * 0.5
	var mid: Array = body[body.size() / 2]
	var mid_hw := float(mid[3])
	var axle_f := float(s.axle_front)
	var axle_r := float(s.axle_rear)

	# 1. Sculpted body shell.
	_add_mesh(root, _loft_mesh(body), paint_mat, "Body")

	# 2. Dark tinted glass greenhouse, plus a dark floor and the roof panel.
	var glass_node := _add_mesh(root, _loft_mesh(glass_slices), glass_mat, "Glass")
	glass_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.glass.append(glass_node)

	var floor_node := _add_mesh(root, _cabin_floor_mesh(glass_slices), dark, "CabinFloor")
	floor_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var g_front: Array = glass_slices[1]
	var g_rear: Array = glass_slices[2]
	var roof_y := maxf(float(g_front[1]), float(g_rear[1]))
	var roof_hw := minf(float(g_front[2]), float(g_rear[2]))
	var roof_len := maxf(float(g_rear[0]) - float(g_front[0]), 0.25)
	var roof_z := (float(g_front[0]) + float(g_rear[0])) * 0.5
	var roof_mat: Material = _gloss_black() if String(s.get("roof", "paint")) == "dark" else paint_mat
	_add_box(root, Vector3(maxf(roof_hw * 2.0 - 0.10, 0.24), 0.03, roof_len + 0.05), Vector3(0.0, roof_y + 0.016, roof_z), roof_mat)

	# 3. Carbon-fibre front splitter, side skirts and rear diffuser.
	var split_depth := 0.42
	_add_box(root, Vector3(nose_hw * 2.0 + 0.10, 0.04, split_depth),
		Vector3(0.0, float(nose[4]) - 0.005, nose_z + split_depth * 0.5 - 0.10), carbon)
	var skirt_len := (axle_r - axle_f) + 0.62
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(0.07, 0.14, skirt_len),
			Vector3(float(side) * (mid_hw + 0.005), float(mid[4]) + 0.01, (axle_f + axle_r) * 0.5), carbon)
	_add_box(root, Vector3(tail_hw * 1.5, 0.13, 0.26),
		Vector3(0.0, float(tail[4]) + 0.03, tail_z - 0.05), carbon)
	for i in 4:
		var fx: float = lerpf(-tail_hw * 0.55, tail_hw * 0.55, float(i) / 3.0)
		_add_box(root, Vector3(0.025, 0.17, 0.26), Vector3(fx, float(tail[4]) + 0.01, tail_z - 0.04), carbon)

	# 4. Front lower intake.
	var intake_h := minf(0.16, (float(nose[1]) - float(nose[4])) * 0.36)
	_add_box(root, Vector3(nose_hw * 1.55, intake_h, 0.05),
		Vector3(0.0, float(nose[4]) + 0.06 + intake_h * 0.5, nose_z - 0.014), dark)

	# 5. Carbon-fibre door mirrors with an arm, one on each side.
	var cowl_z := float(glass_slices[0][0])
	var cowl_y := float(glass_slices[0][1]) + 0.09
	var cowl_hw := _width_at(body, cowl_z)
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(0.14, 0.08, 0.12),
			Vector3(float(side) * (cowl_hw + 0.15), cowl_y, cowl_z - 0.05), carbon)
		_add_box(root, Vector3(0.10, 0.035, 0.05),
			Vector3(float(side) * (cowl_hw + 0.06), cowl_y - 0.02, cowl_z - 0.05), carbon)

	# 6. Rear wing.
	var wing_style := String(s.get("wing", "none"))
	if wing_style != "none":
		var wmat: Material = paint_mat if String(s.get("wing_mat", "carbon")) == "paint" else carbon
		var top_y := float(tail[1])
		var wy := float(s.get("wing_y", top_y + 0.18))
		var wz := float(s.get("wing_z", tail_z - 0.30))
		match wing_style:
			"lip":
				_add_box(root, Vector3(tail_hw * 1.72, 0.035, 0.22),
					Vector3(0.0, top_y + 0.04, tail_z - 0.30), wmat, 0.16)
				for side in [-1.0, 1.0]:
					_add_box(root, Vector3(0.05, 0.07, 0.16),
						Vector3(float(side) * tail_hw * 0.58, top_y + 0.005, tail_z - 0.32), wmat)
			"hoop":
				_add_box(root, Vector3(tail_hw * 1.90, 0.05, 0.20), Vector3(0.0, wy, wz), wmat, 0.10)
				for side in [-1.0, 1.0]:
					_add_box(root, Vector3(0.06, wy - top_y + 0.05, 0.16),
						Vector3(float(side) * tail_hw * 0.88, (wy + top_y) * 0.5, wz + 0.02), wmat)
			"whale":
				_add_box(root, Vector3(tail_hw * 1.92, 0.055, 0.38), Vector3(0.0, wy, wz), wmat, 0.16)
				for side in [-1.0, 1.0]:
					_add_box(root, Vector3(0.07, 0.05, 0.26),
						Vector3(float(side) * tail_hw * 0.94, wy - 0.02, wz + 0.02), wmat, 0.16)
					_add_box(root, Vector3(0.06, maxf(wy - top_y - 0.02, 0.12), 0.24),
						Vector3(float(side) * tail_hw * 0.50, (wy + top_y) * 0.5 - 0.02, wz + 0.06), wmat)
			_:  # "big": tall wing on two posts with end plates
				for side in [-1.0, 1.0]:
					_add_box(root, Vector3(0.055, maxf(wy - top_y, 0.22), 0.16),
						Vector3(float(side) * tail_hw * 0.52, (wy + top_y) * 0.5 - 0.04, wz + 0.10), carbon)
					_add_box(root, Vector3(0.035, 0.17, 0.40),
						Vector3(float(side) * tail_hw * 0.98, wy + 0.01, wz), carbon)
				_add_box(root, Vector3(tail_hw * 1.96, 0.05, 0.36), Vector3(0.0, wy, wz), wmat, 0.10)

	# 7. Hood scoop (WRX STI).
	if bool(s.get("scoop", false)):
		var scoop_z := axle_f + 0.06
		var scoop_y := _top_at(body, scoop_z)
		_add_box(root, Vector3(0.56, 0.10, 0.60), Vector3(0.0, scoop_y + 0.045, scoop_z), paint_mat, 0.04)
		_add_box(root, Vector3(0.42, 0.05, 0.10), Vector3(0.0, scoop_y + 0.06, scoop_z - 0.28), dark)

	# 8. Exhaust tips.
	var tips := int(s.get("exhaust", 2))
	var tip_fracs: Array = [0.42]
	if tips == 2:
		tip_fracs = [-0.50, 0.50]
	elif tips >= 4:
		tip_fracs = [-0.58, -0.40, 0.40, 0.58]
	for frac in tip_fracs:
		var tip := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.042
		cylinder.bottom_radius = 0.048
		cylinder.height = 0.18
		cylinder.radial_segments = 10
		tip.mesh = cylinder
		tip.material_override = chrome
		tip.position = Vector3(float(frac) * tail_hw, float(tail[4]) + 0.07, tail_z + 0.005)
		tip.rotation.x = PI * 0.5
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tip)

	# 9. Lamps: separate low beam, high beam, brake light and reverse light.
	var low_mat := _lamp_material(Color(1.0, 0.96, 0.84), TEX.light_mask_low(), 0.9)
	var high_mat := _lamp_material(Color(1.0, 0.97, 0.88), TEX.light_mask_high(), 0.0)
	var brake_mat := _lamp_material(Color(0.52, 0.06, 0.045), TEX.light_mask_brake(), 0.5)
	var reverse_mat := _lamp_material(Color(0.88, 0.90, 0.92), TEX.light_mask_reverse(), 0.06)
	out.low.append(low_mat)
	out.high.append(high_mat)
	out.brake.append(brake_mat)
	out.reverse.append(reverse_mat)
	var head_y := float(nose[1]) - 0.075
	var head_z := nose_z - 0.016
	for side in [-1.0, 1.0]:
		var low_lens := _add_box(root, Vector3(nose_hw * 0.40, 0.085, 0.05),
			Vector3(float(side) * nose_hw * 0.68, head_y, head_z), low_mat)
		low_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var high_lens := _add_box(root, Vector3(nose_hw * 0.26, 0.075, 0.05),
			Vector3(float(side) * nose_hw * 0.34, head_y, head_z), high_mat)
		high_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tail_y := float(tail[1]) - 0.085
	var tail_lens_z := tail_z + 0.018
	for side in [-1.0, 1.0]:
		var brake_lens := _add_box(root, Vector3(tail_hw * 0.50, 0.085, 0.05),
			Vector3(float(side) * tail_hw * 0.60, tail_y, tail_lens_z), brake_mat)
		brake_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var reverse_lens := _add_box(root, Vector3(tail_hw * 0.20, 0.06, 0.045),
			Vector3(float(side) * tail_hw * 0.26, tail_y - 0.005, tail_lens_z), reverse_mat)
		reverse_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 10. Per-car extra parts (vents, intakes, pop-up lamps, panda trim).
	for extra in s.get("extras", []):
		var mat_key := String(extra[0])
		var mat: Material = paint_mat
		if mat_key == "carbon":
			mat = carbon
		elif mat_key == "dark":
			mat = dark
		elif mat_key == "black":
			mat = black
		elif mat_key == "chrome":
			mat = chrome
		var rot := 0.0
		if extra.size() > 3:
			rot = float(extra[3])
		_add_box(root, extra[1], extra[2], mat, rot)

	return out


# ----------------------------------------------------------------- helpers --

static func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, node_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = mat
	parent.add_child(node)
	return node


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_x: float = 0.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.material_override = mat
	node.position = pos
	node.rotation.x = rot_x
	parent.add_child(node)
	return node


## Linear scan of a loft for the top surface height at `z`.
static func _top_at(slices: Array, z: float) -> float:
	var first: Array = slices[0]
	var last: Array = slices[slices.size() - 1]
	if z <= float(first[0]):
		return float(first[1])
	if z >= float(last[0]):
		return float(last[1])
	for i in slices.size() - 1:
		var a: Array = slices[i]
		var b: Array = slices[i + 1]
		if z >= float(a[0]) and z <= float(b[0]):
			var t: float = (z - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
			return lerpf(float(a[1]), float(b[1]), t)
	return float(last[1])


## Linear scan of a loft for the bottom half width at `z`.
static func _width_at(slices: Array, z: float) -> float:
	var first: Array = slices[0]
	var last: Array = slices[slices.size() - 1]
	if z <= float(first[0]):
		return float(first[3])
	if z >= float(last[0]):
		return float(last[3])
	for i in slices.size() - 1:
		var a: Array = slices[i]
		var b: Array = slices[i + 1]
		if z >= float(a[0]) and z <= float(b[0]):
			var t: float = (z - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001)
			return lerpf(float(a[3]), float(b[3]), t)
	return float(last[3])


## Append one flat-shaded quad (a, b, c, d) with its normal facing away from
## `inside` and clockwise (front-facing) winding from outside.
static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	var n_out: bool = n.dot((a + b + c + d) * 0.25 - inside) > 0.0
	if n_out:
		var t := b
		b = d
		d = t
	else:
		n = -n
	for p in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.add_vertex(p)


static func _quads_mesh(quads: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in quads:
		_add_quad(st, q[0], q[1], q[2], q[3], q[4])
	return st.commit()


## Loft a closed low-poly hull from cross sections
## [z, top y, top half-width, bottom half-width, bottom y].
static func _loft_mesh(slices: Array) -> ArrayMesh:
	var quads: Array = []
	for i in slices.size() - 1:
		var a: Array = slices[i]
		var b: Array = slices[i + 1]
		var az := float(a[0])
		var ay_t := float(a[1])
		var aw_t := float(a[2])
		var aw_b := float(a[3])
		var ay_b := float(a[4])
		var bz := float(b[0])
		var by_t := float(b[1])
		var bw_t := float(b[2])
		var bw_b := float(b[3])
		var by_b := float(b[4])
		var a_tl := Vector3(-aw_t, ay_t, az)
		var a_tr := Vector3(aw_t, ay_t, az)
		var a_br := Vector3(aw_b, ay_b, az)
		var a_bl := Vector3(-aw_b, ay_b, az)
		var b_tl := Vector3(-bw_t, by_t, bz)
		var b_tr := Vector3(bw_t, by_t, bz)
		var b_br := Vector3(bw_b, by_b, bz)
		var b_bl := Vector3(-bw_b, by_b, bz)
		var inside := Vector3(0.0, (ay_t + ay_b + by_t + by_b) * 0.25, (az + bz) * 0.5)
		quads.append([a_tl, a_tr, b_tr, b_tl, inside])  # top
		quads.append([a_br, a_bl, b_bl, b_br, inside])  # bottom
		quads.append([a_bl, a_tl, b_tl, b_bl, inside])  # left (-X)
		quads.append([a_tr, a_br, b_br, b_tr, inside])  # right (+X)
	# Front and rear caps.
	var f: Array = slices[0]
	var fz := float(f[0])
	var f_t := float(f[1])
	var f_wt := float(f[2])
	var f_wb := float(f[3])
	var f_b := float(f[4])
	var f_inside := Vector3(0.0, (f_t + f_b) * 0.5, fz + 0.3)
	quads.append([Vector3(-f_wt, f_t, fz), Vector3(-f_wb, f_b, fz), Vector3(f_wb, f_b, fz), Vector3(f_wt, f_t, fz), f_inside])
	var l: Array = slices[slices.size() - 1]
	var lz := float(l[0])
	var l_t := float(l[1])
	var l_wt := float(l[2])
	var l_wb := float(l[3])
	var l_b := float(l[4])
	var l_inside := Vector3(0.0, (l_t + l_b) * 0.5, lz - 0.3)
	quads.append([Vector3(l_wt, l_t, lz), Vector3(l_wb, l_b, lz), Vector3(-l_wb, l_b, lz), Vector3(-l_wt, l_t, lz), l_inside])
	return _quads_mesh(quads)


## Dark floor just above the body deck, so paint does not show through glass.
static func _cabin_floor_mesh(glass_slices: Array) -> ArrayMesh:
	var quads: Array = []
	for i in glass_slices.size() - 1:
		var a: Array = glass_slices[i]
		var b: Array = glass_slices[i + 1]
		var az := float(a[0])
		var ay := float(a[4])
		var aw := float(a[3]) - 0.03
		var bz := float(b[0])
		var by := float(b[4])
		var bw := float(b[3]) - 0.03
		var inside := Vector3(0.0, minf(ay, by) - 0.15, (az + bz) * 0.5)
		quads.append([
			Vector3(-aw, ay, az), Vector3(aw, ay, az),
			Vector3(bw, by, bz), Vector3(-bw, by, bz), inside,
		])
	return _quads_mesh(quads)
