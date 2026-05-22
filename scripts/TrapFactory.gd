extends Node3D

@export var trap_scene: PackedScene

const SPAWN_INTERVAL: float = 5.0

var timer:        float    = SPAWN_INTERVAL
var home_cell:    Vector2i = Vector2i(0, 0)
var current_trap: Node3D   = null

@onready var spawn_label: Label3D = $Label3D

func _ready() -> void:
	add_to_group("trap_factories")

func setup(cell: Vector2i) -> void:
	home_cell = cell

func _process(delta: float) -> void:
	if is_instance_valid(current_trap):
		spawn_label.text = "🏭 ready"
		return
	current_trap = null
	timer -= delta
	spawn_label.text = "🏭 %.1fs" % maxf(timer, 0.0)
	if timer <= 0.0:
		timer = SPAWN_INTERVAL
		_spawn_trap()

func _spawn_trap() -> void:
	if trap_scene == null:
		return
	var game: Node = get_node("/root/Game")

	# Find the nearest free path tile to home_cell
	var best_cell := Vector2i(-1, -1)
	var best_dist := 9999.0
	for pc: Vector2i in game.path_cells:
		if game.occupied_cells.get(pc, "") == "path":
			var d: float = (pc - home_cell).length()
			if d < best_dist:
				best_dist = d
				best_cell = pc

	if best_cell == Vector2i(-1, -1):
		return

	var trap: Node3D = trap_scene.instantiate()
	get_tree().current_scene.add_child(trap)
	trap.global_position = game.grid_to_world(best_cell) + Vector3(0.0, 0.01, 0.0)
	game.occupied_cells[best_cell] = "trap"
	current_trap = trap
