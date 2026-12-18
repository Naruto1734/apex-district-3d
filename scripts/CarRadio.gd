extends Node
## In-car radio with three phonk stations (FM 1 Drift Phonk, FM 2 Night Bass,
## FM 3 Street Cowbell) and OFF.
##
## The radio plays on its own "Music" AudioServer bus, so its volume uses
## linear_to_db() and never overpowers the engine, brake or drift sounds.
## Tracks are small 11 kHz mono loops built in code (about 80 KB each) unless
## a short res://audio/fmN.ogg or .mp3 file is present. A missing file falls
## back to the built-in loop, so startup never crashes.

signal station_changed(text: String)

const BUS_NAME := "Music"
const STATIONS: Array = [
	{"name": "RADIO OFF", "track": "", "file": "fm0", "bpm": 0.0, "style": ""},
	{"name": "FM 1 DRIFT PHONK", "track": "Midnight Drift", "file": "fm1", "bpm": 128.0, "style": "drift"},
	{"name": "FM 2 NIGHT BASS", "track": "Neon Pressure", "file": "fm2", "bpm": 120.0, "style": "night"},
	{"name": "FM 3 STREET COWBELL", "track": "Cowbell Run", "file": "fm3", "bpm": 132.0, "style": "cowbell"},
]

var _player: AudioStreamPlayer
var _streams: Dictionary = {}   # station index -> AudioStream
var _bus_index := -1
var _paused := false
var _was_playing := false


func _ready() -> void:
	# Always active so it can pause its own stream when the tree pauses.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus()
	_player = AudioStreamPlayer.new()
	_player.bus = BUS_NAME
	add_child(_player)
	if not Settings.music_changed.is_connected(_apply):
		Settings.music_changed.connect(_apply)
	_apply()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_set_paused(true)
	elif what == NOTIFICATION_UNPAUSED:
		_set_paused(false)


func _process(_delta: float) -> void:
	# Follow the tree pause state exactly (Pause menu, reset, menus).
	var tree_paused: bool = is_inside_tree() and get_tree().paused
	if tree_paused != _paused:
		_set_paused(tree_paused)


## Pause or resume the radio cleanly with the Pause menu.
func _set_paused(paused: bool) -> void:
	_paused = paused
	if _player != null:
		_player.stream_paused = paused and _player.playing
	if not paused and _player != null and _player.stream != null and not _player.playing and Settings.radio_enabled and Settings.radio_station > 0 and Settings.music_enabled:
		_player.play()


func _ensure_bus() -> void:
	_bus_index = AudioServer.get_bus_index(BUS_NAME)
	if _bus_index >= 0:
		return
	AudioServer.add_bus()
	_bus_index = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_bus_index, BUS_NAME)
	AudioServer.set_bus_send(_bus_index, "Master")


func _apply() -> void:
	var index: int = clampi(Settings.radio_station, 0, STATIONS.size() - 1)
	var on: bool = Settings.music_enabled and Settings.radio_enabled and index > 0
	if _bus_index >= 0:
		AudioServer.set_bus_volume_db(_bus_index, linear_to_db(maxf(Settings.radio_volume, 0.0001)))
		AudioServer.set_bus_mute(_bus_index, not on)
	if _player == null:
		return
	if on:
		var stream: AudioStream = _get_stream(index)
		if stream == null:
			_player.stop()
			return
		if _player.stream != stream:
			_player.stream = stream
		_player.stream_paused = _paused
		if not _player.playing:
			_player.play()
	else:
		if _player.playing:
			_player.stop()
		_player.stream = null


## HUD button / keyboard shortcut: OFF -> FM1 -> FM2 -> FM3 -> OFF.
func next_station() -> void:
	if not Settings.radio_enabled or Settings.radio_station == 0:
		Settings.set_radio_enabled(true)
		Settings.set_radio_station(1)
	else:
		var next := (clampi(Settings.radio_station, 0, STATIONS.size() - 1) + 1) % STATIONS.size()
		Settings.set_radio_enabled(next != 0)
		Settings.set_radio_station(next)
	_apply()
	station_changed.emit(display_text())


func display_text() -> String:
	var index: int = clampi(Settings.radio_station, 0, STATIONS.size() - 1)
	if not Settings.radio_enabled or index == 0:
		return "RADIO OFF"
	var meta: Dictionary = STATIONS[index]
	return "%s  -  %s" % [meta.name, meta.track]


## Short text for the RADIO button.
func button_text() -> String:
	var index: int = clampi(Settings.radio_station, 0, STATIONS.size() - 1)
	if not Settings.radio_enabled or index == 0:
		return "RADIO"
	return "FM %d" % index


func current_station() -> int:
	return clampi(Settings.radio_station, 0, STATIONS.size() - 1)


func is_playing() -> bool:
	return _player != null and _player.playing and not _player.stream_paused and Settings.radio_enabled and Settings.radio_station > 0 and Settings.music_enabled


# ---------------------------------------------------------------- tracks ----

## Prefer a small bundled audio file if one exists, else use the built-in loop.
func _get_stream(index: int) -> AudioStream:
	if _streams.has(index):
		return _streams[index]
	var meta: Dictionary = STATIONS[index]
	for ext in ["ogg", "mp3"]:
		var path := "res://audio/%s.%s" % [meta.file, ext]
		if ResourceLoader.exists(path):
			var res = load(path)
			if res is AudioStream:
				_streams[index] = res
				return res
	var wav := _build_phonk(String(meta.style), float(meta.bpm))
	_streams[index] = wav
	return wav


## Build a short 2-bar phonk loop at 11 kHz mono. Frequencies and envelopes are
## simple so the CPU cost stays low on phones.
func _build_phonk(style: String, bpm: float) -> AudioStreamWAV:
	var rate := 11025
	var bpm_safe: float = maxf(bpm, 70.0)
	var seconds: float = 8.0 * 60.0 / bpm_safe          # 8 beats = 2 bars
	var frames: int = int(rate * seconds)
	var step_sec: float = seconds / 32.0                 # 16th notes

	# Step patterns (32 sixteenth notes = 2 bars).
	var kicks: Array = []
	var snares: Array = []
	var hats: Array = []
	var bass: Array = []
	var melody: Array = []
	match style:
		"night":
			kicks = [0, 3, 8, 11, 16, 19, 24, 27]
			snares = [12, 28]
			for s in range(0, 32, 2):
				hats.append(s)
			bass = [49.0, 49.0, 49.0, 58.27, 55.0, 55.0, 43.65, 49.0]
			melody = [146.83, 0, 0, 0, 174.61, 0, 0, 0, 164.81, 0, 0, 0, 146.83, 0, 0, 0,
				146.83, 0, 0, 0, 196.0, 0, 0, 0, 174.61, 0, 0, 0, 130.81, 0, 0, 0]
		"cowbell":
			kicks = [0, 4, 8, 12, 16, 20, 24, 28]
			snares = [4, 12, 20, 28]
			for s in range(0, 32, 1):
				hats.append(s)
			bass = [65.41, 65.41, 77.78, 65.41, 87.31, 87.31, 77.78, 65.41]
			melody = [329.63, 0, 329.63, 0, 392.0, 0, 329.63, 0, 293.66, 0, 261.63, 0, 220.0, 0, 0, 0,
				329.63, 0, 329.63, 0, 440.0, 0, 392.0, 0, 329.63, 0, 293.66, 0, 261.63, 0, 0, 0]
		_:
			kicks = [0, 6, 8, 14, 16, 22, 24, 30]
			snares = [4, 12, 20, 28]
			for s in range(0, 32, 2):
				hats.append(s)
			bass = [55.0, 55.0, 65.41, 55.0, 49.0, 49.0, 58.27, 65.41]
			melody = [220.0, 0, 0, 220.0, 0, 261.63, 0, 0, 293.66, 0, 261.63, 0, 220.0, 0, 0, 0,
				220.0, 0, 293.66, 0, 261.63, 0, 220.0, 0, 196.0, 0, 220.0, 0, 261.63, 0, 0, 0]

	var is_kick := {}
	var is_snare := {}
	var is_hat := {}
	for s in kicks:
		is_kick[int(s)] = true
	for s in snares:
		is_snare[int(s)] = true
	for s in hats:
		is_hat[int(s)] = true

	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1200 + style.length() * 7 + int(bpm_safe)
	var fade_frames: int = int(rate * 0.006)
	var bass_phase := 0.0
	var last_bass := 0.0
	var vinyl := 0.0

	for i in frames:
		var pos: float = float(i) / float(frames) * 32.0
		var step: int = int(pos) % 32
		var frac: float = pos - floor(pos)
		var t_step: float = frac * step_sec          # time inside this 16th note
		var t_beat: float = fmod(pos * 0.25, 1.0) * (seconds / 8.0)
		var sample := 0.0

		# Kick: pitch sweep down, fast decay.
		if is_kick.has(step) and t_step < 0.20:
			var kt := t_step
			var kf := 46.0 + 120.0 * maxf(0.0, 1.0 - kt / 0.07)
			sample += sin(TAU * kf * kt) * exp(-kt * 20.0) * 0.85

		# Snare / clap.
		if is_snare.has(step) and t_step < 0.13:
			var st := t_step
			sample += rng.randf_range(-1.0, 1.0) * exp(-st * 34.0) * 0.30
			sample += sin(TAU * 185.0 * st) * exp(-st * 42.0) * 0.16

		# Hi-hat.
		if is_hat.has(step) and t_step < 0.055:
			var ht := t_step
			var n := rng.randf_range(-1.0, 1.0)
			sample += (n - vinyl * 0.0) * exp(-ht * 85.0) * 0.085

		# Bass: one note per beat, sub sine plus a little second harmonic.
		var beat: int = int(pos * 0.25) % 8
		var bass_freq: float = float(bass[beat])
		if bass_freq != last_bass:
			last_bass = bass_freq
		bass_phase += TAU * bass_freq / float(rate)
		var bass_env: float = 0.62 + 0.38 * exp(-t_beat * 4.0)
		sample += (sin(bass_phase) * 0.30 + sin(bass_phase * 2.0) * 0.10) * bass_env

		# Cowbell melody: two detuned square-ish tones with a pluck envelope.
		var note: float = float(melody[step]) if step < melody.size() else 0.0
		if note > 0.0:
			var env := exp(-t_step * 7.5)
			var ph := TAU * note * t_step
			var ph2 := TAU * note * 1.48 * t_step
			var wave := tanh(sin(ph) * 3.5) * 0.55 + tanh(sin(ph2) * 3.5) * 0.35
			sample += wave * env * 0.145

		# Low vinyl rumble.
		vinyl = lerpf(vinyl, rng.randf_range(-1.0, 1.0), 0.06)
		sample += vinyl * 0.035

		# Soft fade at both ends so the loop point has no click.
		if i < fade_frames:
			sample *= float(i) / float(fade_frames)
		elif i > frames - fade_frames:
			sample *= float(frames - i) / float(fade_frames)

		var value := int(clampf(sample, -1.0, 1.0) * 32767.0)
		data[i * 2] = value & 0xFF
		data[i * 2 + 1] = (value >> 8) & 0xFF

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames
	return stream
