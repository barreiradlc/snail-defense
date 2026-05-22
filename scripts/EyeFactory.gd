extends Node3D

@export var eye_scene: PackedScene

const SPAWN_INTERVAL: float = 5.0

var timer:     float    = SPAWN_INTERVAL
var home_cell: Vector2i = Vector2i(0, 0)

@onready var spawn_label: Label3D = $Label3D

func _ready() -> void:
	add_to_group("eye_factories")

func setup(cell: Vector2i) -> void:
	home_cell = cell

func _process(delta: float) -> void:
	timer -= delta
	spawn_label.text = "🔮 %.1fs" % maxf(timer, 0.0)
	if timer <= 0.0:
		timer = SPAWN_INTERVAL
		_spawn_eye()

func _spawn_eye() -> void:
	if eye_scene == null:
		return
	var game: Node = get_node("/root/Game")

	# Find a free non-path tile near the factory
	var offsets: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0),
		Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0),
		Vector2i(0, 2), Vector2i(-2, 0), Vector2i(1, 1), Vector2i(-1, 1),
	]
	var spawn_cell := Vector2i(-1, -1)
	for off in offsets:
		var cell: Vector2i = home_cell + off
		if (cell.x >= 0 and cell.x < game.map_width
				and cell.y >= 0 and cell.y < game.map_height
				and not game.occupied_cells.has(cell)):
			spawn_cell = cell
			break

	if spawn_cell == Vector2i(-1, -1):
		return

	var eye: Node3D = eye_scene.instantiate()
	eye.position = game.grid_to_world(spawn_cell) + Vector3(0.0, 1.5, 0.0)
	get_tree().current_scene.add_child(eye)
