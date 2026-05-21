extends Node3D

@onready var barrel:     Node3D   = $Barrel
@onready var shoot_from: Marker3D = $Barrel/ShootFrom
@onready var range_area: Area3D   = $RangeArea

var hp:         int   = 4
var fire_timer: float = 0.0

const FIRE_RATE:  float = 1.5
const PROJ_SPEED: float = 5.625   # 180 px/s in world units (GRID = 2 → 1 tile = 2 u, 64 px = 2 u)

var snails_in_range: Array = []
var target:          Node3D = null

func _ready() -> void:
	add_to_group("salt_guns")
	range_area.body_entered.connect(_on_body_entered)
	range_area.body_exited.connect(_on_body_exited)

func _process(delta: float) -> void:
	_clean_targets()
	_pick_target()
	if target:
		_aim_at(target)
		fire_timer -= delta
		if fire_timer <= 0.0:
			fire_timer = FIRE_RATE
			_shoot()

func _clean_targets() -> void:
	snails_in_range = snails_in_range.filter(
		func(s): return is_instance_valid(s) and not s.is_dead
	)

func _pick_target() -> void:
	var cands: Array = snails_in_range.filter(
		func(s): return s.trait_type != Snail.Trait.ARMORED
	)
	if cands.is_empty():
		target = null
		return
	cands.sort_custom(func(a, b): return a.path_progress > b.path_progress)
	target = cands[0]

func _aim_at(t: Node3D) -> void:
	var dir: Vector3 = t.global_position - global_position
	dir.y = 0.0
	if dir.length_squared() > 0.0001:
		barrel.look_at(global_position + dir, Vector3.UP)

func _shoot() -> void:
	var proj := Node3D.new()
	var mesh := MeshInstance3D.new()
	var sm   := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color               = Color(0.95, 0.95, 0.65)
	mat.emission_enabled           = true
	mat.emission                   = Color(0.8, 0.8, 0.4)
	mat.emission_energy_multiplier = 1.5
	mesh.material_override = mat
	proj.add_child(mesh)
	proj.set_script(load("res://scripts/SaltProjectile.gd"))
	get_tree().current_scene.add_child(proj)
	proj.global_position = shoot_from.global_position
	if proj.has_method("setup"):
		proj.setup(target, PROJ_SPEED)

func take_bolt_damage() -> void:
	hp -= 1
	if hp <= 0:
		var game: Node = get_node("/root/Game")
		game.free_cell(game.world_to_grid(global_position))
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("snails"):
		snails_in_range.append(body)

func _on_body_exited(body: Node3D) -> void:
	snails_in_range.erase(body)
