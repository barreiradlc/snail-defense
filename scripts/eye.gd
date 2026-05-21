extends Node3D

@export var duration:      float = 15.0
@export var range_radius:  float = 9.375
@export var follow_speed:  float = 2.8
@export var destroy_range: float = 0.75

# Lock-on state
var target:          Node3D = null
var lock_timer:      float  = 0.0   # counts up; fire once lock_timer >= lock_time
var lock_time:       float  = 1.5   # seconds to "aim" before firing tears
var is_locked:       bool   = false

# Hover orbit while locked
const HOVER_DIST:  float = 0.9    # world units above + away from target
const ORBIT_SPEED: float = 2.2    # radians/s orbit around the target
var _orbit_angle:  float  = 0.0

# Tear projectiles
const TEAR_INTERVAL:  float = 0.28   # seconds between tear shots when locked
const TEAR_SPEED:     float = 4.5
const TEAR_DAMAGE:    float = 0.5
var tear_timer: float = 0.0

var time_remaining:  float
var is_expired:      bool  = false
var home_position:   Vector3
var wander_target:   Vector3
var wander_timer:    float = 0.0

var snails_in_range: Array = []
var _tears:          Array = []   # {node, vel, life, homing_target}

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
		target.cry_timer = 0.4
		_check_runner_destroy()
		if not is_locked:
			_aim_phase(delta)
		else:
			_locked_phase(delta)
	else:
		# Lost target — reset lock so we aim fresh on the next one
		_reset_lock()
		_wander(delta)

	_update_tears(delta)

# ── Aim phase: slow drift toward target, building lock ───────────────────────
func _aim_phase(delta: float) -> void:
	# Drift slowly toward a hover position above the target
	var hover_pos: Vector3 = target.global_position + Vector3.UP * (HOVER_DIST + 0.5)
	global_position = global_position.lerp(hover_pos, (follow_speed * 0.5) * delta)

	# Wobble the iris toward the target (visual cue)
	var eye_mesh: Node3D = get_node_or_null("EyeMesh")
	if eye_mesh:
		eye_mesh.look_at(target.global_position, Vector3.UP)

	lock_timer += delta
	if lock_timer >= lock_time:
		is_locked   = true
		tear_timer  = 0.0
		_orbit_angle = randf() * TAU

# ── Locked phase: orbit and fire tears ───────────────────────────────────────
func _locked_phase(delta: float) -> void:
	_orbit_angle += ORBIT_SPEED * delta

	# Orbit in a small circle above the target
	var orbit_pos: Vector3 = target.global_position + Vector3(
		cos(_orbit_angle) * HOVER_DIST * 0.7,
		HOVER_DIST + 0.3,
		sin(_orbit_angle) * HOVER_DIST * 0.7
	)
	global_position = global_position.lerp(orbit_pos, follow_speed * delta)

	# Keep eye mesh facing target
	var eye_mesh: Node3D = get_node_or_null("EyeMesh")
	if eye_mesh:
		eye_mesh.look_at(target.global_position, Vector3.UP)

	# Slow the snail continuously
	target.apply_slow(0.006, delta)

	# Fire tears
	tear_timer -= delta
	if tear_timer <= 0.0:
		tear_timer = TEAR_INTERVAL
		_fire_tear()

func _reset_lock() -> void:
	is_locked  = false
	lock_timer = 0.0

# ── Tear projectile ───────────────────────────────────────────────────────────
func _fire_tear() -> void:
	if not is_instance_valid(target) or target.is_dead:
		return

	var tear := MeshInstance3D.new()
	var cm   := CapsuleMesh.new()
	cm.radius = 0.055
	cm.height = 0.16
	tear.mesh = cm

	var mat := StandardMaterial3D.new()
	mat.albedo_color               = Color(0.35, 0.65, 1.0, 0.9)
	mat.transparency               = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled           = true
	mat.emission                   = Color(0.2, 0.5, 1.0)
	mat.emission_energy_multiplier = 2.2
	tear.material_override = mat

	# Spawn from a random point on the eye surface
	var spread: Vector3 = Vector3(randf_range(-0.12, 0.12), randf_range(-0.08, 0.08), randf_range(-0.12, 0.12))
	tear.global_position = global_position + spread
	get_tree().current_scene.add_child(tear)

	# Direction toward the snail's current position + slight gravity
	var dir: Vector3 = (target.global_position + Vector3.UP * 0.2 - tear.global_position).normalized()
	_tears.append({
		"node":    tear,
		"vel":     dir * TEAR_SPEED,
		"life":    1.2,
		"target":  target,
		"hit":     false,
	})

func _update_tears(delta: float) -> void:
	for td in _tears.duplicate():
		if not is_instance_valid(td["node"]):
			_tears.erase(td)
			continue
		# Slight homing: steer toward target each frame
		var t: Node3D = td["target"]
		if is_instance_valid(t) and not t.is_dead and not td["hit"]:
			var aim: Vector3 = (t.global_position + Vector3.UP * 0.2 - td["node"].global_position).normalized()
			td["vel"] = (td["vel"] as Vector3).lerp(aim * TEAR_SPEED, 6.0 * delta)

		td["node"].global_position += (td["vel"] as Vector3) * delta
		# Gentle downward arc
		td["vel"] += Vector3.DOWN * 4.0 * delta

		td["life"] -= delta

		# Hit check
		if not td["hit"] and is_instance_valid(t) and not t.is_dead:
			if td["node"].global_position.distance_to(t.global_position) < 0.35:
				td["hit"] = true
				if t.trait_type != Snail.Trait.SHELTERED:
					t.take_damage(TEAR_DAMAGE)
					t.apply_slow(0.01, delta)
				td["node"].queue_free()
				_tears.erase(td)
				continue

		if td["life"] <= 0.0:
			td["node"].queue_free()
			_tears.erase(td)

# ── Wander when idle ─────────────────────────────────────────────────────────
func _wander(delta: float) -> void:
	wander_timer -= delta
	if wander_timer <= 0.0:
		wander_timer = randf_range(1.5, 3.0)
		var off: Vector3 = Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
		wander_target = home_position + Vector3.UP * 1.8 + off
	global_position = global_position.lerp(wander_target, 2.0 * delta)

# ── Runner stomps the eye ─────────────────────────────────────────────────────
func _check_runner_destroy() -> void:
	for s in snails_in_range:
		if not is_instance_valid(s):
			continue
		if s.trait_type == Snail.Trait.RUNNER:
			if global_position.distance_to(s.global_position) < destroy_range:
				_expire()
				return

# ── Housekeeping ──────────────────────────────────────────────────────────────
func _clean_snails() -> void:
	snails_in_range = snails_in_range.filter(
		func(s): return is_instance_valid(s) and not s.is_dead
	)

func _pick_target() -> void:
	var cands: Array = snails_in_range.filter(
		func(s): return s.trait_type != Snail.Trait.SHELTERED
	)
	if cands.is_empty():
		target = null
		return
	# Keep current target if still valid (avoid jitter)
	if is_instance_valid(target) and not target.is_dead and target in cands:
		return
	cands.sort_custom(func(a, b): return a.path_progress > b.path_progress)
	var new_target: Node3D = cands[0]
	if new_target != target:
		target = new_target
		_reset_lock()

func _expire() -> void:
	is_expired = true
	for td in _tears:
		if is_instance_valid(td["node"]):
			td["node"].queue_free()
	_tears.clear()
	remove_from_group("crying_eyes")
	queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("snails"):
		snails_in_range.append(body)

func _on_body_exited(body: Node3D) -> void:
	snails_in_range.erase(body)
