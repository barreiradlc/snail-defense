extends Node3D

@export var duration:      float = 25.0
@export var range_radius:  float = 9.375
@export var follow_speed:  float = 3.5
@export var kill_range:    float = 0.5
@export var destroy_range: float = 0.75

var target:          Node3D = null
var time_remaining:  float
var is_expired:      bool  = false
var home_position:   Vector3
var wander_target:   Vector3
var wander_timer:    float = 0.0
var cry_timer:       float = 0.0
const CRY_INTERVAL  := 0.4

var snails_in_range: Array = []
var _tears:          Array = []

@onready var range_area: Area3D = $RangeArea

func _ready() -> void:
	add_to_group("crying_eyes")
	time_remaining = duration
	home_position  = global_position
	wander_target  = global_position + Vector3.UP * 1.8
	var shape := SphereShape3D.new()
	shape.radius = range_radius
	$RangeArea/CollisionShape3D.shape = shape
	range_area.body_entered.connect(_on_body_entered)
	range_area.body_exited.connect(_on_body_exited)

func _process(delta: float) -> void:
	if is_expired:
		return
	time_remaining -= delta
	if time_remaining <= 0.0:
		_expire()
		return
	_clean_snails()
	_pick_target()
	if target:
		_move_toward_target(delta)
		_apply_slow(delta)
		_check_kill()
		_check_runner_destroy()
		_cry(delta)
	else:
		_wander(delta)
	_update_tears(delta)

func _clean_snails() -> void:
	snails_in_range = snails_in_range.filter(
		func(s): return is_instance_valid(s) and not s.is_dead
	)

func _pick_target() -> void:
	var cands: Array = snails_in_range.filter(
		func(s): return s.trait_type != Snail.Trait.SHELTERED and s.trait_type != Snail.Trait.WIZARD
	)
	if cands.is_empty():
		target = null
		return
	cands.sort_custom(func(a, b): return a.path_progress > b.path_progress)
	target = cands[0]

func _move_toward_target(delta: float) -> void:
	var desired: Vector3 = target.global_position + Vector3.UP * 1.8
	global_position = global_position.lerp(desired, follow_speed * delta)

func _apply_slow(delta: float) -> void:
	target.apply_slow(0.006, delta)
	target.cry_timer = 0.4

func _check_kill() -> void:
	if global_position.distance_to(target.global_position) < kill_range:
		target.take_damage(target.max_health)

func _check_runner_destroy() -> void:
	for s in snails_in_range:
		if not is_instance_valid(s):
			continue
		if s.trait_type == Snail.Trait.RUNNER:
			if global_position.distance_to(s.global_position) < destroy_range:
				_expire()
				return

func _cry(delta: float) -> void:
	cry_timer -= delta
	if cry_timer <= 0.0:
		cry_timer = CRY_INTERVAL
		_spawn_tear()

func _wander(delta: float) -> void:
	wander_timer -= delta
	if wander_timer <= 0.0:
		wander_timer = randf_range(1.5, 3.0)
		var off: Vector3 = Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
		wander_target = home_position + Vector3.UP * 1.8 + off
	global_position = global_position.lerp(wander_target, 2.0 * delta)

func _spawn_tear() -> void:
	var tear := MeshInstance3D.new()
	var cm   := CapsuleMesh.new()
	cm.radius = 0.06
	cm.height = 0.18
	tear.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.7, 1.0, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.6, 1.0)
	tear.material_override = mat
	tear.global_position = global_position + Vector3(randf_range(-0.15, 0.15), 0.0, randf_range(-0.15, 0.15))
	get_tree().current_scene.add_child(tear)
	_tears.append({"node": tear, "vel": Vector3(0.0, -3.5, 0.0), "life": 0.6})

func _update_tears(delta: float) -> void:
	for tear_data in _tears.duplicate():
		if not is_instance_valid(tear_data["node"]):
			_tears.erase(tear_data)
			continue
		tear_data["node"].global_position += (tear_data["vel"] as Vector3) * delta
		tear_data["life"] -= delta
		if tear_data["life"] <= 0.0:
			tear_data["node"].queue_free()
			_tears.erase(tear_data)

func _expire() -> void:
	is_expired = true
	remove_from_group("crying_eyes")
	queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("snails"):
		snails_in_range.append(body)

func _on_body_exited(body: Node3D) -> void:
	snails_in_range.erase(body)
