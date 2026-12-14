extends Node3D
## Places every coin pickup and pays cash for each one it receives.

signal coin_collected(value: int)

var car: Node3D = null
var spots: Array = []


func _ready() -> void:
	for spot in spots:
		var coin := preload("res://scripts/Coin.gd").new()
		coin.position = spot
		coin.car = car
		add_child(coin)
		coin.collected.connect(_on_collected)


func _on_collected(value: int) -> void:
	GameState.add_cash(value)
	coin_collected.emit(value)


## Graphics preset hook: hide the coin light columns on Low.
func set_beams_visible(on: bool) -> void:
	for child in get_children():
		if child.has_method("set_beam_visible"):
			child.set_beam_visible(on)
