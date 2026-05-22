extends Node3D

var kills_remaining: int   = 5
var triggered_snails: Array = []

@onready var trigger_area: Area3D = $TriggerArea

func _ready() -> void:
	trigger_area.body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node3D) -> void:
	if kills_remaining <= 0 or not body.is_in_group("snails"):
		return
	if body in triggered_snails:
		return
	if body.trait_type == Snail.Trait.RUNNER:
		return
	if body.trait_type == Snail.Trait.LEGGED:
		return
	triggered_snails.append(body)
	body.take_damage(body.max_health)
	kills_remaining -= 1
	if kills_remaining <= 0:
		var game: Node = get_node("/root/Game")
		var cell: Vector2i = game.world_to_grid(global_position)
		game.occupied_cells[cell] = "path"
		queue_free()
