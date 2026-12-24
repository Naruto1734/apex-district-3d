extends Area3D
## One coin pickup.
##
## The car drives through it, gets cash, and the coin comes back after a short
## wait so the player always has something to collect. The gold disc, rim,
## glow ring and light column are drawn by CoinField with four shared
## MultiMeshes, so 27 coins cost four draw calls instead of over a hundred.
## This node only handles the pickup area and the respawn timer.

signal collected(value: int)

const VALUE := 25
const RESPAWN_SECONDS := 6.0

var car: Node3D = null
var phase := 0.0               # start offset for the bob and spin

var _shape: CollisionShape3D
var _wait := 0.0
var _ready_to_take := true


func _ready() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = 1.8
	_shape = CollisionShape3D.new()
	_shape.shape = sphere
	_shape.position.y = 1.0
	add_child(_shape)

	body_entered.connect(_on_body_entered)
	# A different start offset makes a row of coins move in a wave.
	phase = randf() * TAU


## True while the coin can be picked up and is shown on screen.
func is_available() -> bool:
	return _ready_to_take


func _process(delta: float) -> void:
	if _ready_to_take:
		return
	_wait -= delta
	if _wait <= 0.0:
		_restore()


func _on_body_entered(body: Node3D) -> void:
	if not _ready_to_take or car == null or body != car:
		return
	_ready_to_take = false
	visible = false
	# Keep the hidden coin cheap while it waits to come back.
	_wait = RESPAWN_SECONDS
	collected.emit(VALUE)


func _restore() -> void:
	_ready_to_take = true
	visible = true
