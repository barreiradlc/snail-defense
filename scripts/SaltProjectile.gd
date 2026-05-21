extends Node3D

var target:     Node3D  = null
var speed:      float   = 5.625
var _direction: Vector3 = Vector3.FORWARD
var _dead:      bool    = false

func setup(t: Node3D, spd: float) -> void:
	target = t
	speed  = spd
	if is_instance_valid(t):
		_direction = (t.global_position - global_position).normalized()

func _process(delta: float) -> void:
	if _dead:
		return
	if is_instance_valid(target) and not target.is_dead:
		_direction = (target.global_position - global_position).normalized()
		if global_position.distance_to(target.global_position) < 0.32:
			_on_hit(target)
			return
	global_position += _direction * speed * delta
	# Remove when well out of bounds
	if (global_position.y < -5.0
		or global_position.x < -12.0 or global_position.x > 120.0
		or global_position.z < -12.0 or global_position.z > 120.0):
		queue_free()

func _on_hit(snail: Node3D) -> void:
	_dead = true
	if snail.trait_type == Snail.Trait.ARMORED:
		queue_free()
		return
	snail.take_damage(1.0)
	queue_free()
