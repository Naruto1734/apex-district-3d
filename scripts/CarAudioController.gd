extends Node3D
## CarAudioController: 3D vehicle audio with per-car banks and pooled players.
## Loads per-car audio from res://audio/cars/<car_id>/ and falls back to the
## shared engine loops or code-made sounds when files are missing.

const ENGINE_DIR := "res://audio/engine/"
const LAYER_RPMS: Array = [850.0, 2000.0, 3500.0, 5500.0]
const GEAR_SHIFTS: Array = [0.14, 0.30, 0.50, 0.74]
const GEAR_BASE_RPM: Array = [0.10, 0.22, 0.24, 0.26, 0.28]
const SHIFT_TIME := 0.26
const SHIFT_DIP := 0.42
const LAYER_TRIM_DB := { "4cyl": [1.0, 0.0, -0.5, -1.5], "v8": [1.0, 0.0, -0.5, -1.8] }
const ENGINE_TRIM := 1.45
const START_GAIN := 0.76
const SCREECH_GAIN := 0.40
const BRAKE_GAIN := 0.95
const DOWNSHIFT_GAIN := 0.75
const BLIP_GAIN := 0.85
const POOL_SIZE := 8

var car = null
var backup_chime_enabled := false

var _bank_index := -1
var _engine_kind := ""
var _started := false
var _gain := 1.0
var _paused := false

var _engine_players: Array = []
var _engine_streams: Array = []
var _engine_ready: Array = []
var _layer_rpms: Array = []

var _start_player: AudioStreamPlayer3D
var _screech: AudioStreamPlayer3D
var _brake: AudioStreamPlayer3D
var _reverse: AudioStreamPlayer3D
var _shift: AudioStreamPlayer3D
var _backfire: AudioStreamPlayer3D
var _turbo: AudioStreamPlayer3D
var _chime: AudioStreamPlayer3D
var _pool: Array = []

var _rpm := 0.10
var _gear := 0
var _shift_cut := 0.0
var _start_cut := 0.0
var _was_throttle := false
var _downshift_cooldown := 0.0
var _screech_level := 0.0
var _brake_level := 0.0
var _was_grounded := true
var _reverse_level := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in 4:
		var p := _make_player(null)
		_engine_players.append(p)
		_engine_streams.append(null)
		_engine_ready.append(false)
	_start_player = _make_player(null)
	_screech = _make_player(_build_screech())
	_brake = _make_player(_build_brake_loop())
	_reverse = _make_player(_build_reverse_whine())
	_shift = _make_player(_build_blip())
	_backfire = _make_player(_build_downshift())
	_turbo = _make_player(_build_turbo_spool())
	_chime = _make_player(_build_chime())
	for i in POOL_SIZE:
		_pool.append(_make_player(null))
	if not Settings.music_changed.is_connected(_apply_settings):
		Settings.music_changed.connect(_apply_settings)
	_apply_settings()
	if _screech.stream != null and _gain > 0.0:
		_screech.play()
	if _brake.stream != null and _gain > 0.0:
		_brake.play()
	if _reverse.stream != null and _gain > 0.0:
		_reverse.play()
	if _turbo.stream != null and _gain > 0.0:
		_turbo.play()

func _make_player(stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "Master"
	player.max_distance = 90.0
	player.unit_size = 8.0
	player.volume_db = -80.0
	add_child(player)
	return player

func _apply_settings() -> void:
	_gain = Settings.music_volume if Settings.music_enabled else 0.0
	if _gain <= 0.0:
		_stop_all()
	else:
		for player in _engine_players:
			if player.stream != null and not player.playing:
				player.play()
		for p in [_screech, _brake, _reverse, _turbo]:
			if p.stream != null and not p.playing:
				p.play()

func _stop_all() -> void:
	for player in _engine_players:
		if player != null and player.playing:
			player.stop()
	for player in [_start_player, _screech, _brake, _reverse, _shift, _backfire, _turbo, _chime]:
		if player != null and player.playing:
			player.stop()
	_screech_level = 0.0
	_brake_level = 0.0
	_reverse_level = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_set_paused(true)
	elif what == NOTIFICATION_UNPAUSED:
		_set_paused(false)

func _set_paused(paused: bool) -> void:
	_paused = paused
	for player in _engine_players:
		if player != null:
			player.stream_paused = paused
	for player in [_start_player, _screech, _brake, _reverse, _shift, _backfire, _turbo, _chime]:
		if player != null:
			player.stream_paused = paused
	for player in _pool:
		if player != null:
			player.stream_paused = paused

## Load an OGG stream. Looping is off by default for one-shot sounds (start,
## shift, backfire) so they stop when they end instead of repeating forever.
func _load_stream(path: String, loop: bool = true) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var res = load(path)
	if res is AudioStreamOggVorbis:
		(res as AudioStreamOggVorbis).loop = loop
		return res
	if res is AudioStream:
		return res
	return null

func _ensure_engine() -> void:
	if car == null:
		return
	var idx := 0
	if GameState != null:
		idx = clampi(GameState.current_car, 0, 1000)
	var kind := "v8"
	if car.stats != null:
		kind = "v8" if String(car.stats.get("engine", "i4")) == "v8" else "i4"
	if _started and idx == _bank_index and kind == _engine_kind:
		return
	_bank_index = idx
	_engine_kind = kind
	var base := "res://audio/cars/%d/" % idx
	var idle := _load_stream(base + "engine_idle.ogg")
	var mid := _load_stream(base + "engine_mid.ogg")
	var high := _load_stream(base + "engine_high.ogg")
	var reverse_stream := _load_stream(base + "reverse_whine.ogg")
	var brake_stream := _load_stream(base + "brake_screech.ogg")
	var shift_stream := _load_stream(base + "shift.ogg", false)
	var backfire_stream := _load_stream(base + "backfire.ogg", false)
	var has_bank := idle != null or mid != null or high != null or reverse_stream != null or brake_stream != null or shift_stream != null or backfire_stream != null
	if has_bank:
		_engine_streams = [idle, mid, high]
		_layer_rpms = [850.0, 2200.0, 5000.0]
	else:
		var prefix := "v8" if kind == "v8" else "4cyl"
		_engine_streams = []
		_layer_rpms = []
		for rpm in LAYER_RPMS:
			var path := "%sengine_%s_%drpm_loop.ogg" % [ENGINE_DIR, prefix, int(rpm)]
			_engine_streams.append(_load_stream(path))
			_layer_rpms.append(rpm)
	var all_ok := false
	for s in _engine_streams:
		if s != null:
			all_ok = true
	if not all_ok:
		_engine_streams = [_build_engine_fallback()]
		_layer_rpms = [850.0]
	for i in _engine_players.size():
		var stream: AudioStream = null
		if i < _engine_streams.size():
			stream = _engine_streams[i]
		_engine_players[i].stream = stream
		_engine_ready[i] = stream != null
		if stream != null and _engine_players[i].playing == false and _gain > 0.0:
			_engine_players[i].play()
	# Use bank sounds when present, otherwise keep the code-made fallbacks.
	if reverse_stream != null:
		_reverse.stream = reverse_stream
	if brake_stream != null:
		_brake.stream = brake_stream
	if shift_stream != null:
		_shift.stream = shift_stream
	if backfire_stream != null:
		_backfire.stream = backfire_stream

func restart_engine() -> void:
	_started = true
	_start_cut = 0.9
	_rpm = 0.0
	_gear = 0
	_shift_cut = 0.0
	_was_throttle = false
	_brake_level = 0.0
	_reverse_level = 0.0
	if _gain <= 0.0 or _start_player == null:
		return
	# One-shot start sound from the shared engine bank. It plays once; the
	# per-car idle loop takes over as the engine layers fade in.
	var start_stream: AudioStream = null
	if _engine_kind == "v8":
		start_stream = _load_stream(ENGINE_DIR + "engine_v8_start.ogg", false)
	if start_stream == null:
		start_stream = _load_stream(ENGINE_DIR + "engine_4cyl_start.ogg", false)
	if start_stream == null and GameState != null:
		var base := "res://audio/cars/%d/" % clampi(GameState.current_car, 0, 1000)
		start_stream = _load_stream(base + "engine_idle.ogg", false)
	if start_stream != null:
		_start_player.stream = start_stream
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
	if not _started:
		_ensure_engine()
		if _gain > 0.0:
			restart_engine()
	elif _bank_index != (GameState.current_car if GameState != null else _bank_index):
		_ensure_engine()

	var stats: Dictionary = car.stats
	var enabled: bool = bool(car.controls_enabled)
	var throttle: float = Controls.throttle if enabled else 0.0
	var brake: float = Controls.brake if enabled else 0.0
	var handbrake: bool = Controls.handbrake and enabled
	var speed: float = float(car.speed_kmh) / 3.6
	if car.get("is_upright") != null and not bool(car.is_upright):
		throttle = 0.0
		brake = 0.0
		handbrake = false
		speed = 0.0
	var top_speed: float = maxf(float(stats.get("top_speed", 32.0)), 1.0)
	var speed_frac: float = clampf(speed / top_speed, 0.0, 1.0)

	# gearbox
	var reversing: bool = false
	if car.linear_velocity != null:
		var forward: Vector3 = -car.global_transform.basis.z
		var fwd_speed: float = car.linear_velocity.dot(forward)
		reversing = fwd_speed < -0.5

	var gear := 0
	if not reversing:
		while gear < GEAR_SHIFTS.size() and speed_frac > float(GEAR_SHIFTS[gear]):
			gear += 1
	if reversing:
		_gear = -1
	elif gear != _gear:
		if gear > _gear and speed > 2.0 and throttle > 0.1:
			_shift_cut = SHIFT_TIME
			if _shift.stream != null and _gain > 0.0:
				_shift.volume_db = linear_to_db(maxf(BLIP_GAIN * _gain, 0.0001))
				_shift.pitch_scale = 0.96 + 0.10 * speed_frac
				_shift.play()
		elif gear < _gear and speed > 4.0 and brake > 0.25 and _downshift_cooldown <= 0.0:
			_downshift_cooldown = 0.42
			if _backfire.stream != null and _gain > 0.0:
				_backfire.volume_db = linear_to_db(maxf(DOWNSHIFT_GAIN * _gain, 0.0001))
				_backfire.pitch_scale = 0.88 + 0.16 * speed_frac
				_backfire.play()
		_gear = gear

	var lo: float = 0.0 if gear == 0 else float(GEAR_SHIFTS[gear - 1])
	var hi: float = float(GEAR_SHIFTS[gear]) if gear < GEAR_SHIFTS.size() else 1.0
	var in_gear: float = clampf((speed_frac - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)
	var rpm_target := 0.0
	if speed < 0.6 and not reversing:
		rpm_target = 0.45 * throttle
	elif reversing:
		rpm_target = 0.35 + 0.3 * clampf(speed / 4.0, 0.0, 1.0)
	else:
		var base_rpm: float = float(GEAR_BASE_RPM[clampi(gear, 0, GEAR_BASE_RPM.size() - 1)])
		rpm_target = base_rpm + (0.96 - base_rpm) * in_gear + 0.06 * throttle
	rpm_target = clampf(rpm_target, 0.0, 1.02)
	var follow: float = 14.0 if rpm_target > _rpm else 10.0
	_rpm = lerpf(_rpm, rpm_target, clampf(follow * delta, 0.0, 1.0))
	_shift_cut = maxf(_shift_cut - delta, 0.0)
	_start_cut = maxf(_start_cut - delta, 0.0)

	# engine layers
	var pitch_mul: float = clampf(float(stats.get("engine_pitch", 1.0)), 0.82, 1.22)
	# One weight per loaded engine layer (3 for a per-car bank, 4 for the shared
	# loops or the single code-made fallback). The player pool has 4 slots.
	var n: int = mini(_engine_streams.size(), _engine_players.size())
	var weights: Array = []
	for i in n:
		weights.append(0.0)
	if n == 3:
		if _rpm < 0.333:
			weights[0] = 1.0 - _rpm * 3.0
			weights[1] = _rpm * 3.0
		elif _rpm < 0.666:
			var t: float = (_rpm - 0.333) * 3.0
			weights[1] = 1.0 - t
			weights[2] = t
		else:
			weights[2] = 1.0
	elif n == 4:
		var nominal_rpm: float = lerpf(float(_layer_rpms[0]), float(_layer_rpms[3]), clampf(_rpm, 0.0, 1.0))
		if nominal_rpm <= float(_layer_rpms[0]):
			weights[0] = 1.0
		elif nominal_rpm >= float(_layer_rpms[3]):
			weights[3] = 1.0
		else:
			for i in 3:
				var a: float = float(_layer_rpms[i])
				var b: float = float(_layer_rpms[i + 1])
				if nominal_rpm >= a and nominal_rpm <= b:
					var f: float = log(nominal_rpm / a) / log(b / a)
					weights[i] = 1.0 - f
					weights[i + 1] = f
					break
	else:
		weights[0] = 1.0

	var engine_gain: float = (0.60 + 0.50 * throttle + 0.28 * speed_frac) * ENGINE_TRIM * _gain
	if _start_cut > 0.0:
		engine_gain *= clampf(1.0 - _start_cut / 0.9, 0.0, 1.0)
	if _shift_cut > 0.0:
		var progress: float = 1.0 - _shift_cut / SHIFT_TIME
		var dip: float = (progress / 0.3) if progress < 0.3 else (1.0 - (progress - 0.3) / 0.7)
		dip = clampf(dip, 0.0, 1.0)
		dip = dip * dip * (3.0 - 2.0 * dip)
		engine_gain *= lerpf(1.0, SHIFT_DIP, dip)
	var kind := "v8" if String(stats.get("engine", "i4")) == "v8" else "i4"
	var trims: Array = LAYER_TRIM_DB["v8"] if kind == "v8" else LAYER_TRIM_DB["4cyl"]
	for i in _engine_players.size():
		var player: AudioStreamPlayer3D = _engine_players[i]
		if player == null or player.stream == null:
			continue
		var w: float = float(weights[i]) if i < weights.size() else 0.0
		var level: float = w * engine_gain
		var trim_db: float = 0.0
		if i < trims.size():
			trim_db = float(trims[i])
		player.volume_db = (linear_to_db(maxf(level, 0.0001)) + trim_db) if level > 0.001 else -80.0
		player.pitch_scale = clampf(pitch_mul * (0.7 + 0.6 * _rpm), 0.6, 2.2)
		if level > 0.001 and not player.playing:
			player.play()

	# screech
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

	# brake
	var forward_speed: float = 0.0
	if car.linear_velocity != null:
		forward_speed = float(car.linear_velocity.dot(-car.global_transform.basis.z))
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
	# abs tick on hard braking at speed
	if brake > 0.6 and forward_speed > 15.0 and _downshift_cooldown <= 0.0:
		_downshift_cooldown = 0.12
		_play_one_shot(_shift.stream if _shift.stream != null else null, 0.35 * _gain, 1.4)

	# reverse whine
	var reverse_target := 0.0
	if reversing:
		reverse_target = clampf(speed / 8.0, 0.2, 1.0)
	_reverse_level = lerpf(_reverse_level, reverse_target, clampf(6.0 * delta, 0.0, 1.0))
	var reverse_gain: float = _reverse_level * 0.7 * _gain
	_reverse.volume_db = linear_to_db(maxf(reverse_gain, 0.0001)) if _reverse_level >= 0.01 else -80.0
	_reverse.pitch_scale = clampf(0.9 + 0.3 * clampf(speed / 6.0, 0.0, 1.0), 0.9, 1.5)
	if reversing and backup_chime_enabled and _chime.stream != null:
		if not _chime.playing:
			_chime.play()

	# turbo spool
	var boost_pressure: float = 0.0
	if car.get("nitro_boosting") != null and bool(car.nitro_boosting):
		boost_pressure = 1.0
	elif throttle > 0.8:
		boost_pressure = 0.4
	var turbo_target := boost_pressure
	_turbo.volume_db = linear_to_db(maxf(turbo_target * 0.5 * _gain, 0.0001)) if turbo_target > 0.01 else -80.0
	_turbo.pitch_scale = clampf(1.2 + 0.6 * speed_frac, 1.2, 2.0)

	# lift-off backfire
	_downshift_cooldown = maxf(_downshift_cooldown - delta, 0.0)
	var on_throttle: bool = throttle > 0.4
	if not on_throttle and _was_throttle and speed > 5.0 and _rpm > 0.5 and _downshift_cooldown <= 0.0:
		_backfire.volume_db = linear_to_db(maxf(DOWNSHIFT_GAIN * _gain, 0.0001))
		_backfire.pitch_scale = clampf(0.85 + speed_frac * 0.3, 0.8, 1.2)
		_backfire.play()
		_downshift_cooldown = 0.45
	_was_throttle = on_throttle

	# suspension thud on landing
	var grounded: bool = true
	if car.get("_grounded") != null:
		grounded = bool(car._grounded)
	if grounded and not _was_grounded:
		if car.linear_velocity != null and absf(car.linear_velocity.y) > 3.0:
			_play_one_shot(_backfire.stream, 0.5 * _gain, 0.6)
	_was_grounded = grounded

func _play_one_shot(stream: AudioStream, volume: float, pitch: float) -> void:
	if stream == null or volume <= 0.0:
		return
	var player: AudioStreamPlayer3D = null
	for p in _pool:
		if not p.playing:
			player = p
			break
	if player == null:
		player = _pool[0]
	player.stream = stream
	player.volume_db = linear_to_db(maxf(volume, 0.0001))
	player.pitch_scale = pitch
	player.play()

# code-made sounds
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

func _build_screech() -> AudioStreamWAV:
	var rate := 16000
	var frames := 8000
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6021
	var tones: Array = [[520.0, 0.34], [780.0, 0.28], [1040.0, 0.20], [1320.0, 0.12], [1620.0, 0.07], [2100.0, 0.04]]
	var noise_lp := 0.0
	var noise_prev := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var sample := 0.0
		for tone in tones:
			sample += sin(TAU * float(tone[0]) * t) * float(tone[1])
		noise_lp = lerpf(noise_lp, rng.randf_range(-1.0, 1.0), 0.22)
		noise_prev = lerpf(noise_prev, noise_lp, 0.35)
		sample = sample * 0.62 + (noise_lp - noise_prev) * 1.6
		sample *= 0.86 + 0.10 * sin(TAU * 4.0 * t) + 0.04 * sin(TAU * 11.0 * t)
		_write_sample(data, i, sample * 0.50)
	return _make_wave(data, rate, frames, true)

func _build_brake_loop() -> AudioStreamWAV:
	var rate := 16000
	var frames := 8000
	var data := PackedByteArray()
	data.resize(frames * 2)
	var parts: Array = [[46.0, 0.30], [92.0, 0.26]]
	var raw := PackedFloat32Array()
	raw.resize(frames)
	var sum_sq := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var sample := 0.0
		for part in parts:
			sample += sin(TAU * float(part[0]) * t) * float(part[1])
		raw[i] = sample
		sum_sq += sample * sample
	var rms := sqrt(sum_sq / float(frames))
	var scale := 0.10 / maxf(rms, 0.001)
	for i in frames:
		_write_sample(data, i, raw[i] * scale)
	return _make_wave(data, rate, frames, true)

func _build_reverse_whine() -> AudioStreamWAV:
	var rate := 16000
	var frames := 8000
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var sample := sin(TAU * 220.0 * t) * 0.4 + sin(TAU * 440.0 * t) * 0.2
		_write_sample(data, i, sample * 0.3)
	return _make_wave(data, rate, frames, true)

func _build_turbo_spool() -> AudioStreamWAV:
	var rate := 16000
	var frames := 8000
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var sample := sin(TAU * 1800.0 * t) * 0.25 + sin(TAU * 3600.0 * t) * 0.1
		_write_sample(data, i, sample * 0.2)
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

func _build_chime() -> AudioStreamWAV:
	var rate := 16000
	var frames := int(rate * 0.4)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := clampf(t / 0.01, 0.0, 1.0) * exp(-t * 4.0)
		var sample := sin(TAU * 660.0 * t) * 0.3
		_write_sample(data, i, sample * envelope * 0.4)
	return _make_wave(data, rate, frames, false)
