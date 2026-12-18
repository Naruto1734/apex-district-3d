extends Node
## Car sound controller: engine, brake and tyre screech.
##
## All sounds are small 11025 Hz mono loops built in code, so the project keeps
## no audio files and the memory cost stays tiny on phones. The engine pitch
## and volume follow speed and throttle, the brake cue plays on hard braking
## and on a lift-off, and the tyre screech fades in and out with the slide.
## Options > Music and audio toggle and the volume slider control this too.

var car = null

var _engine: AudioStreamPlayer
var _screech: AudioStreamPlayer
var _brake: AudioStreamPlayer
var _downshift: AudioStreamPlayer

var _gain := 1.0
var _screech_level := 0.0
var _was_braking := false
var _was_throttle := false
var _brake_cooldown := 0.0
var _downshift_cooldown := 0.0
var _paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_engine = _make_player(_build_engine(), true)
	_screech = _make_player(_build_screech(), true)
	_brake = _make_player(_build_brake(), false)
	_downshift = _make_player(_build_downshift(), false)
	if not Settings.music_changed.is_connected(_apply_settings):
		Settings.music_changed.connect(_apply_settings)
	_apply_settings()
	if _engine.stream != null and _gain > 0.0:
		_engine.play()
	if _screech.stream != null and _gain > 0.0:
		_screech.play()


func _make_player(stream: AudioStream, loop: bool) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = "Master"
	player.volume_db = -80.0
	add_child(player)
	return player


func _apply_settings() -> void:
	_gain = Settings.music_volume if Settings.music_enabled else 0.0
	if _gain <= 0.0:
		_stop_all()
	else:
		if _engine.stream != null and not _engine.playing:
			_engine.play()
		if _screech.stream != null and not _screech.playing:
			_screech.play()


func _stop_all() -> void:
	for player in [_engine, _screech, _brake, _downshift]:
		if player != null and player.playing:
			player.stop()
	_screech_level = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_set_paused(true)
	elif what == NOTIFICATION_UNPAUSED:
		_set_paused(false)


func _set_paused(paused: bool) -> void:
	_paused = paused
	for player in [_engine, _screech, _brake, _downshift]:
		if player != null:
			player.stream_paused = paused


func _physics_process(delta: float) -> void:
	if car == null:
		return
	# Keep in step with the tree even if the pause notification was missed.
	if get_tree().paused != _paused:
		_set_paused(get_tree().paused)
	if _paused:
		return
	if _gain <= 0.0:
		return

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
	var stats: Dictionary = car.stats
	var top_speed: float = maxf(float(stats.get("top_speed", 32.0)), 1.0)
	var speed_frac: float = clampf(speed / top_speed, 0.0, 1.0)
	# Faster, tuned cars get a higher, sportier pitch.
	var sport: float = clampf(top_speed / 32.0, 0.9, 1.25)
	sport = lerpf(0.94, 1.16, clampf((sport - 0.9) / 0.35, 0.0, 1.0))

	# --- Engine: pitch and volume follow speed and throttle ---
	var rpm: float = 0.44 + 0.72 * speed_frac + 0.20 * throttle + 0.06 * float(car.wheelspin)
	var engine_pitch: float = clampf(rpm * sport, 0.45, 2.2)
	_engine.pitch_scale = lerpf(_engine.pitch_scale, engine_pitch, clampf(8.0 * delta, 0.0, 1.0))
	var engine_level: float = (0.16 + 0.42 * throttle + 0.16 * speed_frac) * _gain
	_engine.volume_db = lerpf(_engine.volume_db, linear_to_db(maxf(engine_level, 0.0001)), clampf(10.0 * delta, 0.0, 1.0))

	# --- Tyre screech: fades in during a handbrake or a high-slip drift ---
	var slip_frac: float = clampf((float(car.slip_speed) - 2.2) / 5.0, 0.0, 1.0)
	var drift_frac: float = clampf((float(car.slip_speed) - 3.5) / 4.0, 0.0, 1.0) if bool(car.is_drifting) else 0.0
	var hand_frac: float = 0.85 if handbrake and speed > 1.2 else 0.0
	var spin_frac: float = clampf((float(car.wheelspin) - 0.55) / 0.45, 0.0, 1.0) * clampf(speed / 4.0, 0.0, 1.0)
	var screech_target: float = maxf(maxf(slip_frac, drift_frac), maxf(hand_frac, spin_frac))
	screech_target *= clampf(speed / 7.0, 0.0, 1.0)
	_screech_level = lerpf(_screech_level, screech_target, clampf(6.5 * delta, 0.0, 1.0))
	var screech_level: float = _screech_level * 0.62 * _gain
	_screech.volume_db = linear_to_db(maxf(screech_level, 0.0001))
	if _screech_level < 0.01:
		_screech.volume_db = -80.0
	_screech.pitch_scale = 0.92 + 0.16 * _screech_level + 0.05 * clampf(float(car.slip_speed) / 12.0, 0.0, 1.0)

	# --- Hard braking cue at speed ---
	_brake_cooldown = maxf(_brake_cooldown - delta, 0.0)
	var braking_hard: bool = brake > 0.5 and speed > 9.0 and not handbrake
	if braking_hard and not _was_braking and _brake_cooldown <= 0.0:
		_brake.volume_db = linear_to_db(maxf(0.55 * _gain, 0.0001))
		_brake.pitch_scale = clampf(0.9 + speed_frac * 0.35, 0.85, 1.35)
		_brake.play()
		_brake_cooldown = 0.7
	_was_braking = braking_hard

	# --- Lift-off / downshift drop-off when the gas is released at speed ---
	_downshift_cooldown = maxf(_downshift_cooldown - delta, 0.0)
	var on_throttle: bool = throttle > 0.4
	if not on_throttle and _was_throttle and speed > 5.0 and _downshift_cooldown <= 0.0:
		_downshift.volume_db = linear_to_db(maxf(0.40 * _gain, 0.0001))
		_downshift.pitch_scale = clampf(0.85 + speed_frac * 0.3, 0.8, 1.2)
		_downshift.play()
		_downshift_cooldown = 0.45
	_was_throttle = on_throttle


# ------------------------------------------------------------- streams ------

func _build_engine() -> AudioStreamWAV:
	var rate := 11025
	var frames := 5512                      # 0.5 s, so a 64 Hz base loops cleanly
	var data := PackedByteArray()
	data.resize(frames * 2)
	var base := 64.0                        # 32 full cycles in 0.5 s
	for i in frames:
		var t := float(i) / float(rate)
		var phase := TAU * base * t
		var sample := 0.42 * sin(phase)
		sample += 0.26 * sin(phase * 2.0 + 0.4)
		sample += 0.18 * sin(phase * 3.0)
		sample += 0.11 * sin(phase * 4.0 + 0.7)
		sample += 0.07 * sin(phase * 5.0)
		sample += 0.04 * sin(phase * 6.0)
		# Lumpy firing pulse: 16 Hz, 8 whole cycles in the loop.
		var pulse := 0.72 + 0.28 * sin(TAU * 16.0 * t)
		sample *= pulse
		sample *= 0.82
		_write_sample(data, i, sample)
	return _make_wave(data, rate, frames)


func _build_screech() -> AudioStreamWAV:
	var rate := 11025
	var frames := 5512                      # 0.5 s loop
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Every tone is an even whole number of Hz, so the loop has no seam.
	var tones: Array = [
		[720.0, 0.34], [1080.0, 0.26], [1260.0, 0.20],
		[1620.0, 0.16], [2340.0, 0.10], [2860.0, 0.06],
	]
	for i in frames:
		var t := float(i) / float(rate)
		var sample := 0.0
		for tone in tones:
			sample += sin(TAU * float(tone[0]) * t) * float(tone[1])
		sample *= 0.78 + 0.22 * sin(TAU * 6.0 * t) + 0.06 * rng.randf_range(-1.0, 1.0)
		sample *= 0.62
		_write_sample(data, i, sample)
	return _make_wave(data, rate, frames)


func _build_brake() -> AudioStreamWAV:
	var rate := 11025
	var frames := int(rate * 0.30)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8181
	var previous := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := exp(-t * 11.0)
		# Low-passed noise plus a soft descending rumble and a short squeal.
		var noise := rng.randf_range(-1.0, 1.0)
		previous = lerpf(previous, noise, 0.18)
		var sample := previous * 0.55
		sample += sin(TAU * 95.0 * t * (1.0 - t * 0.8)) * 0.28
		sample += sin(TAU * 1550.0 * t) * 0.18
		sample *= envelope * 0.9
		_write_sample(data, i, sample)
	return _make_wave(data, rate, frames)


func _build_downshift() -> AudioStreamWAV:
	var rate := 11025
	var frames := int(rate * 0.24)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2727
	var phase := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := clampf(t / 0.015, 0.0, 1.0) * exp(-t * 9.0)
		# Frequency falls from 150 Hz to 65 Hz, like an engine dropping a gear.
		var frequency := lerpf(150.0, 65.0, clampf(t / 0.24, 0.0, 1.0))
		phase += TAU * frequency / float(rate)
		var sample := sin(phase) * 0.55 + sin(phase * 2.0) * 0.22 + rng.randf_range(-1.0, 1.0) * 0.10
		sample *= envelope * 0.85
		_write_sample(data, i, sample)
	return _make_wave(data, rate, frames)


func _write_sample(data: PackedByteArray, index: int, sample: float) -> void:
	var value := int(clampf(sample, -1.0, 1.0) * 32767.0)
	data[index * 2] = value & 0xFF
	data[index * 2 + 1] = (value >> 8) & 0xFF


func _make_wave(data: PackedByteArray, rate: int, frames: int) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream
