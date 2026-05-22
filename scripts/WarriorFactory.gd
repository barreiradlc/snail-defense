extends Node3D

@export var warrior_scene: PackedScene

const SPAWN_INTERVAL: float = 5.0

var timer:     float    = SPAWN_INTERVAL
var home_cell: Vector2i = Vector2i(0, 0)

@onready var spawn_label: Label3D = $Label3D

func _ready() -> void:
	add_to_group("warrior_factories")

func setup(cell: Vector2i) -> void:
	home_cell = cell

func _process(delta: float) -> void:
	timer -= delta
	spawn_label.text = "🧂 %.1fs" % maxf(timer, 0.0)
	if timer <= 0.0:
		timer = SPAWN_INTERVAL
		_spawn_warrior()

# Returns the world-space position and path_progress of the path cell
# adjacent to this factory that is deepest into the path (highest index).
func _adjacent_path_entry(game: Node, pts: Array) -> Dictionary:
	var footprint := [home_cell, home_cell + Vector2i(0, 1)]
	var dirs := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	var best_idx  := -1
	var best_pos  : Vector3 = pts[-1]
	for fc: Vector2i in footprint:
		for d: Vector2i in dirs:
			var nc: Vector2i = fc + d
			var tile: String = game.occupied_cells.get(nc, "")
			if tile == "path" or tile == "":
				var wpos: Vector3 = game.grid_to_world(nc)
				var closest_i := 0
				var closest_d := INF
				for i: int in pts.size():
					var dist: float = wpos.distance_to(pts[i])
					if dist < closest_d:
						closest_d = dist
						closest_i = i
				# prefer the cell that is furthest along the path (highest index)
				if closest_i > best_idx:
					best_idx = closest_i
					best_pos = pts[closest_i]
	if best_idx < 0:
		best_idx = pts.size() - 1
		best_pos = pts[-1]
	var progress := float(best_idx) / float(maxi(pts.size() - 1, 1))
	return {"pos": best_pos, "progress": progress}

func _spawn_warrior() -> void:
	if warrior_scene == null:
		return
	var game: Node = get_node("/root/Game")
	if game.path_points.is_empty():
		return

	var pts: Array = game.path_points.duplicate()
	var entry: Dictionary = _adjacent_path_entry(game, pts)
	var destination: Vector3 = entry["pos"]
	var start_prog:  float   = entry["progress"]

	var warrior: Node3D = warrior_scene.instantiate()
	# Start inside the factory, scaled down to zero
	warrior.position = global_position + Vector3(0.0, 0.3, 0.0)
	warrior.scale    = Vector3.ZERO
	get_tree().current_scene.add_child(warrior)

	# Phase 1: pop out of the factory door (rise + scale up)
	var rise_target: Vector3 = global_position + Vector3(0.0, 1.8, 0.0)
	var tw := warrior.create_tween()
	tw.set_parallel(true)
	tw.tween_property(warrior, "scale",    Vector3.ONE,   0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(warrior, "position", rise_target,   0.30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.set_parallel(false)

	# Phase 2: arc down to adjacent path entry
	tw.tween_property(warrior, "position", destination + Vector3(0.0, 1.2, 0.0), 0.22) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_property(warrior, "position", destination, 0.18) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

	# Phase 3: quick squash on landing, then start walking
	tw.tween_property(warrior, "scale", Vector3(1.3, 0.7, 1.3), 0.08)
	tw.tween_property(warrior, "scale", Vector3.ONE,             0.10)
	tw.tween_callback(func():
		if is_instance_valid(warrior) and warrior.has_method("setup"):
			warrior.setup(pts, start_prog)
	)

