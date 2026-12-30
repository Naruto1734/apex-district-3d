extends Node
## Sun and the smooth day-night cycle.
##
## Rotates the main DirectionalLight3D (the only shadow light), blends
## sky, ambient light and fog across Morning, Day, Sunset, Dusk and Night, and
## tells the world and the player car when to switch their night lights on.
## The cycle speed comes from Settings (set in the Developer panel).

var environment: Environment
var sun: DirectionalLight3D
var fill_light: DirectionalLight3D
var world = null
var car = null
var sky_material: ShaderMaterial
var moon_light: DirectionalLight3D

var hour := 10.0
var shadow_allowed := true
var base_ambient := 0.26
var night_factor := 0.0
var rain := false
var sun_direction := Vector3(0.3, 0.8, 0.3)
var cloud_strength := 0.35
var atmosphere_strength := 0.8

# Keyframes around the clock: hour, sky top, horizon, sun energy, sun colour,
# ambient multiplier, fog colour, fog energy, sunset glow, night light factor.
const KEYS: Array = [
	{"h": 0.0, "top": Color(0.015, 0.02, 0.05), "hor": Color(0.04, 0.05, 0.10), "sun": 0.0, "sc": Color(1.0, 0.96, 0.88), "amb": 2.00, "fog": Color(0.06, 0.07, 0.12), "fe": 0.40, "glow": 0.0, "night": 1.0},
	{"h": 4.8, "top": Color(0.015, 0.02, 0.05), "hor": Color(0.05, 0.06, 0.11), "sun": 0.0, "sc": Color(1.0, 0.96, 0.88), "amb": 2.00, "fog": Color(0.07, 0.08, 0.13), "fe": 0.40, "glow": 0.0, "night": 1.0},
	{"h": 5.5, "top": Color(0.16, 0.22, 0.44), "hor": Color(0.85, 0.55, 0.42), "sun": 0.75, "sc": Color(1.0, 0.72, 0.52), "amb": 1.20, "fog": Color(0.82, 0.62, 0.52), "fe": 0.50, "glow": 0.75, "night": 0.6},
	{"h": 6.8, "top": Color(0.15, 0.36, 0.70), "hor": Color(0.68, 0.78, 0.88), "sun": 1.35, "sc": Color(1.0, 0.92, 0.82), "amb": 0.95, "fog": Color(0.70, 0.75, 0.82), "fe": 0.55, "glow": 0.15, "night": 0.0},
	{"h": 9.0, "top": Color(0.16, 0.40, 0.76), "hor": Color(0.70, 0.80, 0.90), "sun": 1.50, "sc": Color(1.0, 0.96, 0.88), "amb": 1.00, "fog": Color(0.66, 0.72, 0.80), "fe": 0.55, "glow": 0.0, "night": 0.0},
	{"h": 16.0, "top": Color(0.16, 0.40, 0.76), "hor": Color(0.70, 0.80, 0.90), "sun": 1.50, "sc": Color(1.0, 0.96, 0.88), "amb": 1.00, "fog": Color(0.66, 0.72, 0.80), "fe": 0.55, "glow": 0.0, "night": 0.0},
	{"h": 17.6, "top": Color(0.18, 0.24, 0.50), "hor": Color(0.95, 0.52, 0.28), "sun": 1.10, "sc": Color(1.0, 0.60, 0.30), "amb": 0.90, "fog": Color(0.88, 0.56, 0.40), "fe": 0.52, "glow": 1.0, "night": 0.15},
	{"h": 19.0, "top": Color(0.06, 0.08, 0.22), "hor": Color(0.36, 0.26, 0.44), "sun": 0.25, "sc": Color(0.90, 0.50, 0.35), "amb": 1.40, "fog": Color(0.30, 0.26, 0.38), "fe": 0.45, "glow": 0.50, "night": 0.85},
	{"h": 20.2, "top": Color(0.015, 0.02, 0.05), "hor": Color(0.04, 0.05, 0.10), "sun": 0.0, "sc": Color(1.0, 0.96, 0.88), "amb": 2.00, "fog": Color(0.06, 0.07, 0.12), "fe": 0.40, "glow": 0.0, "night": 1.0},
	{"h": 24.0, "top": Color(0.015, 0.02, 0.05), "hor": Color(0.04, 0.05, 0.10), "sun": 0.0, "sc": Color(1.0, 0.96, 0.88), "amb": 2.00, "fog": Color(0.06, 0.07, 0.12), "fe": 0.40, "glow": 0.0, "night": 1.0},
]


func _ready() -> void:
	# The sun is the only shadow-casting light. A weak, shadowless blue moon
	# fill light keeps the world and the car readable after sunset.
	moon_light = DirectionalLight3D.new()
	moon_light.name = "MoonFill"
	moon_light.light_color = Color(0.60, 0.72, 1.0)
	moon_light.light_energy = 0.0
	moon_light.light_specular = 0.35
	moon_light.shadow_enabled = false
	moon_light.visible = false
	add_child(moon_light)
	_apply_hdri()
	set_time(hour)


## Load the day and night HDRI panoramas into a sky material (when present).
func _load_hdri_into(mat: ShaderMaterial) -> void:
	var entries: Array = [
		["res://assets/sky/apex_day.hdr", "hdri_sky", "hdri_strength"],
		["res://assets/sky/apex_night.hdr", "hdri_night_sky", "hdri_night_strength"],
	]
	for e in entries:
		if ResourceLoader.exists(e[0]):
			var tex = load(e[0])
			if tex is Texture2D:
				mat.set_shader_parameter(e[1], tex)
				mat.set_shader_parameter(e[2], 1.0)


## Feed the HDRI panorama bases to the sky material (if the textures exist).
func _apply_hdri() -> void:
	if sky_material == null:
		return
	_load_hdri_into(sky_material)


## Sky quality hook from Game._apply_graphics: procedural cloud layer strength
## and analytical atmospheric scattering strength.
func set_sky_extras(clouds: float, atmosphere: float) -> void:
	cloud_strength = clampf(clouds, 0.0, 1.0)
	atmosphere_strength = clampf(atmosphere, 0.0, 1.5)


## Build the sky material from the lightweight sky shader.
func create_sky() -> Sky:
	sky_material = ShaderMaterial.new()
	sky_material.shader = preload("res://scripts/daynight_sky.gdshader")
	_load_hdri_into(sky_material)
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	return sky


## Jump straight to an hour (0..24). Used by the Developer buttons.
func set_time(hours: float) -> void:
	hour = fposmod(hours, 24.0)
	_apply_frame()


func set_shadow_allowed(on: bool) -> void:
	shadow_allowed = on
	_apply_frame()


func set_base_ambient(value: float) -> void:
	base_ambient = value
	_apply_frame()


## Rain dims the sun and lowers the ambient light. The fog density is set by
## Game, because it depends on the graphics preset.
func set_rain(on: bool) -> void:
	rain = on
	_apply_frame()


func _process(delta: float) -> void:
	var speed: float = 0.0
	var speeds: Array = Settings.DAY_SPEED_VALUES
	if Settings.day_speed_index >= 0 and Settings.day_speed_index < speeds.size():
		speed = float(speeds[Settings.day_speed_index])
	if speed > 0.0:
		hour = fposmod(hour + speed * delta, 24.0)
	_apply_frame()


func _sample(h: float) -> Dictionary:
	var count := KEYS.size()
	for i in count - 1:
		var a: Dictionary = KEYS[i]
		var b: Dictionary = KEYS[i + 1]
		if h >= float(a.h) and h <= float(b.h):
			var t: float = (h - float(a.h)) / maxf(float(b.h) - float(a.h), 0.0001)
			return {
				"top": (a.top as Color).lerp(b.top, t),
				"hor": (a.hor as Color).lerp(b.hor, t),
				"sun": lerpf(float(a.sun), float(b.sun), t),
				"sc": (a.sc as Color).lerp(b.sc, t),
				"amb": lerpf(float(a.amb), float(b.amb), t),
				"fog": (a.fog as Color).lerp(b.fog, t),
				"fe": lerpf(float(a.fe), float(b.fe), t),
				"glow": lerpf(float(a.glow), float(b.glow), t),
				"night": lerpf(float(a.night), float(b.night), t),
			}
	return KEYS[0]


func _apply_frame() -> void:
	if sun == null:
		return
	var k := _sample(hour)
	night_factor = float(k.night)

	# Sun path: rises in the east (+X) at 6, peaks at 12, sets in the west at 18.
	var theta := (hour - 6.0) / 12.0 * PI
	var sun_dir := Vector3(cos(theta), sin(theta), 0.32).normalized()
	sun_direction = sun_dir
	# Moon sits roughly opposite the sun.
	var moon_theta := theta + PI
	var moon_dir := Vector3(cos(moon_theta), sin(moon_theta), -0.28).normalized()

	_aim(sun, sun_dir)
	sun.light_color = k.sc
	# 0.78 scales the keyframe sun down: the world tiles are bright PBR maps and
	# a full 1.5 sun blows them out under filmic tonemapping.
	sun.light_energy = float(k.sun) * 0.66 * (0.65 if rain else 1.0)
	sun.shadow_enabled = shadow_allowed and float(k.sun) > 0.08 and night_factor < 0.85

	if moon_light != null:
		_aim(moon_light, moon_dir)
		moon_light.visible = night_factor > 0.02
		moon_light.light_energy = 0.55 * night_factor

	if fill_light != null:
		fill_light.light_energy = 0.28 * (1.0 - night_factor * 0.7)

	if environment != null:
		environment.ambient_light_energy = base_ambient * float(k.amb) * (0.70 if rain else 1.0)
		environment.fog_light_color = k.fog
		environment.fog_light_energy = float(k.fe) * 0.72

	if sky_material != null:
		sky_material.set_shader_parameter("top_color", k.top)
		sky_material.set_shader_parameter("horizon_color", k.hor)
		sky_material.set_shader_parameter("ground_color", Color(0.07, 0.07, 0.09).lerp(Color(0.02, 0.02, 0.03), night_factor))
		sky_material.set_shader_parameter("sun_dir", sun_dir)
		sky_material.set_shader_parameter("sun_color", k.sc)
		sky_material.set_shader_parameter("moon_dir", moon_dir)
		sky_material.set_shader_parameter("sunset_color", Color(1.0, 0.45, 0.15))
		sky_material.set_shader_parameter("sun_strength", clampf(float(k.sun), 0.0, 1.2))
		sky_material.set_shader_parameter("moon_strength", night_factor)
		sky_material.set_shader_parameter("star_strength", clampf((night_factor - 0.25) / 0.75, 0.0, 1.0) * 0.85)
		sky_material.set_shader_parameter("horizon_glow", k.glow)
		sky_material.set_shader_parameter("cloud_strength", cloud_strength)
		sky_material.set_shader_parameter("atmosphere_strength", atmosphere_strength)

	if world != null and world.has_method("set_night"):
		world.set_night(night_factor)
	if car != null and car.has_method("set_night"):
		car.set_night(night_factor)


## Point a directional light along -dir (dir = direction toward the sun/moon).
func _aim(light: DirectionalLight3D, dir: Vector3) -> void:
	var z := dir.normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.001:
		x = Vector3.RIGHT
	x = x.normalized()
	var y := z.cross(x)
	light.basis = Basis(x, y, z)
