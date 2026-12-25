extends Node3D
## CarAudioController: 3D vehicle audio with per-car banks.
##
## Every car has its own bank in res://audio/cars/<car_id>/:
##   engine_idle / engine_low / engine_mid / engine_high  (RPM layers, crossfaded)
##   turbo_spool + blowoff   (boost pressure; only cars with a turbo have them)
##   brake_screech           (tyre slip angle + hard-braking squeal)
##   abs_tick                (hydraulic ABS/caliper tick at high-speed braking)
##   reverse_whine           (gear == -1 transmission whine, no truck beep)
##   shift + backfire        (gear-shift clunk and exhaust pops on lift/downshift)
##
## The per-car "audio" block in GameState.cars tunes gains, shift speed and
## which effects apply. Missing files fall back to code-made sounds, so the
## game still runs if a bank is incomplete. Players are fixed and dedicated
## (13 voices total) to stay inside the phone voice limit.

const ENGINE_DIR := "res://audio/engine/"
const LAYER_FILES := ["engine_idle.ogg", "engine_low.ogg", "engine_mid.ogg", "engine_high.ogg"]
const LAYER_TRIM_DB := [1.0, 0.0, -0.4, -1.3]
const SHARED_RPMS: Array = [850.0, 2000.0, 3500.0, 5500.0]
const GEAR_SHIFTS: Array = [0.14, 0.30, 0.50, 0.74]
const GEAR_BASE_RPM: Array = [0.10, 0.22, 0.24, 0.26, 0.28]
const SHIFT_DIP := 0.42
const ENGINE_TRIM := 1.45
const START_GAIN := 0.76
const SCREECH_GAIN := 0.42
const REVERSE_GAIN := 0.70

var car = null
var backup_chime_enabled := false

var _bank_index := -1
var _engine_kind := "i4"
var _profile: Dictionary = {}
var _started := false
var _gain := 1.0
var _paused := false

var _engine_players: Array = []
var _engine_streams: Array = []

var _start_player: AudioStreamPlayer3D
var _screech: AudioStreamPlayer3D
var _abs: AudioStreamPlayer3D
var _reverse: AudioStreamPlayer3D
var _shift: AudioStreamPlayer3D
var _backfire: AudioStreamPlayer3D
var _turbo: AudioStreamPlayer3D
var _blowoff: AudioStreamPlayer3D
var _chime: AudioStreamPlayer3D

var _rpm := 0.10
var _gear := 0
var _shift_cut := 0.0
var _start_cut := 0.0
var _was_throttle := false
var _boost := 0.0
var _downshift_cooldown := 0.0
var _pop_cooldown := 0.0
var _blowoff_cooldown := 0.0
var _abs_timer := 0.0
var _screech_level := 0.0
var _was_grounded := true
var _reverse_level := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for i in 4:
		var p := _make_player(null)
		_engine_players.append(p)
		_engine_streams.append(null)
	_start_player = _make_player(null)
	_screech = _make_player(_build_screech())
	_abs = _make_player(_build_abs_tick())
	_reverse = _make_player(_build_reverse_whine())
	_shift = _make_player(_build_blip())
	_backfire = _make_player(_build_backfire())
	_turbo = _make_player(_build_turbo_spool())
	_blowoff = _make_player(_build_blowoff())
	_chime = _make_player(_build_chime())
	if not Settings.music_changed.is_connected(_apply_settings):
		Settings.music_changed.connect(_apply_settings)
	_apply_settings()
	for p in [_screech, _abs, _reverse, _shift, _backfire, _turbo, _blowoff, _chime, _start_player]:
		if p != null and p.stream != null and _gain > 0.0 and p != _abs and p != _start_player:
			p.play()


func _make_player(stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = "Master"
	player.max_distance = 90.0
	player.unit_size = 8.0
	player.volume_db = -80.0
	add_child(player)
	return player


func _all_players() -> Array:
	var list: Array = []
	for p in _engine_players:
		list.append(p)
	for p in [_start_player, _screech, _abs, _reverse, _shift, _backfire, _turbo, _blowoff, _chime]:
		if p != null:
			list.append(p)
	return list


func _loop_players() -> Array:
	var list: Array = []
	for p in _engine_players:
		list.append(p)
	for p in [_screech, _reverse, _turbo]:
		if p != null:
			list.append(p)
	return list


func _apply_settings() -> void:
	_gain = Settings.music_volume if Settings.music_enabled else 0.0
	if _gain <= 0.0:
		_stop_all()
	else:
		for player in _loop_players():
			if player.stream != null and not player.playing:
				player.play()


func _stop_all() -> void:
	for player in _all_players():
		if player != null and player.playing:
			player.stop()
	_screech_level = 0.0
	_reverse_level = 0.0
	_boost = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_set_paused(true)
	elif what == NOTIFICATION_UNPAUSED:
		_set_paused(false)


func _set_paused(paused: bool) -> void:
	_paused = paused
	for player in _all_players():
		if player != null:
			player.stream_paused = paused


## Load an OGG stream. Looping is on for engine/turbo/screech/reverse loops and
## off for one-shots (start, shift, backfire, blowoff, ABS tick).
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
	var stats: Dictionary = car.stats
	var _kind := "v8" if String(stats.get("engine", "i4")) == "v8" else "i4"
	_engine_kind = _kind
	_profile = stats.get("audio", {})
	_bank_index = idx
	var base := "res://audio/cars/%d/" % idx

	# 1) Engine layers: four per-car loops, else the shared loops, else synthetic.
	var streams: Array = []
	for i in 4:
		streams.append(null)
	if ResourceLoader.exists(base + "engine_idle.ogg"):
		for i in 4:
			streams[i] = _load_stream(base + LAYER_FILES[i], true)
		# A bank with idle only (older files) still works: fill gaps from idle.
		for i in 4:
			if streams[i] == null:
				streams[i] = _load_stream(base + LAYER_FILES[0], true)
	else:
		var prefix := "v8" if _engine_kind == "v8" else "4cyl"
		for i in 4:
			var path := "%sengine_%s_%drpm_loop.ogg" % [ENGINE_DIR, prefix, int(SHARED_RPMS[i])]
			streams[i] = _load_stream(path, true)
		if streams[0] == null and streams[1] == null and streams[2] == null and streams[3] == null:
			streams = [_build_engine_fallback()]
		else:
			# Shared loops may be sparse: compact the loaded ones.
			var compact: Array = []
			for s in streams:
				if s != null:
					compact.append(s)
			streams = compact
	_engine_streams = streams
	for i in _engine_players.size():
		var stream: AudioStream = null
		if i < _engine_streams.size():
			stream = _engine_streams[i]
		_engine_players[i].stream = stream
		_engine_players[i].stream_paused = _paused
		if stream != null and _gain > 0.0 and not _engine_players[i].playing:
			_engine_players[i].play()

	# 2) Boost sounds: turbo spool and blowoff (only for turbo cars).
	var turbo_on: bool = bool(_profile.get("turbo", false))
	var turbo_stream := _load_stream(base + "turbo_spool.ogg", true) if turbo_on else null
	_turbo.stream = turbo_stream if turbo_stream != null else (_build_turbo_spool() if turbo_on else null)
	_turbo.stream_paused = _paused
	if _turbo.stream != null and _gain > 0.0:
		_turbo.volume_db = -80.0
		if not _turbo.playing:
			_turbo.play()
	var blow_stream := _load_stream(base + "blowoff.ogg", false) if turbo_on else null
	_blowoff.stream = blow_stream if blow_stream != null else (_build_blowoff() if turbo_on else null)

	# 3) Brake / tyre screech loop.
	var brake_stream := _load_stream(base + "brake_screech.ogg", true)
	if brake_stream != null:
		_screech.stream = brake_stream
		if _gain > 0.0 and not _screech.playing:
			_screech.play()
	_abs.stream = _load_stream(base + "abs_tick.ogg", false) if ResourceLoader.exists(base + "abs_tick.ogg") else _build_abs_tick()
	_shift.stream = _load_stream(base + "shift.ogg", false) if ResourceLoader.exists(base + "shift.ogg") else _build_blip()
	_backfire.stream = _load_stream(base + "backfire.ogg", false) if ResourceLoader.exists(base + "backfire.ogg") else _build_backfire()
	var reverse_stream := _load_stream(base + "reverse_whine.ogg", true)
	if reverse_stream != null:
		_reverse.stream = reverse_stream
		if _gain > 0.0 and not _reverse.playing:
			_reverse.play()


func restart_engine() -> void:
	_started = true
	_start_cut = 0.9
	_rpm = 0.0
	_gear = 0
	_shift_cut = 0.0
	_boost = 0.0
	_was_throttle = false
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
		restart_engine()
	elif _bank_index != (GameState.current_car if GameState != null else _bank_index):
		_ensure_engine()

	var stats: Dictionary = car.stats
	_profile = stats.get("audio", _profile)
	var profile: Dictionary = _profile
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
	var forward_speed := 0.0
	if car.linear_velocity != null:
		forward_speed = float(car.linear_velocity.dot(-car.global_transform.basis.z))
	var reversing: bool = forward_speed < -0.5
	var nitro: bool = car.get("nitro_boosting") != null and bool(car.nitro_boosting)
	var shift_time: float = maxf(float(profile.get("shift_time", 0.20)), 0.06)

	# --- Gearbox -----------------------------------------------------------
	var gear := 0
	if not reversing:
		while gear < GEAR_SHIFTS.size() and speed_frac > float(GEAR_SHIFTS[gear]):
			gear += 1
	if reversing:
		_gear = -1
	elif gear != _gear:
		if gear > _gear and speed > 2.0 and throttle > 0.1:
			_shift_cut = shift_time
			if _shift.stream != null and _gain > 0.0:
				_shift.volume_db = linear_to_db(maxf(float(profile.get("shift", 0.75)) * _gain, 0.0001))
				_shift.pitch_scale = 0.94 + 0.12 * speed_frac
				_shift.play()
		elif gear < _gear and speed > 4.0 and brake > 0.25 and _downshift_cooldown <= 0.0:
			# Downshift crack / blip with a short rev-match cooldown.
			_downshift_cooldown = 0.34
			if _backfire.stream != null and _gain > 0.0:
				_backfire.volume_db = linear_to_db(maxf(float(profile.get("pop", 0.6)) * 0.85 * _gain, 0.0001))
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

	# --- Engine layers: equal spacing across the loaded layers --------------
	var n: int = mini(_engine_streams.size(), _engine_players.size())
	var weights: Array = []
	for i in n:
		weights.append(0.0)
	if n <= 1:
		weights[0] = 1.0
	else:
		if _rpm <= 0.0:
			weights[0] = 1.0
		elif _rpm >= 1.0:
			weights[n - 1] = 1.0
		else:
			var pos: float = _rpm * float(n - 1)
			var low_i: int = int(floor(pos))
			if low_i >= n - 1:
				weights[n - 1] = 1.0
			else:
				weights[low_i] = 1.0 - (pos - float(low_i))
				weights[low_i + 1] = pos - float(low_i)

	var engine_gain: float = (0.58 + 0.52 * throttle + 0.28 * speed_frac) * ENGINE_TRIM * _gain
	if _start_cut > 0.0:
		engine_gain *= clampf(1.0 - _start_cut / 0.9, 0.0, 1.0)
	if _shift_cut > 0.0:
		var progress: float = 1.0 - _shift_cut / shift_time
		var dip: float = (progress / 0.3) if progress < 0.3 else (1.0 - (progress - 0.3) / 0.7)
		dip = clampf(dip, 0.0, 1.0)
		dip = dip * dip * (3.0 - 2.0 * dip)
		engine_gain *= lerpf(1.0, SHIFT_DIP, dip)
	var pitch_mul: float = clampf(float(stats.get("engine_pitch", 1.0)), 0.82, 1.22)
	# Pitch follows RPM and lifts a little under throttle load.
	var engine_pitch: float = pitch_mul * (0.68 + 0.62 * _rpm + 0.08 * throttle)
	for i in _engine_players.size():
		var player: AudioStreamPlayer3D = _engine_players[i]
		if player == null or player.stream == null:
			continue
		var w: float = float(weights[i]) if i < weights.size() else 0.0
		var level: float = w * engine_gain
		var trim_db := 0.0
		if n >= 4 and i < LAYER_TRIM_DB.size():
			trim_db = float(LAYER_TRIM_DB[i])
		elif n == 3:
			trim_db = float([1.0, 0.0, -0.6][i])
		player.volume_db = (linear_to_db(maxf(level, 0.0001)) + trim_db) if level > 0.001 else -80.0
		player.pitch_scale = clampf(engine_pitch, 0.55, 2.3)
		if level > 0.001 and not player.playing:
			player.play()

	# --- Tyre screech + brake squeal (slip angle and hard braking) -----------
	var slip_frac: float = clampf((float(car.slip_speed) - 2.2) / 5.0, 0.0, 1.0)
	var drift_frac: float = clampf((float(car.slip_speed) - 3.5) / 4.0, 0.0, 1.0) if bool(car.is_drifting) else 0.0
	var hand_frac: float = 0.65 if handbrake and speed > 1.2 else 0.0
	var spin_frac: float = clampf((float(car.wheelspin) - 0.55) / 0.45, 0.0, 1.0) * clampf(speed / 4.0, 0.0, 1.0)
	var base_target: float = maxf(maxf(slip_frac, drift_frac), maxf(hand_frac, spin_frac))
	base_target *= clampf(speed / 7.0, 0.0, 1.0)
	var squeal_target: float = brake * clampf((forward_speed - 3.0) / 9.0, 0.0, 1.0) * float(profile.get("squeal", 0.5)) * 0.9
	var screech_target: float = maxf(base_target, squeal_target)
	_screech_level = lerpf(_screech_level, screech_target, clampf(6.0 * delta, 0.0, 1.0))
	var screech_level: float = _screech_level * SCREECH_GAIN * _gain
	_screech.volume_db = linear_to_db(maxf(screech_level, 0.0001)) if _screech_level >= 0.01 else -80.0
	_screech.pitch_scale = 0.92 + 0.12 * _screech_level + 0.05 * clampf(float(car.slip_speed) / 12.0, 0.0, 1.0)

	# --- ABS / caliper hydraulic tick on hard braking at speed ---------------
	_abs_timer = maxf(_abs_timer - delta, 0.0)
	if brake > 0.55 and forward_speed > 11.0 and _abs_timer <= 0.0 and _abs.stream != null:
		_abs_timer = 0.11
		_play_one_shot(_abs, 0.55 * float(profile.get("abs", 0.5)) * _gain,
			1.25 + 0.3 * clampf(forward_speed / 30.0, 0.0, 1.0))

	# --- Reverse whine (gear == -1): transmission pitch curve, no beep -------
	var reverse_target := 0.0
	if reversing:
		reverse_target = clampf(speed / 8.0, 0.25, 1.0)
	_reverse_level = lerpf(_reverse_level, reverse_target, clampf(6.0 * delta, 0.0, 1.0))
	var reverse_gain: float = _reverse_level * REVERSE_GAIN * float(profile.get("reverse", 0.5)) * _gain
	_reverse.volume_db = linear_to_db(maxf(reverse_gain, 0.0001)) if _reverse_level >= 0.01 else -80.0
	_reverse.pitch_scale = clampf(0.80 + 0.42 * clampf(speed / 7.0, 0.0, 1.0), 0.78, 1.45)
	if reversing and backup_chime_enabled and _chime.stream != null:
		if not _chime.playing:
			_chime.play()

	# --- Turbo spool (boost pressure) and blow-off on lift --------------------
	var turbo_on: bool = bool(profile.get("turbo", false))
	var boost_target := 0.0
	if turbo_on:
		if throttle > 0.12:
			boost_target = clampf(0.22 + 0.48 * throttle + 0.36 * _rpm, 0.0, 1.0)
			if _rpm < 0.22:
				boost_target *= 0.55
		if nitro and throttle > 0.0:
			boost_target = maxf(boost_target, 0.96)
	var boost_follow: float = 8.0 if boost_target > _boost else 5.5
	_boost = lerpf(_boost, boost_target, clampf(boost_follow * delta, 0.0, 1.0))
	if _turbo.stream != null:
		var turbo_gain: float = _boost * 0.46 * _gain
		_turbo.volume_db = linear_to_db(maxf(turbo_gain, 0.0001)) if _boost >= 0.02 else -80.0
		_turbo.pitch_scale = clampf(0.82 + 1.20 * _boost + 0.22 * speed_frac, 0.8, 2.4)
		if _boost >= 0.02 and not _turbo.playing and _gain > 0.0:
			_turbo.play()
	_blowoff_cooldown = maxf(_blowoff_cooldown - delta, 0.0)
	if turbo_on and _was_throttle and throttle < 0.2 and _boost > 0.42 and _blowoff_cooldown <= 0.0 and _blowoff.stream != null:
		_blowoff_cooldown = 0.30
		_play_one_shot(_blowoff, 0.82 * float(profile.get("blowoff", 0.8)) * _gain, 0.95 + 0.12 * _boost)
		_boost *= 0.45

	# --- Exhaust backfire / crackle on lift-off above mid RPM -----------------
	_downshift_cooldown = maxf(_downshift_cooldown - delta, 0.0)
	_pop_cooldown = maxf(_pop_cooldown - delta, 0.0)
	var on_throttle: bool = throttle > 0.4
	if not on_throttle and _was_throttle and speed > 5.0 and _rpm > 0.45 and _pop_cooldown <= 0.0 and _backfire.stream != null:
		_pop_cooldown = 0.42
		_backfire.volume_db = linear_to_db(maxf(float(profile.get("pop", 0.6)) * 0.9 * _gain, 0.0001))
		_backfire.pitch_scale = clampf(0.86 + speed_frac * 0.3, 0.8, 1.25)
		_backfire.play()
	_was_throttle = on_throttle

	# --- Suspension thud on landing -------------------------------------------
	var grounded: bool = true
	if car.get("_grounded") != null:
		grounded = bool(car._grounded)
	if grounded and not _was_grounded:
		if car.linear_velocity != null and absf(car.linear_velocity.y) > 3.0:
			_play_one_shot(_backfire, 0.5 * _gain, 0.6)
	_was_grounded = grounded


func _play_one_shot(player: AudioStreamPlayer3D, volume: float, pitch: float) -> void:
	if player == null or player.stream == null or volume <= 0.0:
		return
	player.volume_db = linear_to_db(maxf(volume, 0.0001))
	player.pitch_scale = pitch
	player.play()


# ------------------------------------------------------------ code-made sounds
# Fallbacks used only when a bank file is missing, so the game never goes mute.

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


func _build_blowoff() -> AudioStreamWAV:
	var rate := 16000
	var frames := int(rate * 0.34)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8811
	var hp_prev := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := clampf(t / 0.01, 0.0, 1.0) * exp(-t * 11.0)
		var white := rng.randf_range(-1.0, 1.0)
		var hiss := white - hp_prev
		hp_prev = white
		var sample := hiss * 0.6 + sin(TAU * 2400.0 * t) * 0.12
		_write_sample(data, i, sample * envelope * 0.55)
	return _make_wave(data, rate, frames, false)


func _build_abs_tick() -> AudioStreamWAV:
	var rate := 16000
	var frames := int(rate * 0.06)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7141
	var lp := 0.0
	for i in frames:
		var t := float(i) / float(rate)
		var envelope := clampf(t / 0.002, 0.0, 1.0) * exp(-t * 70.0)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.35)
		var sample := sin(TAU * 180.0 * t) * 0.5 + lp * 0.5
		_write_sample(data, i, sample * envelope * 0.6)
	return _make_wave(data, rate, frames, false)


func _build_backfire() -> AudioStreamWAV:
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
