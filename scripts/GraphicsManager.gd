extends Node
## Owns the 5-tier graphics preset and its persistence.
##
## Tiers: 0 LOW, 1 MID, 2 HIGH, 3 ULTRA, 4 ULTRA HIGH.
## The active tier is stored in user://save_data.json.

enum GraphicsTier { LOW, MID, HIGH, ULTRA, ULTRA_HIGH }

signal tier_changed(tier: int)
signal rollback_notice(message: String)

const SAVE_PATH := "user://save_data.json"
const TIER_NAMES := ["LOW", "MID", "HIGH", "ULTRA", "ULTRA HIGH"]

var active_tier: int = 1
var dev_unlock_ultra_high: bool = false

# DEV_UNLOCK_ULTRA_HIGH: hidden dev-menu flag used to bypass the hardware gate
# so the Ultra High tier can be tested on any device.
var DEV_UNLOCK_ULTRA_HIGH: bool = false

var _clearcoat_mat: ShaderMaterial = null
var _road_mat: ShaderMaterial = null


func _ready() -> void:
	_load()
	if Settings != null:
		dev_unlock_ultra_high = Settings.dev_unlock_ultra_high
		DEV_UNLOCK_ULTRA_HIGH = dev_unlock_ultra_high
	# Keep Settings.graphics in sync with the persisted tier.
	if Settings != null:
		Settings.graphics = clampi(active_tier, 0, 4)


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	active_tier = clampi(int(parsed.get("graphics_tier", active_tier)), 0, 4)
	dev_unlock_ultra_high = bool(parsed.get("dev_unlock_ultra_high", false))
	DEV_UNLOCK_ULTRA_HIGH = dev_unlock_ultra_high


func _save() -> void:
	var data := {
		"graphics_tier": active_tier,
		"dev_unlock_ultra_high": dev_unlock_ultra_high,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write save_data.json.")
		return
	file.store_string(JSON.stringify(data))
	file.close()


## True when the device is allowed to use Ultra High without a dev unlock.
func is_hardware_capable() -> bool:
	# Desktop and non-mobile targets are treated as capable.
	if not Settings.is_mobile():
		return true
	var ram := Settings.memory_gb()
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	var api_ok := OS.has_feature("vulkan") or OS.has_feature("metal")
	if ram <= 0.0:
		ram = 4.0
	var flagship_gpu := (
		gpu.contains("adreno 7") or gpu.contains("adreno 8") or
		gpu.contains("mali-g7") or gpu.contains("mali g7") or
		gpu.contains("apple") or gpu.contains("a17") or gpu.contains("a18")
	)
	return ram >= 6.0 and api_ok and flagship_gpu


func ultra_high_lock_reason() -> String:
	if dev_unlock_ultra_high or DEV_UNLOCK_ULTRA_HIGH:
		return ""
	if is_hardware_capable():
		return ""
	var ram := Settings.memory_gb()
	var gpu := RenderingServer.get_video_adapter_name()
	var api := "Vulkan/Metal"
	if not (OS.has_feature("vulkan") or OS.has_feature("metal")):
		api = "no Vulkan/Metal"
	return "Locked: flagship GPU, %.0f GB+ RAM and %s required (found %s, %.1f GB)." % [6.0, api, gpu, ram]


## Apply a tier. Returns true on success. bypass_gate skips the hardware gate.
func apply_tier(tier: int, bypass_gate: bool = false) -> bool:
	tier = clampi(tier, 0, 4)
	if tier == int(GraphicsTier.ULTRA_HIGH):
		if not bypass_gate and not dev_unlock_ultra_high and not DEV_UNLOCK_ULTRA_HIGH and not is_hardware_capable():
			return false
	active_tier = tier
	if Settings != null:
		Settings.graphics = tier
		Settings.save()
	_save()
	# Mutate the live scene.
	var game := _main_node()
	if game != null:
		if game.has_method("_apply_graphics"):
			game._apply_graphics()
		_apply_ultra_high_pipeline(game, tier == int(GraphicsTier.ULTRA_HIGH))
	if tier == int(GraphicsTier.ULTRA_HIGH):
		debug_print_active_render_state()
	tier_changed.emit(tier)
	return true


## Show the blocking pre-load warning. Returns true if the user confirms.
func request_ultra_high_confirmation() -> bool:
	var dialog := ConfirmationDialog.new()
	dialog.title = "WARNING"
	dialog.dialog_text = "WARNING: Flagship Hardware Required — Ultra High enables heavy shaders, high-res textures, and extended draw distances. It may cause severe lag, overheating, battery drain, or crashes on non-flagship devices."
	dialog.ok_button_text = "Confirm & Load"
	dialog.cancel_button_text = "Cancel"
	# Default to Cancel.
	get_tree().root.add_child(dialog)
	dialog.popup_centered(Vector2(520, 260))
	if dialog.get_cancel_button() != null:
		dialog.get_cancel_button().grab_focus()
	var done := false
	var ok := false
	dialog.confirmed.connect(func() -> void:
		ok = true
		done = true
	)
	dialog.canceled.connect(func() -> void:
		ok = false
		done = true
	)
	while not done:
		await get_tree().process_frame
	dialog.queue_free()
	return ok


## Hidden dev-menu helper: toggle the gate bypass and persist it.
func set_dev_unlock_ultra_high(on: bool) -> void:
	dev_unlock_ultra_high = on
	DEV_UNLOCK_ULTRA_HIGH = on
	if Settings != null:
		Settings.dev_unlock_ultra_high = on
		Settings.save()
	_save()


func tier_name(tier: int) -> String:
	tier = clampi(tier, 0, TIER_NAMES.size() - 1)
	return TIER_NAMES[tier]


func _main_node() -> Node:
	if get_tree() == null:
		return null
	return get_tree().root.get_node_or_null("Main")


func _apply_ultra_high_pipeline(game: Node, enable: bool) -> void:
	var env: Environment = null
	var sun_node: DirectionalLight3D = null
	if game != null:
		env = game.get("environment")
		sun_node = game.get("sun")
	var viewport = null
	if game != null and game.has_method("get_viewport"):
		viewport = game.get_viewport()

	# --- Tone mapping & color pipeline: ACES on every tier ---
	if env != null:
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		if enable:
			env.tonemap_exposure = 1.0
			env.tonemap_white = 6.0
		else:
			env.tonemap_exposure = 0.90
			env.tonemap_white = 4.0
		env.adjustment_enabled = true
		if enable:
			env.adjustment_contrast = 1.08
			env.adjustment_saturation = 1.12
			env.adjustment_brightness = 1.0
		else:
			env.adjustment_contrast = 1.05
			env.adjustment_saturation = 1.12

		# --- Sky-matched atmospheric depth / fog ---
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		if enable:
			env.fog_density = 0.0008
			env.fog_light_color = Color(0.66, 0.72, 0.80)
			env.fog_light_energy = 0.55
			env.fog_sun_scatter = 0.25
			env.fog_aerial_perspective = 0.45
			env.fog_sky_affect = 0.4
		else:
			env.fog_density = 0.0020

		# Forward+ only features. On the Compatibility renderer these are
		# replaced by planar reflections, contact AO and the ground-mist pass.
		var forward_plus: bool = RenderingServer.get_current_rendering_method() != "gl_compatibility"
		env.volumetric_fog_enabled = enable and forward_plus
		if env.volumetric_fog_enabled:
			env.volumetric_fog_density = 0.02
			env.volumetric_fog_albedo = Color(0.7, 0.75, 0.85)
			env.volumetric_fog_anisotropy = 0.3
			env.volumetric_fog_length = 64.0
		env.ssr_enabled = enable and forward_plus
		if env.ssr_enabled:
			env.ssr_max_steps = 64
			env.ssr_fade_in = 0.15
			env.ssr_fade_out = 2.0
			env.ssr_depth_tolerance = 0.2
		env.ssao_enabled = enable and forward_plus
		if env.ssao_enabled:
			env.ssao_radius = 1.0
			env.ssao_intensity = 1.2
			env.ssao_power = 1.5
			env.ssao_detail = 0.5
			env.ssao_horizon = 0.06
			env.ssao_sharpness = 0.98
			env.ssao_light_affect = 0.2
		env.ssil_enabled = enable and forward_plus
		if env.ssil_enabled:
			env.ssil_radius = 5.0
			env.ssil_intensity = 0.8
			env.ssil_sharpness = 0.98
			env.ssil_normal_rejection = 1.0

		# Sky radiance size: sharper image-based lighting on desktop.
		if env.sky != null and enable and not Settings.is_mobile():
			env.sky.radiance_size = Sky.RADIANCE_SIZE_256

	# --- Sky, sun & cascaded shadows ---
	if sun_node != null and enable:
		sun_node.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun_node.directional_shadow_max_distance = 320.0
		sun_node.directional_shadow_split_1 = 0.08
		sun_node.directional_shadow_split_2 = 0.22
		sun_node.directional_shadow_split_3 = 0.48
		sun_node.directional_shadow_blend_splits = true
		sun_node.directional_shadow_fade_start = 0.8
		sun_node.shadow_bias = 0.02
		sun_node.shadow_normal_bias = 0.8
		sun_node.shadow_blur = 0.8

	# --- Reflections & contact depth: probe with box projection ---
	if game != null:
		var probe = game.get_node_or_null("UltraReflectionProbe")
		if enable and RenderingServer.get_current_rendering_method() != "gl_compatibility":
			if probe == null:
				var rp := ReflectionProbe.new()
				rp.name = "UltraReflectionProbe"
				rp.box_projection = true
				rp.size = Vector3(200, 60, 200)
				rp.update_mode = ReflectionProbe.UPDATE_ALWAYS
				rp.intensity = 1.0
				rp.max_distance = 50.0
				game.add_child(rp)
				rp.global_position = Vector3(0, 5, 0)
		else:
			if probe != null:
				probe.queue_free()

	# --- MultiMeshInstance3D prop/LOD distances ---
	if game != null:
		_set_multimesh_lod(game, 0.6 if enable else 1.0)

	# --- Load shaders & set uniforms ---
	_load_ultra_shaders(enable)


func _set_multimesh_lod(root: Node, bias: float) -> void:
	if root == null:
		return
	for child in root.get_children():
		if child is MultiMeshInstance3D:
			(child as MultiMeshInstance3D).lod_bias = bias
		_set_multimesh_lod(child, bias)


func _load_ultra_shaders(enable: bool) -> void:
	if enable:
		var cs = load("res://shaders/clearcoat_vehicle.gdshader")
		if cs != null:
			_clearcoat_mat = ShaderMaterial.new()
			_clearcoat_mat.shader = cs
			_clearcoat_mat.set_shader_parameter("albedo_color", Color(0.8, 0.8, 0.85))
			_clearcoat_mat.set_shader_parameter("metallic", 0.9)
			_clearcoat_mat.set_shader_parameter("roughness", 0.25)
			_clearcoat_mat.set_shader_parameter("clearcoat", 1.0)
			_clearcoat_mat.set_shader_parameter("clearcoat_roughness", 0.04)
			_clearcoat_mat.set_shader_parameter("flake_strength", 0.15)
		var rs = load("res://shaders/road_wetness_pbr.gdshader")
		if rs != null:
			_road_mat = ShaderMaterial.new()
			_road_mat.shader = rs
			_road_mat.set_shader_parameter("roughness_dry", 0.78)
			_road_mat.set_shader_parameter("roughness_wet", 0.12)
			_road_mat.set_shader_parameter("wetness", 0.0)
	else:
		_clearcoat_mat = null
		_road_mat = null


func debug_print_active_render_state() -> void:
	var game := _main_node()
	print("=== ACTIVE RENDER STATE ===")
	if game != null:
		var vp = game.get_viewport() if game.has_method("get_viewport") else null
		print("Viewport:", vp)
		if vp != null:
			print("  scaling_3d_scale:", vp.scaling_3d_scale, " msaa_3d:", vp.msaa_3d)
		var env = game.get("environment")
		print("Environment:", env)
		if env != null:
			print("  tonemap_mode:", env.tonemap_mode, " exposure:", env.tonemap_exposure, " tonemap_white:", env.tonemap_white)
			print("  adjustment_contrast:", env.adjustment_contrast, " saturation:", env.adjustment_saturation)
			print("  fog_enabled:", env.fog_enabled, " fog_density:", env.fog_density, " fog_mode:", env.fog_mode)
			print("  volumetric_fog_enabled:", env.volumetric_fog_enabled)
			print("  ssr_enabled:", env.ssr_enabled)
			print("  ssao_enabled:", env.ssao_enabled, " ssil_enabled:", env.ssil_enabled)
			print("  glow_enabled:", env.glow_enabled, " glow_hdr_threshold:", env.glow_hdr_threshold)
		var sun_node = game.get("sun")
		print("DirectionalLight3D:", sun_node)
		if sun_node != null:
			print("  shadow_mode:", sun_node.directional_shadow_mode, " max_distance:", sun_node.directional_shadow_max_distance)
			print("  split_1/2/3:", sun_node.directional_shadow_split_1, sun_node.directional_shadow_split_2, sun_node.directional_shadow_split_3)
			print("  blend_splits:", sun_node.directional_shadow_blend_splits, " bias:", sun_node.shadow_bias, " normal_bias:", sun_node.shadow_normal_bias)
	print("Shader uniforms (clearcoat):")
	if _clearcoat_mat != null:
		for p in ["albedo_color", "metallic", "roughness", "clearcoat", "clearcoat_roughness", "flake_strength"]:
			print("  ", p, ":", _clearcoat_mat.get_shader_parameter(p))
	print("Shader uniforms (road wetness):")
	if _road_mat != null:
		for p in ["roughness_dry", "roughness_wet", "wetness"]:
			print("  ", p, ":", _road_mat.get_shader_parameter(p))
	print("active_tier:", active_tier, " tier_name:", tier_name(active_tier))