extends Node
## Car sound controller: layered engine, gear shifts, brake and tyre screech.
##
## Engine: four real loop layers (850, 2000, 3500 and 5500 rpm) of a V8 or a
## four-cylinder, from the CC0 "GW Originals: Engine Loops" pack in
## res://audio/engine/. The controller simulates a 5-speed gearbox with speed
## and throttle, then crossfades the two nearest rpm layers, so the engine
## climbs and drops on every shift. A start sound plays at spawn and Reset.
## If the files are missing, a small code-made loop is used instead.
##
## Tyre screech, brake scrape/squeal and gear blips are small loops/noises made
## in code. The brake sound is a seamless loop that fades in while the brake is
## held and slides down in pitch as the car slows, like a Forza-style brake
## groan with a metallic squeal on top. Options > Music & audio toggle and the
## volume slider control all of it, and the Pause menu pauses it.

const ENGINE_DIR := "res://audio/engine/"
const LAYER_RPMS: Array = [850.0, 2000.0, 3500.0, 5500.0]
const GEAR_SHIFTS: Array = [0.14, 0.30, 0.50, 0.74]   # speed fraction of 5 gears
const GEAR_BASE_RPM: Array = [0.10, 0.22, 0.24, 0.26, 0.28]   # revs just after each shift
const SHIFT_TIME := 0.26
const SHIFT_DIP := 0.42
# Mix levels. The engine loops are all about -20 dBFS RMS. The small layer
# trims lift the idle layer for a phone speaker and stop high revs from getting
# harsh. The gains below keep the start, screech, brake and shift sounds in
# proportion to the engine at the default volume.
const LAYER_TRIM_DB := { "4cyl": [1.0, 0.0, -0.5, -1.5], "v8": [1.0, 0.0, -0.5, -1.8] }
const ENGINE_TRIM := 1.45
const START_GAIN := 0.76
const SCREECH_GAIN := 0.40
const BRAKE_GAIN := 0.95
const DOWNSHIFT_GAIN := 0.75
const BLIP_GAIN := 0.85

var car = null

var _layers: Array = []          # 4 AudioStreamPlayer (rpm layers)
var _layer_ready: Array = []     # bool per layer
var _start_player: AudioStreamPlayer
var _screech: AudioStreamPlayer
var _brake: AudioStreamPlayer
var _downshift: AudioStreamPlayer
var _blip: AudioStreamPlayer

var _engine_kind := ""
var _started := false
var _gain := 1.0
var _screech_level := 0.0
var _brake_level := 0.0
var _rpm := 0.10
var _gear := 0
var _shift_cut := 0.0
var _start_cut := 0.0
var _was_throttle := false
var _downshift_cooldown := 0.0
var _paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in LAYER_RPMS.size():
		_layers.append(_make_player(null, "Master"))
		_layer_ready.append(false)
	_start_player = _make_player(null, "Master")
	_screech = _make_player(_build_screech(), "Master")
	_brake = _make_player(_build_brake_loop(), "Master")
	_downshift = _make_player(_build_downshift(), "Master")
	_blip = _make_player(_build_blip(), "Master")
	if not Settings.music_changed.is_connected(_apply_settings):
		Settings.music_changed.connect(_apply_settings)
	_apply_settings()
	if _screech.stream != null and _gain > 0.0:
		_screech.play()
	if _brake.stream != null and _gain > 0.0:
		_brake.play()


func _make_player(stream: AudioStream, bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.volume_db = -80.0
	add_child(player)
	return player


func _apply_settings() -> void:
	_gain = Settings.music_volume if Settings.music_enabled else 0.0
	if _gain <= 0.0:
		_stop_all()
	else:
		for player in _layers:
			if player.stream != null and not player.playing:
				player.play()
		if _screech.stream != null and not _screech.playing:
			_screech.play()
		if _brake.stream != null and not _brake.playing:
			_brake.play()


func _stop_all() -> void:
	for player in _layers:
		if player != null and player.playing:
			player.stop()
	for player in [_start_player, _screech, _brake, _downshift, _blip]:
		if player != null and player.playing:
			player.stop()
	_screech_level = 0.0
	_brake_level = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_set_paused(true)
	elif what == NOTIFICATION_UNPAUSED:
		_set_paused(false)


func _set_paused(paused: bool) -> void:
	_paused = paused
	for player in _layers:
		if player != null:
			player.stream_paused = paused
	for player in [_start_player, _screech, _brake, _downshift, _blip]:
		if player != null:
			player.stream_paused = paused


## Load the V8 or four-cylinder rpm loops. Falls back to one small code loop.
func _ensure_engine(kind: String) -> void:
	if kind == _engine_kind and _started:
		return
	_engine_kind = kind
	var prefix: String = "v8" if kind == "v8" else "4cyl"
	var all_ok := true
	for i in LAYER_RPMS.size():
		var path: String = "%sengine_%s_%drpm_loop.ogg" % [ENGINE_DIR, prefix, int(LAYER_RPMS[i])]
		var stream: AudioStream = _load_stream(path)
		_layers[i].stream = stream
		_layer_ready[i] = stream != null
		if stream == null:
			all_ok = false
	if not all_ok:
		# Fallback: one code-made loop on the first layer.
		for i in _layers.size():
			_layers[i].stream = null
			_layer_ready[i] = false
			if _layers[i].playing:
				_layers[i].stop()
		_layers[0].stream = _build_engine_fallback()
		_layer_ready[0] = true
	var start_stream: AudioStream = _load_stream(ENGINE_DIR + "engine_4cyl_start.ogg")
	if start_stream != null:
		_start_player.stream = start_stream
	if _gain > 0.0:
		for i in _layers.size():
			if _layers[i].stream != null:
				_layers[i].play()


func _load_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is AudioStreamOggVorbis:
		(res as AudioStreamOggVorbis).loop = true
		return res
	if res is AudioStream:
		return res
	return null


## Play the engine start sound and fade the loops in, at spawn and on Reset.
func restart_engine() -> void:
	_started = true
	_start_cut = 0.9
	_rpm = 0.0
	_gear = 0
	_shift_cut = 0.0
	_was_throttle = false
	_brake_level = 0.0
	if _gain <= 0.0 or _start_player == null:
		return
	if _start_player.stream != null:
		_start_player.volume_db = linear_to_db(maxf(START_GAIN * _gain, 0.0001))
		_start_player.play()


func _physics_process(delta: float) -> void:
	if car == null:
		return
	if get_tree().paused != _paused:
		_set_paused(get_tree().paused)
	if _paused:
		return
	if _gain <= 0.0:
		return

	var stats: Dictionary = car.stats
	var kind: String = "v8" if String(stats.get("engine", "i4")) == "v8" else "i4"
	if not _started:
		_ensure_engine(kind)
		if _gain > 0.0:
			restart_engine()
	elif kind != _engine_kind:
		_ensure_engine(kind)

	var enabled: bool = bool(car.controls_enabled)
	var throttle: float = Controls.throttle if enabled else 0.0
	var brake: float = Controls.brake if enabled else 0.0
	var handbrake: bool = Controls.handbrake and enabled
	var speed: float = float(car.speed_kmh) / 3.6       # m/s
	# Upside down: the engine drops to idle, no throttle or drift sound.
	if car.get("is_upright") != null and not bool(car.is_upright):
		throttle = 0.0
		brake = 0.0
		handbrake = false
		speed = 0.0
	var top_speed: float = maxf(float(stats.get("top_speed", 32.0)), 1.0)
	var speed_frac: float = clampf(speed / top_speed, 0.0, 1.0)

	# --- Gearbox: 5 gears. rpm 0..1 climbs inside the gear, drops on a shift ---
	var gear := 0
	while gear < GEAR_SHIFTS.size() and speed_frac > float(GEAR_SHIFTS[gear]):
		gear += 1
	var lo: float = 0.0 if gear == 0 else float(GEAR_SHIFTS[gear - 1])
	var hi: float = float(GEAR_SHIFTS[gear]) if gear < GEAR_SHIFTS.size() else 1.0
	var in_gear: float = clampf((speed_frac - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)
	var rpm_target := 0.0
	if speed < 0.6:
		# Idle sits on the 850 rpm layer. The throttle free-revs the engine.
		rpm_target = 0.45 * throttle
	else:
		var base_rpm: float = float(GEAR_BASE_RPM[clampi(gear, 0, GEAR_BASE_RPM.size() - 1)])
		rpm_target = base_rpm + (0.96 - base_rpm) * in_gear + 0.06 * throttle
	rpm_target = clampf(rpm_target, 0.0, 1.02)
	if gear != _gear:
		# Each upshift under throttle gets a short torque dip and a soft blip.
		if gear > _gear and speed > 2.0 and throttle > 0.1:
			_shift_cut = SHIFT_TIME
			if _blip.stream != null and _gain > 0.0:
				_blip.volume_db = linear_to_db(maxf(BLIP_GAIN * _gain, 0.0001))
				_blip.pitch_scale = 0.96 + 0.10 * speed_frac
				_blip.play()
		elif gear < _gear and speed > 4.0 and brake > 0.25 and _downshift_cooldown <= 0.0:
			# Braking downshift: a low exhaust pulse as the gearbox drops a gear.
			_downshift_cooldown = 0.42
			if _downshift.stream != null and _gain > 0.0:
				_downshift.volume_db = linear_to_db(maxf(DOWNSHIFT_GAIN * _gain, 0.0001))
				_downshift.pitch_scale = 0.88 + 0.16 * speed_frac
				_downshift.play()
		_gear = gear
	# Rising revs follow fast (throttle blip), falling revs settle a little slower.
	var follow: float = 14.0 if rpm_target > _rpm else 10.0
	_rpm = lerpf(_rpm, rpm_target, clampf(follow * delta, 0.0, 1.0))
	_shift_cut = maxf(_shift_cut - delta, 0.0)
	_start_cut = maxf(_start_cut - delta, 0.0)

	# --- Engine layers: crossfade the two rpm layers nearest to the revs ------
	# The layer choice uses the true revs, so idle always sits on the 850 rpm
	# layer. engine_pitch is a playback pitch trim, so each car keeps its own
	# idle tone without jumping to the wrong layer.
	var pitch_mul: float = clampf(float(stats.get("engine_pitch", 1.0)), 0.82, 1.22)
	var nominal_rpm: float = lerpf(float(LAYER_RPMS[0]), float(LAYER_RPMS[LAYER_RPMS.size() - 1]), clampf(_rpm, 0.0, 1.0))
	var weights: Array = [0.0, 0.0, 0.0, 0.0]
	if nominal_rpm <= float(LAYER_RPMS[0]):
		weights[0] = 1.0
	elif nominal_rpm >= float(LAYER_RPMS[LAYER_RPMS.size() - 1]):
		weights[weights.size() - 1] = 1.0
	else:
		for i in LAYER_RPMS.size() - 1:
			var a: float = float(LAYER_RPMS[i])
			var b: float = float(LAYER_RPMS[i + 1])
			if nominal_rpm >= a and nominal_rpm <= b:
				var f: float = log(nominal_rpm / a) / log(b / a)
				weights[i] = 1.0 - f
				weights[i + 1] = f
				break
	var engine_gain: float = (0.60 + 0.50 * throttle + 0.28 * speed_frac) * ENGINE_TRIM * _gain
	if _start_cut > 0.0:
		engine_gain *= clampf(1.0 - _start_cut / 0.9, 0.0, 1.0)
	if _shift_cut > 0.0:
		# Smooth torque dip: quick fall, then a longer ease back up.
		var progress: float = 1.0 - _shift_cut / SHIFT_TIME
		var dip: float = (progress / 0.3) if progress < 0.3 else (1.0 - (progress - 0.3) / 0.7)
		dip = clampf(dip, 0.0, 1.0)
		dip = dip * dip * (3.0 - 2.0 * dip)
		engine_gain *= lerpf(1.0, SHIFT_DIP, dip)
	var trims: Array = LAYER_TRIM_DB["v8"] if kind == "v8" else LAYER_TRIM_DB["4cyl"]
	var single_layer: bool = _layer_ready[0] and not _layer_ready[1]
	for i in _layers.size():
		var player: AudioStreamPlayer = _layers[i]
		if player == null or player.stream == null:
			continue
		var w: float = 1.0 if single_layer else float(weights[i])
		var level: float = w * engine_gain
		player.volume_db = linear_to_db(maxf(level, 0.0001)) + float(trims[i]) if level > 0.001 else -80.0
		if single_layer:
			player.pitch_scale = clampf((nominal_rpm / 2200.0) * pitch_mul, 0.6, 2.2)
		else:
			player.pitch_scale = pitch_mul
		if level > 0.001 and not player.playing:
			player.play()

	# --- Tyre screech: fades in during a handbrake or a high-slip drift ---
	var slip_frac: float = clampf((float(car.slip_speed) - 2.2) / 5.0, 0.0, 1.0)
	var drift_frac: float = clampf((float(car.slip_speed) - 3.5) / 4.0, 0.0, 1.0) if bool(car.is_drifting) else 0.0
	var hand_frac: float = 0.65 if handbrake and speed > 1.2 else 0.0
	var spin_frac: float = clampf((float(car.wheelspin) - 0.55) / 0.45, 0.0, 1.0) * clampf(speed / 4.0, 0.0, 1.0)
	var screech_target: float = maxf(maxf(slip_frac, drift_frac), maxf(hand_frac, spin_frac))
	screech_target *= clampf(speed / 7.0, 0.0, 1.0)
	_screech_level = lerpf(_screech_level, screech_target, clampf(5.5 * delta, 0.0, 1.0))
	var screech_level: float = _screech_level * SCREECH_GAIN * _gain
	_screech.volume_db = linear_to_db(maxf(screech_level, 0.0001)) if _screech_level >= 0.01 else -80.0
	_screech.pitch_scale = 0.92 + 0.12 * _screech_level + 0.05 * clampf(float(car.slip_speed) / 12.0, 0.0, 1.0)

	# --- Brake: continuous scrape and metallic squeal while the brake is held ---
	# Like Forza: the friction groan follows the pedal, and its pitch slides
	# down as the car slows. It fades out at walking pace so the stop is clean.
	# Only forward motion makes brake noise: holding BRAKE at a stop engages
	# reverse, and reversing should not scrape the brakes.
	var forward_speed: float = float(car.linear_velocity.dot(-car.global_transform.basis.z))
	var brake_target := 0.0
	if brake > 0.08 and forward_speed > 1.2 and not handbrake:
		brake_target = clampf((brake - 0.08) / 0.92, 0.0, 1.0)
		brake_target *= clampf(forward_speed / 5.0, 0.0, 1.0)
		brake_target *= 0.55 + 0.45 * clampf(forward_speed / 22.0, 0.0, 1.0)
	var brake_follow: float = 12.0 if brake_target > _brake_level else 7.0
	_brake_level = lerpf(_brake_level, brake_target, clampf(brake_follow * delta, 0.0, 1.0))
	var brake_gain: float = _brake_level * BRAKE_GAIN * _gain
	_brake.volume_db = linear_to_db(maxf(brake_gain, 0.0001)) if _brake_level >= 0.01 else -80.0
	_brake.pitch_scale = clampf(0.80 + 0.42 * clampf(forward_speed / 28.0, 0.0, 1.0) + 0.06 * _brake_level, 0.78, 1.35)

	# --- Lift-off burble when the gas is released at speed ---
	_downshift_cooldown = maxf(_downshift_cooldown - delta, 0.0)
	var on_throttle: bool = throttle > 0.4
	if not on_throttle and _was_throttle and speed > 5.0 and _downshift_cooldown <= 0.0:
		_downshift.volume_db = linear_to_db(maxf(DOWNSHIFT_GAIN * _gain, 0.0001))
		_downshift.pitch_scale = clampf(0.85 + speed_frac * 0.3, 0.8, 1.2)
		_downshift.play()
		_downshift_cooldown = 0.45
	_was_throttle = on_throttle


func _write_sample(data: PackedByteArray, index: int, sample: float) -> void:
	var value := int(clampf(sample, -1.0, 1.0) * 32767.0)
	data[index * 2] = value & 0xFF
	data[index * 2 + 1] = (value >> 8) & 0xFF


func _make_wave(data: PackedByteArray, rate: int, frames: int, loop: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = frames
	return stream


# ------------------------------------------------------------- fallback -----

## Used only if the bundled engine files are missing. Small 0.5 s loop.
func _build_engine_fallback() -> AudioStreamWAV:
	var rate := 11025
	var frames := 5512
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var phase := TAU * 64.0 * t
		var sample := 0.42 * sin(phase) + 0.26 * sin(phase * 2.0 + 0.4)
		sample += 0.18 * sin(phase * 3.0) + 0.11 * sin(phase * 4.0 + 0.7)
		sample *= 0.72 + 0.28 * sin(TAU * 16.0 * t)
		_write_sample(data, i, sample * 0.8)
	return _make_wave(data, rate, frames, true)


# ------------------------------------------------------- code-made sounds ---

func _build_screech() -> AudioStreamWAV:
	var rate := 16000
	var frames := 8000                       # 0.5 s loop
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6021
	# Lower, rounder tyre squeal with a band of noise. All tones are whole Hz.
	# The upper tones are kept soft so the screech is not piercing on a phone.
	var tones: Array = [
		[520.0, 0.34], [780.0, 0.28], [1040.0, 0.20],
		[1320.0, 0.12], [1620.0, 0.07], [2100.0, 0.04],
	]
	var noise_lp := 0.0
	var noise_prev := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var sample := 0.0
		for tone in tones:
			sample += sin(TAU * float(tone[0]) * t) * float(tone[1])
		# Low-passed noise gives the sliding-tyre hiss around the squeal.
		noise_lp = lerpf(noise_lp, rng.randf_range(-1.0, 1.0), 0.22)
		noise_prev = lerpf(noise_prev, noise_lp, 0.35)
		sample = sample * 0.62 + (noise_lp - noise_prev) * 1.6
		sample *= 0.86 + 0.10 * sin(TAU * 4.0 * t) + 0.04 * sin(TAU * 11.0 * t)
		_write_sample(data, i, sample * 0.50)
	return _make_wave(data, rate, frames, true)


## Seamless 0.5 s brake loop: low rotor rumble, a rough mid friction scrape
## and a soft metallic squeal. Every partial is an even number of Hz, so it
## has a whole number of cycles in 0.5 s and the loop joins with no click.
func _build_brake_loop() -> AudioStreamWAV:
	var rate := 16000
	var frames := 8000                       # 0.5 s loop
	var data := PackedByteArray()
	data.resize(frames * 2)
	var parts: Array = [
		[46.0, 0.30], [92.0, 0.26], [138.0, 0.20], [184.0, 0.15], [230.0, 0.10],
		[410.0, 0.12], [468.0, 0.14], [522.0, 0.13], [596.0, 0.12],
		[664.0, 0.11], [738.0, 0.10], [812.0, 0.09], [886.0, 0.08], [954.0, 0.07],
		[1120.0, 0.06], [1340.0, 0.055], [1580.0, 0.05], [1860.0, 0.045],
		[2140.0, 0.04], [2460.0, 0.03], [2760.0, 0.025], [3050.0, 0.02],
	]
	var raw := PackedFloat32Array()
	raw.resize(frames)
	var sum_sq := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var sample := 0.0
		for part in parts:
			var freq: float = part[0]
			# A slow phase wobble gives the friction noise a rough rubbing feel.
			sample += sin(TAU * freq * t + 0.35 * sin(TAU * 6.0 * t + freq * 0.01)) * float(part[1])
		# Rough scrape pulses (12 Hz and 18 Hz, whole cycles per loop).
		sample *= 0.80 + 0.14 * sin(TAU * 12.0 * t) + 0.06 * sin(TAU * 18.0 * t + 0.7)
		raw[i] = sample
		sum_sq += sample * sample
	# Normalise to a steady level so the runtime gain controls loudness.
	var rms := sqrt(sum_sq / float(frames))
	var scale := 0.10 / maxf(rms, 0.001)
	for i in frames:
		_write_sample(data, i, raw[i] * scale)
	return _make_wave(data, rate, frames, true)


func _build_downshift() -> AudioStreamWAV:
	var rate := 16000
	var frames := int(rate * 0.26)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2727
	var phase := 0.0
	var lp := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := clampf(t / 0.02, 0.0, 1.0) * exp(-t * 8.5)
		# Two soft exhaust pulses falling in pitch, with a little rasp.
		var frequency := lerpf(128.0, 62.0, clampf(t / 0.26, 0.0, 1.0))
		phase += TAU * frequency / float(rate)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.10)
		var sample := sin(phase) * 0.50 + sin(phase * 2.0 + 0.5) * 0.20 + lp * 0.45
		_write_sample(data, i, sample * envelope * 0.62)
	return _make_wave(data, rate, frames, false)


func _build_blip() -> AudioStreamWAV:
	var rate := 16000
	var frames := int(rate * 0.09)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5151
	var lp := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := clampf(t / 0.004, 0.0, 1.0) * exp(-t * 46.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.2)
		var sample := sin(TAU * 110.0 * t) * 0.4 + lp * 0.6
		_write_sample(data, i, sample * envelope * 0.7)
	return _make_wave(data, rate, frames, false)
