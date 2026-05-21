extends Node3D

var target: Node3D = null
var speed:  float  = 4.375
var _dead:  bool   = false

func _ready() -> void:
	if has_meta("target"):
		target = get_meta("target")

func _process(delta: float) -> void:
	if _dead or not is_instance_valid(target):
		queue_free()
		return
	var dir := target.global_position - global_position
	if dir.length() < 0.56:
		if target.has_method("take_bolt_damage"):
			target.take_bolt_damage()
		_dead = true
		queue_free()
		return
	global_position += dir.normalized() * speed * delta
