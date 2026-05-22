extends Node3D

var velocity: Vector3 = Vector3.ZERO
var target:   Node3D  = null
const SPEED:    float = 9.0
const LIFETIME: float = 3.5
var life: float = LIFETIME

func _ready() -> void:
	if has_meta("target"):
		target = get_meta("target")
	if is_instance_valid(target):
		var dir: Vector3 = (target.global_position + Vector3.UP * 0.3 - global_position).normalized()
		velocity = dir * SPEED

func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return

	if is_instance_valid(target):
		var aim: Vector3 = (target.global_position + Vector3.UP * 0.3 - global_position).normalized()
		velocity = velocity.lerp(aim * SPEED, 8.0 * delta)
	else:
		queue_free()
		return

	global_position += velocity * delta

	if global_position.distance_to(target.global_position) < 0.5:
		_on_hit()

func _on_hit() -> void:
	if not is_instance_valid(target):
		queue_free()
		return
	if target.is_in_group("crying_eyes") and target.has_method("_expire"):
		target._expire()
	elif target.is_in_group("salt_warriors") and target.has_method("take_damage"):
		target.take_damage(2)
	queue_free()
