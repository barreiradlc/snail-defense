class_name Snail
extends CharacterBody3D

signal died(snail)
signal reached_lettuce(snail)

enum SnailType { NORMAL, SILVER, GOLDEN }
enum Trait    { NONE, ARMORED, RUNNER, SHELTERED }

@export var snail_type: SnailType = SnailType.NORMAL
@export var trait_type: Trait     = Trait.NONE

const TYPE_HP: Dictionary    = { 0: 1.0, 1: 5.0, 2: 10.0 }
const TYPE_SCORE: Dictionary = { 0: 10,  1: 20,  2: 40   }
const TYPE_COLOR: Dictionary = {
	0: Color(0.55, 0.45, 0.30),
	1: Color(0.75, 0.75, 0.80),
	2: Color(0.90, 0.75, 0.10),
}

var max_health:   float = 1.0
var health:       float = 1.0
var score_reward: int   = 10
var gold_reward:  int   = 15

var path_points:    Array = []
var path_progress:  float = 0.0
var base_speed:     float = 0.05
var current_speed:  float = 0.05

var is_dead:     bool  = false
var is_dying:    bool  = false
var dying_timer: float = 0.0
const DYING_DURATION := 0.5

var cry_timer: float = 0.0

var spell_charges: int   = 4
var bolt_timer:    float = 0.0
const BOLT_INTERVAL := 2.5
const BOLT_RANGE    := 12.5

@onready var mesh_instance: MeshInstance3D = $SnailMesh
@onready var health_fill:   MeshInstance3D = $HealthBar/Fill

func _ready() -> void:
	add_to_group("snails")
	max_health    = TYPE_HP[snail_type]
	health        = max_health
	score_reward  = TYPE_SCORE[snail_type]
	gold_reward   = score_reward / 2 + 10
	base_speed    = randf_range(0.04, 0.06)
	current_speed = base_speed
	_apply_visuals()

func _apply_visuals() -> void:
	if not mesh_instance:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TYPE_COLOR[snail_type]
	mat.roughness = 0.85
	mesh_instance.material_override = mat
	if trait_type == Trait.ARMORED:
		mat.metallic = 0.6
	elif snail_type == SnailType.GOLDEN:
		mat.metallic = 0.3
		mat.emission_enabled = true
		mat.emission = Color(0.6, 0.4, 0.0)
		mat.emission_energy_multiplier = 0.4

func setup(pts: Array) -> void:
	path_points   = pts
	path_progress = 0.0
	if pts.size() > 0:
		global_position = pts[0]

func _physics_process(delta: float) -> void:
	if is_dead:
		return
	if is_dying:
		dying_timer -= delta
		if dying_timer <= 0.0:
			is_dead = true
			queue_free()
		return
	if cry_timer > 0.0:
		cry_timer -= delta
	_follow_path(delta)
	_update_health_bar()
	if trait_type == Trait.ARMORED:
		_update_magic_bolt(delta)

func _follow_path(delta: float) -> void:
	if path_points.size() < 2:
		return
	path_progress += current_speed * delta
	if path_progress >= 1.0:
		is_dead = true
		emit_signal("reached_lettuce", self)
		queue_free()
		return
	var total: int   = path_points.size() - 1
	var idx_f: float = path_progress * total
	var idx_a: int   = int(idx_f)
	var idx_b: int   = min(idx_a + 1, total)
	var t: float     = idx_f - idx_a
	var pos: Vector3 = (path_points[idx_a] as Vector3).lerp(path_points[idx_b], t)
	pos.y = 0.3
	global_position = pos

	# Rotate to face movement direction
	var look_f: float = min(path_progress + 0.01, 1.0)
	var look_idx_f: float = look_f * total
	var look_a: int   = int(look_idx_f)
	var look_b: int   = min(look_a + 1, total)
	var look_t: float = look_idx_f - look_a
	var look_pos: Vector3 = (path_points[look_a] as Vector3).lerp(path_points[look_b], look_t)
	look_pos.y = pos.y
	if look_pos.distance_to(pos) > 0.001:
		var target_basis := Basis.looking_at((look_pos - pos).normalized(), Vector3.UP)
		basis = basis.slerp(target_basis, 12.0 * delta)

func take_damage(amount: float) -> void:
	if is_dead or is_dying:
		return
	health -= amount
	if health <= 0.0:
		_start_dying()

func apply_slow(factor: float, delta: float) -> void:
	current_speed = max(current_speed - factor * delta, 0.005)

func reset_speed() -> void:
	current_speed = base_speed

func _start_dying() -> void:
	if is_dying:
		return
	is_dying    = true
	dying_timer = DYING_DURATION
	emit_signal("died", self)

func _update_magic_bolt(delta: float) -> void:
	if spell_charges <= 0:
		return
	bolt_timer -= delta
	if bolt_timer <= 0.0:
		bolt_timer = BOLT_INTERVAL
		_fire_magic_bolt()

func _fire_magic_bolt() -> void:
	var guns: Array[Node] = get_tree().get_nodes_in_group("salt_guns")
	var nearest: Node3D = null
	var best: float = BOLT_RANGE
	for g in guns:
		if not is_instance_valid(g):
			continue
		var d: float = global_position.distance_to(g.global_position)
		if d < best:
			best    = d
			nearest = g
	if nearest == null:
		return
	spell_charges -= 1
	var bolt := Node3D.new()
	bolt.set_script(load("res://scripts/MagicBolt.gd"))
	var mesh := MeshInstance3D.new()
	var sm   := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color               = Color(0.6, 0.1, 0.9)
	mat.emission_enabled           = true
	mat.emission                   = Color(0.4, 0.0, 0.8)
	mat.emission_energy_multiplier = 2.0
	mesh.material_override = mat
	bolt.add_child(mesh)
	bolt.set_meta("target", nearest)
	get_tree().current_scene.add_child(bolt)
	bolt.global_position = global_position + Vector3.UP * 0.5

func _update_health_bar() -> void:
	if health_fill:
		health_fill.scale.x = clamp(health / max_health, 0.0, 1.0)
