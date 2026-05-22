extends Node3D

@export var trap_scene: PackedScene

const SPAWN_INTERVAL: float = 5.0

var timer:     float    = SPAWN_INTERVAL
var home_cell: Vector2i = Vector2i(0, 0)

@onready var spawn_label: Label3D = $Label3D

func _ready() -> void:
	add_to_group("trap_factories")

func setup(cell: Vector2i) -> void:
	home_cell = cell

func _get_adjacent_path_cells() -> Array[Vector2i]:
	var game: Node = get_node("/root/Game")
	var footprint: Array[Vector2i] = [
		home_cell,
		home_cell + Vector2i(1, 0),
		home_cell + Vector2i(0, 1),
		home_cell + Vector2i(1, 1),
	]
	var result: Array[Vector2i] = []
	var seen: Dictionary = {}
	for fc in footprint:
		for nb in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var nc: Vector2i = fc + nb
			if seen.has(nc):
				continue
			seen[nc] = true
			# Only tiles that are free path (not already trapped)
			if game.occupied_cells.get(nc, "") == "path":
				result.append(nc)
	return result

func _process(delta: float) -> void:
	var free_adj := _get_adjacent_path_cells()
	if free_adj.is_empty():
		spawn_label.text = "🏭 full"
		return
	timer -= delta
	spawn_label.text = "🏭 %.1fs" % maxf(timer, 0.0)
	if timer <= 0.0:
		timer = SPAWN_INTERVAL
		_spawn_trap(free_adj)

func _spawn_trap(candidates: Array[Vector2i]) -> void:
	if trap_scene == null:
		return
	var game: Node = get_node("/root/Game")
	var target_cell: Vector2i = candidates[randi() % candidates.size()]
	var trap: Node3D = trap_scene.instantiate()
	trap.position = game.grid_to_world(target_cell) + Vector3(0.0, 0.01, 0.0)
	get_tree().current_scene.add_child(trap)
	game.occupied_cells[target_cell] = "trap"
