extends Node3D

var path_points:   Array = []
var path_progress: float = 1.0   # starts at path end, walks to start
var base_speed:    float = 0.04
var current_speed: float = 0.04

var hp:         int   = 3
var is_dead:    bool  = false
var fire_timer: float = 0.0

const FIRE_RATE:     float = 3.0
const FIRE_RANGE:    float = 3.125   # 100 px in world units
const CONTACT_RANGE: float = 0.5625  # 18 px in world units
const PROJ_SPEED:    float = 5.0     # 160 px/s

@onready var mesh_instance: MeshInstance3D = $WarriorMesh

func _ready() -> void:
	add_to_group("salt_warriors")
	base_speed    = randf_range(0.035, 0.05)
	current_speed = base_speed

func setup(pts: Array) -> void:
	path_points   = pts
	path_progress = 1.0
	if pts.size() > 0:
		global_position = pts[-1]

func _process(delta: float) -> void:
	if is_dead:
		return
	_follow_path_reverse(delta)
	fire_timer -= delta
	_check_contact()
	if fire_timer <= 0.0:
		_try_shoot()

func _follow_path_reverse(delta: float) -> void:
	if path_points.size() < 2:
		return
	path_progress -= current_speed * delta
	if path_progress <= 0.0:
		is_dead = true
		queue_free()
		return
	var total:  int   = path_points.size() - 1
	var idx_f:  float = path_progress * total
	var idx_a:  int   = int(idx_f)
	var idx_b:  int   = mini(idx_a + 1, total)
	var t:      float = idx_f - idx_a
	var pos: Vector3 = (path_points[idx_a] as Vector3).lerp(path_points[idx_b], t)
	pos.y = 0.4
	global_position = pos

func _check_contact() -> void:
	for s: Node in get_tree().get_nodes_in_group("snails"):
		if is_instance_valid(s) and not s.is_dead:
			if global_position.distance_to(s.global_position) < CONTACT_RANGE:
				if s.trait_type == Snail.Trait.LEGGED:
					continue  # LEGGED snails fight back; let them handle it
				if fire_timer <= 0.0:
					_try_shoot()
				is_dead = true
				queue_free()
				return

func take_damage(amount: int) -> void:
	if is_dead:
		return
	hp -= amount
	if hp <= 0:
		is_dead = true
		queue_free()

func _try_shoot() -> void:
	fire_timer = FIRE_RATE
	var nearest: Node3D = null
	var best:    float  = FIRE_RANGE
	for s: Node in get_tree().get_nodes_in_group("snails"):
		if is_instance_valid(s) and not s.is_dead:
			var d: float = global_position.distance_to(s.global_position)
			if s.trait_type == Snail.Trait.ARMORED:
				continue
			if d < best:
				best    = d
				nearest = s
	if nearest == null:
		return
	_shoot_at(nearest)

func _shoot_at(t: Node3D) -> void:
	var proj := Node3D.new()
	var mesh := MeshInstance3D.new()
	var sm   := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color               = Color(0.95, 0.95, 0.65)
	mat.emission_enabled           = true
	mat.emission                   = Color(0.8, 0.8, 0.4)
	mat.emission_energy_multiplier = 1.2
	mesh.material_override = mat
	proj.add_child(mesh)
	proj.set_script(load("res://scripts/SaltProjectile.gd"))
	get_tree().current_scene.add_child(proj)
	proj.global_position = global_position + Vector3.UP * 0.35
	if proj.has_method("setup"):
		proj.setup(t, PROJ_SPEED)
