extends Node3D

var path_points:   Array = []
var path_progress: float = 1.0
var base_speed:    float = 0.04
var current_speed: float = 0.04

var hp:            int   = 3
var is_dead:       bool  = false
var is_attacking:  bool  = false
var is_invulnerable: bool = false

var attack_timer:    float = 0.0   # time left in current attack window
var attack_cooldown: float = 0.0   # time until next attack is allowed
var shake_t:         float = 0.0   # drives sin-shake
var particle_timer:  float = 0.0
var _particles:      Array = []

const ATTACK_TRIGGER:  float = 3.6   # distance to nearest snail that starts attack
const ATTACK_AHEAD:    float = 4.0   # 2 tiles forward (toward snail spawn)
const ATTACK_BEHIND:   float = 2.0   # 1 tile behind
const ATTACK_DURATION: float = 0.65  # shake window
const ATTACK_COOLDOWN: float = 2.6
const ATTACK_DAMAGE:   float = 1.0
const PARTICLE_RATE:   float = 0.055 # seconds between salt particles

@onready var mesh_instance: MeshInstance3D = $WarriorMesh

func _ready() -> void:
	add_to_group("salt_warriors")
	base_speed    = randf_range(0.035, 0.05)
	current_speed = base_speed

func setup(pts: Array, start_progress: float = 1.0) -> void:
	path_points   = pts
	path_progress = clampf(start_progress, 0.0, 1.0)
	if pts.size() > 1:
		var total := pts.size() - 1
		var idx_f := path_progress * total
		var idx_a := int(idx_f)
		var idx_b := mini(idx_a + 1, total)
		global_position = (pts[idx_a] as Vector3).lerp(pts[idx_b], idx_f - idx_a)
	elif pts.size() == 1:
		global_position = pts[0]

func _process(delta: float) -> void:
	if is_dead:
		return

	_update_particles(delta)

	if is_attacking:
		_update_attack(delta)
	else:
		attack_cooldown -= delta
		_follow_path_reverse(delta)
		_check_trigger()

	_apply_shake(delta)

# ── Movement ──────────────────────────────────────────────────────────────────
func _follow_path_reverse(delta: float) -> void:
	if path_points.size() < 2:
		return
	path_progress -= current_speed * delta
	if path_progress <= 0.0:
		is_dead = true
		queue_free()
		return
	var total: int   = path_points.size() - 1
	var idx_f: float = path_progress * total
	var idx_a: int   = int(idx_f)
	var idx_b: int   = mini(idx_a + 1, total)
	var pos: Vector3 = (path_points[idx_a] as Vector3).lerp(path_points[idx_b], idx_f - idx_a)
	pos.y = 0.4
	global_position = pos

# ── Shake bob ─────────────────────────────────────────────────────────────────
func _apply_shake(delta: float) -> void:
	if is_attacking:
		shake_t += delta * 28.0                         # fast
		var amp: float = 7.0
		rotation_degrees.z = sin(shake_t) * amp
		rotation_degrees.x = cos(shake_t * 1.3) * amp * 0.5
	else:
		shake_t += delta * 8.0                          # slow walk bob
		rotation_degrees.z = sin(shake_t) * 1.8
		rotation_degrees.x = 0.0

# ── Attack trigger ────────────────────────────────────────────────────────────
func _check_trigger() -> void:
	if attack_cooldown > 0.0:
		return
	for s: Node in get_tree().get_nodes_in_group("snails"):
		if not is_instance_valid(s) or (s as Snail).is_dead:
			continue
		if (s as Snail).trait_type == Snail.Trait.COOL:
			continue
		if global_position.distance_to((s as Node3D).global_position) < ATTACK_TRIGGER:
			_start_attack()
			return

func _start_attack() -> void:
	is_attacking    = true
	is_invulnerable = true
	attack_timer    = ATTACK_DURATION
	particle_timer  = 0.0

func _update_attack(delta: float) -> void:
	attack_timer   -= delta
	particle_timer -= delta

	# Damage snails in the attack arc
	var forward: Vector3 = _forward_dir()
	for s: Node in get_tree().get_nodes_in_group("snails"):
		if not is_instance_valid(s) or (s as Snail).is_dead:
			continue
		var snail := s as Snail
		if snail.trait_type == Snail.Trait.COOL:
			continue
		var to_snail: Vector3 = snail.global_position - global_position
		var dot: float = to_snail.dot(forward)
		if dot > -ATTACK_BEHIND and dot < ATTACK_AHEAD:
			if to_snail.length() < ATTACK_AHEAD:
				snail.take_damage(ATTACK_DAMAGE * delta * 4.0)

	# Emit salt particles
	if particle_timer <= 0.0:
		particle_timer = PARTICLE_RATE
		_spawn_salt_particle()

	if attack_timer <= 0.0:
		is_attacking    = false
		is_invulnerable = false
		attack_cooldown = ATTACK_COOLDOWN
		rotation_degrees = Vector3.ZERO

# ── Forward direction (toward snail spawn = decreasing path_progress) ─────────
func _forward_dir() -> Vector3:
	if path_points.size() < 2:
		return -global_transform.basis.z
	var total: int   = path_points.size() - 1
	var idx_f: float = path_progress * total
	var idx_a: int   = maxi(int(idx_f) - 1, 0)
	var idx_b: int   = mini(idx_a + 1, total)
	var a: Vector3   = path_points[idx_a]
	var b: Vector3   = path_points[idx_b]
	return (a - b).normalized()   # a < b in index, so a-b points toward spawn

# ── Salt particles ─────────────────────────────────────────────────────────────
func _spawn_salt_particle() -> void:
	var p := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = randf_range(0.025, 0.055)
	sm.height = sm.radius * 2.0
	p.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color               = Color(1.0, 0.98, 0.92, 1.0)
	mat.emission_enabled           = true
	mat.emission                   = Color(0.9, 0.88, 0.72, 1.0)
	mat.emission_energy_multiplier = 1.4
	mat.transparency               = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.material_override = mat
	var offset := Vector3(randf_range(-0.35, 0.35), randf_range(0.1, 0.55), randf_range(-0.35, 0.35))
	p.global_position = global_position + offset
	get_tree().current_scene.add_child(p)
	var vel := Vector3(randf_range(-1.2, 1.2), randf_range(0.8, 2.2), randf_range(-1.2, 1.2))
	_particles.append({"node": p, "vel": vel, "life": randf_range(0.35, 0.65), "mat": mat})

func _update_particles(delta: float) -> void:
	for d in _particles.duplicate():
		if not is_instance_valid(d["node"]):
			_particles.erase(d)
			continue
		d["node"].global_position += (d["vel"] as Vector3) * delta
		d["vel"] = (d["vel"] as Vector3) * 0.88  # drag
		d["life"] -= delta
		var life_f: float = clampf(d["life"] / 0.65, 0.0, 1.0)
		(d["mat"] as StandardMaterial3D).albedo_color.a = life_f
		if d["life"] <= 0.0:
			d["node"].queue_free()
			_particles.erase(d)

# ── Damage / death ────────────────────────────────────────────────────────────
func take_damage(amount: int) -> void:
	if is_dead or is_invulnerable:
		return
	hp -= amount
	if hp <= 0:
		is_dead = true
		for d in _particles:
			if is_instance_valid(d["node"]):
				d["node"].queue_free()
		queue_free()
