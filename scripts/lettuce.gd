extends Node3D

signal lettuce_destroyed

var _game_over_received: bool = false

func _ready() -> void:
	get_node("/root/Game").connect("game_over", _on_game_over)

func _on_game_over() -> void:
	if _game_over_received:
		return
	_game_over_received = true
	emit_signal("lettuce_destroyed")
