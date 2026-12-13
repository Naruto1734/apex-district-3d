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
