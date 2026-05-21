extends Node3D

@export var warrior_scene: PackedScene

const SPAWN_INTERVAL: float = 5.0

var timer:     float    = SPAWN_INTERVAL
var home_cell: Vector2i = Vector2i(0, 0)

func _ready() -> void:
	add_to_group("warrior_factories")

func setup(cell: Vector2i) -> void:
	home_cell = cell

func _process(delta: float) -> void:
	timer -= delta
	if timer <= 0.0:
		timer = SPAWN_INTERVAL
		_spawn_warrior()

func _spawn_warrior() -> void:
	if warrior_scene == null:
		return
	var game: Node = get_node("/root/Game")
	if game.path_points.is_empty():
		return

	var warrior: Node3D = warrior_scene.instantiate()
	get_tree().current_scene.add_child(warrior)
	warrior.global_position = game.path_points[-1]
	if warrior.has_method("setup"):
		warrior.setup(game.path_points)
