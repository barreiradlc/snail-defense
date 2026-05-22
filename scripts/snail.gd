class_name Snail
extends CharacterBody3D

signal died(snail)
signal reached_lettuce(snail)

enum SnailType { NORMAL, SILVER, GOLDEN }
enum Trait    { NONE, ARMORED, RUNNER, SHELTERED, WIZARD, LEGGED, COOL }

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

var wizard_beam_timer: float = 0.0
const WIZARD_BEAM_INTERVAL: float = 2.2
const WIZARD_BEAM_RANGE:    float = 10.0

var legged_attack_timer: float = 0.0
var legged_poke_timer:   float = 0.0
const LEGGED_ATTACK_INTERVAL: float = 1.8
const LEGGED_ATTACK_RANGE:    float = 1.2
const LEGGED_POKE_INTERVAL:   float = 5.0
const LEGGED_POKE_RANGE:      float = 4.0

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
	if trait_type == Trait.LEGGED:
		base_speed *= 2.0
	current_speed = base_speed
	_apply_visuals()

func _apply_visuals() -> void:
	if not mesh_instance:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TYPE_COLOR[snail_type]
	mat.roughness = 0.85
	mesh_instance.material_override = mat

	# ── Trait visuals (set base look) ─────────────────────────────────────────
	if trait_type == Trait.ARMORED:
		mat.metallic = 0.6
	elif trait_type == Trait.WIZARD:
		mat.albedo_color = Color(0.45, 0.25, 0.65, 1)
		mat.roughness = 0.70
		mat.emission_enabled = true
		mat.emission = Color(0.22, 0.05, 0.42, 1)
		mat.emission_energy_multiplier = 0.4
		_add_wizard_cosmetics()
	elif trait_type == Trait.LEGGED:
		mat.albedo_color = Color(0.38, 0.62, 0.18, 1)
		mat.roughness = 0.75
		_add_legged_cosmetics()
	elif trait_type == Trait.COOL:
		mat.albedo_color = Color(0.88, 0.55, 0.18, 1)
		mat.roughness = 0.70
		_add_cool_cosmetics()

	# ── Type overlay: silver/gold tint applies on top of any trait ────────────
	if snail_type == SnailType.SILVER:
		# Blend current albedo toward silver-grey and add metallic sheen
		var base: Color = mat.albedo_color
		mat.albedo_color = base.lerp(Color(0.78, 0.78, 0.82, 1), 0.45)
		mat.metallic = clamp(mat.metallic + 0.55, 0.0, 1.0)
		mat.roughness = clamp(mat.roughness - 0.25, 0.15, 1.0)
	elif snail_type == SnailType.GOLDEN:
		# Blend current albedo toward gold and add warm emission
		var base: Color = mat.albedo_color
		mat.albedo_color = base.lerp(Color(0.90, 0.75, 0.10, 1), 0.50)
		mat.metallic = clamp(mat.metallic + 0.30, 0.0, 1.0)
		mat.roughness = clamp(mat.roughness - 0.20, 0.15, 1.0)
		mat.emission_enabled = true
		# Blend existing emission toward gold glow, or set it fresh
		var cur_emit: Color = mat.emission if mat.emission_enabled else Color(0, 0, 0, 1)
		mat.emission = cur_emit.lerp(Color(0.65, 0.42, 0.02, 1), 0.55)
		mat.emission_energy_multiplier = max(mat.emission_energy_multiplier, 0.35)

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
	if trait_type == Trait.WIZARD:
		_update_wizard_beam(delta)
	if trait_type == Trait.LEGGED:
		_update_legged_attack(delta)
		_update_legged_eye_poke(delta)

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

# ── Wizard cosmetics ──────────────────────────────────────────────────────────
func _add_wizard_cosmetics() -> void:
	var hat_mat := StandardMaterial3D.new()
	hat_mat.albedo_color = Color(0.16, 0.07, 0.30, 1)
	hat_mat.roughness = 0.65

	# Brim
	var brim := MeshInstance3D.new()
	var brim_mesh := CylinderMesh.new()
	brim_mesh.top_radius    = 0.20
	brim_mesh.bottom_radius = 0.21
	brim_mesh.height        = 0.04
	brim.mesh = brim_mesh
	brim.material_override = hat_mat
	brim.position = Vector3(0.0, 0.50, -0.37)
	add_child(brim)

	# Cone
	var cone := MeshInstance3D.new()
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius    = 0.02
	cone_mesh.bottom_radius = 0.15
	cone_mesh.height        = 0.42
	cone.mesh = cone_mesh
	cone.material_override = hat_mat
	cone.position = Vector3(0.0, 0.73, -0.37)
	add_child(cone)

	# Star on hat tip
	var star := MeshInstance3D.new()
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.048
	star_mesh.height = 0.096
	star.mesh = star_mesh
	var star_mat := StandardMaterial3D.new()
	star_mat.albedo_color               = Color(1.0, 0.90, 0.25, 1)
	star_mat.emission_enabled           = true
	star_mat.emission                   = Color(0.9, 0.70, 0.0, 1)
	star_mat.emission_energy_multiplier = 2.0
	star.material_override = star_mat
	star.position = Vector3(0.0, 0.98, -0.37)
	add_child(star)

	# Beard
	var beard := MeshInstance3D.new()
	var beard_mesh := CapsuleMesh.new()
	beard_mesh.radius = 0.095
	beard_mesh.height = 0.20
	beard.mesh = beard_mesh
	var beard_mat := StandardMaterial3D.new()
	beard_mat.albedo_color = Color(0.92, 0.92, 0.86, 1)
	beard_mat.roughness    = 0.90
	beard.material_override = beard_mat
	beard.position = Vector3(0.0, 0.20, -0.55)
	add_child(beard)

	# Wand rod
	var wand := MeshInstance3D.new()
	var wand_mesh := CylinderMesh.new()
	wand_mesh.top_radius    = 0.020
	wand_mesh.bottom_radius = 0.026
	wand_mesh.height        = 0.42
	wand.mesh = wand_mesh
	var wand_mat := StandardMaterial3D.new()
	wand_mat.albedo_color = Color(0.50, 0.30, 0.12, 1)
	wand_mat.roughness    = 0.72
	wand.material_override = wand_mat
	wand.position = Vector3(0.28, 0.34, -0.14)
	wand.rotation = Vector3(0.0, 0.0, deg_to_rad(-30))
	add_child(wand)

	# Wand tip orb
	var orb := MeshInstance3D.new()
	var orb_mesh := SphereMesh.new()
	orb_mesh.radius = 0.060
	orb_mesh.height = 0.120
	orb.mesh = orb_mesh
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color               = Color(0.55, 0.10, 1.0, 1)
	orb_mat.emission_enabled           = true
	orb_mat.emission                   = Color(0.40, 0.0, 0.90, 1)
	orb_mat.emission_energy_multiplier = 3.5
	orb.material_override = orb_mat
	orb.position = Vector3(0.44, 0.56, -0.14)
	add_child(orb)

# ── Legged cosmetics ──────────────────────────────────────────────────────────
func _add_legged_cosmetics() -> void:
	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.32, 0.52, 0.14, 1)
	leg_mat.roughness    = 0.80

	var leg_configs: Array = [
		{ "pos": Vector3(-0.22, 0.04, -0.14), "rot_z":  deg_to_rad(-28) },
		{ "pos": Vector3( 0.22, 0.04, -0.14), "rot_z":  deg_to_rad( 28) },
		{ "pos": Vector3(-0.22, 0.04,  0.14), "rot_z":  deg_to_rad(-28) },
		{ "pos": Vector3( 0.22, 0.04,  0.14), "rot_z":  deg_to_rad( 28) },
	]
	for cfg in leg_configs:
		var leg := MeshInstance3D.new()
		var lm  := CylinderMesh.new()
		lm.top_radius    = 0.038
		lm.bottom_radius = 0.030
		lm.height        = 0.28
		leg.mesh = lm
		leg.material_override = leg_mat
		leg.position   = cfg["pos"]
		leg.rotation.z = cfg["rot_z"]
		add_child(leg)

		var foot := MeshInstance3D.new()
		var fm   := SphereMesh.new()
		fm.radius = 0.048
		fm.height = 0.096
		foot.mesh = fm
		foot.material_override = leg_mat
		# foot lands below and outward from leg base
		var ox: float = 0.10 * sign(cfg["pos"].x)
		foot.position = Vector3(cfg["pos"].x + ox, cfg["pos"].y - 0.16, cfg["pos"].z)
		add_child(foot)

# ── Cool (sunglasses) cosmetics ──────────────────────────────────────────────
func _add_cool_cosmetics() -> void:
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.06, 0.06, 0.06, 1)
	frame_mat.roughness    = 0.30
	frame_mat.metallic     = 0.55

	var lens_mat := StandardMaterial3D.new()
	lens_mat.albedo_color = Color(0.05, 0.05, 0.08, 0.82)
	lens_mat.roughness    = 0.08
	lens_mat.metallic     = 0.10
	lens_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Left lens
	var left_lens := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius    = 0.088
	lm.bottom_radius = 0.088
	lm.height        = 0.030
	left_lens.mesh = lm
	left_lens.material_override = lens_mat
	left_lens.position = Vector3(-0.12, 0.27, -0.56)
	left_lens.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(left_lens)

	# Right lens
	var right_lens := MeshInstance3D.new()
	right_lens.mesh = lm
	right_lens.material_override = lens_mat
	right_lens.position = Vector3(0.12, 0.27, -0.56)
	right_lens.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(right_lens)

	# Frame bridge (thin box connecting lenses)
	var bridge := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.08, 0.018, 0.018)
	bridge.mesh = bm
	bridge.material_override = frame_mat
	bridge.position = Vector3(0.0, 0.27, -0.56)
	add_child(bridge)

	# Left rim
	var left_rim := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.068
	rm.outer_radius = 0.096
	left_rim.mesh = rm
	left_rim.material_override = frame_mat
	left_rim.position = Vector3(-0.12, 0.27, -0.56)
	left_rim.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(left_rim)

	# Right rim
	var right_rim := MeshInstance3D.new()
	right_rim.mesh = rm
	right_rim.material_override = frame_mat
	right_rim.position = Vector3(0.12, 0.27, -0.56)
	right_rim.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	add_child(right_rim)

	# Left arm
	var left_arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.22, 0.014, 0.014)
	left_arm.mesh = am
	left_arm.material_override = frame_mat
	left_arm.position = Vector3(-0.285, 0.27, -0.46)
	left_arm.rotation_degrees = Vector3(0.0, -25.0, 0.0)
	add_child(left_arm)

	# Right arm
	var right_arm := MeshInstance3D.new()
	right_arm.mesh = am
	right_arm.material_override = frame_mat
	right_arm.position = Vector3(0.285, 0.27, -0.46)
	right_arm.rotation_degrees = Vector3(0.0, 25.0, 0.0)
	add_child(right_arm)

# ── Wizard beam attack ────────────────────────────────────────────────────────
func _update_wizard_beam(delta: float) -> void:
	wizard_beam_timer -= delta
	if wizard_beam_timer > 0.0:
		return
	wizard_beam_timer = WIZARD_BEAM_INTERVAL
	_fire_wizard_beam()

func _fire_wizard_beam() -> void:
	var best_dist:   float   = WIZARD_BEAM_RANGE
	var best_target: Node3D  = null
	for n in get_tree().get_nodes_in_group("crying_eyes"):
		if is_instance_valid(n):
			var d: float = global_position.distance_to(n.global_position)
			if d < best_dist:
				best_dist   = d
				best_target = n
	for n in get_tree().get_nodes_in_group("salt_warriors"):
		if is_instance_valid(n) and not (n as Node).get("is_dead"):
			var d: float = global_position.distance_to(n.global_position)
			if d < best_dist:
				best_dist   = d
				best_target = n
	if best_target == null:
		return

	var proj := Node3D.new()
	proj.set_script(load("res://scripts/WizardBeam.gd"))
	var mesh := MeshInstance3D.new()
	var cm   := CapsuleMesh.new()
	cm.radius = 0.07
	cm.height = 0.24
	mesh.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color               = Color(0.85, 0.95, 1.0, 1)
	mat.emission_enabled           = true
	mat.emission                   = Color(0.35, 0.70, 1.0, 1)
	mat.emission_energy_multiplier = 3.5
	mesh.material_override = mat
	proj.add_child(mesh)
	proj.set_meta("target", best_target)
	get_tree().current_scene.add_child(proj)
	proj.global_position = global_position + Vector3.UP * 0.45

# ── Legged warrior attack ─────────────────────────────────────────────────────
func _update_legged_attack(delta: float) -> void:
	legged_attack_timer -= delta
	if legged_attack_timer > 0.0:
		return
	legged_attack_timer = LEGGED_ATTACK_INTERVAL
	for w in get_tree().get_nodes_in_group("salt_warriors"):
		if is_instance_valid(w) and not w.get("is_dead"):
			if global_position.distance_to(w.global_position) < LEGGED_ATTACK_RANGE:
				if w.has_method("take_damage"):
					w.take_damage(1)
func _update_legged_eye_poke(delta: float) -> void:
	legged_poke_timer -= delta
	if legged_poke_timer > 0.0:
		return
	legged_poke_timer = LEGGED_POKE_INTERVAL
	var nearest_eye: Node3D = null
	var best_d: float = LEGGED_POKE_RANGE
	for e in get_tree().get_nodes_in_group("crying_eyes"):
		if is_instance_valid(e):
			var d: float = global_position.distance_to(e.global_position)
			if d < best_d:
				best_d = d
				nearest_eye = e
	if nearest_eye == null:
		return
	_do_poke_animation(nearest_eye)

func _do_poke_animation(eye: Node3D) -> void:
	var poke := MeshInstance3D.new()
	var cm   := CapsuleMesh.new()
	cm.radius = 0.042
	cm.height = 0.38
	poke.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.52, 0.14, 1)
	mat.roughness    = 0.80
	poke.material_override = mat
	poke.global_position   = global_position + Vector3.UP * 0.30
	get_tree().current_scene.add_child(poke)

	var start_pos: Vector3 = global_position + Vector3.UP * 0.30
	var eye_pos:   Vector3 = eye.global_position
	var tw := create_tween()
	# Stretch leg toward the eye
	tw.tween_property(poke, "global_position", eye_pos, 0.22) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# Trigger the eye's death on contact
	tw.tween_callback(func():
		if is_instance_valid(eye) and not eye.is_expired:
			eye._expire()
	)
	# Retract the leg
	tw.tween_property(poke, "global_position", start_pos, 0.14) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(poke.queue_free)
