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
	_randomize_iris_color()
	_add_eyelashes()

func _randomize_iris_color() -> void:
	var palette: Array = [
		Color(0.35, 0.22, 0.10, 1),   # brown
		Color(0.08, 0.05, 0.03, 1),   # black
		Color(0.72, 0.50, 0.25, 1),   # light brown
		Color(0.18, 0.55, 0.22, 1),   # green
		Color(0.10, 0.40, 0.90, 1),   # blue
	]
	var iris_col: Color = palette[randi() % palette.size()]
	var iris_mesh: MeshInstance3D = $EyeMesh/Iris
	var mat := StandardMaterial3D.new()
	mat.albedo_color               = iris_col
	mat.emission_enabled           = true
	mat.emission                   = iris_col * 0.45
	mat.emission_energy_multiplier = 0.8
	mat.roughness                  = 0.12
	iris_mesh.material_override    = mat

func _add_eyelashes() -> void:
	# Place lashes around the upper arc of the eyeball (angles -70° to +70° from top)
	var lash_mat := StandardMaterial3D.new()
	lash_mat.albedo_color = Color(0.06, 0.04, 0.03, 1)
	lash_mat.roughness    = 0.9
	var eyeball_r: float  = 0.32
	var lash_count: int   = 9
	var angle_spread: float = deg_to_rad(140.0)  # total arc
	var angle_start:  float = deg_to_rad(-70.0)  # left of top
	for i: int in lash_count:
		var t: float  = float(i) / float(lash_count - 1)
		var ang: float = angle_start + t * angle_spread  # angle in XY plane from top
		# Attach lash on the front face (+Z hemisphere), top arc
		var sx: float = sin(ang) * eyeball_r
		var sy: float = cos(ang) * eyeball_r
		var lash_len: float = randf_range(0.11, 0.17)
		var lash := MeshInstance3D.new()
		var bm   := BoxMesh.new()
		bm.size = Vector3(0.03, lash_len, 0.03)
		lash.mesh = bm
		lash.material_override = lash_mat
		# Position: on eyeball surface at front, angled outward from centre
		var tilt_out: float = deg_to_rad(25.0)  # flare outward
		lash.position = Vector3(sx, sy + lash_len * 0.5 + 0.04, 0.29)
		lash.rotation_degrees = Vector3(0.0, 0.0, -rad_to_deg(ang) + randf_range(-8.0, 8.0))
		$EyeMesh.add_child(lash)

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
	if is_expired:
		return
	is_expired = true
	remove_from_group("crying_eyes")
	for tear_data in _tears:
		if is_instance_valid(tear_data["node"]):
			tear_data["node"].queue_free()
	_tears.clear()
	_play_death_animation()

func _play_death_animation() -> void:
	# Assign fresh transparent materials so we can tween colour + alpha
	var eb_mat := StandardMaterial3D.new()
	eb_mat.albedo_color = Color(0.95, 0.95, 0.95, 1)
	eb_mat.roughness    = 0.05
	eb_mat.metallic     = 0.10
	eb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	$EyeMesh/Eyeball.material_override = eb_mat

	var pu_mat := StandardMaterial3D.new()
	pu_mat.albedo_color = Color(0.02, 0.02, 0.02, 1)
	pu_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	$EyeMesh/Pupil.material_override = pu_mat

	# Iris was set by _randomize_iris_color — duplicate so we own it
	var ir_mat: StandardMaterial3D
	if $EyeMesh/Iris.material_override:
		ir_mat = ($EyeMesh/Iris.material_override as StandardMaterial3D).duplicate()
	else:
		ir_mat = StandardMaterial3D.new()
		ir_mat.albedo_color = Color(0.1, 0.4, 0.9, 1)
	ir_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	$EyeMesh/Iris.material_override = ir_mat

	var tw := create_tween()
	# Phase 1: flash red (0.20s)
	tw.set_parallel(true)
	tw.tween_property($EyeMesh/Eyeball, "material_override:albedo_color",
		Color(0.92, 0.06, 0.06, 1), 0.20)
	tw.tween_property($EyeMesh/Iris, "material_override:albedo_color",
		Color(0.80, 0.00, 0.00, 1), 0.20)
	tw.set_parallel(false)
	# Phase 2: squint/close (scale EyeMesh Y → near 0) (0.25s)
	tw.tween_property($EyeMesh, "scale", Vector3(1.0, 0.05, 1.0), 0.25) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# Phase 3: fade to transparent (0.35s)
	tw.set_parallel(true)
	tw.tween_property($EyeMesh/Eyeball, "material_override:albedo_color",
		Color(0.92, 0.06, 0.06, 0.0), 0.35)
	tw.tween_property($EyeMesh/Iris, "material_override:albedo_color",
		Color(0.80, 0.00, 0.00, 0.0), 0.35)
	tw.tween_property($EyeMesh/Pupil, "material_override:albedo_color",
		Color(0.02, 0.02, 0.02, 0.0), 0.35)
	tw.set_parallel(false)
	tw.tween_callback(queue_free)

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("snails"):
		snails_in_range.append(body)

func _on_body_exited(body: Node3D) -> void:
	snails_in_range.erase(body)
