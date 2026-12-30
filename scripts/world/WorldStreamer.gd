extends Node3D
## Chunk streaming: keeps the active 3x3 ring in high detail, a Chebyshev
## 2..3 ring as low-poly imposters, and frees everything else. New detailed
## chunks are built through a time-sliced queue so driving does not hitch.

const C = preload("res://scripts/world/MapConfig.gd")
const ZoneLayout = preload("res://scripts/world/ZoneLayout.gd")
const ChunkBatcher = preload("res://scripts/world/ChunkBatcher.gd")
const ImposterBuilder = preload("res://scripts/world/ImposterBuilder.gd")

const DETAIL_RADIUS_CHUNKS := 1
const FAR_RADIUS_CHUNKS := 3
const FRAME_BUDGET_MS := 6.0

var terrain = null
var roads = null
var layout = null
var batcher: ChunkBatcher
var imposter: ImposterBuilder
var density := 0.8
var lod_bias := 1.0
var shadows_on := true
var light_cones_on := false
var follow: Node3D = null
var active := Vector2i(-1, -1)
var _last_pos := Vector2.ZERO
var _detail: Dictionary = {}
var _far: Dictionary = {}
var _queue: Array = []
var debug_detail_ms := 0.0
var debug_far_ms := 0.0
var debug_builds := 0


func setup(tb, rn) -> void:
	terrain = tb
	roads = rn
	layout = ZoneLayout.new()
	batcher = ChunkBatcher.new()
	batcher.setup(tb, rn, layout)
	imposter = ImposterBuilder.new()
	imposter.setup(tb, rn, layout)


func initial_build(pos: Vector2) -> void:
	_last_pos = pos
	active = C.chunk_of_pos(pos)
	_refresh(pos, true)


func _process(_delta: float) -> void:
	if follow != null and is_instance_valid(follow):
		var p: Vector3 = follow.global_position
		_last_pos = Vector2(p.x, p.z)
		var c := C.chunk_of_pos(_last_pos)
		if c != active:
			active = c
			_refresh(_last_pos, false)
	_drain_queue()


func _refresh(pos: Vector2, immediate: bool) -> void:
	var want_detail: Dictionary = {}
	var want_far: Dictionary = {}
	for dx in range(-FAR_RADIUS_CHUNKS, FAR_RADIUS_CHUNKS + 1):
		for dz in range(-FAR_RADIUS_CHUNKS, FAR_RADIUS_CHUNKS + 1):
			var c := active + Vector2i(dx, dz)
			if not C.in_grid(c):
				continue
			var cheb: int = maxi(absi(dx), absi(dz))
			if cheb <= DETAIL_RADIUS_CHUNKS:
				want_detail[c] = true
			else:
				want_far[c] = true
	# Free chunks that left their ring (or moved from detail down to far).
	for c in _detail.keys():
		if not want_detail.has(c):
			(_detail[c] as Node3D).queue_free()
			_detail.erase(c)
	for c in _far.keys():
		if not want_far.has(c) or want_detail.has(c):
			(_far[c] as Node3D).queue_free()
			_far.erase(c)
	_queue.clear()
	var to_detail: Array = []
	for c in want_detail.keys():
		if not _detail.has(c):
			to_detail.append(c)
	to_detail.sort_custom(func(a, b): return (a as Vector2i).distance_squared_to(active) < (b as Vector2i).distance_squared_to(active))
	for c in to_detail:
		if immediate:
			_build_detail(c)
		else:
			_queue.append({"c": c, "detail": true})
	var to_far: Array = []
	for c in want_far.keys():
		if not _far.has(c) and not _detail.has(c):
			to_far.append(c)
	to_far.sort_custom(func(a, b): return (a as Vector2i).distance_squared_to(active) < (b as Vector2i).distance_squared_to(active))
	for c in to_far:
		if immediate:
			_build_far(c)
		else:
			_queue.append({"c": c, "detail": false})
	_last_pos = pos


func _drain_queue() -> void:
	if _queue.is_empty():
		return
	var start := Time.get_ticks_msec()
	while not _queue.is_empty():
		var job: Dictionary = _queue[0]
		var c: Vector2i = job.c
		# Re-check need: the active chunk may have changed while queued.
		var dist := maxi(absi(c.x - active.x), absi(c.y - active.y))
		if bool(job.detail):
			if dist > DETAIL_RADIUS_CHUNKS:
				_queue.pop_front()
				continue
			if _detail.has(c):
				_queue.pop_front()
				continue
			_queue.pop_front()
			_build_detail(c)
		else:
			if dist > FAR_RADIUS_CHUNKS:
				_queue.pop_front()
				continue
			if _far.has(c) or _detail.has(c):
				_queue.pop_front()
				continue
			_queue.pop_front()
			_build_far(c)
		if Time.get_ticks_msec() - start >= FRAME_BUDGET_MS:
			break


func _build_detail(c: Vector2i) -> void:
	if _far.has(c):
		(_far[c] as Node3D).queue_free()
		_far.erase(c)
	var t0 := Time.get_ticks_msec()
	var node := batcher.build_chunk(c, density, lod_bias, shadows_on, light_cones_on)
	add_child(node)
	_detail[c] = node
	debug_detail_ms = float(Time.get_ticks_msec() - t0)
	debug_builds += 1


func _build_far(c: Vector2i) -> void:
	var t0 := Time.get_ticks_msec()
	var node := imposter.build(c)
	add_child(node)
	_far[c] = node
	debug_far_ms = float(Time.get_ticks_msec() - t0)


func set_quality(p_density: float, p_lod_bias: float, p_shadows: bool, p_light_cones: bool = false) -> void:
	var changed := absf(p_density - density) > 0.001 or absf(p_lod_bias - lod_bias) > 0.001 or p_light_cones != light_cones_on or p_shadows != shadows_on
	density = p_density
	lod_bias = p_lod_bias
	shadows_on = p_shadows
	light_cones_on = p_light_cones
	if not changed or active.x < 0:
		return
	for c in _detail.keys():
		(_detail[c] as Node3D).queue_free()
	_detail.clear()
	for c in _far.keys():
		(_far[c] as Node3D).queue_free()
	_far.clear()
	_queue.clear()
	_refresh(_last_pos, true)


func detail_count() -> int:
	return _detail.size()


func far_count() -> int:
	return _far.size()


func queue_count() -> int:
	return _queue.size()
