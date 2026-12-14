extends Node
## Quiet background music, generated in code. The project has no audio file.
##
## A short pad loop plays under the game. The Music toggle and volume slider in
## Options write to Settings, and this node follows them.

var _player: AudioStreamPlayer


func _ready() -> void:
	# Music must not stop when the game tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.stream = _build_loop()
	_player.bus = "Master"
	add_child(_player)
	Settings.music_changed.connect(_apply_settings)
	_apply_settings()


func _apply_settings() -> void:
	_player.volume_db = linear_to_db(maxf(Settings.music_volume, 0.0001))
	if Settings.music_enabled:
		if not _player.playing:
			_player.play()
	elif _player.playing:
		_player.stop()


func _build_loop() -> AudioStreamWAV:
	var rate := 11025
	var seconds := 8.0
	var frames := int(rate * seconds)
	# Four soft chords, two seconds each. The level is low: this is background.
	var chords: Array = [
		[220.00, 261.63, 329.63],  # A minor
		[196.00, 246.94, 293.66],  # G major
		[174.61, 220.00, 261.63],  # F major
		[196.00, 246.94, 329.63],  # G major
	]

	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var index := int(t / 2.0) % chords.size()
		var local := fmod(t, 2.0)
		# Fade each chord in and out, so the loop point has no click.
		var envelope := clampf(local / 0.35, 0.0, 1.0) * clampf((2.0 - local) / 0.35, 0.0, 1.0)
		var sample := 0.0
		var chord: Array = chords[index]
		for note_index in chord.size():
			var frequency: float = chord[note_index]
			var level := 0.05 if note_index == 0 else 0.03
			sample += sin(TAU * frequency * t) * level
			sample += sin(TAU * frequency * 2.0 * t) * level * 0.12
		sample *= envelope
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
